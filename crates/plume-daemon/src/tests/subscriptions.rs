use crate::*;
use plume_protocol::RpcRequest;

#[tokio::test]
async fn rfc8058_post_helper_sends_exact_payload_refuses_redirects_and_errors_on_non_2xx() {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let captured = Arc::new(Mutex::new(Vec::<String>::new()));
    let captured_srv = Arc::clone(&captured);

    tokio::spawn(async move {
        let responses = [
            "HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\nOK",
            "HTTP/1.1 302 Found\r\nLocation: http://127.0.0.1/redirected\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
            "HTTP/1.1 500 Internal Server Error\r\nContent-Length: 4\r\nConnection: close\r\n\r\nfail",
        ];
        for resp in responses {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 4096];
            let n = sock.read(&mut buf).await.unwrap();
            captured_srv
                .lock()
                .await
                .push(String::from_utf8_lossy(&buf[..n]).into_owned());
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
    });

    let client = reqwest::Client::builder()
        .redirect(reqwest::redirect::Policy::none())
        .timeout(std::time::Duration::from_secs(5))
        .build()
        .unwrap();
    let url = format!("http://{addr}/unsub?token=abc");

    // 1. 200 OK succeeds and sends exact RFC 8058 method, Content-Type, and body
    rpc::execute_rfc8058_post(&url, &client).await.unwrap();

    // 2. 302 redirect is refused (not followed) and treated as error
    let redirect_err = rpc::execute_rfc8058_post(&url, &client).await.unwrap_err();
    assert!(
        redirect_err.contains("302"),
        "expected 302 error, got: {redirect_err}"
    );

    // 3. 500 error returns clear non-2xx failure
    let server_err = rpc::execute_rfc8058_post(&url, &client).await.unwrap_err();
    assert!(
        server_err.contains("500"),
        "expected 500 error, got: {server_err}"
    );

    let reqs = captured.lock().await;
    assert_eq!(reqs.len(), 3, "redirect must not trigger a 4th request");
    let first_lower = reqs[0].to_ascii_lowercase();
    assert!(reqs[0].starts_with("POST /unsub?token=abc HTTP/1.1\r\n"));
    assert!(
        first_lower.contains("content-type: application/x-www-form-urlencoded"),
        "missing form content-type header: {}",
        reqs[0]
    );
    assert!(
        reqs[0].ends_with("\r\n\r\nList-Unsubscribe=One-Click"),
        "unexpected RFC 8058 body: {}",
        reqs[0]
    );
}

#[tokio::test]
async fn subscriptions_unsubscribe_blocks_ssrf_loopback_and_private_urls_without_posting() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-unsub-ssrf-{short}"));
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

    let acct_id = plume_core::AccountId::new("ssrf-acct");
    let acct_cfg = serde_json::json!({
        "id": "ssrf-acct",
        "display_name": "Work",
        "email": { "name": "Me", "address": "me@example.com" },
        "color": "blue",
        "protocol": "imap_smtp",
        "enabled": true,
        "sync_on_start": false
    });
    let _ = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
    )
    .await;

    for (uid, sender, bad_url) in [
        (1u32, "loopback@evil.test", "https://127.0.0.1/unsub"),
        (2u32, "private@evil.test", "https://10.0.0.5/unsub"),
        (3u32, "http@evil.test", "http://news.example.com/unsub"),
    ] {
        state
            .store
            .upsert_message(plume_store::UpsertMessageInput {
                id: plume_core::MessageId::new(format!("ssrf-acct:INBOX:{uid}")),
                account_id: acct_id.clone(),
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(uid),
                message_id_header: None,
                thread_id: format!("t-{uid}"),
                in_reply_to: None,
                references: Vec::new(),
                subject: "Newsletter".to_owned(),
                from_name: Some("Evil List".to_owned()),
                from_addr: sender.to_owned(),
                to: Vec::new(),
                cc: Vec::new(),
                date_ts: 1_735_300_000,
                snippet: "Click to unsub".to_owned(),
                text_body: "Click to unsub".to_owned(),
                html_body: None,
                attachments: Vec::new(),
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: true,
                list_unsubscribe_url: Some(bad_url.to_owned()),
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: true,
                authentication_results: None,
                reply_to: None,
                raw_size: 128,
            })
            .await
            .unwrap();

        let resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "subscriptions.unsubscribe",
                serde_json::json!({
                    "sender_addr": sender,
                    "message_id": format!("ssrf-acct:INBOX:{uid}"),
                    "archive_existing": false
                }),
            ),
        )
        .await;
        assert!(
            resp.error.is_some(),
            "expected SSRF guard error for {bad_url}, got ok: {:?}",
            resp.result
        );
        let pref = state
            .store
            .get_sender_preference(sender.to_owned())
            .await
            .unwrap();
        assert!(
            pref.is_none(),
            "sender {sender} must not be marked unsubscribed when SSRF check fails"
        );
    }

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn subscriptions_rpcs_list_unsubscribe_fallbacks_demo_one_click_and_archive_sender() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-sub-rpcs-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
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

    let acct_id = plume_core::AccountId::new("sub-acct");
    let acct_cfg = serde_json::json!({
        "id": "sub-acct",
        "display_name": "Personal",
        "email": { "name": "Me", "address": "me@example.com" },
        "color": "blue",
        "protocol": "imap_smtp",
        "enabled": true,
        "sync_on_start": false
    });
    let _ = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
    )
    .await;
    state
        .store
        .upsert_folders(
            acct_id.clone(),
            vec![
                plume_core::FolderInfo {
                    account_id: acct_id.clone(),
                    path: plume_core::FolderPath::new("INBOX"),
                    display_name: "INBOX".to_owned(),
                    special_use: plume_core::SpecialUse::Inbox,
                    unread_count: 5,
                    total_count: 5,
                },
                plume_core::FolderInfo {
                    account_id: acct_id.clone(),
                    path: plume_core::FolderPath::new("Archive"),
                    display_name: "Archive".to_owned(),
                    special_use: plume_core::SpecialUse::Archive,
                    unread_count: 0,
                    total_count: 0,
                },
            ],
        )
        .await
        .unwrap();

    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    let seed_rows = [
        (
            1u32,
            "oneclick@news.example",
            Some("https://news.example/unsub?id=1"),
            None,
            true,
        ),
        (
            2u32,
            "oneclick@news.example",
            Some("https://news.example/unsub?id=2"),
            None,
            true,
        ),
        (
            3u32,
            "weblink@digest.example",
            Some("https://digest.example/prefs"),
            None,
            false,
        ),
        (
            4u32,
            "mailtoonly@list.example",
            None,
            Some("mailto:leave@list.example?subject=unsubscribe"),
            false,
        ),
        (5u32, "noheader@promo.example", None, None, false),
    ];
    for (uid, sender, url, mailto, one_click) in seed_rows {
        state
            .store
            .upsert_message(plume_store::UpsertMessageInput {
                id: plume_core::MessageId::new(format!("sub-acct:INBOX:{uid}")),
                account_id: acct_id.clone(),
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(uid),
                message_id_header: None,
                thread_id: format!("t-{uid}"),
                in_reply_to: None,
                references: Vec::new(),
                subject: format!("Weekly Deal #{uid}"),
                from_name: Some("Sender".to_owned()),
                from_addr: sender.to_owned(),
                to: Vec::new(),
                cc: Vec::new(),
                date_ts: now - (uid as i64) * 60,
                snippet: "Limited time flash sale promo code SAVE20".to_owned(),
                text_body: "Limited time flash sale promo code SAVE20".to_owned(),
                html_body: None,
                attachments: Vec::new(),
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: true,
                list_unsubscribe_url: url.map(ToOwned::to_owned),
                list_unsubscribe_mailto: mailto.map(ToOwned::to_owned),
                list_unsubscribe_post: one_click,
                authentication_results: None,
                reply_to: None,
                raw_size: 128,
            })
            .await
            .unwrap();
    }

    // 1. subscriptions.list returns all 4 senders
    let list_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("subscriptions.list", serde_json::json!({})),
    )
    .await;
    assert!(list_resp.error.is_none());
    let list = list_resp.result.unwrap();
    assert_eq!(list.as_array().unwrap().len(), 4);

    // 2. Demo one-click unsubscribe + archive_existing emits MessageUpdated & CountsUpdated
    let mut rx = state.events_tx.subscribe();
    let r1 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "subscriptions.unsubscribe",
            serde_json::json!({
                "sender_addr": "oneclick@news.example",
                "message_id": "sub-acct:INBOX:1",
                "archive_existing": true
            }),
        ),
    )
    .await;
    assert!(r1.error.is_none(), "unexpected error: {:?}", r1.error);
    let v1 = r1.result.unwrap();
    assert_eq!(v1["status"], "unsubscribed_one_click");
    assert_eq!(v1["archived_count"], 2);
    assert_eq!(v1["target_url"], "https://news.example/unsub?id=1");
    assert!(v1["unsubscribed_at_ts"].as_i64().unwrap() > 0);

    let mut saw_msg_updated = 0usize;
    let mut saw_counts = false;
    while let Ok(ev) = rx.try_recv() {
        match ev {
            DaemonEvent::MessageUpdated { .. } => saw_msg_updated += 1,
            DaemonEvent::CountsUpdated { .. } => saw_counts = true,
            _ => {}
        }
    }
    assert_eq!(
        saw_msg_updated, 1,
        "expected single representative MessageUpdated for bulk archive"
    );
    assert!(saw_counts, "expected CountsUpdated event");

    // 3. open_url fallback (no message_id -> resolves via list_subscriptions)
    let r2 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "subscriptions.unsubscribe",
            serde_json::json!({
                "sender_addr": "weblink@digest.example",
                "archive_existing": false
            }),
        ),
    )
    .await;
    assert!(r2.error.is_none());
    let v2 = r2.result.unwrap();
    assert_eq!(v2["status"], "open_url");
    assert_eq!(v2["target_url"], "https://digest.example/prefs");
    assert_eq!(v2["archived_count"], 0);

    // 4. open_mailto fallback
    let r3 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "subscriptions.unsubscribe",
            serde_json::json!({
                "sender_addr": "mailtoonly@list.example",
                "message_id": "sub-acct:INBOX:4"
            }),
        ),
    )
    .await;
    assert!(r3.error.is_none());
    let v3 = r3.result.unwrap();
    assert_eq!(v3["status"], "open_mailto");
    assert_eq!(
        v3["target_mailto"],
        "mailto:leave@list.example?subject=unsubscribe"
    );

    // 5. muted_locally fallback
    let r4 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "subscriptions.unsubscribe",
            serde_json::json!({
                "sender_addr": "noheader@promo.example"
            }),
        ),
    )
    .await;
    assert!(r4.error.is_none());
    let v4 = r4.result.unwrap();
    assert_eq!(v4["status"], "muted_locally");
    let pref4 = state
        .store
        .get_sender_preference("noheader@promo.example".to_owned())
        .await
        .unwrap()
        .unwrap();
    assert!(pref4.unsubscribed_at_ts.is_some());
    assert_eq!(
        pref4.default_category,
        Some(plume_core::MailCategory::Promotions)
    );

    // 6. subscriptions.archive_sender archives remaining messages from weblink@digest.example
    let arch = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "subscriptions.archive_sender",
            serde_json::json!({ "sender_addr": "weblink@digest.example" }),
        ),
    )
    .await;
    assert!(arch.error.is_none());
    let arch_v = arch.result.unwrap();
    assert_eq!(arch_v["sender_addr"], "weblink@digest.example");
    assert_eq!(arch_v["archived_count"], 1);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn subscriptions_unsubscribe_and_sender_prefs_enforce_routing_sender_match_and_events() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-unsub-fixes-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    let vault = Vault::open_in_dir(&dir).unwrap();
    let (events_tx, mut events_rx) = broadcast::channel(64);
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

    let acct_id = plume_core::AccountId::new("sub-acct");
    let acct_cfg = serde_json::json!({
        "id": "sub-acct",
        "display_name": "Work",
        "email": { "name": "Me", "address": "me@example.com" },
        "color": "blue",
        "protocol": "imap_smtp",
        "enabled": true,
        "sync_on_start": false
    });
    let _ = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
    )
    .await;

    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    let mk = |uid: u32, from: &str, url: Option<&str>, one_click: bool| {
        plume_store::UpsertMessageInput {
            id: plume_core::MessageId::new(format!("sub-acct:INBOX:{uid}")),
            account_id: acct_id.clone(),
            folder_path: plume_core::FolderPath::new("INBOX"),
            uid: plume_core::MessageUid(uid),
            message_id_header: Some(format!("<msg-{uid}@example.com>")),
            thread_id: format!("t-{uid}"),
            in_reply_to: None,
            references: Vec::new(),
            subject: format!("Issue #{uid}"),
            from_name: Some("Sender".to_owned()),
            from_addr: from.to_owned(),
            to: Vec::new(),
            cc: Vec::new(),
            date_ts: now - i64::from(uid) * 10,
            snippet: "Newsletter body".to_owned(),
            text_body: "Newsletter body".to_owned(),
            html_body: None,
            attachments: Vec::new(),
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: true,
            list_unsubscribe_url: url.map(ToOwned::to_owned),
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: one_click,
            authentication_results: None,
            reply_to: None,
            raw_size: 128,
        }
    };

    // Sender A: has open_url (not one-click), 3 messages
    for uid in 1..=3 {
        state
            .store
            .upsert_message(mk(
                uid,
                "news@alpha.example",
                Some("https://alpha.example/unsub"),
                false,
            ))
            .await
            .unwrap();
    }
    // Sender B: has NO unsubscribe metadata -> muted_locally
    state
        .store
        .upsert_message(mk(10, "promo@beta.example", None, false))
        .await
        .unwrap();
    // Sender C: has one-click URL (used to test mismatched message_id)
    state
        .store
        .upsert_message(mk(
            20,
            "other@gamma.example",
            Some("https://gamma.example/one-click"),
            true,
        ))
        .await
        .unwrap();

    // Drain prior events
    while events_rx.try_recv().is_ok() {}

    // 1. Mismatched message_id (belongs to gamma.example) must NOT hijack alpha.example unsubscribe!
    // Also status == "open_url" must NOT set default_category = promotions,
    // and archive_existing with 3 messages must emit at most ONE MessageUpdated event.
    let resp_a = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "subscriptions.unsubscribe",
            serde_json::json!({
                "sender_addr": "news@alpha.example",
                "message_id": "sub-acct:INBOX:20",
                "archive_existing": true
            }),
        ),
    )
    .await;
    assert!(resp_a.error.is_none(), "err: {:?}", resp_a.error);
    let res_a = resp_a.result.unwrap();
    assert_eq!(res_a["status"], "open_url");
    assert_eq!(res_a["target_url"], "https://alpha.example/unsub");
    assert_eq!(res_a["archived_count"], 3);

    let pref_a = state
        .store
        .get_sender_preference("news@alpha.example".to_owned())
        .await
        .unwrap()
        .expect("pref_a must exist");
    assert!(pref_a.unsubscribed_at_ts.is_some());
    assert_eq!(
        pref_a.default_category, None,
        "open_url must NOT force default_category = promotions"
    );

    let mut msg_updated_count = 0usize;
    let mut counts_updated_count = 0usize;
    while let Ok(ev) = events_rx.try_recv() {
        match ev {
            plume_protocol::DaemonEvent::MessageUpdated { .. } => msg_updated_count += 1,
            plume_protocol::DaemonEvent::CountsUpdated { .. } => counts_updated_count += 1,
            _ => {}
        }
    }
    assert_eq!(
        msg_updated_count, 1,
        "bulk archive should emit at most ONE representative MessageUpdated"
    );
    assert!(counts_updated_count >= 1);

    // 2. Muted locally (no URL/mailto) SHOULD route future messages to promotions
    let resp_b = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "subscriptions.unsubscribe",
            serde_json::json!({
                "sender_addr": "promo@beta.example",
                "archive_existing": false
            }),
        ),
    )
    .await;
    assert!(resp_b.error.is_none());
    let res_b = resp_b.result.unwrap();
    assert_eq!(res_b["status"], "muted_locally");
    let pref_b = state
        .store
        .get_sender_preference("promo@beta.example".to_owned())
        .await
        .unwrap()
        .expect("pref_b must exist");
    assert_eq!(
        pref_b.default_category,
        Some(plume_core::MailCategory::Promotions)
    );

    // 3. sender_prefs.upsert and sender_prefs.delete must emit CountsUpdated
    while events_rx.try_recv().is_ok() {}
    let upsert_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.upsert",
            serde_json::json!({
                "preference": {
                    "sender_addr": "promo@beta.example",
                    "default_category": "primary",
                    "updated_at_ts": now
                }
            }),
        ),
    )
    .await;
    assert!(upsert_resp.error.is_none());
    let mut saw_counts_after_upsert = false;
    while let Ok(ev) = events_rx.try_recv() {
        if matches!(ev, plume_protocol::DaemonEvent::CountsUpdated { .. }) {
            saw_counts_after_upsert = true;
        }
    }
    assert!(
        saw_counts_after_upsert,
        "sender_prefs.upsert must emit CountsUpdated"
    );

    let del_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.delete",
            serde_json::json!({ "sender_addr": "promo@beta.example" }),
        ),
    )
    .await;
    assert!(del_resp.error.is_none());
    let mut saw_counts_after_delete = false;
    while let Ok(ev) = events_rx.try_recv() {
        if matches!(ev, plume_protocol::DaemonEvent::CountsUpdated { .. }) {
            saw_counts_after_delete = true;
        }
    }
    assert!(
        saw_counts_after_delete,
        "sender_prefs.delete must emit CountsUpdated"
    );

    let _ = std::fs::remove_dir_all(&dir);
}
