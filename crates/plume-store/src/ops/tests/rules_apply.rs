use super::sample_account;
use crate::ops::*;
use crate::*;
use plume_core::*;

#[tokio::test]
async fn apply_enabled_rules_to_message_respects_priority_category_chaining_and_stop_processing() {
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
                    path: FolderPath::new("Archive"),
                    display_name: "Archive".to_owned(),
                    special_use: SpecialUse::Archive,
                    unread_count: 0,
                    total_count: 0,
                },
            ],
        )
        .await
        .unwrap();

    // Incoming Stripe invoice initially classified as Updates by default triage
    let msg_id = MessageId::new("work:INBOX:701");
    store
        .upsert_message(UpsertMessageInput {
            id: msg_id.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(701),
            message_id_header: Some("<stripe-701@stripe.com>".to_owned()),
            thread_id: "t-701".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Invoice #701 — Payment Receipt".to_owned(),
            from_name: Some("Stripe Billing".to_owned()),
            from_addr: "billing@stripe.com".to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts: 1_750_100_000,
            snippet: "Your receipt".to_owned(),
            text_body: "Your Stripe invoice receipt is attached.".to_owned(),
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
            raw_size: 128,
        })
        .await
        .unwrap();
    assert_eq!(
        store
            .get_message_summary(msg_id.clone())
            .await
            .unwrap()
            .category,
        MailCategory::Updates
    );

    // Disabled rule with highest priority (0) -> must be skipped!
    store
        .upsert_mail_rule(
            MailRule {
                id: "r0-disabled".to_owned(),
                name: "Disabled archive".to_owned(),
                enabled: false,
                account_id: None,
                match_mode: RuleMatchMode::All,
                conditions: vec![RuleCondition {
                    field: plume_core::RuleConditionField::FromDomain,
                    op: plume_core::RuleConditionOp::Equals,
                    value: "stripe.com".to_owned(),
                }],
                actions: vec![RuleAction {
                    kind: RuleActionKind::Archive,
                    value: None,
                }],
                stop_processing: true,
                priority: 0,
                hit_count: 0,
                last_hit_ts: None,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_750_100_001,
        )
        .await
        .unwrap();

    // Rule 1 (priority 10): promotes Stripe invoices to Primary + needs_reply = true
    store
        .upsert_mail_rule(
            MailRule {
                id: "r1-promote".to_owned(),
                name: "Promote Stripe to Primary".to_owned(),
                enabled: true,
                account_id: None,
                match_mode: RuleMatchMode::All,
                conditions: vec![RuleCondition {
                    field: plume_core::RuleConditionField::FromDomain,
                    op: plume_core::RuleConditionOp::Equals,
                    value: "stripe.com".to_owned(),
                }],
                actions: vec![
                    RuleAction {
                        kind: RuleActionKind::SetCategory,
                        value: Some("primary".to_owned()),
                    },
                    RuleAction {
                        kind: RuleActionKind::MarkNeedsReply,
                        value: Some("true".to_owned()),
                    },
                ],
                stop_processing: false,
                priority: 10,
                hit_count: 0,
                last_hit_ts: None,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_750_100_002,
        )
        .await
        .unwrap();

    // Rule 2 (priority 20): matches newly updated Category == Primary -> Star + stop_processing!
    store
        .upsert_mail_rule(
            MailRule {
                id: "r2-star-stop".to_owned(),
                name: "Star Primary Invoices and Stop".to_owned(),
                enabled: true,
                account_id: None,
                match_mode: RuleMatchMode::All,
                conditions: vec![
                    RuleCondition {
                        field: plume_core::RuleConditionField::Category,
                        op: plume_core::RuleConditionOp::Is,
                        value: "primary".to_owned(),
                    },
                    RuleCondition {
                        field: plume_core::RuleConditionField::Subject,
                        op: plume_core::RuleConditionOp::Contains,
                        value: "invoice".to_owned(),
                    },
                ],
                actions: vec![RuleAction {
                    kind: RuleActionKind::Star,
                    value: None,
                }],
                stop_processing: true,
                priority: 20,
                hit_count: 0,
                last_hit_ts: None,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_750_100_003,
        )
        .await
        .unwrap();

    // Rule 3 (priority 30): broad cleanup rule that MUST be stopped by Rule 2
    store
        .upsert_mail_rule(
            MailRule {
                id: "r3-archive".to_owned(),
                name: "Archive all receipts".to_owned(),
                enabled: true,
                account_id: None,
                match_mode: RuleMatchMode::All,
                conditions: vec![RuleCondition {
                    field: plume_core::RuleConditionField::Subject,
                    op: plume_core::RuleConditionOp::Contains,
                    value: "receipt".to_owned(),
                }],
                actions: vec![
                    RuleAction {
                        kind: RuleActionKind::MarkRead,
                        value: None,
                    },
                    RuleAction {
                        kind: RuleActionKind::Archive,
                        value: None,
                    },
                ],
                stop_processing: false,
                priority: 30,
                hit_count: 0,
                last_hit_ts: None,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_750_100_004,
        )
        .await
        .unwrap();

    let res = store
        .apply_enabled_rules_to_message(msg_id.clone(), 1_750_100_500)
        .await
        .unwrap();
    assert_eq!(res.matched_rule_ids, vec!["r1-promote", "r2-star-stop"]);
    assert!(res.starred);
    assert!(!res.marked_read);
    assert!(!res.archived_or_moved);
    assert_eq!(res.target_folder, None);
    assert_eq!(res.category_changed, Some(MailCategory::Primary));
    assert_eq!(res.needs_reply_changed, Some(true));
    assert!(res.applied_delta().starred);

    let updated = store.get_message_summary(msg_id).await.unwrap();
    assert_eq!(updated.folder_path, FolderPath::new("INBOX"));
    assert!(updated.is_starred);
    assert!(!updated.is_read);
    assert!(updated.needs_reply);
    assert_eq!(updated.category, MailCategory::Primary);
    assert_eq!(updated.category_source, "user_rule");

    // Hit counters updated only on matched rules
    assert_eq!(
        store
            .get_mail_rule("r0-disabled".to_owned())
            .await
            .unwrap()
            .hit_count,
        0
    );
    assert_eq!(
        store
            .get_mail_rule("r1-promote".to_owned())
            .await
            .unwrap()
            .hit_count,
        1
    );
    assert_eq!(
        store
            .get_mail_rule("r1-promote".to_owned())
            .await
            .unwrap()
            .last_hit_ts,
        Some(1_750_100_500)
    );
    assert_eq!(
        store
            .get_mail_rule("r2-star-stop".to_owned())
            .await
            .unwrap()
            .hit_count,
        1
    );
    assert_eq!(
        store
            .get_mail_rule("r3-archive".to_owned())
            .await
            .unwrap()
            .hit_count,
        0
    );

    // A non-Stripe receipt skips r1 & r2 and matches r3 (Archive + MarkRead)
    let msg2_id = MessageId::new("work:INBOX:702");
    store
        .upsert_message(UpsertMessageInput {
            id: msg2_id.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(702),
            message_id_header: Some("<other-702@shop.io>".to_owned()),
            thread_id: "t-702".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Your Receipt #99".to_owned(),
            from_name: Some("Shop".to_owned()),
            from_addr: "billing@shop.io".to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts: 1_750_100_600,
            snippet: "Receipt".to_owned(),
            text_body: "Receipt".to_owned(),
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
            raw_size: 64,
        })
        .await
        .unwrap();

    let res2 = store
        .apply_enabled_rules_to_message(msg2_id.clone(), 1_750_100_700)
        .await
        .unwrap();
    assert_eq!(res2.matched_rule_ids, vec!["r3-archive"]);
    assert!(res2.marked_read);
    assert!(res2.archived_or_moved);
    assert_eq!(res2.target_folder, Some(FolderPath::new("Archive")));

    let msg2_after = store.get_message_summary(msg2_id).await.unwrap();
    assert_eq!(msg2_after.folder_path, FolderPath::new("Archive"));
    assert!(msg2_after.is_read);
    assert_eq!(
        store
            .get_mail_rule("r3-archive".to_owned())
            .await
            .unwrap()
            .hit_count,
        1
    );

    // Missing message returns NotFound
    assert!(matches!(
        store
            .apply_enabled_rules_to_message(MessageId::new("work:INBOX:9999"), 1_750_100_800)
            .await,
        Err(StoreError::NotFound(_))
    ));
}

#[tokio::test]
async fn move_to_folder_resolves_special_use_and_treats_inbox_case_alias_as_noop() {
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

    let msg_archive = MessageId::new("work:INBOX:801");
    store
        .upsert_message(UpsertMessageInput {
            id: msg_archive.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(801),
            message_id_header: Some("<gmail-801@stripe.com>".to_owned()),
            thread_id: "t-801".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Archive me via MoveToFolder".to_owned(),
            from_name: Some("Stripe".to_owned()),
            from_addr: "billing@stripe.com".to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts: 1_750_200_000,
            snippet: "receipt".to_owned(),
            text_body: "receipt".to_owned(),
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
            raw_size: 100,
        })
        .await
        .unwrap();

    // Rule uses MoveToFolder("Archive") -> must resolve to "[Gmail]/All Mail" locally!
    store
        .upsert_mail_rule(
            MailRule {
                id: "r-move-archive".to_owned(),
                name: "Move Stripe to Archive".to_owned(),
                enabled: true,
                account_id: Some(AccountId::new("work")),
                match_mode: RuleMatchMode::All,
                conditions: vec![RuleCondition {
                    field: plume_core::RuleConditionField::FromDomain,
                    op: plume_core::RuleConditionOp::Equals,
                    value: "stripe.com".to_owned(),
                }],
                actions: vec![RuleAction {
                    kind: RuleActionKind::MoveToFolder,
                    value: Some("Archive".to_owned()),
                }],
                stop_processing: false,
                priority: 1,
                hit_count: 0,
                last_hit_ts: None,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_750_200_001,
        )
        .await
        .unwrap();

    let res = store
        .apply_enabled_rules_to_message(msg_archive.clone(), 1_750_200_010)
        .await
        .unwrap();
    assert!(res.archived_or_moved);
    assert_eq!(res.target_folder, Some(FolderPath::new("[Gmail]/All Mail")));
    let after = store.get_message_summary(msg_archive).await.unwrap();
    assert_eq!(after.folder_path, FolderPath::new("[Gmail]/All Mail"));

    // Now test MoveToFolder("inbox") on an "INBOX" message -> MUST be treated as a no-op!
    let msg_noop = MessageId::new("work:INBOX:802");
    store
        .upsert_message(UpsertMessageInput {
            id: msg_noop.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(802),
            message_id_header: Some("<noop-802@acme.io>".to_owned()),
            thread_id: "t-802".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Stay in Inbox".to_owned(),
            from_name: Some("Acme".to_owned()),
            from_addr: "hello@acme.io".to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts: 1_750_200_005,
            snippet: "hello".to_owned(),
            text_body: "hello".to_owned(),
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
        })
        .await
        .unwrap();

    store
        .upsert_mail_rule(
            MailRule {
                id: "r-move-inbox".to_owned(),
                name: "Move Acme to lowercase inbox".to_owned(),
                enabled: true,
                account_id: Some(AccountId::new("work")),
                match_mode: RuleMatchMode::All,
                conditions: vec![RuleCondition {
                    field: plume_core::RuleConditionField::FromDomain,
                    op: plume_core::RuleConditionOp::Equals,
                    value: "acme.io".to_owned(),
                }],
                actions: vec![RuleAction {
                    kind: RuleActionKind::MoveToFolder,
                    value: Some("inbox".to_owned()),
                }],
                stop_processing: false,
                priority: 2,
                hit_count: 0,
                last_hit_ts: None,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_750_200_002,
        )
        .await
        .unwrap();

    let noop_res = store
        .apply_enabled_rules_to_message(msg_noop.clone(), 1_750_200_020)
        .await
        .unwrap();
    assert_eq!(noop_res.matched_rule_ids, vec!["r-move-inbox"]);
    assert!(
        !noop_res.archived_or_moved,
        "moving INBOX -> inbox must be a no-op"
    );
    assert_eq!(noop_res.target_folder, None);
    let noop_after = store.get_message_summary(msg_noop).await.unwrap();
    assert_eq!(noop_after.folder_path, FolderPath::new("INBOX"));
}

#[tokio::test]
async fn rules_skip_drafts_and_snoozed_inbox_messages() {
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
                FolderInfo {
                    account_id: AccountId::new("work"),
                    path: FolderPath::new("Archive"),
                    display_name: "Archive".to_owned(),
                    special_use: SpecialUse::Archive,
                    unread_count: 0,
                    total_count: 0,
                },
            ],
        )
        .await
        .unwrap();

    // Draft message in INBOX (is_draft = true)
    let draft_id = MessageId::new("work:INBOX:810");
    store
        .upsert_message(UpsertMessageInput {
            id: draft_id.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(810),
            message_id_header: Some("<draft-810@work.io>".to_owned()),
            thread_id: "t-810".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Draft Invoice Note".to_owned(),
            from_name: Some("Me".to_owned()),
            from_addr: "alice@example.com".to_owned(),
            to: vec![EmailAddress::new(None, "bob@example.com")],
            cc: vec![],
            date_ts: 1_750_300_000,
            snippet: "draft".to_owned(),
            text_body: "draft".to_owned(),
            html_body: None,
            attachments: vec![],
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

    // Snoozed message in INBOX (snooze_until_ts = Some(...))
    let snoozed_id = MessageId::new("work:INBOX:811");
    store
        .upsert_message(UpsertMessageInput {
            id: snoozed_id.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(811),
            message_id_header: Some("<snoozed-811@work.io>".to_owned()),
            thread_id: "t-811".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Snoozed Invoice Reminder".to_owned(),
            from_name: Some("Billing".to_owned()),
            from_addr: "billing@vendor.io".to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts: 1_750_300_005,
            snippet: "snoozed".to_owned(),
            text_body: "snoozed".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: Some(1_750_900_000),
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

    let rule = store
        .upsert_mail_rule(
            MailRule {
                id: "r-invoice-archive".to_owned(),
                name: "Archive all invoices".to_owned(),
                enabled: true,
                account_id: None,
                match_mode: RuleMatchMode::All,
                conditions: vec![RuleCondition {
                    field: plume_core::RuleConditionField::Subject,
                    op: plume_core::RuleConditionOp::Contains,
                    value: "Invoice".to_owned(),
                }],
                actions: vec![
                    RuleAction {
                        kind: RuleActionKind::Star,
                        value: None,
                    },
                    RuleAction {
                        kind: RuleActionKind::Archive,
                        value: None,
                    },
                ],
                stop_processing: false,
                priority: 1,
                hit_count: 0,
                last_hit_ts: None,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_750_300_010,
        )
        .await
        .unwrap();

    // 1. Draft in INBOX must be ignored by apply_enabled_rules_to_message
    let draft_res = store
        .apply_enabled_rules_to_message(draft_id.clone(), 1_750_300_020)
        .await
        .unwrap();
    assert!(draft_res.matched_rule_ids.is_empty());
    assert!(!draft_res.archived_or_moved);
    let draft_after = store.get_message_summary(draft_id).await.unwrap();
    assert_eq!(draft_after.folder_path, FolderPath::new("INBOX"));
    assert!(!draft_after.is_starred);

    // 2. Snoozed message in INBOX must be excluded from preview and retroactive apply
    let preview = store.preview_mail_rule(rule.clone(), 10).await.unwrap();
    assert_eq!(preview.matched_count, 0);
    let run_res = store
        .apply_mail_rule_to_existing(rule.id.clone(), 1_750_300_030)
        .await
        .unwrap();
    assert_eq!(run_res.matched_count, 0);
    let snoozed_after = store.get_message_summary(snoozed_id).await.unwrap();
    assert_eq!(snoozed_after.folder_path, FolderPath::new("INBOX"));
    assert_eq!(snoozed_after.snooze_until_ts, Some(1_750_900_000));
    assert!(!snoozed_after.is_starred);
    assert_eq!(store.get_mail_rule(rule.id).await.unwrap().hit_count, 0);
}
