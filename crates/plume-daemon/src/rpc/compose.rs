use super::accounts::{build_backend, resolve_account_secret};
use super::{emit_counts, map_store_err, parse_params, resolve_special_folder};
use crate::{DaemonState, attachments};
use plume_core::{DraftRequest, MessageId, MessageUid, OutboxId, SendRequest, SpecialUse};
use plume_protocol::{
    DaemonEvent, DraftSavedResult, ERR_INVALID_PARAMS, FollowUpSetParams, MessageIdParams,
    OutboxCancelParams, OutboxListParams, RpcResponse, SnoozeSetParams,
};
use plume_store::UpsertMessageInput;
use serde::Deserialize;
use serde_json::{Value, json};
use std::sync::Arc;

#[derive(Debug, Deserialize)]
struct OutboxIdParam {
    outbox_id: OutboxId,
}

pub(super) async fn dispatch(
    state: &Arc<DaemonState>,
    id: String,
    method: &str,
    params: Value,
) -> RpcResponse {
    match method {
        "drafts.save" => {
            let draft: DraftRequest = match parse_params(params) {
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
            let mut send_req: SendRequest = match parse_params(params) {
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
            let p: OutboxCancelParams = match parse_params(params) {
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
            let p: OutboxListParams = parse_params(params).unwrap_or(OutboxListParams {
                pending_only: false,
            });
            match state.store.list_outbox(p.pending_only).await {
                Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
                Err(e) => map_store_err(&id, e),
            }
        }
        "outbox.retry" => {
            let p: OutboxIdParam = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state.store.retry_outbox(p.outbox_id, now).await {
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
        "outbox.discard" => {
            let p: OutboxIdParam = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.discard_outbox(p.outbox_id).await {
                Ok(item) => {
                    emit_counts(state).await;
                    RpcResponse::ok(id, serde_json::to_value(item).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "outbox.get_request" => {
            let p: OutboxIdParam = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.get_outbox_request(p.outbox_id).await {
                Ok((item, request)) => {
                    RpcResponse::ok(id, json!({ "item": item, "request": request }))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "snooze.set" => {
            let p: SnoozeSetParams = match parse_params(params) {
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
            let p: MessageIdParams = match parse_params(params) {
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
            let p: FollowUpSetParams = match parse_params(params) {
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
            let p: MessageIdParams = match parse_params(params) {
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
        _ => unreachable!("unexpected rpc method routed to submodule: {method}"),
    }
}
