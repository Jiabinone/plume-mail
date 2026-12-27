use crate::{DaemonState, demo};
use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use plume_ai::AiClient;
use plume_core::{
    AccountConfig, AccountProtocol, DraftRequest, MailBackend, MessageId, MessageUid, SecretSource,
    SecretValue, SendRequest, provider_presets,
};
use plume_gmail::GmailBackend;
use plume_graph::GraphBackend;
use plume_imap::ImapBackend;
use plume_jmap::JmapBackend;
use plume_protocol::{
    AccountIdParams, AccountTestResult, AccountUpsertParams, AiDraftReplyResult, AiMessageParams,
    AiTranslateResult, AttachmentDownloadParams, AttachmentDownloadResult, DaemonEvent,
    DaemonStatus, DraftSavedResult, ERR_INTERNAL, ERR_INVALID_PARAMS, ERR_METHOD_NOT_FOUND,
    ERR_NOT_FOUND, FoldersListParams, FollowUpSetParams, MessageFlagsParams, MessageIdParams,
    MessageMoveParams, MessageReadParams, MessageSearchParams, MessagesListParams,
    OutboxCancelParams, OutboxListParams, RpcRequest, RpcResponse, SnoozeSetParams,
    TempAliasCreateParams, TempAliasIdParams, TrustSenderParams, UpdateSettingsParams,
};
use plume_store::{ListMessagesQuery, StoreError, UpsertMessageInput};
use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use std::sync::Arc;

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

pub async fn dispatch_rpc(state: &Arc<DaemonState>, req: RpcRequest) -> RpcResponse {
    let id = req.id.clone();
    match req.method.as_str() {
        "ping" => RpcResponse::ok(
            id,
            json!({ "pong": true, "ts": time::OffsetDateTime::now_utc().unix_timestamp() }),
        ),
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
            }
            match state.store.save_settings(p.settings.clone()).await {
                Ok(()) => {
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
            }
            if let Err(e) = state.store.upsert_account(p.config.clone()).await {
                return map_store_err(&id, e);
            }
            let _ = state.events_tx.send(DaemonEvent::AccountStateChanged {
                account_id: p.config.id.clone(),
                state: plume_core::AccountSyncState::Idle,
                error: None,
            });
            RpcResponse::ok(id, json!({ "saved": true, "account_id": p.config.id }))
        }
        "accounts.delete" => {
            let p: AccountIdParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let _ = state.vault.delete(&format!("account:{}", p.account_id));
            match state.store.delete_account(p.account_id).await {
                Ok(()) => RpcResponse::ok(id, json!({ "deleted": true })),
                Err(e) => map_store_err(&id, e),
            }
        }
        "accounts.test" => {
            let p: AccountUpsertParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let secret = if let Some(plain) = p.secret_plaintext {
                SecretValue::new(plain)
            } else if let Some(src) = &p.config.secret {
                match state.vault.resolve(src) {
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
            } else {
                SecretValue::new("")
            };
            match build_backend(&p.config, secret) {
                Ok(backend) => match backend.list_folders().await {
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
                },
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
                let _ = state.events_tx.send(DaemonEvent::SyncProgress {
                    account_id: p.account_id,
                    folder: plume_core::FolderPath::new("INBOX"),
                    synced: 0,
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
        "messages.list" => {
            let p: MessagesListParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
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
                && let Some(src) = &cfg.secret
                && let Ok(secret) = state.vault.resolve(src)
                && let Ok(backend) = build_backend(&cfg, secret)
            {
                let folder = p
                    .folder
                    .unwrap_or_else(|| plume_core::FolderPath::new("INBOX"));
                if let Ok(uids) = backend.search_remote(&folder, &p.query, p.limit).await {
                    return RpcResponse::ok(id, json!({ "remote_uids": uids }));
                }
            }
            match state
                .store
                .search_messages(p.query, p.account_id, p.limit)
                .await
            {
                Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
                Err(e) => map_store_err(&id, e),
            }
        }
        "messages.set_flags" => {
            let p: MessageFlagsParams = match parse_params(req.params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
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
            match state.store.move_message(p.message_id, p.to_folder).await {
                Ok(summary) => {
                    emit_counts(state).await;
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
            match state.store.delete_message(p.message_id).await {
                Ok(summary) => {
                    emit_counts(state).await;
                    RpcResponse::ok(id, serde_json::to_value(summary).unwrap_or(Value::Null))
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
            let secret = cfg
                .secret
                .as_ref()
                .and_then(|s| state.vault.resolve(s).ok())
                .unwrap_or_else(|| SecretValue::new(""));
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
            let uid = draft
                .replace_uid
                .unwrap_or(MessageUid((now & 0x7fff_ffff) as u32));
            let msg_id = MessageId::new(format!("{}:Drafts:{}", draft.account_id, uid.0));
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
                folder_path: plume_core::FolderPath::new("Drafts"),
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
        "ai.summarize" | "ai.translate" | "ai.extract_todos" | "ai.draft_reply" => {
            handle_ai_rpc(state, &id, &req.method, req.params).await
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
    let cache_key = format!(
        "{method}:{}:{}",
        p.message_id,
        p.target_language
            .as_deref()
            .unwrap_or(&settings.ai.target_language)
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
                .summarize(&detail.summary.subject, &detail.text_body)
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
                .extract_todos(&detail.summary.subject, &detail.text_body)
                .await
                .map(|r| serde_json::to_value(r).unwrap()),
            _ => client
                .draft_reply(
                    &detail.summary.subject,
                    detail.summary.from.display_label(),
                    &detail.text_body,
                    p.instruction.as_deref(),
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
        let is_cjk = detail
            .summary
            .subject
            .chars()
            .chain(detail.text_body.chars())
            .any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c));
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
                if is_cjk {
                    serde_json::to_value(AiDraftReplyResult {
                        subject: format!("Re: {}", detail.summary.subject),
                        body: format!(
                            "你好，{}：\n\n感谢来信沟通《{}》。我这边已确认没有问题，按计划推进即可。\n\n祝好，",
                            detail.summary.from.display_label(),
                            detail.summary.subject
                        ),
                    })
                    .unwrap()
                } else {
                    serde_json::to_value(AiDraftReplyResult {
                        subject: format!("Re: {}", detail.summary.subject),
                        body: format!(
                            "Hi {},\n\nThanks for reaching out regarding \"{}\". Everything looks good on my end—let's proceed as planned.\n\nBest,",
                            detail.summary.from.display_label(),
                            detail.summary.subject
                        ),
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

pub async fn sync_account_once(
    state: &Arc<DaemonState>,
    account_id: &plume_core::AccountId,
) -> Result<usize, String> {
    let cfg = state
        .store
        .get_account_config(account_id.clone())
        .await
        .map_err(|e| e.to_string())?;
    let secret = cfg
        .secret
        .as_ref()
        .map(|s| state.vault.resolve(s))
        .transpose()
        .map_err(|e| e.to_string())?
        .unwrap_or_else(|| SecretValue::new(""));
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

    let folders = backend.list_folders().await.map_err(|e| e.to_string())?;
    let _ = state
        .store
        .upsert_folders(account_id.clone(), folders)
        .await;

    let inbox = plume_core::FolderPath::new("INBOX");
    let (_, highest_uid) = state
        .store
        .get_folder_sync_cursor(account_id.clone(), inbox.clone())
        .await
        .unwrap_or((None, 0));
    let delta = backend
        .sync_folder(
            &inbox,
            if highest_uid > 0 {
                Some(highest_uid)
            } else {
                None
            },
            50,
        )
        .await
        .map_err(|e| e.to_string())?;

    let count = delta.messages.len();
    for m in delta.messages {
        let otp =
            plume_core::extract_verification_code(m.from.display_label(), &m.subject, &m.text_body);
        let msg_id = MessageId::new(format!("{}:{}:{}", account_id, inbox, m.uid.0));
        let thread_id = m
            .references
            .first()
            .cloned()
            .or_else(|| m.in_reply_to.clone())
            .or_else(|| m.message_id_header.clone())
            .unwrap_or_else(|| msg_id.0.clone());
        let needs_reply = !m.is_read
            && otp.is_none()
            && !m.from.address.to_ascii_lowercase().contains("noreply")
            && !m.from.address.to_ascii_lowercase().contains("no-reply");
        let otp_code = otp.as_ref().map(|o| o.code.clone());
        let otp_service = otp.as_ref().and_then(|o| o.service.clone());

        let input = UpsertMessageInput {
            id: msg_id.clone(),
            account_id: account_id.clone(),
            folder_path: inbox.clone(),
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
            is_starred: m.is_starred,
            is_draft: m.is_draft,
            needs_reply,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: otp_code.clone(),
            otp_service: otp_service.clone(),
            raw_size: m.raw_size,
        };
        let _ = state.store.upsert_message(input).await;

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

    if let Some(new_hi) = delta.highest_uid {
        let _ = state
            .store
            .update_folder_sync_cursor(account_id.clone(), inbox, delta.uid_validity, new_hi)
            .await;
    }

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
    emit_counts(state).await;
    Ok(count)
}

pub async fn emit_counts(state: &Arc<DaemonState>) {
    if let Ok((total_unread, smart_counts)) = state.store.smart_folder_counts().await {
        let _ = state.events_tx.send(DaemonEvent::CountsUpdated {
            total_unread,
            smart_counts,
        });
    }
}
