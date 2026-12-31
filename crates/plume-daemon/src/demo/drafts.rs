use plume_core::{AccountId, EmailAddress, FolderPath, MessageId, MessageUid};
use plume_store::UpsertMessageInput;

const SECONDS_PER_DAY: i64 = 86_400;

pub(super) fn build_demo_draft_messages(now: i64) -> Vec<UpsertMessageInput> {
    vec![
        UpsertMessageInput {
            id: MessageId::new("work:Drafts:206"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("Drafts"),
            uid: MessageUid(206),
            message_id_header: Some("<draft-206@studio.example.com>".to_owned()),
            thread_id: "thread-draft-206".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Q1 Engineering Sync — Follow-up & Action Items".to_owned(),
            from_name: Some("Jiabin Feng".to_owned()),
            from_addr: "jiabin@studio.example.com".to_owned(),
            to: vec![EmailAddress::new(
                Some("Lin Zhiyao".to_owned()),
                "zhiyao@studio.example.com",
            )],
            cc: vec![],
            date_ts: now - 1_800,
            snippet: "Thanks for the architecture walkthrough today. Attaching the Rust WAL benchmark numbers and next sprint milestones.".to_owned(),
            text_body: "Hi Zhiyao,\n\nThanks for the architecture walkthrough today.\n\nNext steps:\n1. Finalize SQLite WAL checkpoint cadence\n2. Ship Drafts Readiness & Stale Triage Bar\n3. Run release gate before Friday freeze.\n\nBest,\nJiabin".to_owned(),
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
            raw_size: 760,
        },
        UpsertMessageInput {
            id: MessageId::new("gmail:Drafts:207"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("Drafts"),
            uid: MessageUid(207),
            message_id_header: Some("<draft-207@gmail.com>".to_owned()),
            thread_id: "thread-draft-207".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "(No Subject)".to_owned(),
            from_name: Some("Jiabin".to_owned()),
            from_addr: "jiabin@gmail.com".to_owned(),
            to: vec![],
            cc: vec![],
            date_ts: now - 900,
            snippet: "TODO: confirm flight NH860 seat assignment and attach hotel invoice PDF before sending to finance.".to_owned(),
            text_body: "TODO: confirm flight NH860 seat assignment and attach hotel invoice PDF before sending to finance.".to_owned(),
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
            raw_size: 420,
        },
        UpsertMessageInput {
            id: MessageId::new("work:Drafts:208"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("Drafts"),
            uid: MessageUid(208),
            message_id_header: Some("<draft-208@studio.example.com>".to_owned()),
            thread_id: "thread-draft-208".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Cloud GPU Vendor Quote Comparison".to_owned(),
            from_name: Some("Jiabin Feng".to_owned()),
            from_addr: "jiabin@studio.example.com".to_owned(),
            to: vec![EmailAddress::new(
                Some("Ops Team".to_owned()),
                "ops@studio.example.com",
            )],
            cc: vec![],
            date_ts: now - 10 * SECONDS_PER_DAY,
            snippet: "Initial quote comparison from two providers; still waiting on annual commit discount tier.".to_owned(),
            text_body: "Initial quote comparison from two providers; still waiting on annual commit discount tier before circulating.".to_owned(),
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
            raw_size: 540,
        },
        UpsertMessageInput {
            id: MessageId::new("gmail:Drafts:209"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("Drafts"),
            uid: MessageUid(209),
            message_id_header: Some("<draft-209@gmail.com>".to_owned()),
            thread_id: "thread-draft-209".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Kyoto Autumn Trip Rough Itinerary".to_owned(),
            from_name: Some("Jiabin".to_owned()),
            from_addr: "jiabin@gmail.com".to_owned(),
            to: vec![EmailAddress::new(
                Some("Alex Chen".to_owned()),
                "alex.chen@gmail.com",
            )],
            cc: vec![],
            date_ts: now - 19 * SECONDS_PER_DAY,
            snippet: "Day 1: Arashiyama morning walk. Day 2: Uji tea tasting and Fushimi Inari.".to_owned(),
            text_body: "Day 1: Arashiyama morning walk.\nDay 2: Uji tea tasting and Fushimi Inari.\nLet me know if these dates still work.".to_owned(),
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
            raw_size: 510,
        },
    ]
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::demo::seed_demo_data;
    use plume_core::SmartFolder;
    use plume_store::{ListMessagesQuery, Store};

    #[test]
    fn demo_drafts_cover_ready_needs_attention_and_stale_states() {
        let now = 1_767_000_000;
        let drafts = build_demo_draft_messages(now);
        assert_eq!(drafts.len(), 4);
        assert!(
            drafts
                .iter()
                .all(|d| d.is_draft && d.folder_path.as_str() == "Drafts")
        );

        let stale_count = drafts
            .iter()
            .filter(|d| now - d.date_ts >= 7 * SECONDS_PER_DAY)
            .count();
        let missing_subject_count = drafts
            .iter()
            .filter(|d| d.subject == "(No Subject)" || d.subject.trim().is_empty())
            .count();
        assert_eq!(stale_count, 2);
        assert_eq!(missing_subject_count, 1);
    }

    #[tokio::test]
    async fn seed_demo_data_populates_drafts_smart_folder_with_all_triage_states() {
        let store = Store::open_in_memory().expect("open in-memory store");
        seed_demo_data(&store).await.expect("seed demo data");

        let drafts = store
            .list_messages(ListMessagesQuery {
                smart_folder: Some(SmartFolder::Drafts),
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
            .expect("list demo drafts");

        let ids: Vec<&str> = drafts.iter().map(|m| m.id.as_str()).collect();
        assert!(ids.contains(&"work:Drafts:205"));
        assert!(ids.contains(&"work:Drafts:206"));
        assert!(ids.contains(&"gmail:Drafts:207"));
        assert!(ids.contains(&"work:Drafts:208"));
        assert!(ids.contains(&"gmail:Drafts:209"));
        assert_eq!(drafts.len(), 5);
    }
}
