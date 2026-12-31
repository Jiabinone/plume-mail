use super::{map_store_err, parse_params};
use crate::DaemonState;
use plume_core::OfflineMutationStatus;
use plume_protocol::{
    DaemonEvent, ERR_INVALID_PARAMS, OfflineQueueDiscardParams, OfflineQueueRetryParams,
    RpcResponse,
};
use plume_store::EnqueueOfflineMutationInput;
use serde_json::Value;
use std::sync::Arc;

pub(super) async fn dispatch(
    state: &Arc<DaemonState>,
    id: String,
    method: &str,
    params: Value,
) -> RpcResponse {
    match method {
        "offline_queue.list" => match state.store.list_offline_mutations().await {
            Ok(snapshot) => {
                RpcResponse::ok(id, serde_json::to_value(snapshot).unwrap_or(Value::Null))
            }
            Err(e) => map_store_err(&id, e),
        },
        "offline_queue.retry_now" => {
            let p: OfflineQueueRetryParams = if params.is_null() {
                OfflineQueueRetryParams::default()
            } else {
                match parse_params(params) {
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
            let p: OfflineQueueDiscardParams = match parse_params(params) {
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
        _ => unreachable!("unexpected rpc method routed to submodule: {method}"),
    }
}

pub(crate) async fn emit_offline_queue_updated(state: &Arc<DaemonState>) {
    if let Ok(snapshot) = state.store.list_offline_mutations().await {
        let _ = state
            .events_tx
            .send(DaemonEvent::OfflineQueueUpdated { snapshot });
    }
}

pub(super) fn spawn_overflow_offline_mutation_replay(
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

pub(super) async fn replay_offline_mutation_batch(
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

pub(super) async fn enqueue_offline_mutation_and_notify(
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
