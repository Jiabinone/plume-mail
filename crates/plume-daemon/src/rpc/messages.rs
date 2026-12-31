use super::accounts::{build_backend, resolve_account_secret};
use super::calendar::populate_calendar_invites;
use super::offline_queue::enqueue_offline_mutation_and_notify;
use super::search_query::{resolve_matching_account_ids, summary_matches_structured_query};
use super::sync_folder::sync_folder_once;
use super::{
    emit_counts, map_store_err, parse_params, resolve_move_target, resolve_special_folder,
};
use crate::DaemonState;
use plume_core::{MessageId, OfflineMutationPayload, SpecialUse, parse_search_query};
use plume_protocol::{
    DaemonEvent, ERR_INTERNAL, ERR_INVALID_PARAMS, FolderSyncParams, FoldersListParams,
    MessageFlagsParams, MessageIdParams, MessageMoveParams, MessageReadParams, MessageSearchParams,
    MessageSetCategoryParams, MessagesListParams, RpcResponse,
};
use plume_store::{EnqueueOfflineMutationInput, ListMessagesQuery};
use serde_json::{Value, json};
use std::sync::Arc;

pub(super) async fn dispatch(
    state: &Arc<DaemonState>,
    id: String,
    method: &str,
    params: Value,
) -> RpcResponse {
    match method {
        "folders.list" => {
            let p: FoldersListParams =
                parse_params(params).unwrap_or(FoldersListParams { account_id: None });
            match state.store.list_folders(p.account_id).await {
                Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
                Err(e) => map_store_err(&id, e),
            }
        }
        "folders.sync" => {
            let p: FolderSyncParams = match parse_params(params) {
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
            let p: MessagesListParams = match parse_params(params) {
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
            let p: MessageReadParams = match parse_params(params) {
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
            let p: MessageIdParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.get_thread(p.message_id).await {
                Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
                Err(e) => map_store_err(&id, e),
            }
        }
        "messages.search" => {
            let p: MessageSearchParams = match parse_params(params) {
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
            let p: MessageFlagsParams = match parse_params(params) {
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
            let p: MessageSetCategoryParams = match parse_params(params) {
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
            let p: MessageMoveParams = match parse_params(params) {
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
        _ => unreachable!("unexpected rpc method routed to submodule: {method}"),
    }
}
