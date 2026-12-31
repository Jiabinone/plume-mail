use crate::StoreResult;
use plume_core::security::{
    AuthCheckStatus, DomainTrustLevel, DomainTrustPolicy, SecurityAuditFinding,
    SecurityAuditReport, SecurityAuditSeverity, SecurityAuditSummary, SecurityRiskLevel,
    compute_audit_score_and_grade, domain_lookup_candidates, is_punycode_or_homograph_host,
    normalize_email_address, normalize_policy_domain, parse_mailbox, registrable_domain,
};
use rusqlite::{Connection, params};
use std::collections::HashMap;

pub const DEFAULT_AUDIT_SCAN_LIMIT: usize = 200;
pub const MAX_AUDIT_SCAN_LIMIT: usize = 500;
pub const DEFAULT_AUDIT_MAX_FINDINGS: usize = 30;
pub const MAX_AUDIT_MAX_FINDINGS: usize = 100;

/// Clamps the message scan limit into `1..=500`, defaulting to `200`.
pub fn clamp_audit_limit(limit: Option<usize>) -> usize {
    limit
        .unwrap_or(DEFAULT_AUDIT_SCAN_LIMIT)
        .clamp(1, MAX_AUDIT_SCAN_LIMIT)
}

/// Clamps the findings cap into `1..=100`, defaulting to `30`.
pub fn clamp_audit_max_findings(max_findings: Option<usize>) -> usize {
    max_findings
        .unwrap_or(DEFAULT_AUDIT_MAX_FINDINGS)
        .clamp(1, MAX_AUDIT_MAX_FINDINGS)
}

fn extract_raw_domain(addr: &str) -> Option<String> {
    let (_, dom) = addr.trim().rsplit_once('@')?;
    let clean = dom.trim().trim_matches('.').to_lowercase();
    if clean.is_empty() { None } else { Some(clean) }
}

fn resolve_policy_in_memory<'a>(
    policies: &'a HashMap<String, DomainTrustPolicy>,
    normalized_domain: &str,
) -> Option<&'a DomainTrustPolicy> {
    for candidate in domain_lookup_candidates(normalized_domain) {
        if let Some(policy) = policies.get(&candidate) {
            return Some(policy);
        }
    }
    None
}

struct MessageAuditRow {
    id: String,
    subject: String,
    from_addr: String,
    reply_to_addr: Option<String>,
    date_ts: i64,
    auth_spf: Option<String>,
    auth_dkim: Option<String>,
    auth_dmarc: Option<String>,
    security_risk_level: String,
}

/// Runs a deterministic single-pass security audit over cached non-draft inbox messages.
pub fn audit_inbox_security(
    conn: &Connection,
    account_id: Option<&str>,
    limit: Option<usize>,
    max_findings: Option<usize>,
    now_ts: i64,
) -> StoreResult<SecurityAuditReport> {
    let effective_limit = clamp_audit_limit(limit);
    let effective_max_findings = clamp_audit_max_findings(max_findings);
    let account_filter = account_id.map(str::trim).filter(|s| !s.is_empty());

    // 1. Load all domain trust policies once into an in-memory map.
    let mut policies_map: HashMap<String, DomainTrustPolicy> = HashMap::new();
    {
        let mut stmt = conn.prepare(
            "SELECT domain, level, note, created_at_ts, updated_at_ts FROM domain_policies",
        )?;
        let mut rows = stmt.query([])?;
        while let Some(row) = rows.next()? {
            let domain: String = row.get(0)?;
            let level_raw: String = row.get(1)?;
            let level =
                DomainTrustLevel::parse_strict(&level_raw).unwrap_or(DomainTrustLevel::Suspicious);
            let policy = DomainTrustPolicy {
                domain: domain.clone(),
                level,
                note: row.get(2)?,
                created_at_ts: row.get(3)?,
                updated_at_ts: row.get(4)?,
            };
            policies_map.insert(domain, policy);
        }
    }

    // 2. Fetch tracker blocking aggregate from message_tracker_stats.
    let trackers_blocked: u64 = if let Some(acc_id) = account_filter {
        let total: i64 = conn.query_row(
            "SELECT COALESCE(SUM(CASE WHEN blocked_count > 0 THEN blocked_count ELSE 0 END), 0)
             FROM message_tracker_stats
             WHERE account_id = ?1",
            [acc_id],
            |r| r.get(0),
        )?;
        total.max(0) as u64
    } else {
        let total: i64 = conn.query_row(
            "SELECT COALESCE(SUM(CASE WHEN blocked_count > 0 THEN blocked_count ELSE 0 END), 0)
             FROM message_tracker_stats",
            [],
            |r| r.get(0),
        )?;
        total.max(0) as u64
    };

    // 3. Single SQL query over recent non-draft, non-trash/spam messages.
    let rows: Vec<MessageAuditRow> = if let Some(acc_id) = account_filter {
        let mut stmt = conn.prepare(
            "SELECT m.id, m.subject, m.from_addr, m.reply_to_addr, m.date_ts,
                    m.auth_spf, m.auth_dkim, m.auth_dmarc, m.security_risk_level
             FROM messages m
             LEFT JOIN folders f
               ON f.account_id = m.account_id AND f.path = m.folder_path
             WHERE m.account_id = ?1
               AND m.is_draft = 0
               AND (f.special_use IS NULL OR LOWER(f.special_use) NOT IN ('trash', 'junk', 'drafts'))
               AND LOWER(m.folder_path) NOT LIKE '%trash%'
               AND LOWER(m.folder_path) NOT LIKE '%spam%'
               AND LOWER(m.folder_path) NOT LIKE '%junk%'
               AND LOWER(m.folder_path) NOT LIKE '%draft%'
               AND LOWER(m.folder_path) NOT LIKE '%deleted%'
             ORDER BY m.date_ts DESC
             LIMIT ?2",
        )?;
        let iter = stmt.query_map(params![acc_id, effective_limit as i64], |r| {
            Ok(MessageAuditRow {
                id: r.get(0)?,
                subject: r.get(1)?,
                from_addr: r.get(2)?,
                reply_to_addr: r.get(3)?,
                date_ts: r.get(4)?,
                auth_spf: r.get(5)?,
                auth_dkim: r.get(6)?,
                auth_dmarc: r.get(7)?,
                security_risk_level: r.get(8)?,
            })
        })?;
        iter.collect::<rusqlite::Result<Vec<_>>>()?
    } else {
        let mut stmt = conn.prepare(
            "SELECT m.id, m.subject, m.from_addr, m.reply_to_addr, m.date_ts,
                    m.auth_spf, m.auth_dkim, m.auth_dmarc, m.security_risk_level
             FROM messages m
             LEFT JOIN folders f
               ON f.account_id = m.account_id AND f.path = m.folder_path
             WHERE m.is_draft = 0
               AND (f.special_use IS NULL OR LOWER(f.special_use) NOT IN ('trash', 'junk', 'drafts'))
               AND LOWER(m.folder_path) NOT LIKE '%trash%'
               AND LOWER(m.folder_path) NOT LIKE '%spam%'
               AND LOWER(m.folder_path) NOT LIKE '%junk%'
               AND LOWER(m.folder_path) NOT LIKE '%draft%'
               AND LOWER(m.folder_path) NOT LIKE '%deleted%'
             ORDER BY m.date_ts DESC
             LIMIT ?1",
        )?;
        let iter = stmt.query_map(params![effective_limit as i64], |r| {
            Ok(MessageAuditRow {
                id: r.get(0)?,
                subject: r.get(1)?,
                from_addr: r.get(2)?,
                reply_to_addr: r.get(3)?,
                date_ts: r.get(4)?,
                auth_spf: r.get(5)?,
                auth_dkim: r.get(6)?,
                auth_dmarc: r.get(7)?,
                security_risk_level: r.get(8)?,
            })
        })?;
        iter.collect::<rusqlite::Result<Vec<_>>>()?
    };

    // 4. Evaluate each message deterministically.
    let mut summary = SecurityAuditSummary {
        trackers_blocked,
        ..SecurityAuditSummary::default()
    };
    let mut findings: Vec<SecurityAuditFinding> = Vec::new();
    let mut total_high_findings: usize = 0;
    let mut total_medium_findings: usize = 0;
    let mut total_low_findings: usize = 0;

    for row in rows {
        summary.scanned_messages = summary.scanned_messages.saturating_add(1);

        let (_, parsed_addr) = parse_mailbox(&row.from_addr);
        let sender_addr = parsed_addr.unwrap_or_else(|| row.from_addr.trim().to_lowercase());
        let raw_domain = extract_raw_domain(&sender_addr);
        let normalized_domain = normalize_policy_domain(&sender_addr).ok();
        let finding_domain = normalized_domain.clone().or_else(|| raw_domain.clone());
        let subject_opt = if row.subject.trim().is_empty() {
            None
        } else {
            Some(row.subject.clone())
        };

        let matched_policy = normalized_domain
            .as_deref()
            .and_then(|dom| resolve_policy_in_memory(&policies_map, dom));
        let is_trusted_domain = matched_policy
            .map(|p| p.level == DomainTrustLevel::Trusted)
            .unwrap_or(false);

        let mut row_findings: Vec<(SecurityAuditSeverity, &'static str, String)> = Vec::new();
        let mut push_finding =
            |severity: SecurityAuditSeverity, category: &'static str, detail: String| {
                row_findings.push((severity, category, detail));
            };

        // 4a. Domain trust policy check
        if let Some(policy) = matched_policy {
            match policy.level {
                DomainTrustLevel::Blocked => {
                    summary.blocked_domain_hits = summary.blocked_domain_hits.saturating_add(1);
                    let detail = if policy.note.trim().is_empty() {
                        format!(
                            "Sender domain '{}' is blocked by local policy",
                            policy.domain
                        )
                    } else {
                        format!(
                            "Sender domain '{}' is blocked by local policy: {}",
                            policy.domain,
                            policy.note.trim()
                        )
                    };
                    push_finding(SecurityAuditSeverity::High, "domain_blocked", detail);
                }
                DomainTrustLevel::Suspicious => {
                    summary.suspicious_domain_hits =
                        summary.suspicious_domain_hits.saturating_add(1);
                    let detail = if policy.note.trim().is_empty() {
                        format!(
                            "Sender domain '{}' is marked suspicious by local policy",
                            policy.domain
                        )
                    } else {
                        format!(
                            "Sender domain '{}' is marked suspicious by local policy: {}",
                            policy.domain,
                            policy.note.trim()
                        )
                    };
                    push_finding(SecurityAuditSeverity::Medium, "domain_suspicious", detail);
                }
                DomainTrustLevel::Trusted => {}
            }
        }

        // 4b. Punycode / mixed-script homograph check (never suppressed by Trusted policy)
        let is_punycode = raw_domain
            .as_deref()
            .is_some_and(is_punycode_or_homograph_host)
            || normalized_domain
                .as_deref()
                .is_some_and(is_punycode_or_homograph_host);
        if is_punycode {
            summary.punycode_count = summary.punycode_count.saturating_add(1);
            let display_dom = finding_domain.as_deref().unwrap_or(&sender_addr);
            push_finding(
                SecurityAuditSeverity::High,
                "punycode_homograph",
                format!("Suspicious Punycode or mixed-script sender domain: {display_dom}"),
            );
        }

        // 4c. Authentication failures (SPF / DKIM / DMARC — never suppressed by Trusted policy)
        let dmarc_status = row
            .auth_dmarc
            .as_deref()
            .map(AuthCheckStatus::parse_loose)
            .unwrap_or(AuthCheckStatus::None);
        let spf_status = row
            .auth_spf
            .as_deref()
            .map(AuthCheckStatus::parse_loose)
            .unwrap_or(AuthCheckStatus::None);
        let dkim_status = row
            .auth_dkim
            .as_deref()
            .map(AuthCheckStatus::parse_loose)
            .unwrap_or(AuthCheckStatus::None);

        let dmarc_failed = matches!(
            dmarc_status,
            AuthCheckStatus::Fail | AuthCheckStatus::Softfail
        );
        let spf_failed = spf_status == AuthCheckStatus::Fail;
        let dkim_failed = dkim_status == AuthCheckStatus::Fail;
        let any_auth_failure = dmarc_failed || spf_failed || dkim_failed;

        if any_auth_failure {
            summary.auth_failure_count = summary.auth_failure_count.saturating_add(1);
        }
        if dmarc_failed {
            let detail = if dmarc_status == AuthCheckStatus::Softfail {
                "DMARC authentication soft-failed".to_owned()
            } else {
                "DMARC authentication failed".to_owned()
            };
            push_finding(SecurityAuditSeverity::High, "dmarc_fail", detail);
        }
        if spf_failed {
            push_finding(
                SecurityAuditSeverity::Medium,
                "spf_fail",
                "SPF authentication failed".to_owned(),
            );
        }
        if dkim_failed {
            push_finding(
                SecurityAuditSeverity::Medium,
                "dkim_fail",
                "DKIM signature verification failed".to_owned(),
            );
        }

        // 4d. Reply-To registrable domain mismatch (suppressed when domain is Trusted and no hard failure)
        if let (Some(reply_raw), Some(sender_dom)) =
            (row.reply_to_addr.as_deref(), finding_domain.as_deref())
            && let Some(reply_norm) = normalize_email_address(reply_raw)
            && let Some(reply_dom) = extract_raw_domain(&reply_norm)
        {
            let sender_reg = registrable_domain(sender_dom);
            let reply_reg = registrable_domain(&reply_dom);
            if reply_reg != sender_reg && (!is_trusted_domain || any_auth_failure || is_punycode) {
                let severity = if any_auth_failure {
                    SecurityAuditSeverity::Medium
                } else {
                    SecurityAuditSeverity::Low
                };
                push_finding(
                    severity,
                    "reply_to_mismatch",
                    format!(
                        "Replies route to '{reply_norm}' ({reply_reg}) instead of '{sender_reg}'"
                    ),
                );
            }
        }

        drop(push_finding);

        // 4e. Stored high security risk level fallback
        let stored_risk = SecurityRiskLevel::parse_loose(&row.security_risk_level);
        let has_high_already = row_findings
            .iter()
            .any(|(sev, _, _)| *sev == SecurityAuditSeverity::High);
        if stored_risk == SecurityRiskLevel::High && !has_high_already {
            row_findings.push((
                SecurityAuditSeverity::High,
                "high_risk_message",
                "Message was flagged as high security risk during deep inspection".to_owned(),
            ));
        }

        let mut row_has_high = false;
        let mut row_has_caution = false;
        for (severity, category, detail) in row_findings {
            match severity {
                SecurityAuditSeverity::High => {
                    row_has_high = true;
                    total_high_findings = total_high_findings.saturating_add(1);
                }
                SecurityAuditSeverity::Medium => {
                    row_has_caution = true;
                    total_medium_findings = total_medium_findings.saturating_add(1);
                }
                SecurityAuditSeverity::Low => {
                    row_has_caution = true;
                    total_low_findings = total_low_findings.saturating_add(1);
                }
            }
            findings.push(SecurityAuditFinding {
                severity,
                category: category.to_owned(),
                message_id: Some(row.id.clone()),
                subject: subject_opt.clone(),
                sender_addr: sender_addr.clone(),
                domain: finding_domain.clone(),
                detail,
                date_ts: row.date_ts,
            });
        }

        if row_has_high {
            summary.high_risk_count = summary.high_risk_count.saturating_add(1);
        } else if row_has_caution {
            summary.caution_count = summary.caution_count.saturating_add(1);
        }
    }

    // 5. Compute deterministic score & grade, sort and truncate findings.
    let (score, grade) = compute_audit_score_and_grade(
        total_high_findings,
        total_medium_findings,
        total_low_findings,
    );

    findings.sort_by(|a, b| {
        b.severity
            .cmp(&a.severity)
            .then_with(|| b.date_ts.cmp(&a.date_ts))
            .then_with(|| a.category.cmp(&b.category))
            .then_with(|| a.message_id.cmp(&b.message_id))
    });
    findings.truncate(effective_max_findings);

    Ok(SecurityAuditReport {
        grade,
        score,
        generated_at_ts: now_ts,
        summary,
        findings,
    })
}
