//! Deterministic local-first email security and phishing analysis.
//!
//! Parses RFC 8601 `Authentication-Results` headers (`SPF`, `DKIM`, `DMARC`),
//! detects display-name spoofing, Reply-To domain mismatches, Punycode/homograph
//! domains, and HTML link-text vs destination-domain mismatches.

use regex::Regex;
use serde::{Deserialize, Serialize};
use std::collections::{BTreeSet, HashSet};
use std::sync::LazyLock;
use url::Url;

/// Result status for an individual email authentication mechanism (`SPF`, `DKIM`, or `DMARC`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AuthCheckStatus {
    /// Authentication succeeded (`pass`).
    Pass,
    /// Authentication failed (`fail` or `policy`).
    Fail,
    /// Soft failure (`softfail`).
    Softfail,
    /// Neutral or transient/permanent evaluation error (`neutral`, `temperror`, `permerror`).
    Neutral,
    /// Mechanism absent or not evaluated (`none`).
    #[default]
    None,
}

impl AuthCheckStatus {
    /// Returns the canonical snake_case string representation for storage.
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Pass => "pass",
            Self::Fail => "fail",
            Self::Softfail => "softfail",
            Self::Neutral => "neutral",
            Self::None => "none",
        }
    }

    /// Parses a stored or raw authentication status string.
    pub fn parse_loose(raw: &str) -> Self {
        match raw.trim().to_ascii_lowercase().as_str() {
            "pass" => Self::Pass,
            "fail" | "policy" => Self::Fail,
            "softfail" => Self::Softfail,
            "neutral" | "temperror" | "permerror" => Self::Neutral,
            _ => Self::None,
        }
    }
}

/// Aggregated SPF, DKIM, and DMARC authentication results extracted from `Authentication-Results`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct EmailAuthResults {
    /// Sender Policy Framework (SPF) status.
    #[serde(default)]
    pub spf: AuthCheckStatus,
    /// DomainKeys Identified Mail (DKIM) status.
    #[serde(default)]
    pub dkim: AuthCheckStatus,
    /// Domain-based Message Authentication, Reporting, and Conformance (DMARC) status.
    #[serde(default)]
    pub dmarc: AuthCheckStatus,
}

/// Strips RFC 8601 / RFC 5322 parenthesized comments (including nested parentheses),
/// replacing each comment with whitespace so surrounding tokens stay separated.
fn strip_rfc8601_comments(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    let mut depth = 0usize;
    let mut in_quotes = false;
    let mut escaped = false;

    for ch in input.chars() {
        if escaped {
            escaped = false;
            if depth == 0 {
                out.push(ch);
            }
            continue;
        }
        if ch == '\\' && (in_quotes || depth > 0) {
            escaped = true;
            if depth == 0 {
                out.push(ch);
            }
            continue;
        }
        if depth == 0 && ch == '"' {
            in_quotes = !in_quotes;
            out.push(ch);
            continue;
        }
        if !in_quotes {
            if ch == '(' {
                depth += 1;
                if depth == 1 {
                    out.push(' ');
                }
                continue;
            }
            if ch == ')' {
                depth = depth.saturating_sub(1);
                continue;
            }
        }
        if depth == 0 {
            out.push(ch);
        }
    }
    out
}

static FOLDED_HEADER_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"\r?\n[ \t]+").expect("valid folded header regex"));

/// Splits `input` on `delimiter` characters occurring outside double-quoted strings,
/// respecting backslash escapes (`\"`, `\\`) inside quotes.
fn split_outside_quotes(input: &str, delimiter: char) -> Vec<&str> {
    let mut parts = Vec::new();
    let mut start = 0usize;
    let mut in_quotes = false;
    let mut escaped = false;

    for (idx, ch) in input.char_indices() {
        if escaped {
            escaped = false;
            continue;
        }
        if in_quotes && ch == '\\' {
            escaped = true;
            continue;
        }
        if ch == '"' {
            in_quotes = !in_quotes;
            continue;
        }
        if !in_quotes && ch == delimiter {
            parts.push(&input[start..idx]);
            start = idx + ch.len_utf8();
        }
    }
    parts.push(&input[start..]);
    parts
}

/// Extracts the RFC 8601 `authserv-id` from the leading segment before the first `;`.
/// Returns `None` if the segment is empty or contains `=` (indicating `authserv-id` was omitted).
fn extract_authserv_id(segment: &str) -> Option<String> {
    let trimmed = segment.trim();
    if trimmed.is_empty() || trimmed.contains('=') {
        return None;
    }
    let token = trimmed.split_whitespace().next()?;
    if token.is_empty() {
        None
    } else {
        Some(token.to_ascii_lowercase())
    }
}

/// Parses ONLY the leading `method [CFWS] "=" [CFWS] result` pair from a comment-stripped
/// RFC 8601 `resinfo` segment, ignoring any subsequent `reason=` or `ptype.property=` tokens.
fn parse_leading_resinfo_method_result(segment: &str) -> Option<(String, String)> {
    let trimmed = segment.trim_start();
    if trimmed.is_empty() {
        return None;
    }
    let method_end = trimmed
        .find(|c: char| c.is_whitespace() || c == '=')
        .unwrap_or(trimmed.len());
    let method_raw = &trimmed[..method_end];
    if method_raw.is_empty() {
        return None;
    }
    let rest = trimmed[method_end..].trim_start();
    let after_eq = rest.strip_prefix('=')?.trim_start();
    if after_eq.is_empty() {
        return None;
    }
    let result_end = after_eq.find(char::is_whitespace).unwrap_or(after_eq.len());
    let result_clean = after_eq[..result_end].trim_matches(|c: char| !c.is_ascii_alphanumeric());
    if result_clean.is_empty() {
        return None;
    }
    let method_base = method_raw.split_once('/').map_or(method_raw, |(m, ver)| {
        if !ver.is_empty() && ver.chars().all(|c| c.is_ascii_digit()) {
            m
        } else {
            method_raw
        }
    });
    Some((method_base.to_ascii_lowercase(), result_clean.to_owned()))
}

/// Parses an RFC 8601 `Authentication-Results` header value into structured SPF/DKIM/DMARC statuses.
///
/// Unfolds RFC 5322 continuation lines, trusts only the topmost receiving MTA's `authserv-id`
/// (ignoring subsequent headers from different `authserv-id`s or all subsequent headers if the
/// topmost header omitted `authserv-id`), strips nested RFC 8601 comments outside quotes, splits
/// `;` outside double quotes, and parses only the leading `method = result` pair of each `resinfo`
/// segment.
pub fn parse_authentication_results(raw: Option<&str>) -> EmailAuthResults {
    let Some(raw) = raw else {
        return EmailAuthResults::default();
    };
    let unfolded = FOLDED_HEADER_RE.replace_all(raw, " ");
    let mut results = EmailAuthResults::default();
    let mut seen_spf = false;
    let mut seen_dkim = false;
    let mut seen_dmarc = false;
    let mut top_authserv_id: Option<String> = None;
    let mut processed_topmost = false;

    for raw_line in unfolded.lines() {
        let line = raw_line.trim();
        if line.is_empty() {
            continue;
        }
        let stripped = strip_rfc8601_comments(line);
        let segments = split_outside_quotes(&stripped, ';');
        let line_authserv_id = segments.first().and_then(|s| extract_authserv_id(s));

        let resinfo_segments: &[&str] = if !processed_topmost {
            processed_topmost = true;
            top_authserv_id = line_authserv_id;
            if top_authserv_id.is_some() {
                &segments[1..]
            } else {
                &segments[..]
            }
        } else {
            let Some(ref expected_id) = top_authserv_id else {
                break;
            };
            if line_authserv_id.as_deref() != Some(expected_id.as_str()) {
                continue;
            }
            &segments[1..]
        };

        for segment in resinfo_segments {
            let Some((method, val_clean)) = parse_leading_resinfo_method_result(segment) else {
                continue;
            };
            match method.as_str() {
                "spf" if !seen_spf => {
                    results.spf = AuthCheckStatus::parse_loose(&val_clean);
                    seen_spf = true;
                }
                "dkim" if !seen_dkim => {
                    results.dkim = AuthCheckStatus::parse_loose(&val_clean);
                    seen_dkim = true;
                }
                "dmarc" if !seen_dmarc => {
                    results.dmarc = AuthCheckStatus::parse_loose(&val_clean);
                    seen_dmarc = true;
                }
                _ => {}
            }
        }
    }

    results
}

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

static EMBEDDED_EMAIL_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)\b([a-z0-9._%+\-]+@[a-z0-9.\-]+\.[a-z]{2,})\b")
        .expect("valid embedded email regex")
});

static ANCHOR_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r#"(?is)<a\b((?:[^>"']|"[^"]*"|'[^']*')*)>(.*?)</a>"#).expect("valid anchor regex")
});

static HREF_ATTR_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r#"(?i)\bhref\s*=\s*"\s*(https?://[^"]+?)\s*""#).expect("valid href attr regex")
});

static BLOCK_BREAK_TAG_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?is)(?:<br\b[^>]*>|</(?:p|div|li|tr|td)\b[^>]*>)")
        .expect("valid block break tag regex")
});

static HTML_TAG_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"(?s)<[^>]+>").expect("valid html tag regex"));

fn strip_zero_width(input: &str) -> String {
    input
        .chars()
        .filter(|&c| {
            !matches!(
                c,
                '\u{200B}'..='\u{200D}' | '\u{2060}' | '\u{FEFF}' | '\u{00AD}'
            )
        })
        .collect()
}

static BARE_DOMAIN_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)^([a-z0-9](?:[a-z0-9\-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9\-]*[a-z0-9])?)*\.[a-z]{2,})(?::\d+)?(?:[/?#].*)?$")
        .expect("valid bare domain regex")
});

const MULTIPART_PUBLIC_SUFFIXES: &[&str] = &[
    "com.cn", "org.cn", "net.cn", "gov.cn", "edu.cn", "co.uk", "org.uk", "ac.uk", "co.jp",
    "com.au", "com.hk", "com.tw",
];

const FREEMAIL_DOMAINS: &[&str] = &[
    "gmail.com",
    "googlemail.com",
    "yahoo.com",
    "outlook.com",
    "hotmail.com",
    "live.com",
    "icloud.com",
    "me.com",
    "qq.com",
    "163.com",
    "126.com",
    "sina.com",
    "foxmail.com",
    "proton.me",
    "protonmail.com",
    "aol.com",
    "yandex.com",
    "mail.ru",
    "gmx.com",
];

struct BrandRule {
    display_label: &'static str,
    ascii_tokens: &'static [&'static str],
    cjk_tokens: &'static [&'static str],
    allowed_domains: &'static [&'static str],
}

const BRAND_RULES: &[BrandRule] = &[
    BrandRule {
        display_label: "PayPal",
        ascii_tokens: &["paypal"],
        cjk_tokens: &[],
        allowed_domains: &["paypal.com", "paypal.me"],
    },
    BrandRule {
        display_label: "Apple",
        ascii_tokens: &["apple"],
        cjk_tokens: &[],
        allowed_domains: &["apple.com", "icloud.com", "me.com"],
    },
    BrandRule {
        display_label: "Microsoft",
        ascii_tokens: &["microsoft"],
        cjk_tokens: &[],
        allowed_domains: &[
            "microsoft.com",
            "outlook.com",
            "live.com",
            "office.com",
            "office365.com",
            "msn.com",
        ],
    },
    BrandRule {
        display_label: "Google",
        ascii_tokens: &["google"],
        cjk_tokens: &[],
        allowed_domains: &["google.com", "gmail.com", "googlemail.com", "youtube.com"],
    },
    BrandRule {
        display_label: "GitHub",
        ascii_tokens: &["github"],
        cjk_tokens: &[],
        allowed_domains: &["github.com", "github.io"],
    },
    BrandRule {
        display_label: "Stripe",
        ascii_tokens: &["stripe"],
        cjk_tokens: &[],
        allowed_domains: &["stripe.com"],
    },
    BrandRule {
        display_label: "Amazon",
        ascii_tokens: &["amazon"],
        cjk_tokens: &[],
        allowed_domains: &[
            "amazon.com",
            "amazon.co.uk",
            "amazon.co.jp",
            "amazon.de",
            "amazon.cn",
            "amazonaws.com",
        ],
    },
    BrandRule {
        display_label: "Alipay",
        ascii_tokens: &["alipay"],
        cjk_tokens: &["支付宝"],
        allowed_domains: &["alipay.com", "antgroup.com", "antfin.com"],
    },
    BrandRule {
        display_label: "WeChat Pay",
        ascii_tokens: &["wechat pay"],
        cjk_tokens: &["微信支付"],
        allowed_domains: &["qq.com", "wechat.com", "tencent.com", "tenpay.com"],
    },
    BrandRule {
        display_label: "Aliyun",
        ascii_tokens: &["aliyun"],
        cjk_tokens: &["阿里云"],
        allowed_domains: &[
            "aliyun.com",
            "alibabacloud.com",
            "alibaba.com",
            "alibaba-inc.com",
        ],
    },
    BrandRule {
        display_label: "CMB",
        ascii_tokens: &["cmb"],
        cjk_tokens: &["招商银行"],
        allowed_domains: &["cmbchina.com"],
    },
    BrandRule {
        display_label: "ICBC",
        ascii_tokens: &["icbc"],
        cjk_tokens: &["工商银行"],
        allowed_domains: &["icbc.com.cn"],
    },
    BrandRule {
        display_label: "Bank of China",
        ascii_tokens: &["bank of china"],
        cjk_tokens: &["中国银行"],
        allowed_domains: &["boc.cn", "bankofchina.com"],
    },
    BrandRule {
        display_label: "DHL",
        ascii_tokens: &["dhl"],
        cjk_tokens: &[],
        allowed_domains: &["dhl.com", "dhl.de"],
    },
    BrandRule {
        display_label: "FedEx",
        ascii_tokens: &["fedex"],
        cjk_tokens: &[],
        allowed_domains: &["fedex.com"],
    },
];

/// Unquotes an RFC 5322 quoted-string display name (`"..."`), unescaping `\"` and `\\`.
fn unquote_display_name(raw: &str) -> Option<String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return None;
    }
    let unquoted = if trimmed.len() >= 2 && trimmed.starts_with('"') && trimmed.ends_with('"') {
        let inner = &trimmed[1..trimmed.len() - 1];
        let mut out = String::with_capacity(inner.len());
        let mut escaped = false;
        for ch in inner.chars() {
            if escaped {
                out.push(ch);
                escaped = false;
            } else if ch == '\\' {
                escaped = true;
            } else {
                out.push(ch);
            }
        }
        if escaped {
            out.push('\\');
        }
        out
    } else {
        trimmed.to_owned()
    };
    let final_trimmed = unquoted.trim();
    if final_trimmed.is_empty() {
        None
    } else {
        Some(final_trimmed.to_owned())
    }
}

/// Quote-aware RFC 5322 mailbox parser returning `(display_name, normalized_address)`.
///
/// Skips double-quoted strings (`"..."`, honoring `\"` and `\\` escapes) when locating `<addr>`,
/// preventing smuggled angle brackets such as `"<ceo@acme.com>" <attacker@gmail.com>` from
/// hijacking the parsed email address.
pub fn parse_mailbox(raw: &str) -> (Option<String>, Option<String>) {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return (None, None);
    }

    let mut in_quotes = false;
    let mut escaped = false;
    let mut open_angle: Option<usize> = None;
    let mut best_angle: Option<(usize, &str)> = None;

    for (idx, ch) in trimmed.char_indices() {
        if escaped {
            escaped = false;
            continue;
        }
        if in_quotes && ch == '\\' {
            escaped = true;
            continue;
        }
        if ch == '"' {
            in_quotes = !in_quotes;
            continue;
        }
        if !in_quotes {
            if ch == '<' {
                open_angle = Some(idx);
            } else if ch == '>'
                && let Some(start) = open_angle.take()
            {
                let inner = trimmed[start + 1..idx].trim();
                if inner.contains('@') {
                    best_angle = Some((start, inner));
                }
            }
        }
    }

    if let Some((angle_start, inner_addr)) = best_angle {
        let display_name = unquote_display_name(&trimmed[..angle_start]);
        return (display_name, Some(inner_addr.to_lowercase()));
    }

    if trimmed.contains('@') && !trimmed.contains(char::is_whitespace) {
        return (
            None,
            Some(
                trimmed
                    .trim_matches(|c| c == '"' || c == '\'')
                    .to_lowercase(),
            ),
        );
    }

    if let Some(caps) = EMBEDDED_EMAIL_RE.captures(trimmed) {
        return (None, Some(caps[1].to_lowercase()));
    }

    (None, None)
}

/// Extracts and normalizes a bare email address from a raw header value such as
/// `"Support <support@example.com>"` or `"support@example.com"`.
pub fn normalize_email_address(raw: &str) -> Option<String> {
    parse_mailbox(raw).1
}

fn email_domain(addr: &str) -> Option<String> {
    let (_, domain) = addr.trim().rsplit_once('@')?;
    let clean = domain
        .trim()
        .trim_end_matches('.')
        .trim_end_matches('>')
        .to_lowercase();
    if clean.is_empty() { None } else { Some(clean) }
}

/// Computes the registrable domain (eTLD+1) for a hostname with awareness of common
/// multi-part public suffixes such as `.com.cn` and `.co.uk`.
pub fn registrable_domain(host: &str) -> String {
    let clean = host.trim().trim_end_matches('.').to_lowercase();
    let labels: Vec<&str> = clean.split('.').filter(|s| !s.is_empty()).collect();
    if labels.len() <= 2 {
        return labels.join(".");
    }
    let last_two = format!("{}.{}", labels[labels.len() - 2], labels[labels.len() - 1]);
    if MULTIPART_PUBLIC_SUFFIXES.contains(&last_two.as_str()) {
        labels[labels.len() - 3..].join(".")
    } else {
        last_two
    }
}

fn domain_matches_suffix(host: &str, allowed_suffix: &str) -> bool {
    let h = host.trim().trim_end_matches('.').to_lowercase();
    let s = allowed_suffix.trim().trim_end_matches('.').to_lowercase();
    h == s || h.ends_with(&format!(".{s}"))
}

fn contains_ascii_word_phrase(haystack_lower: &str, phrase: &str) -> bool {
    let bytes = haystack_lower.as_bytes();
    let mut search_start = 0;
    while let Some(pos) = haystack_lower[search_start..].find(phrase) {
        let abs_start = search_start + pos;
        let abs_end = abs_start + phrase.len();
        let before_ok = abs_start == 0 || !bytes[abs_start - 1].is_ascii_alphanumeric();
        let after_ok = abs_end == bytes.len() || !bytes[abs_end].is_ascii_alphanumeric();
        if before_ok && after_ok {
            return true;
        }
        search_start = abs_start + 1;
    }
    false
}

fn is_latin(ch: char) -> bool {
    ch.is_ascii_alphabetic() || ('\u{00C0}'..='\u{024F}').contains(&ch)
}

fn is_cyrillic(ch: char) -> bool {
    ('\u{0400}'..='\u{052F}').contains(&ch)
}

fn is_greek(ch: char) -> bool {
    ('\u{0370}'..='\u{03FF}').contains(&ch) || ('\u{1F00}'..='\u{1FFF}').contains(&ch)
}

/// Returns `true` if `host` uses Punycode (`xn--`), IDNA-encodes to Punycode (`xn--`),
/// or mixes Latin with Cyrillic or Greek characters (within a label or across labels, such
/// as whole-script Cyrillic `аррӏе.com`).
pub fn is_punycode_or_homograph_host(host: &str) -> bool {
    let clean = host.trim().trim_end_matches('.');
    if clean.is_empty() {
        return false;
    }

    let mut host_has_latin = false;
    let mut host_has_cyrillic_or_greek = false;

    for label in clean.split('.') {
        if label.is_empty() {
            continue;
        }
        if label.to_ascii_lowercase().starts_with("xn--") {
            return true;
        }
        for ch in label.chars() {
            if is_latin(ch) {
                host_has_latin = true;
            } else if is_cyrillic(ch) || is_greek(ch) {
                host_has_cyrillic_or_greek = true;
            }
            if host_has_latin && host_has_cyrillic_or_greek {
                return true;
            }
        }
    }

    if let Ok(url::Host::Domain(ascii_domain)) = url::Host::parse(clean)
        && ascii_domain
            .split('.')
            .any(|label| label.to_ascii_lowercase().starts_with("xn--"))
    {
        return true;
    }

    false
}

fn extract_visible_host(display_text: &str) -> Option<String> {
    let trimmed = display_text.trim();
    if trimmed.is_empty() || trimmed.contains(char::is_whitespace) {
        return None;
    }
    let lower = trimmed.to_ascii_lowercase();
    if lower.starts_with("http://") || lower.starts_with("https://") {
        let parsed = Url::parse(trimmed).ok()?;
        return parsed.host_str().map(|h| h.to_lowercase());
    }
    if let Some(caps) = BARE_DOMAIN_RE.captures(trimmed) {
        return Some(caps[1].to_lowercase());
    }
    None
}

fn extract_html_links_and_mismatches(html: &str) -> (Vec<String>, Vec<MismatchedLink>) {
    let normalized_html = ammonia::Builder::default().clean(html).to_string();
    let mut link_hosts = BTreeSet::new();
    let mut mismatched = Vec::new();
    let mut seen_mismatches: HashSet<(String, String, String)> = HashSet::new();

    for caps in ANCHOR_RE.captures_iter(&normalized_html) {
        let attrs = caps.get(1).map(|m| m.as_str()).unwrap_or("");
        let Some(href_caps) = HREF_ATTR_RE.captures(attrs) else {
            continue;
        };
        let raw_href = href_caps.get(1).map(|m| m.as_str()).unwrap_or("").trim();
        let href = raw_href.replace("&amp;", "&").trim().to_owned();
        let Ok(parsed_href) = Url::parse(&href) else {
            continue;
        };
        let Some(target_host_raw) = parsed_href.host_str() else {
            continue;
        };
        let target_host = target_host_raw.to_lowercase();
        link_hosts.insert(target_host.clone());

        let inner_raw = caps.get(2).map(|m| m.as_str()).unwrap_or("");
        let with_block_breaks = BLOCK_BREAK_TAG_RE.replace_all(inner_raw, " ");
        let stripped_tags = HTML_TAG_RE.replace_all(&with_block_breaks, "");
        let decoded = stripped_tags.replace("&amp;", "&");
        let display_text = strip_zero_width(&decoded)
            .split_whitespace()
            .collect::<Vec<_>>()
            .join(" ");

        let has_userinfo = !parsed_href.username().is_empty() || parsed_href.password().is_some();
        let visible_host = extract_visible_host(&display_text);

        if has_userinfo {
            let display_host = visible_host.unwrap_or_else(|| {
                let user = parsed_href.username().trim();
                if !user.is_empty() {
                    user.to_lowercase()
                } else {
                    target_host.clone()
                }
            });
            let effective_display_text = if display_text.is_empty() {
                href.clone()
            } else {
                display_text
            };
            let dedup_key = (display_host.clone(), target_host.clone(), href.clone());
            if seen_mismatches.insert(dedup_key) {
                mismatched.push(MismatchedLink {
                    display_text: effective_display_text,
                    href,
                    display_host,
                    target_host,
                });
            }
            continue;
        }

        if let Some(display_host) = visible_host {
            let display_norm = display_host.strip_prefix("www.").unwrap_or(&display_host);
            let target_norm = target_host.strip_prefix("www.").unwrap_or(&target_host);
            let display_reg = registrable_domain(display_norm);
            let target_reg = registrable_domain(target_norm);
            if display_reg != target_reg {
                let dedup_key = (display_host.clone(), target_host.clone(), href.clone());
                if seen_mismatches.insert(dedup_key) {
                    mismatched.push(MismatchedLink {
                        display_text,
                        href,
                        display_host,
                        target_host,
                    });
                }
            }
        }
    }

    (link_hosts.into_iter().collect(), mismatched)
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

/// Validates and normalizes a domain or email address for a [`DomainTrustPolicy`].
///
/// Extracts the host if an email address or RFC 5322 mailbox is provided, trims whitespace,
/// lowercases ASCII, strips leading/trailing dots, and rejects empty strings, wildcards,
/// URLs/schemes/paths, spaces, IP literals, and single-label or malformed hostnames.
pub fn normalize_policy_domain(raw: &str) -> Result<String, String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return Err("Domain cannot be empty".to_owned());
    }
    if trimmed.contains("://") {
        return Err(
            "Enter a bare domain name without schemes, paths, ports, or wildcards".to_owned(),
        );
    }

    let host_candidate = if trimmed.contains('@') {
        if let Some((_, addr)) = {
            let (name, addr) = parse_mailbox(trimmed);
            addr.map(|a| (name, a))
        } {
            let (_, dom) = addr
                .rsplit_once('@')
                .ok_or_else(|| "Invalid email address".to_owned())?;
            dom.to_owned()
        } else {
            return Err("Invalid email address".to_owned());
        }
    } else {
        trimmed.to_owned()
    };

    if host_candidate.chars().any(char::is_whitespace) {
        return Err("Domain cannot contain whitespace".to_owned());
    }
    if host_candidate.contains('/')
        || host_candidate.contains('?')
        || host_candidate.contains('#')
        || host_candidate.contains('*')
        || host_candidate.contains(':')
    {
        return Err(
            "Enter a bare domain name without schemes, paths, ports, or wildcards".to_owned(),
        );
    }

    let stripped = host_candidate.trim().trim_matches('.');
    if stripped.is_empty() {
        return Err("Invalid domain length".to_owned());
    }

    let clean = if stripped.is_ascii() {
        stripped.to_ascii_lowercase()
    } else {
        match url::Host::parse(stripped) {
            Ok(url::Host::Domain(ascii_dom)) => ascii_dom.trim_matches('.').to_ascii_lowercase(),
            Ok(url::Host::Ipv4(_)) | Ok(url::Host::Ipv6(_)) => {
                return Err("IP addresses are not supported as domain policies".to_owned());
            }
            Err(_) => return Err("Domain contains unsupported characters".to_owned()),
        }
    };
    if clean.is_empty() || clean.len() > 253 {
        return Err("Invalid domain length".to_owned());
    }
    if clean.parse::<std::net::IpAddr>().is_ok() {
        return Err("IP addresses are not supported as domain policies".to_owned());
    }

    let labels: Vec<&str> = clean.split('.').collect();
    if labels.len() < 2 {
        return Err("Domain must include at least two labels (e.g. example.com)".to_owned());
    }
    for label in &labels {
        if label.is_empty() || label.len() > 63 {
            return Err("Domain contains an empty or overly long label".to_owned());
        }
        if label.starts_with('-') || label.ends_with('-') {
            return Err("Domain labels cannot start or end with a hyphen".to_owned());
        }
        if !label
            .bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-')
        {
            return Err("Domain contains unsupported characters".to_owned());
        }
    }

    let tld = labels[labels.len() - 1];
    let valid_tld = (tld.len() >= 2 && tld.bytes().all(|b| b.is_ascii_lowercase()))
        || (tld.starts_with("xn--") && tld.len() >= 6);
    if !valid_tld {
        return Err("Domain must end with a valid top-level domain".to_owned());
    }
    if MULTIPART_PUBLIC_SUFFIXES.contains(&clean.as_str()) {
        return Err(
            "Domain cannot be a bare public suffix (include a registrable domain, e.g. example.co.uk)"
                .to_owned(),
        );
    }

    Ok(clean)
}

/// Returns ordered domain lookup candidates from most-specific to least-specific,
/// stopping before single-label TLDs and common multi-part public suffixes (e.g. `com.cn`, `co.uk`).
pub fn domain_lookup_candidates(domain: &str) -> Vec<String> {
    let clean = domain.trim().trim_matches('.').to_ascii_lowercase();
    let labels: Vec<&str> = clean.split('.').filter(|s| !s.is_empty()).collect();
    if labels.len() < 2 {
        return Vec::new();
    }

    let last_two = format!("{}.{}", labels[labels.len() - 2], labels[labels.len() - 1]);
    let min_labels = if MULTIPART_PUBLIC_SUFFIXES.contains(&last_two.as_str()) {
        3
    } else {
        2
    };
    if labels.len() < min_labels {
        return Vec::new();
    }

    let mut out = Vec::with_capacity(labels.len() - min_labels + 1);
    for start in 0..=(labels.len() - min_labels) {
        out.push(labels[start..].join("."));
    }
    out
}

fn is_hard_security_signal(kind: SecuritySignalKind) -> bool {
    matches!(
        kind,
        SecuritySignalKind::DmarcFail
            | SecuritySignalKind::SpfFail
            | SecuritySignalKind::DkimFail
            | SecuritySignalKind::PunycodeOrHomograph
            | SecuritySignalKind::MismatchedLinks
    )
}

/// Deterministically applies a [`DomainTrustPolicy`] to an evaluated [`MessageSecurityReport`].
///
/// Safety invariants:
/// - `Trusted` suppresses benign soft signals (`ReplyToMismatch`, `DisplayNameSpoof`) ONLY when
///   no hard authentication, Punycode/IDN, or link-mismatch failure exists. It **never** removes
///   or downgrades `SPF`/`DKIM`/`DMARC` failures, Punycode/homograph warnings, or mismatched links.
/// - `Suspicious` appends a `DomainPolicySuspicious` signal and elevates risk to at least `Caution`.
/// - `Blocked` appends a `DomainPolicyBlocked` signal and elevates risk to `High`.
pub fn apply_domain_trust_policy(
    report: &mut MessageSecurityReport,
    policy: Option<&DomainTrustPolicy>,
) {
    report.signals.retain(|s| {
        !matches!(
            s.kind,
            SecuritySignalKind::DomainPolicySuspicious | SecuritySignalKind::DomainPolicyBlocked
        )
    });

    let Some(policy) = policy else {
        report.applied_policy = None;
        report.policy_domain = None;
        report.risk_level = report
            .signals
            .iter()
            .map(|s| s.severity)
            .max()
            .unwrap_or(SecurityRiskLevel::None);
        return;
    };

    report.applied_policy = Some(policy.level);
    report.policy_domain = Some(policy.domain.clone());

    match policy.level {
        DomainTrustLevel::Trusted => {
            let has_hard_failure = report
                .signals
                .iter()
                .any(|s| is_hard_security_signal(s.kind))
                || report.auth.spf == AuthCheckStatus::Fail
                || report.auth.dkim == AuthCheckStatus::Fail
                || report.auth.dmarc == AuthCheckStatus::Fail
                || !report.mismatched_links.is_empty();

            if !has_hard_failure {
                report.signals.retain(|s| {
                    !matches!(
                        s.kind,
                        SecuritySignalKind::ReplyToMismatch | SecuritySignalKind::DisplayNameSpoof
                    )
                });
            }
        }
        DomainTrustLevel::Suspicious => {
            let detail = if policy.note.trim().is_empty() {
                format!(
                    "Domain '{}' is marked suspicious by local policy",
                    policy.domain
                )
            } else {
                format!(
                    "Domain '{}' is marked suspicious by local policy: {}",
                    policy.domain,
                    policy.note.trim()
                )
            };
            report.signals.push(SecuritySignal {
                kind: SecuritySignalKind::DomainPolicySuspicious,
                severity: SecurityRiskLevel::Caution,
                detail,
            });
        }
        DomainTrustLevel::Blocked => {
            let detail = if policy.note.trim().is_empty() {
                format!("Domain '{}' is blocked by local policy", policy.domain)
            } else {
                format!(
                    "Domain '{}' is blocked by local policy: {}",
                    policy.domain,
                    policy.note.trim()
                )
            };
            report.signals.push(SecuritySignal {
                kind: SecuritySignalKind::DomainPolicyBlocked,
                severity: SecurityRiskLevel::High,
                detail,
            });
        }
    }

    report.risk_level = report
        .signals
        .iter()
        .map(|s| s.severity)
        .max()
        .unwrap_or(SecurityRiskLevel::None);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_rfc8601_authentication_results_with_nested_comments_and_topmost_precedence() {
        let header = concat!(
            "mx.google.com;\n",
            "  dkim=pass (2048-bit key (rsa-sha256) header.d=github.com) header.i=@github.com;\n",
            "  spf=softfail (google.com: domain of sender (nested (info)) designates 1.2.3.4) smtp.mailfrom=a@b.com;\n",
            "  dmarc=fail (p=REJECT sp=REJECT dis=NONE) header.from=paypal.com\n",
            "legacy.relay.example;\n",
            "  dkim=fail; spf=pass; dmarc=pass",
        );
        let res = parse_authentication_results(Some(header));
        assert_eq!(res.dkim, AuthCheckStatus::Pass);
        assert_eq!(res.spf, AuthCheckStatus::Softfail);
        assert_eq!(res.dmarc, AuthCheckStatus::Fail);

        let err_header = "mx.example.com; spf=temperror; dkim=permerror; dmarc=policy";
        let err_res = parse_authentication_results(Some(err_header));
        assert_eq!(err_res.spf, AuthCheckStatus::Neutral);
        assert_eq!(err_res.dkim, AuthCheckStatus::Neutral);
        assert_eq!(err_res.dmarc, AuthCheckStatus::Fail);

        assert_eq!(
            parse_authentication_results(None),
            EmailAuthResults::default()
        );
    }

    #[test]
    fn authentication_results_blocks_quoted_forging_lower_mta_forging_and_handles_cfws() {
        // 1. Quoted ptype.property value containing fake dkim=pass / dmarc=pass must NOT forge pass
        let quoted_forge =
            r#"mx.google.com; spf=fail smtp.mailfrom="x dkim=pass dmarc=pass "@attacker.com"#;
        let res_quoted = parse_authentication_results(Some(quoted_forge));
        assert_eq!(res_quoted.spf, AuthCheckStatus::Fail);
        assert_eq!(res_quoted.dkim, AuthCheckStatus::None);
        assert_eq!(res_quoted.dmarc, AuthCheckStatus::None);

        // Quoted semicolon inside property value must NOT split into a fake resinfo segment
        let quoted_semi =
            r#"mx.google.com; spf=fail smtp.mailfrom="x; dkim=pass; dmarc=pass"@attacker.com"#;
        let res_semi = parse_authentication_results(Some(quoted_semi));
        assert_eq!(res_semi.spf, AuthCheckStatus::Fail);
        assert_eq!(res_semi.dkim, AuthCheckStatus::None);
        assert_eq!(res_semi.dmarc, AuthCheckStatus::None);

        // 2. Lower forged header with different authserv-id MUST NOT fill missing mechanisms in topmost header
        let lower_forged = "mx.google.com; spf=fail\nforged.attacker; dkim=pass; dmarc=pass";
        let res_lower = parse_authentication_results(Some(lower_forged));
        assert_eq!(res_lower.spf, AuthCheckStatus::Fail);
        assert_eq!(res_lower.dkim, AuthCheckStatus::None);
        assert_eq!(res_lower.dmarc, AuthCheckStatus::None);

        // Same authserv-id (case-insensitive) on a second header IS trusted
        let same_mta = "mx.google.com; spf=pass\r\nMX.GOOGLE.COM;\r\n\tdkim=pass; dmarc=pass";
        let res_same = parse_authentication_results(Some(same_mta));
        assert_eq!(res_same.spf, AuthCheckStatus::Pass);
        assert_eq!(res_same.dkim, AuthCheckStatus::Pass);
        assert_eq!(res_same.dmarc, AuthCheckStatus::Pass);

        // Topmost header omitting authserv-id MUST ignore all subsequent header lines
        let no_authserv = "spf=fail\nforged.attacker; dkim=pass; dmarc=pass";
        let res_no_authserv = parse_authentication_results(Some(no_authserv));
        assert_eq!(res_no_authserv.spf, AuthCheckStatus::Fail);
        assert_eq!(res_no_authserv.dkim, AuthCheckStatus::None);
        assert_eq!(res_no_authserv.dmarc, AuthCheckStatus::None);

        // 3. CFWS around '=' must parse as Fail/Pass
        let cfws = "mx.google.com;\r\n  spf = fail (bad ip) smtp.mailfrom=evil@attacker.com;\r\n  dkim (rsa) = (ok) pass;\r\n  dmarc = fail reason=\"dkim=pass\"";
        let res_cfws = parse_authentication_results(Some(cfws));
        assert_eq!(res_cfws.spf, AuthCheckStatus::Fail);
        assert_eq!(res_cfws.dkim, AuthCheckStatus::Pass);
        assert_eq!(res_cfws.dmarc, AuthCheckStatus::Fail);
    }

    #[test]
    fn detects_auth_failures_with_expected_risk_levels() {
        let dmarc_fail = analyze_message_security(&SecurityAnalysisInput {
            auth: EmailAuthResults {
                spf: AuthCheckStatus::Pass,
                dkim: AuthCheckStatus::Pass,
                dmarc: AuthCheckStatus::Fail,
            },
            from_addr: "alerts@bank.example",
            ..Default::default()
        });
        assert_eq!(dmarc_fail.risk_level, SecurityRiskLevel::High);
        assert!(
            dmarc_fail
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::DmarcFail
                    && s.severity == SecurityRiskLevel::High)
        );

        let both_fail = analyze_message_security(&SecurityAnalysisInput {
            auth: EmailAuthResults {
                spf: AuthCheckStatus::Fail,
                dkim: AuthCheckStatus::Fail,
                dmarc: AuthCheckStatus::None,
            },
            from_addr: "alerts@bank.example",
            ..Default::default()
        });
        assert_eq!(both_fail.risk_level, SecurityRiskLevel::High);

        let single_spf = analyze_message_security(&SecurityAnalysisInput {
            auth: EmailAuthResults {
                spf: AuthCheckStatus::Fail,
                dkim: AuthCheckStatus::Pass,
                dmarc: AuthCheckStatus::Pass,
            },
            from_addr: "alerts@bank.example",
            ..Default::default()
        });
        assert_eq!(single_spf.risk_level, SecurityRiskLevel::Caution);
        assert!(
            single_spf
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::SpfFail
                    && s.severity == SecurityRiskLevel::Caution)
        );
    }

    #[test]
    fn detects_display_name_spoofing_without_false_positives() {
        let email_spoof = analyze_message_security(&SecurityAnalysisInput {
            from_name: Some("ceo@acme.com"),
            from_addr: "evil@attacker.xyz",
            ..Default::default()
        });
        assert_eq!(email_spoof.risk_level, SecurityRiskLevel::High);
        assert!(
            email_spoof
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::DisplayNameSpoof)
        );

        let brand_spoof = analyze_message_security(&SecurityAnalysisInput {
            from_name: Some("PayPal Security"),
            from_addr: "alert@random.example",
            ..Default::default()
        });
        assert_eq!(brand_spoof.risk_level, SecurityRiskLevel::High);
        assert!(
            brand_spoof
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::DisplayNameSpoof)
        );

        let zh_brand_spoof = analyze_message_security(&SecurityAnalysisInput {
            from_name: Some("支付宝官方客服"),
            from_addr: "notice@phish-pay.xyz",
            ..Default::default()
        });
        assert_eq!(zh_brand_spoof.risk_level, SecurityRiskLevel::High);

        let legit_brand = analyze_message_security(&SecurityAnalysisInput {
            from_name: Some("GitHub"),
            from_addr: "notifications@github.com",
            ..Default::default()
        });
        assert_eq!(legit_brand.risk_level, SecurityRiskLevel::None);
        assert!(legit_brand.signals.is_empty());
    }

    #[test]
    fn detects_quoted_angle_smuggling_zero_width_and_second_embedded_email_spoofs() {
        // 1. Quoted <...> smuggling in From / Reply-To
        let raw_smuggled = r#""<ceo@acme.com>" <attacker@gmail.com>"#;
        assert_eq!(
            parse_mailbox(raw_smuggled),
            (
                Some("<ceo@acme.com>".to_owned()),
                Some("attacker@gmail.com".to_owned())
            )
        );
        assert_eq!(
            parse_mailbox(r#""Quoted \"CEO\"" <ceo@acme.com>"#),
            (
                Some("Quoted \"CEO\"".to_owned()),
                Some("ceo@acme.com".to_owned())
            )
        );
        assert_eq!(
            normalize_email_address(raw_smuggled).as_deref(),
            Some("attacker@gmail.com")
        );

        let fallback_spoof = analyze_message_security(&SecurityAnalysisInput {
            from_name: None,
            from_addr: raw_smuggled,
            ..Default::default()
        });
        assert_eq!(fallback_spoof.risk_level, SecurityRiskLevel::High);
        assert!(
            fallback_spoof
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::DisplayNameSpoof)
        );

        // 2. Zero-width characters hiding brand or email in display_name
        let zw_brand = analyze_message_security(&SecurityAnalysisInput {
            from_name: Some("Pay\u{200B}Pal Security"),
            from_addr: "alert@random.example",
            ..Default::default()
        });
        assert_eq!(zw_brand.risk_level, SecurityRiskLevel::High);
        assert!(
            zw_brand
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::DisplayNameSpoof)
        );

        // 3. Second embedded email in display_name must not be masked by first matching sender
        let second_email = analyze_message_security(&SecurityAnalysisInput {
            from_name: Some("evil@attacker.xyz / ceo@acme.com"),
            from_addr: "evil@attacker.xyz",
            ..Default::default()
        });
        assert_eq!(second_email.risk_level, SecurityRiskLevel::High);
        assert!(
            second_email
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::DisplayNameSpoof)
        );
    }

    #[test]
    fn detects_reply_to_mismatch_with_multipart_tld_awareness() {
        // Legitimate subdomain under .com.cn must produce zero false positives.
        let legit_cn = analyze_message_security(&SecurityAnalysisInput {
            from_name: Some("Navicat Offers"),
            from_addr: "offers@marketing.navicat.com.cn",
            reply_to: Some("Support <support@navicat.com.cn>"),
            ..Default::default()
        });
        assert_eq!(legit_cn.risk_level, SecurityRiskLevel::None);
        assert!(legit_cn.signals.is_empty());
        assert_eq!(legit_cn.reply_to.as_deref(), Some("support@navicat.com.cn"));

        // Different corporate domain -> Caution
        let diff_corp = analyze_message_security(&SecurityAnalysisInput {
            from_addr: "billing@acme.com",
            reply_to: Some("billing@partner-agency.org"),
            ..Default::default()
        });
        assert_eq!(diff_corp.risk_level, SecurityRiskLevel::Caution);
        assert!(
            diff_corp
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::ReplyToMismatch
                    && s.severity == SecurityRiskLevel::Caution)
        );

        // Freemail Reply-To from corporate From -> High
        let freemail_escalated = analyze_message_security(&SecurityAnalysisInput {
            from_addr: "ceo@acme.com",
            reply_to: Some("ceo.urgent@gmail.com"),
            ..Default::default()
        });
        assert_eq!(freemail_escalated.risk_level, SecurityRiskLevel::High);
        assert!(
            freemail_escalated
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::ReplyToMismatch
                    && s.severity == SecurityRiskLevel::High)
        );
    }

    #[test]
    fn detects_punycode_and_mixed_script_homographs_across_sender_reply_to_and_links() {
        let punycode_sender = analyze_message_security(&SecurityAnalysisInput {
            from_addr: "security@xn--pple-43d.com",
            ..Default::default()
        });
        assert_eq!(punycode_sender.risk_level, SecurityRiskLevel::High);
        assert!(
            punycode_sender
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::PunycodeOrHomograph
                    && s.severity == SecurityRiskLevel::High)
        );

        // Cyrillic 'а' (U+0430) mixed with Latin "pple"
        let homograph_reply = analyze_message_security(&SecurityAnalysisInput {
            from_addr: "help@safe.example",
            reply_to: Some("support@\u{0430}pple.com"),
            ..Default::default()
        });
        assert_eq!(homograph_reply.risk_level, SecurityRiskLevel::High);
        assert!(
            homograph_reply
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::PunycodeOrHomograph)
        );

        // Punycode link in HTML body
        let punycode_link = analyze_message_security(&SecurityAnalysisInput {
            from_addr: "news@safe.example",
            html_body: Some(r#"<a href="https://xn--pypal-4ve.com/login">Sign in</a>"#),
            ..Default::default()
        });
        assert_eq!(punycode_link.risk_level, SecurityRiskLevel::High);
        assert!(
            punycode_link
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::PunycodeOrHomograph)
        );

        // Whole-script Cyrillic label ("аррӏе") + Latin TLD (".com")
        let whole_cyrillic = "\u{0430}\u{0440}\u{0440}\u{04CF}\u{0435}.com";
        assert!(
            is_punycode_or_homograph_host(whole_cyrillic),
            "whole-script Cyrillic + Latin TLD must be flagged"
        );
        // Whole-script Greek label + Latin TLD
        let whole_greek = "\u{03C0}\u{03B1}\u{03C5}\u{03C0}\u{03B1}\u{03BB}.com";
        assert!(
            is_punycode_or_homograph_host(whole_greek),
            "whole-script Greek + Latin TLD must be flagged"
        );
        assert!(!is_punycode_or_homograph_host("apple.com"));
        assert!(!is_punycode_or_homograph_host("marketing.navicat.com.cn"));

        let whole_script_sender = analyze_message_security(&SecurityAnalysisInput {
            from_addr: &format!("security@{whole_cyrillic}"),
            ..Default::default()
        });
        assert_eq!(whole_script_sender.risk_level, SecurityRiskLevel::High);
        assert!(
            whole_script_sender
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::PunycodeOrHomograph)
        );
    }

    #[test]
    fn detects_mismatched_html_links_and_deduplicates_without_false_positives() {
        let html = r#"
            <p><a href="https://evil-phish.example/login"><span>https://www.paypal.com/verify</span></a></p>
            <p><a href="https://evil-phish.example/login">https://www.paypal.com/verify</a></p>
            <p><a href="https://steal.example/a">apple.com/account</a></p>
            <p><a href="https://github.com/plume/mail">https://www.github.com/plume/mail</a></p>
            <p><a href="https://marketing.navicat.com.cn/deal">navicat.com.cn/deal</a></p>
            <p><a href="https://docs.example.com/guide">Read the guide</a></p>
        "#;
        let report = analyze_message_security(&SecurityAnalysisInput {
            from_addr: "notice@example.com",
            html_body: Some(html),
            ..Default::default()
        });
        assert_eq!(report.risk_level, SecurityRiskLevel::High);
        assert!(
            report
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::MismatchedLinks
                    && s.severity == SecurityRiskLevel::High)
        );
        assert_eq!(report.mismatched_links.len(), 2);
        assert_eq!(report.mismatched_links[0].display_host, "www.paypal.com");
        assert_eq!(report.mismatched_links[0].target_host, "evil-phish.example");
        assert_eq!(
            report.mismatched_links[0].href,
            "https://evil-phish.example/login"
        );
        assert_eq!(report.mismatched_links[1].display_host, "apple.com");
        assert_eq!(report.mismatched_links[1].target_host, "steal.example");
    }

    #[test]
    fn detects_html_parser_differential_evasions_and_url_userinfo_spoofing() {
        let cases: &[(&str, &str)] = &[
            (
                "entity_encoded_href",
                r#"<a href="https://&#x65;vil.com/auth">https://www.paypal.com/verify</a>"#,
            ),
            (
                "unquoted_href",
                r#"<a href=https://evil.com/auth>https://www.paypal.com/verify</a>"#,
            ),
            (
                "leading_space_href",
                r#"<a href=" https://evil.com/auth">https://www.paypal.com/verify</a>"#,
            ),
            (
                "gt_in_title_attr",
                r#"<a title="1 > 2" href="https://evil.com/auth">https://www.paypal.com/verify</a>"#,
            ),
            (
                "inline_span_split",
                r#"<a href="https://evil.com/auth">https://www.<span>paypal</span>.com/verify</a>"#,
            ),
            (
                "zero_width_split",
                "<a href=\"https://evil.com/auth\">pay\u{200B}pal.com</a>",
            ),
            (
                "userinfo_spoof_plain_text",
                r#"<a href="https://www.paypal.com@evil.com/login">Sign in</a>"#,
            ),
            (
                "userinfo_spoof_matching_text",
                r#"<a href="https://www.paypal.com@evil.com/login">https://www.paypal.com/login</a>"#,
            ),
        ];

        for (label, html) in cases {
            let report = analyze_message_security(&SecurityAnalysisInput {
                from_addr: "notice@example.com",
                html_body: Some(html),
                ..Default::default()
            });
            assert_eq!(
                report.risk_level,
                SecurityRiskLevel::High,
                "case '{label}' must be flagged High risk"
            );
            assert!(
                report
                    .signals
                    .iter()
                    .any(|s| s.kind == SecuritySignalKind::MismatchedLinks),
                "case '{label}' must emit MismatchedLinks signal"
            );
            assert_eq!(
                report.mismatched_links.len(),
                1,
                "case '{label}' must produce 1 MismatchedLink, got {:?}",
                report.mismatched_links
            );
            assert_eq!(
                report.mismatched_links[0].target_host, "evil.com",
                "case '{label}' target_host mismatch"
            );
        }
    }

    #[test]
    fn serializes_security_report_using_locked_snake_case_contract() {
        let report = MessageSecurityReport {
            auth: EmailAuthResults {
                spf: AuthCheckStatus::Softfail,
                dkim: AuthCheckStatus::Pass,
                dmarc: AuthCheckStatus::Fail,
            },
            reply_to: Some("scam@gmail.com".to_owned()),
            risk_level: SecurityRiskLevel::High,
            signals: vec![SecuritySignal {
                kind: SecuritySignalKind::DmarcFail,
                severity: SecurityRiskLevel::High,
                detail: "DMARC failed".to_owned(),
            }],
            mismatched_links: vec![MismatchedLink {
                display_text: "https://paypal.com".to_owned(),
                href: "https://evil.example".to_owned(),
                display_host: "paypal.com".to_owned(),
                target_host: "evil.example".to_owned(),
            }],
            blocked_tracker_count: 2,
            tracker_hosts: vec!["track.example.com".to_owned()],
            applied_policy: None,
            policy_domain: None,
        };
        let val = serde_json::to_value(&report).expect("serialize report");
        assert_eq!(val["auth"]["spf"], "softfail");
        assert_eq!(val["auth"]["dkim"], "pass");
        assert_eq!(val["auth"]["dmarc"], "fail");
        assert_eq!(val["risk_level"], "high");
        assert_eq!(val["signals"][0]["kind"], "dmarc_fail");
        assert_eq!(val["signals"][0]["severity"], "high");
        assert_eq!(val["mismatched_links"][0]["display_host"], "paypal.com");
        assert_eq!(val["blocked_tracker_count"], 2);
        assert_eq!(val["tracker_hosts"][0], "track.example.com");

        let roundtrip: MessageSecurityReport =
            serde_json::from_value(val).expect("deserialize report");
        assert_eq!(roundtrip, report);
    }

    #[test]
    fn normalizes_policy_domains_and_rejects_invalid_inputs() {
        assert_eq!(
            normalize_policy_domain("  Stripe.COM. ").unwrap(),
            "stripe.com"
        );
        assert_eq!(
            normalize_policy_domain("billing@mail.Partner.CO.UK").unwrap(),
            "mail.partner.co.uk"
        );
        assert_eq!(
            normalize_policy_domain("Support <support@sub-1.example.org>").unwrap(),
            "sub-1.example.org"
        );
        assert_eq!(
            normalize_policy_domain(".example.com.").unwrap(),
            "example.com"
        );

        for invalid in [
            "",
            "   ",
            "localhost",
            "com",
            "*.example.com",
            "https://example.com",
            "example.com/path",
            "example.com:443",
            "bad domain.com",
            "192.168.1.1",
            "[::1]",
            "-bad.example.com",
            "bad-.example.com",
            "a..b.com",
            "user@",
            "@",
            "foo.123",
        ] {
            assert!(
                normalize_policy_domain(invalid).is_err(),
                "expected '{invalid}' to be rejected"
            );
        }
    }

    #[test]
    fn computes_domain_lookup_candidates_without_public_suffixes() {
        assert_eq!(
            domain_lookup_candidates("a.b.partner.com"),
            vec!["a.b.partner.com", "b.partner.com", "partner.com"]
        );
        assert_eq!(
            domain_lookup_candidates("mail.corp.com.cn"),
            vec!["mail.corp.com.cn", "corp.com.cn"]
        );
        assert_eq!(domain_lookup_candidates("stripe.com"), vec!["stripe.com"]);
    }

    #[test]
    fn trusted_policy_suppresses_benign_reply_to_and_display_noise() {
        let mut report = analyze_message_security(&SecurityAnalysisInput {
            auth: EmailAuthResults {
                spf: AuthCheckStatus::Pass,
                dkim: AuthCheckStatus::Pass,
                dmarc: AuthCheckStatus::Pass,
            },
            from_name: Some("Partner Billing"),
            from_addr: "billing@partner.com",
            reply_to: Some("support@partner-helpdesk.io"),
            ..Default::default()
        });
        assert_eq!(report.risk_level, SecurityRiskLevel::Caution);
        assert!(
            report
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::ReplyToMismatch)
        );

        let trusted = DomainTrustPolicy {
            domain: "partner.com".to_owned(),
            level: DomainTrustLevel::Trusted,
            note: "Official partner".to_owned(),
            created_at_ts: 100,
            updated_at_ts: 100,
        };
        apply_domain_trust_policy(&mut report, Some(&trusted));
        assert_eq!(report.applied_policy, Some(DomainTrustLevel::Trusted));
        assert_eq!(report.policy_domain.as_deref(), Some("partner.com"));
        assert_eq!(report.risk_level, SecurityRiskLevel::None);
        assert!(report.signals.is_empty());
    }

    #[test]
    fn trusted_policy_never_suppresses_hard_phishing_or_auth_failures() {
        let trusted = DomainTrustPolicy {
            domain: "stripe.com".to_owned(),
            level: DomainTrustLevel::Trusted,
            note: "Verified partner".to_owned(),
            created_at_ts: 100,
            updated_at_ts: 100,
        };

        // 1. DMARC fail must NEVER be suppressed
        let mut dmarc_report = analyze_message_security(&SecurityAnalysisInput {
            auth: EmailAuthResults {
                spf: AuthCheckStatus::Pass,
                dkim: AuthCheckStatus::Pass,
                dmarc: AuthCheckStatus::Fail,
            },
            from_addr: "billing@stripe.com",
            ..Default::default()
        });
        apply_domain_trust_policy(&mut dmarc_report, Some(&trusted));
        assert_eq!(dmarc_report.risk_level, SecurityRiskLevel::High);
        assert!(
            dmarc_report
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::DmarcFail)
        );

        // 2. Single SPF fail must NEVER be suppressed
        let mut spf_report = analyze_message_security(&SecurityAnalysisInput {
            auth: EmailAuthResults {
                spf: AuthCheckStatus::Fail,
                dkim: AuthCheckStatus::Pass,
                dmarc: AuthCheckStatus::Pass,
            },
            from_addr: "billing@stripe.com",
            ..Default::default()
        });
        apply_domain_trust_policy(&mut spf_report, Some(&trusted));
        assert_eq!(spf_report.risk_level, SecurityRiskLevel::Caution);
        assert!(
            spf_report
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::SpfFail)
        );

        // 3. Single DKIM fail must NEVER be suppressed
        let mut dkim_report = analyze_message_security(&SecurityAnalysisInput {
            auth: EmailAuthResults {
                spf: AuthCheckStatus::Pass,
                dkim: AuthCheckStatus::Fail,
                dmarc: AuthCheckStatus::Pass,
            },
            from_addr: "billing@stripe.com",
            ..Default::default()
        });
        apply_domain_trust_policy(&mut dkim_report, Some(&trusted));
        assert_eq!(dkim_report.risk_level, SecurityRiskLevel::Caution);
        assert!(
            dkim_report
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::DkimFail)
        );

        // 4. Punycode / homograph must NEVER be suppressed
        let mut idn_report = analyze_message_security(&SecurityAnalysisInput {
            from_addr: "billing@stripe.com",
            html_body: Some(r#"<a href="https://xn--pypal-4ve.com/login">Verify</a>"#),
            ..Default::default()
        });
        apply_domain_trust_policy(&mut idn_report, Some(&trusted));
        assert_eq!(idn_report.risk_level, SecurityRiskLevel::High);
        assert!(
            idn_report
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::PunycodeOrHomograph)
        );

        // 5. Deceptive mismatched link must NEVER be suppressed
        let mut link_report = analyze_message_security(&SecurityAnalysisInput {
            from_addr: "billing@stripe.com",
            html_body: Some(r#"<a href="https://evil.example/steal">https://stripe.com/pay</a>"#),
            ..Default::default()
        });
        apply_domain_trust_policy(&mut link_report, Some(&trusted));
        assert_eq!(link_report.risk_level, SecurityRiskLevel::High);
        assert!(
            link_report
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::MismatchedLinks)
        );
    }

    #[test]
    fn suspicious_and_blocked_policies_elevate_risk_and_record_signal() {
        let mut clean = analyze_message_security(&SecurityAnalysisInput {
            auth: EmailAuthResults {
                spf: AuthCheckStatus::Pass,
                dkim: AuthCheckStatus::Pass,
                dmarc: AuthCheckStatus::Pass,
            },
            from_addr: "alerts@sketchy.example",
            ..Default::default()
        });
        assert_eq!(clean.risk_level, SecurityRiskLevel::None);

        let suspicious = DomainTrustPolicy {
            domain: "sketchy.example".to_owned(),
            level: DomainTrustLevel::Suspicious,
            note: "Repeated cold outreach".to_owned(),
            created_at_ts: 100,
            updated_at_ts: 100,
        };
        apply_domain_trust_policy(&mut clean, Some(&suspicious));
        assert_eq!(clean.risk_level, SecurityRiskLevel::Caution);
        assert_eq!(clean.applied_policy, Some(DomainTrustLevel::Suspicious));
        assert!(
            clean
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::DomainPolicySuspicious)
        );

        let blocked = DomainTrustPolicy {
            domain: "sketchy.example".to_owned(),
            level: DomainTrustLevel::Blocked,
            note: "Confirmed spammer".to_owned(),
            created_at_ts: 100,
            updated_at_ts: 200,
        };
        apply_domain_trust_policy(&mut clean, Some(&blocked));
        assert_eq!(clean.risk_level, SecurityRiskLevel::High);
        assert_eq!(clean.applied_policy, Some(DomainTrustLevel::Blocked));
        assert!(
            !clean
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::DomainPolicySuspicious)
        );
        assert!(
            clean
                .signals
                .iter()
                .any(|s| s.kind == SecuritySignalKind::DomainPolicyBlocked)
        );
    }

    #[test]
    fn normalize_policy_domain_rejects_bare_multipart_public_suffixes() {
        for suffix in [
            "co.uk",
            "com.cn",
            "co.jp",
            "COM.AU",
            "org.uk",
            "edu.cn",
            "com.hk",
            "com.tw",
            "billing@co.uk",
            "alerts@com.cn",
        ] {
            assert!(
                normalize_policy_domain(suffix).is_err(),
                "Expected bare public suffix '{suffix}' to be rejected"
            );
        }

        assert_eq!(
            normalize_policy_domain("partner.co.uk").unwrap(),
            "partner.co.uk"
        );
        assert_eq!(
            normalize_policy_domain("mail.partner.com.cn").unwrap(),
            "mail.partner.com.cn"
        );
        assert_eq!(
            normalize_policy_domain("billing@shop.co.jp").unwrap(),
            "shop.co.jp"
        );
    }

    #[test]
    fn normalize_policy_domain_handles_utf8_idn_and_rfc5322_display_names() {
        // UTF-8 IDN domains and email addresses normalize to Punycode ASCII
        assert_eq!(
            normalize_policy_domain("bücher.de").unwrap(),
            "xn--bcher-kva.de"
        );
        assert_eq!(
            normalize_policy_domain("alerts@bücher.de").unwrap(),
            "xn--bcher-kva.de"
        );
        assert_eq!(
            normalize_policy_domain("测试.中国").unwrap(),
            "xn--0zwm56d.xn--fiqs8s"
        );
        assert_eq!(
            normalize_policy_domain("mail.bücher.de").unwrap(),
            "mail.xn--bcher-kva.de"
        );

        // RFC 5322 display names containing ':', '/', '?', '#', '*' are allowed when host is clean
        assert_eq!(
            normalize_policy_domain("\"Support: Billing / APAC\" <billing@partner.example.com>")
                .unwrap(),
            "partner.example.com"
        );
        assert_eq!(
            normalize_policy_domain("Alert #42 *Urgent* ? <notify@bücher.de>").unwrap(),
            "xn--bcher-kva.de"
        );

        // URLs with schemes, paths, ports, or wildcards in the host are still rejected
        for bad in [
            "https://example.com",
            "https://user@example.com/path",
            "example.com/path",
            "example.com:8443",
            "*.example.com",
            "user@example.com:8443",
            "user@example.com/path",
        ] {
            assert!(
                normalize_policy_domain(bad).is_err(),
                "Expected invalid domain/URL '{bad}' to be rejected"
            );
        }
    }
}
