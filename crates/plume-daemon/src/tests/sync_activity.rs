use crate::*;
use plume_core::{
    SYNC_ACTIVITY_MAX_PER_ACCOUNT, SyncActivityKind, SyncActivityLevel, SyncActivityReport,
};
use plume_protocol::{RpcRequest, SyncClearActivityLogResult};

fn make_test_state(demo_mode: bool, dir: &std::path::Path) -> Arc<DaemonState> {
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    let vault = Vault::open_in_dir(dir).unwrap();
    let (events_tx, _) = broadcast::channel(32);
    let (shutdown_tx, _) = watch::channel(false);
    let (sync_config_tx, _) = watch::channel(0u64);
    Arc::new(DaemonState {
        config: DaemonConfig {
            home_dir: dir.to_path_buf(),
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
    })
}

async fn upsert_account(state: &Arc<DaemonState>, id: &str, email: &str, protocol: &str) {
    let resp = rpc::dispatch_rpc(
        state,
        RpcRequest::new(
            "accounts.upsert",
            serde_json::json!({
                "config": {
                    "id": id,
                    "display_name": id,
                    "email": { "name": id, "address": email },
                    "color": "blue",
                    "protocol": protocol,
                    "enabled": true,
                    "sync_on_start": false,
                    "imap": { "host": "imap.example.com", "port": 993, "tls": true, "starttls": false, "username": email, "use_xoauth2": false },
                    "smtp": { "host": "smtp.example.com", "port": 465, "tls": true, "starttls": false, "username": email, "use_xoauth2": false }
                }
            }),
        ),
    )
    .await;
    assert!(resp.error.is_none(), "upsert failed: {:?}", resp.error);
}

#[tokio::test]
async fn sync_activity_ring_buffer_caps_orders_and_scrubs_secrets() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-sync-act-live-{short}"));
    let state = make_test_state(false, &dir);
    upsert_account(&state, "imap-1", "imap@example.com", "imap_smtp").await;
    upsert_account(&state, "jmap-1", "jmap@example.com", "jmap").await;

    let acct_a = AccountId::new("imap-1");
    let acct_b = AccountId::new("jmap-1");

    // Push more than SYNC_ACTIVITY_MAX_PER_ACCOUNT events for acct_a to verify ring cap
    for i in 0..(SYNC_ACTIVITY_MAX_PER_ACCOUNT + 15) {
        state.record_sync_started(&acct_a);
        state.record_sync_success(&acct_a, 1_770_000_000 + i as i64);
    }
    assert_eq!(
        state.sync_health_snapshot()[&acct_a].recent_events.len(),
        SYNC_ACTIVITY_MAX_PER_ACCOUNT
    );

    // Record credential-bearing backoff & error events
    state.record_sync_backoff(
        &acct_a,
        "Auth failed: Authorization: Bearer super_secret_jwt token=tok_12345".to_owned(),
        30,
        1_770_001_000,
    );
    state.record_sync_error(
        &acct_b,
        "Connect failed for imaps://alice:pw99@mail.example.com:993 password=my_pw".to_owned(),
    );

    // Verify full report sorting (ts DESC, seq DESC) and secret scrubbing
    let all_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("sync.activity_log", serde_json::json!({})),
    )
    .await;
    assert!(all_resp.error.is_none());
    let report: SyncActivityReport = serde_json::from_value(all_resp.result.unwrap()).unwrap();
    assert_eq!(report.entries.len(), SYNC_ACTIVITY_MAX_PER_ACCOUNT + 1);
    for pair in report.entries.windows(2) {
        let a = &pair[0];
        let b = &pair[1];
        assert!(
            (a.ts, a.seq) >= (b.ts, b.seq),
            "entries must be sorted descending by (ts, seq)"
        );
    }

    let raw_json = serde_json::to_string(&report).unwrap();
    assert!(!raw_json.contains("super_secret_jwt"));
    assert!(!raw_json.contains("tok_12345"));
    assert!(!raw_json.contains("pw99"));
    assert!(!raw_json.contains("my_pw"));
    assert!(raw_json.contains("[REDACTED]"));

    // Filter by account_id + level + limit
    let filtered_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sync.activity_log",
            serde_json::json!({ "account_id": "imap-1", "level": "warn", "limit": 5 }),
        ),
    )
    .await;
    let filtered: SyncActivityReport =
        serde_json::from_value(filtered_resp.result.unwrap()).unwrap();
    assert_eq!(filtered.entries.len(), 1);
    assert_eq!(filtered.entries[0].kind, SyncActivityKind::Backoff);
    assert_eq!(filtered.entries[0].level, SyncActivityLevel::Warn);
    assert_eq!(filtered.entries[0].backoff_secs, Some(30));

    // Duration is recorded when started -> succeeded pair runs
    let last_success = report
        .entries
        .iter()
        .find(|e| e.account_id == acct_a && e.kind == SyncActivityKind::Succeeded)
        .unwrap();
    assert!(last_success.duration_ms.is_some());

    // Clear single account preserves the other account
    let clear_one_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sync.clear_activity_log",
            serde_json::json!({ "account_id": "imap-1" }),
        ),
    )
    .await;
    let cleared_one: SyncClearActivityLogResult =
        serde_json::from_value(clear_one_resp.result.unwrap()).unwrap();
    assert_eq!(
        cleared_one.cleared_count,
        SYNC_ACTIVITY_MAX_PER_ACCOUNT as u64
    );

    let after_one: SyncActivityReport = serde_json::from_value(
        rpc::dispatch_rpc(
            &state,
            RpcRequest::new("sync.activity_log", serde_json::json!({})),
        )
        .await
        .result
        .unwrap(),
    )
    .unwrap();
    assert_eq!(after_one.entries.len(), 1);
    assert_eq!(after_one.entries[0].account_id, acct_b);

    // Clear all remaining
    let clear_all: SyncClearActivityLogResult = serde_json::from_value(
        rpc::dispatch_rpc(
            &state,
            RpcRequest::new("sync.clear_activity_log", serde_json::json!({})),
        )
        .await
        .result
        .unwrap(),
    )
    .unwrap();
    assert_eq!(clear_all.cleared_count, 1);

    let empty_report: SyncActivityReport = serde_json::from_value(
        rpc::dispatch_rpc(
            &state,
            RpcRequest::new("sync.activity_log", serde_json::json!({})),
        )
        .await
        .result
        .unwrap(),
    )
    .unwrap();
    assert!(empty_report.entries.is_empty());
    assert_eq!(empty_report.summary.total_count, 0);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn sync_activity_demo_mode_seeds_multiproto_and_respects_clear() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-sync-act-demo-{short}"));
    let state = make_test_state(true, &dir);
    demo::seed_demo_data(&state.store).await.unwrap();

    let resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("sync.activity_log", serde_json::json!({})),
    )
    .await;
    assert!(resp.error.is_none());
    let report: SyncActivityReport = serde_json::from_value(resp.result.unwrap()).unwrap();
    assert!(report.entries.len() >= 8);
    assert!(report.summary.success_count >= 2);
    assert!(report.summary.warn_count >= 1);
    assert!(report.summary.error_count >= 1);

    // Demo secrets must already be scrubbed
    let serialized = serde_json::to_string(&report).unwrap();
    assert!(!serialized.contains("demo_secret_token_9f2a"));
    assert!(!serialized.contains("s3cr3tPass"));

    // Multiple protocols showcased in demo entries
    let protocols: std::collections::HashSet<_> = report
        .entries
        .iter()
        .map(|e| format!("{:?}", e.protocol))
        .collect();
    assert!(protocols.len() >= 2);

    // Clearing a single demo account hides its seeded entries without erasing others
    let clear_icloud: SyncClearActivityLogResult = serde_json::from_value(
        rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sync.clear_activity_log",
                serde_json::json!({ "account_id": "icloud" }),
            ),
        )
        .await
        .result
        .unwrap(),
    )
    .unwrap();
    assert!(clear_icloud.cleared_count >= 2);

    let after_clear: SyncActivityReport = serde_json::from_value(
        rpc::dispatch_rpc(
            &state,
            RpcRequest::new("sync.activity_log", serde_json::json!({})),
        )
        .await
        .result
        .unwrap(),
    )
    .unwrap();
    assert!(
        after_clear
            .entries
            .iter()
            .all(|e| e.account_id.as_str() != "icloud")
    );
    assert!(
        after_clear
            .entries
            .iter()
            .any(|e| e.account_id.as_str() == "gmail")
    );

    // New live event recorded after clear still shows up
    state.record_sync_idle(&AccountId::new("icloud"));
    let after_live: SyncActivityReport = serde_json::from_value(
        rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sync.activity_log",
                serde_json::json!({ "account_id": "icloud" }),
            ),
        )
        .await
        .result
        .unwrap(),
    )
    .unwrap();
    assert_eq!(after_live.entries.len(), 1);
    assert_eq!(after_live.entries[0].kind, SyncActivityKind::IdleEntered);

    let _ = std::fs::remove_dir_all(&dir);
}
