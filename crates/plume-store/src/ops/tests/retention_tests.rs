use super::sample_account;
use crate::{Store, UpsertMessageInput};
use plume_core::{
    AccountId, EmailAddress, FolderInfo, FolderPath, MailCategory, MessageFlagsUpdate, MessageId,
    MessageUid, RetentionAction, RetentionPolicy, RetentionScope, SpecialUse,
};

async fn setup_store_with_folders() -> Store {
    let store = Store::open_in_memory().unwrap();
    let acct = sample_account();
    store.upsert_account(acct.clone()).await.unwrap();
    store
        .upsert_folders(
            acct.id.clone(),
            vec![
                FolderInfo {
                    account_id: acct.id.clone(),
                    path: FolderPath::new("INBOX"),
                    display_name: "Inbox".to_owned(),
                    special_use: SpecialUse::Inbox,
                    unread_count: 0,
                    total_count: 0,
                },
                FolderInfo {
                    account_id: acct.id.clone(),
                    path: FolderPath::new("Archive"),
                    display_name: "Archive".to_owned(),
                    special_use: SpecialUse::Archive,
                    unread_count: 0,
                    total_count: 0,
                },
                FolderInfo {
                    account_id: acct.id.clone(),
                    path: FolderPath::new("Trash"),
                    display_name: "Trash".to_owned(),
                    special_use: SpecialUse::Trash,
                    unread_count: 0,
                    total_count: 0,
                },
                FolderInfo {
                    account_id: acct.id.clone(),
                    path: FolderPath::new("Sent"),
                    display_name: "Sent".to_owned(),
                    special_use: SpecialUse::Sent,
                    unread_count: 0,
                    total_count: 0,
                },
                FolderInfo {
                    account_id: acct.id.clone(),
                    path: FolderPath::new("Drafts"),
                    display_name: "Drafts".to_owned(),
                    special_use: SpecialUse::Drafts,
                    unread_count: 0,
                    total_count: 0,
                },
            ],
        )
        .await
        .unwrap();
    store
}

#[allow(clippy::too_many_arguments)]
fn make_msg(
    id: &str,
    folder: &str,
    uid: u32,
    from_addr: &str,
    subject: &str,
    date_ts: i64,
    is_read: bool,
    is_starred: bool,
    otp_code: Option<&str>,
) -> UpsertMessageInput {
    UpsertMessageInput {
        id: MessageId::new(id),
        account_id: AccountId::new("work"),
        folder_path: FolderPath::new(folder),
        uid: MessageUid(uid),
        message_id_header: Some(format!("<{id}@example.com>")),
        thread_id: format!("thread-{id}"),
        in_reply_to: None,
        references: vec![],
        subject: subject.to_owned(),
        from_name: Some("Sender".to_owned()),
        from_addr: from_addr.to_owned(),
        to: vec![EmailAddress::new(None, "alice@example.com")],
        cc: vec![],
        date_ts,
        snippet: "snippet".to_owned(),
        text_body: "body".to_owned(),
        html_body: None,
        attachments: vec![],
        is_read,
        is_starred,
        is_draft: folder.eq_ignore_ascii_case("Drafts"),
        needs_reply: false,
        snooze_until_ts: None,
        follow_up_at_ts: None,
        otp_code: otp_code.map(ToOwned::to_owned),
        otp_service: otp_code.map(|_| "GitHub".to_owned()),
        is_automated: true,
        list_unsubscribe_url: None,
        list_unsubscribe_mailto: None,
        list_unsubscribe_post: false,
        authentication_results: None,
        reply_to: None,
        raw_size: 512,
    }
}

fn make_policy(
    id: &str,
    name: &str,
    scope: RetentionScope,
    older_than_days: u32,
    action: RetentionAction,
) -> RetentionPolicy {
    RetentionPolicy {
        id: id.to_owned(),
        name: name.to_owned(),
        enabled: true,
        scope,
        older_than_days,
        only_if_read: true,
        exclude_starred: true,
        exclude_pinned: true,
        exclude_vip: true,
        action,
        last_run_ts: None,
        last_matched_count: 0,
        created_at_ts: 0,
        updated_at_ts: 0,
    }
}

#[tokio::test]
async fn retention_policy_crud_and_validation() {
    let store = setup_store_with_folders().await;
    let now = 1_767_200_000;

    // Empty name rejected
    let invalid_name = make_policy("", "   ", RetentionScope::Otp, 1, RetentionAction::Trash);
    assert!(
        store
            .upsert_retention_policy_at(invalid_name, now)
            .await
            .is_err()
    );

    // Invalid sender domain rejected
    let invalid_domain = make_policy(
        "",
        "Bad Domain",
        RetentionScope::SenderDomain {
            domain: "not-a-domain".to_owned(),
        },
        7,
        RetentionAction::Archive,
    );
    assert!(
        store
            .upsert_retention_policy_at(invalid_domain, now)
            .await
            .is_err()
    );

    // Valid upsert normalizes domain & clamps days
    let p = make_policy(
        "",
        "  Vendor Alerts  ",
        RetentionScope::SenderDomain {
            domain: "  @Mail.Vendor.COM ".to_owned(),
        },
        999,
        RetentionAction::Archive,
    );
    let saved = store.upsert_retention_policy_at(p, now).await.unwrap();
    assert!(!saved.id.is_empty());
    assert_eq!(saved.name, "Vendor Alerts");
    assert_eq!(saved.older_than_days, 365);
    assert_eq!(
        saved.scope,
        RetentionScope::SenderDomain {
            domain: "mail.vendor.com".to_owned()
        }
    );

    let list = store.list_retention_policies().await.unwrap();
    assert_eq!(list.len(), 1);
    assert_eq!(list[0].id, saved.id);

    assert!(
        store
            .delete_retention_policy(saved.id.clone())
            .await
            .unwrap()
    );
    assert!(!store.delete_retention_policy(saved.id).await.unwrap());
    assert!(store.list_retention_policies().await.unwrap().is_empty());
}

#[tokio::test]
async fn retention_guardrails_protect_starred_pinned_vip_unread_and_non_inbox() {
    let store = setup_store_with_folders().await;
    let now = 1_767_200_000;
    let ten_days_ago = now - 10 * 86_400;

    // Mark VIP sender
    store
        .set_sender_vip("vip@promo.example".to_owned(), true, now)
        .await
        .unwrap();

    // 1. Eligible old read promotion in INBOX -> SHOULD match
    let eligible = make_msg(
        "m-eligible",
        "INBOX",
        1,
        "deals@promo.example",
        "Old read deal",
        ten_days_ago,
        true,
        false,
        None,
    );
    // 2. Unread old promotion -> protected by only_if_read
    let unread = make_msg(
        "m-unread",
        "INBOX",
        2,
        "deals@promo.example",
        "Unread deal",
        ten_days_ago,
        false,
        false,
        None,
    );
    // 3. Starred old promotion -> protected by exclude_starred
    let starred = make_msg(
        "m-starred",
        "INBOX",
        3,
        "deals@promo.example",
        "Starred deal",
        ten_days_ago,
        true,
        true,
        None,
    );
    // 4. Pinned old promotion -> protected by exclude_pinned
    let pinned = make_msg(
        "m-pinned",
        "INBOX",
        4,
        "deals@promo.example",
        "Pinned deal",
        ten_days_ago,
        true,
        false,
        None,
    );
    // 5. VIP old promotion -> protected by exclude_vip
    let vip = make_msg(
        "m-vip",
        "INBOX",
        5,
        "vip@promo.example",
        "VIP deal",
        ten_days_ago,
        true,
        false,
        None,
    );
    // 6. Fresh read promotion (2 days old) -> too new for 7-day policy
    let fresh = make_msg(
        "m-fresh",
        "INBOX",
        6,
        "deals@promo.example",
        "Fresh deal",
        now - 2 * 86_400,
        true,
        false,
        None,
    );
    // 7. Old read promotion already in Sent / Drafts / Archive / Trash -> never touched
    let in_sent = make_msg(
        "m-sent",
        "Sent",
        7,
        "deals@promo.example",
        "Sent deal",
        ten_days_ago,
        true,
        false,
        None,
    );
    let in_archive = make_msg(
        "m-archive",
        "Archive",
        8,
        "deals@promo.example",
        "Archived deal",
        ten_days_ago,
        true,
        false,
        None,
    );

    for m in [
        eligible, unread, starred, pinned, vip, fresh, in_sent, in_archive,
    ] {
        let mid = m.id.clone();
        store.upsert_message(m).await.unwrap();
        store
            .set_message_category(mid, MailCategory::Promotions, "rule".to_owned(), false, now)
            .await
            .unwrap();
    }

    // Pin m-pinned
    store
        .set_message_flags(
            MessageId::new("m-pinned"),
            MessageFlagsUpdate {
                pinned: Some(true),
                ..Default::default()
            },
        )
        .await
        .unwrap();

    let policy = store
        .upsert_retention_policy_at(
            make_policy(
                "pol-promo",
                "Read Promotions > 7d",
                RetentionScope::Promotions,
                7,
                RetentionAction::Archive,
            ),
            now,
        )
        .await
        .unwrap();

    // Preview is read-only and matches ONLY m-eligible
    let preview = store
        .preview_retention_policy(policy.id.clone(), now, 20)
        .await
        .unwrap();
    assert_eq!(preview.matched_count, 1);
    assert_eq!(preview.sample_messages.len(), 1);
    assert_eq!(preview.sample_messages[0].id.0, "m-eligible");

    // Verify preview did not mutate m-eligible
    let before = store
        .get_message_summary(MessageId::new("m-eligible"))
        .await
        .unwrap();
    assert_eq!(before.folder_path.as_str(), "INBOX");

    // Execute moves m-eligible to Archive and updates last_run_ts/last_matched_count
    let run = store
        .execute_retention_policy(policy.id.clone(), now)
        .await
        .unwrap();
    assert_eq!(run.affected_count, 1);
    assert_eq!(run.action, RetentionAction::Archive);
    assert_eq!(run.ran_at_ts, now);

    let after = store
        .get_message_summary(MessageId::new("m-eligible"))
        .await
        .unwrap();
    assert_eq!(after.folder_path.as_str(), "Archive");
    assert!(after.is_read);

    // All protected messages remain in INBOX
    for protected_id in ["m-unread", "m-starred", "m-pinned", "m-vip", "m-fresh"] {
        let msg = store
            .get_message_summary(MessageId::new(protected_id))
            .await
            .unwrap();
        assert_eq!(
            msg.folder_path.as_str(),
            "INBOX",
            "{protected_id} should remain in INBOX"
        );
    }

    let updated = store.list_retention_policies().await.unwrap();
    assert_eq!(updated[0].last_run_ts, Some(now));
    assert_eq!(updated[0].last_matched_count, 1);
}

#[tokio::test]
async fn retention_otp_trash_and_sender_domain_and_due_scheduler() {
    let store = setup_store_with_folders().await;
    let now = 1_767_200_000;

    // 25 aged OTP messages to verify preview sample cap at 20 while matched_count = 25
    for i in 0..25u32 {
        let msg = make_msg(
            &format!("otp-{i}"),
            "INBOX",
            100 + i,
            "noreply@github.com",
            &format!("Code #{i}"),
            now - 2 * 86_400 - i64::from(i) * 60,
            false,
            false,
            Some("123456"),
        );
        store.upsert_message(msg).await.unwrap();
    }

    // Sender domain messages: exact + subdomain + unrelated sibling
    let exact_domain = make_msg(
        "dom-exact",
        "INBOX",
        201,
        "alerts@alerts.example.com",
        "Exact domain",
        now - 5 * 86_400,
        true,
        false,
        None,
    );
    let sub_domain = make_msg(
        "dom-sub",
        "INBOX",
        202,
        "bot@mail.alerts.example.com",
        "Subdomain",
        now - 6 * 86_400,
        true,
        false,
        None,
    );
    let sibling_domain = make_msg(
        "dom-sibling",
        "INBOX",
        203,
        "bot@notalerts.example.com",
        "Sibling domain",
        now - 6 * 86_400,
        true,
        false,
        None,
    );
    for m in [exact_domain, sub_domain, sibling_domain] {
        store.upsert_message(m).await.unwrap();
    }

    let mut otp_policy = make_policy(
        "pol-otp",
        "Expired OTPs",
        RetentionScope::Otp,
        1,
        RetentionAction::Trash,
    );
    otp_policy.only_if_read = false;
    store
        .upsert_retention_policy_at(otp_policy, now)
        .await
        .unwrap();

    let mut dom_policy = make_policy(
        "pol-dom",
        "Alerts Domain",
        RetentionScope::SenderDomain {
            domain: "alerts.example.com".to_owned(),
        },
        3,
        RetentionAction::Archive,
    );
    dom_policy.enabled = false;
    store
        .upsert_retention_policy_at(dom_policy, now)
        .await
        .unwrap();

    // Preview OTP caps sample_messages at 20, ordered by date_ts ASC
    let otp_preview = store
        .preview_retention_policy("pol-otp".to_owned(), now, 50)
        .await
        .unwrap();
    assert_eq!(otp_preview.matched_count, 25);
    assert_eq!(otp_preview.sample_messages.len(), 20);
    assert!(
        otp_preview
            .sample_messages
            .windows(2)
            .all(|w| w[0].date_ts <= w[1].date_ts)
    );

    // Preview SenderDomain matches exact + sub, excludes sibling
    let dom_preview = store
        .preview_retention_policy("pol-dom".to_owned(), now, 20)
        .await
        .unwrap();
    assert_eq!(dom_preview.matched_count, 2);

    // execute_due_retention_policies only runs enabled policy (pol-otp), not disabled (pol-dom)
    let due_results = store
        .execute_due_retention_policies(now, 21_600)
        .await
        .unwrap();
    assert_eq!(due_results.len(), 1);
    assert_eq!(due_results[0].policy_id, "pol-otp");
    assert_eq!(due_results[0].affected_count, 25);
    assert_eq!(due_results[0].action, RetentionAction::Trash);

    let trashed = store
        .get_message_summary(MessageId::new("otp-0"))
        .await
        .unwrap();
    assert_eq!(trashed.folder_path.as_str(), "Trash");
    assert!(trashed.is_read);

    // Running again within min_interval_secs (6h) skips pol-otp
    let second_run = store
        .execute_due_retention_policies(now + 1800, 21_600)
        .await
        .unwrap();
    assert!(second_run.is_empty());

    // Running after min_interval_secs executes again (0 new matches)
    let third_run = store
        .execute_due_retention_policies(now + 21_600, 21_600)
        .await
        .unwrap();
    assert_eq!(third_run.len(), 1);
    assert_eq!(third_run[0].affected_count, 0);
}
