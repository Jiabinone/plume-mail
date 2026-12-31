use serde::Deserialize;

use plume_core::AiSummaryResult;

use crate::AiOtpResult;

pub(crate) fn deserialize_null_or_string_or_vec<'de, D>(
    deserializer: D,
) -> std::result::Result<Vec<String>, D::Error>
where
    D: serde::Deserializer<'de>,
{
    #[derive(Deserialize)]
    #[serde(untagged)]
    enum StringOrVec {
        Single(String),
        List(Vec<Option<String>>),
    }

    match Option::<StringOrVec>::deserialize(deserializer)? {
        None => Ok(Vec::new()),
        Some(StringOrVec::Single(s)) => Ok(vec![s]),
        Some(StringOrVec::List(list)) => Ok(list.into_iter().flatten().collect()),
    }
}

pub(crate) fn deserialize_null_or_string<'de, D>(
    deserializer: D,
) -> std::result::Result<String, D::Error>
where
    D: serde::Deserializer<'de>,
{
    Ok(Option::<String>::deserialize(deserializer)?.unwrap_or_default())
}

pub(crate) fn deserialize_null_or_vec<'de, D, T>(
    deserializer: D,
) -> std::result::Result<Vec<T>, D::Error>
where
    D: serde::Deserializer<'de>,
    T: Deserialize<'de>,
{
    Ok(Option::<Vec<T>>::deserialize(deserializer)?.unwrap_or_default())
}

pub(crate) fn extract_json_from_fenced_block(raw: &str) -> Option<&str> {
    let mut rest = raw;
    let mut first_generic: Option<&str> = None;

    while let Some(open_pos) = rest.find("```") {
        let after_open = &rest[open_pos + 3..];
        let (lang_tag, body_after_header) = match after_open.find('\n') {
            Some(nl) => (after_open[..nl].trim(), &after_open[nl + 1..]),
            None => break,
        };
        let Some(close_pos) = body_after_header.find("```") else {
            break;
        };
        let block = body_after_header[..close_pos].trim();
        if let (Some(start), Some(end)) = (block.find('{'), block.rfind('}'))
            && start < end
        {
            let slice = &block[start..=end];
            if lang_tag.eq_ignore_ascii_case("json") {
                return Some(slice);
            }
            if first_generic.is_none() {
                first_generic = Some(slice);
            }
        }
        rest = &body_after_header[close_pos + 3..];
    }

    first_generic
}

pub(crate) fn extract_json_object(raw: &str) -> &str {
    if let Some(fenced_json) = extract_json_from_fenced_block(raw) {
        return fenced_json;
    }
    let cleaned = strip_code_fences(raw).trim();
    if cleaned.starts_with('{') && cleaned.ends_with('}') {
        return cleaned;
    }
    if let (Some(start), Some(end)) = (cleaned.find('{'), cleaned.rfind('}'))
        && start < end
    {
        return &cleaned[start..=end];
    }
    cleaned
}

/// Parses optional `SUBJECT: ...\n---\n<body>` formatting produced by `polish_text_stream`.
pub fn parse_polished_email_output(
    raw: &str,
    original_subject: &str,
    include_subject: bool,
) -> (String, String) {
    let cleaned = strip_code_fences(raw).trim();
    if !include_subject {
        return (original_subject.to_owned(), cleaned.to_owned());
    }
    let mut lines = cleaned.lines();
    if let Some(first) = lines.next() {
        let trimmed_first = first.trim();
        let extracted_subject = trimmed_first
            .strip_prefix("SUBJECT:")
            .or_else(|| trimmed_first.strip_prefix("Subject:"))
            .or_else(|| trimmed_first.strip_prefix("主题："))
            .or_else(|| trimmed_first.strip_prefix("主题:"))
            .map(str::trim);
        if let Some(subj) = extracted_subject {
            let rest_lines: Vec<&str> = lines.collect();
            let body_start = rest_lines
                .iter()
                .position(|l| l.trim() == "---")
                .map(|idx| idx + 1)
                .unwrap_or(0);
            let body = rest_lines[body_start..].join("\n").trim().to_owned();
            let final_subj = if subj.is_empty() {
                original_subject.to_owned()
            } else {
                subj.to_owned()
            };
            return (final_subj, body);
        }
    }
    (original_subject.to_owned(), cleaned.to_owned())
}

pub fn parse_ai_otp_output(raw: &str) -> AiOtpResult {
    let cleaned = strip_code_fences(raw).trim();
    #[derive(Deserialize)]
    struct RawAiOtp {
        #[serde(default)]
        is_otp: bool,
        #[serde(default)]
        code: Option<String>,
        #[serde(default)]
        service: Option<String>,
    }
    let candidate_json = if cleaned.starts_with('{') {
        cleaned
    } else if let (Some(start), Some(end)) = (cleaned.find('{'), cleaned.rfind('}'))
        && start < end
    {
        &cleaned[start..=end]
    } else {
        cleaned
    };

    if let Ok(parsed) = serde_json::from_str::<RawAiOtp>(candidate_json) {
        let code = parsed
            .code
            .map(|c| c.trim().to_owned())
            .filter(|c| !c.is_empty());
        let service = parsed
            .service
            .map(|s| s.trim().to_owned())
            .filter(|s| !s.is_empty());
        let is_otp = parsed.is_otp && code.is_some();
        return AiOtpResult {
            is_otp,
            code: if is_otp { code } else { None },
            service: if is_otp { service } else { None },
        };
    }
    AiOtpResult {
        is_otp: false,
        code: None,
        service: None,
    }
}

pub fn reply_subject_for(subject: &str) -> String {
    if subject.to_ascii_lowercase().starts_with("re:") {
        subject.to_owned()
    } else {
        format!("Re: {subject}")
    }
}

pub fn parse_streaming_summary(raw: &str) -> AiSummaryResult {
    let cleaned = strip_code_fences(raw);
    if cleaned.starts_with('{')
        && let Ok(parsed) = serde_json::from_str::<AiSummaryResult>(cleaned)
    {
        return parsed;
    }

    let mut lines = cleaned.lines().map(str::trim).filter(|l| !l.is_empty());
    let Some(first_line) = lines.next() else {
        return AiSummaryResult {
            tldr: String::new(),
            bullet_points: Vec::new(),
        };
    };

    let tldr = strip_tldr_prefix(first_line).to_owned();
    let mut bullet_points = Vec::new();
    for line in lines {
        let candidate = strip_bullet_prefix(line).unwrap_or(line).trim();
        if !candidate.is_empty() {
            bullet_points.push(candidate.to_owned());
        }
    }

    AiSummaryResult {
        tldr,
        bullet_points,
    }
}

fn strip_tldr_prefix(line: &str) -> &str {
    let trimmed = line.trim();
    if let Some(rest) = trimmed.strip_prefix("摘要：") {
        return rest.trim();
    }
    if let Some(rest) = trimmed.strip_prefix("摘要:") {
        return rest.trim();
    }
    let lower = trimmed.to_ascii_lowercase();
    for prefix in ["tl;dr:", "tl;dr：", "tldr:", "tldr："] {
        if lower.starts_with(prefix) {
            return trimmed[prefix.len()..].trim();
        }
    }
    trimmed
}

fn strip_bullet_prefix(line: &str) -> Option<&str> {
    if let Some(rest) = line.strip_prefix("- ") {
        return Some(rest);
    }
    if let Some(rest) = line.strip_prefix("* ") {
        return Some(rest);
    }
    if let Some(rest) = line.strip_prefix("• ") {
        return Some(rest);
    }
    if line == "-" || line == "*" || line == "•" {
        return Some("");
    }
    // Numbered list prefixes: `1. `, `2) `, `1、` (or partial marker-only `1.` / `2)` / `1、`)
    let bytes = line.as_bytes();
    let mut digits_end = 0;
    while digits_end < bytes.len() && bytes[digits_end].is_ascii_digit() {
        digits_end += 1;
    }
    if digits_end > 0 && digits_end <= 3 {
        let after_digits = &line[digits_end..];
        if let Some(rest) = after_digits.strip_prefix(". ") {
            return Some(rest);
        }
        if let Some(rest) = after_digits.strip_prefix(") ") {
            return Some(rest);
        }
        if let Some(rest) = after_digits.strip_prefix('、') {
            return Some(rest);
        }
        if after_digits == "." || after_digits == ")" {
            return Some("");
        }
    }
    None
}

pub(crate) fn strip_code_fences(s: &str) -> &str {
    let trimmed = s.trim();
    if let Some(rest) = trimmed.strip_prefix("```json") {
        rest.trim().strip_suffix("```").unwrap_or(rest).trim()
    } else if let Some(rest) = trimmed.strip_prefix("```") {
        rest.trim().strip_suffix("```").unwrap_or(rest).trim()
    } else {
        trimmed
    }
}
