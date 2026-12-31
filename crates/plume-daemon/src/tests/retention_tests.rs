use crate::*;
use plume_core::{RetentionAction, RetentionPolicy, RetentionScope};
use plume_protocol::{
    ERR_INVALID_PARAMS, RetentionDeleteResult, RetentionListResult, RetentionPreview,
    RetentionRunResult, RpcRequest,
};
use serde_json::json;

async fn make_daemon_state(demo_mode: bool) -> (Arc<DaemonState>, PathBuf) {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-retention-rpc-{short}"));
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
async fn retention_rpc_full_roundtrip_in_demo_mode() {
    let (state, dir) = make_daemon_state(true).await;

    // 1. List returns 3 seeded demo policies
    let list_resp = rpc::dispatch_rpc(&state, RpcRequest::new("retention.list", json!({}))).await;
    assert!(list_resp.error.is_none(), "{:?}", list_resp.error);
    let list: RetentionListResult = serde_json::from_value(list_resp.result.unwrap()).unwrap();
    assert_eq!(list.policies.len(), 3);

    // 2. Preview OTP policy returns aged OTP messages (>= 2)
    let preview_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "retention.preview",
            json!({ "policy_id": "demo-retention-otp", "sample_limit": 20 }),
        ),
    )
    .await;
    assert!(preview_resp.error.is_none(), "{:?}", preview_resp.error);
    let preview: RetentionPreview = serde_json::from_value(preview_resp.result.unwrap()).unwrap();
    assert_eq!(preview.policy_id, "demo-retention-otp");
    assert!(preview.matched_count >= 2);
    assert_eq!(preview.sample_messages.len() as u64, preview.matched_count);

    // 3. Background scheduler sweep is skipped in demo_mode
    let bg_affected = scheduler::process_retention_sweep_tick(&state).await;
    assert_eq!(bg_affected, 0);

    // 4. Manual retention.run sweeps matched messages and emits counts
    let mut rx = state.events_tx.subscribe();
    let run_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "retention.run",
            json!({ "policy_id": "demo-retention-otp" }),
        ),
    )
    .await;
    assert!(run_resp.error.is_none(), "{:?}", run_resp.error);
    let run_res: RetentionRunResult = serde_json::from_value(run_resp.result.unwrap()).unwrap();
    assert_eq!(run_res.affected_count, preview.matched_count);
    assert_eq!(run_res.action, RetentionAction::Trash);
    assert!(rx.try_recv().is_ok(), "expected CountsUpdated event");

    // 5. Upsert custom sender_domain policy and delete it
    let custom_policy = RetentionPolicy {
        id: String::new(),
        name: "Store Deals".to_owned(),
        enabled: true,
        scope: RetentionScope::SenderDomain {
            domain: "Store.Example".to_owned(),
        },
        older_than_days: 5,
        only_if_read: true,
        exclude_starred: true,
        exclude_pinned: true,
        exclude_vip: true,
        action: RetentionAction::Archive,
        last_run_ts: None,
        last_matched_count: 0,
        created_at_ts: 0,
        updated_at_ts: 0,
    };
    let upsert_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("retention.upsert", json!({ "policy": custom_policy })),
    )
    .await;
    assert!(upsert_resp.error.is_none(), "{:?}", upsert_resp.error);
    let saved: RetentionPolicy = serde_json::from_value(upsert_resp.result.unwrap()).unwrap();
    assert!(!saved.id.is_empty());
    assert_eq!(
        saved.scope,
        RetentionScope::SenderDomain {
            domain: "store.example".to_owned()
        }
    );

    let del_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("retention.delete", json!({ "policy_id": saved.id })),
    )
    .await;
    assert!(del_resp.error.is_none(), "{:?}", del_resp.error);
    let del: RetentionDeleteResult = serde_json::from_value(del_resp.result.unwrap()).unwrap();
    assert!(del.deleted);

    // 6. Invalid policy returns ERR_INVALID_PARAMS
    let bad_policy = RetentionPolicy {
        name: "   ".to_owned(),
        ..saved
    };
    let bad_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("retention.upsert", json!({ "policy": bad_policy })),
    )
    .await;
    assert_eq!(bad_resp.error.unwrap().code, ERR_INVALID_PARAMS);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn retention_scheduler_sweeps_due_policies_in_non_demo_mode() {
    let (state, dir) = make_daemon_state(false).await;
    let affected = scheduler::process_retention_sweep_tick(&state).await;
    // demo-retention-otp (>=2) and demo-retention-promotions (>=2) are enabled
    assert!(affected >= 4);

    // Immediate second tick is skipped because last_run_ts < 6h ago
    let second = scheduler::process_retention_sweep_tick(&state).await;
    assert_eq!(second, 0);

    let _ = std::fs::remove_dir_all(&dir);
}
