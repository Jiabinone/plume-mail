#![forbid(unsafe_code)]

use crate::audit::SecurityAuditReport;

/// Renders a [`SecurityAuditReport`] as crisp terminal text.
pub fn render_audit_text(report: &SecurityAuditReport) -> String {
    let mut out = format!(
        "Plume Security & Privacy Audit\nGrade: {} ({}/100) | Scanned: {} messages | Findings: {} high, {} medium, {} low\n\n",
        report.grade,
        report.score,
        report.messages_audited,
        report.high_risk_count,
        report.medium_risk_count,
        report.low_risk_count
    );
    out.push_str(&format!(
        "Privacy Shield:\n  Trackers blocked: {} across {}/{} messages\n",
        report.privacy.total_trackers_blocked,
        report.privacy.messages_with_trackers,
        report.privacy.messages_scanned
    ));
    if report.privacy.top_tracker_hosts.is_empty() {
        out.push_str("  Top tracker hosts: (none)\n");
    } else {
        out.push_str("  Top tracker hosts:\n");
        for host in &report.privacy.top_tracker_hosts {
            out.push_str(&format!(
                "    - {} ({} blocked in {} msgs)\n",
                host.host, host.blocked_count, host.message_count
            ));
        }
    }
    out.push_str(&format!(
        "\nDomain Policies:\n  Trusted: {} | Suspicious: {} | Blocked: {} | Total: {}\n\nFindings:\n",
        report.policies.trusted,
        report.policies.suspicious,
        report.policies.blocked,
        report.policies.total
    ));
    if report.findings.is_empty() {
        out.push_str("  No security findings detected.\n");
    } else {
        for f in &report.findings {
            let ctx = match (&f.sender, &f.subject) {
                (Some(s), Some(subj)) => format!(" [{s} | {subj}]"),
                (Some(s), None) => format!(" [{s}]"),
                (None, Some(subj)) => format!(" [{subj}]"),
                (None, None) => String::new(),
            };
            out.push_str(&format!(
                "  - [{}] {}{}: {}\n",
                f.severity.as_label(),
                f.category,
                ctx,
                f.detail
            ));
        }
    }
    out.push_str("\nRecommendations:\n");
    for rec in &report.recommendations {
        out.push_str(&format!("  * {rec}\n"));
    }
    out
}

/// Renders a [`SecurityAuditReport`] as Markdown suitable for incident logs or digests.
pub fn render_audit_markdown(report: &SecurityAuditReport) -> String {
    let mut out = format!(
        "# Plume Security & Privacy Audit\n\n- **Grade**: `{}` ({}/100)\n- **Messages Audited**: {}\n- **Findings**: {} high, {} medium, {} low\n\n## Privacy Shield\n\n- **Trackers Blocked**: {}\n- **Messages With Trackers**: {} / {}\n",
        report.grade,
        report.score,
        report.messages_audited,
        report.high_risk_count,
        report.medium_risk_count,
        report.low_risk_count,
        report.privacy.total_trackers_blocked,
        report.privacy.messages_with_trackers,
        report.privacy.messages_scanned
    );
    if !report.privacy.top_tracker_hosts.is_empty() {
        out.push_str("\n| Tracker Host | Blocked | Messages |\n| --- | ---: | ---: |\n");
        for host in &report.privacy.top_tracker_hosts {
            out.push_str(&format!(
                "| `{}` | {} | {} |\n",
                host.host, host.blocked_count, host.message_count
            ));
        }
    }
    out.push_str(&format!(
        "\n## Domain Policies\n\n| Trusted | Suspicious | Blocked | Total |\n| ---: | ---: | ---: | ---: |\n| {} | {} | {} | {} |\n\n## Findings\n\n",
        report.policies.trusted,
        report.policies.suspicious,
        report.policies.blocked,
        report.policies.total
    ));
    if report.findings.is_empty() {
        out.push_str("_No security findings detected._\n");
    } else {
        for f in &report.findings {
            let sender = f.sender.as_deref().unwrap_or("-");
            let subject = f.subject.as_deref().unwrap_or("-");
            out.push_str(&format!(
                "- **[{}]** `{}` (`{}` / `{}`): {}\n",
                f.severity.as_label(),
                f.category,
                sender,
                subject,
                f.detail
            ));
        }
    }
    out.push_str("\n## Recommendations\n\n");
    for rec in &report.recommendations {
        out.push_str(&format!("- {rec}\n"));
    }
    out
}
