use serde::{Deserialize, Serialize};

/// User decision for a first-time sender evaluated by the Sender Screener.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ScreenerDecision {
    ApprovedPrimary,
    ApprovedFeed,
    ScreenedOut,
}

impl ScreenerDecision {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::ApprovedPrimary => "approved_primary",
            Self::ApprovedFeed => "approved_feed",
            Self::ScreenedOut => "screened_out",
        }
    }

    pub fn parse_loose(raw: &str) -> Option<Self> {
        match raw.trim().to_ascii_lowercase().as_str() {
            "approved_primary" | "primary" | "yes" => Some(Self::ApprovedPrimary),
            "approved_feed" | "feed" | "newsletters" => Some(Self::ApprovedFeed),
            "screened_out" | "screen_out" | "no" | "blocked" => Some(Self::ScreenedOut),
            _ => None,
        }
    }
}

/// An unreviewed first-time sender awaiting a consent decision in the Screener.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ScreenerCandidate {
    pub sender_address: String,
    pub display_name: String,
    pub domain: String,
    pub message_count: u64,
    pub latest_message_id: String,
    pub latest_subject: String,
    pub latest_snippet: String,
    pub latest_received_at: i64,
}

/// A persisted screener decision for a sender address.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ScreenerDecisionRecord {
    pub sender_address: String,
    pub display_name: String,
    pub decision: ScreenerDecision,
    pub decided_at: i64,
}

/// Aggregate counts across pending and reviewed screener states.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct ScreenerSummary {
    pub pending_count: u64,
    pub approved_primary_count: u64,
    pub approved_feed_count: u64,
    pub screened_out_count: u64,
}

/// Result returned when applying a screener decision to a sender.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ScreenerDecisionResult {
    pub record: ScreenerDecisionRecord,
    pub affected_messages: u64,
    pub summary: ScreenerSummary,
}

/// Normalizes a raw sender string into a canonical lowercase email address.
///
/// Accepts plain addresses (`Alice@Example.COM`) or mailbox strings
/// (`"Alice" <Alice@Example.COM>`). Returns `None` if no valid `local@domain`
/// address is present.
pub fn normalize_screener_sender(raw: &str) -> Option<String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return None;
    }

    let candidate = if let (Some(start), Some(end)) = (trimmed.rfind('<'), trimmed.rfind('>'))
        && start < end
    {
        trimmed[start + 1..end].trim()
    } else {
        trimmed.trim_matches(|c| c == '<' || c == '>' || c == '"' || c == '\'')
    };

    let normalized = candidate.trim().to_ascii_lowercase();
    if normalized.is_empty() || normalized.chars().any(char::is_whitespace) {
        return None;
    }

    let (local, domain) = normalized.split_once('@')?;
    if local.is_empty() || domain.is_empty() || domain.contains('@') {
        return None;
    }
    let domain = domain.trim_matches('.');
    if domain.is_empty() || !domain.contains('.') {
        return None;
    }

    Some(format!("{local}@{domain}"))
}

/// Extracts the normalized domain part of a sender email address.
pub fn extract_screener_domain(sender_address: &str) -> String {
    let normalized = normalize_screener_sender(sender_address)
        .unwrap_or_else(|| sender_address.trim().to_ascii_lowercase());
    normalized
        .split_once('@')
        .map(|(_, domain)| domain.to_owned())
        .unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn normalize_screener_sender_handles_plain_and_angle_bracket_mailboxes() {
        assert_eq!(
            normalize_screener_sender("  Alice.Smith@Example.COM  "),
            Some("alice.smith@example.com".to_owned())
        );
        assert_eq!(
            normalize_screener_sender("Sales Team <Outreach@Acme.IO>"),
            Some("outreach@acme.io".to_owned())
        );
        assert_eq!(normalize_screener_sender(""), None);
        assert_eq!(normalize_screener_sender("not-an-email"), None);
        assert_eq!(normalize_screener_sender("foo@localhost"), None);
        assert_eq!(normalize_screener_sender("bad addr@example.com"), None);
    }

    #[test]
    fn extract_screener_domain_returns_lowercase_domain() {
        assert_eq!(
            extract_screener_domain("Recruiter <Talent@Stripe.COM>"),
            "stripe.com"
        );
        assert_eq!(extract_screener_domain("invalid"), "");
    }

    #[test]
    fn screener_decision_serde_and_parse_loose_roundtrip() {
        for (variant, expected) in [
            (ScreenerDecision::ApprovedPrimary, "\"approved_primary\""),
            (ScreenerDecision::ApprovedFeed, "\"approved_feed\""),
            (ScreenerDecision::ScreenedOut, "\"screened_out\""),
        ] {
            let encoded = serde_json::to_string(&variant).unwrap();
            assert_eq!(encoded, expected);
            let decoded: ScreenerDecision = serde_json::from_str(&encoded).unwrap();
            assert_eq!(decoded, variant);
            assert_eq!(
                ScreenerDecision::parse_loose(variant.as_str()),
                Some(variant)
            );
        }
    }
}
