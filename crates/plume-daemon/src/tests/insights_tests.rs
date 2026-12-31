#![forbid(unsafe_code)]

use crate::*;
use plume_protocol::{ERR_INVALID_PARAMS, InboxInsightsReport, RpcRequest};
use serde_json::json;

async fn make_daemon_state() -> (Arc<DaemonState>, PathBuf) {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-insights-rpc-{short}"));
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
            demo_mode: true,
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
async fn inbox_insights_rpc_returns_live_demo_report_and_respects_params() {
    let (state, dir) = make_daemon_state().await;

    // 1. Default params (30d unified)
    let resp = rpc::dispatch_rpc(&state, RpcRequest::new("inbox.insights", json!({}))).await;
    assert!(resp.error.is_none(), "{:?}", resp.error);
    let report: InboxInsightsReport = serde_json::from_value(resp.result.unwrap()).unwrap();
    assert_eq!(report.overview.window_days, 30);
    assert!(report.overview.total_received > 0);
    assert_eq!(report.hourly_distribution.len(), 24);
    assert!(!report.categories.is_empty());
    assert!(!report.top_senders.is_empty());
    assert_eq!(
        report.daily_volume.iter().map(|d| d.received).sum::<u64>(),
        report.overview.total_received
    );

    // 2. Explicit 7d and 90d windows + clamping
    let resp_7 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("inbox.insights", json!({ "window_days": 7 })),
    )
    .await;
    assert!(resp_7.error.is_none(), "{:?}", resp_7.error);
    let report_7: InboxInsightsReport = serde_json::from_value(resp_7.result.unwrap()).unwrap();
    assert_eq!(report_7.overview.window_days, 7);
    assert!(report_7.overview.total_received <= report.overview.total_received);

    let resp_clamped = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("inbox.insights", json!({ "window_days": 365 })),
    )
    .await;
    assert!(resp_clamped.error.is_none(), "{:?}", resp_clamped.error);
    let report_90: InboxInsightsReport =
        serde_json::from_value(resp_clamped.result.unwrap()).unwrap();
    assert_eq!(report_90.overview.window_days, 90);
    assert!(report_90.overview.total_received >= report.overview.total_received);

    // 3. Account-scoped query
    let accounts = state.store.list_account_infos().await.unwrap();
    let first_account_id = accounts[0].id.0.clone();
    let resp_acc = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "inbox.insights",
            json!({ "window_days": 30, "account_id": first_account_id }),
        ),
    )
    .await;
    assert!(resp_acc.error.is_none(), "{:?}", resp_acc.error);
    let report_acc: InboxInsightsReport = serde_json::from_value(resp_acc.result.unwrap()).unwrap();
    assert_eq!(
        report_acc.account_id.as_ref().map(|a| a.0.as_str()),
        Some(first_account_id.as_str())
    );
    assert!(report_acc.overview.total_received <= report.overview.total_received);

    // 4. Invalid param type returns ERR_INVALID_PARAMS
    let bad = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("inbox.insights", json!({ "window_days": "not-a-number" })),
    )
    .await;
    assert_eq!(bad.error.unwrap().code, ERR_INVALID_PARAMS);

    let _ = std::fs::remove_dir_all(&dir);
}
