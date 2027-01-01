use serde::{Deserialize, Serialize};
use std::fmt;

use super::{AccountId, AliasId, EmailAddress, FolderPath, MessageId, MessageUid, OutboxId};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AttachmentMeta {
    pub part_id: String,
    pub filename: String,
    pub content_type: String,
    pub size_bytes: u64,
    #[serde(default)]
    pub content_id: Option<String>,
    #[serde(default)]
    pub is_inline: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum MailCategory {
    #[default]
    Primary,
    Promotions,
    Newsletters,
    Updates,
}

impl MailCategory {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Primary => "primary",
            Self::Promotions => "promotions",
            Self::Newsletters => "newsletters",
            Self::Updates => "updates",
        }
    }

    pub fn parse_loose(raw: &str) -> Option<Self> {
        match raw.trim().to_ascii_lowercase().as_str() {
            "primary" => Some(Self::Primary),
            "promotions" | "promotion" | "promo" | "ads" | "ad" => Some(Self::Promotions),
            "newsletters" | "newsletter" => Some(Self::Newsletters),
            "updates" | "update" => Some(Self::Updates),
            _ => None,
        }
    }
}

impl fmt::Display for MailCategory {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.as_str())
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MessageSummary {
    pub id: MessageId,
    pub account_id: AccountId,
    pub folder_path: FolderPath,
    pub uid: MessageUid,
    pub message_id_header: Option<String>,
    pub thread_id: String,
    pub subject: String,
    pub from: EmailAddress,
    pub to: Vec<EmailAddress>,
    pub date_ts: i64,
    pub snippet: String,
    pub is_read: bool,
    pub is_starred: bool,
    pub is_draft: bool,
    pub has_attachments: bool,
    pub needs_reply: bool,
    pub snooze_until_ts: Option<i64>,
    pub follow_up_at_ts: Option<i64>,
    pub otp_code: Option<String>,
    pub otp_service: Option<String>,
    #[serde(default)]
    pub category: MailCategory,
    #[serde(default = "default_category_source")]
    pub category_source: String,
    #[serde(default)]
    pub unsubscribe_url: Option<String>,
    #[serde(default)]
    pub unsubscribe_mailto: Option<String>,
    #[serde(default)]
    pub unsubscribe_one_click: bool,
    #[serde(default)]
    pub is_vip: bool,
    #[serde(default)]
    pub is_pinned: bool,
    #[serde(default)]
    pub is_muted: bool,
    #[serde(default)]
    pub labels: Vec<crate::labels::MailLabel>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MessageDetail {
    pub summary: MessageSummary,
    pub cc: Vec<EmailAddress>,
    pub in_reply_to: Option<String>,
    pub references: Vec<String>,
    pub text_body: String,
    pub html_body: Option<String>,
    pub sanitized_html: Option<String>,
    pub blocked_remote_count: usize,
    pub remote_allowed: bool,
    pub sender_trusted: bool,
    pub attachments: Vec<AttachmentMeta>,
    #[serde(default)]
    pub security: crate::security::MessageSecurityReport,
    #[serde(default)]
    pub calendar_invites: Vec<crate::calendar::CalendarInvite>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DraftRequest {
    pub account_id: AccountId,
    #[serde(default)]
    pub replace_uid: Option<MessageUid>,
    #[serde(default)]
    pub to: Vec<EmailAddress>,
    #[serde(default)]
    pub cc: Vec<EmailAddress>,
    #[serde(default)]
    pub bcc: Vec<EmailAddress>,
    #[serde(default)]
    pub subject: String,
    #[serde(default)]
    pub text_body: String,
    #[serde(default)]
    pub html_body: Option<String>,
    #[serde(default)]
    pub in_reply_to: Option<String>,
    #[serde(default)]
    pub references: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OutboxAttachmentRef {
    pub upload_id: String,
    pub filename: String,
    pub content_type: String,
    pub path: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SendRequest {
    pub account_id: AccountId,
    pub idempotency_key: String,
    pub to: Vec<EmailAddress>,
    #[serde(default)]
    pub cc: Vec<EmailAddress>,
    #[serde(default)]
    pub bcc: Vec<EmailAddress>,
    pub subject: String,
    pub text_body: String,
    #[serde(default)]
    pub html_body: Option<String>,
    #[serde(default)]
    pub in_reply_to: Option<String>,
    #[serde(default)]
    pub references: Vec<String>,
    #[serde(default)]
    pub attachments: Vec<OutboxAttachmentRef>,
    #[serde(default)]
    pub undo_window_secs: Option<u64>,
    #[serde(default)]
    pub send_at_ts: Option<i64>,
    #[serde(default)]
    pub follow_up_after_secs: Option<u64>,
    #[serde(default)]
    pub draft_uid: Option<MessageUid>,
    #[serde(default)]
    pub auto_submitted: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum OutboxStatus {
    UndoWindow,
    Scheduled,
    Queued,
    Sending,
    Sent,
    ArchivedInSent,
    Canceled,
    Failed,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OutboxItem {
    pub id: OutboxId,
    pub idempotency_key: String,
    pub account_id: AccountId,
    pub subject: String,
    pub to: Vec<EmailAddress>,
    pub status: OutboxStatus,
    pub undo_until_ts: Option<i64>,
    pub send_at_ts: Option<i64>,
    pub attempts: u32,
    pub last_error: Option<String>,
    pub created_at_ts: i64,
    pub updated_at_ts: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OtpRecord {
    pub message_id: MessageId,
    pub account_id: AccountId,
    pub code: String,
    pub service: Option<String>,
    pub from: EmailAddress,
    pub subject: String,
    pub date_ts: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TempAlias {
    pub id: AliasId,
    pub address: String,
    pub domain: String,
    pub note: Option<String>,
    pub expires_at_ts: i64,
    pub created_at_ts: i64,
    pub message_count: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TempMessage {
    pub id: String,
    pub alias_id: AliasId,
    pub from_addr: String,
    pub subject: String,
    pub text_body: String,
    pub html_body: Option<String>,
    pub otp_code: Option<String>,
    pub received_at_ts: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SenderPreference {
    pub sender_addr: String,
    #[serde(default)]
    pub auto_translate: Option<bool>,
    #[serde(default)]
    pub display_mode: Option<String>,
    #[serde(default)]
    pub engine: Option<String>,
    #[serde(default)]
    pub force_light_paper: Option<bool>,
    #[serde(default)]
    pub default_category: Option<MailCategory>,
    #[serde(default)]
    pub is_vip: Option<bool>,
    #[serde(default)]
    pub unsubscribed_at_ts: Option<i64>,
    #[serde(default)]
    pub updated_at_ts: i64,
}

impl SenderPreference {
    pub fn is_empty(&self) -> bool {
        self.auto_translate.is_none()
            && self.display_mode.is_none()
            && self.engine.is_none()
            && self.force_light_paper.is_none()
            && self.default_category.is_none()
            && self.is_vip.is_none()
            && self.unsubscribed_at_ts.is_none()
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SubscriptionSenderSummary {
    pub sender_addr: String,
    #[serde(default)]
    pub sender_name: Option<String>,
    pub account_id: AccountId,
    #[serde(default)]
    pub category: MailCategory,
    pub total_count: u64,
    pub recent_30d_count: u64,
    pub unread_count: u64,
    pub read_rate_pct: u8,
    pub is_inactive: bool,
    pub latest_message_id: MessageId,
    pub latest_subject: String,
    pub latest_date_ts: i64,
    #[serde(default)]
    pub unsubscribe_url: Option<String>,
    #[serde(default)]
    pub unsubscribe_mailto: Option<String>,
    #[serde(default)]
    pub unsubscribe_one_click: bool,
    #[serde(default)]
    pub unsubscribed_at_ts: Option<i64>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SavedSearch {
    #[serde(default)]
    pub id: String,
    pub name: String,
    pub query: String,
    #[serde(default = "default_saved_search_icon")]
    pub icon: String,
    #[serde(default = "default_saved_search_color")]
    pub color: String,
    #[serde(default)]
    pub position: i64,
    #[serde(default)]
    pub created_at_ts: i64,
    #[serde(default)]
    pub updated_at_ts: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ReplyTemplate {
    #[serde(default)]
    pub id: String,
    pub title: String,
    #[serde(default)]
    pub shortcut: String,
    pub body: String,
    #[serde(default)]
    pub usage_count: u64,
    #[serde(default)]
    pub created_at_ts: i64,
    #[serde(default)]
    pub updated_at_ts: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SenderColleague {
    pub email: String,
    #[serde(default)]
    pub display_name: Option<String>,
    pub message_count: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SenderProfile {
    pub sender_addr: String,
    #[serde(default)]
    pub sender_name: Option<String>,
    pub total_messages: u64,
    pub unread_messages: u64,
    pub attachment_count: u64,
    #[serde(default)]
    pub first_seen_ts: Option<i64>,
    #[serde(default)]
    pub last_seen_ts: Option<i64>,
    pub is_vip: bool,
    pub is_trusted_remote: bool,
    #[serde(default)]
    pub preference: Option<SenderPreference>,
    #[serde(default)]
    pub recent_messages: Vec<MessageSummary>,
    #[serde(default)]
    pub colleagues: Vec<SenderColleague>,
}

fn default_saved_search_icon() -> String {
    "bookmark.fill".to_owned()
}

fn default_saved_search_color() -> String {
    "indigo".to_owned()
}

fn default_category_source() -> String {
    "rule".to_owned()
}
