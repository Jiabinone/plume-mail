use crate::*;
use plume_protocol::RpcRequest;

#[tokio::test]
async fn sender_prefs_rpc_normalizes_preserves_partial_updates_prunes_empty_and_deletes() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-sender-prefs-{short}"));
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

    // 1. Missing sender returns { preference: null }
    let miss = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.get",
            serde_json::json!({ "sender_addr": "  News@Example.COM  " }),
        ),
    )
    .await;
    assert!(miss.error.is_none(), "unexpected error: {:?}", miss.error);
    assert!(miss.result.unwrap()["preference"].is_null());

    // 2. Upsert with mixed case & whitespace normalizes sender_addr
    let upsert1 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.upsert",
            serde_json::json!({
                "preference": {
                    "sender_addr": "  News@Example.COM ",
                    "auto_translate": true,
                    "display_mode": "bilingual",
                    "engine": "ai",
                    "force_light_paper": null,
                    "updated_at_ts": 0
                }
            }),
        ),
    )
    .await;
    assert!(
        upsert1.error.is_none(),
        "unexpected error: {:?}",
        upsert1.error
    );
    let p1 = upsert1.result.unwrap()["preference"].clone();
    assert_eq!(p1["sender_addr"], "news@example.com");
    assert_eq!(p1["auto_translate"], true);
    assert_eq!(p1["display_mode"], "bilingual");
    assert_eq!(p1["engine"], "ai");
    assert!(p1["force_light_paper"].is_null());
    assert!(p1["updated_at_ts"].as_i64().unwrap() > 0);

    // 3. Get with different casing hits the normalized row
    let get1 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.get",
            serde_json::json!({ "sender_addr": "NEWS@EXAMPLE.COM" }),
        ),
    )
    .await;
    assert!(get1.error.is_none());
    let fetched1 = get1.result.unwrap()["preference"].clone();
    assert_eq!(fetched1["sender_addr"], "news@example.com");
    assert_eq!(fetched1["display_mode"], "bilingual");

    // 4. Update adding force_light_paper while preserving translation settings
    let upsert2 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.upsert",
            serde_json::json!({
                "preference": {
                    "sender_addr": "news@example.com",
                    "auto_translate": true,
                    "display_mode": "bilingual",
                    "engine": "ai",
                    "force_light_paper": true,
                    "updated_at_ts": 0
                }
            }),
        ),
    )
    .await;
    assert!(upsert2.error.is_none());
    let p2 = upsert2.result.unwrap()["preference"].clone();
    assert_eq!(p2["auto_translate"], true);
    assert_eq!(p2["display_mode"], "bilingual");
    assert_eq!(p2["engine"], "ai");
    assert_eq!(p2["force_light_paper"], true);

    // Add a second sender for list + delete verification
    let upsert_other = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.upsert",
            serde_json::json!({
                "preference": {
                    "sender_addr": "alerts@github.com",
                    "auto_translate": false,
                    "display_mode": null,
                    "engine": null,
                    "force_light_paper": false,
                    "updated_at_ts": 0
                }
            }),
        ),
    )
    .await;
    assert!(upsert_other.error.is_none());

    // 5. List returns both saved senders
    let list_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("sender_prefs.list", serde_json::json!({})),
    )
    .await;
    assert!(list_resp.error.is_none());
    let list_arr = list_resp.result.unwrap();
    let items = list_arr.as_array().unwrap();
    assert_eq!(items.len(), 2);

    // 6. Auto-pruning: upserting with all 4 optional fields null deletes the row and returns preference: null
    let pruned = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.upsert",
            serde_json::json!({
                "preference": {
                    "sender_addr": "NEWS@EXAMPLE.COM",
                    "auto_translate": null,
                    "display_mode": null,
                    "engine": null,
                    "force_light_paper": null,
                    "updated_at_ts": 0
                }
            }),
        ),
    )
    .await;
    assert!(pruned.error.is_none());
    assert!(pruned.result.unwrap()["preference"].is_null());

    let after_prune = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.get",
            serde_json::json!({ "sender_addr": "news@example.com" }),
        ),
    )
    .await;
    assert!(after_prune.result.unwrap()["preference"].is_null());

    // 7. Explicit delete removes remaining sender and returns { deleted: true }, second delete returns { deleted: false }
    let del1 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.delete",
            serde_json::json!({ "sender_addr": "  ALERTS@GITHUB.COM " }),
        ),
    )
    .await;
    assert!(del1.error.is_none());
    assert_eq!(del1.result.unwrap()["deleted"], true);

    let del2 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.delete",
            serde_json::json!({ "sender_addr": "alerts@github.com" }),
        ),
    )
    .await;
    assert!(del2.error.is_none());
    assert_eq!(del2.result.unwrap()["deleted"], false);

    let list_empty = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("sender_prefs.list", serde_json::json!({})),
    )
    .await;
    assert_eq!(list_empty.result.unwrap().as_array().unwrap().len(), 0);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn sender_prefs_upsert_distinguishes_absent_keys_from_explicit_null() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-spref-merge-{short}"));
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

    // 1. Seed translation fields
    let r1 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.upsert",
            serde_json::json!({
                "preference": {
                    "sender_addr": "Alice@Example.com",
                    "auto_translate": true,
                    "display_mode": "bilingual",
                    "engine": "ai"
                }
            }),
        ),
    )
    .await;
    assert!(r1.error.is_none(), "unexpected error: {:?}", r1.error);

    // 2. Partial upsert sending ONLY force_light_paper: true must preserve auto_translate/display_mode/engine
    let r2 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.upsert",
            serde_json::json!({
                "preference": {
                    "sender_addr": "Alice@Example.com",
                    "force_light_paper": true
                }
            }),
        ),
    )
    .await;
    assert!(r2.error.is_none(), "unexpected error: {:?}", r2.error);
    let p2 = r2.result.unwrap()["preference"].clone();
    assert_eq!(p2["sender_addr"], "alice@example.com");
    assert_eq!(p2["auto_translate"], true);
    assert_eq!(p2["display_mode"], "bilingual");
    assert_eq!(p2["engine"], "ai");
    assert_eq!(p2["force_light_paper"], true);

    // 3. Explicit null clears ONLY force_light_paper while preserving the other three columns
    let r3 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.upsert",
            serde_json::json!({
                "preference": {
                    "sender_addr": "ALICE@EXAMPLE.COM",
                    "force_light_paper": null
                }
            }),
        ),
    )
    .await;
    assert!(r3.error.is_none(), "unexpected error: {:?}", r3.error);
    let p3 = r3.result.unwrap()["preference"].clone();
    assert_eq!(p3["auto_translate"], true);
    assert_eq!(p3["display_mode"], "bilingual");
    assert_eq!(p3["engine"], "ai");
    assert!(p3["force_light_paper"].is_null());

    // 4. Clearing the remaining three fields explicitly auto-prunes the row
    let r4 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.upsert",
            serde_json::json!({
                "preference": {
                    "sender_addr": "alice@example.com",
                    "auto_translate": null,
                    "display_mode": null,
                    "engine": null
                }
            }),
        ),
    )
    .await;
    assert!(r4.error.is_none(), "unexpected error: {:?}", r4.error);
    assert!(r4.result.unwrap()["preference"].is_null());

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn sender_prefs_upsert_preserves_updates_and_clears_default_category() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-spref-cat-{short}"));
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

    // 1. Set default_category + auto_translate
    let r1 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.upsert",
            serde_json::json!({
                "preference": {
                    "sender_addr": "Newsletter@Substack.com",
                    "auto_translate": true,
                    "default_category": "newsletters"
                }
            }),
        ),
    )
    .await;
    assert!(r1.error.is_none());
    let p1 = r1.result.unwrap()["preference"].clone();
    assert_eq!(p1["default_category"], "newsletters");
    assert_eq!(p1["auto_translate"], true);

    // 2. Partial upsert omitting default_category must preserve it
    let r2 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.upsert",
            serde_json::json!({
                "preference": {
                    "sender_addr": "newsletter@substack.com",
                    "force_light_paper": true
                }
            }),
        ),
    )
    .await;
    assert!(r2.error.is_none());
    let p2 = r2.result.unwrap()["preference"].clone();
    assert_eq!(p2["default_category"], "newsletters");
    assert_eq!(p2["auto_translate"], true);
    assert_eq!(p2["force_light_paper"], true);

    // 3. Explicit default_category: null clears only default_category
    let r3 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.upsert",
            serde_json::json!({
                "preference": {
                    "sender_addr": "newsletter@substack.com",
                    "default_category": null
                }
            }),
        ),
    )
    .await;
    assert!(r3.error.is_none());
    let p3 = r3.result.unwrap()["preference"].clone();
    assert!(p3["default_category"].is_null());
    assert_eq!(p3["auto_translate"], true);
    assert_eq!(p3["force_light_paper"], true);

    // 4. Clearing remaining fields auto-prunes the row
    let r4 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.upsert",
            serde_json::json!({
                "preference": {
                    "sender_addr": "newsletter@substack.com",
                    "auto_translate": null,
                    "force_light_paper": null
                }
            }),
        ),
    )
    .await;
    assert!(r4.error.is_none());
    assert!(r4.result.unwrap()["preference"].is_null());

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn sender_prefs_upsert_preserves_and_clears_unsubscribed_at_ts() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-spref-unsub-{short}"));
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

    // 1. Mark sender unsubscribed
    let marked = state
        .store
        .mark_sender_unsubscribed("news@example.com".to_owned(), 1_735_300_000, false)
        .await
        .unwrap();
    assert_eq!(marked.unsubscribed_at_ts, Some(1_735_300_000));

    // 2. Partial upsert omitting unsubscribed_at_ts must preserve it
    let partial = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.upsert",
            serde_json::json!({
                "preference": {
                    "sender_addr": "news@example.com",
                    "force_light_paper": true,
                    "updated_at_ts": 0
                }
            }),
        ),
    )
    .await;
    assert!(partial.error.is_none());
    let p_val = partial.result.unwrap()["preference"].clone();
    assert_eq!(p_val["force_light_paper"], true);
    assert_eq!(p_val["unsubscribed_at_ts"], 1_735_300_000);

    // 3. Explicit null clears unsubscribed_at_ts while preserving force_light_paper
    let cleared = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.upsert",
            serde_json::json!({
                "preference": {
                    "sender_addr": "news@example.com",
                    "unsubscribed_at_ts": null,
                    "updated_at_ts": 0
                }
            }),
        ),
    )
    .await;
    assert!(cleared.error.is_none());
    let c_val = cleared.result.unwrap()["preference"].clone();
    assert_eq!(c_val["force_light_paper"], true);
    assert!(c_val["unsubscribed_at_ts"].is_null());

    // 4. Clearing remaining field auto-prunes row
    let pruned = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.upsert",
            serde_json::json!({
                "preference": {
                    "sender_addr": "news@example.com",
                    "force_light_paper": null,
                    "updated_at_ts": 0
                }
            }),
        ),
    )
    .await;
    assert!(pruned.error.is_none());
    assert!(pruned.result.unwrap()["preference"].is_null());

    let _ = std::fs::remove_dir_all(&dir);
}
