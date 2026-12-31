use crate::*;
use plume_protocol::RpcRequest;

#[tokio::test]
async fn demo_simulate_incoming_applies_enabled_rules_and_suppresses_notification_when_archived_or_read()
 {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-sim-rules-{short}"));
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

    while events_rx.try_recv().is_ok() {}

    // 1. Incoming GitHub security alert triggers seeded enabled rule (star + primary, NOT suppressed)
    let sim1 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "demo.simulate_incoming",
            serde_json::json!({
                "account_id": "gmail",
                "from_name": "GitHub Security",
                "from_address": "security@github.com",
                "subject": "[GitHub] Security alert for plume-mail",
                "body": "A new security advisory requires review."
            }),
        ),
    )
    .await;
    assert!(sim1.error.is_none(), "sim1 failed: {:?}", sim1.error);
    let msg1_id = MessageId::new(sim1.result.unwrap()["message_id"].as_str().unwrap());

    let msg1 = state
        .store
        .get_message_detail(msg1_id.clone(), false, true)
        .await
        .unwrap();
    assert!(
        msg1.summary.is_starred,
        "enabled GitHub rule must star incoming alert"
    );
    assert_eq!(msg1.summary.category, plume_core::MailCategory::Primary);
    assert_eq!(msg1.summary.category_source, "user_rule");

    let gh_rule = state
        .store
        .get_mail_rule("demo-rule-github-security".to_owned())
        .await
        .unwrap();
    assert_eq!(gh_rule.hit_count, 1);

    let mut saw_msg1_updated = false;
    let mut saw_msg1_new_starred = false;
    let mut saw_counts1 = false;
    while let Ok(ev) = events_rx.try_recv() {
        match ev {
            DaemonEvent::MessageUpdated { message_id, .. } if message_id == msg1_id => {
                saw_msg1_updated = true;
            }
            DaemonEvent::NewMessage { message } if message.id == msg1_id => {
                saw_msg1_new_starred = message.is_starred;
            }
            DaemonEvent::CountsUpdated { .. } => saw_counts1 = true,
            _ => {}
        }
    }
    assert!(
        saw_msg1_updated,
        "matched incoming rule must emit MessageUpdated"
    );
    assert!(
        saw_msg1_new_starred,
        "non-suppressed NewMessage must reflect rule changes (is_starred=true)"
    );
    assert!(
        saw_counts1,
        "demo.simulate_incoming must emit CountsUpdated"
    );

    // 2. Add an enabled auto-archive + mark_read rule and verify NewMessage is suppressed
    let archive_rule = plume_core::MailRule {
        id: "rule-ci-archive".to_owned(),
        name: "Archive CI bots".to_owned(),
        enabled: true,
        account_id: None,
        match_mode: plume_core::RuleMatchMode::All,
        conditions: vec![plume_core::RuleCondition {
            field: plume_core::RuleConditionField::FromDomain,
            op: plume_core::RuleConditionOp::Equals,
            value: "ci.example.com".to_owned(),
        }],
        actions: vec![
            plume_core::RuleAction {
                kind: plume_core::RuleActionKind::MarkRead,
                value: None,
            },
            plume_core::RuleAction {
                kind: plume_core::RuleActionKind::Archive,
                value: None,
            },
        ],
        stop_processing: true,
        priority: 1,
        hit_count: 0,
        last_hit_ts: None,
        created_at_ts: 0,
        updated_at_ts: 0,
    };
    let up = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("rules.upsert", serde_json::json!({ "rule": archive_rule })),
    )
    .await;
    assert!(up.error.is_none());

    while events_rx.try_recv().is_ok() {}

    let sim2 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "demo.simulate_incoming",
            serde_json::json!({
                "account_id": "gmail",
                "from_name": "CI Runner",
                "from_address": "bot@ci.example.com",
                "subject": "Build #99 passed",
                "body": "All checks succeeded."
            }),
        ),
    )
    .await;
    assert!(sim2.error.is_none(), "sim2 failed: {:?}", sim2.error);
    let msg2_id = MessageId::new(sim2.result.unwrap()["message_id"].as_str().unwrap());

    let msg2 = state
        .store
        .get_message_detail(msg2_id.clone(), false, true)
        .await
        .unwrap();
    assert!(msg2.summary.is_read, "rule must mark incoming message read");
    assert_eq!(
        msg2.summary.folder_path.as_str(),
        "Archive",
        "rule must archive incoming message"
    );

    let ci_rule = state
        .store
        .get_mail_rule("rule-ci-archive".to_owned())
        .await
        .unwrap();
    assert_eq!(ci_rule.hit_count, 1);

    let mut saw_msg2_updated = false;
    let mut saw_msg2_new = false;
    let mut saw_counts2 = false;
    while let Ok(ev) = events_rx.try_recv() {
        match ev {
            DaemonEvent::MessageUpdated { message_id, .. } if message_id == msg2_id => {
                saw_msg2_updated = true;
            }
            DaemonEvent::NewMessage { message } if message.id == msg2_id => {
                saw_msg2_new = true;
            }
            DaemonEvent::CountsUpdated { .. } => saw_counts2 = true,
            _ => {}
        }
    }
    assert!(
        saw_msg2_updated,
        "archived/read rule match must emit MessageUpdated"
    );
    assert!(
        !saw_msg2_new,
        "NewMessage notification MUST be suppressed when rule marks read or archives"
    );
    assert!(saw_counts2);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn sync_folder_applies_rules_only_to_new_messages_propagates_remote_and_never_retriggers_existing()
 {
    type FlagCall = (String, u32, Option<bool>, Option<bool>);
    struct RecordingBackend {
        delta: plume_core::SyncDelta,
        flag_calls: Mutex<Vec<FlagCall>>,
        move_calls: Mutex<Vec<(String, String, u32)>>,
    }

    #[async_trait::async_trait]
    impl plume_core::MailBackend for RecordingBackend {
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
            folder: &plume_core::FolderPath,
            uid: plume_core::MessageUid,
            flags: plume_core::MessageFlagsUpdate,
        ) -> plume_core::Result<()> {
            self.flag_calls
                .lock()
                .await
                .push((folder.0.clone(), uid.0, flags.read, flags.starred));
            Ok(())
        }
        async fn move_message(
            &self,
            from_folder: &plume_core::FolderPath,
            to_folder: &plume_core::FolderPath,
            uid: plume_core::MessageUid,
        ) -> plume_core::Result<()> {
            self.move_calls
                .lock()
                .await
                .push((from_folder.0.clone(), to_folder.0.clone(), uid.0));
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
    let dir = PathBuf::from(format!("/tmp/plume-sync-rules-{short}"));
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
            vec![
                plume_core::FolderInfo {
                    account_id: acct_id.clone(),
                    path: plume_core::FolderPath::new("INBOX"),
                    display_name: "Inbox".to_owned(),
                    special_use: plume_core::SpecialUse::Inbox,
                    unread_count: 0,
                    total_count: 0,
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
    // Set cursor > 0 so this is NOT an initial sync
    store
        .update_folder_sync_cursor(
            acct_id.clone(),
            plume_core::FolderPath::new("INBOX"),
            Some(1),
            10,
        )
        .await
        .unwrap();

    // Pre-seed UID 11 so it ALREADY exists in SQLite before sync
    store
        .upsert_message(plume_store::UpsertMessageInput {
            id: MessageId::new("work:INBOX:11"),
            account_id: acct_id.clone(),
            folder_path: plume_core::FolderPath::new("INBOX"),
            uid: plume_core::MessageUid(11),
            message_id_header: Some("<ci-11@ci.example.com>".to_owned()),
            thread_id: "thread-ci-11".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Old CI notice".to_owned(),
            from_name: Some("CI".to_owned()),
            from_addr: "alerts@ci.example.com".to_owned(),
            to: vec![plume_core::EmailAddress::new(None, "me@work.example")],
            cc: vec![],
            date_ts: now - 600,
            snippet: "old".to_owned(),
            text_body: "old".to_owned(),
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
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 256,
        })
        .await
        .unwrap();

    // Add enabled rule matching ci.example.com -> mark_read + star + archive
    store
        .upsert_mail_rule(
            plume_core::MailRule {
                id: "rule-sync-ci".to_owned(),
                name: "Auto archive CI".to_owned(),
                enabled: true,
                account_id: Some(acct_id.clone()),
                match_mode: plume_core::RuleMatchMode::All,
                conditions: vec![plume_core::RuleCondition {
                    field: plume_core::RuleConditionField::FromDomain,
                    op: plume_core::RuleConditionOp::Equals,
                    value: "ci.example.com".to_owned(),
                }],
                actions: vec![
                    plume_core::RuleAction {
                        kind: plume_core::RuleActionKind::MarkRead,
                        value: None,
                    },
                    plume_core::RuleAction {
                        kind: plume_core::RuleActionKind::Star,
                        value: None,
                    },
                    plume_core::RuleAction {
                        kind: plume_core::RuleActionKind::Archive,
                        value: None,
                    },
                ],
                stop_processing: true,
                priority: 0,
                hit_count: 0,
                last_hit_ts: None,
                created_at_ts: now,
                updated_at_ts: now,
            },
            now,
        )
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

    let make_msg = |uid: u32, subject: &str| plume_core::FetchedMessage {
        uid: plume_core::MessageUid(uid),
        message_id_header: Some(format!("<ci-{uid}@ci.example.com>")),
        in_reply_to: None,
        references: vec![],
        subject: subject.to_owned(),
        from: plume_core::EmailAddress::new(Some("CI".to_owned()), "alerts@ci.example.com"),
        to: vec![plume_core::EmailAddress::new(None, "me@work.example")],
        cc: vec![],
        date_ts: now,
        snippet: subject.to_owned(),
        text_body: subject.to_owned(),
        html_body: None,
        is_read: false,
        is_starred: false,
        is_draft: false,
        is_automated: true,
        list_unsubscribe: None,
        list_unsubscribe_post: None,
        authentication_results: None,
        reply_to: None,
        attachments: vec![],
        raw_size: 256,
        remote_labels: Vec::new(),
    };

    let backend = RecordingBackend {
        delta: plume_core::SyncDelta {
            uid_validity: Some(1),
            highest_uid: Some(12),
            messages: vec![
                make_msg(11, "Old CI notice"),
                make_msg(12, "Brand new CI notice"),
            ],
        },
        flag_calls: Mutex::new(vec![]),
        move_calls: Mutex::new(vec![]),
    };

    let synced = rpc::sync_folder_with_backend(
        &state,
        &backend,
        &acct_id,
        &plume_core::FolderPath::new("INBOX"),
        plume_core::SpecialUse::Inbox,
        20,
    )
    .await
    .unwrap();
    assert_eq!(synced, 2);

    // UID 11 already existed -> MUST NOT be re-triggered!
    let existing = state
        .store
        .get_message_detail(MessageId::new("work:INBOX:11"), false, true)
        .await
        .unwrap();
    assert_eq!(existing.summary.folder_path.as_str(), "INBOX");
    assert!(!existing.summary.is_read);
    assert!(!existing.summary.is_starred);

    // UID 12 is genuinely new -> MUST be matched and archived + read + starred!
    let new_msg = state
        .store
        .get_message_detail(MessageId::new("work:INBOX:12"), false, true)
        .await
        .unwrap();
    assert_eq!(new_msg.summary.folder_path.as_str(), "Archive");
    assert!(new_msg.summary.is_read);
    assert!(new_msg.summary.is_starred);

    // Rule hit_count must be 1 (only UID 12)
    let rule = state
        .store
        .get_mail_rule("rule-sync-ci".to_owned())
        .await
        .unwrap();
    assert_eq!(rule.hit_count, 1);

    // Remote backend calls propagated ONLY for UID 12
    let flags = backend.flag_calls.lock().await;
    assert_eq!(flags.len(), 1);
    assert_eq!(flags[0], ("INBOX".to_owned(), 12, Some(true), Some(true)));
    let moves = backend.move_calls.lock().await;
    assert_eq!(moves.len(), 1);
    assert_eq!(moves[0], ("INBOX".to_owned(), "Archive".to_owned(), 12));

    // Events: MessageUpdated for UID 12, NO NewMessage for UID 12
    let mut saw_msg12_updated = false;
    let mut saw_msg12_new = false;
    while let Ok(ev) = events_rx.try_recv() {
        match ev {
            DaemonEvent::MessageUpdated { message_id, .. }
                if message_id.as_str() == "work:INBOX:12" =>
            {
                saw_msg12_updated = true;
            }
            DaemonEvent::NewMessage { message } if message.id.as_str() == "work:INBOX:12" => {
                saw_msg12_new = true;
            }
            _ => {}
        }
    }
    assert!(saw_msg12_updated);
    assert!(
        !saw_msg12_new,
        "NewMessage must be suppressed for auto-read/archived synced message"
    );

    // UID 13 is a new draft in INBOX -> MUST be skipped by sync rule hook!
    let mut draft_msg = make_msg(13, "Draft CI note");
    draft_msg.is_draft = true;
    let draft_backend = RecordingBackend {
        delta: plume_core::SyncDelta {
            uid_validity: Some(1),
            highest_uid: Some(13),
            messages: vec![draft_msg],
        },
        flag_calls: Mutex::new(vec![]),
        move_calls: Mutex::new(vec![]),
    };
    let synced_draft = rpc::sync_folder_with_backend(
        &state,
        &draft_backend,
        &acct_id,
        &plume_core::FolderPath::new("INBOX"),
        plume_core::SpecialUse::Inbox,
        20,
    )
    .await
    .unwrap();
    assert_eq!(synced_draft, 1);
    let draft_after = state
        .store
        .get_message_detail(MessageId::new("work:INBOX:13"), false, true)
        .await
        .unwrap();
    assert_eq!(draft_after.summary.folder_path.as_str(), "INBOX");
    assert!(!draft_after.summary.is_read);
    assert!(!draft_after.summary.is_starred);
    assert!(draft_backend.flag_calls.lock().await.is_empty());
    assert!(draft_backend.move_calls.lock().await.is_empty());

    let _ = std::fs::remove_dir_all(&dir);
}
