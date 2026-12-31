//! Deterministic structured search query model, parser, and canonical serializer.

use crate::MailCategory;
use serde::{Deserialize, Serialize};

const SECONDS_PER_DAY: i64 = 86_400;

/// Parsed representation of a Plume Mail Search 2.0 query.
///
/// Combines structured filter operators (sender, recipient, attachment flag,
/// read/starred state, triage category, inclusive UTC date bounds, and account
/// scope) with free-text terms and quoted phrases.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct StructuredSearchQuery {
    /// Sender filter values (`from:`), matched against sender name or email address.
    #[serde(default)]
    pub from: Vec<String>,
    /// Recipient filter values (`to:`), matched against message recipients.
    #[serde(default)]
    pub to: Vec<String>,
    /// Attachment presence filter (`has:attachment`).
    #[serde(default)]
    pub has_attachment: Option<bool>,
    /// Read state filter (`is:read` → `Some(true)`, `is:unread` → `Some(false)`).
    #[serde(default)]
    pub is_read: Option<bool>,
    /// Starred state filter (`is:starred` → `Some(true)`).
    #[serde(default)]
    pub is_starred: Option<bool>,
    /// VIP sender filter (`is:vip` → `Some(true)`).
    #[serde(default)]
    pub is_vip: Option<bool>,
    /// Pinned state filter (`is:pinned` → `Some(true)`).
    #[serde(default)]
    pub is_pinned: Option<bool>,
    /// Muted thread filter (`is:muted` → `Some(true)`).
    #[serde(default)]
    pub is_muted: Option<bool>,
    /// Triage category filter (`category:primary|promotions|newsletters|updates`).
    #[serde(default)]
    pub category: Option<MailCategory>,
    /// Custom label filters (`label:<name|id>`).
    #[serde(default)]
    pub labels: Vec<String>,
    /// Inclusive lower date bound in canonical `YYYY-MM-DD` UTC format (`after:`).
    #[serde(default)]
    pub after_date: Option<String>,
    /// Derived Unix timestamp (UTC `00:00:00`) corresponding to `after_date`.
    #[serde(default)]
    pub after_ts: Option<i64>,
    /// Inclusive upper date bound in canonical `YYYY-MM-DD` UTC format (`before:`).
    #[serde(default)]
    pub before_date: Option<String>,
    /// Derived Unix timestamp (UTC `23:59:59`) corresponding to `before_date`.
    #[serde(default)]
    pub before_ts: Option<i64>,
    /// Account filter (`account:<id|display_name|email>`).
    #[serde(default)]
    pub account: Option<String>,
    /// Free-text search terms and quoted phrases.
    #[serde(default)]
    pub text_terms: Vec<String>,
}

/// Result of translating a natural-language search sentence into a structured query.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiParseSearchResult {
    /// Canonical structured operator query string ready for the search bar.
    pub structured_query: String,
    /// Validated structured query fields.
    pub parsed: StructuredSearchQuery,
    /// Short human-readable explanation of how the sentence was interpreted.
    pub explanation: String,
}

impl StructuredSearchQuery {
    /// Returns `true` when neither structured filters nor free-text terms are present.
    pub fn is_empty(&self) -> bool {
        !self.has_structured_filters() && self.text_terms.is_empty()
    }

    /// Returns `true` when at least one structured filter operator is set.
    pub fn has_structured_filters(&self) -> bool {
        !self.from.is_empty()
            || !self.to.is_empty()
            || self.has_attachment.is_some()
            || self.is_read.is_some()
            || self.is_starred.is_some()
            || self.is_vip.is_some()
            || self.is_pinned.is_some()
            || self.is_muted.is_some()
            || self.category.is_some()
            || !self.labels.is_empty()
            || self.after_date.is_some()
            || self.after_ts.is_some()
            || self.before_date.is_some()
            || self.before_ts.is_some()
            || self.account.is_some()
    }

    /// Normalizes fields in place, trimming whitespace, dropping empty strings,
    /// and synchronizing derived `after_ts`/`before_ts` timestamps from
    /// `after_date`/`before_date`.
    pub fn normalize(&mut self) {
        self.from = self
            .from
            .iter()
            .map(|s| s.trim().to_owned())
            .filter(|s| !s.is_empty())
            .collect();
        self.to = self
            .to
            .iter()
            .map(|s| s.trim().to_owned())
            .filter(|s| !s.is_empty())
            .collect();
        self.labels = self
            .labels
            .iter()
            .map(|s| s.trim().to_owned())
            .filter(|s| !s.is_empty())
            .collect();
        self.text_terms = self
            .text_terms
            .iter()
            .map(|s| s.trim().to_owned())
            .filter(|s| !s.is_empty())
            .collect();
        self.account = self
            .account
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);

        if let Some(raw_after) = self.after_date.clone() {
            if let Some((canonical, start_ts, _)) = parse_utc_date(&raw_after) {
                self.after_date = Some(canonical);
                self.after_ts = Some(start_ts);
            } else {
                self.after_date = None;
                self.after_ts = None;
            }
        }
        if let Some(raw_before) = self.before_date.clone() {
            if let Some((canonical, _, end_ts)) = parse_utc_date(&raw_before) {
                self.before_date = Some(canonical);
                self.before_ts = Some(end_ts);
            } else {
                self.before_date = None;
                self.before_ts = None;
            }
        }
    }

    /// Serializes this structured query into a canonical, deterministic operator string.
    pub fn to_query_string(&self) -> String {
        let mut parts = Vec::new();

        for sender in &self.from {
            let trimmed = sender.trim();
            if !trimmed.is_empty() {
                parts.push(format_operator("from", trimmed));
            }
        }
        for recipient in &self.to {
            let trimmed = recipient.trim();
            if !trimmed.is_empty() {
                parts.push(format_operator("to", trimmed));
            }
        }
        if self.has_attachment == Some(true) {
            parts.push("has:attachment".to_owned());
        }
        match self.is_read {
            Some(false) => parts.push("is:unread".to_owned()),
            Some(true) => parts.push("is:read".to_owned()),
            None => {}
        }
        if self.is_starred == Some(true) {
            parts.push("is:starred".to_owned());
        }
        if self.is_vip == Some(true) {
            parts.push("is:vip".to_owned());
        }
        if self.is_pinned == Some(true) {
            parts.push("is:pinned".to_owned());
        }
        if self.is_muted == Some(true) {
            parts.push("is:muted".to_owned());
        }
        if let Some(category) = self.category {
            parts.push(format!("category:{}", category.as_str()));
        }
        for label in &self.labels {
            let trimmed = label.trim();
            if !trimmed.is_empty() {
                parts.push(format_operator("label", trimmed));
            }
        }
        if let Some(after) = &self.after_date {
            let trimmed = after.trim();
            if !trimmed.is_empty() {
                parts.push(format!("after:{trimmed}"));
            }
        }
        if let Some(before) = &self.before_date {
            let trimmed = before.trim();
            if !trimmed.is_empty() {
                parts.push(format!("before:{trimmed}"));
            }
        }
        if let Some(account) = &self.account {
            let trimmed = account.trim();
            if !trimmed.is_empty() {
                parts.push(format_operator("account", trimmed));
            }
        }
        for term in &self.text_terms {
            let trimmed = term.trim();
            if !trimmed.is_empty() {
                parts.push(format_text_term(trimmed));
            }
        }

        parts.join(" ")
    }
}

fn format_operator(key: &str, value: &str) -> String {
    format!("{key}:{}", format_value(value))
}

fn looks_like_operator_token(term: &str) -> bool {
    let Some((key, val)) = term.split_once(':') else {
        return false;
    };
    if val.trim().is_empty() {
        return false;
    }
    matches!(
        key.to_ascii_lowercase().as_str(),
        "from" | "to" | "has" | "is" | "category" | "label" | "after" | "before" | "account"
    )
}

fn format_text_term(term: &str) -> String {
    if looks_like_operator_token(term) {
        let escaped = term.replace('\\', "\\\\").replace('"', "\\\"");
        return format!("\"{escaped}\"");
    }
    format_value(term)
}

fn format_value(value: &str) -> String {
    let needs_quotes = value.chars().any(|c| c.is_whitespace() || c == '"');
    if !needs_quotes {
        return value.to_owned();
    }
    let escaped = value.replace('\\', "\\\\").replace('"', "\\\"");
    format!("\"{escaped}\"")
}

/// Parses a UTC calendar date (`YYYY-MM-DD` or `YYYY/MM/DD`) into
/// `(canonical_YYYY_MM_DD, start_of_day_00_00_00_utc, end_of_day_23_59_59_utc)`.
pub fn parse_utc_date(raw: &str) -> Option<(String, i64, i64)> {
    let trimmed = raw.trim();
    let sep = if trimmed.contains('-') {
        '-'
    } else if trimmed.contains('/') {
        '/'
    } else {
        return None;
    };

    let mut parts = trimmed.split(sep);
    let year_str = parts.next()?;
    let month_str = parts.next()?;
    let day_str = parts.next()?;
    if parts.next().is_some() {
        return None;
    }

    if year_str.len() != 4 || !year_str.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    if !(1..=2).contains(&month_str.len()) || !month_str.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    if !(1..=2).contains(&day_str.len()) || !day_str.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }

    let year: i64 = year_str.parse().ok()?;
    let month: u32 = month_str.parse().ok()?;
    let day: u32 = day_str.parse().ok()?;

    if !(1..=9999).contains(&year) || !(1..=12).contains(&month) {
        return None;
    }
    let max_day = days_in_month(year, month);
    if day < 1 || day > max_day {
        return None;
    }

    let days = days_from_civil(year, month, day);
    let start_ts = days.checked_mul(SECONDS_PER_DAY)?;
    let end_ts = start_ts.checked_add(SECONDS_PER_DAY - 1)?;
    let canonical = format!("{year:04}-{month:02}-{day:02}");
    Some((canonical, start_ts, end_ts))
}

fn is_leap_year(year: i64) -> bool {
    (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)
}

fn days_in_month(year: i64, month: u32) -> u32 {
    match month {
        1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
        4 | 6 | 9 | 11 => 30,
        2 => {
            if is_leap_year(year) {
                29
            } else {
                28
            }
        }
        _ => 0,
    }
}

/// Howard Hinnant's civil-from-days inverse: days since 1970-01-01 UTC.
fn days_from_civil(year: i64, month: u32, day: u32) -> i64 {
    let y = if month <= 2 { year - 1 } else { year };
    let era = if y >= 0 { y } else { y - 399 } / 400;
    let yoe = (y - era * 400) as u64;
    let m_adj = if month > 2 { month - 3 } else { month + 9 } as u64;
    let doy = (153 * m_adj + 2) / 5 + (day as u64) - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    era * 146_097 + (doe as i64) - 719_468
}

#[derive(Debug, Clone)]
enum Token {
    /// A standalone quoted phrase such as `"SQLite WAL"`.
    QuotedPhrase(String),
    /// A bare word or `key:value` token (where the value may have been quoted).
    Word {
        raw: String,
        key: Option<String>,
        value: Option<String>,
    },
}

fn tokenize(input: &str) -> Vec<Token> {
    let mut tokens = Vec::new();
    let mut chars = input.chars().peekable();

    while let Some(&ch) = chars.peek() {
        if ch.is_whitespace() {
            chars.next();
            continue;
        }

        if ch == '"' {
            chars.next(); // consume opening quote
            let phrase = read_quoted(&mut chars);
            if !phrase.is_empty() {
                tokens.push(Token::QuotedPhrase(phrase));
            }
            continue;
        }

        let mut raw = String::new();
        let mut prefix = String::new();
        let mut found_colon = false;

        while let Some(&c) = chars.peek() {
            if c.is_whitespace() {
                break;
            }
            if c == ':' && !found_colon {
                found_colon = true;
                raw.push(c);
                chars.next();
                break;
            }
            prefix.push(c);
            raw.push(c);
            chars.next();
        }

        if !found_colon {
            tokens.push(Token::Word {
                raw,
                key: None,
                value: None,
            });
            continue;
        }

        // We saw `<prefix>:`; now read the value portion (possibly quoted).
        let value = match chars.peek().copied() {
            Some('"') => {
                chars.next(); // consume opening quote
                let quoted = read_quoted(&mut chars);
                raw.push('"');
                raw.push_str(&quoted);
                raw.push('"');
                quoted
            }
            Some(c) if !c.is_whitespace() => {
                let mut val = String::new();
                while let Some(&vc) = chars.peek() {
                    if vc.is_whitespace() {
                        break;
                    }
                    val.push(vc);
                    raw.push(vc);
                    chars.next();
                }
                val
            }
            _ => String::new(),
        };

        tokens.push(Token::Word {
            raw,
            key: Some(prefix),
            value: Some(value),
        });
    }

    tokens
}

fn read_quoted<I: Iterator<Item = char>>(chars: &mut std::iter::Peekable<I>) -> String {
    let mut out = String::new();
    while let Some(c) = chars.next() {
        if c == '\\'
            && let Some(&next) = chars.peek()
            && (next == '"' || next == '\\')
        {
            chars.next();
            out.push(next);
            continue;
        }
        if c == '"' {
            break;
        }
        out.push(c);
    }
    out
}

/// Parses a canonical or localized triage category alias into a [`MailCategory`].
pub fn parse_category_alias(raw: &str) -> Option<MailCategory> {
    let trimmed = raw.trim();
    match trimmed.to_ascii_lowercase().as_str() {
        "primary" | "main" | "important" | "主要" | "重要" => Some(MailCategory::Primary),
        "promotions" | "promotion" | "promo" | "ads" | "ad" | "推广" | "促销" | "广告" => {
            Some(MailCategory::Promotions)
        }
        "newsletters" | "newsletter" | "subscriptions" | "subscription" | "订阅" | "通讯"
        | "简报" => Some(MailCategory::Newsletters),
        "updates" | "update" | "notifications" | "notification" | "更新" | "通知" | "动态" => {
            Some(MailCategory::Updates)
        }
        _ => None,
    }
}

/// Parses a raw search input string into a [`StructuredSearchQuery`].
///
/// Recognized operators (`from:`, `to:`, `has:`, `is:`, `category:`, `after:`,
/// `before:`, `account:`) are extracted case-insensitively. Unrecognized `key:value`
/// tokens (such as URLs or `Re:` prefixes) and invalid dates are preserved safely
/// in `text_terms`.
pub fn parse_search_query(raw: &str) -> StructuredSearchQuery {
    let mut out = StructuredSearchQuery::default();
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return out;
    }

    for token in tokenize(trimmed) {
        match token {
            Token::QuotedPhrase(phrase) => {
                let p = phrase.trim();
                if !p.is_empty() {
                    out.text_terms.push(p.to_owned());
                }
            }
            Token::Word {
                raw: raw_tok,
                key: Some(key),
                value: Some(val),
            } => {
                let key_lower = key.to_ascii_lowercase();
                let val_trimmed = val.trim();
                if val_trimmed.is_empty() {
                    out.text_terms.push(raw_tok);
                    continue;
                }
                match key_lower.as_str() {
                    "from" => out.from.push(val_trimmed.to_owned()),
                    "to" => out.to.push(val_trimmed.to_owned()),
                    "has" => match val_trimmed.to_ascii_lowercase().as_str() {
                        "attachment" | "attachments" | "file" => {
                            out.has_attachment = Some(true);
                        }
                        _ => out.text_terms.push(raw_tok),
                    },
                    "is" => match val_trimmed.to_ascii_lowercase().as_str() {
                        "unread" => out.is_read = Some(false),
                        "read" => out.is_read = Some(true),
                        "starred" => out.is_starred = Some(true),
                        "vip" => out.is_vip = Some(true),
                        "pinned" => out.is_pinned = Some(true),
                        "muted" => out.is_muted = Some(true),
                        _ => out.text_terms.push(raw_tok),
                    },
                    "category" => {
                        if let Some(cat) = parse_category_alias(val_trimmed) {
                            out.category = Some(cat);
                        } else {
                            out.text_terms.push(raw_tok);
                        }
                    }
                    "label" => out.labels.push(val_trimmed.to_owned()),
                    "after" => {
                        if let Some((canonical, start_ts, _)) = parse_utc_date(val_trimmed) {
                            out.after_date = Some(canonical);
                            out.after_ts = Some(start_ts);
                        } else {
                            out.text_terms.push(raw_tok);
                        }
                    }
                    "before" => {
                        if let Some((canonical, _, end_ts)) = parse_utc_date(val_trimmed) {
                            out.before_date = Some(canonical);
                            out.before_ts = Some(end_ts);
                        } else {
                            out.text_terms.push(raw_tok);
                        }
                    }
                    "account" => {
                        out.account = Some(val_trimmed.to_owned());
                    }
                    _ => out.text_terms.push(raw_tok),
                }
            }
            Token::Word { raw: raw_tok, .. } => {
                if !raw_tok.is_empty() {
                    out.text_terms.push(raw_tok);
                }
            }
        }
    }

    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_all_structured_operators_and_text_terms() {
        let q = parse_search_query(
            r#"from:github TO:alice@example.com has:attachment is:unread is:starred category:primary after:2026-03-01 before:2026-03-31 account:demo-gmail "SQLite WAL" invoice"#,
        );
        assert_eq!(q.from, vec!["github"]);
        assert_eq!(q.to, vec!["alice@example.com"]);
        assert_eq!(q.has_attachment, Some(true));
        assert_eq!(q.is_read, Some(false));
        assert_eq!(q.is_starred, Some(true));
        assert_eq!(q.category, Some(MailCategory::Primary));
        assert_eq!(q.after_date.as_deref(), Some("2026-03-01"));
        assert_eq!(q.after_ts, Some(1_772_323_200)); // 2026-03-01T00:00:00Z
        assert_eq!(q.before_date.as_deref(), Some("2026-03-31"));
        assert_eq!(q.before_ts, Some(1_775_001_599)); // 2026-03-31T23:59:59Z
        assert_eq!(q.account.as_deref(), Some("demo-gmail"));
        assert_eq!(q.text_terms, vec!["SQLite WAL", "invoice"]);
        assert!(!q.is_empty());
        assert!(q.has_structured_filters());
    }

    #[test]
    fn parses_quoted_operator_values_with_spaces() {
        let q =
            parse_search_query(r#"from:"Cloud Weekly" account:"Personal Gmail" to:"Bob Smith""#);
        assert_eq!(q.from, vec!["Cloud Weekly"]);
        assert_eq!(q.account.as_deref(), Some("Personal Gmail"));
        assert_eq!(q.to, vec!["Bob Smith"]);
        assert!(q.text_terms.is_empty());
    }

    #[test]
    fn parses_operator_aliases_and_chinese_categories() {
        let q1 = parse_search_query("has:attachments is:read category:推广");
        assert_eq!(q1.has_attachment, Some(true));
        assert_eq!(q1.is_read, Some(true));
        assert_eq!(q1.category, Some(MailCategory::Promotions));

        let q2 = parse_search_query("has:file category:订阅");
        assert_eq!(q2.has_attachment, Some(true));
        assert_eq!(q2.category, Some(MailCategory::Newsletters));

        let q3 = parse_search_query("category:主要");
        assert_eq!(q3.category, Some(MailCategory::Primary));
    }

    #[test]
    fn handles_leap_year_and_invalid_dates() {
        // 2024 is a leap year; 2024-02-29 is valid.
        let valid_leap = parse_search_query("after:2024/02/29 before:2024-02-29");
        assert_eq!(valid_leap.after_date.as_deref(), Some("2024-02-29"));
        assert_eq!(valid_leap.after_ts, Some(1_709_164_800)); // 2024-02-29T00:00:00Z
        assert_eq!(valid_leap.before_date.as_deref(), Some("2024-02-29"));
        assert_eq!(valid_leap.before_ts, Some(1_709_251_199)); // 2024-02-29T23:59:59Z
        assert!(valid_leap.text_terms.is_empty());

        // 2023 is not a leap year; 2023-02-29 must fall back to text_terms.
        let invalid_leap = parse_search_query("after:2023-02-29 before:2026-13-01");
        assert_eq!(invalid_leap.after_date, None);
        assert_eq!(invalid_leap.after_ts, None);
        assert_eq!(invalid_leap.before_date, None);
        assert_eq!(invalid_leap.before_ts, None);
        assert_eq!(
            invalid_leap.text_terms,
            vec!["after:2023-02-29", "before:2026-13-01"]
        );

        // Century non-leap (1900) vs 400-year leap (2000).
        assert!(parse_utc_date("1900-02-29").is_none());
        let y2k = parse_utc_date("2000-02-29").expect("2000-02-29 is a leap day");
        assert_eq!(y2k.0, "2000-02-29");
        assert_eq!(y2k.1, 951_782_400); // 2000-02-29T00:00:00Z
        assert_eq!(y2k.2, 951_868_799); // 2000-02-29T23:59:59Z
    }

    #[test]
    fn preserves_unrecognized_colon_tokens_and_urls_as_text() {
        let q = parse_search_query(
            "Re: invoice https://example.com/a:b foo:bar is:unknown has:magic category:nope from:",
        );
        assert!(!q.has_structured_filters());
        assert_eq!(
            q.text_terms,
            vec![
                "Re:",
                "invoice",
                "https://example.com/a:b",
                "foo:bar",
                "is:unknown",
                "has:magic",
                "category:nope",
                "from:",
            ]
        );
    }

    #[test]
    fn canonical_serializer_round_trips_idempotently() {
        let original = parse_search_query(
            r#"invoice account:"Personal Gmail" from:"Cloud Weekly" from:stripe is:unread is:starred has:attachment category:promotions after:2026/01/05 before:2026-01-12 "SQLite WAL" 发票"#,
        );
        let serialized = original.to_query_string();
        assert_eq!(
            serialized,
            r#"from:"Cloud Weekly" from:stripe has:attachment is:unread is:starred category:promotions after:2026-01-05 before:2026-01-12 account:"Personal Gmail" invoice "SQLite WAL" 发票"#
        );
        let reparsed = parse_search_query(&serialized);
        assert_eq!(reparsed, original);
        assert_eq!(reparsed.to_query_string(), serialized);
    }

    #[test]
    fn empty_and_whitespace_queries_parse_to_empty() {
        let q = parse_search_query("   \t\n  ");
        assert!(q.is_empty());
        assert!(!q.has_structured_filters());
        assert_eq!(q.to_query_string(), "");
    }

    #[test]
    fn normalize_syncs_dates_and_strips_invalid_or_blank_fields() {
        let mut q = StructuredSearchQuery {
            from: vec!["  github  ".to_owned(), " ".to_owned()],
            after_date: Some("2026/03/01".to_owned()),
            before_date: Some("2026-02-30".to_owned()),
            account: Some("   ".to_owned()),
            ..Default::default()
        };
        q.normalize();
        assert_eq!(q.from, vec!["github"]);
        assert_eq!(q.after_date.as_deref(), Some("2026-03-01"));
        assert_eq!(q.after_ts, Some(1_772_323_200));
        assert_eq!(q.before_date, None);
        assert_eq!(q.before_ts, None);
        assert_eq!(q.account, None);
    }

    #[test]
    fn category_alias_table_matches_unified_spec() {
        for raw in ["primary", "MAIN", "important", "主要", "重要"] {
            assert_eq!(
                parse_category_alias(raw),
                Some(MailCategory::Primary),
                "expected primary for {raw}"
            );
            assert_eq!(
                parse_search_query(&format!("category:{raw}")).category,
                Some(MailCategory::Primary)
            );
        }
        for raw in [
            "promotions",
            "promotion",
            "promo",
            "ads",
            "ad",
            "推广",
            "促销",
            "广告",
        ] {
            assert_eq!(
                parse_category_alias(raw),
                Some(MailCategory::Promotions),
                "expected promotions for {raw}"
            );
            assert_eq!(
                parse_search_query(&format!("category:{raw}")).category,
                Some(MailCategory::Promotions)
            );
        }
        for raw in [
            "newsletters",
            "newsletter",
            "subscriptions",
            "subscription",
            "订阅",
            "通讯",
            "简报",
        ] {
            assert_eq!(
                parse_category_alias(raw),
                Some(MailCategory::Newsletters),
                "expected newsletters for {raw}"
            );
            assert_eq!(
                parse_search_query(&format!("category:{raw}")).category,
                Some(MailCategory::Newsletters)
            );
        }
        for raw in [
            "updates",
            "update",
            "notifications",
            "notification",
            "更新",
            "通知",
            "动态",
        ] {
            assert_eq!(
                parse_category_alias(raw),
                Some(MailCategory::Updates),
                "expected updates for {raw}"
            );
            assert_eq!(
                parse_search_query(&format!("category:{raw}")).category,
                Some(MailCategory::Updates)
            );
        }
        assert_eq!(parse_category_alias("unknown"), None);
    }

    #[test]
    fn to_query_string_quotes_operator_like_text_terms_for_idempotence() {
        let q = StructuredSearchQuery {
            text_terms: vec![
                "from:github".to_owned(),
                "TO:alice@example.com".to_owned(),
                "has:attachment".to_owned(),
                "IS:unread".to_owned(),
                "category:primary".to_owned(),
                "after:2026-03-01".to_owned(),
                "before:2026-03-31".to_owned(),
                "account:work".to_owned(),
                "from:".to_owned(),
                "foo:bar".to_owned(),
                "plain".to_owned(),
            ],
            ..Default::default()
        };
        let serialized = q.to_query_string();
        assert_eq!(
            serialized,
            r#""from:github" "TO:alice@example.com" "has:attachment" "IS:unread" "category:primary" "after:2026-03-01" "before:2026-03-31" "account:work" from: foo:bar plain"#
        );
        let reparsed = parse_search_query(&serialized);
        assert_eq!(reparsed, q);
        assert_eq!(reparsed.to_query_string(), serialized);
    }

    #[test]
    fn parses_serializes_and_normalizes_label_operators() {
        let q = parse_search_query(r#"LABEL:finance label:"Q4 Launch" is:unread invoice"#);
        assert_eq!(q.labels, vec!["finance", "Q4 Launch"]);
        assert_eq!(q.is_read, Some(false));
        assert_eq!(q.text_terms, vec!["invoice"]);
        assert!(q.has_structured_filters());

        let serialized = q.to_query_string();
        assert_eq!(
            serialized,
            r#"is:unread label:finance label:"Q4 Launch" invoice"#
        );
        let reparsed = parse_search_query(&serialized);
        assert_eq!(reparsed, q);

        // Bare `label:` without value stays in text_terms.
        let bare = parse_search_query("label:");
        assert!(bare.labels.is_empty());
        assert_eq!(bare.text_terms, vec!["label:"]);

        // Operator-like text term `label:finance` is quoted on serialization for idempotence.
        let literal_text = StructuredSearchQuery {
            text_terms: vec!["label:finance".to_owned()],
            ..Default::default()
        };
        let literal_ser = literal_text.to_query_string();
        assert_eq!(literal_ser, r#""label:finance""#);
        assert_eq!(parse_search_query(&literal_ser), literal_text);

        // Normalization trims and drops blank label entries.
        let mut dirty = StructuredSearchQuery {
            labels: vec![
                "  VIP  ".to_owned(),
                "   ".to_owned(),
                "重要客户".to_owned(),
            ],
            ..Default::default()
        };
        dirty.normalize();
        assert_eq!(dirty.labels, vec!["VIP", "重要客户"]);
    }

    #[test]
    fn parses_and_serializes_is_muted_operator() {
        let q = parse_search_query("IS:MUTED from:team@example.com digest");
        assert_eq!(q.is_muted, Some(true));
        assert_eq!(q.from, vec!["team@example.com"]);
        assert_eq!(q.text_terms, vec!["digest"]);
        assert!(q.has_structured_filters());
        assert!(!q.is_empty());

        let serialized = q.to_query_string();
        assert_eq!(serialized, "from:team@example.com is:muted digest");
        assert_eq!(parse_search_query(&serialized), q);

        // Standalone is:muted
        let only_muted = parse_search_query("is:muted");
        assert_eq!(only_muted.is_muted, Some(true));
        assert!(only_muted.has_structured_filters());
        assert_eq!(only_muted.to_query_string(), "is:muted");
    }
}
