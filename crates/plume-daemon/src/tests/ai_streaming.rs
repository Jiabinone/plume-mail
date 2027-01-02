use crate::*;
use plume_protocol::RpcRequest;

#[tokio::test]
async fn ai_summarize_stream_emits_ordered_deltas_caches_result_and_hits_cache_immediately() {
    use std::sync::atomic::{AtomicUsize, Ordering};
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    let request_count = Arc::new(AtomicUsize::new(0));
    let req_count_srv = request_count.clone();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move {
        loop {
            let Ok((mut sock, _)) = listener.accept().await else {
                break;
            };
            req_count_srv.fetch_add(1, Ordering::SeqCst);
            let mut buf = [0u8; 8192];
            let _ = sock.read(&mut buf).await;
            let header =
                "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n";
            let _ = sock.write_all(header.as_bytes()).await;
            let chunks = [
                "data: {\"choices\":[{\"delta\":{\"content\":\"Q4 budget approved.\"}}]}\n\n",
                "data: {\"choices\":[{\"delta\":{\"content\":\"\\n- Hire two engineers\"}}]}\n\n",
                "data: {\"choices\":[{\"delta\":{\"content\":\"\\n- Launch beta in May\"}}]}\n\n",
                "data: [DONE]\n\n",
            ];
            for chunk in chunks {
                let _ = sock.write_all(chunk.as_bytes()).await;
                let _ = sock.flush().await;
                tokio::time::sleep(std::time::Duration::from_millis(2)).await;
            }
        }
    });

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-ai-sum-stream-{short}"));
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

    let mut settings = state.store.get_settings().await.unwrap();
    settings.ai.enabled = true;
    settings.ai.base_url = format!("http://{addr}/v1");
    settings.ai.model = "gpt-4o-mini".to_owned();
    settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
    state.store.save_settings(settings).await.unwrap();

    let acct_id = plume_core::AccountId::new("ai-stream");
    let acct_cfg = serde_json::json!({
        "id": "ai-stream",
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
            id: plume_core::MessageId::new("ai-stream:INBOX:1"),
            account_id: acct_id,
            folder_path: plume_core::FolderPath::new("INBOX"),
            uid: plume_core::MessageUid(1),
            message_id_header: None,
            thread_id: "t-1".to_owned(),
            in_reply_to: None,
            references: Vec::new(),
            subject: "Q4 Budget".to_owned(),
            from_name: Some("Alice".to_owned()),
            from_addr: "alice@example.com".to_owned(),
            to: Vec::new(),
            cc: Vec::new(),
            date_ts: 1_735_276_800,
            snippet: "Q4 budget is approved.".to_owned(),
            text_body: "Q4 budget is approved. Please hire two engineers and launch beta in May."
                .to_owned(),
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

    let mut rx = state.events_tx.subscribe();
    let resp1 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.summarize_stream",
            serde_json::json!({
                "message_id": "ai-stream:INBOX:1",
                "output_language": "en",
                "stream_id": "sum-1"
            }),
        ),
    )
    .await;
    assert!(resp1.error.is_none(), "unexpected error: {:?}", resp1.error);
    let r1 = resp1.result.unwrap();
    assert_eq!(r1["stream_id"], "sum-1");
    assert!(r1["cached"].is_null());

    let mut deltas = Vec::new();
    let mut completed_result = None;
    let deadline = tokio::time::Instant::now() + std::time::Duration::from_secs(5);
    while tokio::time::Instant::now() < deadline {
        let ev = tokio::time::timeout(std::time::Duration::from_secs(2), rx.recv())
            .await
            .unwrap()
            .unwrap();
        match ev {
            DaemonEvent::AiStreamDelta {
                stream_id,
                message_id,
                kind,
                delta,
            } if stream_id == "sum-1" => {
                assert_eq!(message_id.0, "ai-stream:INBOX:1");
                assert_eq!(kind, "summarize");
                deltas.push(delta);
            }
            DaemonEvent::AiStreamCompleted {
                stream_id,
                message_id,
                kind,
                result,
            } if stream_id == "sum-1" => {
                assert_eq!(message_id.0, "ai-stream:INBOX:1");
                assert_eq!(kind, "summarize");
                completed_result = Some(result);
                break;
            }
            DaemonEvent::AiStreamError {
                stream_id, error, ..
            } if stream_id == "sum-1" => {
                panic!("unexpected stream error: {error}");
            }
            _ => {}
        }
    }

    assert_eq!(
        deltas,
        vec![
            "Q4 budget approved.".to_owned(),
            "\n- Hire two engineers".to_owned(),
            "\n- Launch beta in May".to_owned(),
        ]
    );
    let completed = completed_result.expect("expected AiStreamCompleted event");
    assert_eq!(completed["tldr"], "Q4 budget approved.");
    assert_eq!(
        completed["bullet_points"],
        serde_json::json!(["Hire two engineers", "Launch beta in May"])
    );
    assert_eq!(request_count.load(Ordering::SeqCst), 1);

    // Second call must hit SQLite ai_cache immediately without hitting upstream server again
    let resp2 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.summarize_stream",
            serde_json::json!({
                "message_id": "ai-stream:INBOX:1",
                "output_language": "en"
            }),
        ),
    )
    .await;
    assert!(resp2.error.is_none());
    let r2 = resp2.result.unwrap();
    assert_eq!(r2["cached"]["tldr"], "Q4 budget approved.");
    assert_eq!(
        r2["cached"]["bullet_points"],
        serde_json::json!(["Hire two engineers", "Launch beta in May"])
    );
    assert_eq!(request_count.load(Ordering::SeqCst), 1);

    // Non-streaming ai.summarize must share the exact same cache key
    let resp3 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.summarize",
            serde_json::json!({
                "message_id": "ai-stream:INBOX:1",
                "output_language": "en"
            }),
        ),
    )
    .await;
    assert!(resp3.error.is_none());
    assert_eq!(resp3.result.unwrap()["tldr"], "Q4 budget approved.");
    assert_eq!(request_count.load(Ordering::SeqCst), 1);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn ai_draft_reply_stream_and_cancel_stream_abort_inflight_task() {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move {
        if let Ok((mut sock, _)) = listener.accept().await {
            let mut buf = [0u8; 8192];
            let _ = sock.read(&mut buf).await;
            let header =
                "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n";
            let _ = sock.write_all(header.as_bytes()).await;
            let first = "data: {\"choices\":[{\"delta\":{\"content\":\"Hi Alice, \"}}]}\n\n";
            let _ = sock.write_all(first.as_bytes()).await;
            let _ = sock.flush().await;
            // Stall indefinitely so cancel_stream must abort the in-flight request
            tokio::time::sleep(std::time::Duration::from_secs(30)).await;
        }
    });

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-ai-cancel-stream-{short}"));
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

    let mut settings = state.store.get_settings().await.unwrap();
    settings.ai.enabled = true;
    settings.ai.base_url = format!("http://{addr}/v1");
    settings.ai.model = "gpt-4o-mini".to_owned();
    settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
    state.store.save_settings(settings).await.unwrap();

    let acct_id = plume_core::AccountId::new("ai-cancel");
    let acct_cfg = serde_json::json!({
        "id": "ai-cancel",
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
            id: plume_core::MessageId::new("ai-cancel:INBOX:1"),
            account_id: acct_id,
            folder_path: plume_core::FolderPath::new("INBOX"),
            uid: plume_core::MessageUid(1),
            message_id_header: None,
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

    let mut rx = state.events_tx.subscribe();
    let start = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.draft_reply_stream",
            serde_json::json!({
                "message_id": "ai-cancel:INBOX:1",
                "instruction": "Accept warmly",
                "output_language": "en",
                "stream_id": "draft-cancel-1"
            }),
        ),
    )
    .await;
    assert!(start.error.is_none(), "unexpected error: {:?}", start.error);
    let start_val = start.result.unwrap();
    assert_eq!(start_val["stream_id"], "draft-cancel-1");
    assert_eq!(start_val["subject"], "Re: Thursday Review");

    // Wait for first delta so we know the stream is actively running
    loop {
        let ev = tokio::time::timeout(std::time::Duration::from_secs(2), rx.recv())
            .await
            .unwrap()
            .unwrap();
        if let DaemonEvent::AiStreamDelta {
            stream_id,
            kind,
            delta,
            ..
        } = ev
            && stream_id == "draft-cancel-1"
        {
            assert_eq!(kind, "draft_reply");
            assert_eq!(delta, "Hi Alice, ");
            break;
        }
    }

    // Cancel in-flight stream
    let cancel_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.cancel_stream",
            serde_json::json!({ "stream_id": "draft-cancel-1" }),
        ),
    )
    .await;
    assert!(cancel_resp.error.is_none());
    assert_eq!(cancel_resp.result.unwrap()["canceled"], true);

    // Must promptly emit AiStreamError { canceled: true }
    loop {
        let ev = tokio::time::timeout(std::time::Duration::from_secs(2), rx.recv())
            .await
            .unwrap()
            .unwrap();
        if let DaemonEvent::AiStreamError {
            stream_id,
            message_id,
            kind,
            error,
            canceled,
        } = ev
            && stream_id == "draft-cancel-1"
        {
            assert_eq!(message_id.0, "ai-cancel:INBOX:1");
            assert_eq!(kind, "draft_reply");
            assert_eq!(error, "Canceled");
            assert!(canceled);
            break;
        }
    }

    // Second cancel returns canceled: false
    let cancel_again = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.cancel_stream",
            serde_json::json!({ "stream_id": "draft-cancel-1" }),
        ),
    )
    .await;
    assert!(cancel_again.error.is_none());
    assert_eq!(cancel_again.result.unwrap()["canceled"], false);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn demo_mode_ai_streaming_emits_deltas_and_respects_custom_instruction() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-ai-demo-stream-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    let vault = Vault::open_in_dir(&dir).unwrap();
    demo::seed_demo_data(&store).await.unwrap();
    let (events_tx, _) = broadcast::channel(128);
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

    let msgs = state
        .store
        .list_messages(plume_store::ListMessagesQuery {
            smart_folder: None,
            account_id: None,
            folder: None,
            unread_only: false,
            sender: None,
            category_filter: None,
            label_id: None,
            limit: 1,
            offset: 0,
        })
        .await
        .unwrap();
    let msg_id = msgs[0].id.0.clone();

    let mut rx = state.events_tx.subscribe();
    let draft_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.draft_reply_stream",
            serde_json::json!({
                "message_id": msg_id,
                "instruction": "Propose Friday at 10am",
                "output_language": "en",
                "stream_id": "demo-draft-1"
            }),
        ),
    )
    .await;
    assert!(draft_resp.error.is_none());
    let mut streamed = String::new();
    let mut reasoning_streamed = String::new();
    let mut delta_count = 0usize;
    let mut completed_body = None;
    while let Ok(Ok(ev)) = tokio::time::timeout(std::time::Duration::from_secs(5), rx.recv()).await
    {
        match ev {
            DaemonEvent::AiStreamDelta {
                stream_id,
                kind,
                delta,
                ..
            } if stream_id == "demo-draft-1" => {
                if kind.contains("reasoning") {
                    reasoning_streamed.push_str(&delta);
                } else {
                    delta_count += 1;
                    streamed.push_str(&delta);
                }
            }
            DaemonEvent::AiStreamCompleted {
                stream_id, result, ..
            } if stream_id == "demo-draft-1" => {
                completed_body = result["body"].as_str().map(ToOwned::to_owned);
                break;
            }
            _ => {}
        }
    }
    assert!(delta_count >= 2, "expected multiple streamed chunks");
    assert!(!reasoning_streamed.is_empty(), "expected demo reasoning deltas");
    let body = completed_body.expect("expected demo draft completion");
    assert_eq!(streamed, body);
    assert!(body.contains("Propose Friday at 10am"));

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn ai_stream_duplicate_stream_id_cancels_prior_run_and_preserves_new_run() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-ai-dup-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    let vault = Vault::open_in_dir(&dir).unwrap();
    demo::seed_demo_data(&store).await.unwrap();
    let (events_tx, _) = broadcast::channel(128);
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

    let msgs = state
        .store
        .list_messages(plume_store::ListMessagesQuery {
            smart_folder: None,
            account_id: None,
            folder: None,
            unread_only: false,
            sender: None,
            category_filter: None,
            label_id: None,
            limit: 1,
            offset: 0,
        })
        .await
        .unwrap();
    let msg_id = msgs[0].id.0.clone();

    let mut rx = state.events_tx.subscribe();
    let first = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.draft_reply_stream",
            serde_json::json!({
                "message_id": msg_id,
                "instruction": "First stale instruction",
                "output_language": "en",
                "stream_id": "shared-sid"
            }),
        ),
    )
    .await;
    assert!(first.error.is_none());

    // Immediately replace with a second stream reusing the same stream_id
    let second = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.draft_reply_stream",
            serde_json::json!({
                "message_id": msg_id,
                "instruction": "Second winning instruction",
                "output_language": "en",
                "stream_id": "shared-sid"
            }),
        ),
    )
    .await;
    assert!(second.error.is_none());

    let mut completed_body = None;
    while let Ok(Ok(ev)) = tokio::time::timeout(std::time::Duration::from_secs(5), rx.recv()).await
    {
        if let DaemonEvent::AiStreamCompleted {
            stream_id, result, ..
        } = ev
            && stream_id == "shared-sid"
        {
            completed_body = result["body"].as_str().map(ToOwned::to_owned);
            break;
        }
    }
    let body = completed_body.expect("expected second stream to complete cleanly");
    assert!(body.contains("Second winning instruction"));
    assert!(!body.contains("First stale instruction"));

    let _ = std::fs::remove_dir_all(&dir);
}
