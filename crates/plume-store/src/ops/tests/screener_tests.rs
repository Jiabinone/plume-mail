use super::{make_attachment_msg, sample_account};
use crate::Store;
use plume_core::{
    AccountId, EmailAddress, FolderInfo, FolderPath, MailCategory, MessageId, ScreenerDecision,
    SendRequest, SpecialUse,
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
                    path: FolderPath::new("Sent"),
                    display_name: "Sent".to_owned(),
                    special_use: SpecialUse::Sent,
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
            ],
        )
        .await
        .unwrap();
    store
}

#[tokio::test]
async fn screener_filters_vip_own_account_replied_outbox_and_non_inbox() {
    let store = setup_store_with_folders().await;

    // 1. Valid first-time sender (2 messages)
    let mut m1 = make_attachment_msg(
        "m-new-1",
        "work",
        "INBOX",
        1,
        "First cold email",
        Some("Jordan Sales"),
        "Jordan@ColdPitch.io",
        1_000,
        false,
        vec![],
    );
    m1.snippet = "Older snippet".to_owned();
    m1.is_read = false;
    store.upsert_message(m1).await.unwrap();

    let mut m2 = make_attachment_msg(
        "m-new-2",
        "work",
        "INBOX",
        2,
        "Follow-up pitch",
        Some("Jordan Sales"),
        "jordan@coldpitch.io",
        2_000,
        false,
        vec![],
    );
    m2.snippet = "Latest snippet".to_owned();
    m2.is_read = false;
    store.upsert_message(m2).await.unwrap();

    // 2. VIP sender -> excluded
    let vip_msg = make_attachment_msg(
        "m-vip",
        "work",
        "INBOX",
        3,
        "VIP Note",
        Some("Boss"),
        "boss@vip.example",
        2_500,
        false,
        vec![],
    );
    store.upsert_message(vip_msg).await.unwrap();
    store
        .set_sender_vip("boss@vip.example".to_owned(), true, 2_600)
        .await
        .unwrap();

    // 3. Own account address -> excluded
    let own_msg = make_attachment_msg(
        "m-own",
        "work",
        "INBOX",
        4,
        "Note to self",
        Some("Alice"),
        "alice@example.com",
        2_700,
        false,
        vec![],
    );
    store.upsert_message(own_msg).await.unwrap();

    // 4. Sender we previously sent to in Sent folder -> excluded
    let replied_inbox = make_attachment_msg(
        "m-replied-in",
        "work",
        "INBOX",
        5,
        "Re: Project",
        Some("Partner"),
        "partner@trusted.dev",
        2_800,
        false,
        vec![],
    );
    store.upsert_message(replied_inbox).await.unwrap();

    let mut sent_msg = make_attachment_msg(
        "m-sent-1",
        "work",
        "Sent",
        10,
        "Project",
        Some("Alice"),
        "alice@example.com",
        1_500,
        false,
        vec![],
    );
    sent_msg.to = vec![EmailAddress::new(
        Some("Partner".to_owned()),
        "partner@trusted.dev",
    )];
    store.upsert_message(sent_msg).await.unwrap();

    // 5. Sender we queued an email to in outbox -> excluded
    let outbox_sender = make_attachment_msg(
        "m-outbox-in",
        "work",
        "INBOX",
        6,
        "Hello",
        Some("Queued Friend"),
        "friend@outbox.dev",
        2_900,
        false,
        vec![],
    );
    store.upsert_message(outbox_sender).await.unwrap();
    store
        .enqueue_outbox(
            SendRequest {
                account_id: AccountId::new("work"),
                idempotency_key: "outbox-1".to_owned(),
                to: vec![EmailAddress::new(None, "friend@outbox.dev")],
                cc: vec![],
                bcc: vec![],
                subject: "Re: Hello".to_owned(),
                text_body: "Hi".to_owned(),
                html_body: None,
                in_reply_to: None,
                references: vec![],
                attachments: vec![],
                undo_window_secs: None,
                send_at_ts: Some(9_999_999),
                follow_up_after_secs: None,
                draft_uid: None,
                auto_submitted: None,
            },
            3_000,
            5,
        )
        .await
        .unwrap();

    // 6. Trash message -> excluded
    let trash_msg = make_attachment_msg(
        "m-trash",
        "work",
        "Trash",
        7,
        "Deleted promo",
        Some("Spammer"),
        "spam@trash.example",
        3_100,
        false,
        vec![],
    );
    store.upsert_message(trash_msg).await.unwrap();

    let pending = store.list_pending_screener_candidates(50).await.unwrap();
    assert_eq!(pending.len(), 1);
    let cand = &pending[0];
    assert_eq!(cand.sender_address, "jordan@coldpitch.io");
    assert_eq!(cand.display_name, "Jordan Sales");
    assert_eq!(cand.domain, "coldpitch.io");
    assert_eq!(cand.message_count, 2);
    assert_eq!(cand.latest_message_id, "m-new-2");
    assert_eq!(cand.latest_subject, "Follow-up pitch");
    assert_eq!(cand.latest_snippet, "Latest snippet");
    assert_eq!(cand.latest_received_at, 2_000);

    let summary = store.screener_summary().await.unwrap();
    assert_eq!(summary.pending_count, 1);
    assert_eq!(summary.approved_primary_count, 0);
    assert_eq!(summary.approved_feed_count, 0);
    assert_eq!(summary.screened_out_count, 0);
}

#[tokio::test]
async fn screener_decisions_apply_side_effects_and_reset_restores_pending() {
    let store = setup_store_with_folders().await;

    let mut m_primary = make_attachment_msg(
        "m-prim",
        "work",
        "INBOX",
        101,
        "Recruiter outreach",
        Some("Sam Recruiter"),
        "sam@talent.dev",
        5_000,
        false,
        vec![],
    );
    m_primary.is_read = false;
    store.upsert_message(m_primary).await.unwrap();

    let mut m_feed = make_attachment_msg(
        "m-feed",
        "work",
        "INBOX",
        102,
        "Rust Weekly Digest",
        Some("Rust Digest"),
        "news@rustdigest.io",
        4_000,
        false,
        vec![],
    );
    m_feed.is_read = false;
    store.upsert_message(m_feed).await.unwrap();

    let mut m_out = make_attachment_msg(
        "m-out",
        "work",
        "INBOX",
        103,
        "Buy 10x Leads Now",
        Some("Cold SDR"),
        "sdr@growthblast.biz",
        3_000,
        false,
        vec![],
    );
    m_out.is_read = false;
    store.upsert_message(m_out).await.unwrap();

    // 1. Approve Primary
    let res_primary = store
        .apply_screener_decision(
            "sam@talent.dev".to_owned(),
            "Sam Recruiter".to_owned(),
            ScreenerDecision::ApprovedPrimary,
            Some(6_000),
        )
        .await
        .unwrap();
    assert_eq!(res_primary.affected_messages, 1);
    assert_eq!(res_primary.summary.pending_count, 2);
    assert_eq!(res_primary.summary.approved_primary_count, 1);
    let pref_prim = store
        .get_sender_preference("sam@talent.dev".to_owned())
        .await
        .unwrap()
        .unwrap();
    assert_eq!(pref_prim.default_category, Some(MailCategory::Primary));
    let sum_prim = store
        .get_message_summary(MessageId::new("m-prim"))
        .await
        .unwrap();
    assert_eq!(sum_prim.category, MailCategory::Primary);

    // 2. Approve Feed
    let res_feed = store
        .apply_screener_decision(
            "news@rustdigest.io".to_owned(),
            "Rust Digest".to_owned(),
            ScreenerDecision::ApprovedFeed,
            Some(6_100),
        )
        .await
        .unwrap();
    assert_eq!(res_feed.affected_messages, 1);
    assert_eq!(res_feed.summary.pending_count, 1);
    assert_eq!(res_feed.summary.approved_feed_count, 1);
    let pref_feed = store
        .get_sender_preference("news@rustdigest.io".to_owned())
        .await
        .unwrap()
        .unwrap();
    assert_eq!(pref_feed.default_category, Some(MailCategory::Newsletters));
    let sum_feed = store
        .get_message_summary(MessageId::new("m-feed"))
        .await
        .unwrap();
    assert_eq!(sum_feed.category, MailCategory::Newsletters);

    // 3. Screen Out -> marks read & archives out of INBOX
    let res_out = store
        .apply_screener_decision(
            "sdr@growthblast.biz".to_owned(),
            "Cold SDR".to_owned(),
            ScreenerDecision::ScreenedOut,
            Some(6_200),
        )
        .await
        .unwrap();
    assert_eq!(res_out.affected_messages, 1);
    assert_eq!(res_out.summary.pending_count, 0);
    assert_eq!(res_out.summary.screened_out_count, 1);
    let sum_out = store
        .get_message_summary(MessageId::new("m-out"))
        .await
        .unwrap();
    assert!(sum_out.is_read);
    assert_eq!(sum_out.folder_path.as_str(), "Archive");

    // 4. List decisions ordered by decided_at DESC
    let decisions = store.list_screener_decisions(20).await.unwrap();
    assert_eq!(decisions.len(), 3);
    assert_eq!(decisions[0].sender_address, "sdr@growthblast.biz");
    assert_eq!(decisions[1].sender_address, "news@rustdigest.io");
    assert_eq!(decisions[2].sender_address, "sam@talent.dev");

    // 5. Reset restores sender to pending (for one still in INBOX)
    let (removed, summary_after_reset) = store
        .reset_screener_decision("sam@talent.dev".to_owned())
        .await
        .unwrap();
    assert!(removed);
    assert_eq!(summary_after_reset.pending_count, 1);
    assert_eq!(summary_after_reset.approved_primary_count, 0);
    let pending_after = store.list_pending_screener_candidates(20).await.unwrap();
    assert_eq!(pending_after.len(), 1);
    assert_eq!(pending_after[0].sender_address, "sam@talent.dev");
}
