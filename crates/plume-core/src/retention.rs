#![forbid(unsafe_code)]

use crate::types::MessageSummary;
use serde::{Deserialize, Serialize};

/// Minimum allowed retention age in days.
pub const RETENTION_MIN_DAYS: u32 = 1;

/// Maximum allowed retention age in days.
pub const RETENTION_MAX_DAYS: u32 = 365;

/// Maximum number of sample messages returned in a dry-run preview.
pub const RETENTION_PREVIEW_MAX_SAMPLES: usize = 20;

/// Target message scope for an inbox retention policy.
#[derive(Debug, Clone, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum RetentionScope {
    /// Messages with an extracted one-time verification code (`otp_code IS NOT NULL`).
    Otp,
    /// Messages categorized as promotions (`mail_category = 'promotions'`).
    Promotions,
    /// Messages categorized as newsletters (`mail_category = 'newsletters'`).
    Newsletters,
    /// Automated updates & notifications (`mail_category = 'updates'`).
    Notifications,
    /// Messages sent from a specific normalized sender domain (e.g. `notifications.example.com`).
    SenderDomain { domain: String },
}

impl RetentionScope {
    pub fn kind_str(&self) -> &'static str {
        match self {
            Self::Otp => "otp",
            Self::Promotions => "promotions",
            Self::Newsletters => "newsletters",
            Self::Notifications => "notifications",
            Self::SenderDomain { .. } => "sender_domain",
        }
    }

    pub fn value_str(&self) -> &str {
        match self {
            Self::SenderDomain { domain } => domain.as_str(),
            _ => "",
        }
    }

    pub fn from_db(kind: &str, value: &str) -> Option<Self> {
        match kind.trim().to_ascii_lowercase().as_str() {
            "otp" => Some(Self::Otp),
            "promotions" => Some(Self::Promotions),
            "newsletters" => Some(Self::Newsletters),
            "notifications" | "updates" => Some(Self::Notifications),
            "sender_domain" => {
                let domain = normalize_retention_domain(value)?;
                Some(Self::SenderDomain { domain })
            }
            _ => None,
        }
    }
}

/// Action performed on inbox messages matching a retention policy.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RetentionAction {
    Archive,
    Trash,
}

impl RetentionAction {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Archive => "archive",
            Self::Trash => "trash",
        }
    }

    pub fn parse_loose(raw: &str) -> Option<Self> {
        match raw.trim().to_ascii_lowercase().as_str() {
            "archive" => Some(Self::Archive),
            "trash" | "delete" => Some(Self::Trash),
            _ => None,
        }
    }
}

/// Time-based inbox retention & auto-sweep policy with safety guardrails.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RetentionPolicy {
    pub id: String,
    pub name: String,
    pub enabled: bool,
    pub scope: RetentionScope,
    pub older_than_days: u32,
    pub only_if_read: bool,
    pub exclude_starred: bool,
    pub exclude_pinned: bool,
    pub exclude_vip: bool,
    pub action: RetentionAction,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub last_run_ts: Option<i64>,
    #[serde(default)]
    pub last_matched_count: u64,
    #[serde(default)]
    pub created_at_ts: i64,
    #[serde(default)]
    pub updated_at_ts: i64,
}

/// Read-only dry-run preview of messages matching a retention policy.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RetentionPreview {
    pub policy_id: String,
    pub matched_count: u64,
    pub sample_messages: Vec<MessageSummary>,
}

/// Execution summary after sweeping messages matched by a retention policy.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RetentionRunResult {
    pub policy_id: String,
    pub affected_count: u64,
    pub action: RetentionAction,
    pub ran_at_ts: i64,
}

/// Clamps retention age into the supported `[1, 365]` days range.
pub fn clamp_retention_days(days: u32) -> u32 {
    days.clamp(RETENTION_MIN_DAYS, RETENTION_MAX_DAYS)
}

/// Normalizes a raw domain input into a lowercase ASCII domain string.
///
/// Strips whitespace, leading `@` / `*.`, optional URL scheme/path, and validates
/// that the resulting hostname contains a dot and only valid DNS label characters.
pub fn normalize_retention_domain(raw: &str) -> Option<String> {
    let mut candidate = raw.trim().to_ascii_lowercase();
    if candidate.is_empty() {
        return None;
    }

    // If an email address was pasted (e.g. "alerts@mail.example.com"), extract the domain part.
    if let Some((_, after_at)) = candidate.rsplit_once('@') {
        candidate = after_at.to_owned();
    }

    // Strip optional URL scheme and path/port if pasted.
    if let Some((_, rest)) = candidate.split_once("://") {
        candidate = rest.to_owned();
    }
    if let Some((host, _)) = candidate.split_once('/') {
        candidate = host.to_owned();
    }
    if let Some((host, _)) = candidate.split_once(':') {
        candidate = host.to_owned();
    }

    while let Some(stripped) = candidate.strip_prefix("*.") {
        candidate = stripped.to_owned();
    }
    let trimmed = candidate.trim_matches('.');
    if trimmed.is_empty() || !trimmed.contains('.') || trimmed.contains("..") || trimmed.len() > 253
    {
        return None;
    }

    for label in trimmed.split('.') {
        if label.is_empty()
            || label.len() > 63
            || label.starts_with('-')
            || label.ends_with('-')
            || !label
                .bytes()
                .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-')
        {
            return None;
        }
    }

    Some(trimmed.to_owned())
}

/// Validates and normalizes a [`RetentionPolicy`] before persistence.
pub fn normalize_retention_policy(policy: &RetentionPolicy) -> Result<RetentionPolicy, String> {
    let name = policy.name.trim().to_owned();
    if name.is_empty() {
        return Err("policy name must not be empty".to_owned());
    }

    let scope = match &policy.scope {
        RetentionScope::SenderDomain { domain } => {
            let normalized = normalize_retention_domain(domain).ok_or_else(|| {
                "sender domain must be a valid domain (e.g. example.com)".to_owned()
            })?;
            RetentionScope::SenderDomain { domain: normalized }
        }
        other => other.clone(),
    };

    Ok(RetentionPolicy {
        id: policy.id.trim().to_owned(),
        name,
        enabled: policy.enabled,
        scope,
        older_than_days: clamp_retention_days(policy.older_than_days),
        only_if_read: policy.only_if_read,
        exclude_starred: policy.exclude_starred,
        exclude_pinned: policy.exclude_pinned,
        exclude_vip: policy.exclude_vip,
        action: policy.action,
        last_run_ts: policy.last_run_ts,
        last_matched_count: policy.last_matched_count,
        created_at_ts: policy.created_at_ts,
        updated_at_ts: policy.updated_at_ts,
    })
}

/// Returns safety-first starter retention policy presets.
pub fn default_retention_presets() -> Vec<RetentionPolicy> {
    vec![
        RetentionPolicy {
            id: String::new(),
            name: "Expired OTP & Verification Codes".to_owned(),
            enabled: true,
            scope: RetentionScope::Otp,
            older_than_days: 1,
            only_if_read: false,
            exclude_starred: true,
            exclude_pinned: true,
            exclude_vip: true,
            action: RetentionAction::Trash,
            last_run_ts: None,
            last_matched_count: 0,
            created_at_ts: 0,
            updated_at_ts: 0,
        },
        RetentionPolicy {
            id: String::new(),
            name: "Read Promotions".to_owned(),
            enabled: true,
            scope: RetentionScope::Promotions,
            older_than_days: 7,
            only_if_read: true,
            exclude_starred: true,
            exclude_pinned: true,
            exclude_vip: true,
            action: RetentionAction::Archive,
            last_run_ts: None,
            last_matched_count: 0,
            created_at_ts: 0,
            updated_at_ts: 0,
        },
        RetentionPolicy {
            id: String::new(),
            name: "Read Newsletters".to_owned(),
            enabled: false,
            scope: RetentionScope::Newsletters,
            older_than_days: 14,
            only_if_read: true,
            exclude_starred: true,
            exclude_pinned: true,
            exclude_vip: true,
            action: RetentionAction::Archive,
            last_run_ts: None,
            last_matched_count: 0,
            created_at_ts: 0,
            updated_at_ts: 0,
        },
        RetentionPolicy {
            id: String::new(),
            name: "Read Notifications & Updates".to_owned(),
            enabled: false,
            scope: RetentionScope::Notifications,
            older_than_days: 30,
            only_if_read: true,
            exclude_starred: true,
            exclude_pinned: true,
            exclude_vip: true,
            action: RetentionAction::Archive,
            last_run_ts: None,
            last_matched_count: 0,
            created_at_ts: 0,
            updated_at_ts: 0,
        },
    ]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn clamps_retention_days_within_bounds() {
        assert_eq!(clamp_retention_days(0), 1);
        assert_eq!(clamp_retention_days(1), 1);
        assert_eq!(clamp_retention_days(14), 14);
        assert_eq!(clamp_retention_days(365), 365);
        assert_eq!(clamp_retention_days(999), 365);
    }

    #[test]
    fn normalizes_and_validates_domains() {
        assert_eq!(
            normalize_retention_domain("  @Alerts.GitHub.COM "),
            Some("alerts.github.com".to_owned())
        );
        assert_eq!(
            normalize_retention_domain("*.promo.example.org"),
            Some("promo.example.org".to_owned())
        );
        assert_eq!(
            normalize_retention_domain("user@Sub.Domain.io"),
            Some("sub.domain.io".to_owned())
        );
        assert_eq!(normalize_retention_domain(""), None);
        assert_eq!(normalize_retention_domain("localhost"), None);
        assert_eq!(normalize_retention_domain("bad..domain.com"), None);
        assert_eq!(normalize_retention_domain("-bad.example.com"), None);
        assert_eq!(normalize_retention_domain("has space.com"), None);
    }

    #[test]
    fn scope_roundtrips_json_and_db() {
        let scopes = [
            RetentionScope::Otp,
            RetentionScope::Promotions,
            RetentionScope::Newsletters,
            RetentionScope::Notifications,
            RetentionScope::SenderDomain {
                domain: "deals.example.com".to_owned(),
            },
        ];
        for scope in scopes {
            let json = serde_json::to_string(&scope).expect("serialize scope");
            let decoded: RetentionScope = serde_json::from_str(&json).expect("deserialize scope");
            assert_eq!(decoded, scope);
            let from_db = RetentionScope::from_db(scope.kind_str(), scope.value_str());
            assert_eq!(from_db, Some(scope));
        }
    }

    #[test]
    fn default_presets_have_safety_guardrails() {
        let presets = default_retention_presets();
        assert_eq!(presets.len(), 4);
        for preset in &presets {
            assert!(preset.exclude_starred);
            assert!(preset.exclude_pinned);
            assert!(preset.exclude_vip);
            assert!(preset.older_than_days >= RETENTION_MIN_DAYS);
            assert!(preset.older_than_days <= RETENTION_MAX_DAYS);
            if matches!(preset.scope, RetentionScope::Otp) {
                assert!(!preset.only_if_read);
                assert_eq!(preset.action, RetentionAction::Trash);
            } else {
                assert!(preset.only_if_read);
                assert_eq!(preset.action, RetentionAction::Archive);
            }
        }
    }
}
