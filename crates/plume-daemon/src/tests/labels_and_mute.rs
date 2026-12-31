use crate::*;
use plume_protocol::RpcRequest;

#[tokio::test]
async fn thread_mute_rpc_search_and_demo_incoming_suppression() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-mute-rpc-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    demo::seed_demo_data(&store).await.unwrap();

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

    let target_msg = state
        .store
        .get_message_summary(MessageId::new("gmail:INBOX:101"))
        .await
        .unwrap();
    let thread_id = target_msg.thread_id.clone();

    // 1. Mute thread via RPC
    let mute_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "threads.set_muted",
            serde_json::json!({
                "thread_id": thread_id,
                "muted": true
            }),
        ),
    )
    .await;
    assert!(mute_resp.error.is_none(), "mute err: {:?}", mute_resp.error);
    let mute_val = mute_resp.result.unwrap();
    assert_eq!(mute_val["thread_id"], thread_id);
    assert_eq!(mute_val["muted"], true);

    // 2. threads.list_muted includes the muted thread
    let list_muted_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("threads.list_muted", serde_json::json!({})),
    )
    .await;
    assert!(list_muted_resp.error.is_none());
    let muted_ids: Vec<String> = serde_json::from_value(list_muted_resp.result.unwrap()).unwrap();
    assert!(muted_ids.contains(&thread_id));

    // 3. messages.list hydrates is_muted = true and marks thread messages read
    let list_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("messages.list", serde_json::json!({ "limit": 50 })),
    )
    .await;
    assert!(list_resp.error.is_none());
    let listed: Vec<plume_core::MessageSummary> =
        serde_json::from_value(list_resp.result.unwrap()).unwrap();
    let thread_msgs: Vec<&plume_core::MessageSummary> =
        listed.iter().filter(|m| m.thread_id == thread_id).collect();
    assert!(!thread_msgs.is_empty());
    assert!(thread_msgs.iter().all(|m| m.is_muted && m.is_read));

    // 4. messages.search("is:muted") matches only the muted thread
    let search_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.search",
            serde_json::json!({ "query": "is:muted", "limit": 20 }),
        ),
    )
    .await;
    assert!(search_resp.error.is_none());
    let found: Vec<plume_core::MessageSummary> =
        serde_json::from_value(search_resp.result.unwrap()).unwrap();
    assert!(!found.is_empty());
    assert!(found.iter().all(|m| m.thread_id == thread_id && m.is_muted));

    // 5. demo.simulate_incoming onto the muted thread forces is_read = true and suppresses DaemonEvent::NewMessage
    while events_rx.try_recv().is_ok() {}
    let sim_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "demo.simulate_incoming",
            serde_json::json!({
                "from_name": "Noisy Bot",
                "from_address": "noisy@example.com",
                "subject": "Re: Noisy muted thread",
                "body": "Another reply on a muted thread",
                "thread_id": thread_id
            }),
        ),
    )
    .await;
    assert!(sim_resp.error.is_none(), "sim err: {:?}", sim_resp.error);
    let new_msg_id = sim_resp.result.unwrap()["message_id"]
        .as_str()
        .unwrap()
        .to_owned();
    let incoming = state
        .store
        .get_message_summary(MessageId::new(new_msg_id))
        .await
        .unwrap();
    assert_eq!(incoming.thread_id, thread_id);
    assert!(
        incoming.is_read,
        "incoming message on muted thread must be marked read"
    );
    assert!(
        incoming.is_muted,
        "incoming message on muted thread must hydrate is_muted"
    );

    let mut emitted_new_message = false;
    while let Ok(ev) = events_rx.try_recv() {
        if matches!(ev, plume_protocol::DaemonEvent::NewMessage { .. }) {
            emitted_new_message = true;
        }
    }
    assert!(
        !emitted_new_message,
        "muted thread must suppress DaemonEvent::NewMessage"
    );

    // 6. Unmute thread clears muted state
    let unmute_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "threads.set_muted",
            serde_json::json!({
                "thread_id": thread_id,
                "muted": false
            }),
        ),
    )
    .await;
    assert!(unmute_resp.error.is_none());
    let list_muted_after: Vec<String> = serde_json::from_value(
        rpc::dispatch_rpc(
            &state,
            RpcRequest::new("threads.list_muted", serde_json::json!({})),
        )
        .await
        .result
        .unwrap(),
    )
    .unwrap();
    assert!(list_muted_after.is_empty());

    let search_after: Vec<plume_core::MessageSummary> = serde_json::from_value(
        rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.search",
                serde_json::json!({ "query": "is:muted", "limit": 20 }),
            ),
        )
        .await
        .result
        .unwrap(),
    )
    .unwrap();
    assert!(search_after.is_empty());

    let refreshed = state
        .store
        .get_message_summary(MessageId::new("gmail:INBOX:101"))
        .await
        .unwrap();
    assert!(!refreshed.is_muted);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn sync_folder_inbound_remote_labels_merges_additively_and_suppresses_muted_thread() {
    struct StubSyncBackend {
        delta: plume_core::SyncDelta,
    }

    #[async_trait::async_trait]
    impl plume_core::MailBackend for StubSyncBackend {
        async fn list_folders(&self) -> plume_core::Result<Vec<plume_core::FolderInfo>> {
            Ok(vec![])
        }
        async fn sync_folder(
            &self,
            _folder: &plume_core::FolderPath,
            _since_uid: Option<u32>,
            _limit: usize,
        ) -> plume_core::Result<plume_core::SyncDelta> {
            Ok(self.delta.clone())
        }
        async fn fetch_message(
            &self,
            _folder: &plume_core::FolderPath,
            _uid: plume_core::MessageUid,
        ) -> plume_core::Result<plume_core::FetchedMessage> {
            Err(plume_core::CoreError::NotFound("unused".into()))
        }
        async fn fetch_attachment(
            &self,
            _folder: &plume_core::FolderPath,
            _uid: plume_core::MessageUid,
            _part_id: &str,
        ) -> plume_core::Result<(plume_core::AttachmentMeta, Vec<u8>)> {
            Err(plume_core::CoreError::NotFound("unused".into()))
        }
        async fn search_remote(
            &self,
            _folder: &plume_core::FolderPath,
            _query: &str,
            _limit: usize,
        ) -> plume_core::Result<Vec<plume_core::MessageUid>> {
            Ok(vec![])
        }
        async fn set_flags(
            &self,
            _folder: &plume_core::FolderPath,
            _uid: plume_core::MessageUid,
            _flags: plume_core::MessageFlagsUpdate,
        ) -> plume_core::Result<()> {
            Ok(())
        }
        async fn move_message(
            &self,
            _from_folder: &plume_core::FolderPath,
            _to_folder: &plume_core::FolderPath,
            _uid: plume_core::MessageUid,
        ) -> plume_core::Result<()> {
            Ok(())
        }
        async fn delete_message(
            &self,
            _folder: &plume_core::FolderPath,
            _uid: plume_core::MessageUid,
        ) -> plume_core::Result<()> {
            Ok(())
        }
        async fn save_draft(
            &self,
            _draft: &plume_core::DraftRequest,
        ) -> plume_core::Result<plume_core::MessageUid> {
            Ok(plume_core::MessageUid(1))
        }
    }

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-sync-labels-mute-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    let acct_id = AccountId::new("work");
    store
        .upsert_account(plume_core::AccountConfig {
            id: acct_id.clone(),
            display_name: "Work".to_owned(),
            email: plume_core::EmailAddress::new(None, "me@work.example"),
            color: plume_core::AccountColor::Blue,
            protocol: plume_core::AccountProtocol::ImapSmtp,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
            signature: None,
        })
        .await
        .unwrap();
    store
        .upsert_folders(
            acct_id.clone(),
            vec![plume_core::FolderInfo {
                account_id: acct_id.clone(),
                path: plume_core::FolderPath::new("INBOX"),
                display_name: "Inbox".to_owned(),
                special_use: plume_core::SpecialUse::Inbox,
                unread_count: 0,
                total_count: 0,
            }],
        )
        .await
        .unwrap();
    store
        .update_folder_sync_cursor(
            acct_id.clone(),
            plume_core::FolderPath::new("INBOX"),
            Some(1),
            20,
        )
        .await
        .unwrap();

    // Pre-seed a local label on UID 22 to verify inbound remote label merge is strictly additive
    let local_label = store
        .ensure_label_by_name("LocalOnly".to_owned(), now)
        .await
        .unwrap();
    store
        .upsert_message(plume_store::UpsertMessageInput {
            id: MessageId::new("work:INBOX:22"),
            account_id: acct_id.clone(),
            folder_path: plume_core::FolderPath::new("INBOX"),
            uid: plume_core::MessageUid(22),
            message_id_header: Some("<normal-22@example.com>".to_owned()),
            thread_id: "<normal-22@example.com>".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Existing local message".to_owned(),
            from_name: Some("Alice".to_owned()),
            from_addr: "alice@example.com".to_owned(),
            to: vec![plume_core::EmailAddress::new(None, "me@work.example")],
            cc: vec![],
            date_ts: now - 120,
            snippet: "existing".to_owned(),
            text_body: "existing".to_owned(),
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
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 256,
        })
        .await
        .unwrap();
    store
        .set_message_labels(
            MessageId::new("work:INBOX:22"),
            vec![local_label.id.clone()],
            now,
        )
        .await
        .unwrap();

    // Mute thread "<muted-thread@example.com>" before sync
    store
        .set_thread_muted("<muted-thread@example.com>".to_owned(), true, now)
        .await
        .unwrap();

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

    let backend = StubSyncBackend {
        delta: plume_core::SyncDelta {
            uid_validity: Some(1),
            highest_uid: Some(22),
            messages: vec![
                plume_core::FetchedMessage {
                    uid: plume_core::MessageUid(21),
                    message_id_header: Some("<muted-21@example.com>".to_owned()),
                    in_reply_to: Some("<muted-thread@example.com>".to_owned()),
                    references: vec!["<muted-thread@example.com>".to_owned()],
                    subject: "Reply on muted thread".to_owned(),
                    from: plume_core::EmailAddress::new(Some("Bob".to_owned()), "bob@example.com"),
                    to: vec![plume_core::EmailAddress::new(None, "me@work.example")],
                    cc: vec![],
                    date_ts: now,
                    snippet: "muted reply".to_owned(),
                    text_body: "muted reply".to_owned(),
                    html_body: None,
                    is_read: false,
                    is_starred: false,
                    is_draft: false,
                    is_automated: false,
                    list_unsubscribe: None,
                    list_unsubscribe_post: None,
                    authentication_results: None,
                    reply_to: None,
                    attachments: vec![],
                    raw_size: 256,
                    remote_labels: vec!["Q4 Launch".to_owned(), "重要项目".to_owned()],
                },
                plume_core::FetchedMessage {
                    uid: plume_core::MessageUid(22),
                    message_id_header: Some("<normal-22@example.com>".to_owned()),
                    in_reply_to: None,
                    references: vec![],
                    subject: "Existing local message".to_owned(),
                    from: plume_core::EmailAddress::new(
                        Some("Alice".to_owned()),
                        "alice@example.com",
                    ),
                    to: vec![plume_core::EmailAddress::new(None, "me@work.example")],
                    cc: vec![],
                    date_ts: now - 120,
                    snippet: "existing".to_owned(),
                    text_body: "existing".to_owned(),
                    html_body: None,
                    is_read: false,
                    is_starred: false,
                    is_draft: false,
                    is_automated: false,
                    list_unsubscribe: None,
                    list_unsubscribe_post: None,
                    authentication_results: None,
                    reply_to: None,
                    attachments: vec![],
                    raw_size: 256,
                    remote_labels: vec!["RemoteTag".to_owned()],
                },
            ],
        },
    };

    let synced = rpc::sync_folder_with_backend(
        &state,
        &backend,
        &acct_id,
        &plume_core::FolderPath::new("INBOX"),
        plume_core::SpecialUse::Inbox,
        50,
    )
    .await
    .unwrap();
    assert_eq!(synced, 2);

    // UID 21: muted thread -> forced read + is_muted + remote labels imported
    let m21 = state
        .store
        .get_message_summary(MessageId::new("work:INBOX:21"))
        .await
        .unwrap();
    assert!(m21.is_read, "muted thread reply must be stored as read");
    assert!(m21.is_muted, "muted thread reply must hydrate is_muted");
    let m21_label_names: HashSet<&str> = m21.labels.iter().map(|l| l.name.as_str()).collect();
    assert!(m21_label_names.contains("Q4 Launch"));
    assert!(m21_label_names.contains("重要项目"));

    // UID 22: existing LocalOnly label preserved AND RemoteTag merged additively
    let m22 = state
        .store
        .get_message_summary(MessageId::new("work:INBOX:22"))
        .await
        .unwrap();
    let m22_label_names: HashSet<&str> = m22.labels.iter().map(|l| l.name.as_str()).collect();
    assert!(
        m22_label_names.contains("LocalOnly"),
        "additive merge must preserve existing local labels"
    );
    assert!(
        m22_label_names.contains("RemoteTag"),
        "additive merge must attach inbound remote labels"
    );

    // No NewMessage notification emitted for muted UID 21
    let mut notified_ids = Vec::new();
    while let Ok(ev) = events_rx.try_recv() {
        if let plume_protocol::DaemonEvent::NewMessage { message } = ev {
            notified_ids.push(message.id.0);
        }
    }
    assert!(
        !notified_ids.iter().any(|id| id == "work:INBOX:21"),
        "muted thread must not emit DaemonEvent::NewMessage: {notified_ids:?}"
    );

    let _ = std::fs::remove_dir_all(&dir);
}
