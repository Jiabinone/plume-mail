use super::sync_account::sync_account_once;
use super::{DEMO_SYNC_STEP_DELAY_MS, emit_counts, map_store_err, ok_serialized, parse_params};
use crate::DaemonState;
use plume_core::{
    AccountConfig, AccountProtocol, MailBackend, SecretSource, SecretValue, provider_presets,
};
use plume_gmail::GmailBackend;
use plume_graph::GraphBackend;
use plume_imap::ImapBackend;
use plume_jmap::JmapBackend;
use plume_protocol::{
    AccountIdParams, AccountTestResult, AccountUpsertParams, DaemonEvent, DaemonStatus,
    ERR_INTERNAL, ERR_INVALID_PARAMS, RpcResponse, UpdateSettingsParams,
};
use serde_json::{Value, json};
use std::sync::Arc;

pub(super) async fn dispatch(
    state: &Arc<DaemonState>,
    id: String,
    method: &str,
    params: Value,
) -> RpcResponse {
    match method {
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
        "get_settings" => match state.store.get_settings().await {
            Ok(s) => RpcResponse::ok(id, serde_json::to_value(s).unwrap_or(Value::Null)),
            Err(e) => map_store_err(&id, e),
        },
        "update_settings" => {
            let mut p: UpdateSettingsParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let existing = if p.settings.ai.api_key_vault_id.is_none()
                || p.settings.ai.fallback.api_key_vault_id.is_none()
            {
                state.store.get_settings().await.ok()
            } else {
                None
            };
            if let Some(api_key) = p.ai_api_key_plaintext.filter(|s| !s.trim().is_empty()) {
                let key_id = "ai_api_key".to_owned();
                if let Err(e) = state.vault.set(&key_id, &SecretValue::new(api_key)) {
                    return RpcResponse::err(id, ERR_INTERNAL, e.to_string());
                }
                p.settings.ai.api_key_vault_id = Some(key_id);
            } else if p.settings.ai.api_key_vault_id.is_none()
                && let Some(ref existing_settings) = existing
            {
                p.settings.ai.api_key_vault_id = existing_settings.ai.api_key_vault_id.clone();
            }
            if let Some(fb_key) = p
                .ai_fallback_api_key_plaintext
                .filter(|s| !s.trim().is_empty())
            {
                let key_id = "ai_fallback_api_key".to_owned();
                if let Err(e) = state.vault.set(&key_id, &SecretValue::new(fb_key)) {
                    return RpcResponse::err(id, ERR_INTERNAL, e.to_string());
                }
                p.settings.ai.fallback.api_key_vault_id = Some(key_id);
            } else if p.settings.ai.fallback.api_key_vault_id.is_none()
                && let Some(ref existing_settings) = existing
            {
                p.settings.ai.fallback.api_key_vault_id =
                    existing_settings.ai.fallback.api_key_vault_id.clone();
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
            let p: AccountIdParams = match parse_params(params) {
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
            let mut p: AccountUpsertParams = match parse_params(params) {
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
            let p: AccountIdParams = match parse_params(params) {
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
        "accounts.test" => {
            let p: AccountUpsertParams = match parse_params(params) {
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
            let p: AccountIdParams = match parse_params(params) {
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
        _ => unreachable!("unexpected rpc method routed to submodule: {method}"),
    }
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
