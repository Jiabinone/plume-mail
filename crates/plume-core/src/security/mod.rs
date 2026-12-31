//! Deterministic local-first email security and phishing analysis.
//!
//! Parses RFC 8601 `Authentication-Results` headers (`SPF`, `DKIM`, `DMARC`),
//! detects display-name spoofing, Reply-To domain mismatches, Punycode/homograph
//! domains, and HTML link-text vs destination-domain mismatches.

mod audit;
mod auth;
mod links;
mod policy;

#[cfg(test)]
mod security_tests;

pub use audit::{
    SecurityAuditFinding, SecurityAuditGrade, SecurityAuditReport, SecurityAuditSeverity,
    SecurityAuditSummary, compute_audit_score_and_grade,
};
pub use auth::{AuthCheckStatus, EmailAuthResults, parse_authentication_results};
pub use links::{
    is_punycode_or_homograph_host, normalize_email_address, parse_mailbox, registrable_domain,
};
pub use policy::{apply_domain_trust_policy, domain_lookup_candidates, normalize_policy_domain};

use links::{
    BRAND_RULES, EMBEDDED_EMAIL_RE, FREEMAIL_DOMAINS, contains_ascii_word_phrase,
    domain_matches_suffix, email_domain, extract_html_links_and_mismatches, strip_zero_width,
};
use serde::{Deserialize, Serialize};
use std::collections::BTreeSet;

/// Overall phishing/security risk classification for a message.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SecurityRiskLevel {
    /// No security anomalies detected.
    #[default]
    None,
    /// Suspicious signal worth user awareness (e.g. single SPF/DKIM failure or Reply-To mismatch).
    Caution,
    /// High-confidence phishing or spoofing indicator (e.g. DMARC fail, brand spoof, Punycode, link mismatch).
    High,
}

impl SecurityRiskLevel {
    /// Returns the canonical snake_case string representation for storage.
    pub fn as_str(self) -> &'static str {
        match self {
            Self::None => "none",
            Self::Caution => "caution",
            Self::High => "high",
        }
    }

    /// Parses a stored risk level string.
    pub fn parse_loose(raw: &str) -> Self {
        match raw.trim().to_ascii_lowercase().as_str() {
            "high" => Self::High,
            "caution" => Self::Caution,
            _ => Self::None,
        }
    }
}

/// Specific category of security or phishing signal detected on a message.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SecuritySignalKind {
    /// DMARC authentication failed.
    DmarcFail,
    /// SPF authentication failed.
    SpfFail,
    /// DKIM authentication failed.
    DkimFail,
    /// Display name embeds a different email domain or impersonates a well-known brand.
    DisplayNameSpoof,
    /// Reply-To domain differs from the From sender's registrable domain.
    ReplyToMismatch,
    /// Sender, Reply-To, or link uses Punycode (`xn--`) or mixed-script homograph labels.
    PunycodeOrHomograph,
    /// HTML anchor visible text claims a different host than its `href` destination.
    MismatchedLinks,
    /// Sender domain is explicitly marked as suspicious by a local Domain Trust Policy.
    DomainPolicySuspicious,
    /// Sender domain is explicitly blocked by a local Domain Trust Policy.
    DomainPolicyBlocked,
}

/// User-configured trust classification for a sender domain.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum DomainTrustLevel {
    /// Partner or internal domain: suppresses benign Reply-To/display-name false positives
    /// while strictly preserving hard auth/IDN/link-mismatch defenses.
    Trusted,
    /// Domain flagged for caution: elevates message risk to at least `Caution`.
    Suspicious,
    /// Domain flagged as abusive or impersonated: elevates message risk to `High`.
    Blocked,
}

impl DomainTrustLevel {
    /// Returns the canonical snake_case string representation for storage.
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Trusted => "trusted",
            Self::Suspicious => "suspicious",
            Self::Blocked => "blocked",
        }
    }

    /// Strictly parses a canonical domain trust level string.
    pub fn parse_strict(raw: &str) -> Option<Self> {
        match raw.trim().to_ascii_lowercase().as_str() {
            "trusted" => Some(Self::Trusted),
            "suspicious" => Some(Self::Suspicious),
            "blocked" => Some(Self::Blocked),
            _ => None,
        }
    }
}

/// Persistent domain trust rule configured by the user.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DomainTrustPolicy {
    /// Normalized lowercase domain (e.g. `stripe.com` or `mail.partner.co.uk`).
    pub domain: String,
    /// Applied trust classification.
    pub level: DomainTrustLevel,
    /// Optional user note explaining why this rule exists.
    #[serde(default)]
    pub note: String,
    /// Unix timestamp (seconds) when the policy was created.
    pub created_at_ts: i64,
    /// Unix timestamp (seconds) when the policy was last updated.
    pub updated_at_ts: i64,
}

/// Aggregated tracker-blocking statistics for a single tracker hostname.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TrackerHostStat {
    /// Normalized tracker hostname (e.g. `pixel.mailtrack.io`).
    pub host: String,
    /// Total tracking requests/pixels neutralized for this host.
    pub blocked_count: u64,
    /// Number of scanned messages containing this tracker host.
    pub message_count: u64,
}

/// Aggregated Privacy Shield analytics returned by `security.privacy_stats`.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct PrivacyShieldStats {
    /// Cumulative number of remote trackers blocked across scanned messages.
    pub total_trackers_blocked: u64,
    /// Total number of messages scanned for tracker telemetry.
    pub messages_scanned: u64,
    /// Number of scanned messages that contained at least one blocked tracker.
    pub messages_with_trackers: u64,
    /// Most frequent tracker hosts ordered by `blocked_count` desc, then `host` asc.
    #[serde(default)]
    pub top_tracker_hosts: Vec<TrackerHostStat>,
    /// Count of active `Trusted` domain policies.
    pub trusted_policy_count: usize,
    /// Count of active `Suspicious` domain policies.
    pub suspicious_policy_count: usize,
    /// Count of active `Blocked` domain policies.
    pub blocked_policy_count: usize,
}

/// Individual security finding attached to a [`MessageSecurityReport`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SecuritySignal {
    /// Category of the detected signal.
    pub kind: SecuritySignalKind,
    /// Severity contributed by this signal.
    pub severity: SecurityRiskLevel,
    /// Human-readable technical detail describing the mismatch or failure.
    pub detail: String,
}

/// A link in HTML email whose visible URL/domain contradicts its actual `href` destination host.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MismatchedLink {
    /// Trimmed visible text inside the `<a>` element.
    pub display_text: String,
    /// Actual `href` destination URL.
    pub href: String,
    /// Host extracted from the visible link text.
    pub display_host: String,
    /// Actual destination host extracted from `href`.
    pub target_host: String,
}

/// Complete deterministic security report exposed on `MessageDetail.security`.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct MessageSecurityReport {
    /// Parsed SPF, DKIM, and DMARC authentication statuses.
    #[serde(default)]
    pub auth: EmailAuthResults,
    /// Normalized `Reply-To` email address, if present on the message.
    #[serde(default)]
    pub reply_to: Option<String>,
    /// Highest severity level across all detected signals.
    #[serde(default)]
    pub risk_level: SecurityRiskLevel,
    /// Ordered list of security/phishing signals detected.
    #[serde(default)]
    pub signals: Vec<SecuritySignal>,
    /// HTML links whose visible URL/host disagrees with the actual `href` target host.
    #[serde(default)]
    pub mismatched_links: Vec<MismatchedLink>,
    /// Number of remote tracking pixels / tracker URLs neutralized during HTML sanitization.
    #[serde(default)]
    pub blocked_tracker_count: usize,
    /// Deduplicated tracker hostnames blocked during HTML sanitization.
    #[serde(default)]
    pub tracker_hosts: Vec<String>,
    /// Active domain trust policy level applied to this message, if any.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub applied_policy: Option<DomainTrustLevel>,
    /// Normalized domain of the policy rule that matched this sender, if any.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub policy_domain: Option<String>,
}

/// Inputs required to run deterministic local security analysis on a message.
#[derive(Debug, Clone, Default)]
pub struct SecurityAnalysisInput<'a> {
    /// Parsed SPF/DKIM/DMARC authentication results.
    pub auth: EmailAuthResults,
    /// Sender display name (`From` name), if present.
    pub from_name: Option<&'a str>,
    /// Sender email address (`From` address).
    pub from_addr: &'a str,
    /// Raw or normalized `Reply-To` header value, if present.
    pub reply_to: Option<&'a str>,
    /// Raw or sanitized HTML body, if present.
    pub html_body: Option<&'a str>,
    /// Number of blocked tracking pixels from HTML sanitization.
    pub blocked_tracker_count: usize,
    /// Deduplicated tracker hostnames from HTML sanitization.
    pub tracker_hosts: Vec<String>,
}

/// Runs deterministic phishing, spoofing, authentication, homograph, and link-mismatch analysis.
pub fn analyze_message_security(input: &SecurityAnalysisInput<'_>) -> MessageSecurityReport {
    let mut signals = Vec::new();
    let (parsed_from_name, parsed_from_addr) = parse_mailbox(input.from_addr);
    let effective_from_name = input
        .from_name
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(ToOwned::to_owned)
        .or(parsed_from_name);
    let from_norm = parsed_from_addr.unwrap_or_else(|| input.from_addr.trim().to_lowercase());
    let from_domain = email_domain(&from_norm);
    let from_reg = from_domain.as_deref().map(registrable_domain);

    let reply_to_norm = input.reply_to.and_then(normalize_email_address);
    let reply_to_domain = reply_to_norm.as_deref().and_then(email_domain);

    // 1. Authentication failures
    let spf_failed = input.auth.spf == AuthCheckStatus::Fail;
    let dkim_failed = input.auth.dkim == AuthCheckStatus::Fail;
    let dmarc_failed = input.auth.dmarc == AuthCheckStatus::Fail;
    let any_auth_failure = spf_failed || dkim_failed || dmarc_failed;

    if dmarc_failed {
        signals.push(SecuritySignal {
            kind: SecuritySignalKind::DmarcFail,
            severity: SecurityRiskLevel::High,
            detail: "DMARC authentication failed".to_owned(),
        });
    }
    if spf_failed {
        let severity = if dkim_failed {
            SecurityRiskLevel::High
        } else {
            SecurityRiskLevel::Caution
        };
        signals.push(SecuritySignal {
            kind: SecuritySignalKind::SpfFail,
            severity,
            detail: "SPF authentication failed".to_owned(),
        });
    }
    if dkim_failed {
        let severity = if spf_failed {
            SecurityRiskLevel::High
        } else {
            SecurityRiskLevel::Caution
        };
        signals.push(SecuritySignal {
            kind: SecuritySignalKind::DkimFail,
            severity,
            detail: "DKIM signature verification failed".to_owned(),
        });
    }

    // 2. Display-name spoofing
    if let (Some(raw_display_name), Some(from_dom), Some(from_r)) = (
        effective_from_name.as_deref(),
        from_domain.as_deref(),
        from_reg.as_deref(),
    ) {
        let display_name = strip_zero_width(raw_display_name);
        let mut spoof_detected = false;
        for caps in EMBEDDED_EMAIL_RE.captures_iter(&display_name) {
            let embedded = caps[1].to_ascii_lowercase();
            if let Some(emb_dom) = email_domain(&embedded) {
                let emb_reg = registrable_domain(&emb_dom);
                if emb_reg != from_r {
                    signals.push(SecuritySignal {
                        kind: SecuritySignalKind::DisplayNameSpoof,
                        severity: SecurityRiskLevel::High,
                        detail: format!(
                            "Display name embeds '{embedded}' but sender domain is '{from_dom}'"
                        ),
                    });
                    spoof_detected = true;
                    break;
                }
            }
        }

        if !spoof_detected {
            let lower_name = display_name.to_lowercase();
            for brand in BRAND_RULES {
                let matched_ascii = brand
                    .ascii_tokens
                    .iter()
                    .any(|tok| contains_ascii_word_phrase(&lower_name, tok));
                let matched_cjk = brand
                    .cjk_tokens
                    .iter()
                    .any(|tok| display_name.contains(tok));
                if (matched_ascii || matched_cjk)
                    && !brand
                        .allowed_domains
                        .iter()
                        .any(|allowed| domain_matches_suffix(from_dom, allowed))
                {
                    signals.push(SecuritySignal {
                        kind: SecuritySignalKind::DisplayNameSpoof,
                        severity: SecurityRiskLevel::High,
                        detail: format!(
                            "Display name impersonates {} from unrelated domain '{}'",
                            brand.display_label, from_dom
                        ),
                    });
                    break;
                }
            }
        }
    }

    // 3. Reply-To mismatch
    if let (Some(reply_addr), Some(reply_dom), Some(from_r)) = (
        reply_to_norm.as_deref(),
        reply_to_domain.as_deref(),
        from_reg.as_deref(),
    ) {
        let reply_reg = registrable_domain(reply_dom);
        if reply_reg != from_r {
            let reply_is_freemail = FREEMAIL_DOMAINS.contains(&reply_reg.as_str());
            let from_is_freemail = FREEMAIL_DOMAINS.contains(&from_r);
            let severity = if (reply_is_freemail && !from_is_freemail) || any_auth_failure {
                SecurityRiskLevel::High
            } else {
                SecurityRiskLevel::Caution
            };
            signals.push(SecuritySignal {
                kind: SecuritySignalKind::ReplyToMismatch,
                severity,
                detail: format!("Replies go to '{reply_addr}' ({reply_reg}) instead of '{from_r}'"),
            });
        }
    }

    // 4. HTML link extraction + mismatched links
    let (link_hosts, mismatched_links) = input
        .html_body
        .map(extract_html_links_and_mismatches)
        .unwrap_or_default();

    // 5. Punycode / mixed-script homograph detection across From, Reply-To, and HTML link hosts
    let mut suspicious_hosts = BTreeSet::new();
    if let Some(dom) = from_domain.as_deref()
        && is_punycode_or_homograph_host(dom)
    {
        suspicious_hosts.insert(dom.to_owned());
    }
    if let Some(dom) = reply_to_domain.as_deref()
        && is_punycode_or_homograph_host(dom)
    {
        suspicious_hosts.insert(dom.to_owned());
    }
    for host in &link_hosts {
        if is_punycode_or_homograph_host(host) {
            suspicious_hosts.insert(host.clone());
        }
    }
    if !suspicious_hosts.is_empty() {
        let joined = suspicious_hosts.into_iter().collect::<Vec<_>>().join(", ");
        signals.push(SecuritySignal {
            kind: SecuritySignalKind::PunycodeOrHomograph,
            severity: SecurityRiskLevel::High,
            detail: format!("Suspicious Punycode or mixed-script domain detected: {joined}"),
        });
    }

    if !mismatched_links.is_empty() {
        signals.push(SecuritySignal {
            kind: SecuritySignalKind::MismatchedLinks,
            severity: SecurityRiskLevel::High,
            detail: format!(
                "{} link(s) display a different domain than their actual destination",
                mismatched_links.len()
            ),
        });
    }

    let risk_level = signals
        .iter()
        .map(|s| s.severity)
        .max()
        .unwrap_or(SecurityRiskLevel::None);

    MessageSecurityReport {
        auth: input.auth,
        reply_to: reply_to_norm,
        risk_level,
        signals,
        mismatched_links,
        blocked_tracker_count: input.blocked_tracker_count,
        tracker_hosts: input.tracker_hosts.clone(),
        applied_policy: None,
        policy_domain: None,
    }
}
