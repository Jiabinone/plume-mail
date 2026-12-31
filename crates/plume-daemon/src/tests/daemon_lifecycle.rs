use crate::*;
use plume_protocol::{RpcRequest, RpcResponse};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

#[tokio::test]
async fn end_to_end_demo_daemon_socket_and_rpc() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-dt-{short}"));
    let sock = dir.join("p.sock");
    let cfg = DaemonConfig {
        home_dir: dir.clone(),
        mode: ServeMode::Socket,
        socket_path: Some(sock.clone()),
        http_listen: None,
        api_token: None,
        webhook_secret: None,
        demo_mode: true,
    };

    let handle = tokio::spawn(async move {
        let _ = run_daemon(cfg).await;
    });

    // Wait briefly for socket creation
    for _ in 0..500 {
        if sock.exists() {
            break;
        }
        tokio::time::sleep(std::time::Duration::from_millis(3)).await;
    }
    assert!(sock.exists(), "socket should exist");

    let stream = tokio::net::UnixStream::connect(&sock).await.unwrap();
    let (r, mut w) = stream.into_split();
    let mut lines = BufReader::new(r).lines();

    // 1. status
    let req = RpcRequest::new("status", serde_json::json!({}));
    w.write_all(format!("{}\n", serde_json::to_string(&req).unwrap()).as_bytes())
        .await
        .unwrap();
    let line = lines.next_line().await.unwrap().unwrap();
    let resp: RpcResponse = serde_json::from_str(&line).unwrap();
    assert!(resp.error.is_none());
    let st = resp.result.unwrap();
    assert_eq!(st["demo_mode"], true);
    assert_eq!(st["account_count"], 3);

    // 2. otp.list
    let req2 = RpcRequest::new("otp.list", serde_json::json!({}));
    w.write_all(format!("{}\n", serde_json::to_string(&req2).unwrap()).as_bytes())
        .await
        .unwrap();
    let line2 = lines.next_line().await.unwrap().unwrap();
    let resp2: RpcResponse = serde_json::from_str(&line2).unwrap();
    let otps = resp2.result.unwrap();
    assert!(otps.as_array().unwrap().len() >= 3);

    // 3. shutdown
    let req3 = RpcRequest::new("shutdown", serde_json::json!({}));
    w.write_all(format!("{}\n", serde_json::to_string(&req3).unwrap()).as_bytes())
        .await
        .unwrap();
    let _ = lines.next_line().await;

    let _ = tokio::time::timeout(std::time::Duration::from_secs(3), handle).await;
    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn accounts_get_sanitizes_secret_and_upsert_preserves_vault_secret() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-edit-{short}"));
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

    let acct_cfg = serde_json::json!({
        "id": "gmail-main",
        "display_name": "Personal Gmail",
        "email": { "name": "Personal Gmail", "address": "me@gmail.com" },
        "color": "blue",
        "protocol": "imap_smtp",
        "enabled": true,
        "proxy": "socks5h://127.0.0.1:7890",
        "sync_on_start": true,
        "imap": { "host": "imap.gmail.com", "port": 993, "tls": true, "starttls": false, "username": "me@gmail.com", "use_xoauth2": false },
        "smtp": { "host": "smtp.gmail.com", "port": 465, "tls": true, "starttls": false, "username": "me@gmail.com", "use_xoauth2": false }
    });

    // 1. Create with secret
    let create_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "accounts.upsert",
            serde_json::json!({ "config": acct_cfg, "secret_plaintext": "super-secret-app-pw" }),
        ),
    )
    .await;
    assert!(create_resp.error.is_none());

    // 2. accounts.get returns full IMAP/SMTP + proxy, but never leaks secret
    let get_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "accounts.get",
            serde_json::json!({ "account_id": "gmail-main" }),
        ),
    )
    .await;
    assert!(get_resp.error.is_none());
    let fetched = get_resp.result.unwrap();
    assert_eq!(fetched["proxy"], "socks5h://127.0.0.1:7890");
    assert_eq!(fetched["imap"]["host"], "imap.gmail.com");
    assert!(
        fetched["secret"].is_null(),
        "accounts.get must strip secret"
    );

    // 3. Update only proxy & color without sending secret_plaintext
    let mut updated_cfg = fetched.clone();
    updated_cfg["proxy"] = serde_json::json!("http://127.0.0.1:8888");
    updated_cfg["color"] = serde_json::json!("teal");
    let update_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "accounts.upsert",
            serde_json::json!({ "config": updated_cfg, "secret_plaintext": serde_json::Value::Null }),
        ),
    )
    .await;
    assert!(update_resp.error.is_none());

    // 4. Stored config still retains its Vault secret AND has the new proxy
    let stored = state
        .store
        .get_account_config(plume_core::AccountId("gmail-main".to_string()))
        .await
        .unwrap();
    assert_eq!(stored.proxy.as_deref(), Some("http://127.0.0.1:8888"));
    let secret_src = stored
        .secret
        .expect("existing vault secret must be preserved");
    let resolved = state.vault.resolve(&secret_src).unwrap();
    assert_eq!(resolved.expose(), "super-secret-app-pw");

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn oauth_start_status_and_cancel_lifecycle() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-oauth-{short}"));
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

    let start_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "oauth.start",
            serde_json::json!({
                "provider": "microsoft",
                "client_id": "00000000-0000-0000-0000-000000000001",
                "account_id": "outlook-test",
                "email": "me@outlook.com",
                "redirect_port": 0
            }),
        ),
    )
    .await;
    assert!(start_resp.error.is_none());
    let started = start_resp.result.unwrap();
    let sid = started["session_id"].as_str().unwrap().to_string();
    let auth_url = started["authorize_url"].as_str().unwrap();
    assert!(auth_url.contains("login.microsoftonline.com"));
    assert!(auth_url.contains("login_hint=me%40outlook.com"));

    let st_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("oauth.status", serde_json::json!({ "session_id": sid })),
    )
    .await;
    assert_eq!(st_resp.result.unwrap()["status"], "pending");

    let cancel_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("oauth.cancel", serde_json::json!({ "session_id": sid })),
    )
    .await;
    assert!(cancel_resp.error.is_none());

    let st_after = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("oauth.status", serde_json::json!({ "session_id": sid })),
    )
    .await;
    assert_eq!(st_after.result.unwrap()["status"], "canceled");

    let _ = std::fs::remove_dir_all(&dir);
}

#[cfg(unix)]
#[tokio::test]
async fn run_daemon_recovers_from_stale_socket_and_backfills_in_background() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-stale-daemon-{short}"));
    std::fs::create_dir_all(&dir).unwrap();
    let sock = dir.join("p.sock");
    let db_path = dir.join("plume.db");

    // Create a real dead Unix socket file on disk (triggers ECONNREFUSED / errno 61 if left stale)
    {
        let _dead_listener = std::os::unix::net::UnixListener::bind(&sock).unwrap();
    }
    assert!(
        sock.exists(),
        "stale socket file should exist before daemon starts"
    );

    // Seed a DB without the one-time backfill marker
    {
        let store = Store::open_without_backfill(&db_path).unwrap();
        let acct: plume_core::AccountConfig = serde_json::from_value(serde_json::json!({
            "id": "acct1",
            "display_name": "Test",
            "email": { "name": "Me", "address": "me@example.com" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": false,
            "sync_on_start": false
        }))
        .unwrap();
        store.upsert_account(acct).await.unwrap();
        store
            .upsert_message(plume_store::UpsertMessageInput {
                id: plume_core::MessageId::new("acct1:INBOX:1"),
                account_id: plume_core::AccountId::new("acct1"),
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(1),
                message_id_header: Some("<p1@shop.example>".to_owned()),
                thread_id: "t1".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Flash Sale: 50% OFF today".to_owned(),
                from_name: Some("Deals".to_owned()),
                from_addr: "promo@shop.example".to_owned(),
                to: vec![plume_core::EmailAddress::new(
                    Some("Me".to_owned()),
                    "me@example.com",
                )],
                cc: vec![],
                date_ts: 1000,
                snippet: "Limited coupon! Unsubscribe anytime.".to_owned(),
                text_body: "Limited coupon! Unsubscribe anytime.".to_owned(),
                html_body: None,
                attachments: vec![],
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: true,
                list_unsubscribe_url: Some("https://shop.example/unsub".to_owned()),
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 256,
            })
            .await
            .unwrap();
    }

    let cfg = DaemonConfig {
        home_dir: dir.clone(),
        mode: ServeMode::Socket,
        socket_path: Some(sock.clone()),
        http_listen: None,
        api_token: None,
        webhook_secret: None,
        demo_mode: false,
    };
    let handle = tokio::spawn(async move {
        let _ = run_daemon(cfg).await;
    });

    // Connect once daemon replaces the stale socket with a live listener
    let mut connected_stream = None;
    for _ in 0..500 {
        if let Ok(stream) = tokio::net::UnixStream::connect(&sock).await {
            connected_stream = Some(stream);
            break;
        }
        tokio::time::sleep(std::time::Duration::from_millis(3)).await;
    }
    let stream =
        connected_stream.expect("daemon should recover from stale socket and accept connections");
    let (r, mut w) = stream.into_split();
    let mut lines = BufReader::new(r).lines();

    // Status RPC succeeds promptly
    let req = RpcRequest::new("status", serde_json::json!({}));
    w.write_all(format!("{}\n", serde_json::to_string(&req).unwrap()).as_bytes())
        .await
        .unwrap();
    let line = lines.next_line().await.unwrap().unwrap();
    let resp: RpcResponse = serde_json::from_str(&line).unwrap();
    assert!(resp.error.is_none());
    let st = resp.result.unwrap();
    assert_eq!(st["account_count"], 1);

    // Background startup maintenance completes and marks the DB so subsequent backfill_if_needed is a no-op
    let list_req = RpcRequest::new(
        "messages.list",
        serde_json::json!({
            "smart_folder": "unified_inbox",
            "limit": 10
        }),
    );
    w.write_all(format!("{}\n", serde_json::to_string(&list_req).unwrap()).as_bytes())
        .await
        .unwrap();
    let list_line = lines.next_line().await.unwrap().unwrap();
    let list_resp: RpcResponse = serde_json::from_str(&list_line).unwrap();
    let items = list_resp.result.unwrap();
    assert!(
        items
            .as_array()
            .unwrap()
            .iter()
            .any(|m| m["id"] == "acct1:INBOX:1" && m["category"] == "promotions"),
        "promo message should be listed with promotions category"
    );

    let shutdown_req = RpcRequest::new("shutdown", serde_json::json!({}));
    w.write_all(format!("{}\n", serde_json::to_string(&shutdown_req).unwrap()).as_bytes())
        .await
        .unwrap();
    let _ = lines.next_line().await;

    let _ = tokio::time::timeout(std::time::Duration::from_secs(3), handle).await;
    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn accounts_signature_round_trips_over_rpc_and_demo_seed_populates_signature() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-sig-rpc-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    demo::seed_demo_data(&store).await.unwrap();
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

    // Demo seed sets a realistic signature on at least one account
    let list_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("accounts.list", serde_json::json!({})),
    )
    .await;
    assert!(list_resp.error.is_none());
    let accounts = list_resp.result.unwrap();
    assert!(
        accounts.as_array().unwrap().iter().any(|a| a["signature"]
            .as_str()
            .is_some_and(|s| !s.trim().is_empty())),
        "demo accounts should include at least one non-empty signature"
    );

    // Upsert an account with signature and verify accounts.get + accounts.list round-trip
    let acct_cfg = serde_json::json!({
        "id": "sig-test",
        "display_name": "Sig Test",
        "email": { "name": "Tester", "address": "tester@example.com" },
        "color": "indigo",
        "protocol": "imap_smtp",
        "enabled": true,
        "sync_on_start": false,
        "signature": "Cheers,\nTester"
    });
    let up_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
    )
    .await;
    assert!(up_resp.error.is_none());

    let get_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "accounts.get",
            serde_json::json!({ "account_id": "sig-test" }),
        ),
    )
    .await;
    assert!(get_resp.error.is_none());
    assert_eq!(get_resp.result.unwrap()["signature"], "Cheers,\nTester");

    let list2 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("accounts.list", serde_json::json!({})),
    )
    .await;
    let found = list2
        .result
        .unwrap()
        .as_array()
        .unwrap()
        .iter()
        .find(|a| a["id"] == "sig-test")
        .cloned()
        .expect("sig-test present in accounts.list");
    assert_eq!(found["signature"], "Cheers,\nTester");

    let _ = std::fs::remove_dir_all(&dir);
}
