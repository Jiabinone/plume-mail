use crate::*;
use plume_protocol::RpcRequest;

#[tokio::test]
async fn attachments_upload_and_delete_rpc_sanitizes_and_enforces_limits() {
    use base64::{Engine as _, engine::general_purpose::STANDARD as B64};

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-att-rpc-{short}"));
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
        uploads_dir: uploads_dir.clone(),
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

    // 1. Valid upload with traversal/control chars in filename gets sanitized
    let payload = b"hello attachment bytes";
    let up_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.upload",
            serde_json::json!({
                "filename": "../../evil\\dir/report\r\n.pdf",
                "content_type": "application/pdf",
                "data_base64": B64.encode(payload),
            }),
        ),
    )
    .await;
    assert!(
        up_resp.error.is_none(),
        "expected ok, got {:?}",
        up_resp.error
    );
    let up = up_resp.result.unwrap();
    let upload_id = up["upload_id"].as_str().unwrap().to_owned();
    assert_eq!(up["filename"], "report.pdf");
    assert_eq!(up["content_type"], "application/pdf");
    assert_eq!(up["size_bytes"], payload.len() as u64);
    let stored_path = uploads_dir.join(&upload_id);
    assert!(stored_path.exists());
    assert_eq!(std::fs::read(&stored_path).unwrap(), payload);

    // 2. Oversized (>25 MB) upload is rejected
    let big = vec![b'a'; 25 * 1024 * 1024 + 1];
    let big_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.upload",
            serde_json::json!({
                "filename": "huge.bin",
                "content_type": "application/octet-stream",
                "data_base64": B64.encode(&big),
            }),
        ),
    )
    .await;
    assert!(big_resp.error.is_some());
    assert_eq!(
        big_resp.error.unwrap().code,
        plume_protocol::ERR_INVALID_PARAMS
    );

    // 3. Invalid base64 is rejected
    let bad_b64 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.upload",
            serde_json::json!({
                "filename": "bad.txt",
                "content_type": "text/plain",
                "data_base64": "%%%not-base64%%%",
            }),
        ),
    )
    .await;
    assert!(bad_b64.error.is_some());
    assert_eq!(
        bad_b64.error.unwrap().code,
        plume_protocol::ERR_INVALID_PARAMS
    );

    // 4. Path traversal in attachments.delete is rejected and never touches outside file
    let outside = dir.join("outside.txt");
    std::fs::write(&outside, b"keep me").unwrap();
    let trav_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.delete",
            serde_json::json!({ "upload_id": "../outside.txt" }),
        ),
    )
    .await;
    assert!(trav_resp.error.is_some());
    assert_eq!(
        trav_resp.error.unwrap().code,
        plume_protocol::ERR_INVALID_PARAMS
    );
    assert!(outside.exists());

    // 5. Valid attachments.delete removes the uploaded file
    let del_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.delete",
            serde_json::json!({ "upload_id": upload_id }),
        ),
    )
    .await;
    assert!(del_resp.error.is_none());
    assert_eq!(del_resp.result.unwrap()["deleted"], true);
    assert!(!stored_path.exists());

    // 6. Deleting again is idempotent (deleted: false)
    let del_again = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.delete",
            serde_json::json!({ "upload_id": upload_id }),
        ),
    )
    .await;
    assert!(del_again.error.is_none());
    assert_eq!(del_again.result.unwrap()["deleted"], false);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn send_enqueue_hardens_attachments_and_sent_copy_preserves_metadata() {
    use base64::{Engine as _, engine::general_purpose::STANDARD as B64};

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-send-att-{short}"));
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
        uploads_dir: uploads_dir.clone(),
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

    let outside_secret = dir.join("secret.txt");
    std::fs::write(&outside_secret, b"do not exfiltrate").unwrap();
    #[cfg(unix)]
    {
        let link_path = uploads_dir.join("symlink-escape");
        std::os::unix::fs::symlink(&outside_secret, &link_path).unwrap();
    }

    // 1. Rejects path traversal upload_id
    let trav = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "send.enqueue",
            serde_json::json!({
                "account_id": "work",
                "idempotency_key": "k-trav",
                "to": [{ "address": "bob@example.com" }],
                "subject": "Attack",
                "text_body": "Hi",
                "attachments": [{
                    "upload_id": "../secret.txt",
                    "filename": "secret.txt",
                    "content_type": "text/plain",
                    "path": outside_secret.display().to_string()
                }]
            }),
        ),
    )
    .await;
    assert_eq!(
        trav.error.expect("traversal must be rejected").code,
        plume_protocol::ERR_INVALID_PARAMS
    );

    // 2. Rejects symlink escape inside uploads_dir
    #[cfg(unix)]
    {
        let sym = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "send.enqueue",
                serde_json::json!({
                    "account_id": "work",
                    "idempotency_key": "k-sym",
                    "to": [{ "address": "bob@example.com" }],
                    "subject": "Attack",
                    "text_body": "Hi",
                    "attachments": [{
                        "upload_id": "symlink-escape",
                        "filename": "secret.txt",
                        "content_type": "text/plain",
                        "path": outside_secret.display().to_string()
                    }]
                }),
            ),
        )
        .await;
        assert_eq!(
            sym.error.expect("symlink escape must be rejected").code,
            plume_protocol::ERR_INVALID_PARAMS
        );
    }

    // 3. Rejects missing upload_id
    let missing = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "send.enqueue",
            serde_json::json!({
                "account_id": "work",
                "idempotency_key": "k-missing",
                "to": [{ "address": "bob@example.com" }],
                "subject": "Missing",
                "text_body": "Hi",
                "attachments": [{
                    "upload_id": "does-not-exist-1234",
                    "filename": "missing.pdf",
                    "content_type": "application/pdf",
                    "path": "/etc/passwd"
                }]
            }),
        ),
    )
    .await;
    assert_eq!(
        missing.error.expect("missing upload must be rejected").code,
        plume_protocol::ERR_INVALID_PARAMS
    );

    // 4. Rejects combined attachments exceeding 25 MB
    let half_plus = vec![b'x'; 13 * 1024 * 1024];
    let b64_half = B64.encode(&half_plus);
    let u1 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.upload",
            serde_json::json!({
                "filename": "part1.bin",
                "content_type": "application/octet-stream",
                "data_base64": b64_half
            }),
        ),
    )
    .await
    .result
    .unwrap();
    let u2 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.upload",
            serde_json::json!({
                "filename": "part2.bin",
                "content_type": "application/octet-stream",
                "data_base64": b64_half
            }),
        ),
    )
    .await
    .result
    .unwrap();
    let oversized = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "send.enqueue",
            serde_json::json!({
                "account_id": "work",
                "idempotency_key": "k-oversized",
                "to": [{ "address": "bob@example.com" }],
                "subject": "Too Big",
                "text_body": "Hi",
                "attachments": [
                    { "upload_id": u1["upload_id"], "filename": "part1.bin", "content_type": "application/octet-stream", "path": "" },
                    { "upload_id": u2["upload_id"], "filename": "part2.bin", "content_type": "application/octet-stream", "path": "" }
                ]
            }),
        ),
    )
    .await;
    assert_eq!(
        oversized
            .error
            .expect("combined > 25 MB must be rejected")
            .code,
        plume_protocol::ERR_INVALID_PARAMS
    );

    // 5. Valid upload with forged client path gets authoritatively rewritten and preserved in Sent copy
    let payload = vec![b'P'; 128];
    let valid_up = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.upload",
            serde_json::json!({
                "filename": "proposal.pdf",
                "content_type": "application/pdf",
                "data_base64": B64.encode(&payload)
            }),
        ),
    )
    .await
    .result
    .unwrap();
    let valid_id = valid_up["upload_id"].as_str().unwrap().to_owned();
    let stored_file = uploads_dir.join(&valid_id);
    assert!(stored_file.exists());

    let enq = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "send.enqueue",
            serde_json::json!({
                "account_id": "work",
                "idempotency_key": "k-valid-att",
                "to": [{ "address": "bob@example.com" }],
                "bcc": [{ "address": "audit@example.com" }],
                "subject": "Proposal Attached",
                "text_body": "Please find attached.",
                "undo_window_secs": 0,
                "attachments": [{
                    "upload_id": valid_id,
                    "filename": "../../evil/proposal\r\n.pdf",
                    "content_type": "application/pdf",
                    "path": outside_secret.display().to_string()
                }]
            }),
        ),
    )
    .await;
    assert!(enq.error.is_none(), "expected ok, got {:?}", enq.error);

    // Process outbox in demo mode -> records Sent copy with AttachmentMeta and cleans up temp upload
    scheduler::process_outbox_tick(&state).await;

    assert!(
        outside_secret.exists(),
        "forged path outside uploads_dir must never be read or deleted"
    );
    assert!(
        !stored_file.exists(),
        "uploaded temp file inside uploads_dir should be cleaned up after send"
    );

    let sent_list = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.list",
            serde_json::json!({ "smart_folder": "sent", "account_id": "work" }),
        ),
    )
    .await
    .result
    .unwrap();
    let sent_msg = sent_list
        .as_array()
        .unwrap()
        .iter()
        .find(|m| m["subject"] == "Proposal Attached")
        .cloned()
        .expect("sent copy must exist");
    assert_eq!(sent_msg["has_attachments"], true);

    let detail = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.read",
            serde_json::json!({ "message_id": sent_msg["id"] }),
        ),
    )
    .await
    .result
    .unwrap();
    let atts = detail["attachments"].as_array().unwrap();
    assert_eq!(atts.len(), 1);
    assert_eq!(atts[0]["filename"], "proposal.pdf");
    assert_eq!(atts[0]["content_type"], "application/pdf");
    assert_eq!(atts[0]["size_bytes"], 128);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn http_upload_attachment_sanitizes_filename_and_enforces_25mb_limit() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-http-att-{short}"));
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
            mode: ServeMode::Http,
            socket_path: None,
            http_listen: None,
            api_token: None,
            webhook_secret: None,
            demo_mode: true,
        },
        store,
        vault,
        uploads_dir: uploads_dir.clone(),
        events_tx,
        shutdown_tx: shutdown_tx.clone(),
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

    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let router = server::build_http_router(Arc::clone(&state));
    let srv = tokio::spawn(async move {
        let mut rx = state.shutdown_tx.subscribe();
        let _ = axum::serve(listener, router)
            .with_graceful_shutdown(async move {
                let _ = rx.changed().await;
            })
            .await;
    });

    let client = reqwest::Client::new();
    let ok_resp = client
        .post(format!(
            "http://{addr}/api/attachments/upload?filename=..%2F..%2Fsecret%2Fnotes%0D%0A.txt&content_type=text%2Fplain"
        ))
        .body(b"http attachment body".to_vec())
        .send()
        .await
        .unwrap();
    assert_eq!(ok_resp.status(), reqwest::StatusCode::OK);
    let body: serde_json::Value = ok_resp.json().await.unwrap();
    assert_eq!(body["filename"], "notes.txt");
    assert_eq!(body["content_type"], "text/plain");
    assert_eq!(body["size_bytes"], 20);
    let upload_id = body["upload_id"].as_str().unwrap();
    assert!(uploads_dir.join(upload_id).exists());

    let too_big = client
        .post(format!(
            "http://{addr}/api/attachments/upload?filename=huge.bin"
        ))
        .body(vec![b'z'; 25 * 1024 * 1024 + 1])
        .send()
        .await
        .unwrap();
    assert_eq!(too_big.status(), reqwest::StatusCode::PAYLOAD_TOO_LARGE);

    let _ = shutdown_tx.send(true);
    let _ = tokio::time::timeout(std::time::Duration::from_secs(3), srv).await;
    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn http_upload_attachment_accepts_3mb_payload() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-http-3mb-{short}"));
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
            mode: ServeMode::Http,
            socket_path: None,
            http_listen: None,
            api_token: None,
            webhook_secret: None,
            demo_mode: true,
        },
        store,
        vault,
        uploads_dir: uploads_dir.clone(),
        events_tx,
        shutdown_tx: shutdown_tx.clone(),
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

    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let router = server::build_http_router(Arc::clone(&state));
    let srv = tokio::spawn(async move {
        let mut rx = state.shutdown_tx.subscribe();
        let _ = axum::serve(listener, router)
            .with_graceful_shutdown(async move {
                let _ = rx.changed().await;
            })
            .await;
    });

    let three_mib = 3 * 1024 * 1024;
    let client = reqwest::Client::new();
    let resp = client
        .post(format!(
            "http://{addr}/api/attachments/upload?filename=deck.pdf&content_type=application%2Fpdf"
        ))
        .body(vec![b'm'; three_mib])
        .send()
        .await
        .unwrap();
    assert_eq!(resp.status(), reqwest::StatusCode::OK);
    let body: serde_json::Value = resp.json().await.unwrap();
    assert_eq!(body["size_bytes"], three_mib as u64);
    assert_eq!(body["filename"], "deck.pdf");
    assert_eq!(body["content_type"], "application/pdf");

    let _ = shutdown_tx.send(true);
    let _ = tokio::time::timeout(std::time::Duration::from_secs(3), srv).await;
    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn maintenance_gc_preserves_scheduled_outbox_attachments_and_deletes_orphans() {
    use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
    use std::time::{Duration, SystemTime};

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-gc-sched-{short}"));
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
        uploads_dir: uploads_dir.clone(),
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

    let up_sched = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.upload",
            serde_json::json!({
                "filename": "future-report.pdf",
                "content_type": "application/pdf",
                "data_base64": B64.encode(b"scheduled payload")
            }),
        ),
    )
    .await
    .result
    .unwrap();
    let sched_id = up_sched["upload_id"].as_str().unwrap().to_owned();

    let up_orphan = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.upload",
            serde_json::json!({
                "filename": "abandoned.txt",
                "content_type": "text/plain",
                "data_base64": B64.encode(b"orphan payload")
            }),
        ),
    )
    .await
    .result
    .unwrap();
    let orphan_id = up_orphan["upload_id"].as_str().unwrap().to_owned();

    let send_at = time::OffsetDateTime::now_utc().unix_timestamp() + 48 * 3600;
    let enq = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "send.enqueue",
            serde_json::json!({
                "account_id": "work",
                "idempotency_key": "k-sched-48h",
                "to": [{ "address": "bob@example.com" }],
                "subject": "Scheduled 48h",
                "text_body": "See attachment",
                "send_at_ts": send_at,
                "attachments": [{
                    "upload_id": sched_id,
                    "filename": "future-report.pdf",
                    "content_type": "application/pdf",
                    "path": ""
                }]
            }),
        ),
    )
    .await;
    assert!(enq.error.is_none(), "expected ok, got {:?}", enq.error);

    let old_mtime = SystemTime::now() - Duration::from_secs(25 * 3600);
    let sched_path = uploads_dir.join(&sched_id);
    let orphan_path = uploads_dir.join(&orphan_id);
    std::fs::OpenOptions::new()
        .write(true)
        .open(&sched_path)
        .unwrap()
        .set_modified(old_mtime)
        .unwrap();
    std::fs::OpenOptions::new()
        .write(true)
        .open(&orphan_path)
        .unwrap()
        .set_modified(old_mtime)
        .unwrap();

    scheduler::process_maintenance_tick(&state).await;

    assert!(
        sched_path.exists(),
        "attachment referenced by scheduled outbox item must be preserved"
    );
    assert!(
        !orphan_path.exists(),
        "unreferenced orphan upload older than 24h must be deleted"
    );

    let _ = std::fs::remove_dir_all(&dir);
}
