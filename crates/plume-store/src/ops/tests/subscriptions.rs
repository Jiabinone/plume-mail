use super::sample_account;
use crate::ops::*;
use crate::*;
use plume_core::*;
use rusqlite::Connection;
use std::result::Result;

#[test]
fn schema_migration_adds_unsubscribe_columns_idempotently() {
    let conn = Connection::open_in_memory().unwrap();
    // Simulate a legacy DB without the new unsubscribe/is_automated columns
    conn.execute_batch(
        "CREATE TABLE accounts (id TEXT PRIMARY KEY, config_json TEXT NOT NULL, state TEXT NOT NULL DEFAULT 'idle', last_sync_ts INTEGER, last_error TEXT, created_at_ts INTEGER NOT NULL, updated_at_ts INTEGER NOT NULL);
         CREATE TABLE messages (
             id TEXT PRIMARY KEY, account_id TEXT NOT NULL, folder_path TEXT NOT NULL, uid INTEGER NOT NULL,
             message_id_header TEXT, thread_id TEXT NOT NULL, in_reply_to TEXT, references_json TEXT NOT NULL DEFAULT '[]',
             subject TEXT NOT NULL, from_name TEXT, from_addr TEXT NOT NULL, to_json TEXT NOT NULL DEFAULT '[]',
             cc_json TEXT NOT NULL DEFAULT '[]', date_ts INTEGER NOT NULL, snippet TEXT NOT NULL DEFAULT '',
             is_read INTEGER NOT NULL DEFAULT 0, is_starred INTEGER NOT NULL DEFAULT 0, is_draft INTEGER NOT NULL DEFAULT 0,
             has_attachments INTEGER NOT NULL DEFAULT 0, needs_reply INTEGER NOT NULL DEFAULT 0,
             snooze_until_ts INTEGER, follow_up_at_ts INTEGER, otp_code TEXT, otp_service TEXT,
             raw_size INTEGER NOT NULL DEFAULT 0, UNIQUE(account_id, folder_path, uid)
         );
         CREATE TABLE sender_preferences (
             sender_addr TEXT PRIMARY KEY, auto_translate INTEGER, display_mode TEXT,
             engine TEXT, force_light_paper INTEGER, updated_at_ts INTEGER NOT NULL
         );",
    )
    .unwrap();

    // Running initialize_schema twice must succeed cleanly
    crate::schema::initialize_schema(&conn).unwrap();
    crate::schema::initialize_schema(&conn).unwrap();

    let msg_cols: Vec<String> = {
        let mut stmt = conn.prepare("PRAGMA table_info(messages)").unwrap();
        stmt.query_map([], |r| r.get::<_, String>(1))
            .unwrap()
            .collect::<Result<Vec<_>, _>>()
            .unwrap()
    };
    for expected in [
        "is_automated",
        "list_unsubscribe_url",
        "list_unsubscribe_mailto",
        "list_unsubscribe_post",
    ] {
        assert!(
            msg_cols.iter().any(|c| c == expected),
            "missing migrated column messages.{expected}"
        );
    }

    let pref_cols: Vec<String> = {
        let mut stmt = conn
            .prepare("PRAGMA table_info(sender_preferences)")
            .unwrap();
        stmt.query_map([], |r| r.get::<_, String>(1))
            .unwrap()
            .collect::<Result<Vec<_>, _>>()
            .unwrap()
    };
    assert!(pref_cols.iter().any(|c| c == "unsubscribed_at_ts"));
}

#[tokio::test]
async fn subscription_aggregation_triage_unsub_and_archive_work_end_to_end() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();
    store
        .upsert_folders(
            AccountId::new("work"),
            vec![
                FolderInfo {
                    account_id: AccountId::new("work"),
                    path: FolderPath::new("INBOX"),
                    display_name: "INBOX".to_owned(),
                    special_use: SpecialUse::Inbox,
                    unread_count: 0,
                    total_count: 0,
                },
                FolderInfo {
                    account_id: AccountId::new("work"),
                    path: FolderPath::new("[Gmail]/All Mail"),
                    display_name: "All Mail".to_owned(),
                    special_use: SpecialUse::All,
                    unread_count: 0,
                    total_count: 0,
                },
                FolderInfo {
                    account_id: AccountId::new("work"),
                    path: FolderPath::new("Trash"),
                    display_name: "Trash".to_owned(),
                    special_use: SpecialUse::Trash,
                    unread_count: 0,
                    total_count: 0,
                },
            ],
        )
        .await
        .unwrap();

    let now = 1_760_000_000_i64;
    let mk = |uid: u32,
              folder: &str,
              from_name: &str,
              from_addr: &str,
              subject: &str,
              date_ts: i64,
              is_read: bool,
              is_draft: bool,
              url: Option<&str>,
              mailto: Option<&str>,
              one_click: bool| UpsertMessageInput {
        id: MessageId::new(format!("work:{folder}:{uid}")),
        account_id: AccountId::new("work"),
        folder_path: FolderPath::new(folder),
        uid: MessageUid(uid),
        message_id_header: Some(format!("<sub-{uid}@example.com>")),
        thread_id: format!("thread-sub-{uid}"),
        in_reply_to: None,
        references: vec![],
        subject: subject.to_owned(),
        from_name: Some(from_name.to_owned()),
        from_addr: from_addr.to_owned(),
        to: vec![EmailAddress::new(None, "alice@example.com")],
        cc: vec![],
        date_ts,
        snippet: "Subscription content".to_owned(),
        text_body: "Subscription content".to_owned(),
        html_body: None,
        attachments: vec![],
        is_read,
        is_starred: false,
        is_draft,
        needs_reply: false,
        snooze_until_ts: None,
        follow_up_at_ts: None,
        otp_code: None,
        otp_service: None,
        is_automated: url.is_some() || mailto.is_some(),
        list_unsubscribe_url: url.map(ToOwned::to_owned),
        list_unsubscribe_mailto: mailto.map(ToOwned::to_owned),
        list_unsubscribe_post: one_click,
        authentication_results: None,
        reply_to: None,
        raw_size: 256,
    };

    // 1. Zombie sender: 3 unread messages in last 14 days, RFC 8058 one-click
    // Even with neutral subject/address, List-Unsubscribe header should classify as Newsletters!
    for (i, days_ago) in [(1, 2), (2, 7), (3, 12)] {
        store
            .upsert_message(mk(
                i,
                "INBOX",
                "Cloud Weekly",
                "hello@cloudweekly.example",
                &format!("Cloud Weekly #{i}"),
                now - days_ago * 86_400,
                false,
                false,
                Some("https://cloudweekly.example/unsub?id=1"),
                Some("mailto:unsub@cloudweekly.example"),
                true,
            ))
            .await
            .unwrap();
    }
    let m1 = store
        .get_message_summary(MessageId::new("work:INBOX:1"))
        .await
        .unwrap();
    assert_eq!(m1.category, MailCategory::Newsletters);
    assert!(m1.unsubscribe_one_click);
    assert_eq!(
        m1.unsubscribe_url.as_deref(),
        Some("https://cloudweekly.example/unsub?id=1")
    );

    // 2. Engaged sender: 2 read messages in last 10 days (100% read rate, NOT inactive)
    for (i, days_ago) in [(10, 1), (11, 8)] {
        store
            .upsert_message(mk(
                i,
                "INBOX",
                "Craft Dispatch",
                "editor@craft.example",
                &format!("Craft Issue #{i}"),
                now - days_ago * 86_400,
                true,
                false,
                Some("https://craft.example/preferences"),
                None,
                false,
            ))
            .await
            .unwrap();
    }

    // 3. Trash & Draft messages from another sender must be excluded
    store
        .upsert_message(mk(
            20,
            "Trash",
            "Deleted List",
            "deleted@trash.example",
            "Old blast",
            now - 100,
            false,
            false,
            Some("https://trash.example/unsub"),
            None,
            true,
        ))
        .await
        .unwrap();
    store
        .upsert_message(mk(
            21,
            "INBOX",
            "Draft Promo",
            "draft@promo.example",
            "Draft blast",
            now - 100,
            false,
            true,
            Some("https://promo.example/unsub"),
            None,
            true,
        ))
        .await
        .unwrap();

    // Check smart_folder_counts().subscriptions == 2 active senders
    let (_, counts) = store.smart_folder_counts().await.unwrap();
    assert_eq!(counts.subscriptions, 2);

    // Check list_subscriptions ordering: zombie sender first, then engaged sender
    let subs = store.list_subscriptions(now).await.unwrap();
    assert_eq!(subs.len(), 2);
    assert_eq!(subs[0].sender_addr, "hello@cloudweekly.example");
    assert_eq!(subs[0].total_count, 3);
    assert_eq!(subs[0].recent_30d_count, 3);
    assert_eq!(subs[0].unread_count, 3);
    assert_eq!(subs[0].read_rate_pct, 0);
    assert!(subs[0].is_inactive);
    assert!(subs[0].unsubscribe_one_click);
    assert_eq!(subs[0].latest_message_id, MessageId::new("work:INBOX:1"));

    assert_eq!(subs[1].sender_addr, "editor@craft.example");
    assert_eq!(subs[1].total_count, 2);
    assert_eq!(subs[1].read_rate_pct, 100);
    assert!(!subs[1].is_inactive);
    assert!(!subs[1].unsubscribe_one_click);

    // Check SmartFolder::Subscriptions returns subscription messages
    let sub_msgs = store
        .list_messages(ListMessagesQuery {
            smart_folder: Some(SmartFolder::Subscriptions),
            account_id: None,
            folder: None,
            unread_only: false,
            sender: None,
            category_filter: None,
            label_id: None,
            limit: 50,
            offset: 0,
        })
        .await
        .unwrap();
    assert_eq!(sub_msgs.len(), 5);

    // Pre-seed sender preference to confirm mark_sender_unsubscribed preserves existing fields
    store
        .upsert_sender_preference(SenderPreference {
            sender_addr: "hello@cloudweekly.example".to_owned(),
            auto_translate: Some(true),
            display_mode: Some("bilingual".to_owned()),
            engine: None,
            force_light_paper: Some(true),
            default_category: None,
            is_vip: None,
            unsubscribed_at_ts: None,
            updated_at_ts: now - 500,
        })
        .await
        .unwrap();

    let unsub_pref = store
        .mark_sender_unsubscribed("HELLO@cloudweekly.example".to_owned(), now, true)
        .await
        .unwrap();
    assert_eq!(unsub_pref.unsubscribed_at_ts, Some(now));
    assert_eq!(unsub_pref.auto_translate, Some(true));
    assert_eq!(unsub_pref.force_light_paper, Some(true));
    assert_eq!(unsub_pref.default_category, Some(MailCategory::Promotions));

    // Active subscriptions count decrements from 2 -> 1
    let (_, counts_after) = store.smart_folder_counts().await.unwrap();
    assert_eq!(counts_after.subscriptions, 1);

    // Unsubscribed sender now sorts after active sender
    let subs_after = store.list_subscriptions(now).await.unwrap();
    assert_eq!(subs_after[0].sender_addr, "editor@craft.example");
    assert_eq!(subs_after[1].sender_addr, "hello@cloudweekly.example");
    assert_eq!(subs_after[1].unsubscribed_at_ts, Some(now));

    // Archive all messages from zombie sender -> moves to [Gmail]/All Mail
    let archived = store
        .archive_sender_messages("hello@cloudweekly.example".to_owned())
        .await
        .unwrap();
    assert_eq!(archived.len(), 3);
    let m1_archived = store
        .get_message_summary(MessageId::new("work:INBOX:1"))
        .await
        .unwrap();
    assert_eq!(m1_archived.folder_path, FolderPath::new("[Gmail]/All Mail"));

    // Second archive call is idempotent (already in archive/all folder)
    let archived_again = store
        .archive_sender_messages("hello@cloudweekly.example".to_owned())
        .await
        .unwrap();
    assert!(archived_again.is_empty());
}

#[tokio::test]
async fn archive_sender_messages_preserves_unrelated_message_on_uid_collision_and_skips_sent_and_localized_folders()
 {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();
    store
        .upsert_folders(
            AccountId::new("work"),
            vec![
                FolderInfo {
                    account_id: AccountId::new("work"),
                    path: FolderPath::new("INBOX"),
                    display_name: "Inbox".to_owned(),
                    special_use: SpecialUse::Inbox,
                    unread_count: 0,
                    total_count: 0,
                },
                // Archive folder with Custom special_use to also test path-name fallback
                FolderInfo {
                    account_id: AccountId::new("work"),
                    path: FolderPath::new("归档"),
                    display_name: "归档".to_owned(),
                    special_use: SpecialUse::Custom,
                    unread_count: 0,
                    total_count: 0,
                },
                FolderInfo {
                    account_id: AccountId::new("work"),
                    path: FolderPath::new("Sent"),
                    display_name: "Sent".to_owned(),
                    special_use: SpecialUse::Sent,
                    unread_count: 0,
                    total_count: 0,
                },
                FolderInfo {
                    account_id: AccountId::new("work"),
                    path: FolderPath::new("已删除"),
                    display_name: "已删除".to_owned(),
                    special_use: SpecialUse::Custom,
                    unread_count: 0,
                    total_count: 0,
                },
            ],
        )
        .await
        .unwrap();

    let now = 1_760_000_000_i64;
    let mk_msg =
        |id: &str, folder: &str, uid: u32, msg_hdr: &str, from_addr: &str, subject: &str| {
            UpsertMessageInput {
                id: MessageId::new(id),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new(folder),
                uid: MessageUid(uid),
                message_id_header: Some(msg_hdr.to_owned()),
                thread_id: format!("thread-{id}"),
                in_reply_to: None,
                references: vec![],
                subject: subject.to_owned(),
                from_name: Some("Sender".to_owned()),
                from_addr: from_addr.to_owned(),
                to: vec![EmailAddress::new(None, "alice@example.com")],
                cc: vec![],
                date_ts: now,
                snippet: "Body".to_owned(),
                text_body: "Body".to_owned(),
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
                list_unsubscribe_url: Some("https://news.example/unsub".to_owned()),
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: true,
                authentication_results: None,
                reply_to: None,
                raw_size: 128,
            }
        };

    // Existing UNRELATED message in Archive ("归档") with UID 42
    store
        .upsert_message(mk_msg(
            "work:归档:42",
            "归档",
            42,
            "<unrelated-42@other.example>",
            "boss@company.example",
            "Important archived contract",
        ))
        .await
        .unwrap();

    // Newsletter message in INBOX with the SAME UID 42 but DIFFERENT message_id_header
    store
        .upsert_message(mk_msg(
            "work:INBOX:42",
            "INBOX",
            42,
            "<newsletter-42@news.example>",
            "digest@news.example",
            "Weekly Newsletter #42",
        ))
        .await
        .unwrap();

    // True duplicate in INBOX (same message_id_header as already-archived message)
    store
        .upsert_message(mk_msg(
            "work:归档:50",
            "归档",
            50,
            "<dup-50@news.example>",
            "digest@news.example",
            "Duplicate issue",
        ))
        .await
        .unwrap();
    store
        .upsert_message(mk_msg(
            "work:INBOX:50",
            "INBOX",
            50,
            "<dup-50@news.example>",
            "digest@news.example",
            "Duplicate issue",
        ))
        .await
        .unwrap();

    // Messages in Sent and localized Chinese Trash ("已删除") must NOT be archived
    store
        .upsert_message(mk_msg(
            "work:Sent:70",
            "Sent",
            70,
            "<sent-70@news.example>",
            "digest@news.example",
            "Sent copy",
        ))
        .await
        .unwrap();
    store
        .upsert_message(mk_msg(
            "work:已删除:71",
            "已删除",
            71,
            "<trash-71@news.example>",
            "digest@news.example",
            "Deleted copy",
        ))
        .await
        .unwrap();

    let moved = store
        .archive_sender_messages("digest@news.example".to_owned())
        .await
        .unwrap();
    assert_eq!(moved.len(), 2);

    // Both the unrelated archived message AND the moved newsletter message MUST survive!
    let unrelated = store
        .get_message_summary(MessageId::new("work:归档:42"))
        .await
        .expect("unrelated archived message must be preserved");
    assert_eq!(unrelated.folder_path, FolderPath::new("归档"));
    assert_eq!(unrelated.uid, MessageUid(42));

    let moved_newsletter = store
        .get_message_summary(MessageId::new("work:INBOX:42"))
        .await
        .expect("colliding newsletter must be moved with a synthetic UID, not deleted");
    assert_eq!(moved_newsletter.folder_path, FolderPath::new("归档"));
    assert_ne!(moved_newsletter.uid, MessageUid(42));
    assert!(moved_newsletter.uid.0 >= 0x7000_0001);

    // True duplicate source row was deduplicated, while the archived copy remains
    assert!(
        store
            .get_message_summary(MessageId::new("work:INBOX:50"))
            .await
            .is_err()
    );
    assert!(
        store
            .get_message_summary(MessageId::new("work:归档:50"))
            .await
            .is_ok()
    );

    // Sent and localized Trash remained untouched
    let sent_msg = store
        .get_message_summary(MessageId::new("work:Sent:70"))
        .await
        .unwrap();
    assert_eq!(sent_msg.folder_path, FolderPath::new("Sent"));
    let trash_msg = store
        .get_message_summary(MessageId::new("work:已删除:71"))
        .await
        .unwrap();
    assert_eq!(trash_msg.folder_path, FolderPath::new("已删除"));
}
