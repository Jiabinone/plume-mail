#![forbid(unsafe_code)]

use std::collections::{BTreeMap, BTreeSet};
use std::fmt;

use clap::{Subcommand, ValueEnum};
use plume_core::security::{
    SecurityAuditGrade as DaemonAuditGrade, SecurityAuditReport as DaemonAuditReport,
    SecurityAuditSeverity as DaemonAuditSeverity, domain_lookup_candidates,
    is_punycode_or_homograph_host, normalize_policy_domain as core_norm, parse_mailbox,
};
use plume_core::{DomainTrustLevel, DomainTrustPolicy, PrivacyShieldStats, TrackerHostStat};
use serde::{Deserialize, Serialize};
use serde_json::Value;

pub(crate) use crate::audit_exec::{run_audit, run_security_policy};
#[cfg(test)]
pub(crate) use crate::audit_exec::{run_audit_with_io, run_security_policy_with_io};
pub use crate::audit_render::{render_audit_markdown, render_audit_text};
use crate::commands::ExitCode;

const HIGH_RISK_EXIT_CODE: i32 = 1;

/// Output format for `plume audit` when `--json` is not enabled.
#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum)]
pub enum AuditFormat {
    Text,
    Markdown,
}

/// CLI argument representation of [`DomainTrustLevel`].
#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum)]
pub enum DomainPolicyLevelArg {
    Trusted,
    Suspicious,
    Blocked,
}

impl DomainPolicyLevelArg {
    /// Converts the CLI enum into the core domain trust level.
    pub fn to_domain_trust_level(self) -> DomainTrustLevel {
        match self {
            Self::Trusted => DomainTrustLevel::Trusted,
            Self::Suspicious => DomainTrustLevel::Suspicious,
            Self::Blocked => DomainTrustLevel::Blocked,
        }
    }
}

/// Subcommands for `plume security`.
#[derive(Debug, Clone, Subcommand)]
pub enum SecurityPolicyAction {
    /// List configured domain trust policies
    List {
        #[arg(long, value_enum)]
        level: Option<DomainPolicyLevelArg>,
    },
    /// Create or update a domain trust policy
    Set {
        domain: String,
        #[arg(long, value_enum)]
        level: DomainPolicyLevelArg,
        #[arg(long)]
        note: Option<String>,
    },
    /// Delete a domain trust policy
    Delete { domain: String },
}

/// Overall security grade assigned to a local inbox audit report.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub enum AuditGrade {
    A,
    B,
    C,
    D,
    F,
}

impl AuditGrade {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::A => "A",
            Self::B => "B",
            Self::C => "C",
            Self::D => "D",
            Self::F => "F",
        }
    }
}

impl fmt::Display for AuditGrade {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.as_str())
    }
}

/// Severity level of an individual audit finding.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AuditSeverity {
    High,
    Medium,
    Low,
}

impl AuditSeverity {
    pub fn as_label(self) -> &'static str {
        match self {
            Self::High => "HIGH",
            Self::Medium => "MEDIUM",
            Self::Low => "LOW",
        }
    }
}

/// Individual security or privacy finding surfaced by `plume audit`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AuditFinding {
    pub severity: AuditSeverity,
    pub category: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub message_id: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sender: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub subject: Option<String>,
    pub detail: String,
}

/// Domain trust policy inventory counts.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct AuditPolicyCounts {
    pub trusted: usize,
    pub suspicious: usize,
    pub blocked: usize,
    pub total: usize,
}

/// Privacy Shield tracker telemetry summary.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct AuditPrivacySummary {
    pub total_trackers_blocked: u64,
    pub messages_scanned: u64,
    pub messages_with_trackers: u64,
    #[serde(default)]
    pub top_tracker_hosts: Vec<TrackerHostStat>,
}

/// Aggregated local inbox security & privacy audit report.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SecurityAuditReport {
    pub grade: AuditGrade,
    pub score: u8,
    pub messages_audited: usize,
    pub high_risk_count: usize,
    pub medium_risk_count: usize,
    pub low_risk_count: usize,
    pub privacy: AuditPrivacySummary,
    pub policies: AuditPolicyCounts,
    pub findings: Vec<AuditFinding>,
    pub recommendations: Vec<String>,
}

impl SecurityAuditReport {
    /// Returns true if any high-severity finding is present.
    pub fn has_high_risk(&self) -> bool {
        self.high_risk_count > 0
    }

    /// Computes the CLI exit code given `--fail-on-high`.
    pub fn exit_code(&self, fail_on_high: bool) -> i32 {
        if fail_on_high && self.has_high_risk() {
            HIGH_RISK_EXIT_CODE
        } else {
            ExitCode::Ok as i32
        }
    }
}

/// Validates and normalizes a domain name or email address for policy operations.
pub fn normalize_policy_domain(raw: &str) -> Result<String, String> {
    core_norm(raw)
}

struct MsgMeta {
    id: Option<String>,
    sender: Option<String>,
    subject: Option<String>,
}

pub(crate) struct FindingSink {
    pub(crate) findings: Vec<AuditFinding>,
    seen: BTreeSet<(Option<String>, String)>,
}

impl FindingSink {
    fn new() -> Self {
        Self {
            findings: Vec::new(),
            seen: BTreeSet::new(),
        }
    }

    pub(crate) fn push(&mut self, finding: AuditFinding) {
        let key = (finding.message_id.clone(), finding.category.clone());
        if self.seen.insert(key) {
            self.findings.push(finding);
        }
    }

    fn add(
        &mut self,
        meta: &MsgMeta,
        severity: AuditSeverity,
        category: &str,
        detail: impl Into<String>,
    ) {
        self.push(AuditFinding {
            severity,
            category: category.to_owned(),
            message_id: meta.id.clone(),
            sender: meta.sender.clone(),
            subject: meta.subject.clone(),
            detail: detail.into(),
        });
    }
}

/// Aggregates Privacy Shield stats, domain policies, and daemon `security.audit_inbox`
/// report into a deterministic [`SecurityAuditReport`].
pub fn build_audit_report_from_daemon(
    privacy_stats: &Value,
    policies: &Value,
    daemon: &DaemonAuditReport,
) -> SecurityAuditReport {
    let stats = parse_privacy_stats(privacy_stats);
    let parsed_policies = parse_policies(policies);
    let policy_counts = compute_policy_counts(&stats, &parsed_policies);
    let trackers_blocked = stats
        .total_trackers_blocked
        .max(daemon.summary.trackers_blocked);

    let mut sink = FindingSink::new();
    for f in &daemon.findings {
        let severity = match f.severity {
            DaemonAuditSeverity::High => AuditSeverity::High,
            DaemonAuditSeverity::Medium => AuditSeverity::Medium,
            DaemonAuditSeverity::Low => AuditSeverity::Low,
        };
        sink.push(AuditFinding {
            severity,
            category: f.category.clone(),
            message_id: f.message_id.clone(),
            sender: (!f.sender_addr.trim().is_empty()).then(|| f.sender_addr.trim().to_owned()),
            subject: f.subject.clone(),
            detail: f.detail.clone(),
        });
    }
    push_tracker_density_finding(&mut sink, trackers_blocked, &stats);
    let findings = sort_findings(sink.findings);
    let high_risk_count = findings
        .iter()
        .filter(|f| f.severity == AuditSeverity::High)
        .count()
        .max(daemon.summary.high_risk_count as usize);
    let medium_risk_count = findings
        .iter()
        .filter(|f| f.severity == AuditSeverity::Medium)
        .count();
    let low_risk_count = findings
        .iter()
        .filter(|f| f.severity == AuditSeverity::Low)
        .count();
    let grade = match daemon.grade {
        DaemonAuditGrade::A => AuditGrade::A,
        DaemonAuditGrade::B => AuditGrade::B,
        DaemonAuditGrade::C => AuditGrade::C,
        DaemonAuditGrade::D => AuditGrade::D,
        DaemonAuditGrade::F => AuditGrade::F,
    };
    let recommendations = build_recommendations(
        high_risk_count,
        medium_risk_count,
        trackers_blocked,
        &findings,
    );
    SecurityAuditReport {
        grade,
        score: daemon.score,
        messages_audited: daemon.summary.scanned_messages as usize,
        high_risk_count,
        medium_risk_count,
        low_risk_count,
        privacy: AuditPrivacySummary {
            total_trackers_blocked: trackers_blocked,
            messages_scanned: stats.messages_scanned,
            messages_with_trackers: stats.messages_with_trackers,
            top_tracker_hosts: stats.top_tracker_hosts,
        },
        policies: policy_counts,
        findings,
        recommendations,
    }
}

fn push_tracker_density_finding(
    sink: &mut FindingSink,
    trackers_blocked: u64,
    stats: &PrivacyShieldStats,
) {
    if trackers_blocked >= 10 {
        let top_host_hint = stats
            .top_tracker_hosts
            .first()
            .map(|t| format!(" (top tracker: {} with {} blocks)", t.host, t.blocked_count))
            .unwrap_or_default();
        sink.push(AuditFinding {
            severity: AuditSeverity::Low,
            category: "tracker_density".to_owned(),
            message_id: None,
            sender: None,
            subject: None,
            detail: format!("{trackers_blocked} tracking pixels/URLs neutralized across {} messages{top_host_hint}", stats.messages_with_trackers),
        });
    }
}

fn sort_findings(mut findings: Vec<AuditFinding>) -> Vec<AuditFinding> {
    findings.sort_by(|a, b| {
        a.severity
            .cmp(&b.severity)
            .then_with(|| a.category.cmp(&b.category))
            .then_with(|| a.message_id.cmp(&b.message_id))
            .then_with(|| a.detail.cmp(&b.detail))
    });
    findings
}

/// Aggregates Privacy Shield stats, domain policies, and scanned messages into a
/// deterministic [`SecurityAuditReport`].
pub fn build_audit_report(
    privacy_stats: &Value,
    policies: &Value,
    messages: &Value,
) -> SecurityAuditReport {
    if let Ok(daemon) = serde_json::from_value::<DaemonAuditReport>(messages.clone()) {
        return build_audit_report_from_daemon(privacy_stats, policies, &daemon);
    }
    let stats = parse_privacy_stats(privacy_stats);
    let parsed_policies = parse_policies(policies);
    let policy_counts = compute_policy_counts(&stats, &parsed_policies);
    let policy_map: BTreeMap<String, &DomainTrustPolicy> = parsed_policies
        .iter()
        .map(|p| (p.domain.to_ascii_lowercase(), p))
        .collect();

    let message_items = messages.as_array().map(Vec::as_slice).unwrap_or(&[]);
    let mut sink = FindingSink::new();
    for msg in message_items {
        inspect_message(msg, &policy_map, &mut sink);
    }
    push_tracker_density_finding(&mut sink, stats.total_trackers_blocked, &stats);
    let findings = sort_findings(sink.findings);

    let high_risk_count = findings
        .iter()
        .filter(|f| f.severity == AuditSeverity::High)
        .count();
    let medium_risk_count = findings
        .iter()
        .filter(|f| f.severity == AuditSeverity::Medium)
        .count();
    let low_risk_count = findings
        .iter()
        .filter(|f| f.severity == AuditSeverity::Low)
        .count();

    let (score, grade) = compute_score_and_grade(
        high_risk_count,
        medium_risk_count,
        low_risk_count,
        stats.total_trackers_blocked,
    );
    let recommendations = build_recommendations(
        high_risk_count,
        medium_risk_count,
        stats.total_trackers_blocked,
        &findings,
    );

    SecurityAuditReport {
        grade,
        score,
        messages_audited: message_items.len(),
        high_risk_count,
        medium_risk_count,
        low_risk_count,
        privacy: AuditPrivacySummary {
            total_trackers_blocked: stats.total_trackers_blocked,
            messages_scanned: stats.messages_scanned,
            messages_with_trackers: stats.messages_with_trackers,
            top_tracker_hosts: stats.top_tracker_hosts,
        },
        policies: policy_counts,
        findings,
        recommendations,
    }
}

pub(crate) fn parse_privacy_stats(val: &Value) -> PrivacyShieldStats {
    if let Ok(parsed) = serde_json::from_value::<PrivacyShieldStats>(val.clone()) {
        return parsed;
    }
    let u = |k| val.get(k).and_then(Value::as_u64).unwrap_or(0);
    let top_tracker_hosts = val
        .get("top_tracker_hosts")
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(|x| serde_json::from_value::<TrackerHostStat>(x.clone()).ok())
                .collect()
        })
        .unwrap_or_default();
    PrivacyShieldStats {
        total_trackers_blocked: u("total_trackers_blocked"),
        messages_scanned: u("messages_scanned"),
        messages_with_trackers: u("messages_with_trackers"),
        trusted_policy_count: u("trusted_policy_count") as usize,
        suspicious_policy_count: u("suspicious_policy_count") as usize,
        blocked_policy_count: u("blocked_policy_count") as usize,
        top_tracker_hosts,
    }
}

pub(crate) fn parse_policies(val: &Value) -> Vec<DomainTrustPolicy> {
    val.as_array()
        .map(|items| {
            items
                .iter()
                .filter_map(|x| serde_json::from_value::<DomainTrustPolicy>(x.clone()).ok())
                .collect()
        })
        .unwrap_or_default()
}

fn compute_policy_counts(
    stats: &PrivacyShieldStats,
    policies: &[DomainTrustPolicy],
) -> AuditPolicyCounts {
    let count_level = |lvl| policies.iter().filter(|p| p.level == lvl).count();
    let trusted = count_level(DomainTrustLevel::Trusted).max(stats.trusted_policy_count);
    let suspicious = count_level(DomainTrustLevel::Suspicious).max(stats.suspicious_policy_count);
    let blocked = count_level(DomainTrustLevel::Blocked).max(stats.blocked_policy_count);
    AuditPolicyCounts {
        trusted,
        suspicious,
        blocked,
        total: trusted + suspicious + blocked,
    }
}

fn extract_sender(msg: &Value) -> (Option<String>, Option<String>) {
    let Some(from_val) = msg.get("from") else {
        return (None, None);
    };
    let address = if let Some(raw) = from_val.as_str() {
        let (_, addr) = parse_mailbox(raw);
        addr.or_else(|| Some(raw.trim().to_owned()))
    } else {
        from_val
            .get("address")
            .and_then(Value::as_str)
            .map(|s| s.trim().to_owned())
            .filter(|s| !s.is_empty())
    };
    let dom = address.as_deref().and_then(|a| {
        a.rsplit_once('@')
            .map(|(_, d)| d.trim().to_ascii_lowercase())
    });
    (address, dom)
}

fn inspect_message(
    msg: &Value,
    policy_map: &BTreeMap<String, &DomainTrustPolicy>,
    sink: &mut FindingSink,
) {
    let (sender, sender_domain) = extract_sender(msg);
    let meta = MsgMeta {
        id: msg.get("id").and_then(Value::as_str).map(str::to_owned),
        sender,
        subject: msg
            .get("subject")
            .and_then(Value::as_str)
            .map(str::to_owned),
    };

    let mut matched_policy: Option<&DomainTrustPolicy> = None;
    if let Some(dom) = sender_domain.as_deref() {
        for cand in domain_lookup_candidates(dom) {
            if let Some(policy) = policy_map.get(&cand) {
                matched_policy = Some(*policy);
                break;
            }
        }
        if is_punycode_or_homograph_host(dom) {
            sink.add(
                &meta,
                AuditSeverity::High,
                "punycode_homograph",
                format!("Sender domain '{dom}' uses Punycode or mixed-script homograph labels"),
            );
        }
    }

    if let Some(policy) = matched_policy {
        match policy.level {
            DomainTrustLevel::Blocked => sink.add(
                &meta,
                AuditSeverity::High,
                "blocked_sender_domain",
                format!("Sender matches blocked domain policy '{}'", policy.domain),
            ),
            DomainTrustLevel::Suspicious => sink.add(
                &meta,
                AuditSeverity::Medium,
                "suspicious_sender_domain",
                format!(
                    "Sender matches suspicious domain policy '{}'",
                    policy.domain
                ),
            ),
            DomainTrustLevel::Trusted => {}
        }
    }

    let sec = msg.get("security");
    if let Some(signals) = sec.and_then(|s| s.get("signals")).and_then(Value::as_array) {
        for sig in signals {
            let kind = sig.get("kind").and_then(Value::as_str).unwrap_or("");
            let detail = sig
                .get("detail")
                .and_then(Value::as_str)
                .unwrap_or("Security signal flagged");
            let mapped = match kind {
                "dmarc_fail" => Some((AuditSeverity::High, "auth_failure")),
                "display_name_spoof" => Some((AuditSeverity::High, "phishing_spoof")),
                "punycode_or_homograph" => Some((AuditSeverity::High, "punycode_homograph")),
                "mismatched_links" => Some((AuditSeverity::High, "mismatched_links")),
                "domain_policy_blocked" => Some((AuditSeverity::High, "blocked_sender_domain")),
                "spf_fail" | "dkim_fail" => Some((AuditSeverity::Medium, "auth_failure")),
                "reply_to_mismatch" => Some((AuditSeverity::Medium, "reply_to_mismatch")),
                "domain_policy_suspicious" => {
                    Some((AuditSeverity::Medium, "suspicious_sender_domain"))
                }
                _ => None,
            };
            if let Some((severity, category)) = mapped {
                sink.add(&meta, severity, category, detail);
            }
        }
    }

    if let Some(auth) = sec.and_then(|s| s.get("auth")).or_else(|| msg.get("auth")) {
        if auth.get("dmarc").and_then(Value::as_str) == Some("fail") {
            sink.add(
                &meta,
                AuditSeverity::High,
                "auth_failure",
                "DMARC authentication failed",
            );
        }
        let spf_fail = auth.get("spf").and_then(Value::as_str) == Some("fail");
        let dkim_fail = auth.get("dkim").and_then(Value::as_str) == Some("fail");
        if spf_fail || dkim_fail {
            let which = match (spf_fail, dkim_fail) {
                (true, true) => "SPF and DKIM",
                (true, false) => "SPF",
                (false, true) => "DKIM",
                _ => unreachable!(),
            };
            sink.add(
                &meta,
                AuditSeverity::Medium,
                "auth_failure",
                format!("{which} authentication failed"),
            );
        }
    }

    let risk_str = sec
        .and_then(|s| s.get("risk_level"))
        .and_then(Value::as_str)
        .or_else(|| msg.get("security_risk_level").and_then(Value::as_str));
    let has_msg_high = sink
        .findings
        .iter()
        .any(|f| f.message_id == meta.id && f.severity == AuditSeverity::High);
    let has_msg_med_or_high = sink.findings.iter().any(|f| {
        f.message_id == meta.id && matches!(f.severity, AuditSeverity::High | AuditSeverity::Medium)
    });

    match risk_str {
        Some("high") if !has_msg_high => sink.add(
            &meta,
            AuditSeverity::High,
            "high_risk_message",
            "Message flagged with high phishing/security risk",
        ),
        Some("caution") if !has_msg_med_or_high => sink.add(
            &meta,
            AuditSeverity::Medium,
            "caution_message",
            "Message flagged with caution security status",
        ),
        _ => {}
    }

    let tracker_count = sec
        .and_then(|s| s.get("blocked_tracker_count"))
        .and_then(Value::as_u64)
        .or_else(|| msg.get("blocked_tracker_count").and_then(Value::as_u64))
        .unwrap_or(0);
    if tracker_count >= 5 {
        sink.add(
            &meta,
            AuditSeverity::Low,
            "heavy_tracker_message",
            format!("{tracker_count} remote trackers blocked in message"),
        );
    }
}

fn compute_score_and_grade(
    high_count: usize,
    medium_count: usize,
    low_count: usize,
    total_trackers_blocked: u64,
) -> (u8, AuditGrade) {
    let mut score: i32 =
        100 - (high_count as i32) * 30 - (medium_count as i32) * 15 - (low_count as i32) * 3;
    if total_trackers_blocked >= 50 {
        score -= 15;
    } else if total_trackers_blocked >= 10 {
        score -= 10;
    } else if total_trackers_blocked >= 1 {
        score -= 3;
    }

    let clamped = score.clamp(0, 100) as u8;
    let mut grade = match clamped {
        90..=100 => AuditGrade::A,
        80..=89 => AuditGrade::B,
        70..=79 => AuditGrade::C,
        55..=69 => AuditGrade::D,
        _ => AuditGrade::F,
    };

    if high_count >= 2 {
        grade = AuditGrade::F;
    } else if high_count == 1 && grade < AuditGrade::C {
        grade = AuditGrade::C;
    } else if (medium_count > 0 || total_trackers_blocked >= 10) && grade < AuditGrade::B {
        grade = AuditGrade::B;
    }

    (clamped, grade)
}

fn build_recommendations(
    high_count: usize,
    medium_count: usize,
    total_trackers_blocked: u64,
    findings: &[AuditFinding],
) -> Vec<String> {
    let mut recs = Vec::new();
    if high_count > 0 {
        recs.push("Review high-severity messages immediately and avoid clicking links or downloading attachments from unverified senders.".to_owned());
        if let Some(domain) = findings
            .iter()
            .find(|f| f.severity == AuditSeverity::High)
            .and_then(|f| f.sender.as_deref())
            .and_then(|s| s.rsplit_once('@').map(|(_, d)| d))
        {
            recs.push(format!("Block confirmed malicious sender domains via `plume security set {domain} --level blocked`."));
        }
    }
    if medium_count > 0 {
        recs.push("Audit medium-severity senders for SPF/DKIM failures or suspicious domains; promote verified partners with `plume security set <domain> --level trusted`.".to_owned());
    }
    if total_trackers_blocked > 0 {
        recs.push("Keep remote image blocking active and review high-tracker newsletters with `plume subscriptions list`.".to_owned());
    }
    if recs.is_empty() {
        recs.push(
            "No immediate security or privacy risks detected in the scanned inbox window."
                .to_owned(),
        );
    }
    recs
}
