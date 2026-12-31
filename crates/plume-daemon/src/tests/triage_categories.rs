use crate::*;
use plume_protocol::RpcRequest;

#[tokio::test]
async fn translation_cache_rpc_round_trips_and_handles_missing_keys() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-tr-cache-{short}"));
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

    let key = "acc1:INBOX:42|ai|zh-Hans";
    let miss = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("translation.cache_get", serde_json::json!({ "key": key })),
    )
    .await;
    assert!(miss.error.is_none());
    assert!(miss.result.unwrap()["content_json"].is_null());

    let payload = r#"{"messageId":"acc1:INBOX:42","engine":"ai","targetLanguage":"zh-Hans","translatedSubject":"测试主题","paragraphs":[],"translatedHtml":"<p>你好</p>"}"#;
    let set_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "translation.cache_set",
            serde_json::json!({ "key": key, "content_json": payload }),
        ),
    )
    .await;
    assert!(set_resp.error.is_none());
    assert_eq!(set_resp.result.unwrap()["ok"], true);

    let hit = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("translation.cache_get", serde_json::json!({ "key": key })),
    )
    .await;
    assert!(hit.error.is_none());
    assert_eq!(hit.result.unwrap()["content_json"], payload);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn demo_mode_triage_category_filtering_and_counts() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-triage-{short}"));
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
            demo_mode: true,
        },
        store,
        vault,
        uploads_dir,
        events_tx,
        shutdown_tx,
        sync_config_tx,
        active_account_syncs: Mutex::new(HashSet::new()),
        api_token: None,
        webhook_secret: None,
        started_at: Instant::now(),
        oauth_sessions: Mutex::new(HashMap::new()),
        active_ai_streams: Mutex::new(HashMap::new()),
        label_sync_locks: std::sync::Mutex::new(HashMap::new()),
        offline_queue_lock: Mutex::new(()),
        sync_health: std::sync::Mutex::new(HashMap::new()),
    });

    demo::seed_demo_data(&state.store).await.unwrap();

    // Status counts report non-zero promotions and newsletters in Unified Inbox
    let status = rpc::dispatch_rpc(&state, RpcRequest::new("status", serde_json::json!({})))
        .await
        .result
        .unwrap();
    let promo_count = status["smart_counts"]["inbox_promotions"].as_u64().unwrap();
    let news_count = status["smart_counts"]["inbox_newsletters"]
        .as_u64()
        .unwrap();
    assert!(
        promo_count >= 2,
        "expected >=2 demo promotions, got {promo_count}"
    );
    assert!(
        news_count >= 1,
        "expected >=1 demo newsletters, got {news_count}"
    );

    // Focused filter returns only primary + updates (including OTPs and CI)
    let focused = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.list",
            serde_json::json!({
                "smart_folder": "unified_inbox",
                "category_filter": "focused",
                "limit": 50
            }),
        ),
    )
    .await
    .result
    .unwrap();
    let focused_arr = focused.as_array().unwrap();
    assert!(focused_arr.iter().any(|m| m["category"] == "primary"));
    assert!(focused_arr.iter().any(|m| m["category"] == "updates"));
    assert!(
        focused_arr
            .iter()
            .all(|m| m["category"] == "primary" || m["category"] == "updates")
    );

    // Noise filter returns only promotions + newsletters
    let noise = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.list",
            serde_json::json!({
                "smart_folder": "unified_inbox",
                "category_filter": "noise",
                "limit": 50
            }),
        ),
    )
    .await
    .result
    .unwrap();
    let noise_arr = noise.as_array().unwrap();
    assert!(noise_arr.iter().any(|m| m["category"] == "promotions"));
    assert!(noise_arr.iter().any(|m| m["category"] == "newsletters"));
    assert!(
        noise_arr
            .iter()
            .all(|m| m["category"] == "promotions" || m["category"] == "newsletters")
    );

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn messages_set_category_rpc_updates_message_applies_to_sender_and_emits_events() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-triage-rpc-{short}"));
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

    let acct_id = plume_core::AccountId::new("triage-acct");
    let acct_cfg = serde_json::json!({
        "id": "triage-acct",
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

    for (uid, from_addr, subj) in [
        (1u32, "Deals@Brand.IO", "Campaign 1"),
        (2u32, "deals@brand.io", "Campaign 2"),
        (3u32, "DEALS@BRAND.IO", "Keep Manual"),
    ] {
        state
            .store
            .upsert_message(plume_store::UpsertMessageInput {
                id: plume_core::MessageId::new(format!("triage-acct:INBOX:{uid}")),
                account_id: acct_id.clone(),
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(uid),
                message_id_header: Some(format!("<tr-{uid}@brand.io>")),
                thread_id: format!("t-tr-{uid}"),
                in_reply_to: None,
                references: Vec::new(),
                subject: subj.to_owned(),
                from_name: Some("Brand".to_owned()),
                from_addr: from_addr.to_owned(),
                to: Vec::new(),
                cc: Vec::new(),
                date_ts: 1_735_276_800 + i64::from(uid),
                snippet: "Hello".to_owned(),
                text_body: "Hello".to_owned(),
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
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 128,
            })
            .await
            .unwrap();
    }

    let mut rx = state.events_tx.subscribe();

    // 1. Single-message override on msg 3 (apply_to_sender: false)
    let r3 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.set_category",
            serde_json::json!({
                "message_id": "triage-acct:INBOX:3",
                "category": "updates",
                "apply_to_sender": false
            }),
        ),
    )
    .await;
    assert!(r3.error.is_none(), "unexpected error: {:?}", r3.error);
    let s3 = r3.result.unwrap();
    assert_eq!(s3["category"], "updates");
    assert_eq!(s3["category_source"], "manual");

    let mut saw_msg_updated = false;
    let mut saw_counts = false;
    while let Ok(ev) = rx.try_recv() {
        match ev {
            DaemonEvent::MessageUpdated { message_id, .. }
                if message_id.0 == "triage-acct:INBOX:3" =>
            {
                saw_msg_updated = true;
            }
            DaemonEvent::CountsUpdated { .. } => saw_counts = true,
            _ => {}
        }
    }
    assert!(saw_msg_updated, "expected MessageUpdated event");
    assert!(saw_counts, "expected CountsUpdated event");

    // 2. apply_to_sender: true on msg 1 -> Promotions
    let r1 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.set_category",
            serde_json::json!({
                "message_id": "triage-acct:INBOX:1",
                "category": "promotions",
                "apply_to_sender": true
            }),
        ),
    )
    .await;
    assert!(r1.error.is_none(), "unexpected error: {:?}", r1.error);
    let s1 = r1.result.unwrap();
    assert_eq!(s1["category"], "promotions");
    assert_eq!(s1["category_source"], "manual");

    let mut saw_msg1_updated = false;
    let mut last_promo_count = None;
    while let Ok(ev) = rx.try_recv() {
        match ev {
            DaemonEvent::MessageUpdated { message_id, .. }
                if message_id.0 == "triage-acct:INBOX:1" =>
            {
                saw_msg1_updated = true;
            }
            DaemonEvent::CountsUpdated { smart_counts, .. } => {
                last_promo_count = Some(smart_counts.inbox_promotions);
            }
            _ => {}
        }
    }
    assert!(saw_msg1_updated, "expected MessageUpdated for msg 1");
    assert_eq!(last_promo_count, Some(2));

    // Sender preference persisted
    let pref = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "sender_prefs.get",
            serde_json::json!({ "sender_addr": "deals@brand.io" }),
        ),
    )
    .await
    .result
    .unwrap();
    assert_eq!(pref["preference"]["default_category"], "promotions");

    // Msg 2 retroactively updated to promotions / sender_pref; msg 3 preserved as updates / manual
    let m2 = state
        .store
        .get_message_summary(plume_core::MessageId::new("triage-acct:INBOX:2"))
        .await
        .unwrap();
    assert_eq!(m2.category, plume_core::MailCategory::Promotions);
    assert_eq!(m2.category_source, "sender_pref");

    let m3 = state
        .store
        .get_message_summary(plume_core::MessageId::new("triage-acct:INBOX:3"))
        .await
        .unwrap();
    assert_eq!(m3.category, plume_core::MailCategory::Updates);
    assert_eq!(m3.category_source, "manual");

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn ai_classify_message_rpc_enabled_demo_and_disabled_paths() {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move {
        let (mut sock, _) = listener.accept().await.unwrap();
        let mut buf = [0u8; 8192];
        let _ = sock.read(&mut buf).await.unwrap();
        let body = r#"{"choices":[{"message":{"content":"{\"category\":\"promotions\",\"reason\":\"Cold B2B sales pitch offering a discount.\"}"}}]}"#;
        let resp = format!(
            "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            body.len(),
            body
        );
        sock.write_all(resp.as_bytes()).await.unwrap();
    });

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-ai-cls-{short}"));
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

    let acct_id = plume_core::AccountId::new("ai-cls");
    let acct_cfg = serde_json::json!({
        "id": "ai-cls",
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
    state
        .store
        .upsert_message(plume_store::UpsertMessageInput {
            id: plume_core::MessageId::new("ai-cls:INBOX:1"),
            account_id: acct_id,
            folder_path: plume_core::FolderPath::new("INBOX"),
            uid: plume_core::MessageUid(1),
            message_id_header: None,
            thread_id: "t-cls-1".to_owned(),
            in_reply_to: None,
            references: Vec::new(),
            subject: "Quick question about your growth stack".to_owned(),
            from_name: Some("Jake".to_owned()),
            from_addr: "jake@outbound-sales.io".to_owned(),
            to: Vec::new(),
            cc: Vec::new(),
            date_ts: 1_735_276_800,
            snippet: "We can 3x your pipeline with 20% off.".to_owned(),
            text_body: "Hi, we can 3x your pipeline with 20% off our annual plan.".to_owned(),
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
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 128,
        })
        .await
        .unwrap();

    // 1. AI disabled + non-demo returns clear actionable error
    let disabled_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.classify_message",
            serde_json::json!({ "message_id": "ai-cls:INBOX:1" }),
        ),
    )
    .await;
    assert!(disabled_resp.error.is_some());
    let err_msg = disabled_resp.error.unwrap().message;
    assert!(
        err_msg.contains("disabled") || err_msg.contains("Settings"),
        "expected actionable disabled error, got: {err_msg}"
    );

    // 2. Enable AI pointing at mock HTTP server -> persists category_source = "ai" & emits events
    let mut settings = state.store.get_settings().await.unwrap();
    settings.ai.enabled = true;
    settings.ai.base_url = format!("http://{addr}/v1");
    settings.ai.model = "gpt-4o-mini".to_owned();
    settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
    state.store.save_settings(settings).await.unwrap();

    let mut rx = state.events_tx.subscribe();
    let ok_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.classify_message",
            serde_json::json!({
                "message_id": "ai-cls:INBOX:1",
                "output_language": "en"
            }),
        ),
    )
    .await;
    assert!(
        ok_resp.error.is_none(),
        "unexpected error: {:?}",
        ok_resp.error
    );
    let val = ok_resp.result.unwrap();
    assert_eq!(val["category"], "promotions");
    assert_eq!(val["reason"], "Cold B2B sales pitch offering a discount.");
    assert_eq!(val["message"]["category"], "promotions");
    assert_eq!(val["message"]["category_source"], "ai");

    let mut saw_updated = false;
    let mut saw_counts = false;
    while let Ok(ev) = rx.try_recv() {
        match ev {
            DaemonEvent::MessageUpdated { message_id, .. } if message_id.0 == "ai-cls:INBOX:1" => {
                saw_updated = true;
            }
            DaemonEvent::CountsUpdated { .. } => saw_counts = true,
            _ => {}
        }
    }
    assert!(
        saw_updated,
        "expected MessageUpdated event after AI classify"
    );
    assert!(saw_counts, "expected CountsUpdated event after AI classify");

    // 3. Demo mode (AI disabled) provides realistic bilingual classification & reason
    let demo_dir = PathBuf::from(format!("/tmp/plume-ai-cls-demo-{short}"));
    let demo_uploads = demo_dir.join("uploads");
    std::fs::create_dir_all(&demo_uploads).unwrap();
    let demo_store = Store::open_in_memory().unwrap();
    let demo_vault = Vault::open_in_dir(&demo_dir).unwrap();
    demo::seed_demo_data(&demo_store).await.unwrap();
    let (demo_events_tx, _) = broadcast::channel(64);
    let (demo_sd_tx, _) = watch::channel(false);
    let (demo_sc_tx, _) = watch::channel(0u64);
    let demo_state = Arc::new(DaemonState {
        config: DaemonConfig {
            home_dir: demo_dir.clone(),
            mode: ServeMode::Socket,
            socket_path: None,
            http_listen: None,
            api_token: None,
            webhook_secret: None,
            demo_mode: true,
        },
        store: demo_store,
        vault: demo_vault,
        uploads_dir: demo_uploads,
        events_tx: demo_events_tx,
        shutdown_tx: demo_sd_tx,
        sync_config_tx: demo_sc_tx,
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

    let promo_msgs = demo_state
        .store
        .list_messages(plume_store::ListMessagesQuery {
            smart_folder: Some(plume_core::SmartFolder::UnifiedInbox),
            account_id: None,
            folder: None,
            unread_only: false,
            sender: None,
            category_filter: Some("promotions".to_owned()),
            label_id: None,
            limit: 5,
            offset: 0,
        })
        .await
        .unwrap();
    let promo_id = promo_msgs[0].id.0.clone();

    let demo_zh = rpc::dispatch_rpc(
        &demo_state,
        RpcRequest::new(
            "ai.classify_message",
            serde_json::json!({
                "message_id": promo_id,
                "output_language": "zh-CN"
            }),
        ),
    )
    .await;
    assert!(
        demo_zh.error.is_none(),
        "unexpected error: {:?}",
        demo_zh.error
    );
    let zh_val = demo_zh.result.unwrap();
    assert_eq!(zh_val["category"], "promotions");
    assert_eq!(zh_val["message"]["category_source"], "ai");
    let zh_reason = zh_val["reason"].as_str().unwrap();
    assert!(
        zh_reason
            .chars()
            .any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
        "expected Chinese demo reason, got: {zh_reason}"
    );

    let demo_en = rpc::dispatch_rpc(
        &demo_state,
        RpcRequest::new(
            "ai.classify_message",
            serde_json::json!({
                "message_id": promo_id,
                "output_language": "en"
            }),
        ),
    )
    .await;
    assert!(demo_en.error.is_none());
    let en_val = demo_en.result.unwrap();
    assert_eq!(en_val["category"], "promotions");
    let en_reason = en_val["reason"].as_str().unwrap();
    assert!(!en_reason.is_empty());
    assert!(
        !en_reason
            .chars()
            .any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
        "expected English demo reason, got: {en_reason}"
    );

    let _ = std::fs::remove_dir_all(&dir);
    let _ = std::fs::remove_dir_all(&demo_dir);
}

#[tokio::test]
async fn ai_classify_message_falls_back_to_snippet_when_text_body_is_empty() {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let captured_req = Arc::new(Mutex::new(String::new()));
    let captured_req_bg = Arc::clone(&captured_req);
    tokio::spawn(async move {
        let (mut sock, _) = listener.accept().await.unwrap();
        let mut buf = [0u8; 16384];
        let n = sock.read(&mut buf).await.unwrap();
        *captured_req_bg.lock().await = String::from_utf8_lossy(&buf[..n]).to_string();
        let body = r#"{"choices":[{"message":{"content":"{\"category\":\"promotions\",\"reason\":\"HTML promo snippet.\"}"}}]}"#;
        let resp = format!(
            "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            body.len(),
            body
        );
        sock.write_all(resp.as_bytes()).await.unwrap();
    });

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-ai-html-{short}"));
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

    let acct_id = plume_core::AccountId::new("html-only");
    let acct_cfg = serde_json::json!({
        "id": "html-only",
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

    let html_snippet =
        "Limited-time flash sale! Shop now with promo code SAVE40. Unsubscribe anytime.";
    state
        .store
        .upsert_message(plume_store::UpsertMessageInput {
            id: plume_core::MessageId::new("html-only:INBOX:1"),
            account_id: acct_id,
            folder_path: plume_core::FolderPath::new("INBOX"),
            uid: plume_core::MessageUid(1),
            message_id_header: None,
            thread_id: "t-html-1".to_owned(),
            in_reply_to: None,
            references: Vec::new(),
            subject: "Hello from Brand".to_owned(),
            from_name: Some("Brand Team".to_owned()),
            from_addr: "hello@brand.example".to_owned(),
            to: Vec::new(),
            cc: Vec::new(),
            date_ts: 1_735_276_800,
            snippet: html_snippet.to_owned(),
            text_body: "   \n  ".to_owned(),
            html_body: Some("<p>Image-heavy HTML email</p>".to_owned()),
            attachments: Vec::new(),
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 128,
        })
        .await
        .unwrap();

    // 1. Demo path (AI disabled): must classify using snippet fallback -> promotions
    let demo_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.classify_message",
            serde_json::json!({
                "message_id": "html-only:INBOX:1",
                "output_language": "en"
            }),
        ),
    )
    .await;
    assert!(
        demo_resp.error.is_none(),
        "unexpected error: {:?}",
        demo_resp.error
    );
    assert_eq!(demo_resp.result.unwrap()["category"], "promotions");

    // 2. Enabled AI path: must pass snippet fallback in the prompt body to AiClient
    let mut settings = state.store.get_settings().await.unwrap();
    settings.ai.enabled = true;
    settings.ai.base_url = format!("http://{addr}/v1");
    settings.ai.model = "gpt-4o-mini".to_owned();
    settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
    state.store.save_settings(settings).await.unwrap();

    let ai_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.classify_message",
            serde_json::json!({
                "message_id": "html-only:INBOX:1",
                "output_language": "en"
            }),
        ),
    )
    .await;
    assert!(
        ai_resp.error.is_none(),
        "unexpected error: {:?}",
        ai_resp.error
    );
    let req_text = captured_req.lock().await.clone();
    assert!(
        req_text.contains("SAVE40"),
        "expected AI request body to include snippet fallback, got: {req_text}"
    );

    let _ = std::fs::remove_dir_all(&dir);
}
