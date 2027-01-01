#![forbid(unsafe_code)]

use serde::{Deserialize, Serialize};
use std::collections::HashSet;

pub const OOO_MIN_COOLDOWN_DAYS: u32 = 1;
pub const OOO_MAX_COOLDOWN_DAYS: u32 = 30;
pub const OOO_DEFAULT_COOLDOWN_DAYS: u32 = 7;
pub const OOO_DEFAULT_SUBJECT_PREFIX: &str = "Out of Office:";

/// RFC 3834 local-part prefixes/names that identify automated or non-human senders.
const AUTOMATED_LOCAL_PARTS: &[&str] = &[
    "no-reply",
    "noreply",
    "do-not-reply",
    "donotreply",
    "mailer-daemon",
    "postmaster",
    "bounce",
    "bounces",
    "notifications",
    "notification",
    "auto-reply",
    "autoreply",
];

/// Per-account Out-of-Office (Vacation Auto-Responder) configuration.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OutOfOfficeConfig {
    pub account_id: String,
    #[serde(default)]
    pub enabled: bool,
    #[serde(default)]
    pub start_ts: Option<i64>,
    #[serde(default)]
    pub end_ts: Option<i64>,
    #[serde(default = "default_subject_prefix")]
    pub subject_prefix: String,
    #[serde(default)]
    pub body_template: String,
    #[serde(default)]
    pub only_known_senders: bool,
    #[serde(default = "default_cooldown_days")]
    pub reply_once_per_sender_days: u32,
    #[serde(default)]
    pub excluded_domains: Vec<String>,
    #[serde(default)]
    pub updated_at_ts: i64,
}

fn default_subject_prefix() -> String {
    OOO_DEFAULT_SUBJECT_PREFIX.to_owned()
}

fn default_cooldown_days() -> u32 {
    OOO_DEFAULT_COOLDOWN_DAYS
}

impl OutOfOfficeConfig {
    /// Creates a sensible disabled default configuration for an account.
    pub fn default_for_account(account_id: impl Into<String>) -> Self {
        Self {
            account_id: account_id.into(),
            enabled: false,
            start_ts: None,
            end_ts: None,
            subject_prefix: OOO_DEFAULT_SUBJECT_PREFIX.to_owned(),
            body_template: String::new(),
            only_known_senders: false,
            reply_once_per_sender_days: OOO_DEFAULT_COOLDOWN_DAYS,
            excluded_domains: Vec::new(),
            updated_at_ts: 0,
        }
    }

    /// Validates and normalizes the configuration in place.
    ///
    /// - Rejects empty `account_id`
    /// - Rejects inverted schedule windows (`end_ts < start_ts`)
    /// - Clamps `reply_once_per_sender_days` to `1..=30`
    /// - Normalizes `subject_prefix` and lowercase deduplicated `excluded_domains`
    pub fn validate_and_normalize(&mut self) -> Result<(), String> {
        self.account_id = self.account_id.trim().to_owned();
        if self.account_id.is_empty() {
            return Err("account_id must not be empty".to_owned());
        }

        if let (Some(start), Some(end)) = (self.start_ts, self.end_ts)
            && end < start
        {
            return Err("end_ts must be greater than or equal to start_ts".to_owned());
        }

        self.reply_once_per_sender_days = self
            .reply_once_per_sender_days
            .clamp(OOO_MIN_COOLDOWN_DAYS, OOO_MAX_COOLDOWN_DAYS);

        let trimmed_prefix = self.subject_prefix.trim();
        self.subject_prefix = if trimmed_prefix.is_empty() {
            OOO_DEFAULT_SUBJECT_PREFIX.to_owned()
        } else {
            trimmed_prefix.to_owned()
        };

        self.body_template = self.body_template.trim().to_owned();

        let mut seen = HashSet::new();
        let mut normalized_domains = Vec::new();
        for raw in &self.excluded_domains {
            if let Some(domain) = normalize_excluded_domain(raw)
                && seen.insert(domain.clone())
            {
                normalized_domains.push(domain);
            }
        }
        self.excluded_domains = normalized_domains;

        Ok(())
    }
}

/// Normalizes a domain pattern for OOO exclusion matching.
pub fn normalize_excluded_domain(raw: &str) -> Option<String> {
    let trimmed = raw
        .trim()
        .trim_start_matches('*')
        .trim_start_matches('.')
        .trim_start_matches('@')
        .trim_end_matches('.')
        .to_ascii_lowercase();
    if trimmed.is_empty() || !trimmed.contains('.') || trimmed.contains(char::is_whitespace) {
        return None;
    }
    Some(trimmed)
}

/// Structured RFC 3834 reason why an incoming message is skipped for auto-reply.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum OutOfOfficeSkipReason {
    Disabled,
    OutsideSchedule,
    SelfSender,
    AutomatedOrList,
    ExcludedDomain,
    CooldownActive,
    NotKnownSender,
}

/// Result of RFC 3834 Out-of-Office eligibility evaluation.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "decision", content = "reason", rename_all = "snake_case")]
pub enum OutOfOfficeDecision {
    Eligible,
    Skip(OutOfOfficeSkipReason),
}

impl OutOfOfficeDecision {
    pub fn is_eligible(self) -> bool {
        matches!(self, Self::Eligible)
    }

    pub fn skip_reason(self) -> Option<OutOfOfficeSkipReason> {
        match self {
            Self::Eligible => None,
            Self::Skip(reason) => Some(reason),
        }
    }
}

/// Input context for evaluating whether a single incoming message should receive an OOO reply.
#[derive(Debug, Clone, Copy)]
pub struct OutOfOfficeEvalInput<'a> {
    pub account_email: &'a str,
    pub sender_addr: &'a str,
    pub is_automated: bool,
    pub list_unsubscribe_url: Option<&'a str>,
    pub list_unsubscribe_mailto: Option<&'a str>,
    pub is_known_sender: bool,
    pub last_replied_ts: Option<i64>,
    pub now_ts: i64,
}

/// Dry-run preview item for a recent inbox message.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OutOfOfficePreviewItem {
    pub message_id: String,
    pub sender_name: Option<String>,
    pub sender_addr: String,
    pub subject: String,
    pub date_ts: i64,
    pub eligible: bool,
    pub skip_reason: Option<OutOfOfficeSkipReason>,
}

/// Dry-run preview report returned by `accounts.preview_ooo`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OutOfOfficePreviewReport {
    pub account_id: String,
    pub evaluated_at_ts: i64,
    pub eligible_count: usize,
    pub skipped_count: usize,
    pub items: Vec<OutOfOfficePreviewItem>,
}

/// Rendered Out-of-Office auto-reply payload with RFC 3834 loop-prevention headers.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RenderedOutOfOfficeReply {
    pub subject: String,
    pub body: String,
    pub auto_submitted: String,
    pub precedence: String,
}

/// Persisted cooldown audit log entry for an Out-of-Office auto-reply.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OutOfOfficeReplyLogEntry {
    pub account_id: String,
    pub sender_addr: String,
    pub last_replied_ts: i64,
}

/// Validates and trims an outgoing RFC 822 header value against CR/LF and control-char injection.
/// Returns `None` if the value is empty/whitespace or contains any control character (including `\r`, `\n`, `\0`).
pub fn sanitize_header_value(raw: &str) -> Option<String> {
    if raw.chars().any(char::is_control) {
        return None;
    }
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        None
    } else {
        Some(trimmed.to_owned())
    }
}

/// Evaluates whether an incoming message is eligible for an Out-of-Office auto-reply,
/// strictly enforcing RFC 3834 loop-prevention guardrails.
pub fn evaluate_ooo_eligibility(
    config: &OutOfOfficeConfig,
    input: &OutOfOfficeEvalInput<'_>,
) -> OutOfOfficeDecision {
    if !config.enabled {
        return OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::Disabled);
    }

    if let Some(start_ts) = config.start_ts
        && input.now_ts < start_ts
    {
        return OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::OutsideSchedule);
    }
    if let Some(end_ts) = config.end_ts
        && input.now_ts > end_ts
    {
        return OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::OutsideSchedule);
    }

    let sender = input.sender_addr.trim().to_ascii_lowercase();
    let account = input.account_email.trim().to_ascii_lowercase();

    if sender.is_empty() {
        return OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::AutomatedOrList);
    }
    if !account.is_empty() && sender == account {
        return OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::SelfSender);
    }

    let has_list_unsubscribe = input
        .list_unsubscribe_url
        .is_some_and(|u| !u.trim().is_empty())
        || input
            .list_unsubscribe_mailto
            .is_some_and(|m| !m.trim().is_empty());

    if input.is_automated || has_list_unsubscribe || is_automated_sender_address(&sender) {
        return OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::AutomatedOrList);
    }

    if let Some(domain) = extract_email_domain(&sender)
        && domain_is_excluded(domain, &config.excluded_domains)
    {
        return OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::ExcludedDomain);
    }

    if let Some(last_replied_ts) = input.last_replied_ts {
        let cooldown_days = i64::from(
            config
                .reply_once_per_sender_days
                .clamp(OOO_MIN_COOLDOWN_DAYS, OOO_MAX_COOLDOWN_DAYS),
        );
        let cooldown_secs = cooldown_days.saturating_mul(86_400);
        let elapsed = input.now_ts.saturating_sub(last_replied_ts);
        if elapsed < cooldown_secs {
            return OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::CooldownActive);
        }
    }

    if config.only_known_senders && !input.is_known_sender {
        return OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::NotKnownSender);
    }

    OutOfOfficeDecision::Eligible
}

/// Renders an Out-of-Office reply subject and body with RFC 3834 `Auto-Submitted: auto-replied`.
pub fn render_ooo_reply(
    config: &OutOfOfficeConfig,
    original_subject: &str,
) -> RenderedOutOfOfficeReply {
    let prefix = {
        let trimmed = config.subject_prefix.trim();
        if trimmed.is_empty() {
            OOO_DEFAULT_SUBJECT_PREFIX
        } else {
            trimmed
        }
    };
    let clean_subject = original_subject.trim();
    let subject = if clean_subject.is_empty() {
        prefix.to_owned()
    } else if clean_subject
        .to_ascii_lowercase()
        .starts_with(&prefix.to_ascii_lowercase())
    {
        clean_subject.to_owned()
    } else {
        format!("{prefix} {clean_subject}")
    };

    RenderedOutOfOfficeReply {
        subject,
        body: config.body_template.trim().to_owned(),
        auto_submitted: "auto-replied".to_owned(),
        precedence: "bulk".to_owned(),
    }
}

fn is_automated_sender_address(normalized_addr: &str) -> bool {
    let Some((local, _domain)) = normalized_addr.split_once('@') else {
        return true;
    };
    if local.is_empty() {
        return true;
    }
    AUTOMATED_LOCAL_PARTS.iter().any(|token| {
        local == *token
            || local.starts_with(&format!("{token}+"))
            || local.starts_with(&format!("{token}-"))
            || local.starts_with(&format!("{token}."))
            || local.starts_with(&format!("{token}_"))
    })
}

fn extract_email_domain(normalized_addr: &str) -> Option<&str> {
    let (_, domain) = normalized_addr.split_once('@')?;
    let trimmed = domain.trim().trim_end_matches('.');
    if trimmed.is_empty() {
        None
    } else {
        Some(trimmed)
    }
}

fn domain_is_excluded(sender_domain: &str, excluded_domains: &[String]) -> bool {
    excluded_domains.iter().any(|raw| {
        let Some(pattern) = normalize_excluded_domain(raw) else {
            return false;
        };
        sender_domain == pattern || sender_domain.ends_with(&format!(".{pattern}"))
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn active_config() -> OutOfOfficeConfig {
        OutOfOfficeConfig {
            account_id: "acct-work".to_owned(),
            enabled: true,
            start_ts: Some(1_700_000_000),
            end_ts: Some(1_700_500_000),
            subject_prefix: "Out of Office:".to_owned(),
            body_template: "I am away until Monday.".to_owned(),
            only_known_senders: false,
            reply_once_per_sender_days: 7,
            excluded_domains: vec!["spam-corp.example".to_owned()],
            updated_at_ts: 1_700_000_000,
        }
    }

    fn base_input<'a>() -> OutOfOfficeEvalInput<'a> {
        OutOfOfficeEvalInput {
            account_email: "me@studio.dev",
            sender_addr: "alice@partner.io",
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            is_known_sender: true,
            last_replied_ts: None,
            now_ts: 1_700_100_000,
        }
    }

    #[test]
    fn validate_and_normalize_clamps_cooldown_and_deduplicates_domains() {
        let mut cfg = OutOfOfficeConfig {
            account_id: "  acct-1  ".to_owned(),
            enabled: true,
            start_ts: Some(100),
            end_ts: Some(200),
            subject_prefix: "   ".to_owned(),
            body_template: "  Back soon!  ".to_owned(),
            only_known_senders: true,
            reply_once_per_sender_days: 99,
            excluded_domains: vec![
                "  @Example.COM ".to_owned(),
                "*.example.com".to_owned(),
                "invalid".to_owned(),
                "news.org.".to_owned(),
            ],
            updated_at_ts: 0,
        };
        assert!(cfg.validate_and_normalize().is_ok());
        assert_eq!(cfg.account_id, "acct-1");
        assert_eq!(cfg.reply_once_per_sender_days, OOO_MAX_COOLDOWN_DAYS);
        assert_eq!(cfg.subject_prefix, OOO_DEFAULT_SUBJECT_PREFIX);
        assert_eq!(cfg.body_template, "Back soon!");
        assert_eq!(
            cfg.excluded_domains,
            vec!["example.com".to_owned(), "news.org".to_owned()]
        );

        cfg.reply_once_per_sender_days = 0;
        assert!(cfg.validate_and_normalize().is_ok());
        assert_eq!(cfg.reply_once_per_sender_days, OOO_MIN_COOLDOWN_DAYS);
    }

    #[test]
    fn validate_rejects_inverted_schedule_and_empty_account_id() {
        let mut cfg = active_config();
        cfg.start_ts = Some(500);
        cfg.end_ts = Some(400);
        assert!(cfg.validate_and_normalize().is_err());

        let mut empty_acct = active_config();
        empty_acct.account_id = "   ".to_owned();
        assert!(empty_acct.validate_and_normalize().is_err());
    }

    #[test]
    fn evaluate_skips_disabled_and_outside_schedule() {
        let mut cfg = active_config();
        cfg.enabled = false;
        assert_eq!(
            evaluate_ooo_eligibility(&cfg, &base_input()),
            OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::Disabled)
        );

        cfg.enabled = true;
        let mut early = base_input();
        early.now_ts = 1_699_999_999;
        assert_eq!(
            evaluate_ooo_eligibility(&cfg, &early),
            OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::OutsideSchedule)
        );

        let mut late = base_input();
        late.now_ts = 1_700_500_001;
        assert_eq!(
            evaluate_ooo_eligibility(&cfg, &late),
            OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::OutsideSchedule)
        );
    }

    #[test]
    fn evaluate_enforces_rfc3834_loop_prevention_guards() {
        let cfg = active_config();

        // Self-sender
        let mut self_input = base_input();
        self_input.sender_addr = "ME@STUDIO.DEV";
        assert_eq!(
            evaluate_ooo_eligibility(&cfg, &self_input),
            OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::SelfSender)
        );

        // Automated flag
        let mut auto_flag = base_input();
        auto_flag.is_automated = true;
        assert_eq!(
            evaluate_ooo_eligibility(&cfg, &auto_flag),
            OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::AutomatedOrList)
        );

        // List-Unsubscribe header
        let mut list_unsub = base_input();
        list_unsub.list_unsubscribe_url = Some("https://lists.example.com/unsub");
        assert_eq!(
            evaluate_ooo_eligibility(&cfg, &list_unsub),
            OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::AutomatedOrList)
        );

        // Automated local-parts
        for addr in [
            "no-reply@github.com",
            "noreply+alerts@stripe.com",
            "mailer-daemon@mx.google.com",
            "postmaster@company.org",
            "bounce-123@mailgun.net",
            "notifications@linear.app",
        ] {
            let mut input = base_input();
            input.sender_addr = addr;
            assert_eq!(
                evaluate_ooo_eligibility(&cfg, &input),
                OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::AutomatedOrList),
                "expected {addr} to be skipped as automated"
            );
        }
    }

    #[test]
    fn evaluate_enforces_excluded_domains_cooldown_and_known_senders() {
        let mut cfg = active_config();

        // Exact & subdomain exclusion
        let mut excluded = base_input();
        excluded.sender_addr = "team@mail.spam-corp.example";
        assert_eq!(
            evaluate_ooo_eligibility(&cfg, &excluded),
            OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::ExcludedDomain)
        );

        // Active cooldown (replied 2 days ago, cooldown = 7 days)
        let mut recent = base_input();
        recent.last_replied_ts = Some(recent.now_ts - 2 * 86_400);
        assert_eq!(
            evaluate_ooo_eligibility(&cfg, &recent),
            OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::CooldownActive)
        );

        // Cooldown expired (replied 8 days ago)
        let mut expired = base_input();
        expired.last_replied_ts = Some(expired.now_ts - 8 * 86_400);
        assert_eq!(
            evaluate_ooo_eligibility(&cfg, &expired),
            OutOfOfficeDecision::Eligible
        );

        // Only known senders
        cfg.only_known_senders = true;
        let mut unknown = base_input();
        unknown.is_known_sender = false;
        assert_eq!(
            evaluate_ooo_eligibility(&cfg, &unknown),
            OutOfOfficeDecision::Skip(OutOfOfficeSkipReason::NotKnownSender)
        );

        // Eligible human known sender
        assert_eq!(
            evaluate_ooo_eligibility(&cfg, &base_input()),
            OutOfOfficeDecision::Eligible
        );
    }

    #[test]
    fn render_ooo_reply_formats_subject_without_double_prefix() {
        let cfg = active_config();
        let reply = render_ooo_reply(&cfg, "Q4 Roadmap Sync");
        assert_eq!(reply.subject, "Out of Office: Q4 Roadmap Sync");
        assert_eq!(reply.body, "I am away until Monday.");
        assert_eq!(reply.auto_submitted, "auto-replied");
        assert_eq!(reply.precedence, "bulk");

        let already_prefixed = render_ooo_reply(&cfg, "Out of Office: Q4 Roadmap Sync");
        assert_eq!(already_prefixed.subject, "Out of Office: Q4 Roadmap Sync");
    }

    #[test]
    fn sanitize_header_value_rejects_crlf_and_control_chars() {
        assert_eq!(
            sanitize_header_value("  auto-replied  "),
            Some("auto-replied".to_owned())
        );
        assert_eq!(sanitize_header_value(""), None);
        assert_eq!(sanitize_header_value("   \t "), None);
        assert_eq!(
            sanitize_header_value("auto-replied\r\nBcc: evil@attacker.com"),
            None
        );
        assert_eq!(sanitize_header_value("auto-replied\nX-Inject: 1"), None);
        assert_eq!(sanitize_header_value("auto-replied\r"), None);
        assert_eq!(sanitize_header_value("auto-replied\0"), None);
    }

    #[test]
    fn reply_log_entry_serde_round_trip() {
        let entry = OutOfOfficeReplyLogEntry {
            account_id: "acct-work".to_owned(),
            sender_addr: "alice@partner.io".to_owned(),
            last_replied_ts: 1_700_123_456,
        };
        let json = serde_json::to_string(&entry).unwrap();
        let decoded: OutOfOfficeReplyLogEntry = serde_json::from_str(&json).unwrap();
        assert_eq!(decoded, entry);
    }
}
