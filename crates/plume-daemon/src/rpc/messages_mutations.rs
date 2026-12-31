use super::accounts::{build_backend, resolve_account_secret};
use super::offline_queue::{emit_offline_queue_updated, enqueue_offline_mutation_and_notify};
use super::{
    emit_counts, is_drafts_folder, is_trash_folder, map_store_err, parse_params,
    resolve_move_target, resolve_special_folder,
};
use crate::DaemonState;
use plume_core::{FolderPath, MailBackend, MessageId, OfflineMutationPayload, SpecialUse};
use plume_protocol::{DaemonEvent, ERR_INVALID_PARAMS, MessageIdParams, RpcResponse};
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
        "messages.delete" => {
            let p: MessageIdParams = match parse_params(params) {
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
            let p: BatchDeleteParams = match parse_params(params) {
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
            let p: BatchMoveParams = match parse_params(params) {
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
            let p: BatchSetFlagsParams = match parse_params(params) {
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
            let p: EmptyTrashParams = parse_params(params).unwrap_or_default();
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
        _ => unreachable!("unexpected rpc method routed to submodule: {method}"),
    }
}
