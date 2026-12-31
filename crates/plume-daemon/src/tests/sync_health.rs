use crate::*;
use plume_protocol::RpcRequest;

#[tokio::test]
async fn sync_health_and_storage_rpcs_work_end_to_end_in_demo_and_real_modes() {
    // 1. Demo mode RPC roundtrip
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-diag-demo-{short}"));
    let uploads_dir = dir.join("uploads");
    let cache_dir = dir.join("attachment-cache");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    std::fs::create_dir_all(&cache_dir).unwrap();

    let db_path = dir.join("plume-demo.db");
    let store = Store::open(&db_path).unwrap();
    demo::seed_demo_data(&store).await.unwrap();
    demo::seed_demo_attachment_cache(&cache_dir);
    let vault = Vault::open_in_dir(&dir).unwrap();
    let (events_tx, _) = broadcast::channel(64);
    let (shutdown_tx, _) = watch::channel(false);
    let (sync_config_tx, _) = watch::channel(0u64);

    let demo_state = Arc::new(DaemonState {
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

    // sync.health returns demo accounts including IDLE and Backoff
    let health_resp = rpc::dispatch_rpc(
        &demo_state,
        RpcRequest::new("sync.health", serde_json::json!({})),
    )
    .await;
    assert!(health_resp.error.is_none());
    let report: plume_core::SyncHealthReport =
        serde_json::from_value(health_resp.result.unwrap()).unwrap();
    assert_eq!(report.accounts.len(), 3);
    assert!(
        report
            .accounts
            .iter()
            .any(|a| a.state == SyncHealthState::Idle && a.idle_active)
    );
    assert!(
        report
            .accounts
            .iter()
            .any(|a| a.state == SyncHealthState::Backoff && a.last_error.is_some())
    );

    // Retrying the backing-off demo account recovers it to Healthy
    let retry_resp = rpc::dispatch_rpc(
        &demo_state,
        RpcRequest::new(
            "accounts.sync_now",
            serde_json::json!({ "account_id": "icloud" }),
        ),
    )
    .await;
    assert!(retry_resp.error.is_none());
    let health_after_retry: plume_core::SyncHealthReport = serde_json::from_value(
        rpc::dispatch_rpc(
            &demo_state,
            RpcRequest::new("sync.health", serde_json::json!({})),
        )
        .await
        .result
        .unwrap(),
    )
    .unwrap();
    let icloud = health_after_retry
        .accounts
        .iter()
        .find(|a| a.account_id.as_str() == "icloud")
        .unwrap();
    assert_eq!(icloud.state, SyncHealthState::Healthy);
    assert_eq!(icloud.consecutive_errors, 0);

    // storage.stats reports DB, bodies, attachments, and AI cache
    let stats_resp = rpc::dispatch_rpc(
        &demo_state,
        RpcRequest::new("storage.stats", serde_json::json!({})),
    )
    .await;
    assert!(stats_resp.error.is_none());
    let stats: plume_core::StorageBreakdown =
        serde_json::from_value(stats_resp.result.unwrap()).unwrap();
    assert!(stats.db_bytes > 0);
    assert!(stats.cached_attachment_count >= 2);
    assert!(stats.cached_attachment_bytes > 0);
    assert!(stats.ai_cache_count >= 1);

    // storage.prune_cache prunes >30d attachments and preserves attachment metadata
    let prune_resp = rpc::dispatch_rpc(
        &demo_state,
        RpcRequest::new(
            "storage.prune_cache",
            serde_json::json!({ "older_than_days": 30, "include_ai_cache": true }),
        ),
    )
    .await;
    assert!(prune_resp.error.is_none());
    let prune: plume_core::CachePruneResult =
        serde_json::from_value(prune_resp.result.unwrap()).unwrap();
    assert!(prune.pruned_attachments >= 1);
    assert!(prune.reclaimed_attachment_bytes > 0);
    assert!(prune.cleared_ai_entries >= 1);
    assert_eq!(
        prune.total_reclaimed_bytes,
        prune.reclaimed_attachment_bytes + prune.reclaimed_ai_bytes
    );

    // storage.vacuum compacts cleanly
    let vac_resp = rpc::dispatch_rpc(
        &demo_state,
        RpcRequest::new("storage.vacuum", serde_json::json!({})),
    )
    .await;
    assert!(vac_resp.error.is_none());
    let vac: plume_core::VacuumResult = serde_json::from_value(vac_resp.result.unwrap()).unwrap();
    assert!(vac.before_bytes > 0);
    assert!(vac.after_bytes > 0);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn sync_health_recovery_clears_stale_db_error_and_prevents_map_leaks() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-health-reg-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();

    let store = Store::open_in_memory().unwrap();
    let vault = Vault::open_in_dir(&dir).unwrap();
    let (events_tx, _) = broadcast::channel(32);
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
            demo_mode: false,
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

    // 1. Seed a real account with a stale SQLite last_error
    let acct_id = AccountId::new("work-main");
    let upsert_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "accounts.upsert",
            serde_json::json!({
                "config": {
                    "id": "work-main",
                    "display_name": "Work",
                    "email": { "name": "Work", "address": "work@example.com" },
                    "color": "blue",
                    "protocol": "imap_smtp",
                    "enabled": true,
                    "sync_on_start": false,
                    "imap": { "host": "imap.example.com", "port": 993, "tls": true, "starttls": false, "username": "work@example.com", "use_xoauth2": false },
                    "smtp": { "host": "smtp.example.com", "port": 465, "tls": true, "starttls": false, "username": "work@example.com", "use_xoauth2": false }
                }
            }),
        ),
    )
    .await;
    assert!(upsert_resp.error.is_none());

    state
        .store
        .set_account_state(
            acct_id.clone(),
            plume_core::AccountSyncState::Error,
            None,
            Some("stale sqlite timeout".to_owned()),
        )
        .await
        .unwrap();

    // 2. Live recovery to Healthy or Idle must NOT leak stale SQLite last_error
    state.record_sync_success(&acct_id, 1_767_100_000);
    let healthy_report: plume_core::SyncHealthReport = serde_json::from_value(
        rpc::dispatch_rpc(
            &state,
            RpcRequest::new("sync.health", serde_json::json!({})),
        )
        .await
        .result
        .unwrap(),
    )
    .unwrap();
    let entry = healthy_report
        .accounts
        .iter()
        .find(|a| a.account_id == acct_id)
        .unwrap();
    assert_eq!(entry.state, SyncHealthState::Healthy);
    assert_eq!(entry.last_error, None);

    state.record_sync_idle(&acct_id);
    let idle_report: plume_core::SyncHealthReport = serde_json::from_value(
        rpc::dispatch_rpc(
            &state,
            RpcRequest::new("sync.health", serde_json::json!({})),
        )
        .await
        .result
        .unwrap(),
    )
    .unwrap();
    let entry = idle_report
        .accounts
        .iter()
        .find(|a| a.account_id == acct_id)
        .unwrap();
    assert_eq!(entry.state, SyncHealthState::Idle);
    assert_eq!(entry.last_error, None);

    // 3. Unknown account_id in accounts.sync_now returns error and does NOT leak into sync_health
    let unknown_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "accounts.sync_now",
            serde_json::json!({ "account_id": "nonexistent-acct" }),
        ),
    )
    .await;
    assert!(unknown_resp.error.is_some());
    assert!(
        !state
            .sync_health_snapshot()
            .contains_key(&AccountId::new("nonexistent-acct"))
    );

    // 4. accounts.delete removes telemetry entry from sync_health
    assert!(state.sync_health_snapshot().contains_key(&acct_id));
    let del_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "accounts.delete",
            serde_json::json!({ "account_id": "work-main" }),
        ),
    )
    .await;
    assert!(del_resp.error.is_none());
    assert!(!state.sync_health_snapshot().contains_key(&acct_id));

    // 5. storage.prune_cache rejects contradictory flags with ERR_INVALID_PARAMS
    let bad_prune_1 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "storage.prune_cache",
            serde_json::json!({ "ai_cache_only": true, "include_ai_cache": false }),
        ),
    )
    .await;
    assert_eq!(
        bad_prune_1.error.as_ref().map(|e| e.code),
        Some(plume_protocol::ERR_INVALID_PARAMS)
    );

    let bad_prune_2 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "storage.prune_cache",
            serde_json::json!({ "ai_cache_only": true, "older_than_days": 30 }),
        ),
    )
    .await;
    assert_eq!(
        bad_prune_2.error.as_ref().map(|e| e.code),
        Some(plume_protocol::ERR_INVALID_PARAMS)
    );

    // 6. Attachment cache account_id path segment sanitization
    assert_eq!(
        rpc::sanitize_cache_path_segment("work-main"),
        Some("work-main")
    );
    assert_eq!(
        rpc::sanitize_cache_path_segment("user@example.com"),
        Some("user@example.com")
    );
    assert_eq!(rpc::sanitize_cache_path_segment(""), None);
    assert_eq!(rpc::sanitize_cache_path_segment("."), None);
    assert_eq!(rpc::sanitize_cache_path_segment(".."), None);
    assert_eq!(rpc::sanitize_cache_path_segment("../escape"), None);
    assert_eq!(rpc::sanitize_cache_path_segment("a/b"), None);
    assert_eq!(rpc::sanitize_cache_path_segment("a\\b"), None);
    assert_eq!(rpc::sanitize_cache_path_segment("bad\0id"), None);
    assert_eq!(rpc::sanitize_cache_path_segment("bad\nid"), None);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn disabled_account_always_reports_disabled_in_demo_and_real_modes() {
    for demo_mode in [true, false] {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-health-disabled-{demo_mode}-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();

        let store = Store::open_in_memory().unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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

        // Insert two disabled accounts: one with built-in demo id ("gmail") and one custom id
        for (id, email) in [
            ("gmail", "disabled-gmail@example.com"),
            ("archived-work", "archived@example.com"),
        ] {
            let upsert_resp = rpc::dispatch_rpc(
                &state,
                RpcRequest::new(
                    "accounts.upsert",
                    serde_json::json!({
                        "config": {
                            "id": id,
                            "display_name": id,
                            "email": { "name": id, "address": email },
                            "color": "blue",
                            "protocol": "imap_smtp",
                            "enabled": false,
                            "sync_on_start": false,
                            "imap": { "host": "imap.example.com", "port": 993, "tls": true, "starttls": false, "username": email, "use_xoauth2": false },
                            "smtp": { "host": "smtp.example.com", "port": 465, "tls": true, "starttls": false, "username": email, "use_xoauth2": false }
                        }
                    }),
                ),
            )
            .await;
            assert!(upsert_resp.error.is_none());
        }

        // Seed historical telemetry (Healthy/Idle and Backoff) for the disabled accounts
        let gmail_id = AccountId::new("gmail");
        let archived_id = AccountId::new("archived-work");
        state.record_sync_success(&gmail_id, 1_767_200_000);
        state.record_sync_idle(&gmail_id);
        state.record_sync_backoff(
            &archived_id,
            "historical network failure".to_owned(),
            60,
            1_767_200_000,
        );

        let report: plume_core::SyncHealthReport = serde_json::from_value(
            rpc::dispatch_rpc(
                &state,
                RpcRequest::new("sync.health", serde_json::json!({})),
            )
            .await
            .result
            .unwrap(),
        )
        .unwrap();

        for acct_id in [&gmail_id, &archived_id] {
            let entry = report
                .accounts
                .iter()
                .find(|a| &a.account_id == acct_id)
                .expect("disabled account must appear in sync.health");
            assert_eq!(
                entry.state,
                SyncHealthState::Disabled,
                "demo_mode={demo_mode} account={acct_id} must report Disabled"
            );
            assert!(!entry.idle_active);
            assert_eq!(entry.consecutive_errors, 0);
            assert_eq!(entry.backoff_secs, None);
            assert_eq!(entry.next_retry_ts, None);
        }

        let _ = std::fs::remove_dir_all(&dir);
    }
}
