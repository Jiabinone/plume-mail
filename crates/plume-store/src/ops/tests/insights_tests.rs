#![forbid(unsafe_code)]

use super::{personal_account, sample_account};
use crate::{UpsertMessageInput, ops, schema};
use plume_core::{
    AccountId, EmailAddress, FolderInfo, FolderPath, INSIGHTS_TOP_SENDERS_LIMIT, MailCategory,
    MessageId, MessageUid, SpecialUse,
};
use rusqlite::Connection;

fn setup_conn() -> Connection {
    let mut conn = Connection::open_in_memory().unwrap();
    schema::initialize_schema(&conn).unwrap();
    ops::upsert_account(&mut conn, &sample_account()).unwrap();
    ops::upsert_account(&mut conn, &personal_account()).unwrap();
    ops::upsert_folders(
        &mut conn,
        &AccountId::new("work"),
        &[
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
                path: FolderPath::new("CustomBin"),
                display_name: "Bin".to_owned(),
                special_use: SpecialUse::Trash,
                unread_count: 0,
                total_count: 0,
            },
            FolderInfo {
                account_id: AccountId::new("work"),
                path: FolderPath::new("MyDrafts"),
                display_name: "Drafts".to_owned(),
                special_use: SpecialUse::Drafts,
                unread_count: 0,
                total_count: 0,
            },
        ],
    )
    .unwrap();
    conn
}

#[allow(clippy::too_many_arguments)]
fn insert_msg(
    conn: &mut Connection,
    id: &str,
    account_id: &str,
    folder_path: &str,
    uid: u32,
    from_name: Option<&str>,
    from_addr: &str,
    date_ts: i64,
    is_read: bool,
    is_starred: bool,
    is_draft: bool,
    needs_reply: bool,
    category: MailCategory,
) {
    let input = UpsertMessageInput {
        id: MessageId::new(id),
        account_id: AccountId::new(account_id),
        folder_path: FolderPath::new(folder_path),
        uid: MessageUid(uid),
        message_id_header: Some(format!("<{id}@example.com>")),
        thread_id: format!("thread-{id}"),
        in_reply_to: None,
        references: vec![],
        subject: format!("Subject {id}"),
        from_name: from_name.map(ToOwned::to_owned),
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
        is_draft,
        needs_reply,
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
        raw_size: 512,
    };
    ops::upsert_message(conn, &input).unwrap();
    ops::set_message_category(conn, &MessageId::new(id), category, "rule", false, date_ts).unwrap();
}

#[test]
fn empty_store_returns_zeroed_report_with_24_hourly_buckets() {
    let conn = setup_conn();
    let now_ts = 1_767_225_600; // 2026-01-01 00:00:00 UTC

    let report = ops::get_inbox_insights_at(&conn, 30, None, now_ts).unwrap();
    assert_eq!(report.overview.window_days, 30);
    assert_eq!(report.overview.total_received, 0);
    assert_eq!(report.overview.unread_count, 0);
    assert_eq!(report.overview.starred_count, 0);
    assert_eq!(report.overview.needs_reply_count, 0);
    assert_eq!(report.overview.read_rate_pct, 0.0);
    assert_eq!(report.overview.avg_per_day, 0.0);
    assert_eq!(report.overview.peak_hour_utc, None);
    assert!(report.daily_volume.is_empty());
    assert!(report.categories.is_empty());
    assert!(report.top_senders.is_empty());
    assert_eq!(report.hourly_distribution.len(), 24);
    assert!(report.hourly_distribution.iter().all(|b| b.count == 0));
}

#[test]
fn filters_window_excludes_drafts_and_trash_and_aggregates_metrics() {
    let mut conn = setup_conn();
    // 2026-01-20 15:00:00 UTC
    let now_ts: i64 = 1_768_921_200;
    let day = 86_400;

    // Included in 7d window (work account)
    insert_msg(
        &mut conn,
        "m1",
        "work",
        "INBOX",
        1,
        Some("Bob"),
        "Bob@Example.com",
        now_ts - 3600, // 14:00 UTC today
        true,
        true,
        false,
        false,
        MailCategory::Primary,
    );
    insert_msg(
        &mut conn,
        "m2",
        "work",
        "INBOX",
        2,
        Some("Bob Latest"),
        "bob@example.com",
        now_ts - 3500, // 14:01 UTC today
        false,
        false,
        false,
        true,
        MailCategory::Primary,
    );
    insert_msg(
        &mut conn,
        "m3",
        "work",
        "INBOX",
        3,
        Some("Digest"),
        "news@digest.io",
        now_ts - 2 * day - 3600, // 14:00 UTC 2 days ago
        false,
        false,
        false,
        false,
        MailCategory::Newsletters,
    );
    // Included in 7d window (personal account)
    insert_msg(
        &mut conn,
        "m4",
        "personal",
        "INBOX",
        4,
        Some("Deals"),
        "promo@shop.test",
        now_ts - 3 * day - 7200, // 13:00 UTC 3 days ago
        true,
        false,
        false,
        false,
        MailCategory::Promotions,
    );

    // Included in 30d window only (15 days ago)
    insert_msg(
        &mut conn,
        "m5",
        "work",
        "INBOX",
        5,
        Some("GitHub"),
        "noreply@github.com",
        now_ts - 15 * day,
        true,
        false,
        false,
        false,
        MailCategory::Updates,
    );

    // Excluded: outside 90d window (100 days ago)
    insert_msg(
        &mut conn,
        "m_old",
        "work",
        "INBOX",
        6,
        Some("Ancient"),
        "old@example.com",
        now_ts - 100 * day,
        true,
        false,
        false,
        false,
        MailCategory::Primary,
    );

    // Excluded: is_draft = true
    insert_msg(
        &mut conn,
        "m_draft_flag",
        "work",
        "INBOX",
        7,
        Some("Alice"),
        "alice@example.com",
        now_ts - 100,
        true,
        false,
        true,
        false,
        MailCategory::Primary,
    );

    // Excluded: special_use = trash
    insert_msg(
        &mut conn,
        "m_trash_special",
        "work",
        "CustomBin",
        8,
        Some("Spammer"),
        "spam@bad.test",
        now_ts - 100,
        false,
        false,
        false,
        false,
        MailCategory::Promotions,
    );

    // Excluded: special_use = drafts
    insert_msg(
        &mut conn,
        "m_draft_folder",
        "work",
        "MyDrafts",
        9,
        Some("Alice"),
        "alice@example.com",
        now_ts - 100,
        true,
        false,
        false,
        false,
        MailCategory::Primary,
    );

    // Excluded: folder path name matching trash/deleted
    insert_msg(
        &mut conn,
        "m_trash_name",
        "personal",
        "Trash",
        10,
        Some("Deleted"),
        "del@example.com",
        now_ts - 100,
        false,
        false,
        false,
        false,
        MailCategory::Primary,
    );

    // 7-day unified report
    let r7 = ops::get_inbox_insights_at(&conn, 7, None, now_ts).unwrap();
    assert_eq!(r7.overview.window_days, 7);
    assert_eq!(r7.overview.total_received, 4);
    assert_eq!(r7.overview.unread_count, 2);
    assert_eq!(r7.overview.starred_count, 1);
    assert_eq!(r7.overview.needs_reply_count, 1);
    assert_eq!(r7.overview.read_rate_pct, 50.0);
    assert_eq!(r7.overview.peak_hour_utc, Some(14));
    assert_eq!(r7.hourly_distribution.len(), 24);
    assert_eq!(r7.hourly_distribution[14].count, 3);
    assert_eq!(r7.hourly_distribution[13].count, 1);
    assert_eq!(
        r7.daily_volume.iter().map(|d| d.received).sum::<u64>(),
        r7.overview.total_received
    );
    assert_eq!(
        r7.daily_volume.iter().map(|d| d.unread).sum::<u64>(),
        r7.overview.unread_count
    );

    // Categories sorted by count DESC
    assert_eq!(r7.categories[0].category, "primary");
    assert_eq!(r7.categories[0].count, 2);
    assert_eq!(r7.categories[0].share_pct, 50.0);

    // Top sender is normalized bob@example.com with latest display name
    assert_eq!(r7.top_senders[0].sender_addr, "bob@example.com");
    assert_eq!(r7.top_senders[0].sender_name.as_deref(), Some("Bob Latest"));
    assert_eq!(r7.top_senders[0].total_count, 2);
    assert_eq!(r7.top_senders[0].unread_count, 1);
    assert_eq!(r7.top_senders[0].read_rate_pct, 50.0);

    // 30-day unified report includes m5
    let r30 = ops::get_inbox_insights_at(&conn, 30, None, now_ts).unwrap();
    assert_eq!(r30.overview.window_days, 30);
    assert_eq!(r30.overview.total_received, 5);

    // Account scoping: personal only has m4
    let r_personal =
        ops::get_inbox_insights_at(&conn, 30, Some(&AccountId::new("personal")), now_ts).unwrap();
    assert_eq!(r_personal.account_id, Some(AccountId::new("personal")));
    assert_eq!(r_personal.overview.total_received, 1);
    assert_eq!(r_personal.top_senders.len(), 1);
    assert_eq!(r_personal.top_senders[0].sender_addr, "promo@shop.test");
}

#[test]
fn top_senders_caps_at_eight_and_orders_by_total_then_unread() {
    let mut conn = setup_conn();
    let now_ts: i64 = 1_768_921_200;
    let mut uid = 1u32;

    // Create 10 distinct senders; sender 9 has 3 msgs (2 unread), sender 8 has 3 msgs (1 unread)
    for i in 0..10u32 {
        let count = if i >= 8 { 3 } else { 1 };
        for j in 0..count {
            let is_read = if i == 9 {
                j == 0 // 2 unread
            } else if i == 8 {
                j < 2 // 1 unread
            } else {
                true
            };
            insert_msg(
                &mut conn,
                &format!("s-{i}-{j}"),
                "work",
                "INBOX",
                uid,
                Some(&format!("Sender {i}")),
                &format!("sender{i}@example.com"),
                now_ts - i64::from(uid) * 60,
                is_read,
                false,
                false,
                false,
                MailCategory::Primary,
            );
            uid += 1;
        }
    }

    let report = ops::get_inbox_insights_at(&conn, 30, None, now_ts).unwrap();
    assert_eq!(report.top_senders.len(), INSIGHTS_TOP_SENDERS_LIMIT);
    assert_eq!(report.top_senders[0].sender_addr, "sender9@example.com");
    assert_eq!(report.top_senders[0].unread_count, 2);
    assert_eq!(report.top_senders[1].sender_addr, "sender8@example.com");
    assert_eq!(report.top_senders[1].unread_count, 1);
}
