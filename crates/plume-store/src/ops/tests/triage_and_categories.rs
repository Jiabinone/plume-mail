use super::sample_account;
use crate::ops::*;
use crate::*;
use plume_core::*;
use rusqlite::{Connection, params};

#[tokio::test]
async fn legacy_schema_migration_adds_triage_columns_idempotently_and_backfills() {
    let dir = std::env::temp_dir().join(format!("plume-mig-{}", uuid::Uuid::new_v4().simple()));
    std::fs::create_dir_all(&dir).unwrap();
    let db_path = dir.join("legacy.db");

    // Create a legacy DB without mail_category, category_source, or default_category
    {
        let conn = Connection::open(&db_path).unwrap();
        conn.execute_batch(
            r#"
            CREATE TABLE schema_version (version INTEGER PRIMARY KEY);
            INSERT INTO schema_version(version) VALUES (1);
            CREATE TABLE accounts (
                id TEXT PRIMARY KEY,
                config_json TEXT NOT NULL,
                state TEXT NOT NULL DEFAULT 'idle',
                last_sync_ts INTEGER,
                last_error TEXT,
                created_at_ts INTEGER NOT NULL,
                updated_at_ts INTEGER NOT NULL
            );
            CREATE TABLE messages (
                id TEXT PRIMARY KEY,
                account_id TEXT NOT NULL,
                folder_path TEXT NOT NULL,
                uid INTEGER NOT NULL,
                message_id_header TEXT,
                thread_id TEXT NOT NULL,
                in_reply_to TEXT,
                references_json TEXT NOT NULL DEFAULT '[]',
                subject TEXT NOT NULL,
                from_name TEXT,
                from_addr TEXT NOT NULL,
                to_json TEXT NOT NULL DEFAULT '[]',
                cc_json TEXT NOT NULL DEFAULT '[]',
                date_ts INTEGER NOT NULL,
                snippet TEXT NOT NULL DEFAULT '',
                is_read INTEGER NOT NULL DEFAULT 0,
                is_starred INTEGER NOT NULL DEFAULT 0,
                is_draft INTEGER NOT NULL DEFAULT 0,
                has_attachments INTEGER NOT NULL DEFAULT 0,
                needs_reply INTEGER NOT NULL DEFAULT 0,
                snooze_until_ts INTEGER,
                follow_up_at_ts INTEGER,
                otp_code TEXT,
                otp_service TEXT,
                raw_size INTEGER NOT NULL DEFAULT 0,
                UNIQUE(account_id, folder_path, uid)
            );
            CREATE TABLE sender_preferences (
                sender_addr TEXT PRIMARY KEY,
                auto_translate INTEGER,
                display_mode TEXT,
                engine TEXT,
                force_light_paper INTEGER,
                updated_at_ts INTEGER NOT NULL
            );
            "#,
        )
        .unwrap();
        let acct_json = serde_json::to_string(&sample_account()).unwrap();
        conn.execute(
            "INSERT INTO accounts (id, config_json, created_at_ts, updated_at_ts) VALUES ('work', ?1, 100, 100)",
            params![acct_json],
        )
        .unwrap();
        conn.execute(
            "INSERT INTO messages (id, account_id, folder_path, uid, thread_id, subject, from_name, from_addr, date_ts, snippet)
             VALUES ('work:INBOX:1', 'work', 'INBOX', 1, 't1', 'Flash Sale: 50% OFF today', 'Brand Deals', 'promo@shop.example.com', 1000, 'Limited-time coupon! Unsubscribe anytime.')",
            [],
        )
        .unwrap();
        conn.execute(
            "INSERT INTO messages (id, account_id, folder_path, uid, thread_id, subject, from_name, from_addr, date_ts, snippet)
             VALUES ('work:INBOX:2', 'work', 'INBOX', 2, 't2', 'Interface Craft #148 — Weekly', 'Interface Craft Weekly', 'digest@designweekly.io', 1001, 'This week in macOS design.')",
            [],
        )
        .unwrap();
        conn.execute(
            "INSERT INTO messages (id, account_id, folder_path, uid, thread_id, subject, from_name, from_addr, date_ts, snippet)
             VALUES ('work:INBOX:3', 'work', 'INBOX', 3, 't3', 'Lunch tomorrow?', 'Bob', 'bob@example.com', 1002, 'Are you free at noon?')",
            [],
        )
        .unwrap();
    }

    // Opening Store runs idempotent ALTER TABLE migrations + automatic backfill
    let store = Store::open(&db_path).unwrap();
    let m1 = store
        .get_message_summary(MessageId::new("work:INBOX:1"))
        .await
        .unwrap();
    let m2 = store
        .get_message_summary(MessageId::new("work:INBOX:2"))
        .await
        .unwrap();
    let m3 = store
        .get_message_summary(MessageId::new("work:INBOX:3"))
        .await
        .unwrap();
    assert_eq!(m1.category, plume_core::MailCategory::Promotions);
    assert_eq!(m1.category_source, "rule");
    assert_eq!(m2.category, plume_core::MailCategory::Newsletters);
    assert_eq!(m3.category, plume_core::MailCategory::Primary);

    // Second open and explicit backfill are idempotent
    drop(store);
    let store2 = Store::open(&db_path).unwrap();
    let updated_again = store2.backfill_mail_categories().await.unwrap();
    assert_eq!(updated_again, 0);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn upsert_enforces_precedence_manual_over_sender_pref_over_rule() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    let make_promo = |uid: u32| UpsertMessageInput {
        id: MessageId::new(format!("work:INBOX:{uid}")),
        account_id: AccountId::new("work"),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(uid),
        message_id_header: Some(format!("<promo-{uid}@shop.io>")),
        thread_id: format!("t-{uid}"),
        in_reply_to: None,
        references: vec![],
        subject: "Exclusive Offer: 40% OFF today".to_owned(),
        from_name: Some("Shop Deals".to_owned()),
        from_addr: "deals@shop.io".to_owned(),
        to: vec![EmailAddress::new(None, "alice@example.com")],
        cc: vec![],
        date_ts: 1700000000 + i64::from(uid),
        snippet: "Use promo code SAVE40. Unsubscribe.".to_owned(),
        text_body: "Use promo code SAVE40. Unsubscribe.".to_owned(),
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
        raw_size: 100,
    };

    // 1. Default rule classifies as Promotions
    store.upsert_message(make_promo(1)).await.unwrap();
    let m1 = store
        .get_message_summary(MessageId::new("work:INBOX:1"))
        .await
        .unwrap();
    assert_eq!(m1.category, plume_core::MailCategory::Promotions);
    assert_eq!(m1.category_source, "rule");

    // 2. Sender preference overrides rule on subsequent upsert
    store
        .upsert_sender_preference(SenderPreference {
            sender_addr: "deals@shop.io".to_owned(),
            auto_translate: None,
            display_mode: None,
            engine: None,
            force_light_paper: None,
            default_category: Some(plume_core::MailCategory::Primary),
            is_vip: None,
            unsubscribed_at_ts: None,
            updated_at_ts: 0,
        })
        .await
        .unwrap();
    store.upsert_message(make_promo(2)).await.unwrap();
    let m2 = store
        .get_message_summary(MessageId::new("work:INBOX:2"))
        .await
        .unwrap();
    assert_eq!(m2.category, plume_core::MailCategory::Primary);
    assert_eq!(m2.category_source, "sender_pref");

    // 3. Manual override beats both sender_pref and rule on re-upsert
    store
        .exec(|conn| {
            conn.execute(
                "UPDATE messages SET mail_category = 'updates', category_source = 'manual' WHERE id = 'work:INBOX:2'",
                [],
            )?;
            Ok(())
        })
        .await
        .unwrap();
    store.upsert_message(make_promo(2)).await.unwrap();
    let m2_after = store
        .get_message_summary(MessageId::new("work:INBOX:2"))
        .await
        .unwrap();
    assert_eq!(m2_after.category, plume_core::MailCategory::Updates);
    assert_eq!(m2_after.category_source, "manual");
}

#[tokio::test]
async fn list_messages_category_filter_and_smart_folder_noise_counts() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    let insert = |uid: u32,
                  from_addr: &str,
                  subject: &str,
                  body: &str,
                  snooze: Option<i64>,
                  is_draft: bool| UpsertMessageInput {
        id: MessageId::new(format!("work:INBOX:{uid}")),
        account_id: AccountId::new("work"),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(uid),
        message_id_header: Some(format!("<m-{uid}@ex.com>")),
        thread_id: format!("t-{uid}"),
        in_reply_to: None,
        references: vec![],
        subject: subject.to_owned(),
        from_name: None,
        from_addr: from_addr.to_owned(),
        to: vec![EmailAddress::new(None, "alice@example.com")],
        cc: vec![],
        date_ts: 1700000000 + i64::from(uid),
        snippet: body.to_owned(),
        text_body: body.to_owned(),
        html_body: None,
        attachments: vec![],
        is_read: false,
        is_starred: false,
        is_draft,
        needs_reply: false,
        snooze_until_ts: snooze,
        follow_up_at_ts: None,
        otp_code: None,
        otp_service: None,
        is_automated: false,
        list_unsubscribe_url: None,
        list_unsubscribe_mailto: None,
        list_unsubscribe_post: false,
        authentication_results: None,
        reply_to: None,
        raw_size: 100,
    };

    // 1 primary, 1 updates, 1 promotions, 1 newsletters, 1 snoozed promo, 1 draft promo
    store
        .upsert_message(insert(
            1,
            "bob@example.com",
            "Dinner tonight?",
            "Free at 7?",
            None,
            false,
        ))
        .await
        .unwrap();
    store
        .upsert_message(insert(
            2,
            "notifications@github.com",
            "[repo] Run failed: CI - main",
            "CI workflow run failed",
            None,
            false,
        ))
        .await
        .unwrap();
    store
        .upsert_message(insert(
            3,
            "promo@shop.io",
            "Flash Sale: 50% OFF",
            "Shop now with coupon SAVE50. Unsubscribe.",
            None,
            false,
        ))
        .await
        .unwrap();
    store
        .upsert_message(insert(
            4,
            "digest@designweekly.io",
            "Interface Craft #148 — Weekly",
            "This week in design. Unsubscribe.",
            None,
            false,
        ))
        .await
        .unwrap();
    store
        .upsert_message(insert(
            5,
            "promo@shop.io",
            "Snoozed 40% OFF Deal",
            "Limited-time coupon.",
            Some(2_000_000_000),
            false,
        ))
        .await
        .unwrap();
    store
        .upsert_message(insert(
            6,
            "promo@shop.io",
            "Draft 30% OFF Deal",
            "Limited-time coupon.",
            None,
            true,
        ))
        .await
        .unwrap();

    let focused = store
        .list_messages(ListMessagesQuery {
            smart_folder: Some(SmartFolder::UnifiedInbox),
            account_id: None,
            folder: None,
            unread_only: false,
            sender: None,
            category_filter: Some("focused".to_owned()),
            label_id: None,
            limit: 50,
            offset: 0,
        })
        .await
        .unwrap();
    let focused_ids: Vec<&str> = focused.iter().map(|m| m.id.as_str()).collect();
    assert_eq!(focused_ids, vec!["work:INBOX:2", "work:INBOX:1"]);

    let noise = store
        .list_messages(ListMessagesQuery {
            smart_folder: Some(SmartFolder::UnifiedInbox),
            account_id: None,
            folder: None,
            unread_only: false,
            sender: None,
            category_filter: Some("noise".to_owned()),
            label_id: None,
            limit: 50,
            offset: 0,
        })
        .await
        .unwrap();
    // Note: draft in INBOX has snooze_until_ts IS NULL, so check non-draft or exact match
    assert!(noise.iter().any(|m| m.id.as_str() == "work:INBOX:3"));
    assert!(noise.iter().any(|m| m.id.as_str() == "work:INBOX:4"));
    assert!(!noise.iter().any(|m| m.id.as_str() == "work:INBOX:1"));
    assert!(!noise.iter().any(|m| m.id.as_str() == "work:INBOX:2"));

    let only_newsletters = store
        .list_messages(ListMessagesQuery {
            smart_folder: Some(SmartFolder::UnifiedInbox),
            account_id: None,
            folder: None,
            unread_only: false,
            sender: None,
            category_filter: Some("newsletters".to_owned()),
            label_id: None,
            limit: 50,
            offset: 0,
        })
        .await
        .unwrap();
    assert_eq!(only_newsletters.len(), 1);
    assert_eq!(only_newsletters[0].id.as_str(), "work:INBOX:4");

    let (_unread, counts) = store.smart_folder_counts().await.unwrap();
    // Only uid 3 counts for inbox_promotions (uid 5 is snoozed, uid 6 is draft)
    assert_eq!(counts.inbox_promotions, 1);
    assert_eq!(counts.inbox_newsletters, 1);
}

#[tokio::test]
async fn set_message_category_single_and_apply_to_sender_preserves_manual_and_prefs() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    let mk = |uid: u32, from_addr: &str, subject: &str, body: &str| UpsertMessageInput {
        id: MessageId::new(format!("work:INBOX:{uid}")),
        account_id: AccountId::new("work"),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(uid),
        message_id_header: Some(format!("<cat-{uid}@ex.com>")),
        thread_id: format!("t-cat-{uid}"),
        in_reply_to: None,
        references: vec![],
        subject: subject.to_owned(),
        from_name: Some("Promo Sender".to_owned()),
        from_addr: from_addr.to_owned(),
        to: vec![EmailAddress::new(None, "alice@example.com")],
        cc: vec![],
        date_ts: 1700000100 + i64::from(uid),
        snippet: body.to_owned(),
        text_body: body.to_owned(),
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
        raw_size: 100,
    };

    // Three messages from same sender (with mixed casing) + one from another sender
    store
        .upsert_message(mk(1, "  Offers@Brand.IO ", "Offer 1", "Hello there"))
        .await
        .unwrap();
    store
        .upsert_message(mk(2, "offers@brand.io", "Offer 2", "Second hello"))
        .await
        .unwrap();
    store
        .upsert_message(mk(3, "OFFERS@BRAND.IO", "Offer 3 (manual)", "Keep manual"))
        .await
        .unwrap();
    store
        .upsert_message(mk(4, "other@example.com", "Other sender", "Unrelated"))
        .await
        .unwrap();

    // Pre-seed sender preference with auto_translate & force_light_paper to verify preservation
    store
        .upsert_sender_preference(SenderPreference {
            sender_addr: "offers@brand.io".to_owned(),
            auto_translate: Some(true),
            display_mode: Some("bilingual".to_owned()),
            engine: Some("ai".to_owned()),
            force_light_paper: Some(true),
            default_category: None,
            is_vip: None,
            unsubscribed_at_ts: None,
            updated_at_ts: 1000,
        })
        .await
        .unwrap();

    // 1. Single-message manual override on msg 3 (apply_to_sender = false)
    let m3 = store
        .set_message_category(
            MessageId::new("work:INBOX:3"),
            MailCategory::Updates,
            "manual".to_owned(),
            false,
            1_750_000_001,
        )
        .await
        .unwrap();
    assert_eq!(m3.category, MailCategory::Updates);
    assert_eq!(m3.category_source, "manual");
    let pref_before = store
        .get_sender_preference("offers@brand.io".to_owned())
        .await
        .unwrap()
        .unwrap();
    assert_eq!(pref_before.default_category, None);

    // 2. Set msg 1 to Promotions with apply_to_sender = true
    let m1 = store
        .set_message_category(
            MessageId::new("work:INBOX:1"),
            MailCategory::Promotions,
            "manual".to_owned(),
            true,
            1_750_000_002,
        )
        .await
        .unwrap();
    assert_eq!(m1.category, MailCategory::Promotions);
    assert_eq!(m1.category_source, "manual");

    // Sender preference updated with default_category while preserving other fields
    let pref_after = store
        .get_sender_preference("offers@brand.io".to_owned())
        .await
        .unwrap()
        .unwrap();
    assert_eq!(pref_after.default_category, Some(MailCategory::Promotions));
    assert_eq!(pref_after.auto_translate, Some(true));
    assert_eq!(pref_after.display_mode.as_deref(), Some("bilingual"));
    assert_eq!(pref_after.engine.as_deref(), Some("ai"));
    assert_eq!(pref_after.force_light_paper, Some(true));
    assert_eq!(pref_after.updated_at_ts, 1_750_000_002);

    // Msg 2 (same sender, non-manual) retroactively updated to Promotions with source = sender_pref
    let m2 = store
        .get_message_summary(MessageId::new("work:INBOX:2"))
        .await
        .unwrap();
    assert_eq!(m2.category, MailCategory::Promotions);
    assert_eq!(m2.category_source, "sender_pref");

    // Msg 3 (same sender, manual) MUST retain its manual override
    let m3_after = store
        .get_message_summary(MessageId::new("work:INBOX:3"))
        .await
        .unwrap();
    assert_eq!(m3_after.category, MailCategory::Updates);
    assert_eq!(m3_after.category_source, "manual");

    // Msg 4 (different sender) untouched
    let m4 = store
        .get_message_summary(MessageId::new("work:INBOX:4"))
        .await
        .unwrap();
    assert_eq!(m4.category, MailCategory::Primary);
    assert_eq!(m4.category_source, "rule");

    // 3. Missing message returns NotFound
    let err = store
        .set_message_category(
            MessageId::new("work:INBOX:9999"),
            MailCategory::Primary,
            "manual".to_owned(),
            false,
            1_750_000_003,
        )
        .await
        .unwrap_err();
    assert!(matches!(err, StoreError::NotFound(_)));
}

#[tokio::test]
async fn backfill_mail_categories_if_needed_runs_once_and_skips_subsequent_opens() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = std::path::PathBuf::from(format!("/tmp/plume-bf-once-{short}"));
    std::fs::create_dir_all(&dir).unwrap();
    let db_path = dir.join("plume.db");

    {
        // Initial open creates schema + runs one-time backfill marker
        let store = Store::open(&db_path).unwrap();
        store.upsert_account(sample_account()).await.unwrap();
    }

    // Insert a raw legacy-style promo row directly without resetting the one-time marker
    {
        let conn = Connection::open(&db_path).unwrap();
        conn.execute(
            "INSERT INTO messages (id, account_id, folder_path, uid, thread_id, subject, from_name, from_addr, date_ts, snippet, mail_category, category_source)
             VALUES ('work:INBOX:900', 'work', 'INBOX', 900, 't900', 'Flash Sale: 60% OFF today', 'Shop', 'promo@shop.example', 2000, 'Coupon inside! Unsubscribe anytime.', 'primary', 'rule')",
            [],
        )
        .unwrap();
    }

    // Re-opening Store must NOT rescan all rows because the one-time backfill marker is already set
    let store2 = Store::open(&db_path).unwrap();
    let msg_after_reopen = store2
        .get_message_summary(MessageId::new("work:INBOX:900"))
        .await
        .unwrap();
    assert_eq!(
        msg_after_reopen.category,
        plume_core::MailCategory::Primary,
        "subsequent Store::open must skip redundant full-table backfill scan"
    );
    assert_eq!(
        store2.backfill_mail_categories_if_needed().await.unwrap(),
        0
    );

    // Explicit backfill_mail_categories() still runs unconditionally when requested
    let updated = store2.backfill_mail_categories().await.unwrap();
    assert_eq!(updated, 1);
    let msg_after_explicit = store2
        .get_message_summary(MessageId::new("work:INBOX:900"))
        .await
        .unwrap();
    assert_eq!(
        msg_after_explicit.category,
        plume_core::MailCategory::Promotions
    );

    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn update_message_otp_and_backfill_verification_codes_work_idempotently() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    upsert_account(&mut conn, &sample_account()).unwrap();

    let make_msg = |id: &str, uid: u32, subject: &str, text_body: &str, html_body: Option<&str>| {
        UpsertMessageInput {
            id: MessageId::new(id),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(uid),
            message_id_header: Some(format!("<{id}@example.com>")),
            thread_id: format!("thread-{id}"),
            in_reply_to: None,
            references: vec![],
            subject: subject.to_owned(),
            from_name: Some("Microsoft 帐户团队".to_owned()),
            from_addr: "account-security-noreply@accountprotection.microsoft.com".to_owned(),
            to: vec![EmailAddress::new(None, "me@qq.com")],
            cc: vec![],
            date_ts: 1_735_276_800 + i64::from(uid),
            snippet: text_body.chars().take(120).collect(),
            text_body: text_body.to_owned(),
            html_body: html_body.map(ToOwned::to_owned),
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: true,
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
        }
    };

    // Seed a historical Microsoft Chinese security code email that previously had otp_code = NULL & category = updates
    let hist_id = MessageId::new("qq:INBOX:101");
    upsert_message(
        &mut conn,
        &make_msg(
            "qq:INBOX:101",
            101,
            "个人 Microsoft 帐户安全代码",
            "请对个人 Microsoft 帐户使用以下安全代码。\n\n安全代码: 527695",
            None,
        ),
    )
    .unwrap();
    conn.execute(
        "UPDATE messages SET mail_category = 'updates', category_source = 'rule', needs_reply = 1 WHERE id = ?1",
        params![&hist_id.0],
    )
    .unwrap();

    // First backfill detects 527695, promotes category to primary, clears needs_reply
    let updated_first = backfill_verification_codes_if_needed(&mut conn).unwrap();
    assert_eq!(updated_first, 1);
    let summary = get_message_summary(&mut conn, &hist_id).unwrap();
    assert_eq!(summary.otp_code.as_deref(), Some("527695"));
    assert_eq!(summary.otp_service.as_deref(), Some("Microsoft 帐户团队"));
    assert_eq!(summary.category, MailCategory::Primary);
    assert!(!summary.needs_reply);

    // Second backfill_if_needed skips via kv_settings marker
    let updated_second = backfill_verification_codes_if_needed(&mut conn).unwrap();
    assert_eq!(updated_second, 0);

    // Direct update_message_otp promotes rule category but preserves manual category
    let manual_id = MessageId::new("qq:INBOX:102");
    upsert_message(
        &mut conn,
        &make_msg("qq:INBOX:102", 102, "Manual test", "Hello", None),
    )
    .unwrap();
    conn.execute(
        "UPDATE messages SET mail_category = 'updates', category_source = 'manual', needs_reply = 1 WHERE id = ?1",
        params![&manual_id.0],
    )
    .unwrap();

    let changed = update_message_otp(&mut conn, &manual_id, "849201", Some("Example")).unwrap();
    assert!(changed);
    let manual_summary = get_message_summary(&mut conn, &manual_id).unwrap();
    assert_eq!(manual_summary.otp_code.as_deref(), Some("849201"));
    assert_eq!(manual_summary.otp_service.as_deref(), Some("Example"));
    assert_eq!(manual_summary.category, MailCategory::Updates);
    assert!(!manual_summary.needs_reply);

    // Re-running update_message_otp when otp_code is already set is a no-op
    assert!(!update_message_otp(&mut conn, &manual_id, "999999", None).unwrap());
}
