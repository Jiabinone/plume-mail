use super::accounts::{build_backend, resolve_account_secret};
use super::offline_queue::emit_offline_queue_updated;
use super::{emit_counts, map_store_err, parse_params};
use crate::DaemonState;
use plume_core::{
    AccountId, FolderPath, MailBackend, MessageId, MessageUid, OfflineMutationPayload,
};
use plume_protocol::{
    ERR_INVALID_PARAMS, LabelDeleteParams, LabelMergeParams, LabelMergeResult, LabelReorderParams,
    LabelUpsertParams, MessageSetLabelsParams, MessagesBatchSetLabelsParams,
    ReplyTemplateDeleteParams, ReplyTemplateUpsertParams, RpcResponse, SavedSearchDeleteParams,
    SavedSearchUpsertParams, SenderPrefAddrParams, SenderPrefResult, SenderPrefUpsertParams,
    SenderProfileParams, SenderVipSetParams, ThreadMuteParams, TrustSenderParams,
};
use plume_store::EnqueueOfflineMutationInput;
use serde_json::{Value, json};
use std::sync::Arc;

pub(super) async fn dispatch(
    state: &Arc<DaemonState>,
    id: String,
    method: &str,
    params: Value,
) -> RpcResponse {
    match method {
        "privacy.trust_sender" => {
            let p: TrustSenderParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.trust_sender(p.sender_address).await {
                Ok(()) => RpcResponse::ok(id, json!({ "trusted": true })),
                Err(e) => map_store_err(&id, e),
            }
        }
        "privacy.untrust_sender" => {
            let p: TrustSenderParams = match parse_params(params) {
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
            let p: SenderPrefAddrParams = match parse_params(params) {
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
            ) = match params.get("preference").and_then(Value::as_object) {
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
            let mut p: SenderPrefUpsertParams = match parse_params(params) {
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
            let p: SenderVipSetParams = match parse_params(params) {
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
            let p: SenderProfileParams = match parse_params(params) {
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
            let p: SavedSearchUpsertParams = match parse_params(params) {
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
            let p: SavedSearchDeleteParams = match parse_params(params) {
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
            let p: ReplyTemplateUpsertParams = match parse_params(params) {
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
            let p: ReplyTemplateDeleteParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.delete_reply_template(p.id).await {
                Ok(deleted) => RpcResponse::ok(id, json!({ "deleted": deleted })),
                Err(e) => map_store_err(&id, e),
            }
        }
        "templates.record_use" => {
            let p: ReplyTemplateDeleteParams = match parse_params(params) {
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
            let p: LabelUpsertParams = match parse_params(params) {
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
            let p: LabelDeleteParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.delete_label(p.id).await {
                Ok(deleted) => RpcResponse::ok(id, json!({ "deleted": deleted })),
                Err(e) => map_store_err(&id, e),
            }
        }
        "labels.merge" => {
            let p: LabelMergeParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state
                .store
                .merge_labels(p.source_label_ids, p.target_label_id, p.delete_sources, now)
                .await
            {
                Ok((merged_source_count, migrated_links, target_label, labels)) => {
                    super::ok_serialized(
                        id,
                        LabelMergeResult {
                            merged_source_count,
                            migrated_links,
                            target_label,
                            labels,
                        },
                    )
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "labels.reorder" => {
            let p: LabelReorderParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state.store.reorder_labels(p.label_ids, now).await {
                Ok(labels) => super::ok_serialized(id, labels),
                Err(e) => map_store_err(&id, e),
            }
        }
        "messages.set_labels" => {
            let p: MessageSetLabelsParams = match parse_params(params) {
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
            let p: MessagesBatchSetLabelsParams = match parse_params(params) {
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
            let p: ThreadMuteParams = match parse_params(params) {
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
            let p: SenderPrefAddrParams = match parse_params(params) {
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
        _ => unreachable!("unexpected rpc method routed to submodule: {method}"),
    }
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
