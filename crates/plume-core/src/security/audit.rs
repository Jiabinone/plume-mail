use serde::{Deserialize, Serialize};

/// Overall letter grade summarizing inbox security posture.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "UPPERCASE")]
pub enum SecurityAuditGrade {
    /// Score >= 90.
    A,
    /// Score 75..=89.
    B,
    /// Score 60..=74.
    C,
    /// Score 40..=59.
    D,
    /// Score < 40.
    F,
}

impl SecurityAuditGrade {
    /// Returns the canonical single-letter grade string.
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

/// Severity level for an individual [`SecurityAuditFinding`].
///
/// Variant declaration order (`Low < Medium < High`) ensures natural severity sorting.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SecurityAuditSeverity {
    /// Low-severity informational or soft anomaly (e.g. benign Reply-To mismatch).
    Low,
    /// Medium-severity warning (e.g. single SPF/DKIM failure or suspicious domain policy).
    Medium,
    /// High-severity risk (e.g. DMARC fail, Punycode/homograph spoof, blocked domain).
    High,
}

impl SecurityAuditSeverity {
    /// Returns the canonical snake_case string representation.
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Low => "low",
            Self::Medium => "medium",
            Self::High => "high",
        }
    }
}

/// A single actionable finding produced by the inbox security audit scan.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SecurityAuditFinding {
    /// Severity of this finding.
    pub severity: SecurityAuditSeverity,
    /// Machine-readable finding category (e.g. `"dmarc_fail"`, `"spf_fail"`, `"punycode_homograph"`).
    pub category: String,
    /// Associated cached message identifier, if applicable.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub message_id: Option<String>,
    /// Subject line of the associated message, if available.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub subject: Option<String>,
    /// Sender email address associated with this finding.
    pub sender_addr: String,
    /// Normalized sender domain eligible for 1-click Domain Trust Policy remediation.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub domain: Option<String>,
    /// Human-readable technical explanation of the finding.
    pub detail: String,
    /// Unix timestamp (seconds) of the underlying message.
    pub date_ts: i64,
}

/// Aggregate counters computed during a single-pass inbox security audit.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct SecurityAuditSummary {
    /// Total number of cached messages evaluated in this scan.
    pub scanned_messages: u64,
    /// Number of scanned messages with at least one high-severity risk signal.
    pub high_risk_count: u64,
    /// Number of scanned messages with caution/medium-or-low signals (and no high-severity signal).
    pub caution_count: u64,
    /// Number of scanned messages with at least one SPF, DKIM, or DMARC failure.
    pub auth_failure_count: u64,
    /// Number of scanned messages whose sender domain uses Punycode or mixed-script homographs.
    pub punycode_count: u64,
    /// Number of scanned messages matching a local `Blocked` domain policy.
    pub blocked_domain_hits: u64,
    /// Number of scanned messages matching a local `Suspicious` domain policy.
    pub suspicious_domain_hits: u64,
    /// Cumulative remote tracking pixels blocked in the scanned scope.
    pub trackers_blocked: u64,
}

/// Complete inbox security audit report returned by `security.audit_inbox`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SecurityAuditReport {
    /// Overall security grade (`A`–`F`).
    pub grade: SecurityAuditGrade,
    /// Deterministic score in `0..=100`.
    pub score: u8,
    /// Unix timestamp (seconds) when this report was generated.
    pub generated_at_ts: i64,
    /// Aggregate summary counters across all scanned messages.
    pub summary: SecurityAuditSummary,
    /// Prioritized actionable findings sorted by severity desc, then `date_ts` desc.
    #[serde(default)]
    pub findings: Vec<SecurityAuditFinding>,
}

/// Deterministically computes the `0..=100` audit score and letter grade from finding counts.
///
/// Deduction rules:
/// - High severity: `-15` per finding, capped at `60`.
/// - Medium severity: `-5` per finding, capped at `30`.
/// - Low severity: `-2` per finding, capped at `10`.
///
/// Grade thresholds: `>= 90 => A`, `>= 75 => B`, `>= 60 => C`, `>= 40 => D`, else `F`.
pub fn compute_audit_score_and_grade(
    high_findings: usize,
    medium_findings: usize,
    low_findings: usize,
) -> (u8, SecurityAuditGrade) {
    let high_deduction = high_findings.saturating_mul(15).min(60) as u8;
    let medium_deduction = medium_findings.saturating_mul(5).min(30) as u8;
    let low_deduction = low_findings.saturating_mul(2).min(10) as u8;
    let total_deduction = high_deduction
        .saturating_add(medium_deduction)
        .saturating_add(low_deduction);
    let score = 100u8.saturating_sub(total_deduction);
    let grade = match score {
        90..=100 => SecurityAuditGrade::A,
        75..=89 => SecurityAuditGrade::B,
        60..=74 => SecurityAuditGrade::C,
        40..=59 => SecurityAuditGrade::D,
        _ => SecurityAuditGrade::F,
    };
    (score, grade)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn score_and_grade_thresholds_and_caps_are_deterministic() {
        assert_eq!(
            compute_audit_score_and_grade(0, 0, 0),
            (100, SecurityAuditGrade::A)
        );
        assert_eq!(
            compute_audit_score_and_grade(0, 2, 0),
            (90, SecurityAuditGrade::A)
        );
        assert_eq!(
            compute_audit_score_and_grade(1, 0, 0),
            (85, SecurityAuditGrade::B)
        );
        assert_eq!(
            compute_audit_score_and_grade(1, 2, 0),
            (75, SecurityAuditGrade::B)
        );
        assert_eq!(
            compute_audit_score_and_grade(2, 2, 0),
            (60, SecurityAuditGrade::C)
        );
        assert_eq!(
            compute_audit_score_and_grade(4, 0, 0),
            (40, SecurityAuditGrade::D)
        );
        // Caps: high max 60, medium max 30, low max 10 => floor 0 (F)
        assert_eq!(
            compute_audit_score_and_grade(10, 20, 50),
            (0, SecurityAuditGrade::F)
        );
        assert_eq!(
            compute_audit_score_and_grade(10, 0, 0),
            (40, SecurityAuditGrade::D)
        );
        assert_eq!(
            compute_audit_score_and_grade(0, 99, 0),
            (70, SecurityAuditGrade::C)
        );
        assert_eq!(
            compute_audit_score_and_grade(0, 0, 99),
            (90, SecurityAuditGrade::A)
        );
    }

    #[test]
    fn grade_and_severity_serialize_to_expected_wire_values() {
        assert_eq!(
            serde_json::to_string(&SecurityAuditGrade::A).unwrap(),
            "\"A\""
        );
        assert_eq!(
            serde_json::to_string(&SecurityAuditGrade::F).unwrap(),
            "\"F\""
        );
        assert_eq!(
            serde_json::to_string(&SecurityAuditSeverity::High).unwrap(),
            "\"high\""
        );
        assert_eq!(
            serde_json::to_string(&SecurityAuditSeverity::Medium).unwrap(),
            "\"medium\""
        );
        assert_eq!(
            serde_json::to_string(&SecurityAuditSeverity::Low).unwrap(),
            "\"low\""
        );
        assert!(SecurityAuditSeverity::High > SecurityAuditSeverity::Medium);
        assert!(SecurityAuditSeverity::Medium > SecurityAuditSeverity::Low);
    }
}
