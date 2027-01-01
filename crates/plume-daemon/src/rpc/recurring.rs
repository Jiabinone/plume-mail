#![forbid(unsafe_code)]

use super::{map_store_err, ok_serialized, parse_params};
use crate::DaemonState;
use plume_core::{
    OutboxItem, RECURRING_MAX_PREVIEW_COUNT, RecurringRunEntry, RecurringRunStatus,
    RecurringSchedule, SendRequest, preview_next_runs, validate_recurring_schedule,
};
use plume_protocol::{DaemonEvent, ERR_INVALID_PARAMS, ERR_NOT_FOUND, RpcResponse};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::sync::Arc;

const DEFAULT_RUN_LOG_LIMIT: usize = 50;
const DEFAULT_PREVIEW_COUNT: usize = 5;

#[derive(Debug, Deserialize, Default)]
struct ListRecurringParams {
    #[serde(default)]
    account_id: Option<String>,
}

#[derive(Debug, Deserialize)]
#[serde(untagged)]
enum UpsertRecurringParams {
    Wrapped { schedule: RecurringSchedule },
    Flat(RecurringSchedule),
}

impl UpsertRecurringParams {
    fn into_schedule(self) -> RecurringSchedule {
        match self {
            Self::Wrapped { schedule } | Self::Flat(schedule) => schedule,
        }
    }
}

#[derive(Debug, Deserialize)]
struct ScheduleIdParams {
    #[serde(alias = "schedule_id")]
    id: String,
}

#[derive(Debug, Deserialize)]
struct SetPausedParams {
    #[serde(alias = "schedule_id")]
    id: String,
    paused: bool,
}

#[derive(Debug, Deserialize)]
struct ListRunsParams {
    #[serde(alias = "id")]
    schedule_id: String,
    #[serde(default)]
    limit: Option<usize>,
}

#[derive(Debug, Deserialize)]
struct PreviewParams {
    schedule: RecurringSchedule,
    #[serde(default)]
    count: Option<usize>,
    #[serde(default)]
    from_ts: Option<i64>,
}

#[derive(Debug, Serialize)]
struct ListRecurringResult {
    schedules: Vec<RecurringSchedule>,
}

#[derive(Debug, Serialize)]
struct DeleteRecurringResult {
    deleted: bool,
}

#[derive(Debug, Serialize)]
struct ListRunsResult {
    runs: Vec<RecurringRunEntry>,
}

#[derive(Debug, Serialize)]
struct PreviewResult {
    timestamps: Vec<i64>,
}

#[derive(Debug, Serialize)]
struct RunNowResult {
    outbox_item: OutboxItem,
    #[serde(skip_serializing_if = "Option::is_none")]
    run_entry: Option<RecurringRunEntry>,
    #[serde(skip_serializing_if = "Option::is_none")]
    warning: Option<String>,
}

pub(super) async fn dispatch(
    state: &Arc<DaemonState>,
    id: String,
    method: &str,
    params: Value,
) -> RpcResponse {
    match method {
        "recurring.list" => handle_list(state, &id, params).await,
        "recurring.upsert" => handle_upsert(state, &id, params).await,
        "recurring.delete" => handle_delete(state, &id, params).await,
        "recurring.set_paused" => handle_set_paused(state, &id, params).await,
        "recurring.list_runs" => handle_list_runs(state, &id, params).await,
        "recurring.preview" => handle_preview(&id, params),
        "recurring.run_now" => handle_run_now(state, &id, params).await,
        _ => RpcResponse::err(id, ERR_INVALID_PARAMS, format!("unknown method: {method}")),
    }
}

async fn handle_list(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: ListRecurringParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    match state.store.list_recurring_schedules(p.account_id).await {
        Ok(schedules) => ok_serialized(id, ListRecurringResult { schedules }),
        Err(e) => map_store_err(id, e),
    }
}

async fn handle_upsert(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: UpsertRecurringParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let schedule = p.into_schedule();
    if let Err(err) = validate_recurring_schedule(&schedule) {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, err.to_string());
    }
    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
    match state
        .store
        .upsert_recurring_schedule(schedule, now_ts)
        .await
    {
        Ok(saved) => ok_serialized(id, saved),
        Err(e) => map_store_err(id, e),
    }
}

async fn handle_delete(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: ScheduleIdParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let trimmed = p.id.trim();
    if trimmed.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "id must not be empty");
    }
    match state
        .store
        .delete_recurring_schedule(trimmed.to_owned())
        .await
    {
        Ok(deleted) => ok_serialized(id, DeleteRecurringResult { deleted }),
        Err(e) => map_store_err(id, e),
    }
}

async fn handle_set_paused(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: SetPausedParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let trimmed = p.id.trim();
    if trimmed.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "id must not be empty");
    }
    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
    match state
        .store
        .set_recurring_paused(trimmed.to_owned(), p.paused, now_ts)
        .await
    {
        Ok(updated) => ok_serialized(id, updated),
        Err(e) => map_store_err(id, e),
    }
}

async fn handle_list_runs(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: ListRunsParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let trimmed = p.schedule_id.trim();
    if trimmed.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "schedule_id must not be empty");
    }
    let limit = p.limit.unwrap_or(DEFAULT_RUN_LOG_LIMIT);
    match state
        .store
        .list_recurring_runs(trimmed.to_owned(), limit)
        .await
    {
        Ok(runs) => ok_serialized(id, ListRunsResult { runs }),
        Err(e) => map_store_err(id, e),
    }
}

fn handle_preview(id: &str, params: Value) -> RpcResponse {
    let p: PreviewParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let from_ts = p
        .from_ts
        .unwrap_or_else(|| time::OffsetDateTime::now_utc().unix_timestamp());
    let count = p
        .count
        .unwrap_or(DEFAULT_PREVIEW_COUNT)
        .min(RECURRING_MAX_PREVIEW_COUNT);
    let timestamps = preview_next_runs(&p.schedule, from_ts, count);
    ok_serialized(id, PreviewResult { timestamps })
}

async fn handle_run_now(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: ScheduleIdParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let trimmed = p.id.trim();
    if trimmed.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "id must not be empty");
    }

    let sched = match state.store.get_recurring_schedule(trimmed.to_owned()).await {
        Ok(Some(s)) => s,
        Ok(None) => {
            return RpcResponse::err(
                id,
                ERR_NOT_FOUND,
                format!("recurring schedule not found: {trimmed}"),
            );
        }
        Err(e) => return map_store_err(id, e),
    };

    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
    let req = SendRequest {
        account_id: sched.account_id.clone(),
        idempotency_key: format!("recurring:{}:manual:{}", sched.id, uuid::Uuid::new_v4()),
        to: sched.to.clone(),
        cc: sched.cc.clone(),
        bcc: sched.bcc.clone(),
        subject: sched.subject.clone(),
        text_body: sched.text_body.clone(),
        html_body: None,
        in_reply_to: None,
        references: Vec::new(),
        attachments: Vec::new(),
        undo_window_secs: Some(0),
        send_at_ts: None,
        follow_up_after_secs: None,
        draft_uid: None,
        auto_submitted: None,
    };

    let outbox_item = match state.store.enqueue_outbox(req, now_ts, 0).await {
        Ok(item) => item,
        Err(e) => return map_store_err(id, e),
    };

    let run_result = state
        .store
        .record_recurring_run(
            sched.id.clone(),
            now_ts,
            Some(outbox_item.id.0.clone()),
            RecurringRunStatus::Manual,
            now_ts,
        )
        .await
        .map_err(|e| e.to_string());

    finalize_run_now(&state.events_tx, id, &sched.id, outbox_item, run_result)
}

fn finalize_run_now(
    events_tx: &tokio::sync::broadcast::Sender<DaemonEvent>,
    id: &str,
    schedule_id: &str,
    outbox_item: OutboxItem,
    run_result: Result<RecurringRunEntry, String>,
) -> RpcResponse {
    let (run_entry, warning) = match run_result {
        Ok(entry) => (Some(entry), None),
        Err(err) => {
            tracing::warn!(
                schedule_id = %schedule_id,
                outbox_id = %outbox_item.id.0,
                error = %err,
                "failed to record manual recurring run after outbox enqueue"
            );
            (
                None,
                Some(format!(
                    "email queued in outbox ({}) but failed to record run log: {err}",
                    outbox_item.id.0
                )),
            )
        }
    };

    let _ = events_tx.send(DaemonEvent::OutboxUpdated {
        item: outbox_item.clone(),
    });

    ok_serialized(
        id,
        RunNowResult {
            outbox_item,
            run_entry,
            warning,
        },
    )
}

#[cfg(test)]
mod tests {
    use crate::rpc::dispatch_rpc;
    use crate::scheduler::process_recurring_tick;
    use crate::{DaemonConfig, DaemonState, ServeMode, demo};
    use plume_core::{AccountId, EmailAddress, RecurrenceCadence, RecurringSchedule, Vault};
    use plume_protocol::{ERR_INVALID_PARAMS, RpcRequest};
    use plume_store::Store;
    use serde_json::json;
    use std::collections::{HashMap, HashSet};
    use std::path::PathBuf;
    use std::sync::Arc;
    use std::time::Instant;
    use tokio::sync::{Mutex, broadcast, watch};

    async fn build_state(demo_mode: bool) -> (Arc<DaemonState>, PathBuf) {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-recurring-test-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open_in_memory().unwrap();
        demo::seed_demo_data(&store).await.unwrap();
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
    async fn recurring_rpc_crud_preview_pause_and_run_now_work_in_demo_mode() {
        let (state, dir) = build_state(true).await;

        // 1. Demo seeds 3 schedules
        let list_resp = dispatch_rpc(&state, RpcRequest::new("recurring.list", json!({}))).await;
        assert!(list_resp.error.is_none());
        let seeded: Vec<RecurringSchedule> =
            serde_json::from_value(list_resp.result.unwrap()["schedules"].clone()).unwrap();
        assert_eq!(seeded.len(), 3);

        // 2. Demo mode skips automatic background tick
        let auto_count = process_recurring_tick(&state).await;
        assert_eq!(auto_count, 0);

        // 3. Upsert a new schedule
        let upsert_resp = dispatch_rpc(
            &state,
            RpcRequest::new(
                "recurring.upsert",
                json!({
                    "schedule": {
                        "id": "",
                        "account_id": "work",
                        "title": "Friday Digest",
                        "to": [{ "name": "Execs", "address": "execs@studio.example.com" }],
                        "cc": [],
                        "bcc": [],
                        "subject": "Weekly Digest",
                        "text_body": "Highlights from this week.",
                        "cadence": "weekly",
                        "hour": 17,
                        "minute": 0,
                        "tz_offset_minutes": 480,
                        "weekday": 5,
                        "day_of_month": null,
                        "enabled": true
                    }
                }),
            ),
        )
        .await;
        assert!(upsert_resp.error.is_none());
        let created: RecurringSchedule =
            serde_json::from_value(upsert_resp.result.unwrap()).unwrap();
        assert!(!created.id.is_empty());
        assert!(created.next_run_ts.is_some());

        // 4. Preview next 5 runs
        let preview_resp = dispatch_rpc(
            &state,
            RpcRequest::new(
                "recurring.preview",
                json!({ "schedule": created, "count": 5 }),
            ),
        )
        .await;
        assert!(preview_resp.error.is_none());
        let ts_list: Vec<i64> =
            serde_json::from_value(preview_resp.result.unwrap()["timestamps"].clone()).unwrap();
        assert_eq!(ts_list.len(), 5);

        // 5. Pause & resume
        let pause_resp = dispatch_rpc(
            &state,
            RpcRequest::new(
                "recurring.set_paused",
                json!({ "id": created.id, "paused": true }),
            ),
        )
        .await;
        assert!(pause_resp.error.is_none());
        let paused: RecurringSchedule = serde_json::from_value(pause_resp.result.unwrap()).unwrap();
        assert!(!paused.enabled);

        // 6. Manual run_now enqueues outbox and writes run log
        let run_resp = dispatch_rpc(
            &state,
            RpcRequest::new("recurring.run_now", json!({ "id": created.id })),
        )
        .await;
        assert!(run_resp.error.is_none());
        let runs_resp = dispatch_rpc(
            &state,
            RpcRequest::new("recurring.list_runs", json!({ "schedule_id": created.id })),
        )
        .await;
        assert!(runs_resp.error.is_none());
        let runs: Vec<plume_core::RecurringRunEntry> =
            serde_json::from_value(runs_resp.result.unwrap()["runs"].clone()).unwrap();
        assert_eq!(runs.len(), 1);
        assert_eq!(runs[0].status, plume_core::RecurringRunStatus::Manual);

        // 7. Validation error
        let bad_resp = dispatch_rpc(
            &state,
            RpcRequest::new(
                "recurring.upsert",
                json!({
                    "schedule": {
                        "id": "",
                        "account_id": "work",
                        "title": "Bad",
                        "to": [],
                        "subject": "Hi",
                        "cadence": "daily",
                        "hour": 9,
                        "minute": 0,
                        "tz_offset_minutes": 0,
                        "enabled": true
                    }
                }),
            ),
        )
        .await;
        assert_eq!(bad_resp.error.unwrap().code, ERR_INVALID_PARAMS);

        // 8. Delete
        let del_resp = dispatch_rpc(
            &state,
            RpcRequest::new("recurring.delete", json!({ "id": created.id })),
        )
        .await;
        assert_eq!(del_resp.result.unwrap()["deleted"], true);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn recurring_scheduler_tick_dispatches_due_and_is_idempotent() {
        let (state, dir) = build_state(false).await;
        let past_due = time::OffsetDateTime::now_utc().unix_timestamp() - 60;
        let due_sched = RecurringSchedule {
            id: "due-tick-test".to_owned(),
            account_id: AccountId::new("work"),
            title: "Due Tick".to_owned(),
            to: vec![EmailAddress::new(None, "team@studio.example.com")],
            cc: vec![],
            bcc: vec![],
            subject: "Due Subject".to_owned(),
            text_body: "Auto body".to_owned(),
            cadence: RecurrenceCadence::Daily,
            hour: 9,
            minute: 0,
            tz_offset_minutes: 0,
            weekday: None,
            day_of_month: None,
            enabled: true,
            next_run_ts: Some(past_due),
            end_at_ts: None,
            max_runs: Some(1),
            run_count: 0,
            last_run_ts: None,
            last_outbox_id: None,
            created_at_ts: past_due - 3600,
            updated_at_ts: past_due - 3600,
        };
        state
            .store
            .seed_recurring_schedule_exact(due_sched)
            .await
            .unwrap();

        let enqueued = process_recurring_tick(&state).await;
        assert_eq!(enqueued, 1);

        // Second tick must not re-fire
        let second = process_recurring_tick(&state).await;
        assert_eq!(second, 0);

        let runs = state
            .store
            .list_recurring_runs("due-tick-test".to_owned(), 10)
            .await
            .unwrap();
        assert_eq!(runs.len(), 1);
        assert_eq!(runs[0].status, plume_core::RecurringRunStatus::Enqueued);
        assert!(runs[0].outbox_id.is_some());

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn run_now_finalize_emits_outbox_event_and_succeeds_when_run_log_fails() {
        use plume_core::{OutboxId, OutboxItem, OutboxStatus};
        use plume_protocol::DaemonEvent;

        let (events_tx, mut events_rx) = broadcast::channel(8);
        let item = OutboxItem {
            id: OutboxId::new("outbox-manual-1"),
            idempotency_key: "recurring:s1:manual:test".to_owned(),
            account_id: AccountId::new("work"),
            subject: "Manual Run".to_owned(),
            to: vec![EmailAddress::new(None, "team@studio.example.com")],
            status: OutboxStatus::Queued,
            undo_until_ts: None,
            send_at_ts: None,
            attempts: 0,
            last_error: None,
            created_at_ts: 1_700_000_000,
            updated_at_ts: 1_700_000_000,
        };

        let resp = super::finalize_run_now(
            &events_tx,
            "req-1",
            "s1",
            item.clone(),
            Err("disk full".to_owned()),
        );

        assert!(
            resp.error.is_none(),
            "must not return RPC error after enqueue"
        );
        let result = resp.result.expect("expected success payload");
        assert_eq!(result["outbox_item"]["id"], "outbox-manual-1");
        assert!(result.get("run_entry").is_none());
        let warning = result["warning"]
            .as_str()
            .expect("expected warning message");
        assert!(warning.contains("outbox-manual-1"));
        assert!(warning.contains("disk full"));

        match events_rx.try_recv().expect("expected OutboxUpdated event") {
            DaemonEvent::OutboxUpdated { item: emitted } => {
                assert_eq!(emitted.id, item.id);
            }
            other => panic!("unexpected event: {other:?}"),
        }
    }
}
