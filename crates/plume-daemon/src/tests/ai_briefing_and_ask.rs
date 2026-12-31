use crate::*;
use plume_protocol::RpcRequest;

#[tokio::test]
async fn ai_daily_briefing_demo_mode_returns_grounded_zh_and_en_sections() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-briefing-demo-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    let vault = Vault::open_in_dir(&dir).unwrap();
    demo::seed_demo_data(&store).await.unwrap();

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

    // 1. ZH demo briefing (default window_hours = 48)
    let zh_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.daily_briefing",
            serde_json::json!({ "locale": "zh-Hans" }),
        ),
    )
    .await;
    assert!(
        zh_resp.error.is_none(),
        "zh briefing failed: {:?}",
        zh_resp.error
    );
    let zh: plume_protocol::AiDailyBriefingResult =
        serde_json::from_value(zh_resp.result.unwrap()).unwrap();
    assert_eq!(zh.window_hours, 48);
    assert!(zh.analyzed_count > 0);
    assert!(!zh.headline.is_empty());
    assert!(
        zh.sections.iter().any(
            |s| s.kind == plume_protocol::BriefingSectionKind::UrgentReplies
                && s.items
                    .iter()
                    .any(|i| i.message_id.as_str() == "work:INBOX:201")
        ),
        "expected 林知遥 urgent reply in ZH briefing: {:?}",
        zh.sections
    );
    assert!(
        zh.sections.iter().any(|s| s.kind
            == plume_protocol::BriefingSectionKind::BillsAndDeliveries
            && s.items
                .iter()
                .any(|i| i.message_id.as_str() == "gmail:INBOX:110")),
        "expected Stripe receipt in ZH bills section: {:?}",
        zh.sections
    );
    assert!(
        zh.sections
            .iter()
            .any(|s| s.kind == plume_protocol::BriefingSectionKind::FollowUps),
        "expected follow_ups section in ZH briefing: {:?}",
        zh.sections
    );
    // Every item message_id must resolve in SQLite via messages.read
    for sec in &zh.sections {
        for item in &sec.items {
            let read_resp = rpc::dispatch_rpc(
                &state,
                RpcRequest::new(
                    "messages.read",
                    serde_json::json!({ "message_id": item.message_id.as_str() }),
                ),
            )
            .await;
            assert!(
                read_resp.error.is_none(),
                "briefing cited unreadable message {}: {:?}",
                item.message_id,
                read_resp.error
            );
        }
    }

    // 2. EN demo briefing with custom window_hours
    let en_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.daily_briefing",
            serde_json::json!({ "locale": "en", "window_hours": 72 }),
        ),
    )
    .await;
    assert!(
        en_resp.error.is_none(),
        "en briefing failed: {:?}",
        en_resp.error
    );
    let en: plume_protocol::AiDailyBriefingResult =
        serde_json::from_value(en_resp.result.unwrap()).unwrap();
    assert_eq!(en.window_hours, 72);
    assert!(en.analyzed_count > 0);
    assert!(!en.sections.is_empty());
    assert!(
        en.sections
            .iter()
            .any(|s| s.title.contains("Urgent") || s.title.contains("Bills"))
    );

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn ai_daily_briefing_real_mode_errors_when_unconfigured_and_caches_when_configured() {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-briefing-real-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    let vault = Vault::open_in_dir(&dir).unwrap();
    demo::seed_demo_data(&store).await.unwrap();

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

    // 1. Unconfigured AI in real mode -> ERR_INVALID_PARAMS with AI_NOT_CONFIGURED prefix
    let err_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("ai.daily_briefing", serde_json::json!({ "locale": "en" })),
    )
    .await;
    let err = err_resp.error.expect("expected AI_NOT_CONFIGURED error");
    assert_eq!(err.code, plume_protocol::ERR_INVALID_PARAMS);
    assert_eq!(
        err.message,
        "AI_NOT_CONFIGURED: AI Assistant is disabled. Enable and configure an AI provider in Settings -> AI."
    );

    // 2. Configure AI pointing at mock server; verify cache hit + force_refresh bypass
    let call_count = Arc::new(std::sync::atomic::AtomicUsize::new(0));
    let call_count_srv = call_count.clone();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move {
        let replies = [
            r#"{"choices":[{"message":{"content":"{\"headline\":\"First briefing\",\"sections\":[{\"kind\":\"urgent_replies\",\"title\":\"Urgent Replies\",\"items\":[{\"message_id\":\"work:INBOX:201\",\"summary\":\"Review HIG checklist\",\"urgency\":\"high\"},{\"message_id\":\"fake:INBOX:999\",\"summary\":\"Ghost\",\"urgency\":\"high\"}]}]}"}}]}"#,
            r#"{"choices":[{"message":{"content":"{\"headline\":\"Refreshed briefing\",\"sections\":[{\"kind\":\"urgent_replies\",\"title\":\"Urgent Replies\",\"items\":[{\"message_id\":\"work:INBOX:201\",\"summary\":\"Refreshed summary\",\"urgency\":\"high\"}]}]}"}}]}"#,
        ];
        for body in replies {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 32768];
            let _ = sock.read(&mut buf).await.unwrap();
            call_count_srv.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
    });

    let mut settings = state.store.get_settings().await.unwrap();
    settings.ai.enabled = true;
    settings.ai.base_url = format!("http://{addr}/v1");
    settings.ai.model = "gpt-4o-mini".to_owned();
    settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
    state.store.save_settings(settings).await.unwrap();

    // First call -> hits mock server
    let r1 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("ai.daily_briefing", serde_json::json!({ "locale": "en" })),
    )
    .await;
    assert!(r1.error.is_none(), "r1 failed: {:?}", r1.error);
    let b1: plume_protocol::AiDailyBriefingResult =
        serde_json::from_value(r1.result.unwrap()).unwrap();
    assert_eq!(b1.headline, "First briefing");
    assert_eq!(b1.sections[0].items.len(), 1);
    assert_eq!(
        b1.sections[0].items[0].message_id.as_str(),
        "work:INBOX:201"
    );
    assert_eq!(call_count.load(std::sync::atomic::Ordering::SeqCst), 1);

    // Second call without force_refresh -> served from ai_cache (server still at 1)
    let r2 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("ai.daily_briefing", serde_json::json!({ "locale": "en" })),
    )
    .await;
    assert!(r2.error.is_none());
    let b2: plume_protocol::AiDailyBriefingResult =
        serde_json::from_value(r2.result.unwrap()).unwrap();
    assert_eq!(b2.headline, "First briefing");
    assert_eq!(call_count.load(std::sync::atomic::Ordering::SeqCst), 1);

    // Third call with force_refresh: true -> bypasses cache (server at 2)
    let r3 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.daily_briefing",
            serde_json::json!({ "locale": "en", "force_refresh": true }),
        ),
    )
    .await;
    assert!(r3.error.is_none(), "r3 failed: {:?}", r3.error);
    let b3: plume_protocol::AiDailyBriefingResult =
        serde_json::from_value(r3.result.unwrap()).unwrap();
    assert_eq!(b3.headline, "Refreshed briefing");
    assert_eq!(call_count.load(std::sync::atomic::Ordering::SeqCst), 2);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn ai_ask_inbox_demo_mode_answers_zh_and_en_with_verified_citations() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-ask-demo-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    let vault = Vault::open_in_dir(&dir).unwrap();
    demo::seed_demo_data(&store).await.unwrap();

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

    // 1. Blank question returns ERR_INVALID_PARAMS
    let blank = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("ai.ask_inbox", serde_json::json!({ "question": "   " })),
    )
    .await;
    assert_eq!(
        blank.error.as_ref().map(|e| e.code),
        Some(plume_protocol::ERR_INVALID_PARAMS)
    );

    // 2. ZH question about 林知遥's attachments
    let zh_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.ask_inbox",
            serde_json::json!({
                "question": "林知遥发了什么附件？",
                "locale": "zh-Hans"
            }),
        ),
    )
    .await;
    assert!(
        zh_resp.error.is_none(),
        "zh ask_inbox failed: {:?}",
        zh_resp.error
    );
    let zh: plume_protocol::AiAskInboxResult =
        serde_json::from_value(zh_resp.result.unwrap()).unwrap();
    assert!(zh.retrieved_count > 0);
    assert!(
        zh.answer.contains("林知遥") && zh.answer.contains("Plume-HIG-Checklist.txt"),
        "expected grounded ZH answer mentioning 林知遥 & Plume-HIG-Checklist.txt, got: {}",
        zh.answer
    );
    assert!(
        zh.citations
            .iter()
            .any(|c| c.message_id.as_str() == "work:INBOX:201"),
        "expected citation work:INBOX:201, got: {:?}",
        zh.citations
    );
    for cite in &zh.citations {
        let read_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.read",
                serde_json::json!({ "message_id": cite.message_id.as_str() }),
            ),
        )
        .await;
        assert!(
            read_resp.error.is_none(),
            "citation unreadable: {:?}",
            read_resp.error
        );
    }

    // 3. EN question about bills/invoices scoped to gmail account
    let en_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.ask_inbox",
            serde_json::json!({
                "question": "What Stripe receipt or invoice arrived?",
                "account_id": "gmail",
                "locale": "en"
            }),
        ),
    )
    .await;
    assert!(
        en_resp.error.is_none(),
        "en ask_inbox failed: {:?}",
        en_resp.error
    );
    let en: plume_protocol::AiAskInboxResult =
        serde_json::from_value(en_resp.result.unwrap()).unwrap();
    assert!(en.retrieved_count > 0);
    assert!(
        en.answer.contains("Stripe") && en.answer.contains("Stripe-Receipt-2026-12.pdf"),
        "expected grounded EN answer mentioning Stripe & Stripe-Receipt-2026-12.pdf, got: {}",
        en.answer
    );
    assert!(
        en.citations
            .iter()
            .any(|c| c.message_id.as_str() == "gmail:INBOX:110")
    );
    assert!(
        en.citations
            .iter()
            .all(|c| c.message_id.as_str().starts_with("gmail:"))
    );

    // 4. Regression (Blocker 1): "林知遥发了什么附件？" MUST cite ONLY 林知遥's emails (201/200),
    // never Stripe (gmail:INBOX:110) or CloudOps Billing (work:INBOX:203).
    let lin_cited_ids: Vec<&str> = zh.citations.iter().map(|c| c.message_id.as_str()).collect();
    assert!(
        !lin_cited_ids.is_empty()
            && lin_cited_ids
                .iter()
                .all(|id| *id == "work:INBOX:201" || *id == "work:INBOX:200"),
        "expected ONLY 林知遥 emails (work:INBOX:201 / work:INBOX:200), got: {lin_cited_ids:?}"
    );
    assert!(
        !zh.answer.contains("Stripe") && !zh.answer.contains("CloudOps"),
        "entity query answer must not mention unrelated Stripe/CloudOps: {}",
        zh.answer
    );

    // 5. Regression (Blocker 2): "最近有哪些发票或账单？" MUST find BOTH Stripe receipt and CloudOps invoice
    let bills_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.ask_inbox",
            serde_json::json!({
                "question": "最近有哪些发票或账单？",
                "locale": "zh-Hans"
            }),
        ),
    )
    .await;
    assert!(
        bills_resp.error.is_none(),
        "zh bills ask_inbox failed: {:?}",
        bills_resp.error
    );
    let bills: plume_protocol::AiAskInboxResult =
        serde_json::from_value(bills_resp.result.unwrap()).unwrap();
    let bill_ids: Vec<&str> = bills
        .citations
        .iter()
        .map(|c| c.message_id.as_str())
        .collect();
    assert!(
        bill_ids.contains(&"gmail:INBOX:110") && bill_ids.contains(&"work:INBOX:203"),
        "expected BOTH Stripe (gmail:INBOX:110) and CloudOps (work:INBOX:203), got: {bill_ids:?}"
    );
    assert!(
        bills.answer.contains("Stripe-Receipt-2026-12.pdf")
            && bills.answer.contains("CloudOps-Q1-Invoice-2026.pdf"),
        "expected answer to reference both PDFs, got: {}",
        bills.answer
    );

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn ai_ask_inbox_real_mode_errors_when_unconfigured_and_calls_ai_when_configured() {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-ask-real-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    let vault = Vault::open_in_dir(&dir).unwrap();
    demo::seed_demo_data(&store).await.unwrap();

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

    // 1. Unconfigured AI in real mode -> AI_NOT_CONFIGURED
    let err_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.ask_inbox",
            serde_json::json!({ "question": "What did Stripe send?" }),
        ),
    )
    .await;
    let err = err_resp.error.expect("expected AI_NOT_CONFIGURED error");
    assert_eq!(err.code, plume_protocol::ERR_INVALID_PARAMS);
    assert_eq!(
        err.message,
        "AI_NOT_CONFIGURED: AI Assistant is disabled. Enable and configure an AI provider in Settings -> AI."
    );

    // 2. Configured AI calls mock HTTP server and strips hallucinated citations
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move {
        let body = r#"{"choices":[{"message":{"content":"{\"answer\":\"Stripe sent your December 2026 receipt for $49.00.\",\"cited_message_ids\":[\"gmail:INBOX:110\",\"ghost:INBOX:999\"]}"}}]}"#;
        let (mut sock, _) = listener.accept().await.unwrap();
        let mut buf = [0u8; 32768];
        let _ = sock.read(&mut buf).await.unwrap();
        let resp = format!(
            "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            body.len(),
            body
        );
        sock.write_all(resp.as_bytes()).await.unwrap();
    });

    let mut settings = state.store.get_settings().await.unwrap();
    settings.ai.enabled = true;
    settings.ai.base_url = format!("http://{addr}/v1");
    settings.ai.model = "gpt-4o-mini".to_owned();
    settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
    state.store.save_settings(settings).await.unwrap();

    let ok_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.ask_inbox",
            serde_json::json!({
                "question": "What did Stripe send?",
                "locale": "en"
            }),
        ),
    )
    .await;
    assert!(
        ok_resp.error.is_none(),
        "real ask_inbox failed: {:?}",
        ok_resp.error
    );
    let res: plume_protocol::AiAskInboxResult =
        serde_json::from_value(ok_resp.result.unwrap()).unwrap();
    assert!(res.answer.contains("$49.00"));
    assert_eq!(res.citations.len(), 1);
    assert_eq!(res.citations[0].message_id.as_str(), "gmail:INBOX:110");
    assert_eq!(res.citations[0].sender_name, "Stripe Billing");

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn ai_daily_briefing_cache_key_invalidates_on_star_or_category_change() {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-briefing-cache-fp-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    let vault = Vault::open_in_dir(&dir).unwrap();
    demo::seed_demo_data(&store).await.unwrap();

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

    let call_count = Arc::new(std::sync::atomic::AtomicUsize::new(0));
    let call_count_srv = call_count.clone();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move {
        let replies = [
            r#"{"choices":[{"message":{"content":"{\"headline\":\"Before star change\",\"sections\":[]}"}}]}"#,
            r#"{"choices":[{"message":{"content":"{\"headline\":\"After star change\",\"sections\":[]}"}}]}"#,
            r#"{"choices":[{"message":{"content":"{\"headline\":\"After category change\",\"sections\":[]}"}}]}"#,
        ];
        for body in replies {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 32768];
            let _ = sock.read(&mut buf).await.unwrap();
            call_count_srv.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
    });

    let mut settings = state.store.get_settings().await.unwrap();
    settings.ai.enabled = true;
    settings.ai.base_url = format!("http://{addr}/v1");
    settings.ai.model = "gpt-4o-mini".to_owned();
    settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
    state.store.save_settings(settings).await.unwrap();

    let r1 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("ai.daily_briefing", serde_json::json!({ "locale": "en" })),
    )
    .await;
    assert!(r1.error.is_none());
    assert_eq!(call_count.load(std::sync::atomic::Ordering::SeqCst), 1);

    // Toggle starred on work:INBOX:201 -> MUST invalidate cache key!
    state
        .store
        .set_message_flags(
            plume_core::MessageId::new("work:INBOX:201"),
            plume_core::MessageFlagsUpdate {
                starred: Some(false),
                ..Default::default()
            },
        )
        .await
        .unwrap();

    let r2 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("ai.daily_briefing", serde_json::json!({ "locale": "en" })),
    )
    .await;
    assert!(r2.error.is_none());
    let b2: plume_protocol::AiDailyBriefingResult =
        serde_json::from_value(r2.result.unwrap()).unwrap();
    assert_eq!(b2.headline, "After star change");
    assert_eq!(call_count.load(std::sync::atomic::Ordering::SeqCst), 2);

    // Change category on work:INBOX:201 -> MUST also invalidate cache key!
    state
        .store
        .set_message_category(
            plume_core::MessageId::new("work:INBOX:201"),
            plume_core::MailCategory::Updates,
            "manual".to_owned(),
            false,
            0,
        )
        .await
        .unwrap();

    let r3 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("ai.daily_briefing", serde_json::json!({ "locale": "en" })),
    )
    .await;
    assert!(r3.error.is_none());
    let b3: plume_protocol::AiDailyBriefingResult =
        serde_json::from_value(r3.result.unwrap()).unwrap();
    assert_eq!(b3.headline, "After category change");
    assert_eq!(call_count.load(std::sync::atomic::Ordering::SeqCst), 3);

    let _ = std::fs::remove_dir_all(&dir);
}
