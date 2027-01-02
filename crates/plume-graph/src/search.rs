//! Microsoft Graph KQL `$search` query builder supporting pipe-separated OR-groups (`a|b|c`).

/// Converts whitespace-separated tokens (honoring quoted phrases) and pipe-separated OR-groups
/// (`a|b|c`) into KQL syntax such as `("a" OR "b" OR "c")`.
pub(crate) fn format_kql_query(query: &str) -> String {
    let sanitized = query.replace(['\r', '\n'], " ");
    let trimmed = sanitized.trim();
    if !trimmed.contains('|') {
        return trimmed.to_owned();
    }

    let tokens = split_search_tokens(trimmed);
    let mut out = Vec::with_capacity(tokens.len());
    for token in tokens {
        if has_unquoted_pipe(&token) {
            let (prefix, body) = split_operator_prefix(&token);
            let alts = split_or_alternatives(body);
            if alts.len() >= 2 {
                let quoted: Vec<String> = alts
                    .into_iter()
                    .map(|alt| format!(r#""{}""#, alt.replace('"', "\\\"")))
                    .collect();
                let group = format!("({})", quoted.join(" OR "));
                out.push(match prefix {
                    Some(p) => format!("{p}{group}"),
                    None => group,
                });
            } else if let Some(only) = alts.into_iter().next() {
                let formatted = format!(r#""{}""#, only.replace('"', "\\\""));
                out.push(match prefix {
                    Some(p) => format!("{p}{formatted}"),
                    None => formatted,
                });
            }
        } else {
            out.push(token);
        }
    }
    out.join(" ")
}

/// Formats a query into the double-quoted Microsoft Graph OData `$search` parameter value.
pub(crate) fn build_graph_search_param(query: &str) -> String {
    let kql = format_kql_query(query);
    let escaped = kql.replace('\\', "\\\\").replace('"', "\\\"");
    format!(r#""{escaped}""#)
}

fn split_search_tokens(query: &str) -> Vec<String> {
    let mut tokens = Vec::new();
    let mut current = String::new();
    let mut in_quotes = false;
    let mut chars = query.chars();
    while let Some(ch) = chars.next() {
        match ch {
            '"' => {
                in_quotes = !in_quotes;
                current.push(ch);
            }
            '\\' if in_quotes => {
                current.push(ch);
                if let Some(next) = chars.next() {
                    current.push(next);
                }
            }
            c if c.is_whitespace() && !in_quotes => {
                if !current.is_empty() {
                    tokens.push(std::mem::take(&mut current));
                }
            }
            _ => current.push(ch),
        }
    }
    if !current.is_empty() {
        tokens.push(current);
    }
    tokens
}

fn has_unquoted_pipe(token: &str) -> bool {
    let mut in_quotes = false;
    let mut escaped = false;
    for ch in token.chars() {
        if escaped {
            escaped = false;
            continue;
        }
        match ch {
            '\\' if in_quotes => escaped = true,
            '"' => in_quotes = !in_quotes,
            '|' if !in_quotes => return true,
            _ => {}
        }
    }
    false
}

fn split_operator_prefix(token: &str) -> (Option<&str>, &str) {
    if let Some(colon_idx) = token.find(':') {
        let head = &token[..colon_idx];
        let rest = &token[colon_idx + 1..];
        if !head.is_empty()
            && !rest.is_empty()
            && !head.contains('"')
            && !head.contains('|')
            && head
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')
        {
            return (Some(&token[..=colon_idx]), rest);
        }
    }
    (None, token)
}

fn split_or_alternatives(token: &str) -> Vec<String> {
    let mut parts = Vec::new();
    let mut current = String::new();
    let mut in_quotes = false;
    let mut escaped = false;
    for ch in token.chars() {
        if escaped {
            current.push(ch);
            escaped = false;
            continue;
        }
        match ch {
            '\\' if in_quotes => escaped = true,
            '"' => {
                in_quotes = !in_quotes;
                current.push(ch);
            }
            '|' if !in_quotes => {
                let cleaned = strip_wrapping_quotes(current.trim());
                if !cleaned.is_empty() {
                    parts.push(cleaned.to_owned());
                }
                current.clear();
            }
            _ => current.push(ch),
        }
    }
    let cleaned = strip_wrapping_quotes(current.trim());
    if !cleaned.is_empty() {
        parts.push(cleaned.to_owned());
    }
    parts
}

fn strip_wrapping_quotes(input: &str) -> &str {
    input
        .strip_prefix('"')
        .and_then(|s| s.strip_suffix('"'))
        .unwrap_or(input)
        .trim()
}
