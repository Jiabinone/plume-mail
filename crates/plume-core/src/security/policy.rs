use super::auth::AuthCheckStatus;
use super::links::{MULTIPART_PUBLIC_SUFFIXES, parse_mailbox};
use super::{
    DomainTrustLevel, DomainTrustPolicy, MessageSecurityReport, SecurityRiskLevel, SecuritySignal,
    SecuritySignalKind,
};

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
