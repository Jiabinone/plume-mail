#![forbid(unsafe_code)]

use crate::{AccountId, AccountProtocol};
use regex::Regex;
use serde::{Deserialize, Serialize};
use std::sync::LazyLock;

/// Maximum number of sync activity events retained per account in memory.
pub const SYNC_ACTIVITY_MAX_PER_ACCOUNT: usize = 60;

/// Default number of events returned by `sync.activity_log`.
pub const SYNC_ACTIVITY_DEFAULT_LIMIT: usize = 100;

/// Maximum number of events allowed per `sync.activity_log` response.
pub const SYNC_ACTIVITY_MAX_LIMIT: usize = 250;

/// Maximum character length kept for a scrubbed diagnostic message.
pub const SYNC_ACTIVITY_MAX_MESSAGE_CHARS: usize = 280;

/// Severity level for a sync activity event.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SyncActivityLevel {
    Info,
    Warn,
    Error,
}

/// Lifecycle transition kind recorded in the per-account sync activity ring buffer.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SyncActivityKind {
    Started,
    Succeeded,
    IdleEntered,
    Backoff,
    Error,
}

impl SyncActivityKind {
    /// Returns the default severity level for this lifecycle event kind.
    pub fn default_level(self) -> SyncActivityLevel {
        match self {
            Self::Started | Self::Succeeded | Self::IdleEntered => SyncActivityLevel::Info,
            Self::Backoff => SyncActivityLevel::Warn,
            Self::Error => SyncActivityLevel::Error,
        }
    }
}

/// Single chronological sync lifecycle event returned by `sync.activity_log`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SyncActivityEntry {
    pub seq: u64,
    pub ts: i64,
    pub account_id: AccountId,
    pub display_name: String,
    pub email: String,
    pub protocol: AccountProtocol,
    pub kind: SyncActivityKind,
    pub level: SyncActivityLevel,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub duration_ms: Option<u64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub backoff_secs: Option<u64>,
    pub consecutive_errors: u32,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub message: Option<String>,
}

/// Aggregated KPI metrics over the returned sync activity entries.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct SyncActivitySummary {
    pub total_count: usize,
    pub success_count: usize,
    pub warn_count: usize,
    pub error_count: usize,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub avg_duration_ms: Option<u64>,
}

impl SyncActivitySummary {
    /// Computes aggregate counts and average duration over a slice of entries.
    pub fn from_entries(entries: &[SyncActivityEntry]) -> Self {
        let mut success_count = 0usize;
        let mut warn_count = 0usize;
        let mut error_count = 0usize;
        let mut duration_sum = 0u128;
        let mut duration_count = 0u64;

        for entry in entries {
            if entry.kind == SyncActivityKind::Succeeded {
                success_count = success_count.saturating_add(1);
            }
            match entry.level {
                SyncActivityLevel::Info => {}
                SyncActivityLevel::Warn => warn_count = warn_count.saturating_add(1),
                SyncActivityLevel::Error => error_count = error_count.saturating_add(1),
            }
            if let Some(ms) = entry.duration_ms {
                duration_sum = duration_sum.saturating_add(u128::from(ms));
                duration_count = duration_count.saturating_add(1);
            }
        }

        let avg_duration_ms = if duration_count > 0 {
            let avg = duration_sum / u128::from(duration_count);
            Some(u64::try_from(avg).unwrap_or(u64::MAX))
        } else {
            None
        };

        Self {
            total_count: entries.len(),
            success_count,
            warn_count,
            error_count,
            avg_duration_ms,
        }
    }
}

/// Response payload returned by `sync.activity_log`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SyncActivityReport {
    pub generated_at_ts: i64,
    pub summary: SyncActivitySummary,
    pub entries: Vec<SyncActivityEntry>,
}

/// Clamps an optional RPC `limit` parameter into `1..=SYNC_ACTIVITY_MAX_LIMIT`.
pub fn clamp_sync_activity_limit(limit: Option<usize>) -> usize {
    limit
        .unwrap_or(SYNC_ACTIVITY_DEFAULT_LIMIT)
        .clamp(1, SYNC_ACTIVITY_MAX_LIMIT)
}

static AUTH_HEADER_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r#"(?i)\b(authorization)\s*([:=])\s*(?:bearer|basic|digest|token|xoauth2)?\s*(?:"[^"]*"|'[^']*'|[^\s,;\"')\]}]+)"#,
    )
    .expect("valid authorization header regex")
});

static BEARER_TOKEN_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r#"(?i)\b(bearer|xoauth2|basic)\s+[A-Za-z0-9._~+/=\-]{4,}"#)
        .expect("valid bearer token regex")
});

static KV_SECRET_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r#"(?i)(["']?(?:password|passwd|pwd|access_token|refresh_token|id_token|auth_token|token|client_secret|api_key|apikey|secret|cookie|set-cookie|session_id|x-api-key)["']?\s*[:=]\s*)(?:"[^"]*"|'[^']*'|[^\s,;\"')\]}&]+)"#,
    )
    .expect("valid key-value secret regex")
});

static URL_CRED_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r#"([A-Za-z][A-Za-z0-9+.\-]*://)([^/\s:@?#]+):([^/\s@?#]+)@"#)
        .expect("valid url credential regex")
});

/// Scrubs credentials, bearer tokens, secret key-value pairs, authorization headers,
/// and URL `user:pass@host` segments from a sync error/detail message, then normalizes
/// whitespace and truncates safely to [`SYNC_ACTIVITY_MAX_MESSAGE_CHARS`] characters.
pub fn scrub_sync_error_message(raw: &str) -> String {
    // Collapse control characters / newlines into single spaces first so regexes stay consistent.
    let normalized = raw
        .chars()
        .map(|c| {
            if c.is_control() || c == '\u{0085}' {
                ' '
            } else {
                c
            }
        })
        .collect::<String>();

    let step1 = URL_CRED_RE.replace_all(&normalized, "${1}[REDACTED]@");
    let step2 = AUTH_HEADER_RE.replace_all(&step1, "${1}${2} [REDACTED]");
    let step3 = BEARER_TOKEN_RE.replace_all(&step2, "${1} [REDACTED]");
    let step4 = KV_SECRET_RE.replace_all(&step3, "${1}[REDACTED]");

    let collapsed = step4.split_whitespace().collect::<Vec<_>>().join(" ");
    truncate_chars(&collapsed, SYNC_ACTIVITY_MAX_MESSAGE_CHARS)
}

fn truncate_chars(text: &str, max_chars: usize) -> String {
    let mut iter = text.chars();
    let count = iter.by_ref().take(max_chars + 1).count();
    if count <= max_chars {
        return text.to_owned();
    }
    let keep = max_chars.saturating_sub(1);
    let mut out = text.chars().take(keep).collect::<String>();
    out.push('…');
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn clamp_limit_handles_defaults_and_bounds() {
        assert_eq!(clamp_sync_activity_limit(None), SYNC_ACTIVITY_DEFAULT_LIMIT);
        assert_eq!(clamp_sync_activity_limit(Some(0)), 1);
        assert_eq!(clamp_sync_activity_limit(Some(42)), 42);
        assert_eq!(
            clamp_sync_activity_limit(Some(9999)),
            SYNC_ACTIVITY_MAX_LIMIT
        );
    }

    #[test]
    fn scrub_redacts_common_credentials_and_caps_length() {
        let raw = "IMAP login failed for imap://alice:s3cr3tPass@imap.example.com:993 \
                   Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.payload.sig \
                   token=abc123xyz&refresh_token=rft_987 password=\"my pass\" \
                   secret:topsecret";
        let scrubbed = scrub_sync_error_message(raw);
        assert!(!scrubbed.contains("s3cr3tPass"));
        assert!(!scrubbed.contains("eyJhbGciOiJIUzI1NiJ9"));
        assert!(!scrubbed.contains("abc123xyz"));
        assert!(!scrubbed.contains("rft_987"));
        assert!(!scrubbed.contains("my pass"));
        assert!(!scrubbed.contains("topsecret"));
        assert!(scrubbed.contains("imap://[REDACTED]@imap.example.com:993"));
        assert!(scrubbed.contains("[REDACTED]"));

        let bearer_only = scrub_sync_error_message("HTTP 401 with Bearer ya29.a0AfH6SMC_realToken");
        assert!(!bearer_only.contains("ya29.a0AfH6SMC_realToken"));
        assert!(bearer_only.contains("Bearer [REDACTED]"));

        let long_msg = "x".repeat(400);
        let capped = scrub_sync_error_message(&long_msg);
        assert_eq!(capped.chars().count(), SYNC_ACTIVITY_MAX_MESSAGE_CHARS);
        assert!(capped.ends_with('…'));
    }

    #[test]
    fn summary_computes_counts_and_average_duration() {
        let entries = vec![
            SyncActivityEntry {
                seq: 1,
                ts: 100,
                account_id: AccountId::new("a"),
                display_name: "A".into(),
                email: "a@example.com".into(),
                protocol: AccountProtocol::ImapSmtp,
                kind: SyncActivityKind::Started,
                level: SyncActivityLevel::Info,
                duration_ms: None,
                backoff_secs: None,
                consecutive_errors: 0,
                message: None,
            },
            SyncActivityEntry {
                seq: 2,
                ts: 101,
                account_id: AccountId::new("a"),
                display_name: "A".into(),
                email: "a@example.com".into(),
                protocol: AccountProtocol::ImapSmtp,
                kind: SyncActivityKind::Succeeded,
                level: SyncActivityLevel::Info,
                duration_ms: Some(100),
                backoff_secs: None,
                consecutive_errors: 0,
                message: None,
            },
            SyncActivityEntry {
                seq: 3,
                ts: 102,
                account_id: AccountId::new("a"),
                display_name: "A".into(),
                email: "a@example.com".into(),
                protocol: AccountProtocol::GmailApi,
                kind: SyncActivityKind::Backoff,
                level: SyncActivityLevel::Warn,
                duration_ms: Some(300),
                backoff_secs: Some(30),
                consecutive_errors: 1,
                message: Some("rate limit".into()),
            },
            SyncActivityEntry {
                seq: 4,
                ts: 103,
                account_id: AccountId::new("b"),
                display_name: "B".into(),
                email: "b@example.com".into(),
                protocol: AccountProtocol::Jmap,
                kind: SyncActivityKind::Error,
                level: SyncActivityLevel::Error,
                duration_ms: None,
                backoff_secs: None,
                consecutive_errors: 2,
                message: Some("timeout".into()),
            },
        ];

        let summary = SyncActivitySummary::from_entries(&entries);
        assert_eq!(summary.total_count, 4);
        assert_eq!(summary.success_count, 1);
        assert_eq!(summary.warn_count, 1);
        assert_eq!(summary.error_count, 1);
        assert_eq!(summary.avg_duration_ms, Some(200));
    }
}
