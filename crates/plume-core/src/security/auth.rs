use regex::Regex;
use serde::{Deserialize, Serialize};
use std::sync::LazyLock;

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
