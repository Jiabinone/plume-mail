use super::accounts::{build_backend, resolve_account_secret};
use super::sync_folder::sync_folder_with_backend;
use super::{emit_counts, map_store_err, ok_serialized, parse_params, resolve_special_folder};
use crate::{DaemonState, demo};
use plume_core::{AccountSyncHealth, FolderPath, SpecialUse, SyncHealthReport, SyncHealthState};
use plume_protocol::{
    DaemonEvent, ERR_INVALID_PARAMS, RpcResponse, SyncActivityLogParams,
    SyncClearActivityLogParams, SyncClearActivityLogResult,
};
use serde_json::Value;
use std::sync::Arc;

pub(super) async fn handle_sync_health(state: &Arc<DaemonState>, id: String) -> RpcResponse {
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
                        plume_core::AccountSyncState::Reconnecting => SyncHealthState::Backoff,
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

pub(super) async fn handle_sync_activity_log(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: SyncActivityLogParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let accounts = match state.store.list_account_infos().await {
        Ok(list) => list,
        Err(e) => return map_store_err(id, e),
    };
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    let report =
        state.sync_activity_report(&accounts, p.account_id.as_ref(), p.level, p.limit, now);
    ok_serialized(id, report)
}

pub(super) async fn handle_sync_clear_activity_log(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: SyncClearActivityLogParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let (known_demo_ids, demo_cleared) = if state.config.demo_mode {
        let accounts = match state.store.list_account_infos().await {
            Ok(list) => list,
            Err(e) => return map_store_err(id, e),
        };
        let telemetry = state.sync_health_snapshot();
        let demo_count =
            demo::count_visible_demo_activity_entries(&accounts, &telemetry, p.account_id.as_ref());
        let ids: Vec<plume_core::AccountId> = accounts.into_iter().map(|a| a.id).collect();
        (ids, demo_count)
    } else {
        (Vec::new(), 0)
    };
    let live_cleared = state.clear_sync_activity(p.account_id.as_ref(), &known_demo_ids);
    ok_serialized(
        id,
        SyncClearActivityLogResult {
            cleared_count: live_cleared.saturating_add(demo_cleared),
        },
    )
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
