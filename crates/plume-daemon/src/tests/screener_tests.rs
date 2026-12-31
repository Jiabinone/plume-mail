use crate::*;
use plume_core::ScreenerDecision;
use plume_protocol::{
    RpcRequest, ScreenerDecideResult, ScreenerListDecisionsResult, ScreenerListPendingResult,
    ScreenerResetResult,
};
use serde_json::json;

async fn make_demo_daemon_state() -> (Arc<DaemonState>, PathBuf) {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-screener-rpc-{short}"));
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
async fn screener_rpc_list_decide_and_reset_roundtrip_in_demo_mode() {
    let (state, dir) = make_demo_daemon_state().await;

    // 1. list_pending returns seeded demo first-time senders and summary
    let pending_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("screener.list_pending", json!({ "limit": 50 })),
    )
    .await;
    assert!(pending_resp.error.is_none(), "{:?}", pending_resp.error);
    let pending: ScreenerListPendingResult =
        serde_json::from_value(pending_resp.result.unwrap()).unwrap();
    assert!(pending.candidates.len() >= 3);
    assert!(
        pending
            .candidates
            .iter()
            .any(|c| c.sender_address == "marcus.vance@pipelineboost.io")
    );
    assert!(
        pending
            .candidates
            .iter()
            .any(|c| c.sender_address == "editor@craftingsystems.dev")
    );
    assert!(
        pending
            .candidates
            .iter()
            .any(|c| c.sender_address == "elena.rostova@horizon-talent.io")
    );
    assert_eq!(pending.summary.approved_primary_count, 1);
    assert_eq!(pending.summary.screened_out_count, 1);

    // 2. list_decisions returns the 2 seeded historical decisions
    let decisions_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("screener.list_decisions", json!({ "limit": 50 })),
    )
    .await;
    assert!(decisions_resp.error.is_none(), "{:?}", decisions_resp.error);
    let decisions: ScreenerListDecisionsResult =
        serde_json::from_value(decisions_resp.result.unwrap()).unwrap();
    assert_eq!(decisions.decisions.len(), 2);

    // 3. decide -> screen out cold sales pitch
    let decide_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "screener.decide",
            json!({
                "sender_address": "marcus.vance@pipelineboost.io",
                "display_name": "Marcus Vance",
                "decision": "screened_out"
            }),
        ),
    )
    .await;
    assert!(decide_resp.error.is_none(), "{:?}", decide_resp.error);
    let decided: ScreenerDecideResult =
        serde_json::from_value(decide_resp.result.unwrap()).unwrap();
    assert_eq!(decided.record.decision, ScreenerDecision::ScreenedOut);
    assert_eq!(decided.affected_messages, 1);
    assert_eq!(decided.summary.screened_out_count, 2);

    // 4. decide -> approve feed for indie digest
    let feed_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "screener.decide",
            json!({
                "sender_address": "editor@craftingsystems.dev",
                "display_name": "Crafting Systems",
                "decision": "approved_feed"
            }),
        ),
    )
    .await;
    assert!(feed_resp.error.is_none(), "{:?}", feed_resp.error);
    let feed_decided: ScreenerDecideResult =
        serde_json::from_value(feed_resp.result.unwrap()).unwrap();
    assert_eq!(feed_decided.record.decision, ScreenerDecision::ApprovedFeed);
    assert_eq!(feed_decided.affected_messages, 1);
    assert_eq!(feed_decided.summary.approved_feed_count, 1);

    // 5. reset -> removes decision and restores sender to pending
    let reset_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "screener.reset",
            json!({ "sender_address": "editor@craftingsystems.dev" }),
        ),
    )
    .await;
    assert!(reset_resp.error.is_none(), "{:?}", reset_resp.error);
    let reset: ScreenerResetResult = serde_json::from_value(reset_resp.result.unwrap()).unwrap();
    assert!(reset.removed);
    assert_eq!(reset.summary.approved_feed_count, 0);

    // 6. invalid sender returns ERR_INVALID_PARAMS
    let err_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "screener.decide",
            json!({
                "sender_address": "not-an-email",
                "display_name": "",
                "decision": "approved_primary"
            }),
        ),
    )
    .await;
    assert!(err_resp.error.is_some());

    let _ = std::fs::remove_dir_all(&dir);
}
