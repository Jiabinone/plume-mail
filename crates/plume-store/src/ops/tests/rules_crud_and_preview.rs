use super::sample_account;
use crate::ops::*;
use crate::*;
use plume_core::*;

#[tokio::test]
async fn mail_rules_schema_v4_crud_validation_and_message_exists() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    // Schema version 4 must be recorded and initialize_schema must remain idempotent
    store
        .exec(|conn| {
            crate::schema::initialize_schema(conn)?;
            let has_v4: bool = conn.query_row(
                "SELECT EXISTS(SELECT 1 FROM schema_version WHERE version = 4)",
                [],
                |r| r.get::<_, i32>(0),
            )? != 0;
            assert!(has_v4, "schema_version 4 must be recorded");
            Ok(())
        })
        .await
        .unwrap();

    // message_exists returns false before insert, true after insert
    let mid = MessageId::new("work:INBOX:501");
    assert!(!store.message_exists(mid.clone()).await.unwrap());
    store
        .upsert_message(UpsertMessageInput {
            id: mid.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(501),
            message_id_header: Some("<m-501@example.com>".to_owned()),
            thread_id: "t-501".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Hello".to_owned(),
            from_name: Some("Bob".to_owned()),
            from_addr: "bob@example.com".to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts: 1_750_000_000,
            snippet: "Hi".to_owned(),
            text_body: "Hi".to_owned(),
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
            raw_size: 42,
        })
        .await
        .unwrap();
    assert!(store.message_exists(mid).await.unwrap());

    // Invalid rule rejected by upsert_mail_rule
    let bad_rule = MailRule {
        id: String::new(),
        name: "   ".to_owned(),
        enabled: true,
        account_id: None,
        match_mode: RuleMatchMode::All,
        conditions: vec![],
        actions: vec![],
        stop_processing: false,
        priority: 10,
        hit_count: 0,
        last_hit_ts: None,
        created_at_ts: 0,
        updated_at_ts: 0,
    };
    assert!(matches!(
        store.upsert_mail_rule(bad_rule, 1_750_000_010).await,
        Err(StoreError::InvalidState(_))
    ));

    // Create two rules with different priorities (empty id gets generated UUID)
    let r_low = store
        .upsert_mail_rule(
            MailRule {
                id: String::new(),
                name: "  Low Priority Rule  ".to_owned(),
                enabled: true,
                account_id: None,
                match_mode: RuleMatchMode::Any,
                conditions: vec![RuleCondition {
                    field: plume_core::RuleConditionField::Subject,
                    op: plume_core::RuleConditionOp::Contains,
                    value: "digest".to_owned(),
                }],
                actions: vec![RuleAction {
                    kind: RuleActionKind::MarkRead,
                    value: None,
                }],
                stop_processing: false,
                priority: 50,
                hit_count: 3,
                last_hit_ts: Some(1_749_999_000),
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_750_000_010,
        )
        .await
        .unwrap();
    assert!(!r_low.id.is_empty());
    assert_eq!(r_low.name, "Low Priority Rule");
    assert_eq!(r_low.created_at_ts, 1_750_000_010);

    let r_high = store
        .upsert_mail_rule(
            MailRule {
                id: "vip-stripe".to_owned(),
                name: "VIP Stripe".to_owned(),
                enabled: true,
                account_id: Some(AccountId::new("work")),
                match_mode: RuleMatchMode::All,
                conditions: vec![RuleCondition {
                    field: plume_core::RuleConditionField::FromDomain,
                    op: plume_core::RuleConditionOp::Equals,
                    value: "stripe.com".to_owned(),
                }],
                actions: vec![RuleAction {
                    kind: RuleActionKind::Star,
                    value: None,
                }],
                stop_processing: true,
                priority: 10,
                hit_count: 0,
                last_hit_ts: None,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_750_000_020,
        )
        .await
        .unwrap();

    // list_mail_rules returns priority ASC order
    let listed = store.list_mail_rules().await.unwrap();
    assert_eq!(listed.len(), 2);
    assert_eq!(listed[0].id, "vip-stripe");
    assert_eq!(listed[1].id, r_low.id);

    // Editing an existing rule preserves hit_count, last_hit_ts, and created_at_ts
    let mut edited = r_low.clone();
    edited.name = "Renamed Low Priority".to_owned();
    edited.hit_count = 0;
    edited.last_hit_ts = None;
    edited.created_at_ts = 0;
    let saved_edit = store.upsert_mail_rule(edited, 1_750_000_099).await.unwrap();
    assert_eq!(saved_edit.name, "Renamed Low Priority");
    assert_eq!(saved_edit.hit_count, 3);
    assert_eq!(saved_edit.last_hit_ts, Some(1_749_999_000));
    assert_eq!(saved_edit.created_at_ts, 1_750_000_010);
    assert_eq!(saved_edit.updated_at_ts, 1_750_000_099);

    let fetched = store.get_mail_rule(r_high.id.clone()).await.unwrap();
    assert_eq!(fetched.account_id, Some(AccountId::new("work")));
    assert!(fetched.stop_processing);

    // Delete works and returns false on second delete
    assert!(store.delete_mail_rule(r_high.id.clone()).await.unwrap());
    assert!(!store.delete_mail_rule(r_high.id.clone()).await.unwrap());
    assert!(matches!(
        store.get_mail_rule(r_high.id).await,
        Err(StoreError::NotFound(_))
    ));
}

#[tokio::test]
async fn preview_mail_rule_is_read_only_inbox_scoped_and_matches_body() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();
    let mut personal = sample_account();
    personal.id = AccountId::new("personal");
    personal.email = EmailAddress::new(Some("Alice".to_owned()), "alice@gmail.com");
    store.upsert_account(personal).await.unwrap();

    let mk = |account: &str,
              folder: &str,
              uid: u32,
              from: &str,
              subject: &str,
              snippet: &str,
              body: &str,
              date_ts: i64,
              is_draft: bool| UpsertMessageInput {
        id: MessageId::new(format!("{account}:{folder}:{uid}")),
        account_id: AccountId::new(account),
        folder_path: FolderPath::new(folder),
        uid: MessageUid(uid),
        message_id_header: Some(format!("<prev-{account}-{folder}-{uid}@ex.com>")),
        thread_id: format!("t-prev-{uid}"),
        in_reply_to: None,
        references: vec![],
        subject: subject.to_owned(),
        from_name: Some("Stripe".to_owned()),
        from_addr: from.to_owned(),
        to: vec![EmailAddress::new(None, "alice@example.com")],
        cc: vec![],
        date_ts,
        snippet: snippet.to_owned(),
        text_body: body.to_owned(),
        html_body: None,
        attachments: vec![],
        is_read: false,
        is_starred: false,
        is_draft,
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
        raw_size: 120,
    };

    // 2 matching work INBOX messages, 1 matching personal INBOX, plus non-Inbox & draft copies
    store
        .upsert_message(mk(
            "work",
            "INBOX",
            1,
            "billing@mail.stripe.com",
            "Invoice #1",
            "Short snippet",
            "Detailed invoice body contains secret-token-xyz",
            1000,
            false,
        ))
        .await
        .unwrap();
    store
        .upsert_message(mk(
            "work",
            "INBOX",
            2,
            "billing@stripe.com",
            "Invoice #2",
            "Short snippet",
            "Another invoice with secret-token-xyz",
            2000,
            false,
        ))
        .await
        .unwrap();
    store
        .upsert_message(mk(
            "personal",
            "INBOX",
            3,
            "billing@stripe.com",
            "Personal Invoice",
            "Short snippet",
            "Personal secret-token-xyz",
            3000,
            false,
        ))
        .await
        .unwrap();
    // Excluded: Archive, Trash, Sent, Draft in INBOX, and lookalike domain
    store
        .upsert_message(mk(
            "work",
            "Archive",
            4,
            "billing@stripe.com",
            "Archived Invoice",
            "Short",
            "secret-token-xyz",
            4000,
            false,
        ))
        .await
        .unwrap();
    store
        .upsert_message(mk(
            "work",
            "Trash",
            5,
            "billing@stripe.com",
            "Deleted Invoice",
            "Short",
            "secret-token-xyz",
            5000,
            false,
        ))
        .await
        .unwrap();
    store
        .upsert_message(mk(
            "work",
            "INBOX",
            6,
            "billing@stripe.com",
            "Draft Invoice",
            "Short",
            "secret-token-xyz",
            6000,
            true,
        ))
        .await
        .unwrap();
    store
        .upsert_message(mk(
            "work",
            "INBOX",
            7,
            "billing@evilstripe.com",
            "Spoof Invoice",
            "Short",
            "secret-token-xyz",
            7000,
            false,
        ))
        .await
        .unwrap();

    let saved = store
        .upsert_mail_rule(
            MailRule {
                id: "prev-rule".to_owned(),
                name: "Archive Stripe".to_owned(),
                enabled: true,
                account_id: None,
                match_mode: RuleMatchMode::All,
                conditions: vec![
                    RuleCondition {
                        field: plume_core::RuleConditionField::FromDomain,
                        op: plume_core::RuleConditionOp::Equals,
                        value: "stripe.com".to_owned(),
                    },
                    RuleCondition {
                        field: plume_core::RuleConditionField::Body,
                        op: plume_core::RuleConditionOp::Contains,
                        value: "secret-token-xyz".to_owned(),
                    },
                ],
                actions: vec![
                    RuleAction {
                        kind: RuleActionKind::Archive,
                        value: None,
                    },
                    RuleAction {
                        kind: RuleActionKind::MarkRead,
                        value: None,
                    },
                ],
                stop_processing: false,
                priority: 10,
                hit_count: 0,
                last_hit_ts: None,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_750_000_000,
        )
        .await
        .unwrap();

    // Preview across all accounts with limit = 2 -> matched_count = 3, samples = 2 newest
    let all_preview = store.preview_mail_rule(saved.clone(), 2).await.unwrap();
    assert_eq!(all_preview.matched_count, 3);
    assert_eq!(all_preview.samples.len(), 2);
    assert_eq!(
        all_preview.samples[0].id,
        MessageId::new("personal:INBOX:3")
    );
    assert_eq!(all_preview.samples[1].id, MessageId::new("work:INBOX:2"));

    // Account-scoped preview matches only work account (2 messages)
    let mut work_only = saved.clone();
    work_only.account_id = Some(AccountId::new("work"));
    let work_preview = store.preview_mail_rule(work_only, 10).await.unwrap();
    assert_eq!(work_preview.matched_count, 2);
    assert_eq!(work_preview.samples.len(), 2);

    // Strictly read-only: messages untouched and rule hit_count still 0
    let m1 = store
        .get_message_summary(MessageId::new("work:INBOX:1"))
        .await
        .unwrap();
    assert_eq!(m1.folder_path, FolderPath::new("INBOX"));
    assert!(!m1.is_read);
    let rule_after = store.get_mail_rule("prev-rule".to_owned()).await.unwrap();
    assert_eq!(rule_after.hit_count, 0);
    assert_eq!(rule_after.last_hit_ts, None);
}

#[tokio::test]
async fn apply_mail_rule_to_existing_handles_uid_collision_and_user_rule_category_precedence() {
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
            ],
        )
        .await
        .unwrap();

    let mk = |folder: &str, uid: u32, mid: &str, from: &str, subject: &str| UpsertMessageInput {
        id: MessageId::new(format!("work:{folder}:{uid}")),
        account_id: AccountId::new("work"),
        folder_path: FolderPath::new(folder),
        uid: MessageUid(uid),
        message_id_header: Some(mid.to_owned()),
        thread_id: format!("t-run-{uid}"),
        in_reply_to: None,
        references: vec![],
        subject: subject.to_owned(),
        from_name: Some("CI Bot".to_owned()),
        from_addr: from.to_owned(),
        to: vec![EmailAddress::new(None, "alice@example.com")],
        cc: vec![],
        date_ts: 1_750_000_000 + i64::from(uid),
        snippet: "Build notice".to_owned(),
        text_body: "Build notice".to_owned(),
        html_body: None,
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
        raw_size: 100,
    };

    // Pre-existing UNRELATED message in [Gmail]/All Mail with UID 42!
    store
        .upsert_message(mk(
            "[Gmail]/All Mail",
            42,
            "<unrelated-archive-42@example.com>",
            "ceo@company.com",
            "Board Deck — DO NOT DELETE",
        ))
        .await
        .unwrap();

    // Matching INBOX message ALSO has UID 42!
    store
        .upsert_message(mk(
            "INBOX",
            42,
            "<ci-build-42@github.com>",
            "notifications@github.com",
            "CI Run failed: main",
        ))
        .await
        .unwrap();

    // Second matching INBOX message with a MANUAL category override (must keep 'manual')
    let manual_msg_input = mk(
        "INBOX",
        43,
        "<ci-build-43@github.com>",
        "notifications@github.com",
        "CI Run failed: release",
    );
    store
        .upsert_message(manual_msg_input.clone())
        .await
        .unwrap();
    store
        .set_message_category(
            MessageId::new("work:INBOX:43"),
            MailCategory::Primary,
            "manual".to_owned(),
            false,
            1_750_000_010,
        )
        .await
        .unwrap();

    // Create a DISABLED rule (explicit Run Now still runs it)
    let rule = store
        .upsert_mail_rule(
            MailRule {
                id: "ci-cleanup".to_owned(),
                name: "Archive CI noise".to_owned(),
                enabled: false,
                account_id: Some(AccountId::new("work")),
                match_mode: RuleMatchMode::All,
                conditions: vec![RuleCondition {
                    field: plume_core::RuleConditionField::FromDomain,
                    op: plume_core::RuleConditionOp::Equals,
                    value: "github.com".to_owned(),
                }],
                actions: vec![
                    RuleAction {
                        kind: RuleActionKind::MarkRead,
                        value: None,
                    },
                    RuleAction {
                        kind: RuleActionKind::Star,
                        value: None,
                    },
                    RuleAction {
                        kind: RuleActionKind::SetCategory,
                        value: Some("newsletters".to_owned()),
                    },
                    RuleAction {
                        kind: RuleActionKind::Archive,
                        value: None,
                    },
                ],
                stop_processing: false,
                priority: 20,
                hit_count: 0,
                last_hit_ts: None,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_750_000_100,
        )
        .await
        .unwrap();

    let res = store
        .apply_mail_rule_to_existing(rule.id.clone(), 1_750_000_200)
        .await
        .unwrap();
    assert_eq!(res.matched_count, 2);
    assert_eq!(res.affected_message_ids.len(), 2);
    assert_eq!(res.affected_account_ids, vec![AccountId::new("work")]);
    assert_eq!(res.affected_messages.len(), 2);

    let info_42 = res
        .affected_messages
        .iter()
        .find(|m| m.message_id == MessageId::new("work:INBOX:42"))
        .expect("affected metadata for uid 42");
    assert_eq!(info_42.original_folder, FolderPath::new("INBOX"));
    assert_eq!(info_42.uid, MessageUid(42));
    assert!(info_42.marked_read);
    assert!(info_42.starred);
    assert_eq!(
        info_42.moved_to_folder,
        Some(FolderPath::new("[Gmail]/All Mail"))
    );
    assert_eq!(info_42.category_changed, Some(MailCategory::Newsletters));

    // Unrelated archived message with UID 42 MUST still exist intact!
    let unrelated = store
        .get_message_summary(MessageId::new("work:[Gmail]/All Mail:42"))
        .await
        .unwrap();
    assert_eq!(unrelated.subject, "Board Deck — DO NOT DELETE");
    assert_eq!(unrelated.uid, MessageUid(42));

    // Archived CI message 42 moved safely with reassigned UID, read+starred+user_rule category
    let moved_42 = store
        .get_message_summary(MessageId::new("work:INBOX:42"))
        .await
        .unwrap();
    assert_eq!(moved_42.folder_path, FolderPath::new("[Gmail]/All Mail"));
    assert_ne!(moved_42.uid, MessageUid(42));
    assert!(moved_42.is_read);
    assert!(moved_42.is_starred);
    assert!(!moved_42.needs_reply);
    assert_eq!(moved_42.category, MailCategory::Newsletters);
    assert_eq!(moved_42.category_source, "user_rule");

    // CI message 43 had 'manual' category -> preserved!
    let moved_43 = store
        .get_message_summary(MessageId::new("work:INBOX:43"))
        .await
        .unwrap();
    assert_eq!(moved_43.category, MailCategory::Primary);
    assert_eq!(moved_43.category_source, "manual");

    // Rule hit_count & last_hit_ts updated
    let updated_rule = store.get_mail_rule(rule.id).await.unwrap();
    assert_eq!(updated_rule.hit_count, 2);
    assert_eq!(updated_rule.last_hit_ts, Some(1_750_000_200));

    // Re-upserting a message with category_source = 'user_rule' preserves 'user_rule'
    let mut re_upsert = mk(
        "[Gmail]/All Mail",
        moved_42.uid.0,
        "<ci-build-42@github.com>",
        "notifications@github.com",
        "CI Run failed: main",
    );
    re_upsert.id = moved_42.id.clone();
    store.upsert_message(re_upsert).await.unwrap();
    let after_upsert = store
        .get_message_summary(moved_42.id.clone())
        .await
        .unwrap();
    assert_eq!(after_upsert.category, MailCategory::Newsletters);
    assert_eq!(after_upsert.category_source, "user_rule");

    // Backfill also preserves 'user_rule'
    store.backfill_mail_categories().await.unwrap();
    let after_backfill = store
        .get_message_summary(moved_42.id.clone())
        .await
        .unwrap();
    assert_eq!(after_backfill.category, MailCategory::Newsletters);
    assert_eq!(after_backfill.category_source, "user_rule");

    // Manual reclassification still beats 'user_rule'
    let after_manual = store
        .set_message_category(
            moved_42.id,
            MailCategory::Primary,
            "manual".to_owned(),
            false,
            1_750_000_300,
        )
        .await
        .unwrap();
    assert_eq!(after_manual.category, MailCategory::Primary);
    assert_eq!(after_manual.category_source, "manual");
}
