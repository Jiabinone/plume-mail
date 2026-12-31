use serde::{Deserialize, Serialize};
use std::fmt;

macro_rules! string_newtype {
    ($name:ident) => {
        #[derive(Debug, Clone, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
        #[serde(transparent)]
        pub struct $name(pub String);

        impl $name {
            pub fn new(v: impl Into<String>) -> Self {
                Self(v.into())
            }

            pub fn as_str(&self) -> &str {
                &self.0
            }
        }

        impl fmt::Display for $name {
            fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
                f.write_str(&self.0)
            }
        }

        impl From<String> for $name {
            fn from(value: String) -> Self {
                Self(value)
            }
        }

        impl From<&str> for $name {
            fn from(value: &str) -> Self {
                Self(value.to_owned())
            }
        }
    };
}

string_newtype!(AccountId);
string_newtype!(FolderPath);
string_newtype!(MessageId);
string_newtype!(OutboxId);
string_newtype!(AliasId);

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(transparent)]
pub struct MessageUid(pub u32);

impl fmt::Display for MessageUid {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}", self.0)
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct EmailAddress {
    #[serde(default)]
    pub name: Option<String>,
    pub address: String,
}

impl EmailAddress {
    pub fn new(name: Option<String>, address: impl Into<String>) -> Self {
        Self {
            name,
            address: address.into(),
        }
    }

    pub fn display_label(&self) -> &str {
        self.name
            .as_deref()
            .filter(|n| !n.trim().is_empty())
            .unwrap_or(&self.address)
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AccountColor {
    #[default]
    Blue,
    Indigo,
    Purple,
    Pink,
    Orange,
    Amber,
    Green,
    Teal,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AccountProtocol {
    #[default]
    ImapSmtp,
    GmailApi,
    MicrosoftGraph,
    Jmap,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum SecretSource {
    Env {
        var: String,
    },
    File {
        path: String,
    },
    Vault {
        key_id: String,
    },
    Command {
        program: String,
        #[serde(default)]
        args: Vec<String>,
    },
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ImapConfig {
    pub host: String,
    #[serde(default = "default_imap_port")]
    pub port: u16,
    #[serde(default = "default_true")]
    pub tls: bool,
    #[serde(default)]
    pub starttls: bool,
    #[serde(default)]
    pub username: Option<String>,
    #[serde(default)]
    pub use_xoauth2: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SmtpConfig {
    pub host: String,
    #[serde(default = "default_smtp_port")]
    pub port: u16,
    #[serde(default = "default_true")]
    pub tls: bool,
    #[serde(default)]
    pub starttls: bool,
    #[serde(default)]
    pub username: Option<String>,
    #[serde(default)]
    pub use_xoauth2: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OAuthAccountConfig {
    pub provider: String,
    pub client_id: String,
    #[serde(default)]
    pub client_secret_key: Option<String>,
    pub token_file: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AccountConfig {
    pub id: AccountId,
    pub display_name: String,
    pub email: EmailAddress,
    #[serde(default)]
    pub color: AccountColor,
    #[serde(default)]
    pub protocol: AccountProtocol,
    #[serde(default = "default_true")]
    pub enabled: bool,
    #[serde(default)]
    pub proxy: Option<String>,
    #[serde(default = "default_true")]
    pub sync_on_start: bool,
    #[serde(default)]
    pub imap: Option<ImapConfig>,
    #[serde(default)]
    pub smtp: Option<SmtpConfig>,
    #[serde(default)]
    pub jmap_session_url: Option<String>,
    #[serde(default)]
    pub oauth: Option<OAuthAccountConfig>,
    #[serde(default)]
    pub secret: Option<SecretSource>,
    #[serde(default)]
    pub signature: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AccountInfo {
    pub id: AccountId,
    pub display_name: String,
    pub email: EmailAddress,
    pub color: AccountColor,
    pub protocol: AccountProtocol,
    pub enabled: bool,
    pub proxy: Option<String>,
    #[serde(default)]
    pub signature: Option<String>,
    pub state: AccountSyncState,
    pub unread_count: u64,
    pub last_sync_ts: Option<i64>,
    pub last_error: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AccountSyncState {
    #[default]
    Idle,
    Syncing,
    Connected,
    Reconnecting,
    Error,
    Disabled,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SpecialUse {
    Inbox,
    Sent,
    Drafts,
    Archive,
    Trash,
    Junk,
    All,
    Flagged,
    Custom,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FolderInfo {
    pub account_id: AccountId,
    pub path: FolderPath,
    pub display_name: String,
    pub special_use: SpecialUse,
    pub unread_count: u64,
    pub total_count: u64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SmartFolder {
    UnifiedInbox,
    NeedsReply,
    FollowUp,
    Snoozed,
    VerificationCodes,
    Starred,
    Scheduled,
    Drafts,
    Sent,
    Subscriptions,
    Attachments,
    TempMail,
    Archive,
    Trash,
}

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

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AiBackend {
    #[default]
    Api,
    Cli,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum OpenAiProtocol {
    #[default]
    Auto,
    ChatCompletions,
    Responses,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ReasoningEffort {
    #[default]
    Default,
    None,
    Low,
    Medium,
    High,
    Xhigh,
}

impl ReasoningEffort {
    pub fn as_api_str(self) -> Option<&'static str> {
        match self {
            Self::Default => None,
            Self::None => Some("none"),
            Self::Low => Some("low"),
            Self::Medium => Some("medium"),
            Self::High => Some("high"),
            Self::Xhigh => Some("xhigh"),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AiCliPreset {
    #[default]
    Agy,
    Codex,
    Custom,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AiCliProtocol {
    #[default]
    AcpFirst,
    Acp,
    Headless,
}

fn default_cli_timeout_secs() -> u64 {
    90
}

fn default_ai_output_lang() -> String {
    "follow_target".to_owned()
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiModelInfo {
    pub id: String,
    #[serde(default)]
    pub owned_by: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiCliInfo {
    pub preset: AiCliPreset,
    pub name: String,
    pub binary_name: String,
    #[serde(default)]
    pub path: Option<String>,
    pub available: bool,
    #[serde(default)]
    pub acp_available: bool,
    #[serde(default)]
    pub acp_path: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiTestResult {
    pub ok: bool,
    pub message: String,
    #[serde(default)]
    pub protocol_used: Option<String>,
    pub latency_ms: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiConfig {
    pub enabled: bool,
    #[serde(default)]
    pub backend: AiBackend,
    #[serde(default)]
    pub api_protocol: OpenAiProtocol,
    #[serde(default)]
    pub reasoning_effort: ReasoningEffort,
    pub base_url: String,
    pub model: String,
    #[serde(default)]
    pub api_key_vault_id: Option<String>,
    #[serde(default)]
    pub cli_preset: AiCliPreset,
    #[serde(default)]
    pub cli_protocol: AiCliProtocol,
    #[serde(default)]
    pub cli_command: String,
    #[serde(default)]
    pub cli_model: String,
    #[serde(default = "default_cli_timeout_secs")]
    pub cli_timeout_secs: u64,
    #[serde(default = "default_target_lang")]
    pub target_language: String,
    #[serde(default = "default_ai_output_lang")]
    pub output_language: String,
    #[serde(default)]
    pub auto_summarize: bool,
    #[serde(default)]
    pub proxy: Option<String>,
}

impl AiConfig {
    /// Returns `true` when AI is enabled and its active backend has minimum required configuration.
    pub fn is_configured(&self) -> bool {
        if !self.enabled {
            return false;
        }
        match self.backend {
            AiBackend::Api => !self.base_url.trim().is_empty() && !self.model.trim().is_empty(),
            AiBackend::Cli => match self.cli_preset {
                AiCliPreset::Custom => !self.cli_command.trim().is_empty(),
                AiCliPreset::Agy | AiCliPreset::Codex => true,
            },
        }
    }

    pub fn resolved_output_language(&self, override_lang: Option<&str>) -> Option<String> {
        let raw = override_lang
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .unwrap_or_else(|| self.output_language.trim());
        if raw.eq_ignore_ascii_case("auto") {
            None
        } else if raw.is_empty() || raw.eq_ignore_ascii_case("follow_target") {
            let target = self.target_language.trim();
            if target.is_empty() {
                None
            } else {
                Some(target.to_owned())
            }
        } else {
            Some(raw.to_owned())
        }
    }
}

impl Default for AiConfig {
    fn default() -> Self {
        Self {
            enabled: false,
            backend: AiBackend::Api,
            api_protocol: OpenAiProtocol::Auto,
            reasoning_effort: ReasoningEffort::Default,
            base_url: "https://api.openai.com/v1".to_owned(),
            model: "gpt-4o-mini".to_owned(),
            api_key_vault_id: None,
            cli_preset: AiCliPreset::Agy,
            cli_protocol: AiCliProtocol::AcpFirst,
            cli_command: String::new(),
            cli_model: String::new(),
            cli_timeout_secs: default_cli_timeout_secs(),
            target_language: default_target_lang(),
            output_language: default_ai_output_lang(),
            auto_summarize: false,
            proxy: None,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AppSettings {
    #[serde(default = "default_language")]
    pub language: String,
    #[serde(default = "default_true")]
    pub block_remote_images: bool,
    #[serde(default = "default_undo_secs")]
    pub default_undo_window_secs: u64,
    #[serde(default)]
    pub auto_copy_otp: bool,
    #[serde(default = "default_true")]
    pub notifications_enabled: bool,
    #[serde(default = "default_true")]
    pub imap_idle_enabled: bool,
    #[serde(default = "default_background_sync_interval_secs")]
    pub background_sync_interval_secs: u64,
    #[serde(default = "default_temp_domain")]
    pub temp_mail_domain: String,
    #[serde(default)]
    pub ai: AiConfig,
}

impl Default for AppSettings {
    fn default() -> Self {
        Self {
            language: default_language(),
            block_remote_images: true,
            default_undo_window_secs: default_undo_secs(),
            auto_copy_otp: false,
            notifications_enabled: true,
            imap_idle_enabled: true,
            background_sync_interval_secs: default_background_sync_interval_secs(),
            temp_mail_domain: default_temp_domain(),
            ai: AiConfig::default(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ProviderPreset {
    pub id: String,
    pub name: String,
    pub domains: Vec<String>,
    pub protocol: AccountProtocol,
    pub imap_host: Option<String>,
    pub imap_port: Option<u16>,
    pub imap_tls: bool,
    pub smtp_host: Option<String>,
    pub smtp_port: Option<u16>,
    pub smtp_tls: bool,
    pub smtp_starttls: bool,
    pub supports_oauth2: bool,
    pub oauth_provider: Option<String>,
    pub auth_hint: String,
    pub suggested_color: AccountColor,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiSummaryResult {
    pub tldr: String,
    pub bullet_points: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiTodoItem {
    pub task: String,
    pub due_hint: Option<String>,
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
pub struct SmartFolderCounts {
    pub unified_inbox: u64,
    pub needs_reply: u64,
    pub follow_up: u64,
    pub snoozed: u64,
    pub verification_codes: u64,
    pub starred: u64,
    pub scheduled: u64,
    pub drafts: u64,
    pub temp_mail: u64,
    #[serde(default)]
    pub subscriptions: u64,
    #[serde(default)]
    pub attachments: u64,
    #[serde(default)]
    pub inbox_primary: u64,
    #[serde(default)]
    pub inbox_vip: u64,
    #[serde(default)]
    pub inbox_updates: u64,
    #[serde(default)]
    pub inbox_promotions: u64,
    #[serde(default)]
    pub inbox_newsletters: u64,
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
}

fn default_saved_search_icon() -> String {
    "bookmark.fill".to_owned()
}

fn default_saved_search_color() -> String {
    "indigo".to_owned()
}

fn default_true() -> bool {
    true
}

fn default_imap_port() -> u16 {
    993
}

fn default_smtp_port() -> u16 {
    465
}

fn default_undo_secs() -> u64 {
    5
}

fn default_target_lang() -> String {
    "zh-CN".to_owned()
}

fn default_temp_domain() -> String {
    "temp.plume.local".to_owned()
}

fn default_language() -> String {
    "system".to_owned()
}

fn default_background_sync_interval_secs() -> u64 {
    60
}

fn default_category_source() -> String {
    "rule".to_owned()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn app_settings_defaults_to_system_language() {
        let settings = AppSettings::default();
        assert_eq!(settings.language, "system");
        assert!(settings.imap_idle_enabled);
        assert_eq!(settings.background_sync_interval_secs, 60);
    }

    #[test]
    fn app_settings_legacy_json_defaults_language_to_system() {
        let legacy_json = r#"{
            "block_remote_images": true,
            "default_undo_window_secs": 5,
            "auto_copy_otp": false,
            "notifications_enabled": true,
            "temp_mail_domain": "temp.plume.local"
        }"#;
        let decoded: AppSettings = serde_json::from_str(legacy_json).expect("decode legacy json");
        assert_eq!(decoded.language, "system");
        assert!(decoded.imap_idle_enabled);
        assert_eq!(decoded.background_sync_interval_secs, 60);
    }

    #[test]
    fn mail_category_serde_and_default() {
        assert_eq!(MailCategory::default(), MailCategory::Primary);
        for (cat, expected) in [
            (MailCategory::Primary, "\"primary\""),
            (MailCategory::Promotions, "\"promotions\""),
            (MailCategory::Newsletters, "\"newsletters\""),
            (MailCategory::Updates, "\"updates\""),
        ] {
            let s = serde_json::to_string(&cat).unwrap();
            assert_eq!(s, expected);
            let back: MailCategory = serde_json::from_str(&s).unwrap();
            assert_eq!(back, cat);
        }
    }

    #[test]
    fn message_summary_legacy_json_defaults_category_and_source() {
        let legacy_json = r#"{
            "id": "acc:INBOX:1",
            "account_id": "acc",
            "folder_path": "INBOX",
            "uid": 1,
            "message_id_header": null,
            "thread_id": "t1",
            "subject": "Hello",
            "from": {"name": "Alice", "address": "alice@example.com"},
            "to": [],
            "date_ts": 1700000000,
            "snippet": "Hi",
            "is_read": false,
            "is_starred": false,
            "is_draft": false,
            "has_attachments": false,
            "needs_reply": false,
            "snooze_until_ts": null,
            "follow_up_at_ts": null,
            "otp_code": null,
            "otp_service": null
        }"#;
        let decoded: MessageSummary =
            serde_json::from_str(legacy_json).expect("decode legacy summary");
        assert_eq!(decoded.category, MailCategory::Primary);
        assert_eq!(decoded.category_source, "rule");
        assert_eq!(decoded.unsubscribe_url, None);
        assert_eq!(decoded.unsubscribe_mailto, None);
        assert!(!decoded.unsubscribe_one_click);
    }

    #[test]
    fn sender_preference_default_category_and_is_empty() {
        let legacy_json = r#"{
            "sender_addr": "promo@shop.com",
            "updated_at_ts": 100
        }"#;
        let decoded: SenderPreference =
            serde_json::from_str(legacy_json).expect("decode legacy pref");
        assert_eq!(decoded.default_category, None);
        assert_eq!(decoded.is_vip, None);
        assert_eq!(decoded.unsubscribed_at_ts, None);
        assert!(decoded.is_empty());

        let with_cat = SenderPreference {
            default_category: Some(MailCategory::Promotions),
            ..decoded.clone()
        };
        assert!(!with_cat.is_empty());

        let with_vip = SenderPreference {
            is_vip: Some(true),
            ..decoded.clone()
        };
        assert!(!with_vip.is_empty());

        let with_unsub = SenderPreference {
            unsubscribed_at_ts: Some(1_700_000_000),
            ..decoded
        };
        assert!(!with_unsub.is_empty());
    }

    #[test]
    fn smart_folder_counts_legacy_json_defaults_noise_counts_to_zero() {
        let legacy_json = r#"{
            "unified_inbox": 5,
            "needs_reply": 2,
            "follow_up": 1,
            "snoozed": 0,
            "verification_codes": 1,
            "starred": 1,
            "scheduled": 0,
            "drafts": 1,
            "temp_mail": 0
        }"#;
        let decoded: SmartFolderCounts =
            serde_json::from_str(legacy_json).expect("decode legacy counts");
        assert_eq!(decoded.subscriptions, 0);
        assert_eq!(decoded.attachments, 0);
        assert_eq!(decoded.inbox_primary, 0);
        assert_eq!(decoded.inbox_vip, 0);
        assert_eq!(decoded.inbox_updates, 0);
        assert_eq!(decoded.inbox_promotions, 0);
        assert_eq!(decoded.inbox_newsletters, 0);
        assert_eq!(
            serde_json::to_string(&SmartFolder::Subscriptions).unwrap(),
            "\"subscriptions\""
        );
        assert_eq!(
            serde_json::to_string(&SmartFolder::Attachments).unwrap(),
            "\"attachments\""
        );
    }

    #[test]
    fn account_config_and_info_signature_defaults_to_none_and_round_trips() {
        let legacy_cfg_json = r#"{
            "id": "work",
            "display_name": "Work",
            "email": { "name": "Alice", "address": "alice@example.com" }
        }"#;
        let cfg: AccountConfig = serde_json::from_str(legacy_cfg_json).unwrap();
        assert_eq!(cfg.signature, None);

        let with_sig_json = r#"{
            "id": "work",
            "display_name": "Work",
            "email": { "name": "Alice", "address": "alice@example.com" },
            "signature": "Best regards,\nAlice"
        }"#;
        let cfg_with_sig: AccountConfig = serde_json::from_str(with_sig_json).unwrap();
        assert_eq!(
            cfg_with_sig.signature.as_deref(),
            Some("Best regards,\nAlice")
        );

        let legacy_info_json = r#"{
            "id": "work",
            "display_name": "Work",
            "email": { "name": "Alice", "address": "alice@example.com" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": true,
            "proxy": null,
            "state": "idle",
            "unread_count": 0,
            "last_sync_ts": null,
            "last_error": null
        }"#;
        let info: AccountInfo = serde_json::from_str(legacy_info_json).unwrap();
        assert_eq!(info.signature, None);
    }
}
