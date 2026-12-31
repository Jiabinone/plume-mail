use plume_core::{AccountId, EmailAddress, FolderPath, MessageId, MessageUid};
use plume_store::UpsertMessageInput;

pub(super) fn build_sent_demo_messages(now: i64) -> Vec<UpsertMessageInput> {
    vec![
        UpsertMessageInput {
            id: MessageId::new("work:Sent:221"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("Sent"),
            uid: MessageUid(221),
            message_id_header: Some("<sent-221@studio.example.com>".to_owned()),
            thread_id: "thread-sent-proposal-221".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Enterprise Pilot Quote & SOW — Acme Cloud".to_owned(),
            from_name: Some("Jiabin Feng".to_owned()),
            from_addr: "jiabin@studio.example.com".to_owned(),
            to: vec![EmailAddress::new(
                Some("Marcus Chen".to_owned()),
                "marcus.chen@acme-corp.io",
            )],
            cc: vec![],
            date_ts: now - 4 * 86_400,
            snippet: "Hi Marcus, attached is the updated Enterprise Pilot SOW and seat pricing breakdown for Q1.".to_owned(),
            text_body: "Hi Marcus,\n\nSharing the updated Enterprise Pilot Quote & Statement of Work for Acme Cloud.\n\nLet me know if your procurement team needs any security questionnaire details or revised milestones.\n\nBest,\nJiabin".to_owned(),
            html_body: None,
            attachments: vec![],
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
            raw_size: 1120,
        },
        UpsertMessageInput {
            id: MessageId::new("gmail:Sent:222"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("Sent"),
            uid: MessageUid(222),
            message_id_header: Some("<sent-222@gmail.com>".to_owned()),
            thread_id: "thread-sent-design-222".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Atelier Dark Palette & Motion Timing Review".to_owned(),
            from_name: Some("Jiabin".to_owned()),
            from_addr: "jiabin@gmail.com".to_owned(),
            to: vec![EmailAddress::new(
                Some("Lin Zhiyao".to_owned()),
                "zhiyao.lin@studio.example.com",
            )],
            cc: vec![],
            date_ts: now - 6 * 3_600,
            snippet: "Sent over the calibrated contrast ratios and spring damping curves for the Sent radar pill bar.".to_owned(),
            text_body: "Hi Zhiyao,\n\nI sent over the updated dark palette contrast tokens and spring damping curves for the Sent Reply Radar bar.\n\nTake a look when you have a moment and let me know how it feels on Studio Display.\n\nBest,\nJiabin".to_owned(),
            html_body: None,
            attachments: vec![],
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
            raw_size: 980,
        },
        UpsertMessageInput {
            id: MessageId::new("work:Sent:223"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("Sent"),
            uid: MessageUid(223),
            message_id_header: Some("<sent-223@studio.example.com>".to_owned()),
            thread_id: "thread-sent-vendor-223".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "SOC2 Penetration Test Scope & Kickoff Window".to_owned(),
            from_name: Some("Jiabin Feng".to_owned()),
            from_addr: "jiabin@studio.example.com".to_owned(),
            to: vec![EmailAddress::new(
                Some("Priya Nair".to_owned()),
                "priya@trustguard.security",
            )],
            cc: vec![],
            date_ts: now - 2 * 86_400,
            snippet: "Confirming our staging endpoints and read-only test window for the Q1 SOC2 Type II audit.".to_owned(),
            text_body: "Hi Priya,\n\nConfirming our staging endpoints and read-only audit window for next Tuesday through Thursday.\n\nPlease confirm once your testing team receives the bastion credentials.\n\nBest,\nJiabin".to_owned(),
            html_body: None,
            attachments: vec![],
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
            raw_size: 1050,
        },
        UpsertMessageInput {
            id: MessageId::new("work:INBOX:224"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(224),
            message_id_header: Some("<reply-224@trustguard.security>".to_owned()),
            thread_id: "thread-sent-vendor-223".to_owned(),
            in_reply_to: Some("<sent-223@studio.example.com>".to_owned()),
            references: vec!["<sent-223@studio.example.com>".to_owned()],
            subject: "Re: SOC2 Penetration Test Scope & Kickoff Window".to_owned(),
            from_name: Some("Priya Nair".to_owned()),
            from_addr: "priya@trustguard.security".to_owned(),
            to: vec![EmailAddress::new(
                Some("Jiabin Feng".to_owned()),
                "jiabin@studio.example.com",
            )],
            cc: vec![],
            date_ts: now - 36 * 3_600,
            snippet: "Confirmed! We verified access to the staging endpoints and will begin the assessment Tuesday morning.".to_owned(),
            text_body: "Hi Jiabin,\n\nConfirmed! Our security engineering team verified access to the staging endpoints and will begin the assessment Tuesday at 09:00.\n\nWe will share daily progress notes in this thread.\n\nBest,\nPriya".to_owned(),
            html_body: None,
            attachments: vec![],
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
            raw_size: 1080,
        },
    ]
}

#[cfg(test)]
mod tests {
    use crate::demo::seed_demo_data;
    use plume_core::{MessageId, SmartFolder};
    use plume_store::{ListMessagesQuery, Store};

    #[tokio::test]
    async fn demo_sent_messages_cover_all_reply_radar_buckets() {
        let store = Store::open_in_memory().expect("open in-memory store");
        seed_demo_data(&store).await.expect("seed demo data");

        let sent = store
            .list_messages(ListMessagesQuery {
                smart_folder: Some(SmartFolder::Sent),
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
            .expect("list sent messages");

        assert!(
            sent.iter()
                .any(|m| m.id.as_str() == "work:Sent:221" && m.follow_up_at_ts.is_none())
        );
        assert!(
            sent.iter()
                .any(|m| m.id.as_str() == "gmail:Sent:222" && m.follow_up_at_ts.is_none())
        );
        assert!(
            sent.iter()
                .any(|m| m.id.as_str() == "work:Sent:204" && m.follow_up_at_ts.is_some())
        );
        assert!(sent.iter().any(|m| m.id.as_str() == "work:Sent:223"));

        let replied_thread = store
            .get_thread(MessageId::new("work:Sent:223"))
            .await
            .expect("get replied sent thread");
        assert!(replied_thread.len() > 1);

        let unanswered_thread = store
            .get_thread(MessageId::new("work:Sent:221"))
            .await
            .expect("get unanswered sent thread");
        assert_eq!(unanswered_thread.len(), 1);
    }
}
