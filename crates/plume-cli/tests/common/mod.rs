#![forbid(unsafe_code)]

use plume_core::{
    AccountId, EmailAddress, FolderPath, MailCategory, MessageDetail, MessageId, MessageSummary,
    MessageUid, security::MessageSecurityReport,
};

#[allow(dead_code)]
pub fn sample_message(
    id: &str,
    from_name: Option<&str>,
    from_addr: &str,
    subject: &str,
    date_ts: i64,
    text_body: &str,
    html_body: Option<&str>,
) -> MessageDetail {
    MessageDetail {
        summary: MessageSummary {
            id: MessageId::new(id),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(101),
            message_id_header: Some(format!("<{id}@example.com>")),
            thread_id: format!("thread-{id}"),
            subject: subject.to_owned(),
            from: EmailAddress::new(from_name.map(ToOwned::to_owned), from_addr),
            to: vec![EmailAddress::new(
                Some("Bob Receiver".to_owned()),
                "bob@example.com",
            )],
            date_ts,
            snippet: text_body.chars().take(60).collect(),
            is_read: true,
            is_starred: false,
            is_draft: false,
            has_attachments: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            category: MailCategory::Primary,
            category_source: "default".to_owned(),
            unsubscribe_url: None,
            unsubscribe_mailto: None,
            unsubscribe_one_click: false,
            is_vip: false,
            is_pinned: false,
            is_muted: false,
            labels: Vec::new(),
        },
        cc: vec![EmailAddress::new(None, "cc@example.com")],
        in_reply_to: Some("<parent@example.com>".to_owned()),
        references: vec![
            "<root@example.com>".to_owned(),
            "<parent@example.com>".to_owned(),
        ],
        text_body: text_body.to_owned(),
        html_body: html_body.map(ToOwned::to_owned),
        sanitized_html: None,
        blocked_remote_count: 0,
        remote_allowed: false,
        sender_trusted: false,
        attachments: Vec::new(),
        security: MessageSecurityReport::default(),
        calendar_invites: Vec::new(),
    }
}
