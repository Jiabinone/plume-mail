const DEMO_SYNC_STEP_DELAY_MS: u64 = if cfg!(test) { 1 } else { 160 };
const DEMO_AI_STREAM_CHUNK_DELAY_MS: u64 = if cfg!(test) { 2 } else { 25 };
const DEMO_AI_POLISH_CHUNK_DELAY_MS: u64 = if cfg!(test) { 2 } else { 20 };

use crate::{ActiveAiStream, DaemonState, OAuthSessionEntry, attachments, demo};
use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use plume_ai::{AiClient, detect_local_clis, parse_streaming_summary, reply_subject_for};
use plume_core::{
    AccountConfig, AccountId, AccountProtocol, AccountSyncHealth, AiAskInboxResult, AiBackend,
    AiDailyBriefingResult, AiParseSearchResult, AttachmentCategory, BriefingItem, BriefingSection,
    BriefingSectionKind, BriefingUrgency, CachePruneRequest, CachePruneResult, CalendarInvite,
    DraftRequest, FolderInfo, FolderPath, MailBackend, MailCategory, MailRule, MessageFlagsUpdate,
    MessageId, MessageSummary, MessageUid, OfflineMutationPayload, OfflineMutationStatus,
    RagEmailCandidate, RuleAction, RuleActionKind, RuleAffectedMessage, RuleCondition,
    RuleConditionField, RuleConditionOp, RuleMatchMode, SecretSource, SecretValue, SendRequest,
    SpecialUse, StructuredSearchQuery, SyncHealthReport, SyncHealthState,
    extract_calendar_blocks_from_text, extract_rag_keywords, is_generic_rag_intent_token,
    parse_calendar_invites, parse_search_query, parse_utc_date, provider_presets,
    sanitize_ask_citations, sanitize_briefing_result, validate_rule,
};
use plume_gmail::GmailBackend;
use plume_graph::GraphBackend;
use plume_imap::ImapBackend;
use plume_jmap::JmapBackend;
use plume_protocol::{
    AccountIdParams, AccountTestResult, AccountUpsertParams, AiAskInboxParams,
    AiCancelStreamParams, AiCancelStreamResult, AiClassifyMessageParams, AiClassifyMessageResult,
    AiConfigDraftParams, AiDailyBriefingParams, AiDigestSubscriptionsParams,
    AiDigestSubscriptionsResult, AiDraftReplyResult, AiDraftReplyStreamParams,
    AiDraftReplyStreamResult, AiListModelsResult, AiMessageParams, AiParseRuleParams,
    AiParseRuleResult, AiParseSearchParams, AiPolishTextStreamParams, AiPolishTextStreamResult,
    AiSubscriptionDigestItem, AiSummarizeStreamParams, AiSummarizeStreamResult, AiTranslateResult,
    AttachmentDeleteParams, AttachmentDeleteResult, AttachmentDownloadParams,
    AttachmentDownloadResult, AttachmentUploadParams, AttachmentsListParams, DaemonEvent,
    DaemonStatus, DraftSavedResult, ERR_INTERNAL, ERR_INVALID_PARAMS, ERR_METHOD_NOT_FOUND,
    ERR_NOT_FOUND, FolderSyncParams, FoldersListParams, FollowUpSetParams, LabelDeleteParams,
    LabelUpsertParams, MessageFlagsParams, MessageIdParams, MessageMoveParams, MessageReadParams,
    MessageSearchParams, MessageSetCategoryParams, MessageSetLabelsParams,
    MessagesBatchSetLabelsParams, MessagesListParams, OAuthSessionParams, OAuthSessionStatus,
    OAuthStartParams, OAuthStartResult, OfflineQueueDiscardParams, OfflineQueueRetryParams,
    OutboxCancelParams, OutboxListParams, ReplyTemplateDeleteParams, ReplyTemplateUpsertParams,
    RpcRequest, RpcResponse, RuleDeleteParams, RulePreviewParams, RuleRunParams, RuleUpsertParams,
    SavedSearchDeleteParams, SavedSearchUpsertParams, SecurityDeletePolicyParams,
    SecurityListPoliciesParams, SecurityPrivacyStatsParams, SecurityUpsertPolicyParams,
    SenderPrefAddrParams, SenderPrefResult, SenderPrefUpsertParams, SenderProfileParams,
    SenderVipSetParams, SnoozeSetParams, SubscriptionArchiveSenderParams,
    SubscriptionArchiveSenderResult, SubscriptionUnsubscribeParams, SubscriptionUnsubscribeResult,
    TempAliasCreateParams, TempAliasIdParams, ThreadMuteParams, TrustSenderParams,
    UpdateSettingsParams,
};
use plume_store::{
    EnqueueOfflineMutationInput, ListAttachmentsQuery, ListMessagesQuery, StoreError,
    UpsertMessageInput,
};
use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

fn parse_params<T: DeserializeOwned>(params: Value) -> Result<T, String> {
    let val = if params.is_null() { json!({}) } else { params };
    serde_json::from_value(val).map_err(|e| format!("invalid params: {e}"))
}

fn serialize_rpc_value<T: serde::Serialize>(value: T) -> Result<Value, String> {
    serde_json::to_value(value).map_err(|e| format!("serialize response: {e}"))
}

fn ok_serialized<T: serde::Serialize>(id: impl Into<String>, value: T) -> RpcResponse {
    let id = id.into();
    match serialize_rpc_value(value) {
        Ok(val) => RpcResponse::ok(id, val),
        Err(msg) => RpcResponse::err(id, ERR_INTERNAL, msg),
    }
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
            if let Some(f) = folders
                .iter()
                .find(|f| f.special_use == SpecialUse::Archive)
            {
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
    let trimmed = requested.as_str().trim();
    if folders.iter().any(|f| f.path.as_str() == trimmed) {
        return FolderPath::new(trimmed);
    }
    if let Some(f) = folders
        .iter()
        .find(|f| f.path.as_str().eq_ignore_ascii_case(trimmed))
    {
        return f.path.clone();
    }
    let lower = trimmed.to_ascii_lowercase();
    if lower == "archive" {
        return resolve_special_folder(folders, SpecialUse::Archive);
    }
    if lower == "trash" {
        return resolve_special_folder(folders, SpecialUse::Trash);
    }
    if lower == "inbox" {
        return resolve_special_folder(folders, SpecialUse::Inbox);
    }
    FolderPath::new(trimmed)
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
                    subscriptions: 0,
                    attachments: 0,
                    inbox_primary: 0,
                    inbox_vip: 0,
                    inbox_updates: 0,
                    inbox_promotions: 0,
                    inbox_newsletters: 0,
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
            } else if let Ok(existing) = state.store.get_account_config(p.config.id.clone()).await {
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
            let account_id = p.account_id.clone();
            let _ = state.vault.delete(&format!("account:{}", account_id));
            match state.store.delete_account(p.account_id).await {
                Ok(()) => {
                    state.remove_sync_health(&account_id);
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

            if p.flow.as_deref() == Some("device_code") {
                let challenge = match plume_oauth::start_device_code(
                    &provider,
                    &client_id,
                    proxy_opt.as_deref(),
                )
                .await
                {
                    Ok(c) => c,
                    Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
                };

                let st_bg = Arc::clone(state);
                let sid_bg = session_id.clone();
                let device_code_bg = challenge.device_code.clone();
                let interval_bg = challenge.interval;
                let expires_bg = challenge.expires_in;
                let join_handle = tokio::spawn(async move {
                    let result = async {
                        let token_set = plume_oauth::poll_device_code_token(
                            &provider,
                            &client_id,
                            &device_code_bg,
                            interval_bg,
                            expires_bg,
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

                return ok_serialized(
                    id,
                    OAuthStartResult {
                        session_id,
                        authorize_url: challenge.verification_uri.clone(),
                        redirect_uri: String::new(),
                        user_code: Some(challenge.user_code),
                        verification_uri: Some(challenge.verification_uri),
                        expires_in: Some(challenge.expires_in),
                    },
                );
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

            ok_serialized(
                id,
                OAuthStartResult {
                    session_id,
                    authorize_url,
                    redirect_uri,
                    user_code: None,
                    verification_uri: None,
                    expires_in: None,
                },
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
                if effective_cfg.secret.is_none()
                    && effective_cfg.oauth.is_none()
                    && let Ok(existing) = state.store.get_account_config(p.config.id.clone()).await
                {
                    effective_cfg.secret = existing.secret;
                    effective_cfg.oauth = existing.oauth;
                }
                match resolve_account_secret(state, &effective_cfg).await {
                    Ok(s) => s,
                    Err(e) => {
                        return ok_serialized(
                            id,
                            AccountTestResult {
                                ok: false,
                                message: format!("Secret error: {e}"),
                                folders_found: 0,
                            },
                        );
                    }
                }
            };
            match build_backend(&p.config, secret) {
                Ok(backend) => {
                    let list_res = backend.list_folders().await;
                    backend.close().await;
                    match list_res {
                        Ok(folders) => ok_serialized(
                            id,
                            AccountTestResult {
                                ok: true,
                                message: format!(
                                    "Connected successfully ({} folders)",
                                    folders.len()
                                ),
                                folders_found: folders.len(),
                            },
                        ),
                        Err(e) => ok_serialized(
                            id,
                            AccountTestResult {
                                ok: false,
                                message: e.to_string(),
                                folders_found: 0,
                            },
                        ),
                    }
                }
                Err(e) => ok_serialized(
                    id,
                    AccountTestResult {
                        ok: false,
                        message: e.to_string(),
                        folders_found: 0,
                    },
                ),
            }
        }
        "accounts.sync_now" => {
            let p: AccountIdParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if let Err(e) = state.store.get_account_config(p.account_id.clone()).await {
                return map_store_err(&id, e);
            }
            state.record_sync_started(&p.account_id);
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
                    tokio::time::sleep(std::time::Duration::from_millis(DEMO_SYNC_STEP_DELAY_MS))
                        .await;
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
                let now = time::OffsetDateTime::now_utc().unix_timestamp();
                state.record_sync_success(&p.account_id, now);
                let _ = state.events_tx.send(DaemonEvent::AccountStateChanged {
                    account_id: p.account_id,
                    state: plume_core::AccountSyncState::Connected,
                    error: None,
                });
                return RpcResponse::ok(id, json!({ "synced": 0, "demo": true }));
            }
            match sync_account_once(state, &p.account_id).await {
                Ok(n) => {
                    let now = time::OffsetDateTime::now_utc().unix_timestamp();
                    state.record_sync_success(&p.account_id, now);
                    RpcResponse::ok(id, json!({ "synced": n }))
                }
                Err(e) => {
                    state.record_sync_error(&p.account_id, e.clone());
                    RpcResponse::err(id, ERR_INTERNAL, e)
                }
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
                category_filter: p.category_filter,
                label_id: p.label_id,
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
                Ok(mut detail) => {
                    populate_calendar_invites(state, &mut detail).await;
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
            let parsed = parse_search_query(&p.query);
            let remote_query = parsed.text_terms.join(" ");
            if p.remote
                && !state.config.demo_mode
                && !remote_query.trim().is_empty()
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
                let allowed_accounts = if let Some(acct_filter) = parsed.account.as_deref() {
                    let configs = state.store.list_account_configs().await.unwrap_or_default();
                    Some(resolve_matching_account_ids(&configs, acct_filter))
                } else {
                    None
                };
                if let Ok(uids) = backend.search_remote(&folder, &remote_query, p.limit).await {
                    let mut seen = std::collections::HashSet::new();
                    let mut matched = Vec::new();
                    for uid in uids {
                        if !seen.insert(uid) {
                            continue;
                        }
                        let msg_id = MessageId::new(format!("{}:{}:{}", aid, folder, uid.0));
                        if let Ok(summary) = state.store.get_message_summary(msg_id).await
                            && (!parsed.has_structured_filters()
                                || summary_matches_structured_query(
                                    &summary,
                                    &parsed,
                                    allowed_accounts.as_deref(),
                                ))
                        {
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
                Ok(list) => {
                    RpcResponse::ok(id, serde_json::to_value(list).unwrap_or_else(|_| json!([])))
                }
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
            {
                let remote_res: Result<(), String> = async {
                    let cfg = state
                        .store
                        .get_account_config(current.account_id.clone())
                        .await
                        .map_err(|e| e.to_string())?;
                    let secret = resolve_account_secret(state, &cfg).await?;
                    let backend = build_backend(&cfg, secret).map_err(|e| e.to_string())?;
                    let res = backend
                        .set_flags(&current.folder_path, current.uid, p.flags.clone())
                        .await
                        .map_err(|e| e.to_string());
                    backend.close().await;
                    res
                }
                .await;

                if let Err(err) = remote_res {
                    tracing::warn!(
                        account_id = %current.account_id,
                        folder = %current.folder_path,
                        error = %err,
                        "remote set_flags failed; queueing offline mutation and applying local flag update"
                    );
                    enqueue_offline_mutation_and_notify(
                        state,
                        EnqueueOfflineMutationInput::new(
                            current.account_id,
                            current.id,
                            current.folder_path,
                            current.uid,
                            current.subject,
                            OfflineMutationPayload::SetFlags {
                                read: p.flags.read,
                                starred: p.flags.starred,
                            },
                            Some(err),
                        ),
                    )
                    .await;
                }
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
        "messages.set_category" => {
            let p: MessageSetCategoryParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state
                .store
                .set_message_category(
                    p.message_id,
                    p.category,
                    "manual".to_owned(),
                    p.apply_to_sender,
                    now,
                )
                .await
            {
                Ok(summary) => {
                    let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                        message_id: summary.id.clone(),
                        account_id: summary.account_id.clone(),
                    });
                    emit_counts(state).await;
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

            if !state.config.demo_mode && current.folder_path != resolved_to {
                let remote_res: Result<(), String> = async {
                    let cfg = state
                        .store
                        .get_account_config(current.account_id.clone())
                        .await
                        .map_err(|e| e.to_string())?;
                    let secret = resolve_account_secret(state, &cfg).await?;
                    let backend = build_backend(&cfg, secret).map_err(|e| e.to_string())?;
                    let res = backend
                        .move_message(&current.folder_path, &resolved_to, current.uid)
                        .await
                        .map_err(|e| e.to_string());
                    backend.close().await;
                    res
                }
                .await;

                if let Err(err) = remote_res {
                    tracing::warn!(
                        account_id = %current.account_id,
                        from = %current.folder_path,
                        to = %resolved_to,
                        error = %err,
                        "remote move_message failed; queueing offline mutation and applying local move"
                    );
                    enqueue_offline_mutation_and_notify(
                        state,
                        EnqueueOfflineMutationInput::new(
                            current.account_id,
                            current.id,
                            current.folder_path,
                            current.uid,
                            current.subject,
                            OfflineMutationPayload::MoveMessage {
                                to_folder: resolved_to.clone(),
                            },
                            Some(err),
                        ),
                    )
                    .await;
                }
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
                if !state.config.demo_mode {
                    let remote_res: Result<(), String> = async {
                        let cfg = state
                            .store
                            .get_account_config(current.account_id.clone())
                            .await
                            .map_err(|e| e.to_string())?;
                        let secret = resolve_account_secret(state, &cfg).await?;
                        let backend = build_backend(&cfg, secret).map_err(|e| e.to_string())?;
                        let res = backend
                            .move_message(&current.folder_path, &trash_folder, current.uid)
                            .await
                            .map_err(|e| e.to_string());
                        backend.close().await;
                        res
                    }
                    .await;

                    if let Err(err) = remote_res {
                        tracing::warn!(
                            account_id = %current.account_id,
                            from = %current.folder_path,
                            to = %trash_folder,
                            error = %err,
                            "remote move-to-trash failed; queueing offline mutation and applying local move"
                        );
                        enqueue_offline_mutation_and_notify(
                            state,
                            EnqueueOfflineMutationInput::new(
                                current.account_id,
                                current.id,
                                current.folder_path,
                                current.uid,
                                current.subject,
                                OfflineMutationPayload::MoveMessage {
                                    to_folder: trash_folder.clone(),
                                },
                                Some(err),
                            ),
                        )
                        .await;
                    }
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
                if !state.config.demo_mode {
                    let remote_res: Result<(), String> = async {
                        let cfg = state
                            .store
                            .get_account_config(current.account_id.clone())
                            .await
                            .map_err(|e| e.to_string())?;
                        let secret = resolve_account_secret(state, &cfg).await?;
                        let backend = build_backend(&cfg, secret).map_err(|e| e.to_string())?;
                        let res = backend
                            .delete_message(&current.folder_path, current.uid)
                            .await
                            .map_err(|e| e.to_string());
                        backend.close().await;
                        res
                    }
                    .await;

                    if let Err(err) = remote_res {
                        tracing::warn!(
                            account_id = %current.account_id,
                            folder = %current.folder_path,
                            error = %err,
                            "remote permanent delete failed; queueing offline mutation and deleting locally"
                        );
                        enqueue_offline_mutation_and_notify(
                            state,
                            EnqueueOfflineMutationInput::new(
                                current.account_id,
                                current.id,
                                current.folder_path,
                                current.uid,
                                current.subject,
                                OfflineMutationPayload::DeleteMessage,
                                Some(err),
                            ),
                        )
                        .await;
                    }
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

                let backend_res: Option<Result<Box<dyn MailBackend>, String>> =
                    if !state.config.demo_mode {
                        Some(
                            async {
                                let cfg = state
                                    .store
                                    .get_account_config(acct_id.clone())
                                    .await
                                    .map_err(|e| e.to_string())?;
                                let secret = resolve_account_secret(state, &cfg).await?;
                                build_backend(&cfg, secret).map_err(|e| e.to_string())
                            }
                            .await,
                        )
                    } else {
                        None
                    };

                if !perm_msgs.is_empty() {
                    let uids: Vec<plume_core::MessageUid> =
                        perm_msgs.iter().map(|m| m.uid).collect();
                    let remote_err = match &backend_res {
                        Some(Ok(backend)) => backend
                            .delete_messages_batch(&folder_path, &uids)
                            .await
                            .err()
                            .map(|e| e.to_string()),
                        Some(Err(err)) => Some(err.clone()),
                        None => None,
                    };
                    if let Some(err) = remote_err {
                        tracing::warn!(
                            account_id = %acct_id,
                            folder = %folder_path,
                            count = uids.len(),
                            error = %err,
                            "remote batch permanent delete failed; queueing offline mutations and deleting locally"
                        );
                        let now = time::OffsetDateTime::now_utc().unix_timestamp();
                        for msg in &perm_msgs {
                            if let Err(enqueue_err) = state
                                .store
                                .enqueue_offline_mutation(
                                    EnqueueOfflineMutationInput::new(
                                        msg.account_id.clone(),
                                        msg.id.clone(),
                                        msg.folder_path.clone(),
                                        msg.uid,
                                        msg.subject.clone(),
                                        OfflineMutationPayload::DeleteMessage,
                                        Some(err.clone()),
                                    ),
                                    now,
                                )
                                .await
                            {
                                tracing::warn!(
                                    account_id = %acct_id,
                                    message_id = %msg.id,
                                    error = %enqueue_err,
                                    "failed to enqueue offline delete mutation"
                                );
                            }
                        }
                        emit_offline_queue_updated(state).await;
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
                    let remote_err = match &backend_res {
                        Some(Ok(backend)) => backend
                            .move_messages_batch(&folder_path, &trash_folder, &uids)
                            .await
                            .err()
                            .map(|e| e.to_string()),
                        Some(Err(err)) => Some(err.clone()),
                        None => None,
                    };
                    if let Some(err) = remote_err {
                        tracing::warn!(
                            account_id = %acct_id,
                            from = %folder_path,
                            to = %trash_folder,
                            count = uids.len(),
                            error = %err,
                            "remote batch move-to-trash failed; queueing offline mutations and applying local move"
                        );
                        let now = time::OffsetDateTime::now_utc().unix_timestamp();
                        for msg in &trash_msgs {
                            if let Err(enqueue_err) = state
                                .store
                                .enqueue_offline_mutation(
                                    EnqueueOfflineMutationInput::new(
                                        msg.account_id.clone(),
                                        msg.id.clone(),
                                        msg.folder_path.clone(),
                                        msg.uid,
                                        msg.subject.clone(),
                                        OfflineMutationPayload::MoveMessage {
                                            to_folder: trash_folder.clone(),
                                        },
                                        Some(err.clone()),
                                    ),
                                    now,
                                )
                                .await
                            {
                                tracing::warn!(
                                    account_id = %acct_id,
                                    message_id = %msg.id,
                                    error = %enqueue_err,
                                    "failed to enqueue offline move-to-trash mutation"
                                );
                            }
                        }
                        emit_offline_queue_updated(state).await;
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
                if let Some(Ok(backend)) = backend_res {
                    backend.close().await;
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

                if !state.config.demo_mode && folder_path != target_folder {
                    let remote_res: Result<(), String> = async {
                        let cfg = state
                            .store
                            .get_account_config(acct_id.clone())
                            .await
                            .map_err(|e| e.to_string())?;
                        let secret = resolve_account_secret(state, &cfg).await?;
                        let backend = build_backend(&cfg, secret).map_err(|e| e.to_string())?;
                        let res = backend
                            .move_messages_batch(&folder_path, &target_folder, &uids)
                            .await
                            .map_err(|e| e.to_string());
                        backend.close().await;
                        res
                    }
                    .await;

                    if let Err(err) = remote_res {
                        tracing::warn!(
                            account_id = %acct_id,
                            from = %folder_path,
                            to = %target_folder,
                            count = uids.len(),
                            error = %err,
                            "remote batch move failed; queueing offline mutations and applying local move"
                        );
                        let now = time::OffsetDateTime::now_utc().unix_timestamp();
                        for msg in &msgs {
                            if let Err(enqueue_err) = state
                                .store
                                .enqueue_offline_mutation(
                                    EnqueueOfflineMutationInput::new(
                                        msg.account_id.clone(),
                                        msg.id.clone(),
                                        msg.folder_path.clone(),
                                        msg.uid,
                                        msg.subject.clone(),
                                        OfflineMutationPayload::MoveMessage {
                                            to_folder: target_folder.clone(),
                                        },
                                        Some(err.clone()),
                                    ),
                                    now,
                                )
                                .await
                            {
                                tracing::warn!(
                                    account_id = %acct_id,
                                    message_id = %msg.id,
                                    error = %enqueue_err,
                                    "failed to enqueue offline batch move mutation"
                                );
                            }
                        }
                        emit_offline_queue_updated(state).await;
                    }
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
                #[serde(default)]
                pinned: Option<bool>,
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
                pinned: p.pinned,
            };
            let needs_remote_sync = flags.read.is_some() || flags.starred.is_some();
            let mut total_count: usize = 0;
            for ((acct_id, folder_path), msgs) in grouped {
                let uids: Vec<plume_core::MessageUid> = msgs.iter().map(|m| m.uid).collect();
                if needs_remote_sync && !state.config.demo_mode {
                    let remote_res: Result<(), String> = async {
                        let cfg = state
                            .store
                            .get_account_config(acct_id.clone())
                            .await
                            .map_err(|e| e.to_string())?;
                        let secret = resolve_account_secret(state, &cfg).await?;
                        let backend = build_backend(&cfg, secret).map_err(|e| e.to_string())?;
                        let res = backend
                            .set_flags_batch(&folder_path, &uids, flags.clone())
                            .await
                            .map_err(|e| e.to_string());
                        backend.close().await;
                        res
                    }
                    .await;

                    if let Err(err) = remote_res {
                        tracing::warn!(
                            account_id = %acct_id,
                            folder = %folder_path,
                            count = uids.len(),
                            error = %err,
                            "remote batch set_flags failed; queueing offline mutations and applying locally"
                        );
                        let now = time::OffsetDateTime::now_utc().unix_timestamp();
                        for msg in &msgs {
                            if let Err(enqueue_err) = state
                                .store
                                .enqueue_offline_mutation(
                                    EnqueueOfflineMutationInput::new(
                                        msg.account_id.clone(),
                                        msg.id.clone(),
                                        msg.folder_path.clone(),
                                        msg.uid,
                                        msg.subject.clone(),
                                        OfflineMutationPayload::SetFlags {
                                            read: flags.read,
                                            starred: flags.starred,
                                        },
                                        Some(err.clone()),
                                    ),
                                    now,
                                )
                                .await
                            {
                                tracing::warn!(
                                    account_id = %acct_id,
                                    message_id = %msg.id,
                                    error = %enqueue_err,
                                    "failed to enqueue offline batch set_flags mutation"
                                );
                            }
                        }
                        emit_offline_queue_updated(state).await;
                    }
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
                        category_filter: None,
                        label_id: None,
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
        "attachments.upload" => {
            let p: AttachmentUploadParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if p.data_base64.len() > attachments::MAX_ATTACHMENT_BASE64_BYTES {
                return RpcResponse::err(id, ERR_INVALID_PARAMS, "attachment exceeds 25 MB limit");
            }
            let decoded = match B64.decode(p.data_base64.trim()) {
                Ok(b) => b,
                Err(e) => {
                    return RpcResponse::err(
                        id,
                        ERR_INVALID_PARAMS,
                        format!("invalid base64 attachment data: {e}"),
                    );
                }
            };
            match attachments::store_uploaded_attachment(
                &state.uploads_dir,
                &p.filename,
                p.content_type.as_deref(),
                &decoded,
            ) {
                Ok(res) => RpcResponse::ok(id, serde_json::to_value(res).unwrap_or(Value::Null)),
                Err(attachments::AttachmentStoreError::TooLarge(msg)) => {
                    RpcResponse::err(id, ERR_INVALID_PARAMS, msg)
                }
                Err(attachments::AttachmentStoreError::Io(msg)) => {
                    RpcResponse::err(id, ERR_INTERNAL, msg)
                }
            }
        }
        "attachments.delete" => {
            let p: AttachmentDeleteParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match attachments::delete_uploaded_attachment(&state.uploads_dir, &p.upload_id) {
                Ok(deleted) => RpcResponse::ok(
                    id,
                    serde_json::to_value(AttachmentDeleteResult { deleted }).unwrap_or(Value::Null),
                ),
                Err(e) => RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            }
        }
        "attachments.list" => {
            let p: AttachmentsListParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let category = match p.category.as_deref() {
                None => None,
                Some(raw) => match AttachmentCategory::parse_loose(raw) {
                    Some(AttachmentCategory::All) => None,
                    Some(cat) => Some(cat),
                    None => {
                        return RpcResponse::err(
                            id,
                            ERR_INVALID_PARAMS,
                            format!("invalid attachment category: {raw}"),
                        );
                    }
                },
            };
            let query = ListAttachmentsQuery {
                category,
                account_id: p.account_id,
                query: p.query,
                limit: p.limit.clamp(1, 200),
                offset: p.offset,
            };
            match state.store.list_attachments(query).await {
                Ok(items) => {
                    RpcResponse::ok(id, serde_json::to_value(items).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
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
                Ok(backend) => {
                    let primary_res = backend
                        .fetch_attachment(
                            &detail.summary.folder_path,
                            detail.summary.uid,
                            &p.part_id,
                        )
                        .await;
                    let final_res = match primary_res {
                        Ok(ok) => Ok(ok),
                        Err(plume_core::CoreError::NotFound(_))
                            if detail
                                .summary
                                .message_id_header
                                .as_deref()
                                .is_some_and(|s| !s.trim().is_empty()) =>
                        {
                            let msg_id_hdr =
                                detail.summary.message_id_header.as_deref().unwrap_or("");
                            let folders = state
                                .store
                                .list_folders(Some(detail.summary.account_id.clone()))
                                .await
                                .unwrap_or_default();
                            let mut fallbacks: Vec<FolderPath> = Vec::new();
                            let priority = [
                                SpecialUse::Archive,
                                SpecialUse::All,
                                SpecialUse::Inbox,
                                SpecialUse::Sent,
                            ];
                            for target in priority {
                                for f in folders.iter().filter(|f| f.special_use == target) {
                                    if f.path != detail.summary.folder_path
                                        && !fallbacks.contains(&f.path)
                                    {
                                        fallbacks.push(f.path.clone());
                                    }
                                }
                            }
                            for f in &folders {
                                if f.path != detail.summary.folder_path
                                    && !matches!(
                                        f.special_use,
                                        SpecialUse::Trash | SpecialUse::Junk | SpecialUse::Drafts
                                    )
                                    && !fallbacks.contains(&f.path)
                                {
                                    fallbacks.push(f.path.clone());
                                }
                            }
                            backend
                                .fetch_attachment_by_message_id(
                                    &detail.summary.folder_path,
                                    &fallbacks,
                                    msg_id_hdr,
                                    &p.part_id,
                                )
                                .await
                        }
                        Err(other) => Err(other),
                    };
                    backend.close().await;
                    match final_res {
                        Ok((meta, bytes)) => {
                            let size_bytes = bytes.len() as u64;
                            let data_base64 = B64.encode(&bytes);
                            // Best-effort local attachment cache write off the async worker (never affects metadata)
                            if let Some(safe_account_segment) =
                                sanitize_cache_path_segment(detail.summary.account_id.as_str())
                            {
                                let cache_account_dir =
                                    state.attachment_cache_dir().join(safe_account_segment);
                                let mut h: u64 = 0xcbf29ce484222325;
                                for &b in detail.summary.id.as_str().as_bytes() {
                                    h ^= u64::from(b);
                                    h = h.wrapping_mul(0x100000001b3);
                                }
                                h ^= u64::from(b':');
                                h = h.wrapping_mul(0x100000001b3);
                                for &b in p.part_id.as_bytes() {
                                    h ^= u64::from(b);
                                    h = h.wrapping_mul(0x100000001b3);
                                }
                                let key = format!("{h:016x}.bin");
                                let _ = tokio::task::spawn_blocking(move || {
                                    if std::fs::create_dir_all(&cache_account_dir).is_ok() {
                                        let _ = std::fs::write(cache_account_dir.join(key), &bytes);
                                    }
                                })
                                .await;
                            } else {
                                tracing::warn!(
                                    account_id = %detail.summary.account_id.as_str(),
                                    "skipping attachment cache write due to unsafe account_id path segment"
                                );
                            }
                            RpcResponse::ok(
                                id,
                                serde_json::to_value(AttachmentDownloadResult {
                                    filename: meta.filename,
                                    content_type: meta.content_type,
                                    size_bytes,
                                    data_base64,
                                })
                                .unwrap_or(Value::Null),
                            )
                        }
                        Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
                    }
                }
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

            let msg_id =
                MessageId::new(format!("{}:{}:{}", draft.account_id, drafts_folder, uid.0));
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
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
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
            let mut send_req: SendRequest = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if let Err(e) = attachments::validate_and_resolve_send_attachments(
                &state.uploads_dir,
                &mut send_req.attachments,
            ) {
                return RpcResponse::err(id, ERR_INVALID_PARAMS, e);
            }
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
                    let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                        message_id: summary.id.clone(),
                        account_id: summary.account_id.clone(),
                    });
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
                    let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                        message_id: summary.id.clone(),
                        account_id: summary.account_id.clone(),
                    });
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
                    let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                        message_id: summary.id.clone(),
                        account_id: summary.account_id.clone(),
                    });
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
                    let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                        message_id: summary.id.clone(),
                        account_id: summary.account_id.clone(),
                    });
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
            let (
                has_auto_translate,
                has_display_mode,
                has_engine,
                has_force_light_paper,
                has_default_category,
                has_is_vip,
                has_unsubscribed_at_ts,
            ) = match req.params.get("preference").and_then(Value::as_object) {
                Some(obj) => (
                    obj.contains_key("auto_translate"),
                    obj.contains_key("display_mode"),
                    obj.contains_key("engine"),
                    obj.contains_key("force_light_paper"),
                    obj.contains_key("default_category"),
                    obj.contains_key("is_vip"),
                    obj.contains_key("unsubscribed_at_ts"),
                ),
                None => (false, false, false, false, false, false, false),
            };
            let mut p: SenderPrefUpsertParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if !has_auto_translate
                || !has_display_mode
                || !has_engine
                || !has_force_light_paper
                || !has_default_category
                || !has_is_vip
                || !has_unsubscribed_at_ts
            {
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
                        if !has_default_category {
                            p.preference.default_category = existing.default_category;
                        }
                        if !has_is_vip {
                            p.preference.is_vip = existing.is_vip;
                        }
                        if !has_unsubscribed_at_ts {
                            p.preference.unsubscribed_at_ts = existing.unsubscribed_at_ts;
                        }
                    }
                    Ok(None) => {}
                    Err(e) => return map_store_err(&id, e),
                }
            }
            match state.store.upsert_sender_preference(p.preference).await {
                Ok(preference) => {
                    emit_counts(state).await;
                    RpcResponse::ok(
                        id,
                        serde_json::to_value(SenderPrefResult { preference })
                            .unwrap_or(Value::Null),
                    )
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "senders.set_vip" => {
            let p: SenderVipSetParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state
                .store
                .set_sender_vip(p.sender_addr, p.is_vip, now)
                .await
            {
                Ok(preference) => {
                    emit_counts(state).await;
                    RpcResponse::ok(
                        id,
                        serde_json::to_value(SenderPrefResult { preference })
                            .unwrap_or(Value::Null),
                    )
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "senders.profile" => {
            let p: SenderProfileParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let limit = p.recent_limit.unwrap_or(5);
            match state.store.get_sender_profile(p.sender_addr, limit).await {
                Ok(profile) => {
                    RpcResponse::ok(id, serde_json::to_value(profile).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "saved_searches.list" => match state.store.list_saved_searches().await {
            Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
            Err(e) => map_store_err(&id, e),
        },
        "saved_searches.upsert" => {
            let p: SavedSearchUpsertParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state.store.upsert_saved_search(p.saved_search, now).await {
                Ok(saved) => {
                    RpcResponse::ok(id, serde_json::to_value(saved).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "saved_searches.delete" => {
            let p: SavedSearchDeleteParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.delete_saved_search(p.id).await {
                Ok(deleted) => RpcResponse::ok(id, json!({ "deleted": deleted })),
                Err(e) => map_store_err(&id, e),
            }
        }
        "templates.list" => match state.store.list_reply_templates().await {
            Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
            Err(e) => map_store_err(&id, e),
        },
        "templates.upsert" => {
            let p: ReplyTemplateUpsertParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state.store.upsert_reply_template(p.template, now).await {
                Ok(template) => {
                    RpcResponse::ok(id, serde_json::to_value(template).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "templates.delete" => {
            let p: ReplyTemplateDeleteParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.delete_reply_template(p.id).await {
                Ok(deleted) => RpcResponse::ok(id, json!({ "deleted": deleted })),
                Err(e) => map_store_err(&id, e),
            }
        }
        "templates.record_use" => {
            let p: ReplyTemplateDeleteParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state.store.record_reply_template_use(p.id, now).await {
                Ok(template) => {
                    RpcResponse::ok(id, serde_json::to_value(template).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "labels.list" => match state.store.list_labels().await {
            Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
            Err(e) => map_store_err(&id, e),
        },
        "labels.upsert" => {
            let p: LabelUpsertParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state.store.upsert_label(p.label, now).await {
                Ok(label) => {
                    RpcResponse::ok(id, serde_json::to_value(label).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "labels.delete" => {
            let p: LabelDeleteParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.delete_label(p.id).await {
                Ok(deleted) => RpcResponse::ok(id, json!({ "deleted": deleted })),
                Err(e) => map_store_err(&id, e),
            }
        }
        "messages.set_labels" => {
            let p: MessageSetLabelsParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let prev_targets = if !state.config.demo_mode {
                capture_remote_label_sync_targets(state, std::slice::from_ref(&p.message_id)).await
            } else {
                Vec::new()
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state
                .store
                .set_message_labels(p.message_id, p.label_ids, now)
                .await
            {
                Ok(labels) => {
                    if !state.config.demo_mode && !prev_targets.is_empty() {
                        sync_labels_to_remote_best_effort(Arc::clone(state), prev_targets).await;
                    }
                    RpcResponse::ok(id, serde_json::to_value(labels).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "messages.batch_set_labels" => {
            let p: MessagesBatchSetLabelsParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let prev_targets = if !state.config.demo_mode {
                capture_remote_label_sync_targets(state, &p.message_ids).await
            } else {
                Vec::new()
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state
                .store
                .batch_set_message_labels(p.message_ids, p.add_label_ids, p.remove_label_ids, now)
                .await
            {
                Ok(count) => {
                    if !state.config.demo_mode && !prev_targets.is_empty() {
                        sync_labels_to_remote_best_effort(Arc::clone(state), prev_targets).await;
                    }
                    RpcResponse::ok(id, json!({ "updated": count }))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "threads.set_muted" => {
            let p: ThreadMuteParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state
                .store
                .set_thread_muted(p.thread_id.clone(), p.muted, now)
                .await
            {
                Ok(muted) => {
                    emit_counts(state).await;
                    RpcResponse::ok(id, json!({ "thread_id": p.thread_id, "muted": muted }))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "threads.list_muted" => match state.store.list_muted_threads().await {
            Ok(list) => {
                RpcResponse::ok(id, serde_json::to_value(list).unwrap_or_else(|_| json!([])))
            }
            Err(e) => map_store_err(&id, e),
        },
        "sender_prefs.delete" => {
            let p: SenderPrefAddrParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.delete_sender_preference(p.sender_addr).await {
                Ok(deleted) => {
                    emit_counts(state).await;
                    RpcResponse::ok(id, json!({ "deleted": deleted }))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "subscriptions.list" => {
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state.store.list_subscriptions(now).await {
                Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
                Err(e) => map_store_err(&id, e),
            }
        }
        "subscriptions.unsubscribe" => {
            handle_subscriptions_unsubscribe(state, &id, req.params).await
        }
        "subscriptions.archive_sender" => {
            handle_subscriptions_archive_sender(state, &id, req.params).await
        }
        "rules.list" => match state.store.list_mail_rules().await {
            Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
            Err(e) => map_store_err(&id, e),
        },
        "rules.upsert" => handle_rules_upsert(state, &id, req.params).await,
        "rules.delete" => handle_rules_delete(state, &id, req.params).await,
        "rules.preview" => handle_rules_preview(state, &id, req.params).await,
        "rules.run" => handle_rules_run(state, &id, req.params).await,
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
        "ai.classify_message" => handle_ai_classify_message(state, &id, req.params).await,
        "ai.digest_subscriptions" => handle_ai_digest_subscriptions(state, &id, req.params).await,
        "ai.parse_rule" => handle_ai_parse_rule(state, &id, req.params).await,
        "ai.parse_search" => handle_ai_parse_search(state, &id, req.params).await,
        "ai.daily_briefing" => handle_ai_daily_briefing(state, &id, req.params).await,
        "ai.ask_inbox" => handle_ai_ask_inbox(state, &id, req.params).await,
        "ai.summarize_stream" => handle_ai_summarize_stream(state, &id, req.params).await,
        "ai.draft_reply_stream" => handle_ai_draft_reply_stream(state, &id, req.params).await,
        "ai.polish_text_stream" => handle_ai_polish_text_stream(state, &id, req.params).await,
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
        "sync.health" => {
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            let accounts = match state.store.list_account_infos().await {
                Ok(list) => list,
                Err(e) => return map_store_err(&id, e),
            };
            let telemetry = state.sync_health_snapshot();
            let report = if state.config.demo_mode {
                demo::build_demo_sync_health(&accounts, &telemetry, now)
            } else {
                let items = accounts
                    .into_iter()
                    .map(|acct| {
                        if !acct.enabled {
                            return AccountSyncHealth {
                                account_id: acct.id,
                                display_name: acct.display_name,
                                email: acct.email.address,
                                protocol: acct.protocol,
                                state: SyncHealthState::Disabled,
                                idle_active: false,
                                last_sync_ts: acct.last_sync_ts,
                                consecutive_errors: 0,
                                backoff_secs: None,
                                next_retry_ts: None,
                                last_error: acct.last_error,
                            };
                        }
                        if let Some(live) = telemetry.get(&acct.id) {
                            let last_error = if matches!(
                                live.state,
                                SyncHealthState::Error | SyncHealthState::Backoff
                            ) {
                                live.last_error.clone().or(acct.last_error)
                            } else {
                                live.last_error.clone()
                            };
                            AccountSyncHealth {
                                account_id: acct.id,
                                display_name: acct.display_name,
                                email: acct.email.address,
                                protocol: acct.protocol,
                                state: live.state,
                                idle_active: live.idle_active,
                                last_sync_ts: live.last_sync_ts.or(acct.last_sync_ts),
                                consecutive_errors: live.consecutive_errors,
                                backoff_secs: live.backoff_secs,
                                next_retry_ts: live.next_retry_ts,
                                last_error,
                            }
                        } else {
                            let derived_state = match acct.state {
                                plume_core::AccountSyncState::Syncing => SyncHealthState::Syncing,
                                plume_core::AccountSyncState::Reconnecting => {
                                    SyncHealthState::Backoff
                                }
                                plume_core::AccountSyncState::Error => SyncHealthState::Error,
                                plume_core::AccountSyncState::Disabled => SyncHealthState::Disabled,
                                plume_core::AccountSyncState::Connected
                                | plume_core::AccountSyncState::Idle => SyncHealthState::Healthy,
                            };
                            AccountSyncHealth {
                                account_id: acct.id,
                                display_name: acct.display_name,
                                email: acct.email.address,
                                protocol: acct.protocol,
                                state: derived_state,
                                idle_active: false,
                                last_sync_ts: acct.last_sync_ts,
                                consecutive_errors: u32::from(acct.last_error.is_some()),
                                backoff_secs: None,
                                next_retry_ts: None,
                                last_error: acct.last_error,
                            }
                        }
                    })
                    .collect();
                SyncHealthReport {
                    generated_at_ts: now,
                    accounts: items,
                }
            };
            RpcResponse::ok(id, serde_json::to_value(report).unwrap_or(Value::Null))
        }
        "offline_queue.list" => match state.store.list_offline_mutations().await {
            Ok(snapshot) => {
                RpcResponse::ok(id, serde_json::to_value(snapshot).unwrap_or(Value::Null))
            }
            Err(e) => map_store_err(&id, e),
        },
        "offline_queue.retry_now" => {
            let p: OfflineQueueRetryParams = if req.params.is_null() {
                OfflineQueueRetryParams::default()
            } else {
                match parse_params(req.params) {
                    Ok(v) => v,
                    Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
                }
            };
            let _queue_guard = state.offline_queue_lock.lock().await;
            let now = time::OffsetDateTime::now_utc().unix_timestamp();

            if state.config.demo_mode {
                let targets: Vec<plume_core::OfflineMutationItem> = if let Some(mid) = p.mutation_id
                {
                    match state.store.get_offline_mutation(mid).await {
                        Ok(Some(item)) => vec![item],
                        Ok(None) => Vec::new(),
                        Err(e) => return map_store_err(&id, e),
                    }
                } else {
                    match state.store.list_offline_mutations().await {
                        Ok(snap) => snap.items,
                        Err(e) => return map_store_err(&id, e),
                    }
                };

                for item in targets {
                    match item.status {
                        OfflineMutationStatus::Pending | OfflineMutationStatus::Retrying => {
                            if let Err(err) = state
                                .store
                                .complete_offline_mutation(item.id.clone(), None)
                                .await
                            {
                                tracing::warn!(
                                    mutation_id = %item.id,
                                    error = %err,
                                    "failed to complete demo offline mutation"
                                );
                            }
                        }
                        OfflineMutationStatus::Failed => {
                            // Transition failed demo item back into pending retry so users/QA
                            // observe the recovery state transition; a subsequent retry completes it.
                            let item_id = item.id.clone();
                            if let Err(err) = state
                                .store
                                .enqueue_offline_mutation(
                                    EnqueueOfflineMutationInput {
                                        id: Some(item.id),
                                        account_id: item.account_id,
                                        message_id: item.message_id,
                                        folder_path: item.folder_path,
                                        uid: item.uid,
                                        subject: item.subject,
                                        payload: item.payload,
                                        status: Some(OfflineMutationStatus::Pending),
                                        attempts: Some(0),
                                        max_attempts: Some(item.max_attempts),
                                        next_retry_ts: Some(now + 15),
                                        last_error: None,
                                    },
                                    now,
                                )
                                .await
                            {
                                tracing::warn!(
                                    mutation_id = %item_id,
                                    error = %err,
                                    "failed to re-enqueue demo offline mutation"
                                );
                            }
                        }
                    }
                }

                match state.store.list_offline_mutations().await {
                    Ok(snapshot) => {
                        let _ = state.events_tx.send(DaemonEvent::OfflineQueueUpdated {
                            snapshot: snapshot.clone(),
                        });
                        RpcResponse::ok(id, serde_json::to_value(snapshot).unwrap_or(Value::Null))
                    }
                    Err(e) => map_store_err(&id, e),
                }
            } else {
                // Recover lease-expired 'retrying' items (> 5 min stale) before force-retrying.
                let stale_cutoff = now.saturating_sub(300);
                if let Err(err) = state
                    .store
                    .requeue_stale_retrying_mutations(Some(stale_cutoff), now)
                    .await
                {
                    tracing::warn!(
                        error = %err,
                        "failed to requeue stale retrying mutations during retry_now"
                    );
                }

                let mut items = match state
                    .store
                    .force_retry_offline_mutations(p.mutation_id, now)
                    .await
                {
                    Ok(list) => list,
                    Err(e) => return map_store_err(&id, e),
                };

                const RETRY_NOW_INLINE_LIMIT: usize = 20;
                let overflow = if items.len() > RETRY_NOW_INLINE_LIMIT {
                    items.split_off(RETRY_NOW_INLINE_LIMIT)
                } else {
                    Vec::new()
                };

                replay_offline_mutation_batch(state, items).await;

                if !overflow.is_empty() {
                    drop(spawn_overflow_offline_mutation_replay(
                        Arc::clone(state),
                        overflow,
                    ));
                }

                match state.store.list_offline_mutations().await {
                    Ok(snapshot) => {
                        let _ = state.events_tx.send(DaemonEvent::OfflineQueueUpdated {
                            snapshot: snapshot.clone(),
                        });
                        RpcResponse::ok(id, serde_json::to_value(snapshot).unwrap_or(Value::Null))
                    }
                    Err(e) => map_store_err(&id, e),
                }
            }
        }
        "offline_queue.discard" => {
            let p: OfflineQueueDiscardParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if let Err(e) = state.store.discard_offline_mutation(p.mutation_id).await {
                return map_store_err(&id, e);
            }
            match state.store.list_offline_mutations().await {
                Ok(snapshot) => {
                    let _ = state.events_tx.send(DaemonEvent::OfflineQueueUpdated {
                        snapshot: snapshot.clone(),
                    });
                    RpcResponse::ok(id, serde_json::to_value(snapshot).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "storage.stats" => {
            let db_path = state.db_path();
            let cache_dir = state.attachment_cache_dir();
            match state
                .store
                .compute_storage_breakdown(Some(db_path), Some(cache_dir))
                .await
            {
                Ok(stats) => {
                    RpcResponse::ok(id, serde_json::to_value(stats).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "storage.prune_cache" => {
            let p: CachePruneRequest = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if let Err(msg) = p.validate() {
                return RpcResponse::err(id, ERR_INVALID_PARAMS, msg);
            }
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            let (pruned_attachments, reclaimed_attachment_bytes) = if p.should_prune_attachments() {
                let cache_dir = state.attachment_cache_dir();
                let older_than_days = p.effective_older_than_days();
                match tokio::task::spawn_blocking(move || {
                    plume_store::ops::prune_attachment_cache(&cache_dir, older_than_days, now)
                })
                .await
                {
                    Ok(Ok(res)) => res,
                    Ok(Err(e)) => return map_store_err(&id, e),
                    Err(e) => {
                        return RpcResponse::err(
                            id,
                            ERR_INTERNAL,
                            format!("attachment cache prune task failed: {e}"),
                        );
                    }
                }
            } else {
                (0, 0)
            };

            let (cleared_ai_entries, reclaimed_ai_bytes) = if p.should_clear_ai_cache() {
                match state.store.clear_ai_cache().await {
                    Ok(res) => res,
                    Err(e) => return map_store_err(&id, e),
                }
            } else {
                (0, 0)
            };

            let result = CachePruneResult {
                pruned_attachments,
                reclaimed_attachment_bytes,
                cleared_ai_entries,
                reclaimed_ai_bytes,
                total_reclaimed_bytes: reclaimed_attachment_bytes
                    .saturating_add(reclaimed_ai_bytes),
            };
            RpcResponse::ok(id, serde_json::to_value(result).unwrap_or(Value::Null))
        }
        "storage.vacuum" => {
            let db_path = state.db_path();
            match state.store.vacuum_database(Some(db_path)).await {
                Ok(res) => RpcResponse::ok(id, serde_json::to_value(res).unwrap_or(Value::Null)),
                Err(e) => map_store_err(&id, e),
            }
        }
        "security.list_policies" => {
            let p: SecurityListPoliciesParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.list_domain_policies(p.level).await {
                Ok(policies) => {
                    RpcResponse::ok(id, serde_json::to_value(policies).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "security.upsert_policy" => {
            let p: SecurityUpsertPolicyParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state
                .store
                .upsert_domain_policy(p.domain, p.level, p.note, now)
                .await
            {
                Ok(policy) => {
                    RpcResponse::ok(id, serde_json::to_value(policy).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "security.delete_policy" => {
            let p: SecurityDeletePolicyParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.delete_domain_policy(p.domain).await {
                Ok(deleted) => RpcResponse::ok(id, json!({ "deleted": deleted })),
                Err(e) => map_store_err(&id, e),
            }
        }
        "security.privacy_stats" => {
            let p: SecurityPrivacyStatsParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let limit = p.top_limit.unwrap_or(8);
            match state.store.get_privacy_shield_stats(limit).await {
                Ok(stats) => {
                    RpcResponse::ok(id, serde_json::to_value(stats).unwrap_or(Value::Null))
                }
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
                if guard
                    .get(&sid_bg)
                    .is_some_and(|entry| entry.run_id == run_id)
                {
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
                tokio::time::sleep(std::time::Duration::from_millis(
                    DEMO_AI_STREAM_CHUNK_DELAY_MS,
                ))
                .await;
            }
            if canceled_bg.load(Ordering::Relaxed) {
                return;
            }
            let still_active = {
                let mut guard = st_bg.active_ai_streams.lock().await;
                if guard
                    .get(&sid_bg)
                    .is_some_and(|entry| entry.run_id == run_id)
                {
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
                if guard
                    .get(&sid_bg)
                    .is_some_and(|entry| entry.run_id == run_id)
                {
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
                tokio::time::sleep(std::time::Duration::from_millis(
                    DEMO_AI_STREAM_CHUNK_DELAY_MS,
                ))
                .await;
            }
            if canceled_bg.load(Ordering::Relaxed) {
                return;
            }
            let still_active = {
                let mut guard = st_bg.active_ai_streams.lock().await;
                if guard
                    .get(&sid_bg)
                    .is_some_and(|entry| entry.run_id == run_id)
                {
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

async fn handle_ai_polish_text_stream(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiPolishTextStreamParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let should_polish_subject = p.include_subject && !p.subject.trim().is_empty();
    if p.body.trim().is_empty() && !should_polish_subject {
        return RpcResponse::err(
            id,
            ERR_INVALID_PARAMS,
            "Draft body or subject is empty; nothing to polish.",
        );
    }

    let stream_id = resolve_stream_id(p.stream_id);
    let settings = state.store.get_settings().await.unwrap_or_default();
    let msg_marker = MessageId("compose:polish".to_owned());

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
        let mid_bg = msg_marker.clone();
        let subject = p.subject.clone();
        let body = p.body.clone();
        let style = p.style.clone();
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
                .polish_text_stream(
                    &subject,
                    &body,
                    &style,
                    should_polish_subject,
                    move |delta| {
                        if canceled_delta.load(Ordering::Relaxed) {
                            return;
                        }
                        let _ = events_tx.send(DaemonEvent::AiStreamDelta {
                            stream_id: sid_delta.clone(),
                            message_id: mid_delta.clone(),
                            kind: "polish_text".to_owned(),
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
                if guard
                    .get(&sid_bg)
                    .is_some_and(|entry| entry.run_id == run_id)
                {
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
                Ok((polished_subject, polished_body)) => {
                    let val = serde_json::to_value(AiDraftReplyResult {
                        subject: polished_subject,
                        body: polished_body,
                    })
                    .unwrap_or(Value::Null);
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "polish_text".to_owned(),
                        result: val,
                    });
                }
                Err(err) => {
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamError {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "polish_text".to_owned(),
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
                message_id: msg_marker,
                kind: "polish_text".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return RpcResponse::ok(
            id,
            serde_json::to_value(AiPolishTextStreamResult { stream_id }).unwrap_or(Value::Null),
        );
    }

    if state.config.demo_mode {
        let is_cjk = is_cjk_output(None, &p.subject, &p.body);
        let style_key = p.style.trim().to_ascii_lowercase();
        let (demo_subject, demo_body) = demo_polished_draft(
            &p.subject,
            &p.body,
            &style_key,
            should_polish_subject,
            is_cjk,
        );
        let stream_payload = if should_polish_subject && !demo_subject.trim().is_empty() {
            format!("SUBJECT: {demo_subject}\n---\n{demo_body}")
        } else {
            demo_body.clone()
        };
        let chunks = chunk_text_for_demo(&stream_payload, 12);

        let st_bg = Arc::clone(state);
        let sid_bg = stream_id.clone();
        let mid_bg = msg_marker.clone();
        let subj_bg = demo_subject.clone();
        let body_bg = demo_body.clone();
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
                    kind: "polish_text".to_owned(),
                    delta,
                });
                tokio::time::sleep(std::time::Duration::from_millis(
                    DEMO_AI_POLISH_CHUNK_DELAY_MS,
                ))
                .await;
            }
            if canceled_bg.load(Ordering::Relaxed) {
                return;
            }
            let still_active = {
                let mut guard = st_bg.active_ai_streams.lock().await;
                if guard
                    .get(&sid_bg)
                    .is_some_and(|entry| entry.run_id == run_id)
                {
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
                kind: "polish_text".to_owned(),
                result: serde_json::to_value(AiDraftReplyResult {
                    subject: subj_bg,
                    body: body_bg,
                })
                .unwrap_or(Value::Null),
            });
        });
        streams.insert(
            stream_id.clone(),
            ActiveAiStream {
                run_id,
                message_id: msg_marker,
                kind: "polish_text".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return RpcResponse::ok(
            id,
            serde_json::to_value(AiPolishTextStreamResult { stream_id }).unwrap_or(Value::Null),
        );
    }

    RpcResponse::err(
        id,
        ERR_INVALID_PARAMS,
        "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
    )
}

fn demo_polished_draft(
    subject: &str,
    body: &str,
    style: &str,
    include_subject: bool,
    is_cjk: bool,
) -> (String, String) {
    let trimmed_subj = subject.trim();
    let trimmed_body = body.trim();
    if is_cjk {
        let polished_subj = if !include_subject || trimmed_subj.is_empty() {
            trimmed_subj.to_owned()
        } else {
            match style {
                "professional" => format!("【时间确认】{trimmed_subj}"),
                "concise" => trimmed_subj
                    .replace("关于", "")
                    .replace("的时间确认", "时间确认"),
                "polite" => format!("烦请确认：{trimmed_subj}"),
                _ => trimmed_subj.to_owned(),
            }
        };
        let polished_body = match style {
            "professional" => "Alex 您好：\n\n感谢您昨日在电话中同步最新进展。我们已完成下周二上午 10:00 产品发布评审会的议程整理，并附上最终版测试清单供会前查阅。\n\n如上述时间方便，烦请回复确认；若需调整至周三下午，我们也可随时配合协调。\n\n顺颂商祺，\nJiabin".to_owned(),
            "concise" => "Alex 你好：\n\n下周二上午 10:00 产品发布评审议程与最终测试清单已备好。请确认该时间是否合适；如需改期至周三下午请告知。\n\n祝好，\nJiabin".to_owned(),
            "polite" => "Alex 你好：\n\n非常感谢昨天电话中的细致同步！这边已整理好下周二上午 10:00 的产品发布评审议程，并随信附上最终版测试清单。\n\n不知道这个时间你是否方便？如果周三下午更合适，我们也可以灵活配合调整，辛苦回复告知即可。\n\n祝好，\nJiabin".to_owned(),
            _ => {
                if trimmed_body.contains("10:00") {
                    "Alex 你好，\n\n感谢昨天电话同步最新进展。下周二上午 10:00 的产品发布评审议程已整理完毕，随信附上最终版测试清单。\n\n如该时间方便，请回复确认；若需改至周三下午，我们也可配合调整。\n\n祝好，\nJiabin".to_owned()
                } else {
                    format!("{trimmed_body}\n\n（已完成表达润色，保留原有核心信息。）")
                }
            }
        };
        (polished_subj, polished_body)
    } else {
        let polished_subj = if !include_subject || trimmed_subj.is_empty() {
            trimmed_subj.to_owned()
        } else {
            match style {
                "professional" => format!("Confirmation: {trimmed_subj}"),
                "concise" => trimmed_subj.replace("Confirming ", ""),
                "polite" => format!("Quick check-in: {trimmed_subj}"),
                _ => trimmed_subj.to_owned(),
            }
        };
        let polished_body = match style {
            "professional" => "Hi Alex,\n\nThank you for the update on yesterday's call. We have finalized the agenda for Tuesday's 10:00 AM product launch review and attached the final release checklist for your review.\n\nPlease confirm if this slot works for you, or let us know if Wednesday afternoon would be preferable.\n\nBest regards,\nJiabin".to_owned(),
            "concise" => "Hi Alex,\n\nTuesday's 10:00 AM launch review agenda and final release checklist are ready. Please confirm if this time works, or let me know if Wednesday afternoon is better.\n\nBest,\nJiabin".to_owned(),
            "polite" => "Hi Alex,\n\nThanks so much for walking us through the latest progress yesterday! We've put together the agenda for Tuesday's 10:00 AM product launch review along with the final release checklist.\n\nWould that time still work on your end? If Wednesday afternoon is easier for you, we're happy to shift things around.\n\nWarm regards,\nJiabin".to_owned(),
            _ => {
                if trimmed_body.contains("10:00") {
                    "Hi Alex,\n\nThanks for the update on yesterday's call. We've finalized the agenda for Tuesday's 10:00 AM product launch review and included the final release checklist.\n\nPlease let us know if that time works for you, or if Wednesday afternoon would be better.\n\nBest regards,\nJiabin".to_owned()
                } else {
                    trimmed_body.to_owned()
                }
            }
        };
        (polished_subj, polished_body)
    }
}

async fn handle_ai_cancel_stream(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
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
                .map_err(|e| e.to_string())
                .and_then(serialize_rpc_value),
            "ai.translate" => {
                let lang = p
                    .target_language
                    .unwrap_or_else(|| settings.ai.target_language.clone());
                client
                    .translate(&detail.summary.subject, &detail.text_body, &lang)
                    .await
                    .map_err(|e| e.to_string())
                    .and_then(|(s, b)| {
                        serialize_rpc_value(AiTranslateResult {
                            target_language: lang,
                            translated_subject: s,
                            translated_body: b,
                        })
                    })
            }
            "ai.extract_todos" => client
                .extract_todos(
                    &detail.summary.subject,
                    &detail.text_body,
                    output_lang.as_deref(),
                )
                .await
                .map_err(|e| e.to_string())
                .and_then(serialize_rpc_value),
            _ => client
                .draft_reply(
                    &detail.summary.subject,
                    detail.summary.from.display_label(),
                    &detail.text_body,
                    p.instruction.as_deref(),
                    output_lang.as_deref(),
                )
                .await
                .map_err(|e| e.to_string())
                .and_then(|(s, b)| {
                    serialize_rpc_value(AiDraftReplyResult {
                        subject: s,
                        body: b,
                    })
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
            Err(e) => RpcResponse::err(id, ERR_INTERNAL, e),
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
        return match method {
            "ai.summarize" => {
                if is_cjk {
                    ok_serialized(
                        id,
                        plume_core::AiSummaryResult {
                            tldr: format!(
                                "摘要：《{}》：{}",
                                detail.summary.subject, detail.summary.snippet
                            ),
                            bullet_points: vec![
                                format!("发件人：{}", detail.summary.from.display_label()),
                                "在「设置 → AI 助手」配置 OpenAI 兼容接口即可启用实时大模型分析。"
                                    .to_owned(),
                            ],
                        },
                    )
                } else {
                    ok_serialized(
                        id,
                        plume_core::AiSummaryResult {
                            tldr: format!(
                                "Summary of \"{}\": {}",
                                detail.summary.subject, detail.summary.snippet
                            ),
                            bullet_points: vec![
                                format!("Sender: {}", detail.summary.from.display_label()),
                                "Configure your OpenAI-compatible API endpoint in Settings -> AI Assistant for live LLM analysis.".to_owned(),
                            ],
                        },
                    )
                }
            }
            "ai.translate" => {
                let target_lang = p.target_language.unwrap_or(settings.ai.target_language);
                let prefix = if target_lang.to_lowercase().starts_with("zh") {
                    "[译文]"
                } else {
                    "[Translated]"
                };
                ok_serialized(
                    id,
                    AiTranslateResult {
                        target_language: target_lang,
                        translated_subject: format!("{} {}", prefix, detail.summary.subject),
                        translated_body: detail.text_body.clone(),
                    },
                )
            }
            "ai.extract_todos" => {
                if is_cjk {
                    ok_serialized(
                        id,
                        vec![plume_core::AiTodoItem {
                            task: format!("审阅并回复《{}》", detail.summary.subject),
                            due_hint: Some("今天 16:00".to_owned()),
                        }],
                    )
                } else {
                    ok_serialized(
                        id,
                        vec![plume_core::AiTodoItem {
                            task: format!("Review & respond to \"{}\"", detail.summary.subject),
                            due_hint: Some("Today 16:00".to_owned()),
                        }],
                    )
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
                    ok_serialized(
                        id,
                        AiDraftReplyResult {
                            subject: format!("Re: {}", detail.summary.subject),
                            body,
                        },
                    )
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
                    ok_serialized(
                        id,
                        AiDraftReplyResult {
                            subject: format!("Re: {}", detail.summary.subject),
                            body,
                        },
                    )
                }
            }
        };
    }

    RpcResponse::err(
        id,
        ERR_INVALID_PARAMS,
        "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
    )
}

async fn handle_ai_classify_message(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiClassifyMessageParams = match parse_params(params) {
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
    let output_lang = settings
        .ai
        .resolved_output_language(p.output_language.as_deref());
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    let effective_body = if detail.text_body.trim().is_empty() {
        detail.summary.snippet.as_str()
    } else {
        detail.text_body.as_str()
    };

    let (category, reason) = if settings.ai.enabled {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::new(settings.ai.clone(), api_key) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
        match client
            .classify_message(
                &detail.summary.subject,
                detail.summary.from.display_label(),
                effective_body,
                output_lang.as_deref(),
            )
            .await
        {
            Ok(cls) => (cls.category, cls.reason),
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        }
    } else if state.config.demo_mode {
        let own_addr = state
            .store
            .get_account_config(detail.summary.account_id.clone())
            .await
            .ok()
            .map(|c| c.email.address);
        let triage = plume_core::classify_message(&plume_core::TriageInput {
            has_otp: detail.summary.otp_code.is_some(),
            is_automated_header: false,
            has_list_unsubscribe: false,
            from_addr: &detail.summary.from.address,
            from_name: detail.summary.from.name.as_deref(),
            own_account_addr: own_addr.as_deref(),
            subject: &detail.summary.subject,
            text_body: effective_body,
            html_body: detail.html_body.as_deref(),
            in_reply_to: detail.in_reply_to.as_deref(),
            to_count: detail.summary.to.len(),
        });
        let is_cjk = is_cjk_output(
            output_lang.as_deref(),
            &detail.summary.subject,
            effective_body,
        );
        let demo_reason = match (triage.category, is_cjk) {
            (MailCategory::Promotions, true) => {
                "包含优惠活动、折扣促销或商业推广特征，归类为推广广告。"
            }
            (MailCategory::Promotions, false) => {
                "Detected promotional campaign, discount offer, or marketing outreach."
            }
            (MailCategory::Newsletters, true) => {
                "属于周期性订阅通讯、精选摘要或邮件列表内容，归类为订阅简报。"
            }
            (MailCategory::Newsletters, false) => {
                "Identified as a recurring editorial digest or subscribed newsletter."
            }
            (MailCategory::Updates, true) => {
                "属于自动化交易回执、账单通知或系统状态更新，归类为动态通知。"
            }
            (MailCategory::Updates, false) => {
                "Automated transactional receipt, account notice, or system update."
            }
            (MailCategory::Primary, true) => {
                "属于直接人工沟通或重要安全验证邮件，保留在聚焦收件箱。"
            }
            (MailCategory::Primary, false) => {
                "Direct human correspondence or important security notice kept in Focused."
            }
        };
        (triage.category, demo_reason.to_owned())
    } else {
        return RpcResponse::err(
            id,
            ERR_INVALID_PARAMS,
            "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
        );
    };

    match state
        .store
        .set_message_category(p.message_id, category, "ai".to_owned(), false, now)
        .await
    {
        Ok(summary) => {
            let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                message_id: summary.id.clone(),
                account_id: summary.account_id.clone(),
            });
            emit_counts(state).await;
            RpcResponse::ok(
                id,
                serde_json::to_value(AiClassifyMessageResult {
                    message: summary,
                    category,
                    reason,
                })
                .unwrap_or(Value::Null),
            )
        }
        Err(e) => map_store_err(id, e),
    }
}

async fn handle_ai_digest_subscriptions(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiDigestSubscriptionsParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    let mut candidates = state
        .store
        .list_messages(ListMessagesQuery {
            smart_folder: Some(plume_core::SmartFolder::UnifiedInbox),
            account_id: None,
            folder: None,
            unread_only: true,
            sender: None,
            category_filter: Some("newsletters".to_owned()),
            label_id: None,
            limit: 8,
            offset: 0,
        })
        .await
        .unwrap_or_default();

    if candidates.len() < 8 {
        let remaining = 8 - candidates.len();
        let seen_ids: std::collections::HashSet<String> =
            candidates.iter().map(|m| m.id.0.clone()).collect();
        let promos = state
            .store
            .list_messages(ListMessagesQuery {
                smart_folder: Some(plume_core::SmartFolder::UnifiedInbox),
                account_id: None,
                folder: None,
                unread_only: true,
                sender: None,
                category_filter: Some("promotions".to_owned()),
                label_id: None,
                limit: remaining,
                offset: 0,
            })
            .await
            .unwrap_or_default();
        for msg in promos {
            if !seen_ids.contains(&msg.id.0) && candidates.len() < 8 {
                candidates.push(msg);
            }
        }
    }

    if candidates.is_empty() {
        return RpcResponse::ok(
            id,
            serde_json::to_value(AiDigestSubscriptionsResult {
                headline: String::new(),
                items: Vec::new(),
                generated_at_ts: now,
            })
            .unwrap_or(Value::Null),
        );
    }

    let settings = state.store.get_settings().await.unwrap_or_default();
    let output_lang = settings
        .ai
        .resolved_output_language(p.output_language.as_deref());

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

        let sender_labels: Vec<String> = candidates
            .iter()
            .map(|m| m.from.display_label().to_owned())
            .collect();
        let inputs: Vec<plume_ai::SubscriptionDigestInput<'_>> = candidates
            .iter()
            .zip(sender_labels.iter())
            .map(|(m, sender_name)| plume_ai::SubscriptionDigestInput {
                message_id: m.id.as_str(),
                sender_name: sender_name.as_str(),
                subject: m.subject.as_str(),
                snippet: m.snippet.as_str(),
            })
            .collect();

        return match client
            .digest_subscriptions(&inputs, output_lang.as_deref())
            .await
        {
            Ok(out) => {
                let items = out
                    .items
                    .into_iter()
                    .map(|item| AiSubscriptionDigestItem {
                        message_id: MessageId::new(item.message_id),
                        sender_name: item.sender_name,
                        subject: item.subject,
                        takeaway: item.takeaway,
                    })
                    .collect();
                RpcResponse::ok(
                    id,
                    serde_json::to_value(AiDigestSubscriptionsResult {
                        headline: out.headline,
                        items,
                        generated_at_ts: now,
                    })
                    .unwrap_or(Value::Null),
                )
            }
            Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
    }

    if state.config.demo_mode {
        let combined_subjects: String = candidates
            .iter()
            .map(|m| m.subject.as_str())
            .collect::<Vec<_>>()
            .join(" ");
        let combined_snippets: String = candidates
            .iter()
            .map(|m| m.snippet.as_str())
            .collect::<Vec<_>>()
            .join(" ");
        let is_cjk = is_cjk_output(
            output_lang.as_deref(),
            &combined_subjects,
            &combined_snippets,
        );
        let count = candidates.len();
        let headline = if is_cjk {
            format!("今日 {count} 封未读订阅与通讯核心速览")
        } else {
            format!("Editorial digest of {count} unread subscriptions")
        };
        let items = candidates
            .into_iter()
            .map(|m| {
                let sender_name = m.from.display_label().to_owned();
                let snippet_clean = m.snippet.trim();
                let takeaway = if !snippet_clean.is_empty() {
                    let truncated: String = snippet_clean.chars().take(120).collect();
                    if is_cjk {
                        format!("重点：{truncated}")
                    } else {
                        truncated
                    }
                } else if is_cjk {
                    format!("来自 {sender_name} 的最新一期《{}》。", m.subject)
                } else {
                    format!("Latest issue \"{}\" from {sender_name}.", m.subject)
                };
                AiSubscriptionDigestItem {
                    message_id: m.id,
                    sender_name,
                    subject: m.subject,
                    takeaway,
                }
            })
            .collect();
        return RpcResponse::ok(
            id,
            serde_json::to_value(AiDigestSubscriptionsResult {
                headline,
                items,
                generated_at_ts: now,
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
        let client_secret = oauth.client_secret_key.as_ref().and_then(|k| {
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

pub(crate) async fn sync_folder_with_backend(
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
    let account_folders = if is_inbox && !is_initial_sync {
        state
            .store
            .list_folders(Some(account_id.clone()))
            .await
            .unwrap_or_default()
    } else {
        Vec::new()
    };
    let ai_otp_config = if is_inbox && !is_initial_sync && !state.config.demo_mode {
        let settings = state.store.get_settings().await.unwrap_or_default();
        if settings.ai.enabled {
            let api_key = settings
                .ai
                .api_key_vault_id
                .as_deref()
                .and_then(|k| state.vault.get(k).ok());
            Some((settings.ai, api_key))
        } else {
            None
        }
    } else {
        None
    };
    let mut ai_otp_fallback_spawned = 0usize;
    let count = delta.messages.len();
    let mut new_inbox_summaries: Vec<plume_core::MessageSummary> = Vec::new();
    for m in delta.messages {
        let otp_outcome = if is_inbox {
            Some(plume_core::extract_verification_code_rich(
                &plume_core::OtpExtractionInput {
                    from_addr: &m.from.address,
                    from_name: m.from.name.as_deref(),
                    subject: &m.subject,
                    text_body: &m.text_body,
                    html_body: m.html_body.as_deref(),
                },
            ))
        } else {
            None
        };
        let otp = otp_outcome.as_ref().and_then(|o| o.extracted.clone());
        let needs_ai_otp_fallback = otp_outcome
            .as_ref()
            .is_some_and(|o| o.extracted.is_none() && o.needs_ai_fallback);
        let msg_id = MessageId::new(format!("{}:{}:{}", account_id, folder, m.uid.0));
        let existed_before = if is_inbox && !is_initial_sync {
            state
                .store
                .message_exists(msg_id.clone())
                .await
                .unwrap_or(false)
        } else {
            false
        };
        let thread_id = m
            .references
            .first()
            .cloned()
            .or_else(|| m.in_reply_to.clone())
            .or_else(|| m.message_id_header.clone())
            .unwrap_or_else(|| msg_id.0.clone());
        let thread_muted = state
            .store
            .is_thread_muted(thread_id.clone())
            .await
            .unwrap_or(false);
        let effective_is_read = m.is_read || thread_muted;
        let unsub_info = plume_core::parse_list_unsubscribe_headers(
            m.list_unsubscribe.as_deref(),
            m.list_unsubscribe_post.as_deref(),
        );
        let has_list_unsubscribe = unsub_info.https_url.is_some() || unsub_info.mailto.is_some();
        let needs_reply = plume_core::should_mark_needs_reply(&plume_core::NeedsReplyInput {
            is_inbox,
            is_read: effective_is_read,
            has_otp: otp.is_some(),
            is_automated_header: m.is_automated || has_list_unsubscribe,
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

        let mut candidate_summary =
            if is_inbox && !is_initial_sync && !effective_is_read && !existed_before {
                let triage = plume_core::classify_message(&plume_core::TriageInput {
                    has_otp: otp_code.is_some(),
                    is_automated_header: m.is_automated || has_list_unsubscribe,
                    has_list_unsubscribe,
                    from_addr: &m.from.address,
                    from_name: m.from.name.as_deref(),
                    own_account_addr: own_account_addr.as_deref(),
                    subject: &m.subject,
                    text_body: &m.text_body,
                    html_body: m.html_body.as_deref(),
                    in_reply_to: m.in_reply_to.as_deref(),
                    to_count: m.to.len(),
                });
                Some(plume_core::MessageSummary {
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
                    is_read: effective_is_read,
                    is_starred,
                    is_draft,
                    has_attachments,
                    needs_reply,
                    snooze_until_ts: None,
                    follow_up_at_ts: None,
                    otp_code: otp_code.clone(),
                    otp_service: otp_service.clone(),
                    category: triage.category,
                    category_source: "rule".to_owned(),
                    unsubscribe_url: unsub_info.https_url.clone(),
                    unsubscribe_mailto: unsub_info.mailto.clone(),
                    unsubscribe_one_click: unsub_info.one_click,
                    is_vip: false,
                    is_pinned: false,
                    is_muted: thread_muted,
                    labels: Vec::new(),
                })
            } else {
                None
            };

        let thread_id_for_followup = thread_id.clone();
        let in_reply_to_for_followup = m.in_reply_to.clone();
        let references_for_followup = m.references.clone();
        let from_addr_for_followup = m.from.address.clone();
        let date_ts_for_followup = m.date_ts;
        let remote_labels = m.remote_labels;
        let ai_otp_payload = if is_inbox
            && !is_initial_sync
            && !existed_before
            && !is_draft
            && needs_ai_otp_fallback
            && ai_otp_fallback_spawned < 3
            && let Some((ai_cfg, api_key)) = ai_otp_config.clone()
        {
            Some((
                ai_cfg,
                api_key,
                m.from.clone(),
                m.subject.clone(),
                m.text_body.clone(),
                m.html_body.clone(),
                m.date_ts,
            ))
        } else {
            None
        };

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
            is_read: effective_is_read,
            is_starred,
            is_draft,
            needs_reply,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: otp_code.clone(),
            otp_service: otp_service.clone(),
            is_automated: m.is_automated || has_list_unsubscribe,
            list_unsubscribe_url: unsub_info.https_url,
            list_unsubscribe_mailto: unsub_info.mailto,
            list_unsubscribe_post: unsub_info.one_click,
            authentication_results: m.authentication_results,
            reply_to: m.reply_to,
            raw_size: m.raw_size,
        };
        if state.store.upsert_message(input).await.is_ok() && !remote_labels.is_empty() {
            let label_now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
            let mut remote_label_ids = Vec::with_capacity(remote_labels.len());
            for name in remote_labels {
                match state
                    .store
                    .ensure_label_by_name(name.clone(), label_now_ts)
                    .await
                {
                    Ok(label) => {
                        if !remote_label_ids.contains(&label.id) {
                            remote_label_ids.push(label.id);
                        }
                    }
                    Err(err) => {
                        tracing::warn!(
                            account = %account_id,
                            message_id = %msg_id,
                            label = %name,
                            error = %err,
                            "skipping invalid remote label during sync"
                        );
                    }
                }
            }
            if !remote_label_ids.is_empty()
                && let Err(err) = state
                    .store
                    .batch_set_message_labels(
                        vec![msg_id.clone()],
                        remote_label_ids,
                        Vec::new(),
                        label_now_ts,
                    )
                    .await
            {
                tracing::warn!(
                    account = %account_id,
                    message_id = %msg_id,
                    error = %err,
                    "failed to merge remote labels onto synced message"
                );
            }
        }

        if thread_muted && !m.is_read && !state.config.demo_mode {
            let flags = MessageFlagsUpdate {
                read: Some(true),
                starred: None,
                needs_reply: None,
                pinned: None,
            };
            if let Err(err) = backend.set_flags(folder, m.uid, flags).await {
                tracing::warn!(
                    account = %account_id,
                    message_id = %msg_id,
                    error = %err,
                    "best-effort remote mark-read for muted thread failed"
                );
            }
        }

        let mut suppress_new_message = thread_muted;
        if is_inbox && !is_initial_sync && !existed_before && !is_draft {
            let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
            match state
                .store
                .apply_enabled_rules_to_message(msg_id.clone(), now_ts)
                .await
            {
                Ok(res) if !res.matched_rule_ids.is_empty() => {
                    if !state.config.demo_mode {
                        if res.marked_read || res.starred {
                            let flags = MessageFlagsUpdate {
                                read: res.marked_read.then_some(true),
                                starred: res.starred.then_some(true),
                                needs_reply: None,
                                pinned: None,
                            };
                            if let Err(err) = backend.set_flags(folder, m.uid, flags).await {
                                tracing::warn!(
                                    account = %account_id,
                                    message_id = %msg_id,
                                    error = %err,
                                    "best-effort remote flag update for incoming rule failed"
                                );
                            }
                        }
                        if let Some(dest) = &res.target_folder {
                            let resolved_dest = resolve_move_target(&account_folders, dest);
                            if resolved_dest != *folder
                                && let Err(err) =
                                    backend.move_message(folder, &resolved_dest, m.uid).await
                            {
                                tracing::warn!(
                                    account = %account_id,
                                    message_id = %msg_id,
                                    dest = %resolved_dest,
                                    error = %err,
                                    "best-effort remote move for incoming rule failed"
                                );
                            }
                        }
                    }

                    let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                        message_id: msg_id.clone(),
                        account_id: account_id.clone(),
                    });

                    if res.marked_read || res.archived_or_moved {
                        suppress_new_message = true;
                    } else if let Some(ref mut summary) = candidate_summary {
                        if res.starred {
                            summary.is_starred = true;
                        }
                        if let Some(cat) = res.category_changed {
                            summary.category = cat;
                            summary.category_source = "user_rule".to_owned();
                        }
                        if let Some(nr) = res.needs_reply_changed {
                            summary.needs_reply = nr;
                        }
                    }
                }
                Ok(_) => {}
                Err(err) => {
                    tracing::warn!(
                        account = %account_id,
                        message_id = %msg_id,
                        error = %err,
                        "failed to evaluate mail rules on incoming message"
                    );
                }
            }
        }

        if !suppress_new_message && let Some(summary) = candidate_summary {
            new_inbox_summaries.push(summary);
        }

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
        } else if let Some((
            ai_cfg,
            api_key,
            from_for_ai,
            subject_for_ai,
            text_body_for_ai,
            html_body_for_ai,
            date_ts_for_ai,
        )) = ai_otp_payload
        {
            ai_otp_fallback_spawned += 1;
            let st = Arc::clone(state);
            let msg_id_for_ai = msg_id.clone();
            let account_id_for_ai = account_id.clone();
            tokio::spawn(async move {
                let Ok(client) = AiClient::new(ai_cfg, api_key) else {
                    return;
                };
                let plain_for_ai = plume_core::extract_plain_text_for_otp(
                    &text_body_for_ai,
                    html_body_for_ai.as_deref(),
                );
                let from_label = match from_for_ai.name.as_deref().map(str::trim) {
                    Some(name) if !name.is_empty() => {
                        format!("{name} <{}>", from_for_ai.address)
                    }
                    _ => from_for_ai.address.clone(),
                };
                let ai_res = match tokio::time::timeout(
                    std::time::Duration::from_secs(15),
                    client.extract_otp(&from_label, &subject_for_ai, &plain_for_ai),
                )
                .await
                {
                    Ok(Ok(res)) => res,
                    Ok(Err(err)) => {
                        tracing::debug!(
                            message_id = %msg_id_for_ai,
                            error = %err,
                            "gray-zone AI OTP fallback failed"
                        );
                        return;
                    }
                    Err(_) => {
                        tracing::debug!(
                            message_id = %msg_id_for_ai,
                            "gray-zone AI OTP fallback timed out"
                        );
                        return;
                    }
                };
                if !ai_res.is_otp {
                    return;
                }
                let Some(raw_code) = ai_res.code.as_deref() else {
                    return;
                };
                let input_for_verify = plume_core::OtpExtractionInput {
                    from_addr: &from_for_ai.address,
                    from_name: from_for_ai.name.as_deref(),
                    subject: &subject_for_ai,
                    text_body: &text_body_for_ai,
                    html_body: html_body_for_ai.as_deref(),
                };
                let Some(validated_code) =
                    plume_core::validate_ai_extracted_otp(raw_code, &input_for_verify)
                else {
                    tracing::debug!(
                        message_id = %msg_id_for_ai,
                        raw_code = %raw_code,
                        "rejected unverified AI-extracted OTP code"
                    );
                    return;
                };
                let service = ai_res.service.or_else(|| {
                    from_for_ai
                        .name
                        .as_deref()
                        .map(str::trim)
                        .filter(|s| !s.is_empty())
                        .map(ToOwned::to_owned)
                });
                match st
                    .store
                    .update_message_otp(
                        msg_id_for_ai.clone(),
                        validated_code.clone(),
                        service.clone(),
                    )
                    .await
                {
                    Ok(true) => {
                        let _ = st.events_tx.send(DaemonEvent::VerificationCodeDetected {
                            record: plume_core::OtpRecord {
                                message_id: msg_id_for_ai.clone(),
                                account_id: account_id_for_ai.clone(),
                                code: validated_code,
                                service,
                                from: from_for_ai,
                                subject: subject_for_ai,
                                date_ts: date_ts_for_ai,
                            },
                        });
                        let _ = st.events_tx.send(DaemonEvent::MessageUpdated {
                            message_id: msg_id_for_ai,
                            account_id: account_id_for_ai,
                        });
                        emit_counts(&st).await;
                    }
                    Ok(false) => {}
                    Err(err) => {
                        tracing::warn!(
                            message_id = %msg_id_for_ai,
                            error = %err,
                            "failed to persist AI-extracted OTP"
                        );
                    }
                }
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

    state.record_sync_started(account_id);
    let count_res =
        sync_folder_with_backend(state, &*backend, account_id, &inbox, SpecialUse::Inbox, 30).await;
    backend.close().await;
    let count = count_res?;
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    state.record_sync_success(account_id, now);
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

const RFC8058_DNS_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(5);
const RFC8058_CONNECT_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(5);
const RFC8058_REQUEST_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(10);
const RFC8058_ERROR_BODY_MAX_BYTES: usize = 4096;

fn decode_bounded_error_utf8(bytes: &[u8], was_truncated: bool) -> String {
    let slice = if was_truncated {
        // Back off across any incomplete trailing UTF-8 codepoint split at the byte cap.
        let mut end = bytes.len();
        let min_start = end.saturating_sub(4);
        while end > min_start && (bytes[end - 1] & 0b1100_0000) == 0b1000_0000 {
            end -= 1;
        }
        if end > min_start {
            let lead = bytes[end - 1];
            let expected_len = if lead & 0b1110_0000 == 0b1100_0000 {
                Some(2)
            } else if lead & 0b1111_0000 == 0b1110_0000 {
                Some(3)
            } else if lead & 0b1111_1000 == 0b1111_0000 {
                Some(4)
            } else {
                None
            };
            if let Some(len) = expected_len
                && bytes.len() - (end - 1) < len
            {
                end -= 1;
            } else {
                end = bytes.len();
            }
        }
        &bytes[..end]
    } else {
        bytes
    };
    String::from_utf8_lossy(slice).trim().to_owned()
}

async fn read_bounded_error_body(mut resp: reqwest::Response, max_bytes: usize) -> String {
    let mut buf = Vec::with_capacity(max_bytes.min(1024));
    let mut truncated = false;
    while let Ok(Some(chunk)) = resp.chunk().await {
        let remaining = max_bytes.saturating_sub(buf.len());
        if remaining == 0 {
            truncated = true;
            break;
        }
        if chunk.len() > remaining {
            buf.extend_from_slice(&chunk[..remaining]);
            truncated = true;
            break;
        }
        buf.extend_from_slice(&chunk);
        if buf.len() >= max_bytes {
            truncated = true;
            break;
        }
    }
    decode_bounded_error_utf8(&buf, truncated)
}

fn build_rfc8058_client_builder() -> reqwest::ClientBuilder {
    reqwest::Client::builder()
        .no_proxy()
        .redirect(reqwest::redirect::Policy::none())
        .connect_timeout(RFC8058_CONNECT_TIMEOUT)
        .timeout(RFC8058_REQUEST_TIMEOUT)
        .user_agent("Plume-Mail/0.1")
}

async fn resolve_unsubscribe_addrs_with_timeout<F, I>(
    domain: &str,
    timeout: std::time::Duration,
    lookup: F,
) -> Result<Vec<std::net::SocketAddr>, String>
where
    F: std::future::Future<Output = std::io::Result<I>>,
    I: Iterator<Item = std::net::SocketAddr>,
{
    let resolved: Vec<std::net::SocketAddr> = tokio::time::timeout(timeout, lookup)
        .await
        .map_err(|_| format!("DNS resolution timed out for unsubscribe host '{domain}'"))?
        .map_err(|e| format!("DNS resolution failed for unsubscribe host '{domain}': {e}"))?
        .collect();
    if resolved.is_empty() {
        return Err(format!(
            "unsubscribe host '{domain}' resolved to no addresses"
        ));
    }
    for addr in &resolved {
        if plume_core::unsubscribe::is_disallowed_ip(addr.ip()) {
            return Err(format!(
                "blocked unsubscribe host '{domain}' resolving to disallowed IP {}",
                addr.ip()
            ));
        }
    }
    Ok(resolved)
}

pub(crate) async fn execute_rfc8058_post(
    url: &str,
    client: &reqwest::Client,
) -> Result<(), String> {
    let resp = client
        .post(url)
        .header(
            reqwest::header::CONTENT_TYPE,
            "application/x-www-form-urlencoded",
        )
        .body("List-Unsubscribe=One-Click")
        .send()
        .await
        .map_err(|e| format!("one-click unsubscribe POST failed: {e}"))?;
    let status = resp.status();
    if !status.is_success() {
        let body_snippet = read_bounded_error_body(resp, RFC8058_ERROR_BODY_MAX_BYTES).await;
        if body_snippet.is_empty() {
            return Err(format!(
                "one-click unsubscribe endpoint returned HTTP {status}"
            ));
        }
        return Err(format!(
            "one-click unsubscribe endpoint returned HTTP {status}: {body_snippet}"
        ));
    }
    Ok(())
}

async fn perform_ssrf_safe_rfc8058_post(raw_url: &str) -> Result<String, String> {
    let validated = plume_core::unsubscribe::validate_public_https_url(raw_url)?;
    let parsed =
        url::Url::parse(&validated).map_err(|e| format!("invalid unsubscribe URL: {e}"))?;
    let port = parsed.port_or_known_default().unwrap_or(443);

    let mut builder = build_rfc8058_client_builder();

    match parsed.host() {
        Some(url::Host::Ipv4(v4)) => {
            let ip = std::net::IpAddr::V4(v4);
            if plume_core::unsubscribe::is_disallowed_ip(ip) {
                return Err(format!("blocked unsubscribe literal IPv4 {ip}"));
            }
        }
        Some(url::Host::Ipv6(v6)) => {
            let ip = std::net::IpAddr::V6(v6);
            if plume_core::unsubscribe::is_disallowed_ip(ip) {
                return Err(format!("blocked unsubscribe literal IPv6 {ip}"));
            }
        }
        Some(url::Host::Domain(domain)) => {
            let resolved = resolve_unsubscribe_addrs_with_timeout(
                domain,
                RFC8058_DNS_TIMEOUT,
                tokio::net::lookup_host((domain, port)),
            )
            .await?;
            builder = builder.resolve(domain, resolved[0]);
        }
        None => return Err("unsubscribe URL missing host".to_owned()),
    }

    let client = builder
        .build()
        .map_err(|e| format!("failed to build unsubscribe HTTP client: {e}"))?;

    execute_rfc8058_post(&validated, &client).await?;
    Ok(validated)
}

async fn handle_subscriptions_unsubscribe(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: SubscriptionUnsubscribeParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let sender_addr = p.sender_addr.trim().to_ascii_lowercase();
    if sender_addr.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "sender_addr must not be empty");
    }

    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    let mut unsub_url: Option<String> = None;
    let mut unsub_mailto: Option<String> = None;
    let mut one_click = false;
    let mut requested_msg_account: Option<(MessageId, plume_core::AccountId)> = None;

    if let Some(mid) = p.message_id.clone()
        && let Ok(summary) = state.store.get_message_summary(mid).await
        && summary
            .from
            .address
            .trim()
            .eq_ignore_ascii_case(&sender_addr)
    {
        requested_msg_account = Some((summary.id.clone(), summary.account_id.clone()));
        unsub_url = summary.unsubscribe_url;
        unsub_mailto = summary.unsubscribe_mailto;
        one_click = summary.unsubscribe_one_click;
    }

    if unsub_url.is_none()
        && unsub_mailto.is_none()
        && let Ok(subs) = state.store.list_subscriptions(now).await
        && let Some(sub) = subs
            .into_iter()
            .find(|s| s.sender_addr.eq_ignore_ascii_case(&sender_addr))
    {
        unsub_url = sub.unsubscribe_url;
        unsub_mailto = sub.unsubscribe_mailto;
        one_click = sub.unsubscribe_one_click;
    }

    let (status, target_url, target_mailto) =
        if one_click && let Some(raw_url) = unsub_url.as_deref() {
            let validated = match plume_core::unsubscribe::validate_public_https_url(raw_url) {
                Ok(v) => v,
                Err(e) => {
                    return RpcResponse::err(
                        id,
                        ERR_INVALID_PARAMS,
                        format!("blocked unsafe unsubscribe URL: {e}"),
                    );
                }
            };
            if !state.config.demo_mode
                && let Err(e) = perform_ssrf_safe_rfc8058_post(&validated).await
            {
                return RpcResponse::err(id, ERR_INTERNAL, e);
            }
            ("unsubscribed_one_click".to_owned(), Some(validated), None)
        } else if let Some(raw_url) = unsub_url.as_deref()
            && let Ok(validated) = plume_core::unsubscribe::validate_public_https_url(raw_url)
        {
            ("open_url".to_owned(), Some(validated), None)
        } else if let Some(mailto) = unsub_mailto
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
        {
            ("open_mailto".to_owned(), None, Some(mailto.to_owned()))
        } else {
            ("muted_locally".to_owned(), None, None)
        };

    let also_route_promotions = status == "muted_locally";
    if let Err(e) = state
        .store
        .mark_sender_unsubscribed(sender_addr.clone(), now, also_route_promotions)
        .await
    {
        return map_store_err(id, e);
    }

    let mut emitted_update = false;
    let mut archived_count = 0u64;
    if p.archive_existing {
        match state
            .store
            .archive_sender_messages(sender_addr.clone())
            .await
        {
            Ok(archived) => {
                archived_count = archived.len() as u64;
                if let Some((mid, aid)) = archived.into_iter().next() {
                    emitted_update = true;
                    let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                        message_id: mid,
                        account_id: aid,
                    });
                }
            }
            Err(e) => return map_store_err(id, e),
        }
    }

    if !emitted_update && let Some((mid, aid)) = requested_msg_account {
        let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
            message_id: mid,
            account_id: aid,
        });
    }
    emit_counts(state).await;

    RpcResponse::ok(
        id,
        serde_json::to_value(SubscriptionUnsubscribeResult {
            status,
            sender_addr,
            target_url,
            target_mailto,
            archived_count,
            unsubscribed_at_ts: now,
        })
        .unwrap_or(Value::Null),
    )
}

async fn handle_subscriptions_archive_sender(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: SubscriptionArchiveSenderParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let sender_addr = p.sender_addr.trim().to_ascii_lowercase();
    if sender_addr.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "sender_addr must not be empty");
    }

    match state
        .store
        .archive_sender_messages(sender_addr.clone())
        .await
    {
        Ok(archived) => {
            let archived_count = archived.len() as u64;
            if let Some((mid, aid)) = archived.into_iter().next() {
                let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                    message_id: mid,
                    account_id: aid,
                });
            }
            emit_counts(state).await;
            RpcResponse::ok(
                id,
                serde_json::to_value(SubscriptionArchiveSenderResult {
                    sender_addr,
                    archived_count,
                })
                .unwrap_or(Value::Null),
            )
        }
        Err(e) => map_store_err(id, e),
    }
}

pub async fn emit_counts(state: &Arc<DaemonState>) {
    if let Ok((total_unread, smart_counts)) = state.store.smart_folder_counts().await {
        let _ = state.events_tx.send(DaemonEvent::CountsUpdated {
            total_unread,
            smart_counts,
        });
    }
}

async fn handle_rules_upsert(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let mut p: RuleUpsertParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    if p.rule.id.trim().is_empty() {
        p.rule.id = uuid::Uuid::new_v4().to_string();
    } else {
        p.rule.id = p.rule.id.trim().to_owned();
    }
    if p.rule.created_at_ts <= 0 {
        p.rule.created_at_ts = now;
    }
    p.rule.updated_at_ts = now;

    plume_core::normalize_rule(&mut p.rule);

    if let Err(reason) = validate_rule(&p.rule) {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, reason);
    }

    match state.store.upsert_mail_rule(p.rule, now).await {
        Ok(saved) => RpcResponse::ok(id, serde_json::to_value(saved).unwrap_or(Value::Null)),
        Err(e) => map_store_err(id, e),
    }
}

async fn handle_rules_delete(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: RuleDeleteParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let rule_id = p.rule_id.trim().to_owned();
    if rule_id.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "rule_id must not be empty");
    }
    match state.store.delete_mail_rule(rule_id).await {
        Ok(deleted) => RpcResponse::ok(id, json!({ "deleted": deleted })),
        Err(e) => map_store_err(id, e),
    }
}

async fn handle_rules_preview(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let mut p: RulePreviewParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    plume_core::normalize_rule(&mut p.rule);
    if let Err(reason) = validate_rule(&p.rule) {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, reason);
    }
    let limit = p.limit.unwrap_or(8).clamp(1, 50);
    match state.store.preview_mail_rule(p.rule, limit).await {
        Ok(preview) => RpcResponse::ok(id, serde_json::to_value(preview).unwrap_or(Value::Null)),
        Err(e) => map_store_err(id, e),
    }
}

async fn propagate_rule_actions_remote(
    state: &Arc<DaemonState>,
    affected_messages: &[RuleAffectedMessage],
) {
    if state.config.demo_mode || affected_messages.is_empty() {
        return;
    }

    let mut by_account: std::collections::HashMap<AccountId, Vec<&RuleAffectedMessage>> =
        std::collections::HashMap::new();
    for item in affected_messages {
        if item.uid.0 >= 0x7000_0000 {
            continue;
        }
        if item.marked_read || item.starred || item.moved_to_folder.is_some() {
            by_account
                .entry(item.account_id.clone())
                .or_default()
                .push(item);
        }
    }

    for (account_id, items) in by_account {
        let Ok(cfg) = state.store.get_account_config(account_id.clone()).await else {
            continue;
        };
        let Ok(secret) = resolve_account_secret(state, &cfg).await else {
            continue;
        };
        let Ok(backend) = build_backend(&cfg, secret) else {
            continue;
        };
        let folders = state
            .store
            .list_folders(Some(account_id.clone()))
            .await
            .unwrap_or_default();

        for item in items {
            if item.marked_read || item.starred {
                let flags = MessageFlagsUpdate {
                    read: item.marked_read.then_some(true),
                    starred: item.starred.then_some(true),
                    needs_reply: None,
                    pinned: None,
                };
                if let Err(err) = backend
                    .set_flags(&item.original_folder, item.uid, flags)
                    .await
                {
                    tracing::warn!(
                        account = %account_id,
                        message_id = %item.message_id,
                        error = %err,
                        "best-effort remote flag update for mail rule failed"
                    );
                }
            }
            if let Some(target) = &item.moved_to_folder {
                let resolved_target = resolve_move_target(&folders, target);
                if resolved_target != item.original_folder
                    && let Err(err) = backend
                        .move_message(&item.original_folder, &resolved_target, item.uid)
                        .await
                {
                    tracing::warn!(
                        account = %account_id,
                        message_id = %item.message_id,
                        dest = %resolved_target,
                        error = %err,
                        "best-effort remote move for mail rule failed"
                    );
                }
            }
        }
        backend.close().await;
    }
}

async fn handle_rules_run(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: RuleRunParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let rule_id = p.rule_id.trim().to_owned();
    if rule_id.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "rule_id must not be empty");
    }
    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    match state.store.apply_mail_rule_to_existing(rule_id, now).await {
        Ok(run_res) => {
            propagate_rule_actions_remote(state, &run_res.affected_messages).await;

            if run_res.affected_messages.len() <= 20 {
                for item in &run_res.affected_messages {
                    let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                        message_id: item.message_id.clone(),
                        account_id: item.account_id.clone(),
                    });
                }
            } else {
                let mut emitted_accounts = std::collections::HashSet::new();
                for item in &run_res.affected_messages {
                    if emitted_accounts.insert(item.account_id.clone()) {
                        let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                            message_id: item.message_id.clone(),
                            account_id: item.account_id.clone(),
                        });
                    }
                }
            }

            emit_counts(state).await;
            RpcResponse::ok(id, serde_json::to_value(run_res).unwrap_or(Value::Null))
        }
        Err(e) => map_store_err(id, e),
    }
}

fn extract_ascii_email_or_domain(prompt: &str) -> (Option<String>, Option<String>) {
    let mut email_found: Option<String> = None;
    let mut domain_found: Option<String> = None;

    for raw in prompt.split(|c: char| {
        c.is_whitespace()
            || matches!(
                c,
                ',' | ';'
                    | ':'
                    | '"'
                    | '\''
                    | '('
                    | ')'
                    | '['
                    | ']'
                    | '<'
                    | '>'
                    | '，'
                    | '。'
                    | '、'
                    | '「'
                    | '」'
                    | '『'
                    | '』'
                    | '（'
                    | '）'
            )
    }) {
        let token = raw.trim_matches(|c: char| c == '.' || c == '/' || c == '?');
        if token.len() < 4 || !token.is_ascii() {
            continue;
        }
        if let Some((local, domain)) = token.split_once('@') {
            if !local.is_empty()
                && domain.contains('.')
                && domain
                    .chars()
                    .all(|c| c.is_ascii_alphanumeric() || c == '.' || c == '-')
            {
                email_found = Some(token.to_ascii_lowercase());
                break;
            }
        } else if domain_found.is_none()
            && token.contains('.')
            && token
                .chars()
                .all(|c| c.is_ascii_alphanumeric() || c == '.' || c == '-')
        {
            let parts: Vec<&str> = token.split('.').collect();
            if parts.len() >= 2
                && parts.iter().all(|p| !p.is_empty())
                && parts.last().is_some_and(|tld| {
                    tld.len() >= 2 && tld.chars().all(|c| c.is_ascii_alphabetic())
                })
            {
                domain_found = Some(token.to_ascii_lowercase());
            }
        }
    }

    (email_found, domain_found)
}

fn is_category_action_target(lower: &str, terms: &[&str]) -> bool {
    let action_markers = [
        "归类为",
        "分类为",
        "设为",
        "标记为",
        "set category",
        "category to",
        "categorize as",
        "classify as",
        "mark as",
    ];
    for marker in action_markers {
        if let Some(pos) = lower.find(marker) {
            let tail: String = lower[pos + marker.len()..].chars().take(24).collect();
            if terms.iter().any(|t| tail.contains(t)) {
                return true;
            }
        }
    }
    false
}

fn demo_parse_mail_rule(
    prompt: &str,
    account_id: Option<AccountId>,
    target_language: Option<&str>,
    now: i64,
) -> (MailRule, String) {
    let trimmed = prompt.trim();
    let lower = trimmed.to_ascii_lowercase();
    let is_cjk = is_cjk_output(target_language, trimmed, "");

    let match_mode = if trimmed.contains("或者")
        || trimmed.contains("任一")
        || trimmed.contains("满足任意")
        || lower.contains(" or ")
        || lower.contains("any of")
    {
        RuleMatchMode::Any
    } else {
        RuleMatchMode::All
    };

    let mut conditions: Vec<RuleCondition> = Vec::new();
    let (email_opt, domain_opt) = extract_ascii_email_or_domain(trimmed);
    if let Some(email) = email_opt {
        conditions.push(RuleCondition {
            field: RuleConditionField::From,
            op: RuleConditionOp::Equals,
            value: email,
        });
    } else if let Some(domain) = domain_opt {
        conditions.push(RuleCondition {
            field: RuleConditionField::FromDomain,
            op: RuleConditionOp::Equals,
            value: domain,
        });
    } else {
        for (needle, domain) in [
            ("github", "github.com"),
            ("stripe", "stripe.com"),
            ("aliyun", "aliyun.com"),
            ("阿里云", "aliyun.com"),
            ("navicat", "navicat.com.cn"),
            ("apple", "apple.com"),
        ] {
            if lower.contains(needle) || trimmed.contains(needle) {
                conditions.push(RuleCondition {
                    field: RuleConditionField::FromDomain,
                    op: RuleConditionOp::Equals,
                    value: domain.to_owned(),
                });
                break;
            }
        }
    }

    // Subject keyword hints
    let subject_keywords = [
        ("invoice", "Invoice"),
        ("发票", "发票"),
        ("账单", "账单"),
        ("receipt", "Receipt"),
        ("security", "security"),
        ("安全", "安全"),
        ("verification", "verification"),
        ("验证码", "验证码"),
        ("flash sale", "Flash Sale"),
        ("大促", "大促"),
    ];
    for (needle, val) in subject_keywords {
        if lower.contains(needle) || trimmed.contains(needle) {
            conditions.push(RuleCondition {
                field: RuleConditionField::Subject,
                op: RuleConditionOp::Contains,
                value: val.to_owned(),
            });
            break;
        }
    }

    if trimmed.contains("附件") || lower.contains("attachment") {
        conditions.push(RuleCondition {
            field: RuleConditionField::HasAttachment,
            op: RuleConditionOp::Is,
            value: "true".to_owned(),
        });
    }

    if trimmed.contains("退订") || lower.contains("unsubscribe") {
        conditions.push(RuleCondition {
            field: RuleConditionField::HasUnsubscribe,
            op: RuleConditionOp::Is,
            value: "true".to_owned(),
        });
    }

    // Category as condition (only when not solely used as action target)
    let promo_terms = ["推广", "促销", "广告", "promotion", "promo"];
    let news_terms = ["资讯", "订阅", "简报", "newsletter"];
    let primary_terms = ["主要", "聚焦", "primary"];
    let updates_terms = ["动态", "通知", "updates"];

    let promo_is_action = is_category_action_target(&lower, &promo_terms);
    let news_is_action = is_category_action_target(&lower, &news_terms);
    let primary_is_action = is_category_action_target(&lower, &primary_terms);
    let updates_is_action = is_category_action_target(&lower, &updates_terms);

    if !promo_is_action
        && promo_terms
            .iter()
            .any(|t| lower.contains(t) || trimmed.contains(t))
    {
        conditions.push(RuleCondition {
            field: RuleConditionField::Category,
            op: RuleConditionOp::Is,
            value: "promotions".to_owned(),
        });
    } else if !news_is_action
        && news_terms
            .iter()
            .any(|t| lower.contains(t) || trimmed.contains(t))
    {
        conditions.push(RuleCondition {
            field: RuleConditionField::Category,
            op: RuleConditionOp::Is,
            value: "newsletters".to_owned(),
        });
    } else if !updates_is_action
        && updates_terms
            .iter()
            .any(|t| lower.contains(t) || trimmed.contains(t))
    {
        conditions.push(RuleCondition {
            field: RuleConditionField::Category,
            op: RuleConditionOp::Is,
            value: "updates".to_owned(),
        });
    }

    if conditions.is_empty() {
        let fallback_val: String = trimmed.chars().take(40).collect();
        conditions.push(RuleCondition {
            field: RuleConditionField::Subject,
            op: RuleConditionOp::Contains,
            value: fallback_val,
        });
    }

    let mut actions: Vec<RuleAction> = Vec::new();
    if trimmed.contains("已读")
        || lower.contains("mark read")
        || lower.contains("mark as read")
        || lower.contains("marked read")
        || lower.contains("marked as read")
        || lower.contains("as read")
    {
        actions.push(RuleAction {
            kind: RuleActionKind::MarkRead,
            value: None,
        });
    }
    if trimmed.contains("标星")
        || trimmed.contains("星标")
        || trimmed.contains("加星")
        || lower.contains("star")
        || lower.contains("flag")
    {
        actions.push(RuleAction {
            kind: RuleActionKind::Star,
            value: None,
        });
    }
    if trimmed.contains("归档") || lower.contains("archive") {
        actions.push(RuleAction {
            kind: RuleActionKind::Archive,
            value: None,
        });
    }
    if primary_is_action {
        actions.push(RuleAction {
            kind: RuleActionKind::SetCategory,
            value: Some("primary".to_owned()),
        });
    } else if promo_is_action {
        actions.push(RuleAction {
            kind: RuleActionKind::SetCategory,
            value: Some("promotions".to_owned()),
        });
    } else if news_is_action {
        actions.push(RuleAction {
            kind: RuleActionKind::SetCategory,
            value: Some("newsletters".to_owned()),
        });
    } else if updates_is_action {
        actions.push(RuleAction {
            kind: RuleActionKind::SetCategory,
            value: Some("updates".to_owned()),
        });
    }
    if trimmed.contains("待回复")
        || trimmed.contains("需要回复")
        || lower.contains("needs reply")
        || lower.contains("needs_reply")
    {
        actions.push(RuleAction {
            kind: RuleActionKind::MarkNeedsReply,
            value: Some("true".to_owned()),
        });
    }

    if actions.is_empty() {
        actions.push(RuleAction {
            kind: RuleActionKind::Star,
            value: None,
        });
    }

    let short_title: String = trimmed.chars().take(36).collect();
    let name = if is_cjk {
        format!("智能规则：{short_title}")
    } else {
        format!("Smart Rule: {short_title}")
    };
    let explanation = if is_cjk {
        format!(
            "根据你的描述生成了包含 {} 条条件和 {} 项动作的规则草稿，保存前可先预览匹配结果。",
            conditions.len(),
            actions.len()
        )
    } else {
        format!(
            "Drafted a rule with {} condition(s) and {} action(s). Review the live preview before saving.",
            conditions.len(),
            actions.len()
        )
    };

    let rule = MailRule {
        id: uuid::Uuid::new_v4().to_string(),
        name,
        enabled: true,
        account_id,
        match_mode,
        conditions,
        actions,
        stop_processing: false,
        priority: 0,
        hit_count: 0,
        last_hit_ts: None,
        created_at_ts: now,
        updated_at_ts: now,
    };
    (rule, explanation)
}

async fn handle_ai_parse_rule(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: AiParseRuleParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let prompt = p.prompt.trim();
    if prompt.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "prompt must not be empty");
    }

    let settings = state.store.get_settings().await.unwrap_or_default();
    let output_lang = settings
        .ai
        .resolved_output_language(p.target_language.as_deref());
    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    let (mut rule, explanation) = if settings.ai.is_configured() {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::new(settings.ai.clone(), api_key) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
        let available_folders: Vec<String> = {
            let mut seen = std::collections::HashSet::new();
            state
                .store
                .list_folders(p.account_id.clone())
                .await
                .unwrap_or_default()
                .into_iter()
                .map(|f| f.path.0)
                .filter(|path| seen.insert(path.clone()))
                .take(30)
                .collect()
        };
        match client
            .parse_mail_rule(
                prompt,
                p.account_id.clone(),
                &available_folders,
                output_lang.as_deref(),
            )
            .await
        {
            Ok(res) => res,
            Err(plume_core::CoreError::InvalidArgument(msg)) => {
                return RpcResponse::err(id, ERR_INVALID_PARAMS, msg);
            }
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        }
    } else if state.config.demo_mode {
        demo_parse_mail_rule(prompt, p.account_id.clone(), output_lang.as_deref(), now)
    } else {
        return RpcResponse::err(
            id,
            ERR_INVALID_PARAMS,
            "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
        );
    };

    plume_core::normalize_rule(&mut rule);

    if let Err(reason) = validate_rule(&rule) {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, reason);
    }

    let preview = match state.store.preview_mail_rule(rule.clone(), 8).await {
        Ok(pv) => pv,
        Err(e) => return map_store_err(id, e),
    };

    RpcResponse::ok(
        id,
        serde_json::to_value(AiParseRuleResult {
            rule,
            explanation,
            preview,
        })
        .unwrap_or(Value::Null),
    )
}

pub(crate) fn resolve_matching_account_ids(
    configs: &[AccountConfig],
    filter: &str,
) -> Vec<AccountId> {
    let needle = filter.trim();
    if needle.is_empty() {
        return Vec::new();
    }
    let needle_lower = needle.to_lowercase();
    configs
        .iter()
        .filter(|cfg| {
            cfg.id.as_str().eq_ignore_ascii_case(needle)
                || cfg.email.address.eq_ignore_ascii_case(needle)
                || cfg.display_name.to_lowercase() == needle_lower
        })
        .map(|cfg| cfg.id.clone())
        .collect()
}

/// Checks whether a candidate [`MessageSummary`] satisfies all structured filters in
/// `query`. Used to post-filter remote search candidates so structured operators remain
/// consistent between local and remote search modes.
pub(crate) fn summary_matches_structured_query(
    summary: &MessageSummary,
    query: &StructuredSearchQuery,
    allowed_accounts: Option<&[AccountId]>,
) -> bool {
    if let Some(allowed) = allowed_accounts
        && !allowed.iter().any(|id| id == &summary.account_id)
    {
        return false;
    }

    for sender in &query.from {
        let needle = sender.to_ascii_lowercase();
        let addr_match = summary.from.address.to_ascii_lowercase().contains(&needle);
        let name_match = summary
            .from
            .name
            .as_deref()
            .is_some_and(|n| n.to_ascii_lowercase().contains(&needle));
        if !addr_match && !name_match {
            return false;
        }
    }

    for recipient in &query.to {
        let needle = recipient.to_ascii_lowercase();
        let any_to = summary.to.iter().any(|addr| {
            addr.address.to_ascii_lowercase().contains(&needle)
                || addr
                    .name
                    .as_deref()
                    .is_some_and(|n| n.to_ascii_lowercase().contains(&needle))
        });
        if !any_to {
            return false;
        }
    }

    if let Some(has_att) = query.has_attachment
        && summary.has_attachments != has_att
    {
        return false;
    }

    if let Some(is_read) = query.is_read
        && summary.is_read != is_read
    {
        return false;
    }

    if let Some(is_starred) = query.is_starred
        && summary.is_starred != is_starred
    {
        return false;
    }

    if let Some(is_vip) = query.is_vip
        && summary.is_vip != is_vip
    {
        return false;
    }

    if let Some(is_pinned) = query.is_pinned
        && summary.is_pinned != is_pinned
    {
        return false;
    }

    if let Some(is_muted) = query.is_muted
        && summary.is_muted != is_muted
    {
        return false;
    }

    if let Some(category) = query.category
        && summary.category != category
    {
        return false;
    }

    for req_label in &query.labels {
        let needle = req_label.to_lowercase();
        let matched = summary
            .labels
            .iter()
            .any(|lbl| lbl.name.to_lowercase() == needle || lbl.id.to_lowercase() == needle);
        if !matched {
            return false;
        }
    }

    if let Some(after_ts) = query.after_ts
        && summary.date_ts < after_ts
    {
        return false;
    }

    if let Some(before_ts) = query.before_ts
        && summary.date_ts > before_ts
    {
        return false;
    }

    true
}

fn current_utc_date_string() -> String {
    let d = time::OffsetDateTime::now_utc().date();
    format!("{:04}-{:02}-{:02}", d.year(), u8::from(d.month()), d.day())
}

fn shift_utc_date_days(base_date: &str, delta_days: i64) -> Option<String> {
    let (_, start_ts, _) = parse_utc_date(base_date)?;
    let shifted_ts = start_ts.checked_add(delta_days.checked_mul(86_400)?)?;
    let dt = time::OffsetDateTime::from_unix_timestamp(shifted_ts).ok()?;
    let d = dt.date();
    Some(format!(
        "{:04}-{:02}-{:02}",
        d.year(),
        u8::from(d.month()),
        d.day()
    ))
}

fn first_day_of_utc_month(base_date: &str) -> Option<String> {
    let (canonical, _, _) = parse_utc_date(base_date)?;
    let ym = canonical.get(..7)?;
    Some(format!("{ym}-01"))
}

fn contains_ascii_word(haystack_lower: &str, word: &str) -> bool {
    let bytes = haystack_lower.as_bytes();
    let wlen = word.len();
    let mut start = 0;
    while let Some(rel) = haystack_lower[start..].find(word) {
        let pos = start + rel;
        let before_ok = pos == 0 || !bytes[pos - 1].is_ascii_alphanumeric();
        let after_pos = pos + wlen;
        let after_ok = after_pos >= bytes.len() || !bytes[after_pos].is_ascii_alphanumeric();
        if before_ok && after_ok {
            return true;
        }
        start = pos + 1;
    }
    false
}

fn find_ascii_phrase_positions(haystack_lower: &str, phrase_lower: &str) -> Vec<usize> {
    let mut positions = Vec::new();
    if phrase_lower.is_empty() {
        return positions;
    }
    let bytes = haystack_lower.as_bytes();
    let plen = phrase_lower.len();
    let mut start = 0;
    while let Some(rel) = haystack_lower[start..].find(phrase_lower) {
        let pos = start + rel;
        let before_ok = pos == 0 || !bytes[pos - 1].is_ascii_alphanumeric();
        let after_pos = pos + plen;
        let after_ok = after_pos >= bytes.len() || !bytes[after_pos].is_ascii_alphanumeric();
        if before_ok && after_ok {
            positions.push(pos);
        }
        start = pos + 1;
    }
    positions
}

fn is_preceded_by_sender_or_recipient_cue(lower: &str, pos: usize) -> bool {
    let before = lower[..pos].trim_end();
    if before.is_empty() {
        return false;
    }
    for cue in ["sent to", "from", "to"] {
        if let Some(rest) = before.strip_suffix(cue)
            && (rest.is_empty() || !rest.as_bytes()[rest.len() - 1].is_ascii_alphanumeric())
        {
            return true;
        }
    }
    for zh_cue in ["来自", "发送给", "发给", "寄给", "收件人", "收件人为"] {
        if before.ends_with(zh_cue) {
            return true;
        }
    }
    false
}

fn has_local_account_cue(lower: &str, pos: usize, len: usize) -> bool {
    let before = lower[..pos].trim_end();
    let after = lower[pos + len..].trim_start();

    for pre in ["in", "account", "mailbox", "inbox", "账号", "账户", "邮箱"] {
        if let Some(rest) = before.strip_suffix(pre)
            && (!pre.is_ascii()
                || rest.is_empty()
                || !rest.as_bytes()[rest.len() - 1].is_ascii_alphanumeric())
        {
            return true;
        }
    }
    for post in [
        "account", "mailbox", "inbox", "里", "中", "账号", "账户", "邮箱",
    ] {
        if let Some(rest) = after.strip_prefix(post)
            && (!post.is_ascii() || rest.is_empty() || !rest.as_bytes()[0].is_ascii_alphanumeric())
        {
            return true;
        }
    }
    false
}

fn extract_sender_after_from_en(trimmed: &str, lower: &str) -> Option<String> {
    let stop_words = [
        "last",
        "this",
        "yesterday",
        "today",
        "with",
        "in",
        "about",
        "on",
        "before",
        "after",
        "and",
        "or",
        "the",
        "my",
        "all",
        "emails",
        "email",
        "mail",
        "mails",
        "messages",
    ];
    let mut start = 0;
    while let Some(rel) = lower[start..].find("from ") {
        let pos = start + rel;
        let before_ok = pos == 0 || !lower.as_bytes()[pos - 1].is_ascii_alphanumeric();
        if before_ok {
            let tail_orig = trimmed[pos + 5..].trim_start();
            let raw_tok = tail_orig
                .split(|c: char| c.is_whitespace() || matches!(c, ',' | ';' | '?' | '!' | ')'))
                .next()
                .unwrap_or("")
                .trim_matches(|c: char| c == '"' || c == '\'' || c == '.');
            let tok_lower = raw_tok.to_ascii_lowercase();
            if !raw_tok.is_empty() && !stop_words.contains(&tok_lower.as_str()) {
                return Some(raw_tok.to_owned());
            }
        }
        start = pos + 5;
    }
    None
}

fn extract_recipient_after_to_en(trimmed: &str, lower: &str) -> Option<String> {
    let stop_words = [
        "read",
        "reply",
        "check",
        "do",
        "be",
        "the",
        "my",
        "a",
        "an",
        "this",
        "that",
        "all",
        "find",
        "show",
        "get",
        "me",
        "last",
        "yesterday",
        "today",
        "with",
        "in",
        "about",
        "emails",
        "email",
        "mail",
        "mails",
        "messages",
    ];
    for prefix in ["sent to ", "to "] {
        let mut start = 0;
        while let Some(rel) = lower[start..].find(prefix) {
            let pos = start + rel;
            let before_ok = pos == 0 || !lower.as_bytes()[pos - 1].is_ascii_alphanumeric();
            if before_ok {
                let tail_orig = trimmed[pos + prefix.len()..].trim_start();
                let raw_tok = tail_orig
                    .split(|c: char| c.is_whitespace() || matches!(c, ',' | ';' | '?' | '!' | ')'))
                    .next()
                    .unwrap_or("")
                    .trim_matches(|c: char| c == '"' || c == '\'' || c == '.');
                let tok_lower = raw_tok.to_ascii_lowercase();
                if !raw_tok.is_empty() && !stop_words.contains(&tok_lower.as_str()) {
                    return Some(raw_tok.to_owned());
                }
            }
            start = pos + prefix.len();
        }
    }
    None
}

fn trim_zh_entity_tail(raw: &str) -> String {
    let stop_markers = [
        "的",
        "发来",
        "发送",
        "发给",
        "寄给",
        "未读",
        "已读",
        "星标",
        "标星",
        "加星",
        "带附件",
        "有附件",
        "含附件",
        "附件",
        "邮件",
        "合同",
        "发票",
        "账单",
        "验证码",
        "上周",
        "今天",
        "昨天",
        "本月",
        "上个月",
        "促销",
        "推广",
        "广告",
        "订阅",
        "简报",
        "主要",
        "更新",
        "动态",
        "里",
        "中",
    ];
    let trimmed = raw
        .trim_start_matches(|c: char| c.is_whitespace() || matches!(c, ':' | '：' | '"' | '\''))
        .trim();
    if trimmed.is_empty() {
        return String::new();
    }
    // If it starts with an ASCII token (like an email or English name), take up to whitespace/delimiter.
    if trimmed.as_bytes()[0].is_ascii() {
        let tok = trimmed
            .split(|c: char| {
                c.is_whitespace()
                    || matches!(c, ',' | ';' | '，' | '。' | '、' | '?' | '!' | ')' | '）')
                    || !c.is_ascii()
            })
            .next()
            .unwrap_or("")
            .trim_matches(|c: char| c == '"' || c == '\'' || c == '.');
        return tok.to_owned();
    }
    // Otherwise slice up to the earliest punctuation/whitespace or ZH stop marker.
    let mut end = trimmed.len();
    for (idx, ch) in trimmed.char_indices() {
        if ch.is_whitespace()
            || matches!(ch, ',' | ';' | '，' | '。' | '、' | '?' | '!' | ')' | '）')
        {
            end = end.min(idx);
            break;
        }
    }
    for marker in stop_markers {
        if let Some(idx) = trimmed[..end].find(marker) {
            end = end.min(idx);
        }
    }
    trimmed[..end].trim().to_owned()
}

fn extract_recipient_zh(trimmed: &str) -> Option<String> {
    for prefix in ["发送给", "发给", "寄给", "收件人为", "收件人"] {
        if let Some(pos) = trimmed.find(prefix) {
            let candidate = trim_zh_entity_tail(&trimmed[pos + prefix.len()..]);
            if !candidate.is_empty() {
                return Some(candidate);
            }
        }
    }
    None
}

fn extract_sender_zh(trimmed: &str) -> Option<String> {
    if let Some(pos) = trimmed.find("来自") {
        let candidate = trim_zh_entity_tail(&trimmed[pos + "来自".len()..]);
        if !candidate.is_empty() {
            return Some(candidate);
        }
    }
    None
}

fn extract_leftover_keywords(
    trimmed: &str,
    consumed_entities: &[String],
    existing_terms: &[String],
) -> Vec<String> {
    let mut residual = trimmed.to_owned();

    // Remove consumed entity strings case-insensitively (longest first).
    let mut sorted_entities: Vec<&String> = consumed_entities.iter().collect();
    sorted_entities.sort_by_key(|s| std::cmp::Reverse(s.len()));
    for ent in sorted_entities {
        if ent.is_empty() {
            continue;
        }
        let ent_lower = ent.to_lowercase();
        while let Some(pos) = residual.to_lowercase().find(&ent_lower) {
            // Only remove ASCII entities at ASCII word boundaries.
            if ent.is_ascii() {
                let r_bytes = residual.as_bytes();
                let before_ok = pos == 0 || !r_bytes[pos - 1].is_ascii_alphanumeric();
                let after_pos = pos + ent.len();
                let after_ok =
                    after_pos >= r_bytes.len() || !r_bytes[after_pos].is_ascii_alphanumeric();
                if !(before_ok && after_ok) {
                    break;
                }
            }
            let end = pos + ent.len();
            if residual.is_char_boundary(pos) && residual.is_char_boundary(end) {
                residual.replace_range(pos..end, " ");
            } else {
                break;
            }
        }
    }

    // Remove multi-word EN date/filter phrases first.
    for phrase in [
        "last 30 days",
        "past 30 days",
        "last 7 days",
        "past 7 days",
        "last week",
        "past week",
        "this month",
        "last month",
        "sent to",
    ] {
        let mut r_lower = residual.to_ascii_lowercase();
        while let Some(pos) = r_lower.find(phrase) {
            let end = pos + phrase.len();
            if residual.is_char_boundary(pos) && residual.is_char_boundary(end) {
                residual.replace_range(pos..end, " ");
                r_lower = residual.to_ascii_lowercase();
            } else {
                break;
            }
        }
    }

    // Remove known ZH filter/connector phrases.
    for zh_phrase in [
        "最近一周",
        "过去一周",
        "最近30天",
        "近30天",
        "最近7天",
        "近7天",
        "上个月",
        "上周",
        "本月",
        "今天",
        "昨天",
        "未读",
        "已读",
        "星标",
        "标星",
        "加星",
        "带附件",
        "有附件",
        "含附件",
        "附件",
        "促销",
        "推广",
        "广告",
        "订阅",
        "简报",
        "资讯",
        "主要",
        "聚焦",
        "动态",
        "更新",
        "发来的",
        "发来",
        "发送给",
        "发给",
        "寄给",
        "来自",
        "收件人为",
        "收件人",
        "账号",
        "账户",
        "邮箱",
        "邮件",
        "信息",
        "消息",
        "里面",
        "里的",
        "关于",
        "有关",
        "包含",
        "帮我",
        "查找",
        "搜索",
        "列出",
        "所有",
        "全部",
        "里",
        "中",
        "的",
    ] {
        residual = residual.replace(zh_phrase, " ");
    }

    let en_stopwords = [
        "unread",
        "read",
        "starred",
        "flagged",
        "attachment",
        "attachments",
        "attached",
        "promotion",
        "promotions",
        "promo",
        "ads",
        "newsletter",
        "newsletters",
        "primary",
        "updates",
        "update",
        "today",
        "yesterday",
        "account",
        "mailbox",
        "inbox",
        "sent",
        "from",
        "to",
        "with",
        "without",
        "in",
        "on",
        "at",
        "of",
        "for",
        "about",
        "regarding",
        "mentioning",
        "containing",
        "by",
        "my",
        "the",
        "a",
        "an",
        "all",
        "any",
        "and",
        "or",
        "is",
        "are",
        "be",
        "has",
        "have",
        "emails",
        "email",
        "mail",
        "mails",
        "messages",
        "message",
        "files",
        "file",
        "please",
        "show",
        "find",
        "search",
        "list",
        "get",
        "me",
    ];

    let mut out = Vec::new();
    for raw_tok in residual.split(|c: char| {
        c.is_whitespace()
            || matches!(
                c,
                ',' | ';' | '?' | '!' | '(' | ')' | '[' | ']' | '，' | '。' | '、' | '（' | '）'
            )
    }) {
        let tok = raw_tok.trim_matches(|c: char| c == '"' || c == '\'' || c == '.');
        if tok.is_empty() {
            continue;
        }
        let tok_lower = tok.to_ascii_lowercase();
        if en_stopwords.contains(&tok_lower.as_str()) {
            continue;
        }
        // Skip single-character stray tokens.
        if tok.chars().count() < 2 {
            continue;
        }
        if existing_terms
            .iter()
            .chain(out.iter())
            .any(|t| t.eq_ignore_ascii_case(tok))
        {
            continue;
        }
        out.push(tok.to_owned());
    }
    out
}

fn demo_parse_search_query(
    query: &str,
    today_date: &str,
    account_hints: &[(String, String, String)],
    locale: Option<&str>,
) -> AiParseSearchResult {
    let trimmed = query.trim();
    let lower = trimmed.to_ascii_lowercase();
    let is_cjk = is_cjk_output(locale, trimmed, "");

    let mut parsed = StructuredSearchQuery::default();
    let mut consumed_entities: Vec<String> = Vec::new();

    // 1. Read / unread state (check unread before read to avoid substring overlap)
    if trimmed.contains("未读") || contains_ascii_word(&lower, "unread") {
        parsed.is_read = Some(false);
    } else if trimmed.contains("已读") || contains_ascii_word(&lower, "read") {
        parsed.is_read = Some(true);
    }

    // 2. Starred state
    if trimmed.contains("星标")
        || trimmed.contains("标星")
        || trimmed.contains("加星")
        || contains_ascii_word(&lower, "starred")
        || contains_ascii_word(&lower, "flagged")
    {
        parsed.is_starred = Some(true);
    }

    // 3. Attachments
    if trimmed.contains("附件")
        || lower.contains("attachment")
        || contains_ascii_word(&lower, "attached")
    {
        parsed.has_attachment = Some(true);
    }

    // 4. Category
    if trimmed.contains("促销")
        || trimmed.contains("推广")
        || trimmed.contains("广告")
        || lower.contains("promotion")
        || contains_ascii_word(&lower, "promo")
    {
        parsed.category = Some(MailCategory::Promotions);
    } else if trimmed.contains("订阅")
        || trimmed.contains("简报")
        || trimmed.contains("资讯")
        || lower.contains("newsletter")
    {
        parsed.category = Some(MailCategory::Newsletters);
    } else if trimmed.contains("主要")
        || trimmed.contains("聚焦")
        || contains_ascii_word(&lower, "primary")
    {
        parsed.category = Some(MailCategory::Primary);
    } else if trimmed.contains("动态")
        || trimmed.contains("更新")
        || contains_ascii_word(&lower, "updates")
    {
        parsed.category = Some(MailCategory::Updates);
    }

    // 5. Relative UTC dates
    if trimmed.contains("今天") || contains_ascii_word(&lower, "today") {
        parsed.after_date = Some(today_date.to_owned());
        parsed.before_date = Some(today_date.to_owned());
    } else if trimmed.contains("昨天") || contains_ascii_word(&lower, "yesterday") {
        if let Some(d) = shift_utc_date_days(today_date, -1) {
            parsed.after_date = Some(d.clone());
            parsed.before_date = Some(d);
        }
    } else if trimmed.contains("上周")
        || trimmed.contains("最近一周")
        || trimmed.contains("过去一周")
        || trimmed.contains("近7天")
        || trimmed.contains("最近7天")
        || lower.contains("last week")
        || lower.contains("past week")
        || lower.contains("last 7 days")
        || lower.contains("past 7 days")
    {
        parsed.after_date = shift_utc_date_days(today_date, -7);
    } else if trimmed.contains("本月") || lower.contains("this month") {
        parsed.after_date = first_day_of_utc_month(today_date);
    } else if trimmed.contains("上个月")
        || trimmed.contains("近30天")
        || trimmed.contains("最近30天")
        || lower.contains("last month")
        || lower.contains("last 30 days")
        || lower.contains("past 30 days")
    {
        parsed.after_date = shift_utc_date_days(today_date, -30);
    }

    // 6. Account hint matching (prefer longest display_name first; guard against from:/to: and generic words)
    let mut sorted_accounts: Vec<&(String, String, String)> = account_hints.iter().collect();
    sorted_accounts.sort_by_key(|(_, name, _)| std::cmp::Reverse(name.len()));
    let mut matched_account_email: Option<String> = None;
    for (id, name, email) in &sorted_accounts {
        let name_lower = name.to_ascii_lowercase();
        let email_lower = email.to_ascii_lowercase();
        let id_lower = id.to_ascii_lowercase();
        let is_multi_word_name = name_lower.contains(char::is_whitespace);

        if !name_lower.is_empty() {
            let name_matched = find_ascii_phrase_positions(&lower, &name_lower)
                .into_iter()
                .any(|pos| {
                    !is_preceded_by_sender_or_recipient_cue(&lower, pos)
                        && (is_multi_word_name
                            || has_local_account_cue(&lower, pos, name_lower.len()))
                });
            if name_matched {
                parsed.account = Some(name.clone());
                matched_account_email = Some(email_lower);
                consumed_entities.push(name.clone());
                break;
            }
        }
        if !email_lower.is_empty() {
            let email_matched = find_ascii_phrase_positions(&lower, &email_lower)
                .into_iter()
                .any(|pos| !is_preceded_by_sender_or_recipient_cue(&lower, pos));
            if email_matched {
                parsed.account = Some(email.clone());
                matched_account_email = Some(email_lower);
                consumed_entities.push(email.clone());
                break;
            }
        }
        if !id_lower.is_empty() {
            let id_matched = find_ascii_phrase_positions(&lower, &id_lower)
                .into_iter()
                .any(|pos| {
                    !is_preceded_by_sender_or_recipient_cue(&lower, pos)
                        && has_local_account_cue(&lower, pos, id_lower.len())
                });
            if id_matched {
                parsed.account = Some(name.clone());
                matched_account_email = Some(email_lower);
                consumed_entities.push(id.clone());
                break;
            }
        }
    }

    // 7. Recipient hints (`to <email/name>` or `发给 <email/name>`)
    if let Some(recipient) =
        extract_recipient_zh(trimmed).or_else(|| extract_recipient_after_to_en(trimmed, &lower))
        && matched_account_email.as_deref() != Some(recipient.to_ascii_lowercase().as_str())
    {
        consumed_entities.push(recipient.clone());
        parsed.to.push(recipient);
    }

    // 8. Sender hints
    let (email_opt, domain_opt) = extract_ascii_email_or_domain(trimmed);
    let already_recipient =
        |candidate: &str| parsed.to.iter().any(|t| t.eq_ignore_ascii_case(candidate));
    if let Some(email) = email_opt {
        if matched_account_email.as_deref() != Some(email.as_str()) && !already_recipient(&email) {
            consumed_entities.push(email.clone());
            parsed.from.push(email);
        }
    } else if let Some(domain) = domain_opt {
        if !already_recipient(&domain) {
            consumed_entities.push(domain.clone());
            parsed.from.push(domain);
        }
    } else if let Some(sender) = extract_sender_after_from_en(trimmed, &lower) {
        if !already_recipient(&sender) {
            consumed_entities.push(sender.clone());
            parsed.from.push(sender);
        }
    } else if let Some(sender) = extract_sender_zh(trimmed) {
        if !already_recipient(&sender) {
            consumed_entities.push(sender.clone());
            parsed.from.push(sender);
        }
    } else {
        for (needle, canonical) in [
            ("cloud weekly", "Cloud Weekly"),
            ("github", "github"),
            ("stripe", "stripe"),
            ("aliyun", "aliyun"),
            ("阿里云", "aliyun"),
            ("navicat", "navicat"),
            ("apple", "apple"),
            ("figma", "figma"),
            ("linear", "linear"),
            ("vercel", "vercel"),
            ("studio", "studio"),
        ] {
            if lower.contains(needle) || trimmed.contains(needle) {
                consumed_entities.push(needle.to_owned());
                consumed_entities.push(canonical.to_owned());
                parsed.from.push(canonical.to_owned());
                break;
            }
        }
    }

    // 9. Topic keywords (known + meaningful leftover non-stopword keywords)
    for (needle, term) in [
        ("发票", "发票"),
        ("invoice", "invoice"),
        ("账单", "账单"),
        ("receipt", "receipt"),
        ("验证码", "验证码"),
        ("合同", "合同"),
        ("contract", "contract"),
    ] {
        if lower.contains(needle) || trimmed.contains(needle) {
            consumed_entities.push(needle.to_owned());
            parsed.text_terms.push(term.to_owned());
            break;
        }
    }

    for kw in extract_leftover_keywords(trimmed, &consumed_entities, &parsed.text_terms) {
        parsed.text_terms.push(kw);
    }

    parsed.normalize();
    if parsed.is_empty() {
        parsed.text_terms.push(trimmed.to_owned());
    }

    let structured_query = parsed.to_query_string();
    let mut parts: Vec<String> = Vec::new();
    for sender in &parsed.from {
        parts.push(if is_cjk {
            format!("发件人含 {sender}")
        } else {
            format!("from {sender}")
        });
    }
    for recip in &parsed.to {
        parts.push(if is_cjk {
            format!("收件人含 {recip}")
        } else {
            format!("to {recip}")
        });
    }
    if parsed.has_attachment == Some(true) {
        parts.push(
            if is_cjk {
                "含附件"
            } else {
                "with attachments"
            }
            .to_owned(),
        );
    }
    match parsed.is_read {
        Some(false) => parts.push(if is_cjk { "未读" } else { "unread" }.to_owned()),
        Some(true) => parts.push(if is_cjk { "已读" } else { "read" }.to_owned()),
        None => {}
    }
    if parsed.is_starred == Some(true) {
        parts.push(if is_cjk { "已星标" } else { "starred" }.to_owned());
    }
    if let Some(cat) = parsed.category {
        parts.push(if is_cjk {
            match cat {
                MailCategory::Primary => "主要邮件",
                MailCategory::Promotions => "推广促销",
                MailCategory::Newsletters => "订阅通讯",
                MailCategory::Updates => "动态通知",
            }
            .to_owned()
        } else {
            cat.as_str().to_owned()
        });
    }
    if let Some(after) = &parsed.after_date {
        parts.push(if is_cjk {
            format!("{after} 起")
        } else {
            format!("since {after}")
        });
    }
    if let Some(before) = &parsed.before_date {
        parts.push(if is_cjk {
            format!("{before} 前")
        } else {
            format!("until {before}")
        });
    }
    if let Some(acct) = &parsed.account {
        parts.push(if is_cjk {
            format!("账号 {acct}")
        } else {
            format!("account {acct}")
        });
    }
    if !parsed.text_terms.is_empty() {
        let joined = parsed.text_terms.join(" ");
        parts.push(if is_cjk {
            format!("关键词「{joined}」")
        } else {
            format!("matching \"{joined}\"")
        });
    }

    let explanation = if parts.is_empty() {
        if is_cjk {
            format!("已解析搜索条件：{structured_query}")
        } else {
            format!("Translated search: {structured_query}")
        }
    } else if is_cjk {
        format!("已解析：{}", parts.join(" · "))
    } else {
        format!("Filtered by: {}", parts.join(" · "))
    };

    AiParseSearchResult {
        structured_query,
        parsed,
        explanation,
    }
}

async fn handle_ai_parse_search(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: AiParseSearchParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let query = p.query.trim();
    if query.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "query must not be empty");
    }

    let today_date = p
        .today_date
        .as_deref()
        .and_then(parse_utc_date)
        .map(|(canonical, _, _)| canonical)
        .unwrap_or_else(current_utc_date_string);

    let settings = state.store.get_settings().await.unwrap_or_default();
    let output_lang = settings.ai.resolved_output_language(p.locale.as_deref());

    let account_hints: Vec<(String, String, String)> = state
        .store
        .list_account_configs()
        .await
        .unwrap_or_default()
        .into_iter()
        .map(|cfg| (cfg.id.0, cfg.display_name, cfg.email.address))
        .collect();

    let result = if settings.ai.is_configured() {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::new(settings.ai.clone(), api_key) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
        match client
            .parse_search_query(query, &today_date, &account_hints, output_lang.as_deref())
            .await
        {
            Ok(res) => res,
            Err(plume_core::CoreError::InvalidArgument(msg)) => {
                return RpcResponse::err(id, ERR_INVALID_PARAMS, msg);
            }
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        }
    } else if state.config.demo_mode {
        demo_parse_search_query(query, &today_date, &account_hints, output_lang.as_deref())
    } else {
        return RpcResponse::err(
            id,
            ERR_INVALID_PARAMS,
            "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
        );
    };

    RpcResponse::ok(id, serde_json::to_value(result).unwrap_or(Value::Null))
}

const AI_NOT_CONFIGURED_MSG: &str = "AI_NOT_CONFIGURED: AI Assistant is disabled. Enable and configure an AI provider in Settings -> AI.";

fn build_briefing_cache_key(
    settings: &plume_core::AppSettings,
    locale: Option<&str>,
    window_hours: u32,
    candidates: &[RagEmailCandidate],
) -> String {
    let backend_fp = match settings.ai.backend {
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
    let mut tuples: Vec<String> = candidates
        .iter()
        .map(|c| {
            format!(
                "{}|{}|{}|{}|{}|{}|{:?}|{:?}",
                c.message_id.as_str(),
                c.date_ts,
                c.is_read as u8,
                c.is_starred as u8,
                c.needs_reply as u8,
                c.category.as_str(),
                c.snooze_until_ts,
                c.follow_up_at_ts
            )
        })
        .collect();
    tuples.sort();
    // FNV-1a 64-bit deterministic hash over sorted candidate tuples
    let mut hash: u64 = 0xcbf29ce484222325;
    for entry in &tuples {
        for b in entry.as_bytes() {
            hash ^= *b as u64;
            hash = hash.wrapping_mul(0x100000001b3);
        }
        hash ^= b'\n' as u64;
        hash = hash.wrapping_mul(0x100000001b3);
    }
    let lang = locale
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("auto");
    format!("ai.daily_briefing:{lang}:{window_hours}:{backend_fp}:{hash:016x}")
}

fn is_bill_or_delivery_candidate(c: &RagEmailCandidate) -> bool {
    let haystack = format!(
        "{} {} {} {}",
        c.sender_name,
        c.sender_addr,
        c.subject,
        c.attachment_names.join(" ")
    )
    .to_ascii_lowercase();
    const KEYWORDS: &[&str] = &[
        "invoice", "receipt", "billing", "quote", "payment", "stripe", "cloudops", "shipping",
        "delivery", "shipment", "order", "账单", "发票", "收据", "报价", "快递", "物流",
    ];
    KEYWORDS.iter().any(|kw| haystack.contains(kw))
}

fn build_demo_daily_briefing(
    candidates: &[RagEmailCandidate],
    window_hours: u32,
    now_ts: i64,
    locale: Option<&str>,
) -> AiDailyBriefingResult {
    let is_zh = locale
        .map(str::trim)
        .is_some_and(|l| l.to_ascii_lowercase().starts_with("zh"));

    if candidates.is_empty() {
        let headline = if is_zh {
            format!("过去 {window_hours} 小时内收件箱非常安静，暂无待处理重点邮件。")
        } else {
            format!("Your inbox has been quiet over the last {window_hours} hours.")
        };
        return AiDailyBriefingResult {
            headline,
            generated_at_ts: now_ts,
            window_hours,
            analyzed_count: 0,
            sections: Vec::new(),
        };
    }

    let mut urgent_items = Vec::new();
    let mut bill_items = Vec::new();
    let mut followup_items = Vec::new();
    let mut highlight_items = Vec::new();

    for c in candidates {
        let short_snippet: String = c.snippet.trim().chars().take(120).collect();
        if c.needs_reply {
            let summary = if !c.attachment_names.is_empty() {
                if is_zh {
                    format!(
                        "{} 发来需回复邮件（含附件 {}）：{}",
                        c.sender_name,
                        c.attachment_names.join("、"),
                        short_snippet
                    )
                } else {
                    format!(
                        "{} is waiting for your reply (attachments: {}): {}",
                        c.sender_name,
                        c.attachment_names.join(", "),
                        short_snippet
                    )
                }
            } else if is_zh {
                format!("{} 正在等待回复：{}", c.sender_name, short_snippet)
            } else {
                format!(
                    "{} is waiting for a reply: {}",
                    c.sender_name, short_snippet
                )
            };
            urgent_items.push(BriefingItem {
                message_id: c.message_id.clone(),
                sender_name: c.sender_name.clone(),
                subject: c.subject.clone(),
                summary,
                urgency: BriefingUrgency::High,
                date_ts: c.date_ts,
            });
        } else if c.follow_up_at_ts.is_some() || c.snooze_until_ts.is_some() {
            let summary = if c.snooze_until_ts.is_some() {
                if is_zh {
                    format!("已延后提醒的邮件（{}）：{}", c.sender_name, short_snippet)
                } else {
                    format!("Snoozed reminder from {}: {}", c.sender_name, short_snippet)
                }
            } else if is_zh {
                format!("已设跟进提醒：{}", short_snippet)
            } else {
                format!("Scheduled follow-up reminder: {}", short_snippet)
            };
            followup_items.push(BriefingItem {
                message_id: c.message_id.clone(),
                sender_name: c.sender_name.clone(),
                subject: c.subject.clone(),
                summary,
                urgency: BriefingUrgency::Normal,
                date_ts: c.date_ts,
            });
        } else if is_bill_or_delivery_candidate(c) {
            let summary = if !c.attachment_names.is_empty() {
                if is_zh {
                    format!(
                        "{} 账单/收据（附件：{}）：{}",
                        c.sender_name,
                        c.attachment_names.join("、"),
                        short_snippet
                    )
                } else {
                    format!(
                        "{} billing notice (attachments: {}): {}",
                        c.sender_name,
                        c.attachment_names.join(", "),
                        short_snippet
                    )
                }
            } else if is_zh {
                format!("{} 账单动态：{}", c.sender_name, short_snippet)
            } else {
                format!("{} billing update: {}", c.sender_name, short_snippet)
            };
            bill_items.push(BriefingItem {
                message_id: c.message_id.clone(),
                sender_name: c.sender_name.clone(),
                subject: c.subject.clone(),
                summary,
                urgency: BriefingUrgency::Normal,
                date_ts: c.date_ts,
            });
        } else if (!c.is_read || c.is_starred)
            && highlight_items.len() < 4
            && !c.subject.to_ascii_lowercase().contains("verify")
            && !c.subject.contains("验证码")
        {
            let urgency = if c.subject.to_ascii_lowercase().contains("failed") {
                BriefingUrgency::High
            } else {
                BriefingUrgency::Low
            };
            highlight_items.push(BriefingItem {
                message_id: c.message_id.clone(),
                sender_name: c.sender_name.clone(),
                subject: c.subject.clone(),
                summary: short_snippet,
                urgency,
                date_ts: c.date_ts,
            });
        }
    }

    let mut sections = Vec::new();
    if !urgent_items.is_empty() {
        sections.push(BriefingSection {
            kind: BriefingSectionKind::UrgentReplies,
            title: if is_zh {
                "待优先回复".to_owned()
            } else {
                "Urgent Replies".to_owned()
            },
            items: urgent_items,
        });
    }
    if !bill_items.is_empty() {
        sections.push(BriefingSection {
            kind: BriefingSectionKind::BillsAndDeliveries,
            title: if is_zh {
                "账单与物流".to_owned()
            } else {
                "Bills & Deliveries".to_owned()
            },
            items: bill_items,
        });
    }
    if !followup_items.is_empty() {
        sections.push(BriefingSection {
            kind: BriefingSectionKind::FollowUps,
            title: if is_zh {
                "跟进与稍后处理".to_owned()
            } else {
                "Follow-Ups & Snoozed".to_owned()
            },
            items: followup_items,
        });
    }
    if !highlight_items.is_empty() {
        sections.push(BriefingSection {
            kind: BriefingSectionKind::Highlights,
            title: if is_zh {
                "重要动态".to_owned()
            } else {
                "Highlights".to_owned()
            },
            items: highlight_items,
        });
    }

    let urgent_n = sections
        .iter()
        .find(|s| s.kind == BriefingSectionKind::UrgentReplies)
        .map(|s| s.items.len())
        .unwrap_or(0);
    let bills_n = sections
        .iter()
        .find(|s| s.kind == BriefingSectionKind::BillsAndDeliveries)
        .map(|s| s.items.len())
        .unwrap_or(0);
    let follow_n = sections
        .iter()
        .find(|s| s.kind == BriefingSectionKind::FollowUps)
        .map(|s| s.items.len())
        .unwrap_or(0);

    let headline = if is_zh {
        format!(
            "过去 {window_hours} 小时共分析 {} 封邮件：{urgent_n} 封待回复、{bills_n} 封账单/收据、{follow_n} 项跟进提醒。",
            candidates.len()
        )
    } else {
        format!(
            "Analyzed {} emails from the last {window_hours}h: {urgent_n} urgent replies, {bills_n} bills/receipts, and {follow_n} follow-ups.",
            candidates.len()
        )
    };

    let raw = AiDailyBriefingResult {
        headline,
        generated_at_ts: now_ts,
        window_hours,
        analyzed_count: candidates.len(),
        sections,
    };
    sanitize_briefing_result(raw, candidates)
}

async fn handle_ai_daily_briefing(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiDailyBriefingParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let window_hours = p.window_hours.unwrap_or(48).clamp(1, 720);
    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    let settings = state.store.get_settings().await.unwrap_or_default();
    let output_lang = settings.ai.resolved_output_language(p.locale.as_deref());

    if !settings.ai.is_configured() && !state.config.demo_mode {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, AI_NOT_CONFIGURED_MSG);
    }

    let candidates = match state
        .store
        .collect_briefing_candidates(window_hours, now, 24)
        .await
    {
        Ok(c) => c,
        Err(e) => return map_store_err(id, e),
    };

    if settings.ai.is_configured() {
        let cache_key =
            build_briefing_cache_key(&settings, output_lang.as_deref(), window_hours, &candidates);
        if !p.force_refresh
            && let Ok(Some(cached_json)) = state.store.get_ai_cache(cache_key.clone()).await
            && let Ok(cached) = serde_json::from_str::<AiDailyBriefingResult>(&cached_json)
        {
            return RpcResponse::ok(id, serde_json::to_value(cached).unwrap_or(Value::Null));
        }

        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::new(settings.ai.clone(), api_key) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };

        return match client
            .generate_daily_briefing(&candidates, window_hours, output_lang.as_deref())
            .await
        {
            Ok(res) => {
                if let Ok(json_str) = serde_json::to_string(&res) {
                    let _ = state
                        .store
                        .set_ai_cache(cache_key, "ai.daily_briefing".to_owned(), json_str)
                        .await;
                }
                RpcResponse::ok(id, serde_json::to_value(res).unwrap_or(Value::Null))
            }
            Err(plume_core::CoreError::InvalidArgument(msg)) => {
                RpcResponse::err(id, ERR_INVALID_PARAMS, msg)
            }
            Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
    }

    let demo_res = build_demo_daily_briefing(
        &candidates,
        window_hours,
        now,
        output_lang.as_deref().or(p.locale.as_deref()),
    );
    RpcResponse::ok(id, serde_json::to_value(demo_res).unwrap_or(Value::Null))
}

fn build_demo_ask_inbox(
    question: &str,
    candidates: &[RagEmailCandidate],
    locale: Option<&str>,
) -> AiAskInboxResult {
    let is_zh = match locale.map(str::trim).filter(|s| !s.is_empty()) {
        Some(l) => l.to_ascii_lowercase().starts_with("zh"),
        None => question
            .chars()
            .any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
    };

    if candidates.is_empty() {
        let answer = if is_zh {
            "在本地收件箱中未找到与该问题匹配的邮件，请尝试换一个关键词或发件人名称。".to_owned()
        } else {
            "No matching emails were found in the local mailbox. Try a different sender name, subject keyword, or attachment filename."
                .to_owned()
        };
        return AiAskInboxResult {
            answer,
            citations: Vec::new(),
            retrieved_count: 0,
        };
    }

    let entity_keywords: Vec<String> = extract_rag_keywords(question)
        .into_iter()
        .filter(|kw| !is_generic_rag_intent_token(kw))
        .map(|kw| kw.to_ascii_lowercase())
        .collect();

    let focused: Vec<&RagEmailCandidate> = if !entity_keywords.is_empty() {
        let entity_hits: Vec<&RagEmailCandidate> = candidates
            .iter()
            .filter(|c| {
                let haystack = format!(
                    "{} {} {} {} {} {}",
                    c.sender_name,
                    c.sender_addr,
                    c.subject,
                    c.snippet,
                    c.excerpt,
                    c.attachment_names.join(" ")
                )
                .to_ascii_lowercase();
                entity_keywords.iter().any(|kw| haystack.contains(kw))
            })
            .collect();
        if !entity_hits.is_empty() {
            entity_hits.into_iter().take(4).collect()
        } else {
            candidates.iter().take(4).collect()
        }
    } else {
        candidates.iter().take(4).collect()
    };

    let mut lines = Vec::with_capacity(focused.len() + 1);
    if is_zh {
        lines.push(format!(
            "根据本地检索到的 {} 封相关邮件，为你整理结果如下：",
            focused.len()
        ));
        for c in &focused {
            let short_snippet: String = c.snippet.trim().chars().take(120).collect();
            if !c.attachment_names.is_empty() {
                lines.push(format!(
                    "• {}（《{}》）包含附件：{}。摘要：{}",
                    c.sender_name,
                    c.subject,
                    c.attachment_names.join("、"),
                    short_snippet
                ));
            } else {
                lines.push(format!(
                    "• {}（《{}》）：{}",
                    c.sender_name, c.subject, short_snippet
                ));
            }
        }
    } else {
        lines.push(format!(
            "Based on {} matching emails retrieved locally:",
            focused.len()
        ));
        for c in &focused {
            let short_snippet: String = c.snippet.trim().chars().take(120).collect();
            if !c.attachment_names.is_empty() {
                lines.push(format!(
                    "• {} — \"{}\" (attachments: {}): {}",
                    c.sender_name,
                    c.subject,
                    c.attachment_names.join(", "),
                    short_snippet
                ));
            } else {
                lines.push(format!(
                    "• {} — \"{}\": {}",
                    c.sender_name, c.subject, short_snippet
                ));
            }
        }
    }

    let cited_ids: Vec<String> = focused.iter().map(|c| c.message_id.0.clone()).collect();
    let citations = sanitize_ask_citations(&cited_ids, candidates);

    AiAskInboxResult {
        answer: lines.join("\n"),
        citations,
        retrieved_count: candidates.len(),
    }
}

async fn handle_ai_ask_inbox(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: AiAskInboxParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let question = p.question.trim();
    if question.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "question must not be empty");
    }

    let settings = state.store.get_settings().await.unwrap_or_default();
    let output_lang = settings.ai.resolved_output_language(p.locale.as_deref());

    if !settings.ai.is_configured() && !state.config.demo_mode {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, AI_NOT_CONFIGURED_MSG);
    }

    let candidates = match state
        .store
        .retrieve_inbox_rag_context(question.to_owned(), p.account_id, 10)
        .await
    {
        Ok(c) => c,
        Err(e) => return map_store_err(id, e),
    };

    if settings.ai.is_configured() {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::new(settings.ai.clone(), api_key) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
        return match client
            .ask_inbox(question, &candidates, output_lang.as_deref())
            .await
        {
            Ok(res) => RpcResponse::ok(id, serde_json::to_value(res).unwrap_or(Value::Null)),
            Err(plume_core::CoreError::InvalidArgument(msg)) => {
                RpcResponse::err(id, ERR_INVALID_PARAMS, msg)
            }
            Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
    }

    let demo_res = build_demo_ask_inbox(
        question,
        &candidates,
        output_lang.as_deref().or(p.locale.as_deref()),
    );
    RpcResponse::ok(id, serde_json::to_value(demo_res).unwrap_or(Value::Null))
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
        #[serde(default)]
        thread_id: Option<String>,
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

    static NEXT_DEMO_SIM_UID: std::sync::atomic::AtomicU32 = std::sync::atomic::AtomicU32::new(1);

    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    let seq = NEXT_DEMO_SIM_UID.fetch_add(1, Ordering::Relaxed);
    let uid_num = (((now as u64) % 100_000) as u32) + 50_000 + seq;
    let folder = FolderPath::new("INBOX");
    let msg_id = MessageId::new(format!("{}:{}:{}", account_id, folder, uid_num));
    let existed_before = state
        .store
        .message_exists(msg_id.clone())
        .await
        .unwrap_or(false);
    let thread_id = p
        .thread_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .unwrap_or_else(|| msg_id.0.clone());
    let thread_muted = state
        .store
        .is_thread_muted(thread_id.clone())
        .await
        .unwrap_or(false);
    let from = plume_core::EmailAddress {
        name: p.from_name.clone(),
        address: p.from_address.clone(),
    };
    let otp = plume_core::extract_verification_code_rich(&plume_core::OtpExtractionInput {
        from_addr: &from.address,
        from_name: from.name.as_deref(),
        subject: &p.subject,
        text_body: &p.body,
        html_body: None,
    })
    .extracted;
    let otp_code = otp.as_ref().map(|o| o.code.clone());
    let otp_service = otp.as_ref().and_then(|o| o.service.clone());
    let needs_reply = plume_core::should_mark_needs_reply(&plume_core::NeedsReplyInput {
        is_inbox: true,
        is_read: thread_muted,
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

    let triage = plume_core::classify_message(&plume_core::TriageInput {
        has_otp: otp_code.is_some(),
        is_automated_header: false,
        has_list_unsubscribe: false,
        from_addr: &from.address,
        from_name: from.name.as_deref(),
        own_account_addr: Some("jiabin@gmail.com"),
        subject: &p.subject,
        text_body: &p.body,
        html_body: None,
        in_reply_to: None,
        to_count: 1,
    });

    let mut summary = plume_core::MessageSummary {
        id: msg_id.clone(),
        account_id: account_id.clone(),
        folder_path: folder.clone(),
        uid: plume_core::MessageUid(uid_num),
        message_id_header: Some(format!("<demo-{now}-{seq}@plume.local>")),
        thread_id: thread_id.clone(),
        subject: p.subject.clone(),
        from: from.clone(),
        to: vec![plume_core::EmailAddress::new(None, "jiabin@gmail.com")],
        date_ts: now,
        snippet: snippet.clone(),
        is_read: thread_muted,
        is_starred: false,
        is_draft: false,
        has_attachments: false,
        needs_reply,
        snooze_until_ts: None,
        follow_up_at_ts: None,
        otp_code: otp_code.clone(),
        otp_service: otp_service.clone(),
        category: triage.category,
        category_source: "rule".to_owned(),
        unsubscribe_url: None,
        unsubscribe_mailto: None,
        unsubscribe_one_click: false,
        is_vip: false,
        is_pinned: false,
        is_muted: thread_muted,
        labels: Vec::new(),
    };

    let input = UpsertMessageInput {
        id: msg_id.clone(),
        account_id: account_id.clone(),
        folder_path: folder,
        uid: plume_core::MessageUid(uid_num),
        message_id_header: summary.message_id_header.clone(),
        thread_id,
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
        is_read: thread_muted,
        is_starred: false,
        is_draft: false,
        needs_reply,
        snooze_until_ts: None,
        follow_up_at_ts: None,
        otp_code: otp_code.clone(),
        otp_service: otp_service.clone(),
        is_automated: false,
        list_unsubscribe_url: None,
        list_unsubscribe_mailto: None,
        list_unsubscribe_post: false,
        authentication_results: None,
        reply_to: None,
        raw_size: 1024,
    };

    if let Err(e) = state.store.upsert_message(input).await {
        return RpcResponse::err(id, ERR_INTERNAL, e.to_string());
    }

    let mut suppress_new_message = thread_muted;
    if !existed_before {
        match state
            .store
            .apply_enabled_rules_to_message(msg_id.clone(), now)
            .await
        {
            Ok(res) if !res.matched_rule_ids.is_empty() => {
                let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                    message_id: msg_id.clone(),
                    account_id: account_id.clone(),
                });
                if res.marked_read || res.archived_or_moved {
                    suppress_new_message = true;
                }
            }
            Ok(_) => {}
            Err(err) => {
                tracing::warn!(
                    account = %account_id,
                    message_id = %msg_id,
                    error = %err,
                    "failed to evaluate mail rules on simulated incoming message"
                );
            }
        }
        if let Ok(refreshed) = state.store.get_message_summary(msg_id.clone()).await {
            summary = refreshed;
        }
    }

    if let Some(code) = otp_code.clone() {
        let _ = state.events_tx.send(DaemonEvent::VerificationCodeDetected {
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

    if !suppress_new_message {
        let _ = state.events_tx.send(DaemonEvent::NewMessage {
            message: Box::new(summary.clone()),
        });
    }
    emit_counts(state).await;

    RpcResponse::ok(
        id,
        json!({
            "message_id": msg_id.0,
            "otp_code": otp_code,
        }),
    )
}

fn is_calendar_attachment(att: &plume_core::AttachmentMeta) -> bool {
    att.content_type.to_ascii_lowercase().contains("calendar")
        || att.filename.to_ascii_lowercase().ends_with(".ics")
}

fn push_unique_invites(
    invites: &mut Vec<CalendarInvite>,
    seen: &mut std::collections::HashSet<(String, String)>,
    parsed: Vec<CalendarInvite>,
) {
    for inv in parsed {
        let key = (inv.uid.clone(), inv.start_raw.clone());
        if seen.insert(key) {
            invites.push(inv);
        }
    }
}

const MAX_CALENDAR_ATTACHMENT_BYTES: u64 = 256 * 1024;
const CALENDAR_INVITE_CACHE_CAPACITY: usize = 128;

struct CalendarInviteCache {
    entries: std::collections::HashMap<String, Vec<CalendarInvite>>,
    order: std::collections::VecDeque<String>,
}

impl CalendarInviteCache {
    fn new() -> Self {
        Self {
            entries: std::collections::HashMap::new(),
            order: std::collections::VecDeque::new(),
        }
    }

    fn get(&self, key: &str) -> Option<Vec<CalendarInvite>> {
        self.entries.get(key).cloned()
    }

    fn insert(&mut self, key: String, value: Vec<CalendarInvite>) {
        if let Some(existing) = self.entries.get_mut(&key) {
            *existing = value;
            return;
        }
        while self.entries.len() >= CALENDAR_INVITE_CACHE_CAPACITY {
            if let Some(oldest) = self.order.pop_front() {
                self.entries.remove(&oldest);
            } else {
                break;
            }
        }
        self.order.push_back(key.clone());
        self.entries.insert(key, value);
    }
}

fn calendar_invite_cache() -> &'static std::sync::Mutex<CalendarInviteCache> {
    static CACHE: std::sync::OnceLock<std::sync::Mutex<CalendarInviteCache>> =
        std::sync::OnceLock::new();
    CACHE.get_or_init(|| std::sync::Mutex::new(CalendarInviteCache::new()))
}

async fn populate_calendar_invites(
    state: &Arc<DaemonState>,
    detail: &mut plume_core::MessageDetail,
) {
    let mut invites: Vec<CalendarInvite> = Vec::new();
    let mut seen: std::collections::HashSet<(String, String)> = std::collections::HashSet::new();

    // 1. Parse calendar blocks embedded in plain text body first (zero I/O).
    for block in extract_calendar_blocks_from_text(&detail.text_body) {
        push_unique_invites(&mut invites, &mut seen, parse_calendar_invites(&block));
    }

    // 2. Parse `.ics` / `text/calendar` attachments.
    let cal_attachments: Vec<plume_core::AttachmentMeta> = detail
        .attachments
        .iter()
        .filter(|att| is_calendar_attachment(att))
        .cloned()
        .collect();

    if !cal_attachments.is_empty() {
        if state.config.demo_mode {
            for att in &cal_attachments {
                let (_, _, bytes) = demo::demo_attachment_bytes(&att.part_id);
                let text = String::from_utf8_lossy(&bytes);
                push_unique_invites(&mut invites, &mut seen, parse_calendar_invites(&text));
            }
        } else if invites.is_empty() {
            let mut to_fetch = Vec::new();
            for att in cal_attachments.iter().take(2) {
                if att.size_bytes > MAX_CALENDAR_ATTACHMENT_BYTES {
                    tracing::debug!(
                        message_id = %detail.summary.id,
                        part_id = %att.part_id,
                        size_bytes = att.size_bytes,
                        "skipping oversized calendar attachment fetch"
                    );
                    continue;
                }
                let cache_key = format!(
                    "{}|{}|{}|{}|{}",
                    detail.summary.account_id,
                    detail.summary.id,
                    att.part_id,
                    detail.summary.date_ts,
                    att.size_bytes
                );
                let cached = calendar_invite_cache()
                    .lock()
                    .ok()
                    .and_then(|c| c.get(&cache_key));
                if let Some(cached_invites) = cached {
                    push_unique_invites(&mut invites, &mut seen, cached_invites);
                } else {
                    to_fetch.push((att, cache_key));
                }
            }

            if !to_fetch.is_empty()
                && let Ok(cfg) = state
                    .store
                    .get_account_config(detail.summary.account_id.clone())
                    .await
            {
                let secret = resolve_account_secret(state, &cfg)
                    .await
                    .unwrap_or_else(|_| SecretValue::new(""));
                if let Ok(backend) = build_backend(&cfg, secret) {
                    for (att, cache_key) in to_fetch {
                        let fetch_fut = backend.fetch_attachment(
                            &detail.summary.folder_path,
                            detail.summary.uid,
                            &att.part_id,
                        );
                        match tokio::time::timeout(std::time::Duration::from_secs(4), fetch_fut)
                            .await
                        {
                            Ok(Ok((_, bytes))) => {
                                let parsed = if bytes.len() as u64 <= MAX_CALENDAR_ATTACHMENT_BYTES
                                {
                                    let text = String::from_utf8_lossy(&bytes);
                                    parse_calendar_invites(&text)
                                } else {
                                    Vec::new()
                                };
                                if let Ok(mut cache) = calendar_invite_cache().lock() {
                                    cache.insert(cache_key, parsed.clone());
                                }
                                push_unique_invites(&mut invites, &mut seen, parsed);
                            }
                            Ok(Err(err)) => {
                                tracing::debug!(
                                    message_id = %detail.summary.id,
                                    part_id = %att.part_id,
                                    error = %err,
                                    "best-effort calendar attachment fetch failed"
                                );
                            }
                            Err(_) => {
                                tracing::debug!(
                                    message_id = %detail.summary.id,
                                    part_id = %att.part_id,
                                    "best-effort calendar attachment fetch timed out"
                                );
                            }
                        }
                    }
                }
            }
        }
    }

    // 3. Fallback: scan HTML body if still empty.
    if invites.is_empty()
        && let Some(ref html) = detail.html_body
    {
        for block in extract_calendar_blocks_from_text(html) {
            push_unique_invites(&mut invites, &mut seen, parse_calendar_invites(&block));
        }
    }

    detail.calendar_invites = invites;
}

struct RemoteLabelSyncTarget {
    message_id: MessageId,
    account_id: AccountId,
    folder_path: FolderPath,
    uid: MessageUid,
    subject: String,
    message_id_header: Option<String>,
    previous_label_names: Vec<String>,
}

struct RemoteLabelSyncDiff {
    message_id: MessageId,
    folder_path: FolderPath,
    uid: MessageUid,
    subject: String,
    message_id_header: Option<String>,
    added: Vec<String>,
    removed: Vec<String>,
}

async fn capture_remote_label_sync_targets(
    state: &Arc<DaemonState>,
    message_ids: &[MessageId],
) -> Vec<RemoteLabelSyncTarget> {
    let mut seen = std::collections::HashSet::with_capacity(message_ids.len());
    let mut targets = Vec::with_capacity(message_ids.len());
    for msg_id in message_ids {
        if !seen.insert(msg_id.clone()) {
            continue;
        }
        if let Ok(summary) = state.store.get_message_summary(msg_id.clone()).await {
            targets.push(RemoteLabelSyncTarget {
                message_id: summary.id,
                account_id: summary.account_id,
                folder_path: summary.folder_path,
                uid: summary.uid,
                subject: summary.subject,
                message_id_header: summary.message_id_header,
                previous_label_names: summary.labels.into_iter().map(|l| l.name).collect(),
            });
        }
    }
    targets
}

async fn sync_labels_to_remote_best_effort(
    state: Arc<DaemonState>,
    targets: Vec<RemoteLabelSyncTarget>,
) {
    let mut by_account: std::collections::HashMap<AccountId, Vec<RemoteLabelSyncDiff>> =
        std::collections::HashMap::new();

    for target in targets {
        let Ok(updated) = state
            .store
            .get_message_summary(target.message_id.clone())
            .await
        else {
            continue;
        };
        let current_names: Vec<String> = updated.labels.into_iter().map(|l| l.name).collect();
        let prev_set: std::collections::HashSet<&str> = target
            .previous_label_names
            .iter()
            .map(String::as_str)
            .collect();
        let curr_set: std::collections::HashSet<&str> =
            current_names.iter().map(String::as_str).collect();

        let added: Vec<String> = current_names
            .iter()
            .filter(|name| !prev_set.contains(name.as_str()))
            .cloned()
            .collect();
        let removed: Vec<String> = target
            .previous_label_names
            .iter()
            .filter(|name| !curr_set.contains(name.as_str()))
            .cloned()
            .collect();

        if added.is_empty() && removed.is_empty() {
            continue;
        }

        by_account
            .entry(target.account_id)
            .or_default()
            .push(RemoteLabelSyncDiff {
                message_id: target.message_id,
                folder_path: target.folder_path,
                uid: target.uid,
                subject: target.subject,
                message_id_header: target.message_id_header,
                added,
                removed,
            });
    }

    if by_account.is_empty() {
        return;
    }

    tokio::spawn(async move {
        for (account_id, diffs) in by_account {
            let account_lock = state.account_label_sync_lock(&account_id);
            let _guard = account_lock.lock().await;

            let backend_res: Result<Box<dyn MailBackend>, String> = async {
                let cfg = state
                    .store
                    .get_account_config(account_id.clone())
                    .await
                    .map_err(|e| e.to_string())?;
                let secret = resolve_account_secret(&state, &cfg).await?;
                build_backend(&cfg, secret).map_err(|e| e.to_string())
            }
            .await;

            let mut queued_any = false;
            let now = time::OffsetDateTime::now_utc().unix_timestamp();

            match backend_res {
                Ok(backend) => {
                    for diff in diffs {
                        if let Err(err) = backend
                            .sync_message_labels(
                                &diff.folder_path,
                                diff.uid,
                                diff.message_id_header.as_deref(),
                                &diff.added,
                                &diff.removed,
                            )
                            .await
                        {
                            tracing::warn!(
                                account_id = %account_id,
                                folder = %diff.folder_path,
                                uid = diff.uid.0,
                                error = %err,
                                "best-effort remote label sync failed; queueing offline mutation"
                            );
                            let msg_id = diff.message_id.clone();
                            if let Err(enqueue_err) = state
                                .store
                                .enqueue_offline_mutation(
                                    EnqueueOfflineMutationInput::new(
                                        account_id.clone(),
                                        diff.message_id,
                                        diff.folder_path,
                                        diff.uid,
                                        diff.subject,
                                        OfflineMutationPayload::SetLabels {
                                            message_id_header: diff.message_id_header,
                                            added: diff.added,
                                            removed: diff.removed,
                                        },
                                        Some(err.to_string()),
                                    ),
                                    now,
                                )
                                .await
                            {
                                tracing::warn!(
                                    account_id = %account_id,
                                    message_id = %msg_id,
                                    error = %enqueue_err,
                                    "failed to enqueue offline label mutation"
                                );
                            } else {
                                queued_any = true;
                            }
                        }
                    }
                    backend.close().await;
                }
                Err(err) => {
                    tracing::warn!(
                        account_id = %account_id,
                        error = %err,
                        "remote label sync backend unavailable; queueing offline mutations"
                    );
                    for diff in diffs {
                        let msg_id = diff.message_id.clone();
                        if let Err(enqueue_err) = state
                            .store
                            .enqueue_offline_mutation(
                                EnqueueOfflineMutationInput::new(
                                    account_id.clone(),
                                    diff.message_id,
                                    diff.folder_path,
                                    diff.uid,
                                    diff.subject,
                                    OfflineMutationPayload::SetLabels {
                                        message_id_header: diff.message_id_header,
                                        added: diff.added,
                                        removed: diff.removed,
                                    },
                                    Some(err.clone()),
                                ),
                                now,
                            )
                            .await
                        {
                            tracing::warn!(
                                account_id = %account_id,
                                message_id = %msg_id,
                                error = %enqueue_err,
                                "failed to enqueue offline label mutation"
                            );
                        } else {
                            queued_any = true;
                        }
                    }
                }
            }

            if queued_any {
                emit_offline_queue_updated(&state).await;
            }
        }
    });
}

pub(crate) async fn emit_offline_queue_updated(state: &Arc<DaemonState>) {
    if let Ok(snapshot) = state.store.list_offline_mutations().await {
        let _ = state
            .events_tx
            .send(DaemonEvent::OfflineQueueUpdated { snapshot });
    }
}

fn spawn_overflow_offline_mutation_replay(
    bg_state: Arc<DaemonState>,
    overflow: Vec<plume_core::OfflineMutationItem>,
) -> tokio::task::JoinHandle<()> {
    tokio::spawn(async move {
        let mut shutdown_rx = bg_state.shutdown_tx.subscribe();
        if *shutdown_rx.borrow() {
            return;
        }
        let _queue_guard = tokio::select! {
            biased;
            _ = shutdown_rx.wait_for(|&stopped| stopped) => {
                tracing::debug!("cancelling overflow offline mutation replay before lock acquisition due to daemon shutdown");
                return;
            }
            guard = bg_state.offline_queue_lock.lock() => guard,
        };
        if *bg_state.shutdown_tx.borrow() {
            return;
        }
        replay_offline_mutation_batch(&bg_state, overflow).await;
        if !*bg_state.shutdown_tx.borrow() {
            emit_offline_queue_updated(&bg_state).await;
        }
    })
}

async fn replay_offline_mutation_batch(
    state: &Arc<DaemonState>,
    items: Vec<plume_core::OfflineMutationItem>,
) {
    for item in items {
        if *state.shutdown_tx.borrow() {
            tracing::debug!("stopping offline mutation batch replay due to daemon shutdown");
            break;
        }
        let step_now = time::OffsetDateTime::now_utc().unix_timestamp();
        let claimed = match state
            .store
            .mark_offline_mutation_retrying(item.id.clone(), step_now)
            .await
        {
            Ok(Some(claimed)) => claimed,
            Ok(None) => continue,
            Err(err) => {
                tracing::warn!(
                    mutation_id = %item.id,
                    error = %err,
                    "failed to claim offline mutation during retry_now"
                );
                continue;
            }
        };

        let expected_ts = Some(claimed.updated_at_ts);
        match crate::scheduler::replay_offline_mutation(state, &claimed).await {
            Ok(()) => {
                if let Err(err) = state
                    .store
                    .complete_offline_mutation(claimed.id.clone(), expected_ts)
                    .await
                {
                    tracing::warn!(
                        mutation_id = %claimed.id,
                        error = %err,
                        "failed to complete offline mutation during retry_now"
                    );
                }
            }
            Err(err) => {
                let fail_now = time::OffsetDateTime::now_utc().unix_timestamp();
                if let Err(store_err) = state
                    .store
                    .reschedule_offline_mutation(claimed.id.clone(), err, fail_now, expected_ts)
                    .await
                {
                    tracing::warn!(
                        mutation_id = %claimed.id,
                        error = %store_err,
                        "failed to reschedule offline mutation during retry_now"
                    );
                }
            }
        }
    }
}

async fn enqueue_offline_mutation_and_notify(
    state: &Arc<DaemonState>,
    input: EnqueueOfflineMutationInput,
) {
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    let msg_id = input.message_id.clone();
    match state.store.enqueue_offline_mutation(input, now).await {
        Ok(_) => emit_offline_queue_updated(state).await,
        Err(err) => {
            tracing::warn!(
                message_id = %msg_id,
                error = %err,
                "failed to enqueue offline mutation"
            );
        }
    }
}

/// Validates that an identifier is a single path-safe directory segment
/// (rejecting empty strings, `.`, `..`, `/`, `\`, and control characters).
pub(crate) fn sanitize_cache_path_segment(raw: &str) -> Option<&str> {
    if raw.is_empty()
        || raw == "."
        || raw == ".."
        || raw.contains('/')
        || raw.contains('\\')
        || raw.chars().any(char::is_control)
    {
        return None;
    }
    let mut comps = std::path::Path::new(raw).components();
    match (comps.next(), comps.next()) {
        (Some(std::path::Component::Normal(_)), None) => Some(raw),
        _ => None,
    }
}

#[cfg(test)]
mod offline_queue_tests {
    use super::*;
    use crate::{DaemonConfig, ServeMode};
    use plume_core::{OfflineMutationKind, OfflineQueueSnapshot, Vault};
    use plume_store::Store;
    use std::collections::{HashMap, HashSet};
    use std::path::PathBuf;
    use std::time::Instant;
    use tokio::sync::{Mutex, broadcast, watch};

    async fn build_state(demo_mode: bool) -> (Arc<DaemonState>, PathBuf) {
        build_state_with_seed(demo_mode, true).await
    }

    async fn build_state_unseeded(demo_mode: bool) -> (Arc<DaemonState>, PathBuf) {
        build_state_with_seed(demo_mode, false).await
    }

    async fn build_state_with_seed(
        demo_mode: bool,
        seed_demo: bool,
    ) -> (Arc<DaemonState>, PathBuf) {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-oq-test-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open_in_memory().unwrap();
        if seed_demo {
            demo::seed_demo_data(&store).await.unwrap();
        } else {
            store
                .upsert_account(plume_core::AccountConfig {
                    id: AccountId::new("work"),
                    display_name: "Work".to_owned(),
                    email: plume_core::EmailAddress::new(
                        Some("Test User".to_owned()),
                        "work@example.com",
                    ),
                    color: plume_core::AccountColor::Blue,
                    protocol: plume_core::AccountProtocol::ImapSmtp,
                    imap: None,
                    smtp: None,
                    oauth: None,
                    proxy: None,
                    signature: None,
                    enabled: true,
                    sync_on_start: false,
                    jmap_session_url: None,
                    secret: None,
                })
                .await
                .unwrap();
        }
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(64);
        let (shutdown_tx, _) = watch::channel(false);
        let (sync_config_tx, _) = watch::channel(0u64);
        let state = Arc::new(DaemonState {
            config: DaemonConfig {
                home_dir: dir.clone(),
                mode: ServeMode::Socket,
                socket_path: None,
                http_listen: None,
                api_token: None,
                webhook_secret: None,
                demo_mode,
            },
            store,
            vault,
            uploads_dir,
            events_tx,
            shutdown_tx,
            sync_config_tx,
            active_account_syncs: Mutex::new(HashSet::new()),
            started_at: Instant::now(),
            api_token: None,
            webhook_secret: None,
            oauth_sessions: Mutex::new(HashMap::new()),
            active_ai_streams: Mutex::new(HashMap::new()),
            label_sync_locks: std::sync::Mutex::new(HashMap::new()),
            offline_queue_lock: Mutex::new(()),
            sync_health: std::sync::Mutex::new(HashMap::new()),
        });
        (state, dir)
    }

    #[tokio::test]
    async fn demo_offline_queue_list_retry_and_discard_work_end_to_end() {
        let (state, dir) = build_state(true).await;

        // 1. Demo mode pre-seeds 2 items (1 pending, 1 failed)
        let list_resp =
            dispatch_rpc(&state, RpcRequest::new("offline_queue.list", json!({}))).await;
        assert!(list_resp.error.is_none());
        let snap: OfflineQueueSnapshot = serde_json::from_value(list_resp.result.unwrap()).unwrap();
        assert_eq!(snap.total_count, 2);
        assert_eq!(snap.pending_count, 1);
        assert_eq!(snap.failed_count, 1);

        // 2. Retry pending item completes it immediately in demo mode
        let pending_id = snap
            .items
            .iter()
            .find(|i| i.status == OfflineMutationStatus::Pending)
            .unwrap()
            .id
            .clone();
        let retry_pending = dispatch_rpc(
            &state,
            RpcRequest::new(
                "offline_queue.retry_now",
                json!({ "mutation_id": pending_id }),
            ),
        )
        .await;
        assert!(retry_pending.error.is_none());
        let after_pending: OfflineQueueSnapshot =
            serde_json::from_value(retry_pending.result.unwrap()).unwrap();
        assert_eq!(after_pending.total_count, 1);
        assert_eq!(after_pending.failed_count, 1);

        // 3. Retry failed item transitions it to pending in demo mode
        let failed_id = after_pending.items[0].id.clone();
        let retry_failed = dispatch_rpc(
            &state,
            RpcRequest::new(
                "offline_queue.retry_now",
                json!({ "mutation_id": failed_id }),
            ),
        )
        .await;
        assert!(retry_failed.error.is_none());
        let after_failed: OfflineQueueSnapshot =
            serde_json::from_value(retry_failed.result.unwrap()).unwrap();
        assert_eq!(after_failed.total_count, 1);
        assert_eq!(after_failed.pending_count, 1);
        assert_eq!(after_failed.failed_count, 0);

        // 4. Discard removes remaining item cleanly
        let discard_resp = dispatch_rpc(
            &state,
            RpcRequest::new("offline_queue.discard", json!({ "mutation_id": failed_id })),
        )
        .await;
        assert!(discard_resp.error.is_none());
        let empty: OfflineQueueSnapshot =
            serde_json::from_value(discard_resp.result.unwrap()).unwrap();
        assert_eq!(empty.total_count, 0);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn real_mode_failed_remote_flag_update_enqueues_offline_mutation() {
        let (state, dir) = build_state(false).await;
        // Clear seeded demo queue items so we test fresh capture
        let existing = state.store.list_offline_mutations().await.unwrap();
        for item in existing.items {
            state.store.discard_offline_mutation(item.id).await.unwrap();
        }

        // Pick an existing seeded message; in real mode without vault credentials, remote sync fails
        // and must capture a SetFlags mutation into pending_mutations while still updating locally.
        let msgs = state
            .store
            .list_messages(ListMessagesQuery {
                smart_folder: None,
                account_id: Some(AccountId::new("gmail")),
                folder: Some(FolderPath::new("INBOX")),
                unread_only: false,
                sender: None,
                category_filter: None,
                label_id: None,
                limit: 1,
                offset: 0,
            })
            .await
            .unwrap();
        let target_id = msgs[0].id.clone();

        let resp = dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.set_flags",
                json!({
                    "message_id": target_id,
                    "flags": { "read": true, "starred": true }
                }),
            ),
        )
        .await;
        assert!(resp.error.is_none());

        let snap = state.store.list_offline_mutations().await.unwrap();
        assert_eq!(snap.total_count, 1);
        assert_eq!(snap.pending_count, 1);
        assert_eq!(snap.items[0].kind, OfflineMutationKind::SetFlags);
        assert_eq!(
            snap.items[0].payload,
            OfflineMutationPayload::SetFlags {
                read: Some(true),
                starred: Some(true),
            }
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn offline_queue_retry_now_rejects_invalid_params_and_accepts_null() {
        let (state, dir) = build_state(true).await;

        let before = state.store.list_offline_mutations().await.unwrap();
        assert_eq!(before.total_count, 2);

        // Malformed params (wrong field type) must return ERR_INVALID_PARAMS and NOT retry all items.
        let bad_resp = dispatch_rpc(
            &state,
            RpcRequest::new("offline_queue.retry_now", json!({ "mutation_id": 12345 })),
        )
        .await;
        let err = bad_resp
            .error
            .expect("invalid params must return RPC error");
        assert_eq!(err.code, ERR_INVALID_PARAMS);

        // Queue state must be untouched after invalid params error.
        let after_bad = state.store.list_offline_mutations().await.unwrap();
        assert_eq!(after_bad.total_count, 2);
        assert_eq!(after_bad.pending_count, 1);
        assert_eq!(after_bad.failed_count, 1);

        // Null params must still work as "retry all".
        let null_resp = dispatch_rpc(
            &state,
            RpcRequest::new("offline_queue.retry_now", Value::Null),
        )
        .await;
        assert!(null_resp.error.is_none());

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn offline_move_followed_by_flags_and_labels_inherits_origin_folder_and_replays_first() {
        let (state, dir) = build_state_unseeded(false).await;
        let now = time::OffsetDateTime::now_utc().unix_timestamp();
        let acct = AccountId::new("work");
        let msg_id = MessageId::new("work:INBOX:501");

        // 1. Offline MoveMessage from INBOX -> Archive
        let mv = state
            .store
            .enqueue_offline_mutation(
                EnqueueOfflineMutationInput::new(
                    acct.clone(),
                    msg_id.clone(),
                    FolderPath::new("INBOX"),
                    MessageUid(501),
                    "Moved then starred".to_owned(),
                    OfflineMutationPayload::MoveMessage {
                        to_folder: FolderPath::new("Archive"),
                    },
                    Some("offline".to_owned()),
                ),
                now - 60,
            )
            .await
            .unwrap()
            .unwrap();

        // 2. Subsequent SetFlags & SetLabels arrive with the local destination folder "Archive"
        let flg = state
            .store
            .enqueue_offline_mutation(
                EnqueueOfflineMutationInput::new(
                    acct.clone(),
                    msg_id.clone(),
                    FolderPath::new("Archive"),
                    MessageUid(501),
                    "Moved then starred".to_owned(),
                    OfflineMutationPayload::SetFlags {
                        read: Some(true),
                        starred: Some(true),
                    },
                    Some("offline".to_owned()),
                ),
                now - 50,
            )
            .await
            .unwrap()
            .unwrap();

        let lbl = state
            .store
            .enqueue_offline_mutation(
                EnqueueOfflineMutationInput::new(
                    acct.clone(),
                    msg_id.clone(),
                    FolderPath::new("Archive"),
                    MessageUid(501),
                    "Moved then starred".to_owned(),
                    OfflineMutationPayload::SetLabels {
                        message_id_header: Some("<501@example.com>".to_owned()),
                        added: vec!["VIP".to_owned()],
                        removed: vec![],
                    },
                    Some("offline".to_owned()),
                ),
                now - 40,
            )
            .await
            .unwrap()
            .unwrap();

        // Both must inherit the pending MoveMessage's original remote folder "INBOX"
        assert_eq!(flg.folder_path.as_str(), "INBOX");
        assert_eq!(lbl.folder_path.as_str(), "INBOX");

        // Due replay ordering must place SetFlags & SetLabels BEFORE MoveMessage
        let due = state
            .store
            .list_due_offline_mutations(now + 1000, 20)
            .await
            .unwrap();
        let ids: Vec<&str> = due
            .iter()
            .filter(|i| i.message_id == msg_id)
            .map(|i| i.id.as_str())
            .collect();
        assert_eq!(ids, vec![flg.id.as_str(), lbl.id.as_str(), mv.id.as_str()]);

        // Force-retry ordering must match
        let forced = state
            .store
            .force_retry_offline_mutations(None, now)
            .await
            .unwrap();
        let forced_ids: Vec<&str> = forced
            .iter()
            .filter(|i| i.message_id == msg_id)
            .map(|i| i.id.as_str())
            .collect();
        assert_eq!(
            forced_ids,
            vec![flg.id.as_str(), lbl.id.as_str(), mv.id.as_str()]
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn offline_queue_retry_now_recovers_lease_expired_retrying_item() {
        let (state, dir) = build_state_unseeded(false).await;
        let now = time::OffsetDateTime::now_utc().unix_timestamp();

        let item = state
            .store
            .enqueue_offline_mutation(
                EnqueueOfflineMutationInput::new(
                    AccountId::new("work"),
                    MessageId::new("work:INBOX:701"),
                    FolderPath::new("INBOX"),
                    MessageUid(701),
                    "Stale retrying item".to_owned(),
                    OfflineMutationPayload::SetFlags {
                        read: Some(true),
                        starred: None,
                    },
                    Some("prior error".to_owned()),
                ),
                now - 900,
            )
            .await
            .unwrap()
            .unwrap();

        // Simulate a crashed replay that left the item stuck in 'retrying' 10 minutes ago
        let claimed = state
            .store
            .mark_offline_mutation_retrying(item.id.clone(), now - 600)
            .await
            .unwrap()
            .unwrap();
        assert_eq!(claimed.status, OfflineMutationStatus::Retrying);

        // retry_now must requeue the lease-expired 'retrying' row and attempt replay
        let resp = dispatch_rpc(
            &state,
            RpcRequest::new("offline_queue.retry_now", json!({ "mutation_id": item.id })),
        )
        .await;
        assert!(resp.error.is_none());

        // Replay attempted and failed (account missing) -> rescheduled out of stuck 'retrying'
        // with incremented attempts count.
        let snapshot = state.store.list_offline_mutations().await.unwrap();
        let recovered = snapshot
            .items
            .iter()
            .find(|m| m.id == item.id)
            .expect("item should still be tracked after failed replay");
        assert_ne!(
            recovered.status,
            OfflineMutationStatus::Retrying,
            "lease-expired retrying item must be recovered and replayed"
        );
        assert!(
            recovered.attempts >= 1,
            "recovered item should have recorded a new replay attempt"
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn offline_queue_retry_now_overflow_serializes_under_lock_and_stops_on_shutdown() {
        let (state, dir) = build_state_unseeded(false).await;
        let now = time::OffsetDateTime::now_utc().unix_timestamp();

        // Enqueue 5 overflow items directly to test lock serialization and shutdown cancellation
        let mut overflow_items = Vec::new();
        for idx in 1..=5u32 {
            let item = state
                .store
                .enqueue_offline_mutation(
                    EnqueueOfflineMutationInput::new(
                        AccountId::new("work"),
                        MessageId::new(format!("work:INBOX:{}", 800 + idx)),
                        FolderPath::new("INBOX"),
                        MessageUid(800 + idx),
                        format!("Overflow item {idx}"),
                        OfflineMutationPayload::SetFlags {
                            read: Some(true),
                            starred: None,
                        },
                        Some("offline".to_owned()),
                    ),
                    now - 60,
                )
                .await
                .unwrap()
                .unwrap();
            overflow_items.push(item);
        }

        let overflow_ids: HashSet<String> = overflow_items.iter().map(|m| m.id.clone()).collect();

        // 1. Hold offline_queue_lock and launch overflow replay: it must wait on the lock
        let lock_guard = state.offline_queue_lock.lock().await;
        let handle =
            spawn_overflow_offline_mutation_replay(Arc::clone(&state), overflow_items.clone());
        tokio::time::sleep(std::time::Duration::from_millis(15)).await;

        let snap_while_locked = state.store.list_offline_mutations().await.unwrap();
        assert!(
            snap_while_locked
                .items
                .iter()
                .filter(|m| overflow_ids.contains(&m.id))
                .all(|m| m.attempts == 0),
            "overflow replay must not run while offline_queue_lock is held"
        );

        // 2. Signal daemon shutdown while lock is still held: overflow task must cancel cleanly
        let _ = state.shutdown_tx.send(true);
        tokio::time::timeout(std::time::Duration::from_secs(1), handle)
            .await
            .expect("overflow replay must exit promptly on daemon shutdown")
            .expect("overflow task should not panic");
        drop(lock_guard);

        let snap_after_shutdown = state.store.list_offline_mutations().await.unwrap();
        assert!(
            snap_after_shutdown
                .items
                .iter()
                .filter(|m| overflow_ids.contains(&m.id))
                .all(|m| m.attempts == 0),
            "cancelled overflow replay must not attempt any items after shutdown"
        );

        // 3. Direct batch replay also stops immediately when shutdown is active
        replay_offline_mutation_batch(&state, overflow_items).await;
        let snap_after_direct = state.store.list_offline_mutations().await.unwrap();
        assert!(
            snap_after_direct
                .items
                .iter()
                .filter(|m| overflow_ids.contains(&m.id))
                .all(|m| m.attempts == 0),
            "replay_offline_mutation_batch must stop immediately when shutdown_tx is true"
        );

        let _ = std::fs::remove_dir_all(&dir);

        // 4. End-to-end: on a live daemon with >20 items, retry_now processes inline + overflow
        let (live_state, live_dir) = build_state_unseeded(false).await;
        let mut live_ids = HashSet::new();
        for idx in 1..=23u32 {
            let item = live_state
                .store
                .enqueue_offline_mutation(
                    EnqueueOfflineMutationInput::new(
                        AccountId::new("work"),
                        MessageId::new(format!("work:INBOX:{}", 900 + idx)),
                        FolderPath::new("INBOX"),
                        MessageUid(900 + idx),
                        format!("Batch item {idx}"),
                        OfflineMutationPayload::SetFlags {
                            read: Some(true),
                            starred: None,
                        },
                        Some("offline".to_owned()),
                    ),
                    now - 60,
                )
                .await
                .unwrap()
                .unwrap();
            live_ids.insert(item.id);
        }
        let resp = dispatch_rpc(
            &live_state,
            RpcRequest::new("offline_queue.retry_now", json!({})),
        )
        .await;
        assert!(resp.error.is_none());

        let deadline = tokio::time::Instant::now() + std::time::Duration::from_secs(2);
        loop {
            let snap = live_state.store.list_offline_mutations().await.unwrap();
            let tracked: Vec<_> = snap
                .items
                .iter()
                .filter(|m| live_ids.contains(&m.id))
                .collect();
            if tracked.len() == 23 && tracked.iter().all(|m| m.attempts >= 1) {
                break;
            }
            assert!(
                tokio::time::Instant::now() < deadline,
                "expected all 23 inline+overflow items to be replayed"
            );
            tokio::time::sleep(std::time::Duration::from_millis(5)).await;
        }

        let _ = std::fs::remove_dir_all(&live_dir);
    }

    #[tokio::test]
    async fn security_policy_rpc_demo_seed_crud_and_message_read_integration() {
        let (state, dir) = build_state(true).await;

        // 1. Demo mode seeds policies and privacy stats
        let list_resp = dispatch_rpc(
            &state,
            RpcRequest::new("security.list_policies", Value::Null),
        )
        .await;
        assert!(list_resp.error.is_none());
        let seeded: Vec<plume_core::DomainTrustPolicy> =
            serde_json::from_value(list_resp.result.unwrap()).unwrap();
        assert!(seeded.len() >= 3);
        assert!(
            seeded
                .iter()
                .any(|p| p.domain == "stripe.com"
                    && p.level == plume_core::DomainTrustLevel::Trusted)
        );

        let stats_resp = dispatch_rpc(
            &state,
            RpcRequest::new("security.privacy_stats", json!({ "top_limit": 5 })),
        )
        .await;
        assert!(stats_resp.error.is_none());
        let stats: plume_core::PrivacyShieldStats =
            serde_json::from_value(stats_resp.result.unwrap()).unwrap();
        assert!(stats.total_trackers_blocked > 0);
        assert!(stats.messages_scanned > 0);
        assert!(!stats.top_tracker_hosts.is_empty());

        // 2. Reject invalid domain via RPC
        let bad_resp = dispatch_rpc(
            &state,
            RpcRequest::new(
                "security.upsert_policy",
                json!({ "domain": "*.bad.com", "level": "blocked" }),
            ),
        )
        .await;
        assert_eq!(bad_resp.error.unwrap().code, ERR_INVALID_PARAMS);

        // 3. Upsert policy for a demo sender domain and verify messages.read reflects it immediately
        let upsert_resp = dispatch_rpc(
            &state,
            RpcRequest::new(
                "security.upsert_policy",
                json!({
                    "domain": "github.com",
                    "level": "blocked",
                    "note": "Temporary test block"
                }),
            ),
        )
        .await;
        assert!(upsert_resp.error.is_none());

        let messages_resp = dispatch_rpc(
            &state,
            RpcRequest::new("messages.list", json!({ "limit": 30 })),
        )
        .await;
        let msgs: Vec<MessageSummary> =
            serde_json::from_value(messages_resp.result.unwrap()).unwrap();
        if let Some(gh_msg) = msgs
            .iter()
            .find(|m| m.from.address.to_ascii_lowercase().ends_with("@github.com"))
        {
            let read_resp = dispatch_rpc(
                &state,
                RpcRequest::new("messages.read", json!({ "message_id": gh_msg.id })),
            )
            .await;
            let detail: plume_core::MessageDetail =
                serde_json::from_value(read_resp.result.unwrap()).unwrap();
            assert_eq!(
                detail.security.applied_policy,
                Some(plume_core::DomainTrustLevel::Blocked)
            );
            assert_eq!(
                detail.security.risk_level,
                plume_core::SecurityRiskLevel::High
            );
        }

        // 4. Delete policy via RPC
        let del_resp = dispatch_rpc(
            &state,
            RpcRequest::new("security.delete_policy", json!({ "domain": "github.com" })),
        )
        .await;
        assert_eq!(del_resp.result.unwrap()["deleted"], true);

        let _ = std::fs::remove_dir_all(&dir);
    }
}

#[cfg(test)]
mod serialization_tests {
    use super::*;
    use serde::Serialize;

    struct FailingSerialize;
    impl Serialize for FailingSerialize {
        fn serialize<S>(&self, _serializer: S) -> Result<S::Ok, S::Error>
        where
            S: serde::Serializer,
        {
            Err(serde::ser::Error::custom(
                "intentional serialization failure",
            ))
        }
    }

    #[test]
    fn ok_serialized_returns_structured_internal_error_on_serialization_failure() {
        let ok = ok_serialized("req-1", json!({ "ok": true }));
        assert!(ok.error.is_none());
        assert_eq!(ok.result.unwrap()["ok"], true);

        let err = ok_serialized("req-2", FailingSerialize);
        assert!(err.result.is_none());
        let rpc_err = err.error.expect("failing Serialize must produce RpcError");
        assert_eq!(rpc_err.code, ERR_INTERNAL);
        assert!(
            rpc_err
                .message
                .contains("intentional serialization failure")
        );
    }
}

#[cfg(test)]
mod rfc8058_hardening_tests {
    use super::*;
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    #[tokio::test]
    async fn rfc8058_post_caps_oversized_error_body_and_preserves_utf8_boundary() {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();

        let server = tokio::spawn(async move {
            // 1. 4094 ASCII bytes + 3-byte '中' (straddling byte 4096) + trailing marker
            let mut body1 = "a".repeat(4094);
            body1.push('中');
            body1.push_str("OVERFLOW_MARKER");
            let resp1 = format!(
                "HTTP/1.1 500 Internal Server Error\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body1.len(),
                body1
            );

            // 2. 16 KiB ASCII error body + trailing marker
            let mut body2 = "x".repeat(16 * 1024);
            body2.push_str("TAIL_MARKER");
            let resp2 = format!(
                "HTTP/1.1 502 Bad Gateway\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body2.len(),
                body2
            );

            for resp in [resp1, resp2] {
                let (mut sock, _) = listener.accept().await.unwrap();
                let mut req_buf = [0u8; 2048];
                let _ = sock.read(&mut req_buf).await;
                let _ = sock.write_all(resp.as_bytes()).await;
            }
        });

        let client = reqwest::Client::builder()
            .redirect(reqwest::redirect::Policy::none())
            .timeout(std::time::Duration::from_secs(5))
            .build()
            .unwrap();
        let url = format!("http://{addr}/unsub");

        let err1 = execute_rfc8058_post(&url, &client).await.unwrap_err();
        assert!(err1.contains("500"), "expected 500 in error: {err1}");
        assert!(
            !err1.contains("OVERFLOW_MARKER"),
            "error must cap body before OVERFLOW_MARKER"
        );
        assert!(
            !err1.contains('\u{FFFD}'),
            "UTF-8 truncation must not emit replacement char"
        );
        let snippet1 = err1.split_once(": ").map(|(_, s)| s).unwrap_or("");
        assert_eq!(snippet1.len(), 4094);

        let err2 = execute_rfc8058_post(&url, &client).await.unwrap_err();
        assert!(err2.contains("502"), "expected 502 in error: {err2}");
        assert!(
            !err2.contains("TAIL_MARKER"),
            "error must cap body before TAIL_MARKER"
        );
        let snippet2 = err2.split_once(": ").map(|(_, s)| s).unwrap_or("");
        assert_eq!(snippet2.len(), RFC8058_ERROR_BODY_MAX_BYTES);

        server.await.unwrap();
    }

    #[tokio::test]
    async fn rfc8058_post_times_out_on_stalled_server() {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let _server = tokio::spawn(async move {
            let (_sock, _) = listener.accept().await.unwrap();
            tokio::time::sleep(std::time::Duration::from_secs(2)).await;
        });

        let client = reqwest::Client::builder()
            .redirect(reqwest::redirect::Policy::none())
            .connect_timeout(std::time::Duration::from_millis(100))
            .timeout(std::time::Duration::from_millis(120))
            .build()
            .unwrap();
        let url = format!("http://{addr}/unsub");

        let err = execute_rfc8058_post(&url, &client).await.unwrap_err();
        assert!(
            err.contains("one-click unsubscribe POST failed"),
            "expected POST timeout failure, got: {err}"
        );
    }

    #[tokio::test]
    async fn rfc8058_dns_resolution_timeout_and_client_builder() {
        assert_eq!(RFC8058_DNS_TIMEOUT, std::time::Duration::from_secs(5));
        assert_eq!(RFC8058_CONNECT_TIMEOUT, std::time::Duration::from_secs(5));
        assert_eq!(RFC8058_ERROR_BODY_MAX_BYTES, 4096);

        let err = resolve_unsubscribe_addrs_with_timeout(
            "slow.example",
            std::time::Duration::from_millis(80),
            std::future::pending::<std::io::Result<std::vec::IntoIter<std::net::SocketAddr>>>(),
        )
        .await
        .unwrap_err();
        assert!(
            err.contains("DNS resolution timed out") && err.contains("slow.example"),
            "unexpected DNS timeout error: {err}"
        );

        let private_ip: std::net::SocketAddr = "127.0.0.1:443".parse().unwrap();
        let ssrf_err = resolve_unsubscribe_addrs_with_timeout(
            "rebind.example",
            std::time::Duration::from_secs(1),
            std::future::ready(Ok(vec![private_ip].into_iter())),
        )
        .await
        .unwrap_err();
        assert!(
            ssrf_err.contains("disallowed IP"),
            "unexpected SSRF error: {ssrf_err}"
        );

        let public_ip: std::net::SocketAddr = "93.184.216.34:443".parse().unwrap();
        let ok_addrs = resolve_unsubscribe_addrs_with_timeout(
            "example.com",
            std::time::Duration::from_secs(1),
            std::future::ready(Ok(vec![public_ip].into_iter())),
        )
        .await
        .unwrap();
        assert_eq!(ok_addrs, vec![public_ip]);
        assert!(build_rfc8058_client_builder().build().is_ok());
    }
}
