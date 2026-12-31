use crate::*;
use plume_protocol::RpcRequest;

#[tokio::test]
async fn ai_draft_reply_rpc_passes_distinct_instructions_without_stale_cache() {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    let captured = Arc::new(tokio::sync::Mutex::new(Vec::<String>::new()));
    let captured_srv = captured.clone();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move {
        let responses = [
            r#"{"choices":[{"message":{"content":"Confirmed — see you Thursday!"}}]}"#,
            r#"{"choices":[{"message":{"content":"Could we reschedule to Friday afternoon?"}}]}"#,
        ];
        for body in responses {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 8192];
            let n = sock.read(&mut buf).await.unwrap();
            captured_srv
                .lock()
                .await
                .push(String::from_utf8_lossy(&buf[..n]).into_owned());
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
    });

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-ai-draft-{short}"));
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

    // Configure AI settings pointing at mock server
    let mut settings = state.store.get_settings().await.unwrap();
    settings.ai.enabled = true;
    settings.ai.base_url = format!("http://{addr}/v1");
    settings.ai.model = "gpt-4o-mini".to_owned();
    settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
    state.store.save_settings(settings).await.unwrap();

    // Insert account & message
    let acct_id = plume_core::AccountId::new("ai-test");
    let acct_cfg = serde_json::json!({
        "id": "ai-test",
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
            id: plume_core::MessageId::new("ai-test:INBOX:1"),
            account_id: acct_id,
            folder_path: plume_core::FolderPath::new("INBOX"),
            uid: plume_core::MessageUid(1),
            message_id_header: Some("<m1@example.com>".to_owned()),
            thread_id: "t-1".to_owned(),
            in_reply_to: None,
            references: Vec::new(),
            subject: "Thursday Review".to_owned(),
            from_name: Some("Alice".to_owned()),
            from_addr: "alice@example.com".to_owned(),
            to: Vec::new(),
            cc: Vec::new(),
            date_ts: 1_735_276_800,
            snippet: "Can we meet Thursday?".to_owned(),
            text_body: "Can we meet Thursday at 2pm?".to_owned(),
            html_body: None,
            attachments: Vec::new(),
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: true,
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

    let r1 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.draft_reply",
            serde_json::json!({
                "message_id": "ai-test:INBOX:1",
                "instruction": "Politely confirm receipt",
                "output_language": "en"
            }),
        ),
    )
    .await;
    assert!(r1.error.is_none());
    let v1 = r1.result.unwrap();
    assert_eq!(v1["subject"], "Re: Thursday Review");
    assert_eq!(v1["body"], "Confirmed — see you Thursday!");

    // Second call with a DIFFERENT instruction must NOT return a stale cached draft
    let r2 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.draft_reply",
            serde_json::json!({
                "message_id": "ai-test:INBOX:1",
                "instruction": "Politely ask to reschedule to Friday",
                "output_language": "en"
            }),
        ),
    )
    .await;
    assert!(r2.error.is_none());
    let v2 = r2.result.unwrap();
    assert_eq!(v2["body"], "Could we reschedule to Friday afternoon?");

    let reqs = captured.lock().await;
    assert_eq!(reqs.len(), 2);
    assert!(reqs[0].contains("Politely confirm receipt"));
    assert!(reqs[1].contains("Politely ask to reschedule to Friday"));

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn ai_polish_text_stream_rpc_streams_cancels_and_validates_bounds() {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();

    tokio::spawn(async move {
        // Connection 1: complete SSE polish stream with SUBJECT + --- + body
        {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 8192];
            let _ = sock.read(&mut buf).await.unwrap();
            let header =
                "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n";
            sock.write_all(header.as_bytes()).await.unwrap();
            let events = [
                "event: response.output_text.delta\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"SUBJECT: Confirmed Tuesday 10:00 AM\\n---\\n\"}\n\n",
                "event: response.output_text.delta\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"Hi Alex, Tuesday at 10:00 AM works well.\"}\n\n",
                "event: response.completed\ndata: {\"type\":\"response.completed\"}\n\n",
            ];
            for ev in events {
                sock.write_all(ev.as_bytes()).await.unwrap();
                sock.flush().await.unwrap();
                tokio::time::sleep(std::time::Duration::from_millis(2)).await;
            }
        }
        // Connection 2: slow SSE stream to test mid-flight cancellation
        {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 8192];
            let _ = sock.read(&mut buf).await.unwrap();
            let header =
                "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n";
            sock.write_all(header.as_bytes()).await.unwrap();
            let first = "event: response.output_text.delta\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"First chunk \"}\n\n";
            sock.write_all(first.as_bytes()).await.unwrap();
            sock.flush().await.unwrap();
            tokio::time::sleep(std::time::Duration::from_secs(5)).await;
        }
    });

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-polish-rpc-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    let vault = Vault::open_in_dir(&dir).unwrap();
    let mut settings = store.get_settings().await.unwrap();
    settings.ai.enabled = false;
    store.save_settings(settings.clone()).await.unwrap();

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

    // 1. Empty body + include_subject=false -> ERR_INVALID_PARAMS
    let empty_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.polish_text_stream",
            serde_json::json!({
                "subject": "Ignored",
                "body": "   ",
                "style": "concise",
                "include_subject": false
            }),
        ),
    )
    .await;
    assert!(empty_resp.error.is_some());

    // 2. Disabled AI in non-demo mode -> clear disabled error
    let disabled_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.polish_text_stream",
            serde_json::json!({
                "subject": "Sync",
                "body": "Let's meet Tuesday",
                "style": "clarity",
                "include_subject": false
            }),
        ),
    )
    .await;
    let disabled_err = disabled_resp.error.unwrap();
    assert!(disabled_err.message.contains("AI Assistant is disabled"));

    // 3. Enable AI pointing at local mock Responses SSE server -> complete stream
    settings.ai.enabled = true;
    settings.ai.api_protocol = plume_core::OpenAiProtocol::Responses;
    settings.ai.base_url = format!("http://{addr}/v1");
    settings.ai.model = "gpt-5.3-codex".to_owned();
    state.store.save_settings(settings).await.unwrap();

    let mut rx = state.events_tx.subscribe();
    let start = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.polish_text_stream",
            serde_json::json!({
                "subject": "tue sync",
                "body": "tue 10am ok",
                "style": "professional",
                "include_subject": true,
                "stream_id": "polish-ok-1"
            }),
        ),
    )
    .await;
    assert!(start.error.is_none(), "unexpected error: {:?}", start.error);
    assert_eq!(start.result.unwrap()["stream_id"], "polish-ok-1");

    let mut delta_count = 0;
    let res = loop {
        let ev = tokio::time::timeout(std::time::Duration::from_secs(2), rx.recv())
            .await
            .unwrap()
            .unwrap();
        match ev {
            DaemonEvent::AiStreamDelta {
                stream_id, kind, ..
            } if stream_id == "polish-ok-1" => {
                assert_eq!(kind, "polish_text");
                delta_count += 1;
            }
            DaemonEvent::AiStreamCompleted {
                stream_id,
                kind,
                result,
                ..
            } if stream_id == "polish-ok-1" => {
                assert_eq!(kind, "polish_text");
                break result;
            }
            _ => {}
        }
    };
    assert!(delta_count >= 2);
    assert_eq!(res["subject"], "Confirmed Tuesday 10:00 AM");
    assert_eq!(res["body"], "Hi Alex, Tuesday at 10:00 AM works well.");

    // 4. Mid-flight cancel via ai.cancel_stream aborts polish stream cleanly
    let start_cancel = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.polish_text_stream",
            serde_json::json!({
                "subject": "",
                "body": "Cancel me mid stream",
                "style": "polite",
                "include_subject": false,
                "stream_id": "polish-cancel-1"
            }),
        ),
    )
    .await;
    assert!(start_cancel.error.is_none());

    loop {
        let ev = tokio::time::timeout(std::time::Duration::from_secs(2), rx.recv())
            .await
            .unwrap()
            .unwrap();
        if let DaemonEvent::AiStreamDelta {
            stream_id, delta, ..
        } = ev
            && stream_id == "polish-cancel-1"
        {
            assert_eq!(delta, "First chunk ");
            break;
        }
    }

    let cancel = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.cancel_stream",
            serde_json::json!({ "stream_id": "polish-cancel-1" }),
        ),
    )
    .await;
    assert_eq!(cancel.result.unwrap()["canceled"], true);

    loop {
        let ev = tokio::time::timeout(std::time::Duration::from_secs(2), rx.recv())
            .await
            .unwrap()
            .unwrap();
        if let DaemonEvent::AiStreamError {
            stream_id,
            kind,
            canceled,
            ..
        } = ev
            && stream_id == "polish-cancel-1"
        {
            assert_eq!(kind, "polish_text");
            assert!(canceled);
            break;
        }
    }

    // 5. Demo mode without AI enabled streams and completes cleanly
    let demo_dir = dir.join("demo");
    let demo_uploads = demo_dir.join("uploads");
    std::fs::create_dir_all(&demo_uploads).unwrap();
    let demo_store = Store::open_in_memory().unwrap();
    let demo_vault = Vault::open_in_dir(&demo_dir).unwrap();
    let (demo_events_tx, _) = broadcast::channel(64);
    let (demo_shutdown_tx, _) = watch::channel(false);
    let (demo_sync_tx, _) = watch::channel(0u64);
    let demo_state = Arc::new(DaemonState {
        config: DaemonConfig {
            home_dir: demo_dir,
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
        shutdown_tx: demo_shutdown_tx,
        sync_config_tx: demo_sync_tx,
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
    let mut demo_rx = demo_state.events_tx.subscribe();
    let demo_start = rpc::dispatch_rpc(
        &demo_state,
        RpcRequest::new(
            "ai.polish_text_stream",
            serde_json::json!({
                "subject": "关于下周产品发布会议的时间确认",
                "body": "周二上午 10:00 开会",
                "style": "concise",
                "include_subject": true,
                "stream_id": "polish-demo-1"
            }),
        ),
    )
    .await;
    assert!(demo_start.error.is_none());
    let demo_val = loop {
        let ev = tokio::time::timeout(std::time::Duration::from_secs(3), demo_rx.recv())
            .await
            .unwrap()
            .unwrap();
        if let DaemonEvent::AiStreamCompleted {
            stream_id,
            kind,
            result,
            ..
        } = ev
            && stream_id == "polish-demo-1"
        {
            assert_eq!(kind, "polish_text");
            break result;
        }
    };
    assert!(!demo_val["subject"].as_str().unwrap().is_empty());
    assert!(!demo_val["body"].as_str().unwrap().is_empty());

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn ai_digest_subscriptions_handles_empty_disabled_enabled_and_demo_modes() {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let captured = Arc::new(Mutex::new(String::new()));
    let captured_srv = Arc::clone(&captured);
    tokio::spawn(async move {
        let (mut sock, _) = listener.accept().await.unwrap();
        let mut buf = [0u8; 16384];
        let n = sock.read(&mut buf).await.unwrap();
        *captured_srv.lock().await = String::from_utf8_lossy(&buf[..n]).into_owned();
        let body = r#"{"choices":[{"message":{"content":"{\"headline\":\"Top 2 Unread Subscriptions\",\"items\":[{\"message_id\":\"dig-acct:INBOX:1\",\"sender_name\":\"TLDR Tech\",\"subject\":\"Rust 1.90\",\"takeaway\":\"Faster incremental builds and async polish.\"},{\"message_id\":\"dig-acct:INBOX:2\",\"sender_name\":\"Cloud Shop\",\"subject\":\"Spring Sale\",\"takeaway\":\"Up to 30% off compute instances this week.\"}]}"}}]}"#;
        let resp = format!(
            "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            body.len(),
            body
        );
        sock.write_all(resp.as_bytes()).await.unwrap();
    });

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-ai-digest-{short}"));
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

    // 1. Empty store returns clean empty digest
    let empty_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("ai.digest_subscriptions", serde_json::json!({})),
    )
    .await;
    assert!(
        empty_resp.error.is_none(),
        "unexpected error: {:?}",
        empty_resp.error
    );
    let empty_v = empty_resp.result.unwrap();
    assert_eq!(empty_v["items"].as_array().unwrap().len(), 0);
    assert!(empty_v["generated_at_ts"].as_i64().unwrap() > 0);

    // Seed account + 1 unread newsletter + 1 unread promotion
    let acct_id = plume_core::AccountId::new("dig-acct");
    let acct_cfg = serde_json::json!({
        "id": "dig-acct",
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
    state
        .store
        .upsert_message(plume_store::UpsertMessageInput {
            id: plume_core::MessageId::new("dig-acct:INBOX:1"),
            account_id: acct_id.clone(),
            folder_path: plume_core::FolderPath::new("INBOX"),
            uid: plume_core::MessageUid(1),
            message_id_header: None,
            thread_id: "t-dig-1".to_owned(),
            in_reply_to: None,
            references: Vec::new(),
            subject: "Rust 1.90".to_owned(),
            from_name: Some("TLDR Tech".to_owned()),
            from_addr: "newsletter@tldr.tech".to_owned(),
            to: Vec::new(),
            cc: Vec::new(),
            date_ts: now - 60,
            snippet: "Weekly digest: Rust 1.90 brings faster builds.".to_owned(),
            text_body: "Weekly digest: Rust 1.90 brings faster builds.".to_owned(),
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
            list_unsubscribe_url: Some("https://tldr.tech/unsub".to_owned()),
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: true,
            authentication_results: None,
            reply_to: None,
            raw_size: 128,
        })
        .await
        .unwrap();
    state
        .store
        .upsert_message(plume_store::UpsertMessageInput {
            id: plume_core::MessageId::new("dig-acct:INBOX:2"),
            account_id: acct_id,
            folder_path: plume_core::FolderPath::new("INBOX"),
            uid: plume_core::MessageUid(2),
            message_id_header: None,
            thread_id: "t-dig-2".to_owned(),
            in_reply_to: None,
            references: Vec::new(),
            subject: "Spring Sale".to_owned(),
            from_name: Some("Cloud Shop".to_owned()),
            from_addr: "deals@cloudshop.example".to_owned(),
            to: Vec::new(),
            cc: Vec::new(),
            date_ts: now - 120,
            snippet: "Flash sale promo code SPRING30 for 30% off.".to_owned(),
            text_body: "Flash sale promo code SPRING30 for 30% off.".to_owned(),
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
            list_unsubscribe_url: Some("https://cloudshop.example/unsub".to_owned()),
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 128,
        })
        .await
        .unwrap();

    // 2. Disabled & non-demo returns ERR_INVALID_PARAMS
    let disabled_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("ai.digest_subscriptions", serde_json::json!({})),
    )
    .await;
    let err = disabled_resp
        .error
        .expect("expected error when AI disabled");
    assert_eq!(err.code, plume_protocol::ERR_INVALID_PARAMS);

    // 3. Enabled AI calls mock endpoint and returns structured digest
    let mut settings = state.store.get_settings().await.unwrap();
    settings.ai.enabled = true;
    settings.ai.base_url = format!("http://{addr}/v1");
    settings.ai.model = "gpt-4o-mini".to_owned();
    settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
    state.store.save_settings(settings).await.unwrap();

    let ai_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.digest_subscriptions",
            serde_json::json!({ "output_language": "en" }),
        ),
    )
    .await;
    assert!(
        ai_resp.error.is_none(),
        "unexpected error: {:?}",
        ai_resp.error
    );
    let ai_v = ai_resp.result.unwrap();
    assert_eq!(ai_v["headline"], "Top 2 Unread Subscriptions");
    let ai_items = ai_v["items"].as_array().unwrap();
    assert_eq!(ai_items.len(), 2);
    assert_eq!(ai_items[0]["message_id"], "dig-acct:INBOX:1");
    assert_eq!(ai_items[1]["message_id"], "dig-acct:INBOX:2");
    assert!(captured.lock().await.contains("dig-acct:INBOX:1"));

    // 4. Demo mode returns bilingual (ZH & EN) digest referencing real demo message IDs
    let demo_dir = PathBuf::from(format!("/tmp/plume-ai-digest-demo-{short}"));
    let demo_uploads = demo_dir.join("uploads");
    std::fs::create_dir_all(&demo_uploads).unwrap();
    let demo_store = Store::open_in_memory().unwrap();
    demo::seed_demo_data(&demo_store).await.unwrap();
    let demo_vault = Vault::open_in_dir(&demo_dir).unwrap();
    let (d_events_tx, _) = broadcast::channel(32);
    let (d_shutdown_tx, _) = watch::channel(false);
    let (d_sync_tx, _) = watch::channel(0u64);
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
        events_tx: d_events_tx,
        shutdown_tx: d_shutdown_tx,
        sync_config_tx: d_sync_tx,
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

    let demo_zh = rpc::dispatch_rpc(
        &demo_state,
        RpcRequest::new(
            "ai.digest_subscriptions",
            serde_json::json!({ "output_language": "zh-CN" }),
        ),
    )
    .await;
    assert!(
        demo_zh.error.is_none(),
        "unexpected error: {:?}",
        demo_zh.error
    );
    let zh_v = demo_zh.result.unwrap();
    let zh_headline = zh_v["headline"].as_str().unwrap();
    assert!(
        zh_headline
            .chars()
            .any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
        "expected Chinese demo headline, got: {zh_headline}"
    );
    let zh_items = zh_v["items"].as_array().unwrap();
    assert!(
        !zh_items.is_empty(),
        "demo mode should have unread subscription items"
    );
    // Verify first message_id really exists in demo store
    let first_id = plume_core::MessageId::new(zh_items[0]["message_id"].as_str().unwrap());
    assert!(demo_state.store.get_message_summary(first_id).await.is_ok());

    let demo_en = rpc::dispatch_rpc(
        &demo_state,
        RpcRequest::new(
            "ai.digest_subscriptions",
            serde_json::json!({ "output_language": "en" }),
        ),
    )
    .await;
    assert!(demo_en.error.is_none());
    let en_v = demo_en.result.unwrap();
    let en_headline = en_v["headline"].as_str().unwrap();
    assert!(
        !en_headline.is_empty()
            && !en_headline
                .chars()
                .any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
        "expected English demo headline, got: {en_headline}"
    );

    let _ = std::fs::remove_dir_all(&dir);
    let _ = std::fs::remove_dir_all(&demo_dir);
}
