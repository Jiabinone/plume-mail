use crate::{ActiveAiStream, DaemonState, OAuthSessionEntry, demo};
use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use plume_ai::{AiClient, detect_local_clis, parse_streaming_summary, reply_subject_for};
use plume_core::{
    AccountConfig, AccountProtocol, AiBackend, DraftRequest, FolderInfo, FolderPath, MailBackend,
    MessageId, MessageUid, SecretSource, SecretValue, SendRequest, SpecialUse, provider_presets,
};
use plume_gmail::GmailBackend;
use plume_graph::GraphBackend;
use plume_imap::ImapBackend;
use plume_jmap::JmapBackend;
use plume_protocol::{
    AccountIdParams, AccountTestResult, AccountUpsertParams, AiCancelStreamParams,
    AiCancelStreamResult, AiConfigDraftParams, AiDraftReplyResult, AiDraftReplyStreamParams,
    AiDraftReplyStreamResult, AiListModelsResult, AiMessageParams, AiSummarizeStreamParams,
    AiSummarizeStreamResult, AiTranslateResult, AttachmentDownloadParams, AttachmentDownloadResult,
    DaemonEvent, DaemonStatus, DraftSavedResult, ERR_INTERNAL, ERR_INVALID_PARAMS,
    ERR_METHOD_NOT_FOUND, ERR_NOT_FOUND, FolderSyncParams, FoldersListParams, FollowUpSetParams,
    MessageFlagsParams, MessageIdParams, MessageMoveParams, MessageReadParams, MessageSearchParams,
    MessagesListParams, OAuthSessionParams, OAuthSessionStatus, OAuthStartParams, OAuthStartResult,
    OutboxCancelParams, OutboxListParams, RpcRequest, RpcResponse, SenderPrefAddrParams,
    SenderPrefResult, SenderPrefUpsertParams, SnoozeSetParams, TempAliasCreateParams,
    TempAliasIdParams, TrustSenderParams, UpdateSettingsParams,
};
use plume_store::{ListMessagesQuery, StoreError, UpsertMessageInput};
use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

fn parse_params<T: DeserializeOwned>(params: Value) -> Result<T, String> {
    let val = if params.is_null() { json!({}) } else { params };
    serde_json::from_value(val).map_err(|e| format!("invalid params: {e}"))
}

fn map_store_err(id: &str, err: StoreError) -> RpcResponse {
    match err {
        StoreError::NotFound(m) => RpcResponse::err(id, ERR_NOT_FOUND, m),
        StoreError::InvalidState(m) => RpcResponse::err(id, ERR_INVALID_PARAMS, m),
        other => RpcResponse::err(id, ERR_INTERNAL, other.to_string()),
    }
}

fn is_trash_folder(folders: &[FolderInfo], folder_path: &FolderPath) -> bool {
    if folders
        .iter()
        .any(|f| f.path == *folder_path && f.special_use == SpecialUse::Trash)
    {
        return true;
    }
    let lower = folder_path.as_str().to_ascii_lowercase();
    lower.contains("trash")
        || lower.contains("deleted")
        || lower.contains("bin")
        || folder_path.as_str().contains("已删除")
        || folder_path.as_str().contains("废纸篓")
}

fn is_drafts_folder(folders: &[FolderInfo], folder_path: &FolderPath) -> bool {
    if folders
        .iter()
        .any(|f| f.path == *folder_path && f.special_use == SpecialUse::Drafts)
    {
        return true;
    }
    let lower = folder_path.as_str().to_ascii_lowercase();
    lower.contains("draft") || folder_path.as_str().contains("草稿")
}

pub(crate) fn resolve_special_folder(folders: &[FolderInfo], target: SpecialUse) -> FolderPath {
    match target {
        SpecialUse::Archive => {
            if let Some(f) = folders.iter().find(|f| f.special_use == SpecialUse::Archive) {
                return f.path.clone();
            }
            if let Some(f) = folders.iter().find(|f| f.special_use == SpecialUse::All) {
                return f.path.clone();
            }
            if let Some(f) = folders.iter().find(|f| {
                let l = f.path.as_str().to_ascii_lowercase();
                l.contains("archive") || l.contains("all mail")
            }) {
                return f.path.clone();
            }
            FolderPath::new("Archive")
        }
        SpecialUse::Trash => {
            if let Some(f) = folders.iter().find(|f| f.special_use == SpecialUse::Trash) {
                return f.path.clone();
            }
            if let Some(f) = folders.iter().find(|f| {
                let l = f.path.as_str().to_ascii_lowercase();
                l.contains("trash") || l.contains("deleted") || l.contains("bin")
            }) {
                return f.path.clone();
            }
            FolderPath::new("Trash")
        }
        SpecialUse::Drafts => {
            if let Some(f) = folders.iter().find(|f| f.special_use == SpecialUse::Drafts) {
                return f.path.clone();
            }
            FolderPath::new("Drafts")
        }
        SpecialUse::Sent => {
            if let Some(f) = folders.iter().find(|f| f.special_use == SpecialUse::Sent) {
                return f.path.clone();
            }
            FolderPath::new("Sent")
        }
        SpecialUse::Inbox => {
            if let Some(f) = folders.iter().find(|f| f.special_use == SpecialUse::Inbox) {
                return f.path.clone();
            }
            FolderPath::new("INBOX")
        }
        _ => FolderPath::new("INBOX"),
    }
}

fn resolve_move_target(folders: &[FolderInfo], requested: &FolderPath) -> FolderPath {
    if folders.iter().any(|f| f.path == *requested) {
        return requested.clone();
    }
    let lower = requested.as_str().trim().to_ascii_lowercase();
    if lower == "archive" {
        return resolve_special_folder(folders, SpecialUse::Archive);
    }
    if lower == "trash" {
        return resolve_special_folder(folders, SpecialUse::Trash);
    }
    if lower == "inbox" {
        return resolve_special_folder(folders, SpecialUse::Inbox);
    }
    requested.clone()
}

pub async fn dispatch_rpc(state: &Arc<DaemonState>, req: RpcRequest) -> RpcResponse {
    let id = req.id.clone();
    match req.method.as_str() {
        "ping" => RpcResponse::ok(
            id,
            json!({ "pong": true, "ts": time::OffsetDateTime::now_utc().unix_timestamp() }),
        ),
        "demo.simulate_incoming" => handle_demo_simulate_incoming(state, id, req.params).await,
        "status" => {
            let accounts = state.store.list_account_infos().await.unwrap_or_default();
            let (total_unread, smart_counts) = state.store.smart_folder_counts().await.unwrap_or((
                0,
                plume_core::SmartFolderCounts {
                    unified_inbox: 0,
                    needs_reply: 0,
                    follow_up: 0,
                    snoozed: 0,
                    verification_codes: 0,
                    starred: 0,
                    scheduled: 0,
                    drafts: 0,
                    temp_mail: 0,
                },
            ));
            let status = DaemonStatus {
                version: env!("CARGO_PKG_VERSION").to_owned(),
                pid: std::process::id(),
                uptime_secs: state.started_at.elapsed().as_secs(),
                demo_mode: state.config.demo_mode,
                socket_path: state
                    .config
                    .socket_path
                    .as_ref()
                    .map(|p| p.display().to_string()),
                http_listen: state.config.http_listen.clone(),
                account_count: accounts.len(),
                total_unread,
                smart_counts,
            };
            RpcResponse::ok(id, serde_json::to_value(status).unwrap_or(Value::Null))
        }
        "shutdown" => {
            let _ = state.shutdown_tx.send(true);
            RpcResponse::ok(id, json!({ "shutting_down": true }))
        }
        "get_settings" => match state.store.get_settings().await {
            Ok(s) => RpcResponse::ok(id, serde_json::to_value(s).unwrap_or(Value::Null)),
            Err(e) => map_store_err(&id, e),
        },
        "update_settings" => {
            let mut p: UpdateSettingsParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if let Some(api_key) = p.ai_api_key_plaintext.filter(|s| !s.trim().is_empty()) {
                let key_id = "ai_api_key".to_owned();
                if let Err(e) = state.vault.set(&key_id, &SecretValue::new(api_key)) {
                    return RpcResponse::err(id, ERR_INTERNAL, e.to_string());
                }
                p.settings.ai.api_key_vault_id = Some(key_id);
            } else if p.settings.ai.api_key_vault_id.is_none()
                && let Ok(existing) = state.store.get_settings().await
            {
                p.settings.ai.api_key_vault_id = existing.ai.api_key_vault_id;
            }
            match state.store.save_settings(p.settings.clone()).await {
                Ok(()) => {
                    state.sync_config_tx.send_modify(|v| *v = v.wrapping_add(1));
                    RpcResponse::ok(id, serde_json::to_value(p.settings).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "accounts.presets" => RpcResponse::ok(
            id,
            serde_json::to_value(provider_presets()).unwrap_or(Value::Null),
        ),
        "accounts.list" => match state.store.list_account_infos().await {
            Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
            Err(e) => map_store_err(&id, e),
        },
        "accounts.get" => {
            let p: AccountIdParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.get_account_config(p.account_id).await {
                Ok(mut cfg) => {
                    // Never expose credential metadata or secrets over RPC.
                    cfg.secret = None;
                    RpcResponse::ok(id, serde_json::to_value(cfg).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "accounts.upsert" => {
            let mut p: AccountUpsertParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if let Some(secret) = p.secret_plaintext.filter(|s| !s.trim().is_empty()) {
                let vault_key = format!("account:{}", p.config.id);
                if let Err(e) = state.vault.set(&vault_key, &SecretValue::new(secret)) {
                    return RpcResponse::err(id, ERR_INTERNAL, e.to_string());
                }
                p.config.secret = Some(SecretSource::Vault { key_id: vault_key });
            } else if let Ok(existing) = state.store.get_account_config(p.config.id.clone()).await
            {
                if p.config.secret.is_none() {
                    // Preserve previously saved encrypted vault credential when editing non-secret fields.
                    p.config.secret = existing.secret;
                }
                if p.config.oauth.is_none() {
                    p.config.oauth = existing.oauth;
                }
            }
            if let Err(e) = state.store.upsert_account(p.config.clone()).await {
                return map_store_err(&id, e);
            }
            let _ = state.events_tx.send(DaemonEvent::AccountStateChanged {
                account_id: p.config.id.clone(),
                state: plume_core::AccountSyncState::Idle,
                error: None,
            });
            state.sync_config_tx.send_modify(|v| *v = v.wrapping_add(1));
            RpcResponse::ok(id, json!({ "saved": true, "account_id": p.config.id }))
        }
        "accounts.delete" => {
            let p: AccountIdParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let _ = state.vault.delete(&format!("account:{}", p.account_id));
            match state.store.delete_account(p.account_id).await {
                Ok(()) => {
                    state.sync_config_tx.send_modify(|v| *v = v.wrapping_add(1));
                    emit_counts(state).await;
                    RpcResponse::ok(id, json!({ "deleted": true }))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "oauth.start" => {
            let p: OAuthStartParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let provider = match plume_oauth::OAuthProviderConfig::by_name(&p.provider) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e.to_string()),
            };
            let client_id = p.client_id.trim().to_owned();
            if client_id.is_empty() {
                return RpcResponse::err(id, ERR_INVALID_PARAMS, "client_id must not be empty");
            }
            let (listener, port) = match plume_oauth::bind_loopback_listener(p.redirect_port).await
            {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
            };
            let redirect_uri = format!("http://127.0.0.1:{port}/callback");
            let pkce = plume_oauth::generate_pkce();
            let authorize_url = match plume_oauth::build_authorize_url_with_hint(
                &provider,
                &client_id,
                &redirect_uri,
                &pkce,
                p.email.as_deref(),
            ) {
                Ok(u) => u,
                Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
            };

            let client_secret_opt = p
                .client_secret
                .map(|s| s.trim().to_owned())
                .filter(|s| !s.is_empty());
            if let Some(ref cs) = client_secret_opt {
                let vault_key = format!("oauth_secret:{}", p.account_id);
                let _ = state.vault.set(&vault_key, &SecretValue::new(cs.clone()));
            }

            let session_id = uuid::Uuid::new_v4().to_string();
            let tokens_dir = state.config.home_dir.join("tokens");
            let _ = std::fs::create_dir_all(&tokens_dir);
            let safe_acct: String = p
                .account_id
                .as_str()
                .chars()
                .map(|c| {
                    if c.is_ascii_alphanumeric() || c == '-' || c == '_' {
                        c
                    } else {
                        '_'
                    }
                })
                .collect();
            let token_path = tokens_dir.join(format!("{safe_acct}.json"));
            let proxy_opt = p.proxy.filter(|s| !s.trim().is_empty());

            let st_bg = Arc::clone(state);
            let sid_bg = session_id.clone();
            let redirect_bg = redirect_uri.clone();
            let join_handle = tokio::spawn(async move {
                let result = async {
                    let code = plume_oauth::accept_loopback_code(
                        listener,
                        &pkce.state,
                        std::time::Duration::from_secs(180),
                    )
                    .await?;
                    let token_set = plume_oauth::exchange_code(
                        &provider,
                        &client_id,
                        client_secret_opt.as_deref(),
                        &redirect_bg,
                        &code,
                        &pkce.verifier,
                        proxy_opt.as_deref(),
                    )
                    .await?;
                    token_set.save(&token_path)?;
                    Ok::<_, plume_core::CoreError>((token_path, token_set.expires_at_ts))
                }
                .await;

                let mut sessions = st_bg.oauth_sessions.lock().await;
                if let Some(entry) = sessions.get_mut(&sid_bg) {
                    if entry.status.status == "canceled" {
                        return;
                    }
                    entry.abort_handle = None;
                    match result {
                        Ok((path, exp)) => {
                            entry.status = OAuthSessionStatus {
                                status: "completed".to_owned(),
                                token_file: Some(path.display().to_string()),
                                expires_at_ts: Some(exp),
                                error: None,
                            };
                        }
                        Err(err) => {
                            entry.status = OAuthSessionStatus {
                                status: "failed".to_owned(),
                                token_file: None,
                                expires_at_ts: None,
                                error: Some(err.to_string()),
                            };
                        }
                    }
                }
            });

            {
                let mut sessions = state.oauth_sessions.lock().await;
                sessions.insert(
                    session_id.clone(),
                    OAuthSessionEntry {
                        status: OAuthSessionStatus {
                            status: "pending".to_owned(),
                            token_file: None,
                            expires_at_ts: None,
                            error: None,
                        },
                        abort_handle: Some(join_handle.abort_handle()),
                    },
                );
            }

            RpcResponse::ok(
                id,
                serde_json::to_value(OAuthStartResult {
                    session_id,
                    authorize_url,
                    redirect_uri,
                })
                .unwrap(),
            )
        }
        "oauth.status" => {
            let p: OAuthSessionParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let sessions = state.oauth_sessions.lock().await;
            match sessions.get(&p.session_id) {
                Some(entry) => RpcResponse::ok(
                    id,
                    serde_json::to_value(&entry.status).unwrap_or(Value::Null),
                ),
                None => RpcResponse::err(id, ERR_NOT_FOUND, "oauth session not found"),
            }
        }
        "oauth.cancel" => {
            let p: OAuthSessionParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let mut sessions = state.oauth_sessions.lock().await;
            if let Some(entry) = sessions.get_mut(&p.session_id) {
                if let Some(handle) = entry.abort_handle.take() {
                    handle.abort();
                }
                entry.status.status = "canceled".to_owned();
                RpcResponse::ok(id, json!({ "canceled": true }))
            } else {
                RpcResponse::ok(id, json!({ "canceled": false }))
            }
        }
        "accounts.test" => {
            let p: AccountUpsertParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let secret = if let Some(plain) = p.secret_plaintext.filter(|s| !s.trim().is_empty()) {
                SecretValue::new(plain)
            } else {
                let mut effective_cfg = p.config.clone();
                if effective_cfg.secret.is_none() && effective_cfg.oauth.is_none()
                    && let Ok(existing) = state.store.get_account_config(p.config.id.clone()).await
                {
                    effective_cfg.secret = existing.secret;
                    effective_cfg.oauth = existing.oauth;
                }
                match resolve_account_secret(state, &effective_cfg).await {
                    Ok(s) => s,
                    Err(e) => {
                        return RpcResponse::ok(
                            id,
                            serde_json::to_value(AccountTestResult {
                                ok: false,
                                message: format!("Secret error: {e}"),
                                folders_found: 0,
                            })
                            .unwrap(),
                        );
                    }
                }
            };
            match build_backend(&p.config, secret) {
                Ok(backend) => {
                    let list_res = backend.list_folders().await;
                    backend.close().await;
                    match list_res {
                        Ok(folders) => RpcResponse::ok(
                            id,
                            serde_json::to_value(AccountTestResult {
                                ok: true,
                                message: format!("Connected successfully ({} folders)", folders.len()),
                                folders_found: folders.len(),
                            })
                            .unwrap(),
                        ),
                        Err(e) => RpcResponse::ok(
                            id,
                            serde_json::to_value(AccountTestResult {
                                ok: false,
                                message: e.to_string(),
                                folders_found: 0,
                            })
                            .unwrap(),
                        ),
                    }
                }
                Err(e) => RpcResponse::ok(
                    id,
                    serde_json::to_value(AccountTestResult {
                        ok: false,
                        message: e.to_string(),
                        folders_found: 0,
                    })
                    .unwrap(),
                ),
            }
        }
        "accounts.sync_now" => {
            let p: AccountIdParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if state.config.demo_mode {
                let _ = state.events_tx.send(DaemonEvent::AccountStateChanged {
                    account_id: p.account_id.clone(),
                    state: plume_core::AccountSyncState::Syncing,
                    error: None,
                });
                let _ = state.events_tx.send(DaemonEvent::SyncProgress {
                    account_id: p.account_id.clone(),
                    folder: plume_core::FolderPath::new(""),
                    synced: 0,
                    folder_display_name: None,
                    completed_folders: Some(0),
                    total_folders: None,
                    phase: Some("starting".into()),
                });
                let demo_steps = [
                    ("INBOX", "Inbox"),
                    ("Starred", "Starred"),
                    ("Sent", "Sent"),
                    ("Drafts", "Drafts"),
                ];
                let total = demo_steps.len();
                for (idx, (path, name)) in demo_steps.iter().enumerate() {
                    let _ = state.events_tx.send(DaemonEvent::SyncProgress {
                        account_id: p.account_id.clone(),
                        folder: plume_core::FolderPath::new(*path),
                        synced: 0,
                        folder_display_name: Some((*name).to_string()),
                        completed_folders: Some(idx),
                        total_folders: Some(total),
                        phase: Some("syncing_folder".into()),
                    });
                    tokio::time::sleep(std::time::Duration::from_millis(160)).await;
                    let _ = state.events_tx.send(DaemonEvent::SyncProgress {
                        account_id: p.account_id.clone(),
                        folder: plume_core::FolderPath::new(*path),
                        synced: 0,
                        folder_display_name: Some((*name).to_string()),
                        completed_folders: Some(idx + 1),
                        total_folders: Some(total),
                        phase: Some("folder_done".into()),
                    });
                }
                let _ = state.events_tx.send(DaemonEvent::SyncProgress {
                    account_id: p.account_id.clone(),
                    folder: plume_core::FolderPath::new(""),
                    synced: 0,
                    folder_display_name: None,
                    completed_folders: Some(total),
                    total_folders: Some(total),
                    phase: Some("finished".into()),
                });
                let _ = state.events_tx.send(DaemonEvent::AccountStateChanged {
                    account_id: p.account_id,
                    state: plume_core::AccountSyncState::Connected,
                    error: None,
                });
                return RpcResponse::ok(id, json!({ "synced": 0, "demo": true }));
            }
            match sync_account_once(state, &p.account_id).await {
                Ok(n) => RpcResponse::ok(id, json!({ "synced": n })),
                Err(e) => RpcResponse::err(id, ERR_INTERNAL, e),
            }
        }
        "folders.list" => {
            let p: FoldersListParams =
                parse_params(req.params).unwrap_or(FoldersListParams { account_id: None });
            match state.store.list_folders(p.account_id).await {
                Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
                Err(e) => map_store_err(&id, e),
            }
        }
        "folders.sync" => {
            let p: FolderSyncParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if state.config.demo_mode {
                return RpcResponse::ok(id, json!({ "synced": 0, "demo": true }));
            }
            let folders = state
                .store
                .list_folders(Some(p.account_id.clone()))
                .await
                .unwrap_or_default();
            let su = folders
                .iter()
                .find(|f| f.path == p.folder)
                .map(|f| f.special_use)
                .unwrap_or(SpecialUse::Custom);
            match sync_folder_once(state, &p.account_id, &p.folder, su, p.limit.unwrap_or(50)).await
            {
                Ok(n) => {
                    emit_counts(state).await;
                    RpcResponse::ok(id, json!({ "synced": n }))
                }
                Err(e) => RpcResponse::err(id, ERR_INTERNAL, e),
            }
        }
        "messages.list" => {
            let p: MessagesListParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            // On-demand initial sync ONLY when a folder has truly never been synced (uid_validity is None and highest_uid == 0)
            if !state.config.demo_mode
                && p.smart_folder.is_none()
                && let (Some(aid), Some(folder)) = (&p.account_id, &p.folder)
            {
                let (uid_validity, highest_uid) = state
                    .store
                    .get_folder_sync_cursor(aid.clone(), folder.clone())
                    .await
                    .unwrap_or((None, 0));
                if uid_validity.is_none() && highest_uid == 0 {
                    let folders = state
                        .store
                        .list_folders(Some(aid.clone()))
                        .await
                        .unwrap_or_default();
                    let su = folders
                        .iter()
                        .find(|f| f.path == *folder)
                        .map(|f| f.special_use)
                        .unwrap_or(SpecialUse::Custom);
                    if let Err(err) = sync_folder_once(state, aid, folder, su, 50).await {
                        tracing::warn!(
                            account_id = %aid,
                            folder = %folder,
                            error = %err,
                            "on-demand folder sync failed"
                        );
                    } else {
                        emit_counts(state).await;
                    }
                }
            }
            let q = ListMessagesQuery {
                smart_folder: p.smart_folder,
                account_id: p.account_id,
                folder: p.folder,
                unread_only: p.unread_only,
                sender: p.sender,
                limit: p.limit,
                offset: p.offset,
            };
            match state.store.list_messages(q).await {
                Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
                Err(e) => map_store_err(&id, e),
            }
        }
        "messages.read" => {
            let p: MessageReadParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let settings = state.store.get_settings().await.unwrap_or_default();
            match state
                .store
                .get_message_detail(p.message_id, p.allow_remote, settings.block_remote_images)
                .await
            {
                Ok(detail) => {
                    RpcResponse::ok(id, serde_json::to_value(detail).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "messages.thread" => {
            let p: MessageIdParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.get_thread(p.message_id).await {
                Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
                Err(e) => map_store_err(&id, e),
            }
        }
        "messages.search" => {
            let p: MessageSearchParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if p.remote
                && !state.config.demo_mode
                && let Some(aid) = &p.account_id
                && let Ok(cfg) = state.store.get_account_config(aid.clone()).await
                && let Ok(secret) = resolve_account_secret(state, &cfg).await
                && let Ok(backend) = build_backend(&cfg, secret)
            {
                let folder = if let Some(f) = p.folder.clone() {
                    f
                } else {
                    let folders = state
                        .store
                        .list_folders(Some(aid.clone()))
                        .await
                        .unwrap_or_default();
                    resolve_special_folder(&folders, SpecialUse::Inbox)
                };
                if let Ok(uids) = backend.search_remote(&folder, &p.query, p.limit).await {
                    let mut seen = std::collections::HashSet::new();
                    let mut matched = Vec::new();
                    for uid in uids {
                        if !seen.insert(uid) {
                            continue;
                        }
                        let msg_id = MessageId::new(format!("{}:{}:{}", aid, folder, uid.0));
                        if let Ok(summary) = state.store.get_message_summary(msg_id).await {
                            matched.push(summary);
                        }
                    }
                    if !matched.is_empty() {
                        matched.sort_by_key(|m| std::cmp::Reverse(m.date_ts));
                        matched.truncate(p.limit);
                        return RpcResponse::ok(
                            id,
                            serde_json::to_value(matched).unwrap_or_else(|_| json!([])),
                        );
                    }
                }
            }
            match state
                .store
                .search_messages(p.query, p.account_id, p.limit)
                .await
            {
                Ok(list) => RpcResponse::ok(
                    id,
                    serde_json::to_value(list).unwrap_or_else(|_| json!([])),
                ),
                Err(e) => map_store_err(&id, e),
            }
        }
        "messages.set_flags" => {
            let p: MessageFlagsParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let needs_remote_sync = p.flags.read.is_some() || p.flags.starred.is_some();
            if needs_remote_sync
                && !state.config.demo_mode
                && let Ok(current) = state.store.get_message_summary(p.message_id.clone()).await
                && let Ok(cfg) = state
                    .store
                    .get_account_config(current.account_id.clone())
                    .await
                && let Ok(secret) = resolve_account_secret(state, &cfg).await
                && let Ok(backend) = build_backend(&cfg, secret)
                && let Err(err) = backend
                    .set_flags(&current.folder_path, current.uid, p.flags.clone())
                    .await
            {
                tracing::warn!(
                    account_id = %current.account_id,
                    folder = %current.folder_path,
                    error = %err,
                    "remote set_flags failed; applying local flag update"
                );
            }
            match state
                .store
                .set_message_flags(p.message_id.clone(), p.flags)
                .await
            {
                Ok(summary) => {
                    emit_counts(state).await;
                    let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                        message_id: summary.id.clone(),
                        account_id: summary.account_id.clone(),
                    });
                    RpcResponse::ok(id, serde_json::to_value(summary).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "messages.move" => {
            let p: MessageMoveParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let current = match state.store.get_message_summary(p.message_id.clone()).await {
                Ok(s) => s,
                Err(e) => return map_store_err(&id, e),
            };
            let folders = state
                .store
                .list_folders(Some(current.account_id.clone()))
                .await
                .unwrap_or_default();
            let resolved_to = resolve_move_target(&folders, &p.to_folder);

            if !state.config.demo_mode
                && current.folder_path != resolved_to
                && let Ok(cfg) = state
                    .store
                    .get_account_config(current.account_id.clone())
                    .await
                && let Ok(secret) = resolve_account_secret(state, &cfg).await
                && let Ok(backend) = build_backend(&cfg, secret)
                && let Err(err) = backend
                    .move_message(&current.folder_path, &resolved_to, current.uid)
                    .await
            {
                tracing::warn!(
                    account_id = %current.account_id,
                    from = %current.folder_path,
                    to = %resolved_to,
                    error = %err,
                    "remote move_message failed; applying local move"
                );
            }

            match state.store.move_message(p.message_id, resolved_to).await {
                Ok(summary) => {
                    emit_counts(state).await;
                    let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                        message_id: summary.id.clone(),
                        account_id: summary.account_id.clone(),
                    });
                    RpcResponse::ok(id, serde_json::to_value(summary).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "messages.delete" => {
            let p: MessageIdParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let current = match state.store.get_message_summary(p.message_id.clone()).await {
                Ok(s) => s,
                Err(e) => return map_store_err(&id, e),
            };
            let folders = state
                .store
                .list_folders(Some(current.account_id.clone()))
                .await
                .unwrap_or_default();
            let already_in_trash = is_trash_folder(&folders, &current.folder_path);
            let is_permanent_target = already_in_trash
                || current.is_draft
                || is_drafts_folder(&folders, &current.folder_path);

            if !is_permanent_target {
                let trash_folder = resolve_special_folder(&folders, SpecialUse::Trash);
                if !state.config.demo_mode
                    && let Ok(cfg) = state
                        .store
                        .get_account_config(current.account_id.clone())
                        .await
                    && let Ok(secret) = resolve_account_secret(state, &cfg).await
                    && let Ok(backend) = build_backend(&cfg, secret)
                    && let Err(err) = backend
                        .move_message(&current.folder_path, &trash_folder, current.uid)
                        .await
                {
                    tracing::warn!(
                        account_id = %current.account_id,
                        from = %current.folder_path,
                        to = %trash_folder,
                        error = %err,
                        "remote move-to-trash failed; applying local move"
                    );
                }
                match state.store.move_message(p.message_id, trash_folder).await {
                    Ok(summary) => {
                        emit_counts(state).await;
                        let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                            message_id: summary.id.clone(),
                            account_id: summary.account_id.clone(),
                        });
                        RpcResponse::ok(id, serde_json::to_value(summary).unwrap_or(Value::Null))
                    }
                    Err(e) => map_store_err(&id, e),
                }
            } else {
                if !state.config.demo_mode
                    && let Ok(cfg) = state
                        .store
                        .get_account_config(current.account_id.clone())
                        .await
                    && let Ok(secret) = resolve_account_secret(state, &cfg).await
                    && let Ok(backend) = build_backend(&cfg, secret)
                    && let Err(err) = backend
                        .delete_message(&current.folder_path, current.uid)
                        .await
                {
                    tracing::warn!(
                        account_id = %current.account_id,
                        folder = %current.folder_path,
                        error = %err,
                        "remote permanent delete failed; deleting locally"
                    );
                }
                match state.store.delete_message(p.message_id).await {
                    Ok(summary) => {
                        emit_counts(state).await;
                        RpcResponse::ok(id, serde_json::to_value(summary).unwrap_or(Value::Null))
                    }
                    Err(e) => map_store_err(&id, e),
                }
            }
        }
        "messages.batch_delete" => {
            #[derive(serde::Deserialize)]
            struct BatchDeleteParams {
                message_ids: Vec<MessageId>,
            }
            let p: BatchDeleteParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let mut grouped: std::collections::BTreeMap<
                (plume_core::AccountId, FolderPath),
                Vec<plume_core::MessageSummary>,
            > = std::collections::BTreeMap::new();
            for mid in p.message_ids {
                if let Ok(summary) = state.store.get_message_summary(mid).await {
                    grouped
                        .entry((summary.account_id.clone(), summary.folder_path.clone()))
                        .or_default()
                        .push(summary);
                }
            }

            let mut total_count: usize = 0;
            for ((acct_id, folder_path), msgs) in grouped {
                let folders = state
                    .store
                    .list_folders(Some(acct_id.clone()))
                    .await
                    .unwrap_or_default();
                let folder_is_permanent = is_trash_folder(&folders, &folder_path)
                    || is_drafts_folder(&folders, &folder_path);
                let (perm_msgs, trash_msgs): (Vec<_>, Vec<_>) = msgs
                    .into_iter()
                    .partition(|m| folder_is_permanent || m.is_draft);

                let backend_opt = if !state.config.demo_mode
                    && let Ok(cfg) = state.store.get_account_config(acct_id.clone()).await
                    && let Ok(secret) = resolve_account_secret(state, &cfg).await
                {
                    build_backend(&cfg, secret).ok()
                } else {
                    None
                };

                if !perm_msgs.is_empty() {
                    let uids: Vec<plume_core::MessageUid> = perm_msgs.iter().map(|m| m.uid).collect();
                    if let Some(ref backend) = backend_opt
                        && let Err(err) = backend.delete_messages_batch(&folder_path, &uids).await
                    {
                        tracing::warn!(
                            account_id = %acct_id,
                            folder = %folder_path,
                            count = uids.len(),
                            error = %err,
                            "remote batch permanent delete failed; deleting locally"
                        );
                    }
                    for msg in perm_msgs {
                        if state.store.delete_message(msg.id).await.is_ok() {
                            total_count += 1;
                        }
                    }
                }

                if !trash_msgs.is_empty() {
                    let trash_folder = resolve_special_folder(&folders, SpecialUse::Trash);
                    let uids: Vec<plume_core::MessageUid> =
                        trash_msgs.iter().map(|m| m.uid).collect();
                    if let Some(ref backend) = backend_opt
                        && let Err(err) = backend
                            .move_messages_batch(&folder_path, &trash_folder, &uids)
                            .await
                    {
                        tracing::warn!(
                            account_id = %acct_id,
                            from = %folder_path,
                            to = %trash_folder,
                            count = uids.len(),
                            error = %err,
                            "remote batch move-to-trash failed; applying local move"
                        );
                    }
                    for msg in trash_msgs {
                        if state
                            .store
                            .move_message(msg.id, trash_folder.clone())
                            .await
                            .is_ok()
                        {
                            total_count += 1;
                        }
                    }
                }
            }
            emit_counts(state).await;
            RpcResponse::ok(id, json!({ "count": total_count }))
        }
        "messages.batch_move" => {
            #[derive(serde::Deserialize)]
            struct BatchMoveParams {
                message_ids: Vec<MessageId>,
                to_folder: FolderPath,
            }
            let p: BatchMoveParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let mut grouped: std::collections::BTreeMap<
                (plume_core::AccountId, FolderPath),
                Vec<plume_core::MessageSummary>,
            > = std::collections::BTreeMap::new();
            for mid in p.message_ids {
                if let Ok(summary) = state.store.get_message_summary(mid).await {
                    grouped
                        .entry((summary.account_id.clone(), summary.folder_path.clone()))
                        .or_default()
                        .push(summary);
                }
            }

            let mut total_count: usize = 0;
            for ((acct_id, folder_path), msgs) in grouped {
                let folders = state
                    .store
                    .list_folders(Some(acct_id.clone()))
                    .await
                    .unwrap_or_default();
                let target_folder = resolve_move_target(&folders, &p.to_folder);
                let uids: Vec<plume_core::MessageUid> = msgs.iter().map(|m| m.uid).collect();

                if !state.config.demo_mode
                    && let Ok(cfg) = state.store.get_account_config(acct_id.clone()).await
                    && let Ok(secret) = resolve_account_secret(state, &cfg).await
                    && let Ok(backend) = build_backend(&cfg, secret)
                    && let Err(err) = backend
                        .move_messages_batch(&folder_path, &target_folder, &uids)
                        .await
                {
                    tracing::warn!(
                        account_id = %acct_id,
                        from = %folder_path,
                        to = %target_folder,
                        count = uids.len(),
                        error = %err,
                        "remote batch move failed; applying local move"
                    );
                }

                for msg in msgs {
                    if state
                        .store
                        .move_message(msg.id, target_folder.clone())
                        .await
                        .is_ok()
                    {
                        total_count += 1;
                    }
                }
            }
            emit_counts(state).await;
            RpcResponse::ok(id, json!({ "count": total_count }))
        }
        "messages.batch_set_flags" => {
            #[derive(serde::Deserialize)]
            struct BatchSetFlagsParams {
                message_ids: Vec<MessageId>,
                read: Option<bool>,
                starred: Option<bool>,
                #[serde(default)]
                needs_reply: Option<bool>,
            }
            let p: BatchSetFlagsParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let mut grouped: std::collections::BTreeMap<
                (plume_core::AccountId, FolderPath),
                Vec<plume_core::MessageSummary>,
            > = std::collections::BTreeMap::new();
            for mid in p.message_ids {
                if let Ok(summary) = state.store.get_message_summary(mid).await {
                    grouped
                        .entry((summary.account_id.clone(), summary.folder_path.clone()))
                        .or_default()
                        .push(summary);
                }
            }

            let flags = plume_core::MessageFlagsUpdate {
                read: p.read,
                starred: p.starred,
                needs_reply: p.needs_reply,
            };
            let needs_remote_sync = flags.read.is_some() || flags.starred.is_some();
            let mut total_count: usize = 0;
            for ((acct_id, folder_path), msgs) in grouped {
                let uids: Vec<plume_core::MessageUid> = msgs.iter().map(|m| m.uid).collect();
                if needs_remote_sync
                    && !state.config.demo_mode
                    && let Ok(cfg) = state.store.get_account_config(acct_id.clone()).await
                    && let Ok(secret) = resolve_account_secret(state, &cfg).await
                    && let Ok(backend) = build_backend(&cfg, secret)
                    && let Err(err) = backend
                        .set_flags_batch(&folder_path, &uids, flags.clone())
                        .await
                {
                    tracing::warn!(
                        account_id = %acct_id,
                        folder = %folder_path,
                        count = uids.len(),
                        error = %err,
                        "remote batch set_flags failed; applying locally"
                    );
                }
                for msg in msgs {
                    if state
                        .store
                        .set_message_flags(msg.id, flags.clone())
                        .await
                        .is_ok()
                    {
                        total_count += 1;
                    }
                }
            }
            emit_counts(state).await;
            RpcResponse::ok(id, json!({ "count": total_count }))
        }
        "messages.empty_trash" => {
            #[derive(serde::Deserialize, Default)]
            struct EmptyTrashParams {
                account_id: Option<String>,
            }
            let p: EmptyTrashParams = parse_params(req.params).unwrap_or_default();
            let accounts = state.store.list_account_infos().await.unwrap_or_default();
            let target_ids: Vec<plume_core::AccountId> = if let Some(aid) = p.account_id {
                vec![plume_core::AccountId::new(aid)]
            } else {
                accounts.into_iter().map(|a| a.id).collect()
            };

            let mut total_deleted: usize = 0;
            for acct_id in target_ids {
                let folders = state
                    .store
                    .list_folders(Some(acct_id.clone()))
                    .await
                    .unwrap_or_default();
                let trash_folders: Vec<FolderPath> = folders
                    .iter()
                    .filter(|f| is_trash_folder(&folders, &f.path))
                    .map(|f| f.path.clone())
                    .collect();
                if trash_folders.is_empty() {
                    continue;
                }

                let backend_opt = if !state.config.demo_mode {
                    if let Ok(cfg) = state.store.get_account_config(acct_id.clone()).await
                        && let Ok(secret) = resolve_account_secret(state, &cfg).await
                    {
                        build_backend(&cfg, secret).ok()
                    } else {
                        None
                    }
                } else {
                    None
                };

                for tf in trash_folders {
                    let q = ListMessagesQuery {
                        smart_folder: None,
                        account_id: Some(acct_id.clone()),
                        folder: Some(tf.clone()),
                        unread_only: false,
                        sender: None,
                        limit: 1000,
                        offset: 0,
                    };
                    let msgs = state.store.list_messages(q).await.unwrap_or_default();
                    if msgs.is_empty() {
                        continue;
                    }
                    let uids: Vec<plume_core::MessageUid> = msgs.iter().map(|m| m.uid).collect();
                    if let Some(ref backend) = backend_opt
                        && let Err(err) = backend.delete_messages_batch(&tf, &uids).await
                    {
                        tracing::warn!(
                            account_id = %acct_id,
                            folder = %tf,
                            count = uids.len(),
                            error = %err,
                            "remote batch empty-trash delete failed; deleting locally"
                        );
                    }
                    for msg in msgs {
                        if state.store.delete_message(msg.id).await.is_ok() {
                            total_deleted += 1;
                        }
                    }
                }
            }
            emit_counts(state).await;
            RpcResponse::ok(id, json!({ "deleted": total_deleted }))
        }
        "attachments.download" => {
            let p: AttachmentDownloadParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if state.config.demo_mode {
                let (filename, content_type, data) = demo::demo_attachment_bytes(&p.part_id);
                let res = AttachmentDownloadResult {
                    filename,
                    content_type,
                    size_bytes: data.len() as u64,
                    data_base64: B64.encode(&data),
                };
                return RpcResponse::ok(id, serde_json::to_value(res).unwrap_or(Value::Null));
            }
            let detail = match state
                .store
                .get_message_detail(p.message_id, false, true)
                .await
            {
                Ok(d) => d,
                Err(e) => return map_store_err(&id, e),
            };
            let cfg = match state
                .store
                .get_account_config(detail.summary.account_id.clone())
                .await
            {
                Ok(c) => c,
                Err(e) => return map_store_err(&id, e),
            };
            let secret = resolve_account_secret(state, &cfg)
                .await
                .unwrap_or_else(|_| SecretValue::new(""));
            match build_backend(&cfg, secret) {
                Ok(backend) => match backend
                    .fetch_attachment(&detail.summary.folder_path, detail.summary.uid, &p.part_id)
                    .await
                {
                    Ok((meta, bytes)) => RpcResponse::ok(
                        id,
                        serde_json::to_value(AttachmentDownloadResult {
                            filename: meta.filename,
                            content_type: meta.content_type,
                            size_bytes: bytes.len() as u64,
                            data_base64: B64.encode(&bytes),
                        })
                        .unwrap_or(Value::Null),
                    ),
                    Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
                },
                Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
            }
        }
        "drafts.save" => {
            let draft: DraftRequest = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            let folders = state
                .store
                .list_folders(Some(draft.account_id.clone()))
                .await
                .unwrap_or_default();
            let drafts_folder = resolve_special_folder(&folders, SpecialUse::Drafts);

            let mut uid = draft
                .replace_uid
                .unwrap_or(MessageUid((now & 0x7fff_ffff) as u32));
            if !state.config.demo_mode
                && let Ok(cfg) = state
                    .store
                    .get_account_config(draft.account_id.clone())
                    .await
                && let Ok(secret) = resolve_account_secret(state, &cfg).await
                && let Ok(backend) = build_backend(&cfg, secret)
            {
                match backend.save_draft(&draft).await {
                    Ok(remote_uid) => uid = remote_uid,
                    Err(err) => {
                        tracing::warn!(
                            account_id = %draft.account_id,
                            error = %err,
                            "remote save_draft failed; storing draft locally"
                        );
                    }
                }
            }

            let msg_id = MessageId::new(format!("{}:{}:{}", draft.account_id, drafts_folder, uid.0));
            if let Some(old_uid) = draft.replace_uid
                && old_uid != uid
            {
                let old_msg_id = MessageId::new(format!(
                    "{}:{}:{}",
                    draft.account_id, drafts_folder, old_uid.0
                ));
                let _ = state.store.delete_message(old_msg_id).await;
            }
            let acct = state
                .store
                .get_account_config(draft.account_id.clone())
                .await
                .ok();
            let from_addr = acct
                .as_ref()
                .map(|a| a.email.address.clone())
                .unwrap_or_else(|| "me@plume.local".to_owned());
            let from_name = acct.and_then(|a| a.email.name);
            let input = UpsertMessageInput {
                id: msg_id.clone(),
                account_id: draft.account_id.clone(),
                folder_path: drafts_folder,
                uid,
                message_id_header: Some(format!("<draft-{}@plume.local>", uid.0)),
                thread_id: format!("draft-{}", uid.0),
                in_reply_to: draft.in_reply_to.clone(),
                references: draft.references.clone(),
                subject: if draft.subject.is_empty() {
                    "(No Subject)".to_owned()
                } else {
                    draft.subject.clone()
                },
                from_name,
                from_addr,
                to: draft.to.clone(),
                cc: draft.cc.clone(),
                date_ts: now,
                snippet: draft.text_body.chars().take(160).collect(),
                text_body: draft.text_body.clone(),
                html_body: draft.html_body.clone(),
                attachments: vec![],
                is_read: true,
                is_starred: false,
                is_draft: true,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                raw_size: draft.text_body.len() as u64,
            };
            if let Err(e) = state.store.upsert_message(input).await {
                return map_store_err(&id, e);
            }
            emit_counts(state).await;
            RpcResponse::ok(
                id,
                serde_json::to_value(DraftSavedResult {
                    uid,
                    message_id: msg_id,
                })
                .unwrap_or(Value::Null),
            )
        }
        "send.enqueue" => {
            let send_req: SendRequest = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let settings = state.store.get_settings().await.unwrap_or_default();
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state
                .store
                .enqueue_outbox(send_req, now, settings.default_undo_window_secs)
                .await
            {
                Ok(item) => {
                    let _ = state
                        .events_tx
                        .send(DaemonEvent::OutboxUpdated { item: item.clone() });
                    emit_counts(state).await;
                    RpcResponse::ok(id, serde_json::to_value(item).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "send.cancel" => {
            let p: OutboxCancelParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state.store.cancel_outbox(p.outbox_id, now).await {
                Ok(item) => {
                    let _ = state
                        .events_tx
                        .send(DaemonEvent::OutboxUpdated { item: item.clone() });
                    emit_counts(state).await;
                    RpcResponse::ok(id, serde_json::to_value(item).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "outbox.list" => {
            let p: OutboxListParams = parse_params(req.params).unwrap_or(OutboxListParams {
                pending_only: false,
            });
            match state.store.list_outbox(p.pending_only).await {
                Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
                Err(e) => map_store_err(&id, e),
            }
        }
        "snooze.set" => {
            let p: SnoozeSetParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.set_snooze(p.message_id, Some(p.until_ts)).await {
                Ok(summary) => {
                    emit_counts(state).await;
                    RpcResponse::ok(id, serde_json::to_value(summary).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "snooze.cancel" => {
            let p: MessageIdParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.set_snooze(p.message_id, None).await {
                Ok(summary) => {
                    emit_counts(state).await;
                    RpcResponse::ok(id, serde_json::to_value(summary).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "followup.set" => {
            let p: FollowUpSetParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state
                .store
                .set_follow_up(p.message_id, Some(p.remind_at_ts))
                .await
            {
                Ok(summary) => {
                    emit_counts(state).await;
                    RpcResponse::ok(id, serde_json::to_value(summary).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "followup.dismiss" => {
            let p: MessageIdParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.set_follow_up(p.message_id, None).await {
                Ok(summary) => {
                    emit_counts(state).await;
                    RpcResponse::ok(id, serde_json::to_value(summary).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "otp.list" => match state.store.list_otps(50).await {
            Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
            Err(e) => map_store_err(&id, e),
        },
        "privacy.trust_sender" => {
            let p: TrustSenderParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.trust_sender(p.sender_address).await {
                Ok(()) => RpcResponse::ok(id, json!({ "trusted": true })),
                Err(e) => map_store_err(&id, e),
            }
        }
        "privacy.untrust_sender" => {
            let p: TrustSenderParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.untrust_sender(p.sender_address).await {
                Ok(()) => RpcResponse::ok(id, json!({ "trusted": false })),
                Err(e) => map_store_err(&id, e),
            }
        }
        "privacy.list_trusted" => match state.store.list_trusted_senders().await {
            Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
            Err(e) => map_store_err(&id, e),
        },
        "sender_prefs.get" => {
            let p: SenderPrefAddrParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.get_sender_preference(p.sender_addr).await {
                Ok(preference) => RpcResponse::ok(
                    id,
                    serde_json::to_value(SenderPrefResult { preference }).unwrap_or(Value::Null),
                ),
                Err(e) => map_store_err(&id, e),
            }
        }
        "sender_prefs.list" => match state.store.list_sender_preferences().await {
            Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
            Err(e) => map_store_err(&id, e),
        },
        "sender_prefs.upsert" => {
            let (has_auto_translate, has_display_mode, has_engine, has_force_light_paper) =
                match req.params.get("preference").and_then(Value::as_object) {
                    Some(obj) => (
                        obj.contains_key("auto_translate"),
                        obj.contains_key("display_mode"),
                        obj.contains_key("engine"),
                        obj.contains_key("force_light_paper"),
                    ),
                    None => (false, false, false, false),
                };
            let mut p: SenderPrefUpsertParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if !has_auto_translate || !has_display_mode || !has_engine || !has_force_light_paper {
                match state
                    .store
                    .get_sender_preference(p.preference.sender_addr.clone())
                    .await
                {
                    Ok(Some(existing)) => {
                        if !has_auto_translate {
                            p.preference.auto_translate = existing.auto_translate;
                        }
                        if !has_display_mode {
                            p.preference.display_mode = existing.display_mode;
                        }
                        if !has_engine {
                            p.preference.engine = existing.engine;
                        }
                        if !has_force_light_paper {
                            p.preference.force_light_paper = existing.force_light_paper;
                        }
                    }
                    Ok(None) => {}
                    Err(e) => return map_store_err(&id, e),
                }
            }
            match state.store.upsert_sender_preference(p.preference).await {
                Ok(preference) => RpcResponse::ok(
                    id,
                    serde_json::to_value(SenderPrefResult { preference }).unwrap_or(Value::Null),
                ),
                Err(e) => map_store_err(&id, e),
            }
        }
        "sender_prefs.delete" => {
            let p: SenderPrefAddrParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.delete_sender_preference(p.sender_addr).await {
                Ok(deleted) => RpcResponse::ok(id, json!({ "deleted": deleted })),
                Err(e) => map_store_err(&id, e),
            }
        }
        "ai.detect_clis" => {
            let clis = detect_local_clis();
            RpcResponse::ok(id, serde_json::to_value(clis).unwrap_or(Value::Null))
        }
        "ai.list_models" => {
            let p: AiConfigDraftParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let api_key = resolve_ai_api_key(state, &p.config, p.api_key_plaintext).await;
            let client = match AiClient::new(p.config, api_key) {
                Ok(c) => c,
                Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
            };
            match client.list_models().await {
                Ok(models) => RpcResponse::ok(
                    id,
                    serde_json::to_value(AiListModelsResult { models }).unwrap_or(Value::Null),
                ),
                Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
            }
        }
        "ai.test" => {
            let p: AiConfigDraftParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let api_key = resolve_ai_api_key(state, &p.config, p.api_key_plaintext).await;
            let client = match AiClient::new(p.config, api_key) {
                Ok(c) => c,
                Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
            };
            let result = client.test_connection().await;
            RpcResponse::ok(id, serde_json::to_value(result).unwrap_or(Value::Null))
        }
        "ai.summarize" | "ai.translate" | "ai.extract_todos" | "ai.draft_reply" => {
            handle_ai_rpc(state, &id, &req.method, req.params).await
        }
        "ai.summarize_stream" => handle_ai_summarize_stream(state, &id, req.params).await,
        "ai.draft_reply_stream" => handle_ai_draft_reply_stream(state, &id, req.params).await,
        "ai.cancel_stream" => handle_ai_cancel_stream(state, &id, req.params).await,
        "ai.translate_text" => handle_ai_translate_text(state, &id, req.params).await,
        "translation.cache_get" => {
            #[derive(serde::Deserialize)]
            struct Params {
                key: String,
            }
            let p: Params = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let trimmed = p.key.trim();
            if trimmed.is_empty() {
                return RpcResponse::ok(id, serde_json::json!({ "content_json": Value::Null }));
            }
            let cache_key = format!("tr:{trimmed}");
            match state.store.get_ai_cache(cache_key).await {
                Ok(content_json) => {
                    RpcResponse::ok(id, serde_json::json!({ "content_json": content_json }))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "translation.cache_set" => {
            #[derive(serde::Deserialize)]
            struct Params {
                key: String,
                content_json: String,
            }
            let p: Params = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let trimmed = p.key.trim();
            if trimmed.is_empty() {
                return RpcResponse::err(id, ERR_INVALID_PARAMS, "key must not be empty");
            }
            let cache_key = format!("tr:{trimmed}");
            match state
                .store
                .set_ai_cache(cache_key, "email_translation".to_owned(), p.content_json)
                .await
            {
                Ok(()) => RpcResponse::ok(id, serde_json::json!({ "ok": true })),
                Err(e) => map_store_err(&id, e),
            }
        }
        "tempmail.create" => {
            let p: TempAliasCreateParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let settings = state.store.get_settings().await.unwrap_or_default();
            let domain = p
                .domain
                .filter(|d| !d.trim().is_empty())
                .unwrap_or(settings.temp_mail_domain);
            let prefix = p
                .prefix
                .filter(|s| !s.trim().is_empty())
                .unwrap_or_else(|| {
                    let short = &uuid::Uuid::new_v4().simple().to_string()[..6];
                    format!("plume-{short}")
                });
            let address = format!("{prefix}@{domain}");
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state
                .store
                .create_temp_alias(address, domain, p.note, now + p.ttl_secs as i64, now)
                .await
            {
                Ok(alias) => {
                    emit_counts(state).await;
                    RpcResponse::ok(id, serde_json::to_value(alias).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "tempmail.list" => match state.store.list_temp_aliases().await {
            Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
            Err(e) => map_store_err(&id, e),
        },
        "tempmail.delete" => {
            let p: TempAliasIdParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.delete_temp_alias(p.alias_id).await {
                Ok(()) => {
                    emit_counts(state).await;
                    RpcResponse::ok(id, json!({ "deleted": true }))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "tempmail.messages" => {
            let p: TempAliasIdParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.list_temp_messages(p.alias_id).await {
                Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
                Err(e) => map_store_err(&id, e),
            }
        }
        other => RpcResponse::err(
            id,
            ERR_METHOD_NOT_FOUND,
            format!("unknown method '{other}'"),
        ),
    }
}

async fn resolve_ai_api_key(
    state: &Arc<DaemonState>,
    draft_config: &plume_core::AiConfig,
    draft_plaintext: Option<String>,
) -> Option<SecretValue> {
    if let Some(plain) = draft_plaintext.filter(|s| !s.trim().is_empty()) {
        return Some(SecretValue::new(plain));
    }
    if let Some(vault_id) = draft_config.api_key_vault_id.as_deref()
        && let Ok(secret) = state.vault.get(vault_id)
    {
        return Some(secret);
    }
    if let Ok(saved) = state.store.get_settings().await
        && let Some(vault_id) = saved.ai.api_key_vault_id.as_deref()
        && let Ok(secret) = state.vault.get(vault_id)
    {
        return Some(secret);
    }
    None
}

fn build_ai_cache_key_and_lang(
    method: &str,
    message_id: &MessageId,
    settings: &plume_core::AppSettings,
    target_language: Option<&str>,
    output_language: Option<&str>,
) -> (String, Option<String>) {
    let backend_fingerprint = match settings.ai.backend {
        AiBackend::Api => format!(
            "api:{:?}:{:?}:{}:{}",
            settings.ai.api_protocol,
            settings.ai.reasoning_effort,
            settings.ai.base_url.trim(),
            settings.ai.model.trim()
        ),
        AiBackend::Cli => format!(
            "cli:{:?}:{:?}:{:?}:{}:{}",
            settings.ai.cli_preset,
            settings.ai.cli_protocol,
            settings.ai.reasoning_effort,
            settings.ai.cli_model.trim(),
            settings.ai.cli_command.trim()
        ),
    };
    let output_lang = settings.ai.resolved_output_language(output_language);
    let effective_lang = if method == "ai.translate" {
        target_language.unwrap_or(&settings.ai.target_language)
    } else {
        output_lang.as_deref().unwrap_or("auto")
    };
    let cache_key = format!("{method}:{message_id}:{effective_lang}:{backend_fingerprint}");
    (cache_key, output_lang)
}

fn resolve_stream_id(requested: Option<String>) -> String {
    requested
        .map(|s| s.trim().to_owned())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| uuid::Uuid::new_v4().to_string())
}

fn is_cjk_output(output_lang: Option<&str>, subject: &str, body: &str) -> bool {
    match output_lang {
        Some(lang) if lang.to_ascii_lowercase().starts_with("zh") => true,
        Some(_) => false,
        None => subject
            .chars()
            .chain(body.chars())
            .any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
    }
}

fn chunk_text_for_demo(text: &str, chars_per_chunk: usize) -> Vec<String> {
    let mut chunks = Vec::new();
    let mut cur = String::new();
    let mut count = 0usize;
    for ch in text.chars() {
        cur.push(ch);
        count += 1;
        if count >= chars_per_chunk {
            chunks.push(std::mem::take(&mut cur));
            count = 0;
        }
    }
    if !cur.is_empty() {
        chunks.push(cur);
    }
    chunks
}

async fn handle_ai_summarize_stream(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiSummarizeStreamParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let stream_id = resolve_stream_id(p.stream_id);
    let detail = match state
        .store
        .get_message_detail(p.message_id.clone(), false, true)
        .await
    {
        Ok(d) => d,
        Err(e) => return map_store_err(id, e),
    };
    let settings = state.store.get_settings().await.unwrap_or_default();
    let (cache_key, output_lang) = build_ai_cache_key_and_lang(
        "ai.summarize",
        &p.message_id,
        &settings,
        None,
        p.output_language.as_deref(),
    );

    if let Ok(Some(cached)) = state.store.get_ai_cache(cache_key.clone()).await
        && let Ok(parsed) = serde_json::from_str::<plume_core::AiSummaryResult>(&cached)
    {
        return RpcResponse::ok(
            id,
            serde_json::to_value(AiSummarizeStreamResult {
                stream_id,
                cached: Some(parsed),
            })
            .unwrap_or(Value::Null),
        );
    }

    if settings.ai.enabled {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::new(settings.ai.clone(), api_key) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };

        let st_bg = Arc::clone(state);
        let sid_bg = stream_id.clone();
        let mid_bg = p.message_id.clone();
        let run_id = crate::next_ai_stream_run_id();
        let canceled = Arc::new(AtomicBool::new(false));
        let canceled_bg = Arc::clone(&canceled);
        let mut streams = state.active_ai_streams.lock().await;
        if let Some(prev) = streams.remove(&stream_id) {
            prev.canceled.store(true, Ordering::Relaxed);
            prev.abort_handle.abort();
        }
        let handle = tokio::spawn(async move {
            let events_tx = st_bg.events_tx.clone();
            let sid_delta = sid_bg.clone();
            let mid_delta = mid_bg.clone();
            let canceled_delta = Arc::clone(&canceled_bg);
            let res = client
                .summarize_stream(
                    &detail.summary.subject,
                    &detail.text_body,
                    output_lang.as_deref(),
                    move |delta| {
                        if canceled_delta.load(Ordering::Relaxed) {
                            return;
                        }
                        let _ = events_tx.send(DaemonEvent::AiStreamDelta {
                            stream_id: sid_delta.clone(),
                            message_id: mid_delta.clone(),
                            kind: "summarize".to_owned(),
                            delta,
                        });
                    },
                )
                .await;

            if canceled_bg.load(Ordering::Relaxed) {
                return;
            }
            let still_active = {
                let mut guard = st_bg.active_ai_streams.lock().await;
                if guard.get(&sid_bg).is_some_and(|entry| entry.run_id == run_id) {
                    guard.remove(&sid_bg);
                    true
                } else {
                    false
                }
            };
            if !still_active || canceled_bg.load(Ordering::Relaxed) {
                return;
            }
            match res {
                Ok(summary) => {
                    let val = serde_json::to_value(&summary).unwrap_or(Value::Null);
                    let _ = st_bg
                        .store
                        .set_ai_cache(cache_key, "ai.summarize".to_owned(), val.to_string())
                        .await;
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "summarize".to_owned(),
                        result: val,
                    });
                }
                Err(err) => {
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamError {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "summarize".to_owned(),
                        error: err.to_string(),
                        canceled: false,
                    });
                }
            }
        });
        streams.insert(
            stream_id.clone(),
            ActiveAiStream {
                run_id,
                message_id: p.message_id,
                kind: "summarize".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return RpcResponse::ok(
            id,
            serde_json::to_value(AiSummarizeStreamResult {
                stream_id,
                cached: None,
            })
            .unwrap_or(Value::Null),
        );
    }

    if state.config.demo_mode {
        let is_cjk = is_cjk_output(
            output_lang.as_deref(),
            &detail.summary.subject,
            &detail.text_body,
        );
        let full_text = if is_cjk {
            format!(
                "摘要：《{}》：{}\n- 发件人：{}\n- 在「设置 → AI 助手」配置 OpenAI 兼容接口即可启用实时大模型分析。",
                detail.summary.subject,
                detail.summary.snippet,
                detail.summary.from.display_label()
            )
        } else {
            format!(
                "Summary of \"{}\": {}\n- Sender: {}\n- Configure your OpenAI-compatible API endpoint in Settings -> AI Assistant for live LLM analysis.",
                detail.summary.subject,
                detail.summary.snippet,
                detail.summary.from.display_label()
            )
        };
        let chunks = chunk_text_for_demo(&full_text, 10);

        let st_bg = Arc::clone(state);
        let sid_bg = stream_id.clone();
        let mid_bg = p.message_id.clone();
        let run_id = crate::next_ai_stream_run_id();
        let canceled = Arc::new(AtomicBool::new(false));
        let canceled_bg = Arc::clone(&canceled);
        let mut streams = state.active_ai_streams.lock().await;
        if let Some(prev) = streams.remove(&stream_id) {
            prev.canceled.store(true, Ordering::Relaxed);
            prev.abort_handle.abort();
        }
        let handle = tokio::spawn(async move {
            for delta in chunks {
                if canceled_bg.load(Ordering::Relaxed) {
                    return;
                }
                let _ = st_bg.events_tx.send(DaemonEvent::AiStreamDelta {
                    stream_id: sid_bg.clone(),
                    message_id: mid_bg.clone(),
                    kind: "summarize".to_owned(),
                    delta,
                });
                tokio::time::sleep(std::time::Duration::from_millis(25)).await;
            }
            if canceled_bg.load(Ordering::Relaxed) {
                return;
            }
            let still_active = {
                let mut guard = st_bg.active_ai_streams.lock().await;
                if guard.get(&sid_bg).is_some_and(|entry| entry.run_id == run_id) {
                    guard.remove(&sid_bg);
                    true
                } else {
                    false
                }
            };
            if !still_active || canceled_bg.load(Ordering::Relaxed) {
                return;
            }
            let summary = parse_streaming_summary(&full_text);
            let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
                stream_id: sid_bg,
                message_id: mid_bg,
                kind: "summarize".to_owned(),
                result: serde_json::to_value(summary).unwrap_or(Value::Null),
            });
        });
        streams.insert(
            stream_id.clone(),
            ActiveAiStream {
                run_id,
                message_id: p.message_id,
                kind: "summarize".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return RpcResponse::ok(
            id,
            serde_json::to_value(AiSummarizeStreamResult {
                stream_id,
                cached: None,
            })
            .unwrap_or(Value::Null),
        );
    }

    RpcResponse::err(
        id,
        ERR_INVALID_PARAMS,
        "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
    )
}

async fn handle_ai_draft_reply_stream(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiDraftReplyStreamParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let stream_id = resolve_stream_id(p.stream_id);
    let detail = match state
        .store
        .get_message_detail(p.message_id.clone(), false, true)
        .await
    {
        Ok(d) => d,
        Err(e) => return map_store_err(id, e),
    };
    let settings = state.store.get_settings().await.unwrap_or_default();
    let output_lang = settings
        .ai
        .resolved_output_language(p.output_language.as_deref());
    let reply_subject = reply_subject_for(&detail.summary.subject);

    if settings.ai.enabled {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::new(settings.ai.clone(), api_key) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };

        let st_bg = Arc::clone(state);
        let sid_bg = stream_id.clone();
        let mid_bg = p.message_id.clone();
        let instruction = p.instruction.clone();
        let run_id = crate::next_ai_stream_run_id();
        let canceled = Arc::new(AtomicBool::new(false));
        let canceled_bg = Arc::clone(&canceled);
        let mut streams = state.active_ai_streams.lock().await;
        if let Some(prev) = streams.remove(&stream_id) {
            prev.canceled.store(true, Ordering::Relaxed);
            prev.abort_handle.abort();
        }
        let handle = tokio::spawn(async move {
            let events_tx = st_bg.events_tx.clone();
            let sid_delta = sid_bg.clone();
            let mid_delta = mid_bg.clone();
            let canceled_delta = Arc::clone(&canceled_bg);
            let res = client
                .draft_reply_stream(
                    &detail.summary.subject,
                    detail.summary.from.display_label(),
                    &detail.text_body,
                    instruction.as_deref(),
                    output_lang.as_deref(),
                    move |delta| {
                        if canceled_delta.load(Ordering::Relaxed) {
                            return;
                        }
                        let _ = events_tx.send(DaemonEvent::AiStreamDelta {
                            stream_id: sid_delta.clone(),
                            message_id: mid_delta.clone(),
                            kind: "draft_reply".to_owned(),
                            delta,
                        });
                    },
                )
                .await;

            if canceled_bg.load(Ordering::Relaxed) {
                return;
            }
            let still_active = {
                let mut guard = st_bg.active_ai_streams.lock().await;
                if guard.get(&sid_bg).is_some_and(|entry| entry.run_id == run_id) {
                    guard.remove(&sid_bg);
                    true
                } else {
                    false
                }
            };
            if !still_active || canceled_bg.load(Ordering::Relaxed) {
                return;
            }
            match res {
                Ok((subject, body)) => {
                    let val = serde_json::to_value(AiDraftReplyResult { subject, body })
                        .unwrap_or(Value::Null);
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "draft_reply".to_owned(),
                        result: val,
                    });
                }
                Err(err) => {
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamError {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "draft_reply".to_owned(),
                        error: err.to_string(),
                        canceled: false,
                    });
                }
            }
        });
        streams.insert(
            stream_id.clone(),
            ActiveAiStream {
                run_id,
                message_id: p.message_id,
                kind: "draft_reply".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return RpcResponse::ok(
            id,
            serde_json::to_value(AiDraftReplyStreamResult {
                stream_id,
                subject: reply_subject,
            })
            .unwrap_or(Value::Null),
        );
    }

    if state.config.demo_mode {
        let is_cjk = is_cjk_output(
            output_lang.as_deref(),
            &detail.summary.subject,
            &detail.text_body,
        );
        let instr_note = p
            .instruction
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty());
        let body = if is_cjk {
            if let Some(instr) = instr_note {
                format!(
                    "你好，{}：\n\n感谢来信沟通《{}》。根据你的指示（{}），我这边已按此安排回复并跟进。\n\n祝好，",
                    detail.summary.from.display_label(),
                    detail.summary.subject,
                    instr
                )
            } else {
                format!(
                    "你好，{}：\n\n感谢来信沟通《{}》。我这边已确认没有问题，按计划推进即可。\n\n祝好，",
                    detail.summary.from.display_label(),
                    detail.summary.subject
                )
            }
        } else if let Some(instr) = instr_note {
            format!(
                "Hi {},\n\nThanks for reaching out regarding \"{}\". Following up as requested ({}).\n\nBest,",
                detail.summary.from.display_label(),
                detail.summary.subject,
                instr
            )
        } else {
            format!(
                "Hi {},\n\nThanks for reaching out regarding \"{}\". Everything looks good on my end—let's proceed as planned.\n\nBest,",
                detail.summary.from.display_label(),
                detail.summary.subject
            )
        };
        let chunks = chunk_text_for_demo(&body, 10);

        let st_bg = Arc::clone(state);
        let sid_bg = stream_id.clone();
        let mid_bg = p.message_id.clone();
        let subj_bg = reply_subject.clone();
        let run_id = crate::next_ai_stream_run_id();
        let canceled = Arc::new(AtomicBool::new(false));
        let canceled_bg = Arc::clone(&canceled);
        let mut streams = state.active_ai_streams.lock().await;
        if let Some(prev) = streams.remove(&stream_id) {
            prev.canceled.store(true, Ordering::Relaxed);
            prev.abort_handle.abort();
        }
        let handle = tokio::spawn(async move {
            for delta in chunks {
                if canceled_bg.load(Ordering::Relaxed) {
                    return;
                }
                let _ = st_bg.events_tx.send(DaemonEvent::AiStreamDelta {
                    stream_id: sid_bg.clone(),
                    message_id: mid_bg.clone(),
                    kind: "draft_reply".to_owned(),
                    delta,
                });
                tokio::time::sleep(std::time::Duration::from_millis(25)).await;
            }
            if canceled_bg.load(Ordering::Relaxed) {
                return;
            }
            let still_active = {
                let mut guard = st_bg.active_ai_streams.lock().await;
                if guard.get(&sid_bg).is_some_and(|entry| entry.run_id == run_id) {
                    guard.remove(&sid_bg);
                    true
                } else {
                    false
                }
            };
            if !still_active || canceled_bg.load(Ordering::Relaxed) {
                return;
            }
            let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
                stream_id: sid_bg,
                message_id: mid_bg,
                kind: "draft_reply".to_owned(),
                result: serde_json::to_value(AiDraftReplyResult {
                    subject: subj_bg,
                    body,
                })
                .unwrap_or(Value::Null),
            });
        });
        streams.insert(
            stream_id.clone(),
            ActiveAiStream {
                run_id,
                message_id: p.message_id,
                kind: "draft_reply".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return RpcResponse::ok(
            id,
            serde_json::to_value(AiDraftReplyStreamResult {
                stream_id,
                subject: reply_subject,
            })
            .unwrap_or(Value::Null),
        );
    }

    RpcResponse::err(
        id,
        ERR_INVALID_PARAMS,
        "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
    )
}

async fn handle_ai_cancel_stream(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiCancelStreamParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let removed = {
        let mut streams = state.active_ai_streams.lock().await;
        streams.remove(&p.stream_id)
    };
    if let Some(active) = removed {
        active.canceled.store(true, Ordering::Relaxed);
        active.abort_handle.abort();
        let _ = state.events_tx.send(DaemonEvent::AiStreamError {
            stream_id: p.stream_id,
            message_id: active.message_id,
            kind: active.kind,
            error: "Canceled".to_owned(),
            canceled: true,
        });
        RpcResponse::ok(
            id,
            serde_json::to_value(AiCancelStreamResult { canceled: true }).unwrap_or(Value::Null),
        )
    } else {
        RpcResponse::ok(
            id,
            serde_json::to_value(AiCancelStreamResult { canceled: false }).unwrap_or(Value::Null),
        )
    }
}

async fn handle_ai_rpc(
    state: &Arc<DaemonState>,
    id: &str,
    method: &str,
    params: Value,
) -> RpcResponse {
    let p: AiMessageParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let detail = match state
        .store
        .get_message_detail(p.message_id.clone(), false, true)
        .await
    {
        Ok(d) => d,
        Err(e) => return map_store_err(id, e),
    };
    let settings = state.store.get_settings().await.unwrap_or_default();
    let (cache_key, output_lang) = build_ai_cache_key_and_lang(
        method,
        &p.message_id,
        &settings,
        p.target_language.as_deref(),
        p.output_language.as_deref(),
    );
    if method != "ai.draft_reply"
        && let Ok(Some(cached)) = state.store.get_ai_cache(cache_key.clone()).await
        && let Ok(val) = serde_json::from_str::<Value>(&cached)
    {
        return RpcResponse::ok(id, val);
    }

    // If AI is configured & enabled, call real OpenAI-compatible API; in demo mode provide deterministic local fallback.
    if settings.ai.enabled {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::new(settings.ai.clone(), api_key) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
        let result_val = match method {
            "ai.summarize" => client
                .summarize(
                    &detail.summary.subject,
                    &detail.text_body,
                    output_lang.as_deref(),
                )
                .await
                .map(|r| serde_json::to_value(r).unwrap()),
            "ai.translate" => {
                let lang = p
                    .target_language
                    .unwrap_or_else(|| settings.ai.target_language.clone());
                client
                    .translate(&detail.summary.subject, &detail.text_body, &lang)
                    .await
                    .map(|(s, b)| {
                        serde_json::to_value(AiTranslateResult {
                            target_language: lang,
                            translated_subject: s,
                            translated_body: b,
                        })
                        .unwrap()
                    })
            }
            "ai.extract_todos" => client
                .extract_todos(
                    &detail.summary.subject,
                    &detail.text_body,
                    output_lang.as_deref(),
                )
                .await
                .map(|r| serde_json::to_value(r).unwrap()),
            _ => client
                .draft_reply(
                    &detail.summary.subject,
                    detail.summary.from.display_label(),
                    &detail.text_body,
                    p.instruction.as_deref(),
                    output_lang.as_deref(),
                )
                .await
                .map(|(s, b)| {
                    serde_json::to_value(AiDraftReplyResult {
                        subject: s,
                        body: b,
                    })
                    .unwrap()
                }),
        };
        return match result_val {
            Ok(v) => {
                if method != "ai.draft_reply" {
                    let _ = state
                        .store
                        .set_ai_cache(cache_key, method.to_owned(), v.to_string())
                        .await;
                }
                RpcResponse::ok(id, v)
            }
            Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
    }

    if state.config.demo_mode {
        let is_cjk = match output_lang.as_deref() {
            Some(lang) if lang.to_ascii_lowercase().starts_with("zh") => true,
            Some(_) => false,
            None => detail
                .summary
                .subject
                .chars()
                .chain(detail.text_body.chars())
                .any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
        };
        let val = match method {
            "ai.summarize" => {
                if is_cjk {
                    serde_json::to_value(plume_core::AiSummaryResult {
                        tldr: format!(
                            "摘要：《{}》：{}",
                            detail.summary.subject, detail.summary.snippet
                        ),
                        bullet_points: vec![
                            format!("发件人：{}", detail.summary.from.display_label()),
                            "在「设置 → AI 助手」配置 OpenAI 兼容接口即可启用实时大模型分析。"
                                .to_owned(),
                        ],
                    })
                    .unwrap()
                } else {
                    serde_json::to_value(plume_core::AiSummaryResult {
                        tldr: format!(
                            "Summary of \"{}\": {}",
                            detail.summary.subject, detail.summary.snippet
                        ),
                        bullet_points: vec![
                            format!("Sender: {}", detail.summary.from.display_label()),
                            "Configure your OpenAI-compatible API endpoint in Settings -> AI Assistant for live LLM analysis.".to_owned(),
                        ],
                    })
                    .unwrap()
                }
            }
            "ai.translate" => {
                let target_lang = p.target_language.unwrap_or(settings.ai.target_language);
                let prefix = if target_lang.to_lowercase().starts_with("zh") {
                    "[译文]"
                } else {
                    "[Translated]"
                };
                serde_json::to_value(AiTranslateResult {
                    target_language: target_lang,
                    translated_subject: format!("{} {}", prefix, detail.summary.subject),
                    translated_body: detail.text_body.clone(),
                })
                .unwrap()
            }
            "ai.extract_todos" => {
                if is_cjk {
                    serde_json::to_value(vec![plume_core::AiTodoItem {
                        task: format!("审阅并回复《{}》", detail.summary.subject),
                        due_hint: Some("今天 16:00".to_owned()),
                    }])
                    .unwrap()
                } else {
                    serde_json::to_value(vec![plume_core::AiTodoItem {
                        task: format!("Review & respond to \"{}\"", detail.summary.subject),
                        due_hint: Some("Today 16:00".to_owned()),
                    }])
                    .unwrap()
                }
            }
            _ => {
                let instr_note = p
                    .instruction
                    .as_deref()
                    .map(str::trim)
                    .filter(|s| !s.is_empty());
                if is_cjk {
                    let body = if let Some(instr) = instr_note {
                        format!(
                            "你好，{}：\n\n感谢来信沟通《{}》。根据你的指示（{}），我这边已按此安排回复并跟进。\n\n祝好，",
                            detail.summary.from.display_label(),
                            detail.summary.subject,
                            instr
                        )
                    } else {
                        format!(
                            "你好，{}：\n\n感谢来信沟通《{}》。我这边已确认没有问题，按计划推进即可。\n\n祝好，",
                            detail.summary.from.display_label(),
                            detail.summary.subject
                        )
                    };
                    serde_json::to_value(AiDraftReplyResult {
                        subject: format!("Re: {}", detail.summary.subject),
                        body,
                    })
                    .unwrap()
                } else {
                    let body = if let Some(instr) = instr_note {
                        format!(
                            "Hi {},\n\nThanks for reaching out regarding \"{}\". Following up as requested ({}).\n\nBest,",
                            detail.summary.from.display_label(),
                            detail.summary.subject,
                            instr
                        )
                    } else {
                        format!(
                            "Hi {},\n\nThanks for reaching out regarding \"{}\". Everything looks good on my end—let's proceed as planned.\n\nBest,",
                            detail.summary.from.display_label(),
                            detail.summary.subject
                        )
                    };
                    serde_json::to_value(AiDraftReplyResult {
                        subject: format!("Re: {}", detail.summary.subject),
                        body,
                    })
                    .unwrap()
                }
            }
        };
        return RpcResponse::ok(id, val);
    }

    RpcResponse::err(
        id,
        ERR_INVALID_PARAMS,
        "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
    )
}

#[derive(serde::Deserialize)]
#[serde(deny_unknown_fields)]
struct AiTranslateTextParams {
    #[serde(default)]
    subject: String,
    body: String,
    #[serde(default)]
    target_language: Option<String>,
}

async fn handle_ai_translate_text(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiTranslateTextParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let settings = state.store.get_settings().await.unwrap_or_default();
    let lang = p
        .target_language
        .filter(|s| !s.trim().is_empty())
        .unwrap_or_else(|| settings.ai.target_language.clone());

    if p.subject.trim().is_empty() && p.body.trim().is_empty() {
        return RpcResponse::ok(
            id,
            serde_json::to_value(AiTranslateResult {
                target_language: lang,
                translated_subject: String::new(),
                translated_body: String::new(),
            })
            .unwrap_or(Value::Null),
        );
    }

    if settings.ai.enabled {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::new(settings.ai.clone(), api_key) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
        return match client.translate(&p.subject, &p.body, &lang).await {
            Ok((translated_subject, translated_body)) => RpcResponse::ok(
                id,
                serde_json::to_value(AiTranslateResult {
                    target_language: lang,
                    translated_subject,
                    translated_body,
                })
                .unwrap_or(Value::Null),
            ),
            Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
    }

    if state.config.demo_mode {
        let prefix = if lang.to_lowercase().starts_with("zh") {
            "[译文]"
        } else {
            "[Translated]"
        };
        let translated_subject = if p.subject.trim().is_empty() {
            String::new()
        } else {
            format!("{prefix} {}", p.subject)
        };
        let translated_body = if p.body.trim().is_empty() {
            String::new()
        } else {
            format!("{prefix}\n{}", p.body)
        };
        return RpcResponse::ok(
            id,
            serde_json::to_value(AiTranslateResult {
                target_language: lang,
                translated_subject,
                translated_body,
            })
            .unwrap_or(Value::Null),
        );
    }

    RpcResponse::err(
        id,
        ERR_INVALID_PARAMS,
        "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
    )
}

pub async fn resolve_account_secret(
    state: &Arc<DaemonState>,
    cfg: &AccountConfig,
) -> Result<SecretValue, String> {
    if let Some(oauth) = &cfg.oauth {
        let provider = plume_oauth::OAuthProviderConfig::by_name(&oauth.provider)
            .map_err(|e| e.to_string())?;
        let client_secret = oauth
            .client_secret_key
            .as_ref()
            .and_then(|k| {
                state
                    .vault
                    .resolve(&SecretSource::Vault { key_id: k.clone() })
                    .ok()
            });
        let token = plume_oauth::refresh_if_needed(
            &provider,
            &oauth.client_id,
            client_secret.as_ref().map(|s| s.expose()),
            std::path::Path::new(&oauth.token_file),
            cfg.proxy.as_deref(),
        )
        .await
        .map_err(|e| e.to_string())?;
        return Ok(SecretValue::new(token.access_token));
    }
    if let Some(src) = &cfg.secret {
        return state.vault.resolve(src).map_err(|e| e.to_string());
    }
    Ok(SecretValue::new(""))
}

pub fn build_backend(
    cfg: &AccountConfig,
    secret: SecretValue,
) -> plume_core::Result<Box<dyn MailBackend>> {
    match cfg.protocol {
        AccountProtocol::ImapSmtp => Ok(Box::new(ImapBackend::new(cfg.clone(), secret))),
        AccountProtocol::GmailApi => Ok(Box::new(GmailBackend::new(cfg.clone(), secret)?)),
        AccountProtocol::MicrosoftGraph => Ok(Box::new(GraphBackend::new(cfg.clone(), secret)?)),
        AccountProtocol::Jmap => Ok(Box::new(JmapBackend::new(cfg.clone(), secret)?)),
    }
}

pub async fn sync_folder_once(
    state: &Arc<DaemonState>,
    account_id: &plume_core::AccountId,
    folder: &FolderPath,
    special_use: SpecialUse,
    limit: usize,
) -> Result<usize, String> {
    let cfg = state
        .store
        .get_account_config(account_id.clone())
        .await
        .map_err(|e| e.to_string())?;
    let secret = resolve_account_secret(state, &cfg).await?;
    let backend = build_backend(&cfg, secret).map_err(|e| e.to_string())?;
    let count_res =
        sync_folder_with_backend(state, &*backend, account_id, folder, special_use, limit).await;
    backend.close().await;
    let count = count_res?;
    let _ = state.events_tx.send(DaemonEvent::SyncProgress {
        account_id: account_id.clone(),
        folder: folder.clone(),
        synced: count,
        folder_display_name: None,
        completed_folders: Some(1),
        total_folders: Some(1),
        phase: Some("folder_done".into()),
    });
    Ok(count)
}

async fn sync_folder_with_backend(
    state: &Arc<DaemonState>,
    backend: &dyn MailBackend,
    account_id: &plume_core::AccountId,
    folder: &FolderPath,
    special_use: SpecialUse,
    limit: usize,
) -> Result<usize, String> {
    let (_, highest_uid) = state
        .store
        .get_folder_sync_cursor(account_id.clone(), folder.clone())
        .await
        .unwrap_or((None, 0));
    let delta = backend
        .sync_folder(
            folder,
            if highest_uid > 0 {
                Some(highest_uid)
            } else {
                None
            },
            limit,
        )
        .await
        .map_err(|e| e.to_string())?;

    let is_inbox =
        special_use == SpecialUse::Inbox || folder.as_str().eq_ignore_ascii_case("inbox");
    let is_initial_sync = highest_uid == 0;
    let own_account_addr = state
        .store
        .get_account_config(account_id.clone())
        .await
        .ok()
        .map(|cfg| cfg.email.address);
    let count = delta.messages.len();
    let mut new_inbox_summaries: Vec<plume_core::MessageSummary> = Vec::new();
    for m in delta.messages {
        let otp = if is_inbox {
            plume_core::extract_verification_code(m.from.display_label(), &m.subject, &m.text_body)
        } else {
            None
        };
        let msg_id = MessageId::new(format!("{}:{}:{}", account_id, folder, m.uid.0));
        let thread_id = m
            .references
            .first()
            .cloned()
            .or_else(|| m.in_reply_to.clone())
            .or_else(|| m.message_id_header.clone())
            .unwrap_or_else(|| msg_id.0.clone());
        let needs_reply = plume_core::should_mark_needs_reply(&plume_core::NeedsReplyInput {
            is_inbox,
            is_read: m.is_read,
            has_otp: otp.is_some(),
            is_automated_header: m.is_automated,
            from_addr: &m.from.address,
            from_name: m.from.name.as_deref(),
            own_account_addr: own_account_addr.as_deref(),
            subject: &m.subject,
            text_body: &m.text_body,
            html_body: m.html_body.as_deref(),
            in_reply_to: m.in_reply_to.as_deref(),
            to_count: m.to.len(),
        });
        let otp_code = otp.as_ref().map(|o| o.code.clone());
        let otp_service = otp.as_ref().and_then(|o| o.service.clone());
        let is_starred = m.is_starred || special_use == SpecialUse::Flagged;
        let is_draft = m.is_draft || special_use == SpecialUse::Drafts;
        let has_attachments = !m.attachments.is_empty();

        if is_inbox && !is_initial_sync && !m.is_read {
            new_inbox_summaries.push(plume_core::MessageSummary {
                id: msg_id.clone(),
                account_id: account_id.clone(),
                folder_path: folder.clone(),
                uid: m.uid,
                message_id_header: m.message_id_header.clone(),
                thread_id: thread_id.clone(),
                subject: m.subject.clone(),
                from: m.from.clone(),
                to: m.to.clone(),
                date_ts: m.date_ts,
                snippet: m.snippet.clone(),
                is_read: m.is_read,
                is_starred,
                is_draft,
                has_attachments,
                needs_reply,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: otp_code.clone(),
                otp_service: otp_service.clone(),
            });
        }

        let thread_id_for_followup = thread_id.clone();
        let in_reply_to_for_followup = m.in_reply_to.clone();
        let references_for_followup = m.references.clone();
        let from_addr_for_followup = m.from.address.clone();
        let date_ts_for_followup = m.date_ts;

        let input = UpsertMessageInput {
            id: msg_id.clone(),
            account_id: account_id.clone(),
            folder_path: folder.clone(),
            uid: m.uid,
            message_id_header: m.message_id_header,
            thread_id,
            in_reply_to: m.in_reply_to,
            references: m.references,
            subject: m.subject.clone(),
            from_name: m.from.name.clone(),
            from_addr: m.from.address.clone(),
            to: m.to,
            cc: m.cc,
            date_ts: m.date_ts,
            snippet: m.snippet,
            text_body: m.text_body,
            html_body: m.html_body,
            attachments: m.attachments,
            is_read: m.is_read,
            is_starred,
            is_draft,
            needs_reply,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: otp_code.clone(),
            otp_service: otp_service.clone(),
            raw_size: m.raw_size,
        };
        let _ = state.store.upsert_message(input).await;

        if is_inbox
            && let Ok(cleared_followups) = state
                .store
                .clear_follow_up_on_incoming_reply(
                    account_id.clone(),
                    thread_id_for_followup,
                    in_reply_to_for_followup,
                    references_for_followup,
                    from_addr_for_followup,
                    own_account_addr.clone(),
                    date_ts_for_followup,
                )
                .await
        {
            for cleared_id in cleared_followups {
                let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                    message_id: cleared_id,
                    account_id: account_id.clone(),
                });
            }
        }

        if let Some(code) = otp_code {
            let _ = state.events_tx.send(DaemonEvent::VerificationCodeDetected {
                record: plume_core::OtpRecord {
                    message_id: msg_id,
                    account_id: account_id.clone(),
                    code,
                    service: otp_service,
                    from: m.from,
                    subject: m.subject,
                    date_ts: m.date_ts,
                },
            });
        }
    }

    // Always persist cursor (even for empty folders where highest_uid == 0) so on-demand sync doesn't re-run on every click
    let persisted_uid_validity = delta.uid_validity.or(Some(0));
    let persisted_hi = delta.highest_uid.unwrap_or(highest_uid);
    let _ = state
        .store
        .update_folder_sync_cursor(
            account_id.clone(),
            folder.clone(),
            persisted_uid_validity,
            persisted_hi,
        )
        .await;

    if !new_inbox_summaries.is_empty() {
        new_inbox_summaries.sort_by_key(|a| std::cmp::Reverse(a.date_ts));
        for summary in new_inbox_summaries.into_iter().take(5) {
            let _ = state.events_tx.send(DaemonEvent::NewMessage {
                message: Box::new(summary),
            });
        }
    }

    Ok(count)
}

struct AccountSyncGuard {
    state: Arc<DaemonState>,
    account_id: plume_core::AccountId,
}

impl AccountSyncGuard {
    async fn try_acquire(
        state: &Arc<DaemonState>,
        account_id: &plume_core::AccountId,
    ) -> Option<Self> {
        let mut set = state.active_account_syncs.lock().await;
        if set.insert(account_id.clone()) {
            Some(Self {
                state: Arc::clone(state),
                account_id: account_id.clone(),
            })
        } else {
            None
        }
    }
}

impl Drop for AccountSyncGuard {
    fn drop(&mut self) {
        let state = Arc::clone(&self.state);
        let account_id = self.account_id.clone();
        if let Ok(mut set) = state.active_account_syncs.try_lock() {
            set.remove(&account_id);
        } else {
            tokio::spawn(async move {
                state.active_account_syncs.lock().await.remove(&account_id);
            });
        }
    }
}

/// Lightweight, unobtrusive background INBOX sync used by IMAP IDLE and periodic polling.
/// Never emits `AccountStateChanged::Syncing` or `SyncProgress` so foreground UI stays calm.
pub async fn sync_inbox_silent(
    state: &Arc<DaemonState>,
    account_id: &plume_core::AccountId,
) -> Result<usize, String> {
    let Some(_guard) = AccountSyncGuard::try_acquire(state, account_id).await else {
        return Ok(0);
    };
    let cfg = state
        .store
        .get_account_config(account_id.clone())
        .await
        .map_err(|e| e.to_string())?;
    let secret = resolve_account_secret(state, &cfg).await?;
    let backend = build_backend(&cfg, secret).map_err(|e| e.to_string())?;

    let folders = state
        .store
        .list_folders(Some(account_id.clone()))
        .await
        .unwrap_or_default();
    let inbox = if folders.is_empty() {
        FolderPath::new("INBOX")
    } else {
        resolve_special_folder(&folders, SpecialUse::Inbox)
    };

    let count_res =
        sync_folder_with_backend(state, &*backend, account_id, &inbox, SpecialUse::Inbox, 30).await;
    backend.close().await;
    let count = count_res?;
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    let _ = state
        .store
        .set_account_state(
            account_id.clone(),
            plume_core::AccountSyncState::Connected,
            Some(now),
            None,
        )
        .await;
    if count > 0 {
        emit_counts(state).await;
    }
    Ok(count)
}

/// Periodic silent calibration of secondary folders (Starred/Sent/Drafts/Trash/Custom).
pub async fn sync_secondary_folders_silent(
    state: &Arc<DaemonState>,
    account_id: &plume_core::AccountId,
) {
    let Some(_guard) = AccountSyncGuard::try_acquire(state, account_id).await else {
        return;
    };
    let Ok(cfg) = state.store.get_account_config(account_id.clone()).await else {
        return;
    };
    let Ok(secret) = resolve_account_secret(state, &cfg).await else {
        return;
    };
    let Ok(backend) = build_backend(&cfg, secret) else {
        return;
    };
    let folders = state
        .store
        .list_folders(Some(account_id.clone()))
        .await
        .unwrap_or_default();
    let inbox = resolve_special_folder(&folders, SpecialUse::Inbox);
    let mut total = 0usize;
    for f in folders
        .iter()
        .filter(|f| {
            f.path != inbox
                && matches!(
                    f.special_use,
                    SpecialUse::Custom
                        | SpecialUse::Flagged
                        | SpecialUse::Sent
                        | SpecialUse::Drafts
                        | SpecialUse::Trash
                        | SpecialUse::Archive
                )
        })
        .take(10)
    {
        if let Ok(n) =
            sync_folder_with_backend(state, &*backend, account_id, &f.path, f.special_use, 20).await
        {
            total += n;
        }
    }
    backend.close().await;
    if total > 0 {
        emit_counts(state).await;
    }
}

pub async fn sync_account_once(
    state: &Arc<DaemonState>,
    account_id: &plume_core::AccountId,
) -> Result<usize, String> {
    let _guard = AccountSyncGuard::try_acquire(state, account_id).await;
    let cfg = state
        .store
        .get_account_config(account_id.clone())
        .await
        .map_err(|e| e.to_string())?;
    let secret = resolve_account_secret(state, &cfg).await?;
    let backend = build_backend(&cfg, secret).map_err(|e| e.to_string())?;

    let _ = state
        .store
        .set_account_state(
            account_id.clone(),
            plume_core::AccountSyncState::Syncing,
            None,
            None,
        )
        .await;
    let _ = state.events_tx.send(DaemonEvent::AccountStateChanged {
        account_id: account_id.clone(),
        state: plume_core::AccountSyncState::Syncing,
        error: None,
    });
    let _ = state.events_tx.send(DaemonEvent::SyncProgress {
        account_id: account_id.clone(),
        folder: FolderPath::new(""),
        synced: 0,
        folder_display_name: None,
        completed_folders: Some(0),
        total_folders: None,
        phase: Some("starting".into()),
    });

    let folders = match backend.list_folders().await {
        Ok(f) => f,
        Err(e) => {
            backend.close().await;
            let err_msg = e.to_string();
            let _ = state
                .store
                .set_account_state(
                    account_id.clone(),
                    plume_core::AccountSyncState::Error,
                    None,
                    Some(err_msg.clone()),
                )
                .await;
            let _ = state.events_tx.send(DaemonEvent::AccountStateChanged {
                account_id: account_id.clone(),
                state: plume_core::AccountSyncState::Error,
                error: Some(err_msg.clone()),
            });
            return Err(err_msg);
        }
    };
    let _ = state
        .store
        .upsert_folders(account_id.clone(), folders.clone())
        .await;

    let inbox = resolve_special_folder(&folders, SpecialUse::Inbox);
    let inbox_display = folders
        .iter()
        .find(|f| f.path == inbox)
        .map(|f| f.display_name.clone())
        .unwrap_or_else(|| inbox.0.clone());

    // Build ordered sync plan: Inbox first, then custom labels & standard mailboxes (skip huge All Mail & Junk during bulk sync)
    let mut plan: Vec<(FolderPath, SpecialUse, String, usize)> =
        vec![(inbox.clone(), SpecialUse::Inbox, inbox_display, 50)];
    for f in folders
        .iter()
        .filter(|f| {
            f.path != inbox
                && matches!(
                    f.special_use,
                    SpecialUse::Custom
                        | SpecialUse::Flagged
                        | SpecialUse::Sent
                        | SpecialUse::Drafts
                        | SpecialUse::Trash
                        | SpecialUse::Archive
                )
        })
        .take(10)
    {
        plan.push((f.path.clone(), f.special_use, f.display_name.clone(), 30));
    }

    let total_folders = plan.len();
    let mut total_synced = 0usize;

    for (idx, (path, special_use, display_name, limit)) in plan.into_iter().enumerate() {
        let _ = state.events_tx.send(DaemonEvent::SyncProgress {
            account_id: account_id.clone(),
            folder: path.clone(),
            synced: total_synced,
            folder_display_name: Some(display_name.clone()),
            completed_folders: Some(idx),
            total_folders: Some(total_folders),
            phase: Some("syncing_folder".into()),
        });

        match sync_folder_with_backend(state, &*backend, account_id, &path, special_use, limit)
            .await
        {
            Ok(n) => {
                total_synced += n;
                if n > 0 {
                    emit_counts(state).await;
                }
            }
            Err(err) => {
                if idx == 0 {
                    backend.close().await;
                    let _ = state
                        .store
                        .set_account_state(
                            account_id.clone(),
                            plume_core::AccountSyncState::Error,
                            None,
                            Some(err.clone()),
                        )
                        .await;
                    let _ = state.events_tx.send(DaemonEvent::AccountStateChanged {
                        account_id: account_id.clone(),
                        state: plume_core::AccountSyncState::Error,
                        error: Some(err.clone()),
                    });
                    return Err(err);
                }
                tracing::warn!(
                    account_id = %account_id,
                    folder = %path,
                    error = %err,
                    "secondary folder sync failed; continuing"
                );
            }
        }

        let _ = state.events_tx.send(DaemonEvent::SyncProgress {
            account_id: account_id.clone(),
            folder: path,
            synced: total_synced,
            folder_display_name: Some(display_name),
            completed_folders: Some(idx + 1),
            total_folders: Some(total_folders),
            phase: Some("folder_done".into()),
        });
    }

    backend.close().await;
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    let _ = state
        .store
        .set_account_state(
            account_id.clone(),
            plume_core::AccountSyncState::Connected,
            Some(now),
            None,
        )
        .await;
    let _ = state.events_tx.send(DaemonEvent::SyncProgress {
        account_id: account_id.clone(),
        folder: FolderPath::new(""),
        synced: total_synced,
        folder_display_name: None,
        completed_folders: Some(total_folders),
        total_folders: Some(total_folders),
        phase: Some("finished".into()),
    });
    let _ = state.events_tx.send(DaemonEvent::AccountStateChanged {
        account_id: account_id.clone(),
        state: plume_core::AccountSyncState::Connected,
        error: None,
    });
    emit_counts(state).await;
    Ok(total_synced)
}

pub async fn emit_counts(state: &Arc<DaemonState>) {
    if let Ok((total_unread, smart_counts)) = state.store.smart_folder_counts().await {
        let _ = state.events_tx.send(DaemonEvent::CountsUpdated {
            total_unread,
            smart_counts,
        });
    }
}

async fn handle_demo_simulate_incoming(
    state: &Arc<DaemonState>,
    id: String,
    params: Value,
) -> RpcResponse {
    if !state.config.demo_mode {
        return RpcResponse::err(
            id,
            ERR_INVALID_PARAMS,
            "demo.simulate_incoming is only available in --demo mode",
        );
    }

    #[derive(serde::Deserialize)]
    struct Params {
        account_id: Option<String>,
        from_name: Option<String>,
        from_address: String,
        subject: String,
        body: String,
    }

    let p: Params = match serde_json::from_value(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e.to_string()),
    };

    let account_id = if let Some(aid) = p.account_id {
        plume_core::AccountId::new(aid)
    } else {
        let accts = state.store.list_account_infos().await.unwrap_or_default();
        match accts.first() {
            Some(a) => a.id.clone(),
            None => return RpcResponse::err(id, ERR_NOT_FOUND, "no demo account found"),
        }
    };

    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    let uid_num = ((now as u64) % 100_000 + 50_000) as u32;
    let folder = FolderPath::new("INBOX");
    let msg_id = MessageId::new(format!("{}:{}:{}", account_id, folder, uid_num));
    let from = plume_core::EmailAddress {
        name: p.from_name.clone(),
        address: p.from_address.clone(),
    };
    let otp = plume_core::extract_verification_code(from.display_label(), &p.subject, &p.body);
    let otp_code = otp.as_ref().map(|o| o.code.clone());
    let otp_service = otp.as_ref().and_then(|o| o.service.clone());
    let needs_reply = plume_core::should_mark_needs_reply(&plume_core::NeedsReplyInput {
        is_inbox: true,
        is_read: false,
        has_otp: otp.is_some(),
        is_automated_header: false,
        from_addr: &from.address,
        from_name: from.name.as_deref(),
        own_account_addr: Some("jiabin@gmail.com"),
        subject: &p.subject,
        text_body: &p.body,
        html_body: None,
        in_reply_to: None,
        to_count: 1,
    });
    let snippet: String = p
        .body
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .chars()
        .take(140)
        .collect();

    let summary = plume_core::MessageSummary {
        id: msg_id.clone(),
        account_id: account_id.clone(),
        folder_path: folder.clone(),
        uid: plume_core::MessageUid(uid_num),
        message_id_header: Some(format!("<demo-{}@plume.local>", now)),
        thread_id: msg_id.0.clone(),
        subject: p.subject.clone(),
        from: from.clone(),
        to: vec![plume_core::EmailAddress::new(None, "jiabin@gmail.com")],
        date_ts: now,
        snippet: snippet.clone(),
        is_read: false,
        is_starred: false,
        is_draft: false,
        has_attachments: false,
        needs_reply,
        snooze_until_ts: None,
        follow_up_at_ts: None,
        otp_code: otp_code.clone(),
        otp_service: otp_service.clone(),
    };

    let input = UpsertMessageInput {
        id: msg_id.clone(),
        account_id: account_id.clone(),
        folder_path: folder,
        uid: plume_core::MessageUid(uid_num),
        message_id_header: summary.message_id_header.clone(),
        thread_id: summary.thread_id.clone(),
        in_reply_to: None,
        references: Vec::new(),
        subject: p.subject.clone(),
        from_name: p.from_name,
        from_addr: p.from_address,
        to: summary.to.clone(),
        cc: Vec::new(),
        date_ts: now,
        snippet,
        text_body: p.body,
        html_body: None,
        attachments: Vec::new(),
        is_read: false,
        is_starred: false,
        is_draft: false,
        needs_reply,
        snooze_until_ts: None,
        follow_up_at_ts: None,
        otp_code: otp_code.clone(),
        otp_service: otp_service.clone(),
        raw_size: 1024,
    };

    if let Err(e) = state.store.upsert_message(input).await {
        return RpcResponse::err(id, ERR_INTERNAL, e.to_string());
    }

    if let Some(code) = otp_code.clone() {
        let _ = state
            .events_tx
            .send(DaemonEvent::VerificationCodeDetected {
                record: plume_core::OtpRecord {
                    message_id: msg_id.clone(),
                    account_id: account_id.clone(),
                    code,
                    service: otp_service,
                    from,
                    subject: p.subject,
                    date_ts: now,
                },
            });
    }

    let _ = state.events_tx.send(DaemonEvent::NewMessage {
        message: Box::new(summary.clone()),
    });
    emit_counts(state).await;

    RpcResponse::ok(
        id,
        json!({
            "message_id": msg_id.0,
            "otp_code": otp_code,
        }),
    )
}
