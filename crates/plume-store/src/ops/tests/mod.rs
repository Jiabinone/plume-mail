use crate::UpsertMessageInput;
use plume_core::{
    AccountColor, AccountConfig, AccountId, AccountProtocol, AttachmentMeta, EmailAddress,
    FolderPath, MessageId, MessageUid,
};

mod attachments;
mod insights_tests;
mod labels_and_threads;
mod messages_and_outbox;
mod productivity;
mod rag;
mod rag_filter_tests;
mod recurring;
mod retention_tests;
mod rule_audit_tests;
mod rules_apply;
mod rules_crud_and_preview;
mod screener_tests;
mod search;
mod search_health;
mod security_and_privacy;
mod security_audit_tests;
mod storage_and_offline_queue;
mod storage_hogs_tests;
mod subscriptions;
mod triage_and_categories;

pub(super) fn sample_account() -> AccountConfig {
    AccountConfig {
        id: AccountId::new("work"),
        display_name: "Work".to_owned(),
        email: EmailAddress::new(Some("Alice".to_owned()), "alice@example.com"),
        color: AccountColor::Indigo,
        protocol: AccountProtocol::ImapSmtp,
        enabled: true,
        proxy: None,
        sync_on_start: true,
        imap: None,
        smtp: None,
        jmap_session_url: None,
        oauth: None,
        secret: None,
        signature: None,
    }
}

pub(super) fn personal_account() -> AccountConfig {
    AccountConfig {
        id: AccountId::new("personal"),
        display_name: "Personal Gmail".to_owned(),
        email: EmailAddress::new(Some("Alice Personal".to_owned()), "me.personal@gmail.com"),
        color: AccountColor::Green,
        protocol: AccountProtocol::ImapSmtp,
        enabled: true,
        proxy: None,
        sync_on_start: true,
        imap: None,
        smtp: None,
        jmap_session_url: None,
        oauth: None,
        secret: None,
        signature: None,
    }
}

#[allow(clippy::too_many_arguments)]
pub(super) fn make_attachment_msg(
    id: &str,
    account_id: &str,
    folder_path: &str,
    uid: u32,
    subject: &str,
    from_name: Option<&str>,
    from_addr: &str,
    date_ts: i64,
    is_draft: bool,
    attachments: Vec<AttachmentMeta>,
) -> UpsertMessageInput {
    UpsertMessageInput {
        id: MessageId::new(id),
        account_id: AccountId::new(account_id),
        folder_path: FolderPath::new(folder_path),
        uid: MessageUid(uid),
        message_id_header: Some(format!("<{id}@example.com>")),
        thread_id: format!("thread-{id}"),
        in_reply_to: None,
        references: vec![],
        subject: subject.to_owned(),
        from_name: from_name.map(ToOwned::to_owned),
        from_addr: from_addr.to_owned(),
        to: vec![EmailAddress::new(None, "alice@example.com")],
        cc: vec![],
        date_ts,
        snippet: "snippet".to_owned(),
        text_body: "body text".to_owned(),
        html_body: None,
        attachments,
        is_read: true,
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
        raw_size: 1024,
    }
}
