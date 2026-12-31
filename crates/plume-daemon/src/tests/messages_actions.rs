use crate::*;
use plume_protocol::RpcRequest;

#[tokio::test]
async fn archive_resolves_gmail_all_mail_and_delete_soft_moves_to_trash() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-archive-trash-{short}"));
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

    let acct_id = plume_core::AccountId::new("gmail-test");
    let acct_cfg = serde_json::json!({
        "id": "gmail-test",
        "display_name": "Gmail",
        "email": { "name": "Gmail", "address": "u@gmail.com" },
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
                    unread_count: 2,
                    total_count: 2,
                },
                plume_core::FolderInfo {
                    account_id: acct_id.clone(),
                    path: plume_core::FolderPath::new("[Gmail]/All Mail"),
                    display_name: "[Gmail]/All Mail".to_owned(),
                    special_use: plume_core::SpecialUse::All,
                    unread_count: 0,
                    total_count: 0,
                },
                plume_core::FolderInfo {
                    account_id: acct_id.clone(),
                    path: plume_core::FolderPath::new("[Gmail]/Trash"),
                    display_name: "[Gmail]/Trash".to_owned(),
                    special_use: plume_core::SpecialUse::Trash,
                    unread_count: 0,
                    total_count: 0,
                },
            ],
        )
        .await
        .unwrap();

    for (uid, subj) in [(101u32, "To Archive"), (102u32, "To Delete")] {
        state
            .store
            .upsert_message(plume_store::UpsertMessageInput {
                id: plume_core::MessageId::new(format!("gmail-test:INBOX:{uid}")),
                account_id: acct_id.clone(),
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(uid),
                message_id_header: None,
                thread_id: format!("t-{uid}"),
                in_reply_to: None,
                references: Vec::new(),
                subject: subj.to_owned(),
                from_name: Some("Alice".to_owned()),
                from_addr: "alice@example.com".to_owned(),
                to: Vec::new(),
                cc: Vec::new(),
                date_ts: 1_735_276_800,
                snippet: "hello".to_owned(),
                text_body: "hello".to_owned(),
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
    }

    // 1. Archive resolves "Archive" -> "[Gmail]/All Mail" and appears in SmartFolder::Archive
    let arch_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.move",
            serde_json::json!({ "message_id": "gmail-test:INBOX:101", "to_folder": "Archive" }),
        ),
    )
    .await;
    assert!(arch_resp.error.is_none());
    assert_eq!(arch_resp.result.unwrap()["folder_path"], "[Gmail]/All Mail");

    let archived_list = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.list",
            serde_json::json!({ "smart_folder": "archive" }),
        ),
    )
    .await;
    let archived_arr = archived_list.result.unwrap();
    assert_eq!(archived_arr.as_array().unwrap().len(), 1);
    assert_eq!(archived_arr[0]["id"], "gmail-test:INBOX:101");

    // 2. First delete soft-moves to "[Gmail]/Trash" and appears in SmartFolder::Trash
    let del1 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.delete",
            serde_json::json!({ "message_id": "gmail-test:INBOX:102" }),
        ),
    )
    .await;
    assert!(del1.error.is_none());
    assert_eq!(del1.result.unwrap()["folder_path"], "[Gmail]/Trash");

    let trash_list = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.list",
            serde_json::json!({ "smart_folder": "trash" }),
        ),
    )
    .await;
    let trash_arr = trash_list.result.unwrap();
    assert_eq!(trash_arr.as_array().unwrap().len(), 1);
    assert_eq!(trash_arr[0]["id"], "gmail-test:INBOX:102");

    // 3. Second delete inside Trash permanently deletes the message
    let del2 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.delete",
            serde_json::json!({ "message_id": "gmail-test:INBOX:102" }),
        ),
    )
    .await;
    assert!(del2.error.is_none());
    let trash_after = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.list",
            serde_json::json!({ "smart_folder": "trash" }),
        ),
    )
    .await;
    assert_eq!(trash_after.result.unwrap().as_array().unwrap().len(), 0);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn followup_rpc_and_incoming_reply_auto_clear_work() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-followup-test-{short}"));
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

    let acct_id = plume_core::AccountId::new("work");
    let acct_cfg = serde_json::json!({
        "id": "work",
        "display_name": "Work",
        "email": { "name": "Me", "address": "me@company.com" },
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

    let sent_id = plume_core::MessageId::new("work:Sent:10");
    state
        .store
        .upsert_message(plume_store::UpsertMessageInput {
            id: sent_id.clone(),
            account_id: acct_id.clone(),
            folder_path: plume_core::FolderPath::new("Sent"),
            uid: plume_core::MessageUid(10),
            message_id_header: Some("<sent-10@company.com>".to_owned()),
            thread_id: "<thread-alpha@company.com>".to_owned(),
            in_reply_to: None,
            references: Vec::new(),
            subject: "Q4 Proposal".to_owned(),
            from_name: Some("Me".to_owned()),
            from_addr: "me@company.com".to_owned(),
            to: Vec::new(),
            cc: Vec::new(),
            date_ts: 1_735_276_800,
            snippet: "Please review".to_owned(),
            text_body: "Please review Q4 proposal.".to_owned(),
            html_body: None,
            attachments: Vec::new(),
            is_read: true,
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

    // 1. Set follow-up via RPC -> appears in SmartFolder::FollowUp
    let set_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "followup.set",
            serde_json::json!({ "message_id": "work:Sent:10", "remind_at_ts": 1_735_536_000 }),
        ),
    )
    .await;
    assert!(set_resp.error.is_none());
    assert_eq!(set_resp.result.unwrap()["follow_up_at_ts"], 1_735_536_000);

    let fu_list = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.list",
            serde_json::json!({ "smart_folder": "follow_up" }),
        ),
    )
    .await;
    assert_eq!(fu_list.result.unwrap().as_array().unwrap().len(), 1);

    // 2. Self-sent message in the same thread must NOT clear our own follow-up
    let self_cleared = state
        .store
        .clear_follow_up_on_incoming_reply(
            acct_id.clone(),
            "<thread-alpha@company.com>".to_owned(),
            Some("<sent-10@company.com>".to_owned()),
            Vec::new(),
            "ME@company.com".to_owned(),
            Some("me@company.com".to_owned()),
            1_735_280_000,
        )
        .await
        .unwrap();
    assert!(self_cleared.is_empty());

    // 3. Incoming reply from recipient in the same thread auto-clears follow_up_at_ts
    let cleared = state
        .store
        .clear_follow_up_on_incoming_reply(
            acct_id.clone(),
            "<thread-alpha@company.com>".to_owned(),
            Some("<sent-10@company.com>".to_owned()),
            Vec::new(),
            "partner@client.com".to_owned(),
            Some("me@company.com".to_owned()),
            1_735_290_000,
        )
        .await
        .unwrap();
    assert_eq!(cleared, vec![sent_id.clone()]);

    let fu_after = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.list",
            serde_json::json!({ "smart_folder": "follow_up" }),
        ),
    )
    .await;
    assert_eq!(fu_after.result.unwrap().as_array().unwrap().len(), 0);

    // 4. Re-set then dismiss via followup.dismiss RPC
    let _ = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "followup.set",
            serde_json::json!({ "message_id": "work:Sent:10", "remind_at_ts": 1_735_600_000 }),
        ),
    )
    .await;
    let dismiss_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "followup.dismiss",
            serde_json::json!({ "message_id": "work:Sent:10" }),
        ),
    )
    .await;
    assert!(dismiss_resp.error.is_none());
    assert!(dismiss_resp.result.unwrap()["follow_up_at_ts"].is_null());

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn deleting_draft_permanently_removes_it_and_drafts_smart_folder_excludes_trash() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-draft-del-{short}"));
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

    let acct_id = plume_core::AccountId::new("qq-test");
    let acct_cfg = serde_json::json!({
        "id": "qq-test",
        "display_name": "QQ",
        "email": { "name": "Me", "address": "me@qq.com" },
        "color": "green",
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
                    path: plume_core::FolderPath::new("Drafts"),
                    display_name: "Drafts".to_owned(),
                    special_use: plume_core::SpecialUse::Drafts,
                    unread_count: 0,
                    total_count: 1,
                },
                plume_core::FolderInfo {
                    account_id: acct_id.clone(),
                    path: plume_core::FolderPath::new("Deleted Messages"),
                    display_name: "Deleted Messages".to_owned(),
                    special_use: plume_core::SpecialUse::Trash,
                    unread_count: 0,
                    total_count: 0,
                },
            ],
        )
        .await
        .unwrap();

    // Insert a draft in Drafts and another ghost draft inside Deleted Messages
    for (id, folder, uid) in [
        ("qq-test:Drafts:6", "Drafts", 6u32),
        ("qq-test:Drafts:7", "Drafts", 7u32),
        ("qq-test:Deleted Messages:99", "Deleted Messages", 99u32),
    ] {
        state
            .store
            .upsert_message(plume_store::UpsertMessageInput {
                id: plume_core::MessageId::new(id),
                account_id: acct_id.clone(),
                folder_path: plume_core::FolderPath::new(folder),
                uid: plume_core::MessageUid(uid),
                message_id_header: None,
                thread_id: format!("t-{uid}"),
                in_reply_to: None,
                references: Vec::new(),
                subject: format!("Draft {uid}"),
                from_name: Some("Me".to_owned()),
                from_addr: "me@qq.com".to_owned(),
                to: Vec::new(),
                cc: Vec::new(),
                date_ts: 1_735_276_800,
                snippet: "draft body".to_owned(),
                text_body: "draft body".to_owned(),
                html_body: None,
                attachments: Vec::new(),
                is_read: true,
                is_starred: false,
                is_draft: true,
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
                raw_size: 64,
            })
            .await
            .unwrap();
    }

    // 1. SmartFolder::Drafts and smart_folder_counts must EXCLUDE the ghost draft in Deleted Messages
    let drafts_before = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.list",
            serde_json::json!({ "smart_folder": "drafts" }),
        ),
    )
    .await;
    let ids_before: Vec<String> = drafts_before
        .result
        .unwrap()
        .as_array()
        .unwrap()
        .iter()
        .map(|v| v["id"].as_str().unwrap().to_owned())
        .collect();
    assert_eq!(ids_before.len(), 2);
    assert!(!ids_before.contains(&"qq-test:Deleted Messages:99".to_owned()));

    let (_, counts_before) = state.store.smart_folder_counts().await.unwrap();
    assert_eq!(counts_before.drafts, 2);

    // 2. Deleting a draft via messages.delete permanently removes it (not soft-moved to Trash)
    let del_single = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.delete",
            serde_json::json!({ "message_id": "qq-test:Drafts:6" }),
        ),
    )
    .await;
    assert!(del_single.error.is_none());
    assert!(
        state
            .store
            .get_message_summary(plume_core::MessageId::new("qq-test:Drafts:6"))
            .await
            .is_err()
    );

    // 3. Deleting a draft via messages.batch_delete also permanently removes it
    let del_batch = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.batch_delete",
            serde_json::json!({ "message_ids": ["qq-test:Drafts:7"] }),
        ),
    )
    .await;
    assert!(del_batch.error.is_none());
    assert!(
        state
            .store
            .get_message_summary(plume_core::MessageId::new("qq-test:Drafts:7"))
            .await
            .is_err()
    );

    let drafts_after = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.list",
            serde_json::json!({ "smart_folder": "drafts" }),
        ),
    )
    .await;
    assert_eq!(drafts_after.result.unwrap().as_array().unwrap().len(), 0);

    let (_, counts_after) = state.store.smart_folder_counts().await.unwrap();
    assert_eq!(counts_after.drafts, 0);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn snooze_and_followup_rpcs_emit_message_updated_events() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-rem-events-{short}"));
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

    let acct_id = plume_core::AccountId::new("rem-evt");
    let acct_cfg = serde_json::json!({
        "id": "rem-evt",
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
    let msg_id = plume_core::MessageId::new("rem-evt:INBOX:1");
    state
        .store
        .upsert_message(plume_store::UpsertMessageInput {
            id: msg_id.clone(),
            account_id: acct_id.clone(),
            folder_path: plume_core::FolderPath::new("INBOX"),
            uid: plume_core::MessageUid(1),
            message_id_header: None,
            thread_id: "t-rem-1".to_owned(),
            in_reply_to: None,
            references: Vec::new(),
            subject: "Reminder sync test".to_owned(),
            from_name: Some("Alice".to_owned()),
            from_addr: "alice@example.com".to_owned(),
            to: Vec::new(),
            cc: Vec::new(),
            date_ts: 1_735_276_800,
            snippet: "Body".to_owned(),
            text_body: "Body".to_owned(),
            html_body: None,
            attachments: Vec::new(),
            is_read: true,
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
            raw_size: 64,
        })
        .await
        .unwrap();

    let mut rx = state.events_tx.subscribe();
    let cases: Vec<(&str, serde_json::Value)> = vec![
        (
            "snooze.set",
            serde_json::json!({ "message_id": "rem-evt:INBOX:1", "until_ts": 1_800_000_000 }),
        ),
        (
            "snooze.cancel",
            serde_json::json!({ "message_id": "rem-evt:INBOX:1" }),
        ),
        (
            "followup.set",
            serde_json::json!({ "message_id": "rem-evt:INBOX:1", "remind_at_ts": 1_800_000_000 }),
        ),
        (
            "followup.dismiss",
            serde_json::json!({ "message_id": "rem-evt:INBOX:1" }),
        ),
    ];

    for (method, params) in cases {
        let resp = rpc::dispatch_rpc(&state, RpcRequest::new(method, params)).await;
        assert!(resp.error.is_none(), "{method} failed: {:?}", resp.error);

        let mut saw_message_updated = false;
        while let Ok(Ok(ev)) =
            tokio::time::timeout(std::time::Duration::from_millis(120), rx.recv()).await
        {
            if let DaemonEvent::MessageUpdated {
                message_id,
                account_id,
            } = ev
                && message_id == msg_id
                && account_id == acct_id
            {
                saw_message_updated = true;
                break;
            }
        }
        assert!(
            saw_message_updated,
            "{method} must emit DaemonEvent::MessageUpdated for cross-client list sync"
        );
    }

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn demo_mode_send_with_follow_up_records_sent_message_and_followup_count() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-demo-fu-{short}"));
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
    demo::seed_demo_data(&state.store).await.unwrap();
    let mut settings = state.store.get_settings().await.unwrap();
    settings.default_undo_window_secs = 0;
    state.store.save_settings(settings).await.unwrap();

    let (_, counts_before) = state.store.smart_folder_counts().await.unwrap();

    let send_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "send.enqueue",
            serde_json::json!({
                "account_id": "gmail",
                "to": [{ "name": "Alex", "address": "alex@acme.example" }],
                "cc": [],
                "bcc": [],
                "subject": "Demo Follow-up Check",
                "text_body": "Checking in on Tuesday launch.",
                "attachments": [],
                "idempotency_key": format!("demo-fu-{short}"),
                "follow_up_after_secs": 259200
            }),
        ),
    )
    .await;
    assert!(
        send_resp.error.is_none(),
        "send.enqueue failed: {:?}",
        send_resp.error
    );

    // Execute one outbox tick in demo mode
    scheduler::process_outbox_tick(&state).await;

    let (_, counts_after) = state.store.smart_folder_counts().await.unwrap();
    assert_eq!(
        counts_after.follow_up,
        counts_before.follow_up + 1,
        "Demo-mode send with follow_up_after_secs must increment follow_up count"
    );

    let follow_ups = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.list",
            serde_json::json!({ "smart_folder": "follow_up", "limit": 50 }),
        ),
    )
    .await
    .result
    .unwrap();
    let matched = follow_ups
        .as_array()
        .unwrap()
        .iter()
        .find(|m| m["subject"].as_str() == Some("Demo Follow-up Check"));
    assert!(
        matched.is_some(),
        "Sent demo message with follow_up_after_secs must appear in follow_up smart folder"
    );
    assert!(matched.unwrap()["follow_up_at_ts"].as_i64().is_some());

    let _ = std::fs::remove_dir_all(&dir);
}
