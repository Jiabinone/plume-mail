use std::time::{SystemTime, UNIX_EPOCH};

use plume_core::{
    AccountId, AiParseSearchResult, CoreError, MailRule, Result, StructuredSearchQuery,
    parse_category_alias, validate_rule,
};
use serde::Deserialize;

use crate::parsers::{deserialize_null_or_string_or_vec, extract_json_object, strip_code_fences};
use crate::tasks::describe_language;
use crate::{AiClient, AiParsedRuleDraft};

#[derive(Debug, Clone, Default, Deserialize)]
struct AiParsedSearchDraft {
    #[serde(default, deserialize_with = "deserialize_null_or_string_or_vec")]
    from: Vec<String>,
    #[serde(default, deserialize_with = "deserialize_null_or_string_or_vec")]
    to: Vec<String>,
    #[serde(default)]
    has_attachment: Option<bool>,
    #[serde(default)]
    is_read: Option<bool>,
    #[serde(default)]
    is_starred: Option<bool>,
    #[serde(default)]
    is_vip: Option<bool>,
    #[serde(default)]
    is_pinned: Option<bool>,
    #[serde(default)]
    category: Option<String>,
    #[serde(default, alias = "after")]
    after_date: Option<String>,
    #[serde(default, alias = "before")]
    before_date: Option<String>,
    #[serde(default)]
    account: Option<String>,
    #[serde(default, deserialize_with = "deserialize_null_or_string_or_vec")]
    text_terms: Vec<String>,
    #[serde(default, deserialize_with = "deserialize_null_or_string_or_vec")]
    cross_language_terms: Vec<String>,
    #[serde(default)]
    explanation: Option<String>,
}

const MAX_AI_OR_GROUP_TERMS: usize = 4;

fn sanitize_cross_language_term(raw: &str) -> Option<String> {
    let cleaned = raw
        .replace('|', " ")
        .trim()
        .trim_matches(|c: char| matches!(c, '"' | '\'' | '`' | '“' | '”' | '‘' | '’' | ',' | ';'))
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ");
    if cleaned.is_empty() || cleaned.contains(':') || cleaned.chars().count() > 36 {
        return None;
    }
    Some(cleaned)
}

fn merge_cross_language_terms(text_terms: &mut [String], cross_language_terms: Vec<String>) {
    let mut cleaned_cross = Vec::new();
    for raw in cross_language_terms {
        if let Some(term) = sanitize_cross_language_term(&raw)
            && !cleaned_cross
                .iter()
                .any(|existing: &String| existing.eq_ignore_ascii_case(&term))
        {
            cleaned_cross.push(term);
        }
    }
    if cleaned_cross.is_empty() || text_terms.is_empty() {
        return;
    }

    let mut group_parts: Vec<String> = Vec::new();
    for part in text_terms[0].split('|') {
        if let Some(clean) = sanitize_cross_language_term(part)
            && !group_parts
                .iter()
                .any(|existing| existing.eq_ignore_ascii_case(&clean))
        {
            group_parts.push(clean);
        }
    }
    if group_parts.is_empty() {
        return;
    }

    for alt in cleaned_cross {
        if group_parts.len() >= MAX_AI_OR_GROUP_TERMS {
            break;
        }
        let dup_in_group = group_parts
            .iter()
            .any(|existing| existing.eq_ignore_ascii_case(&alt));
        let dup_in_other_terms = text_terms[1..]
            .iter()
            .any(|other| other.eq_ignore_ascii_case(&alt));
        if !dup_in_group && !dup_in_other_terms {
            group_parts.push(alt);
        }
    }

    text_terms[0] = group_parts.join("|");
}

impl AiClient {
    /// Translates a natural-language Chinese or English mail automation request into a validated
    /// [`MailRule`] draft and concise user-facing explanation without persisting anything.
    pub async fn parse_mail_rule(
        &self,
        prompt: &str,
        account_id: Option<AccountId>,
        available_folders: &[String],
        target_language: Option<&str>,
    ) -> Result<(MailRule, String)> {
        let trimmed_prompt = prompt.trim();
        if trimmed_prompt.is_empty() {
            return Err(CoreError::InvalidArgument(
                "rule prompt must not be empty".to_owned(),
            ));
        }

        let lang_instruction = match target_language.map(str::trim).filter(|s| !s.is_empty()) {
            Some(code) => format!(
                "Write `name` (concise, <= 60 chars) and `explanation` (1 concise sentence) strictly in {}.",
                describe_language(code)
            ),
            None => "Write `name` (concise, <= 60 chars) and `explanation` (1 concise sentence) in the same language as the user's request.".to_owned(),
        };

        let system = format!(
            "You are a deterministic email rule compiler for Plume Mail. Translate the user's request into a single JSON object matching:\n\
             {{\"name\":\"...\",\"match_mode\":\"all|any\",\"conditions\":[{{\"field\":\"...\",\"op\":\"...\",\"value\":\"...\"}}],\"actions\":[{{\"kind\":\"...\",\"value\":null|\"...\"}}],\"stop_processing\":false,\"explanation\":\"...\"}}\n\
             STRICT SCHEMA RULES:\n\
             - match_mode: ONLY \"all\" or \"any\".\n\
             - conditions (1 to 10 items):\n\
               - field: ONLY one of \"from\", \"from_domain\", \"to\", \"subject\", \"body\", \"has_attachment\", \"category\", \"has_unsubscribe\".\n\
               - op: ONLY one of \"contains\", \"not_contains\", \"equals\", \"ends_with\", \"is\".\n\
               - For \"from_domain\", use op \"equals\" with a bare domain like \"stripe.com\" (no @ prefix).\n\
               - For \"has_attachment\" or \"has_unsubscribe\", use op \"is\" with value \"true\" or \"false\".\n\
               - For \"category\", use op \"is\" with value one of \"primary\", \"promotions\", \"newsletters\", \"updates\".\n\
             - actions (1 to 6 items):\n\
               - kind: ONLY one of \"mark_read\", \"star\", \"archive\", \"move_to_folder\", \"set_category\", \"mark_needs_reply\".\n\
               - \"mark_read\", \"star\", \"archive\" MUST set \"value\": null.\n\
               - \"move_to_folder\" MUST set \"value\" to a non-empty folder path (prefer one from Available folders if relevant).\n\
               - \"set_category\" MUST set \"value\" to one of \"primary\", \"promotions\", \"newsletters\", \"updates\".\n\
               - \"mark_needs_reply\" MUST set \"value\" to \"true\" or \"false\".\n\
             - SAFETY: NEVER output delete, forward, or auto_reply actions. Only non-destructive actions listed above are permitted.\n\
             - Return ONLY strict JSON with no prose or commentary. {lang_instruction}"
        );

        let user = if available_folders.is_empty() {
            format!("User rule request:\n{trimmed_prompt}")
        } else {
            format!(
                "Available folders: {}\n\nUser rule request:\n{trimmed_prompt}",
                available_folders.join(", ")
            )
        };

        let raw = self.complete(&system, &user).await?;
        let cleaned = strip_code_fences(&raw).trim();
        let draft: AiParsedRuleDraft = serde_json::from_str(cleaned).map_err(|e| {
            CoreError::Protocol(format!("AI produced an unsupported or malformed rule: {e}"))
        })?;

        let now = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap_or_default()
            .as_secs() as i64;
        let name = draft.name.trim().to_owned();
        let explanation = {
            let trimmed = draft.explanation.trim();
            if trimmed.is_empty() {
                name.clone()
            } else {
                trimmed.to_owned()
            }
        };

        let mut rule = MailRule {
            id: uuid::Uuid::new_v4().to_string(),
            name,
            enabled: true,
            account_id,
            match_mode: draft.match_mode,
            conditions: draft.conditions,
            actions: draft.actions,
            stop_processing: draft.stop_processing,
            priority: 0,
            hit_count: 0,
            last_hit_ts: None,
            created_at_ts: now,
            updated_at_ts: now,
        };

        plume_core::normalize_rule(&mut rule);

        validate_rule(&rule).map_err(|reason| {
            CoreError::InvalidArgument(format!("AI generated an invalid mail rule: {reason}"))
        })?;

        Ok((rule, explanation))
    }

    /// Translates a Chinese or English natural-language search sentence into a validated
    /// [`AiParseSearchResult`] containing canonical operator syntax, normalized structured
    /// filters, and a concise user-facing explanation.
    pub async fn parse_search_query(
        &self,
        natural_query: &str,
        today_date: &str,
        account_hints: &[(String, String, String)],
        locale: Option<&str>,
    ) -> Result<AiParseSearchResult> {
        let trimmed_query = natural_query.trim();
        if trimmed_query.is_empty() {
            return Err(CoreError::InvalidArgument(
                "search query must not be empty".to_owned(),
            ));
        }

        let lang_instruction = match locale.map(str::trim).filter(|s| !s.is_empty()) {
            Some(code) => format!(
                "Write `explanation` (1 concise sentence, <= 120 chars) strictly in {}.",
                describe_language(code)
            ),
            None => "Write `explanation` (1 concise sentence, <= 120 chars) in the same language as the user's search query.".to_owned(),
        };

        let system = format!(
            "You are a deterministic email search query compiler for Plume Mail. Translate the user's natural-language search sentence into a single strict JSON object matching:\n\
             {{\"from\":[],\"to\":[],\"has_attachment\":null,\"is_read\":null,\"is_starred\":null,\"is_vip\":null,\"category\":null,\"after_date\":null,\"before_date\":null,\"account\":null,\"text_terms\":[],\"cross_language_terms\":[],\"explanation\":\"...\"}}\n\
             STRICT SCHEMA RULES:\n\
             - from / to: arrays of sender or recipient names, domains, or email addresses.\n\
             - has_attachment: true or null (use null if not requested).\n\
             - is_read: false for unread, true for read, or null if unspecified.\n\
             - is_starred: true or null (use null if not requested).\n\
             - is_vip: true or null (use true when asking for VIP or important-contact emails, else null).\n\
             - category: ONLY one of \"primary\", \"promotions\", \"newsletters\", \"updates\", or null.\n\
             - after_date / before_date: inclusive UTC calendar dates formatted as \"YYYY-MM-DD\", or null. Resolve relative dates (today, yesterday, last week, this month) against the provided Today (UTC) date.\n\
             - account: account display name, email, or id from Available accounts if the user scoped the search to a specific account, otherwise null.\n\
             - text_terms: remaining subject/body keywords or exact phrases not covered by structured filters.\n\
             - cross_language_terms: when `text_terms` contains a general workplace/office topic keyword (such as Chinese 发票/合同/账单/机票/会议/报价/报销/续约/快递/验证码/安全/周报 or English invoice/contract/meeting/receipt/flight/renewal/quote/expense), provide 1 to 3 concise core cross-language equivalents (add English equivalents for Chinese input; add Chinese equivalents for English input) to enable bilingual OR recall. Leave `cross_language_terms` as [] for proper nouns, person/brand names, order IDs, or exact codes. When non-empty, briefly mention the cross-language expansion in `explanation`.\n\
             - Return ONLY strict JSON with no markdown prose or commentary. {lang_instruction}"
        );

        let mut user_parts = vec![format!("Today (UTC): {}", today_date.trim())];
        if !account_hints.is_empty() {
            let formatted_accounts: Vec<String> = account_hints
                .iter()
                .map(|(id, name, email)| format!("{name} (id: {id}, email: {email})"))
                .collect();
            user_parts.push(format!(
                "Available accounts: {}",
                formatted_accounts.join("; ")
            ));
        }
        user_parts.push(format!("User search query:\n{trimmed_query}"));
        let user = user_parts.join("\n");

        let raw = self.complete(&system, &user).await?;
        let cleaned = extract_json_object(&raw);
        let draft: AiParsedSearchDraft = serde_json::from_str(cleaned).map_err(|e| {
            CoreError::Protocol(format!(
                "AI produced a malformed search query JSON payload: {e}"
            ))
        })?;

        let category = draft.category.as_deref().and_then(parse_category_alias);

        let mut parsed = StructuredSearchQuery {
            from: draft.from,
            to: draft.to,
            has_attachment: draft.has_attachment.filter(|&v| v),
            is_read: draft.is_read,
            is_starred: draft.is_starred.filter(|&v| v),
            is_vip: draft.is_vip.filter(|&v| v),
            is_pinned: draft.is_pinned.filter(|&v| v),
            is_muted: None,
            category,
            labels: Vec::new(),
            after_date: draft.after_date,
            after_ts: None,
            before_date: draft.before_date,
            before_ts: None,
            account: draft.account,
            text_terms: draft.text_terms,
        };
        parsed.normalize();
        merge_cross_language_terms(&mut parsed.text_terms, draft.cross_language_terms);

        if parsed.is_empty() {
            parsed.text_terms.push(trimmed_query.to_owned());
        }

        let structured_query = parsed.to_query_string();
        let explanation = {
            let trimmed = draft.explanation.as_deref().unwrap_or("").trim();
            if trimmed.is_empty() {
                structured_query.clone()
            } else {
                trimmed.to_owned()
            }
        };

        Ok(AiParseSearchResult {
            structured_query,
            parsed,
            explanation,
        })
    }
}
