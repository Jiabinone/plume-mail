use serde::{Deserialize, Serialize};

use super::{AccountId, EmailAddress, FolderPath, default_true};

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

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Default, Serialize, Deserialize)]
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

fn default_imap_port() -> u16 {
    993
}

fn default_smtp_port() -> u16 {
    465
}
