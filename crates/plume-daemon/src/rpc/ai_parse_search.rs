use super::ai_stream::is_cjk_output;
use super::parse_params;
use super::rules::extract_ascii_email_or_domain;
use super::search_query::{
    contains_ascii_word, current_utc_date_string, extract_leftover_keywords,
    extract_recipient_after_to_en, extract_recipient_zh, extract_sender_after_from_en,
    extract_sender_zh, find_ascii_phrase_positions, first_day_of_utc_month, has_local_account_cue,
    is_preceded_by_sender_or_recipient_cue, shift_utc_date_days,
};
use crate::DaemonState;
use plume_ai::AiClient;
use plume_core::{AiParseSearchResult, MailCategory, StructuredSearchQuery, parse_utc_date};
use plume_protocol::{AiParseSearchParams, ERR_INTERNAL, ERR_INVALID_PARAMS, RpcResponse};
use serde_json::Value;
use std::sync::Arc;

fn demo_parse_search_query(
    query: &str,
    today_date: &str,
    account_hints: &[(String, String, String)],
    locale: Option<&str>,
) -> AiParseSearchResult {
    let trimmed = query.trim();
    let lower = trimmed.to_ascii_lowercase();
    let is_cjk = is_cjk_output(locale, trimmed, "");

    let mut parsed = StructuredSearchQuery::default();
    let mut consumed_entities: Vec<String> = Vec::new();

    // 1. Read / unread state (check unread before read to avoid substring overlap)
    if trimmed.contains("未读") || contains_ascii_word(&lower, "unread") {
        parsed.is_read = Some(false);
    } else if trimmed.contains("已读") || contains_ascii_word(&lower, "read") {
        parsed.is_read = Some(true);
    }

    // 2. Starred state
    if trimmed.contains("星标")
        || trimmed.contains("标星")
        || trimmed.contains("加星")
        || contains_ascii_word(&lower, "starred")
        || contains_ascii_word(&lower, "flagged")
    {
        parsed.is_starred = Some(true);
    }

    // 3. Attachments
    if trimmed.contains("附件")
        || lower.contains("attachment")
        || contains_ascii_word(&lower, "attached")
    {
        parsed.has_attachment = Some(true);
    }

    // 4. Category
    if trimmed.contains("促销")
        || trimmed.contains("推广")
        || trimmed.contains("广告")
        || lower.contains("promotion")
        || contains_ascii_word(&lower, "promo")
    {
        parsed.category = Some(MailCategory::Promotions);
    } else if trimmed.contains("订阅")
        || trimmed.contains("简报")
        || trimmed.contains("资讯")
        || lower.contains("newsletter")
    {
        parsed.category = Some(MailCategory::Newsletters);
    } else if trimmed.contains("主要")
        || trimmed.contains("聚焦")
        || contains_ascii_word(&lower, "primary")
    {
        parsed.category = Some(MailCategory::Primary);
    } else if trimmed.contains("动态")
        || trimmed.contains("更新")
        || contains_ascii_word(&lower, "updates")
    {
        parsed.category = Some(MailCategory::Updates);
    }

    // 5. Relative UTC dates
    if trimmed.contains("今天") || contains_ascii_word(&lower, "today") {
        parsed.after_date = Some(today_date.to_owned());
        parsed.before_date = Some(today_date.to_owned());
    } else if trimmed.contains("昨天") || contains_ascii_word(&lower, "yesterday") {
        if let Some(d) = shift_utc_date_days(today_date, -1) {
            parsed.after_date = Some(d.clone());
            parsed.before_date = Some(d);
        }
    } else if trimmed.contains("上周")
        || trimmed.contains("最近一周")
        || trimmed.contains("过去一周")
        || trimmed.contains("近7天")
        || trimmed.contains("最近7天")
        || lower.contains("last week")
        || lower.contains("past week")
        || lower.contains("last 7 days")
        || lower.contains("past 7 days")
    {
        parsed.after_date = shift_utc_date_days(today_date, -7);
    } else if trimmed.contains("本月") || lower.contains("this month") {
        parsed.after_date = first_day_of_utc_month(today_date);
    } else if trimmed.contains("上个月")
        || trimmed.contains("近30天")
        || trimmed.contains("最近30天")
        || lower.contains("last month")
        || lower.contains("last 30 days")
        || lower.contains("past 30 days")
    {
        parsed.after_date = shift_utc_date_days(today_date, -30);
    }

    // 6. Account hint matching (prefer longest display_name first; guard against from:/to: and generic words)
    let mut sorted_accounts: Vec<&(String, String, String)> = account_hints.iter().collect();
    sorted_accounts.sort_by_key(|(_, name, _)| std::cmp::Reverse(name.len()));
    let mut matched_account_email: Option<String> = None;
    for (id, name, email) in &sorted_accounts {
        let name_lower = name.to_ascii_lowercase();
        let email_lower = email.to_ascii_lowercase();
        let id_lower = id.to_ascii_lowercase();
        let is_multi_word_name = name_lower.contains(char::is_whitespace);

        if !name_lower.is_empty() {
            let name_matched = find_ascii_phrase_positions(&lower, &name_lower)
                .into_iter()
                .any(|pos| {
                    !is_preceded_by_sender_or_recipient_cue(&lower, pos)
                        && (is_multi_word_name
                            || has_local_account_cue(&lower, pos, name_lower.len()))
                });
            if name_matched {
                parsed.account = Some(name.clone());
                matched_account_email = Some(email_lower);
                consumed_entities.push(name.clone());
                break;
            }
        }
        if !email_lower.is_empty() {
            let email_matched = find_ascii_phrase_positions(&lower, &email_lower)
                .into_iter()
                .any(|pos| !is_preceded_by_sender_or_recipient_cue(&lower, pos));
            if email_matched {
                parsed.account = Some(email.clone());
                matched_account_email = Some(email_lower);
                consumed_entities.push(email.clone());
                break;
            }
        }
        if !id_lower.is_empty() {
            let id_matched = find_ascii_phrase_positions(&lower, &id_lower)
                .into_iter()
                .any(|pos| {
                    !is_preceded_by_sender_or_recipient_cue(&lower, pos)
                        && has_local_account_cue(&lower, pos, id_lower.len())
                });
            if id_matched {
                parsed.account = Some(name.clone());
                matched_account_email = Some(email_lower);
                consumed_entities.push(id.clone());
                break;
            }
        }
    }

    // 7. Recipient hints (`to <email/name>` or `发给 <email/name>`)
    if let Some(recipient) =
        extract_recipient_zh(trimmed).or_else(|| extract_recipient_after_to_en(trimmed, &lower))
        && matched_account_email.as_deref() != Some(recipient.to_ascii_lowercase().as_str())
    {
        consumed_entities.push(recipient.clone());
        parsed.to.push(recipient);
    }

    // 8. Sender hints
    let (email_opt, domain_opt) = extract_ascii_email_or_domain(trimmed);
    let already_recipient =
        |candidate: &str| parsed.to.iter().any(|t| t.eq_ignore_ascii_case(candidate));
    if let Some(email) = email_opt {
        if matched_account_email.as_deref() != Some(email.as_str()) && !already_recipient(&email) {
            consumed_entities.push(email.clone());
            parsed.from.push(email);
        }
    } else if let Some(domain) = domain_opt {
        if !already_recipient(&domain) {
            consumed_entities.push(domain.clone());
            parsed.from.push(domain);
        }
    } else if let Some(sender) = extract_sender_after_from_en(trimmed, &lower) {
        if !already_recipient(&sender) {
            consumed_entities.push(sender.clone());
            parsed.from.push(sender);
        }
    } else if let Some(sender) = extract_sender_zh(trimmed) {
        if !already_recipient(&sender) {
            consumed_entities.push(sender.clone());
            parsed.from.push(sender);
        }
    } else {
        for (needle, canonical) in [
            ("cloud weekly", "Cloud Weekly"),
            ("github", "github"),
            ("stripe", "stripe"),
            ("aliyun", "aliyun"),
            ("阿里云", "aliyun"),
            ("navicat", "navicat"),
            ("apple", "apple"),
            ("figma", "figma"),
            ("linear", "linear"),
            ("vercel", "vercel"),
            ("studio", "studio"),
        ] {
            if lower.contains(needle) || trimmed.contains(needle) {
                consumed_entities.push(needle.to_owned());
                consumed_entities.push(canonical.to_owned());
                parsed.from.push(canonical.to_owned());
                break;
            }
        }
    }

    // 9. Topic keywords (known + meaningful leftover non-stopword keywords)
    for (needle, term) in [
        ("发票", "发票"),
        ("invoice", "invoice"),
        ("账单", "账单"),
        ("receipt", "receipt"),
        ("验证码", "验证码"),
        ("合同", "合同"),
        ("contract", "contract"),
    ] {
        if lower.contains(needle) || trimmed.contains(needle) {
            consumed_entities.push(needle.to_owned());
            parsed.text_terms.push(term.to_owned());
            break;
        }
    }

    for kw in extract_leftover_keywords(trimmed, &consumed_entities, &parsed.text_terms) {
        parsed.text_terms.push(kw);
    }

    parsed.normalize();
    if parsed.is_empty() {
        parsed.text_terms.push(trimmed.to_owned());
    }

    let structured_query = parsed.to_query_string();
    let mut parts: Vec<String> = Vec::new();
    for sender in &parsed.from {
        parts.push(if is_cjk {
            format!("发件人含 {sender}")
        } else {
            format!("from {sender}")
        });
    }
    for recip in &parsed.to {
        parts.push(if is_cjk {
            format!("收件人含 {recip}")
        } else {
            format!("to {recip}")
        });
    }
    if parsed.has_attachment == Some(true) {
        parts.push(
            if is_cjk {
                "含附件"
            } else {
                "with attachments"
            }
            .to_owned(),
        );
    }
    match parsed.is_read {
        Some(false) => parts.push(if is_cjk { "未读" } else { "unread" }.to_owned()),
        Some(true) => parts.push(if is_cjk { "已读" } else { "read" }.to_owned()),
        None => {}
    }
    if parsed.is_starred == Some(true) {
        parts.push(if is_cjk { "已星标" } else { "starred" }.to_owned());
    }
    if let Some(cat) = parsed.category {
        parts.push(if is_cjk {
            match cat {
                MailCategory::Primary => "主要邮件",
                MailCategory::Promotions => "推广促销",
                MailCategory::Newsletters => "订阅通讯",
                MailCategory::Updates => "动态通知",
            }
            .to_owned()
        } else {
            cat.as_str().to_owned()
        });
    }
    if let Some(after) = &parsed.after_date {
        parts.push(if is_cjk {
            format!("{after} 起")
        } else {
            format!("since {after}")
        });
    }
    if let Some(before) = &parsed.before_date {
        parts.push(if is_cjk {
            format!("{before} 前")
        } else {
            format!("until {before}")
        });
    }
    if let Some(acct) = &parsed.account {
        parts.push(if is_cjk {
            format!("账号 {acct}")
        } else {
            format!("account {acct}")
        });
    }
    if !parsed.text_terms.is_empty() {
        let joined = parsed.text_terms.join(" ");
        parts.push(if is_cjk {
            format!("关键词「{joined}」")
        } else {
            format!("matching \"{joined}\"")
        });
    }

    let explanation = if parts.is_empty() {
        if is_cjk {
            format!("已解析搜索条件：{structured_query}")
        } else {
            format!("Translated search: {structured_query}")
        }
    } else if is_cjk {
        format!("已解析：{}", parts.join(" · "))
    } else {
        format!("Filtered by: {}", parts.join(" · "))
    };

    AiParseSearchResult {
        structured_query,
        parsed,
        explanation,
    }
}

pub(super) async fn handle_ai_parse_search(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiParseSearchParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let query = p.query.trim();
    if query.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "query must not be empty");
    }

    let today_date = p
        .today_date
        .as_deref()
        .and_then(parse_utc_date)
        .map(|(canonical, _, _)| canonical)
        .unwrap_or_else(current_utc_date_string);

    let settings = state.store.get_settings().await.unwrap_or_default();
    let output_lang = settings.ai.resolved_output_language(p.locale.as_deref());

    let account_hints: Vec<(String, String, String)> = state
        .store
        .list_account_configs()
        .await
        .unwrap_or_default()
        .into_iter()
        .map(|cfg| (cfg.id.0, cfg.display_name, cfg.email.address))
        .collect();

    let result = if settings.ai.is_configured() {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::new(settings.ai.clone(), api_key) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
        match client
            .parse_search_query(query, &today_date, &account_hints, output_lang.as_deref())
            .await
        {
            Ok(res) => res,
            Err(plume_core::CoreError::InvalidArgument(msg)) => {
                return RpcResponse::err(id, ERR_INVALID_PARAMS, msg);
            }
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        }
    } else if state.config.demo_mode {
        demo_parse_search_query(query, &today_date, &account_hints, output_lang.as_deref())
    } else {
        return RpcResponse::err(
            id,
            ERR_INVALID_PARAMS,
            "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
        );
    };

    RpcResponse::ok(id, serde_json::to_value(result).unwrap_or(Value::Null))
}
