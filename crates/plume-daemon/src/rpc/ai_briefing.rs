use super::ai_briefing_rag::{
    collect_pinned_cited_ids, expand_cross_language_rag_query, is_follow_up_like_question,
    merge_pinned_rag_candidates,
};
use super::{map_store_err, parse_params};
use crate::DaemonState;
use plume_ai::AiClient;
use plume_core::{
    AiAskInboxResult, AiBackend, AiConfig, AiDailyBriefingResult, AiScenario, BriefingItem,
    BriefingSection, BriefingSectionKind, BriefingUrgency, RagEmailCandidate, extract_rag_keywords,
    is_generic_rag_intent_token, sanitize_ask_citations, sanitize_briefing_result,
};
use plume_protocol::{
    AiAskHistoryTurn, AiAskInboxParams, AiDailyBriefingParams, ERR_INTERNAL, ERR_INVALID_PARAMS,
    RpcResponse,
};
use serde::Serialize;
use serde_json::Value;
use std::collections::HashSet;
use std::sync::Arc;

#[derive(Debug, Clone, Serialize)]
struct AiAskInboxRpcResponse {
    #[serde(flatten)]
    base: AiAskInboxResult,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    suggested_follow_ups: Vec<String>,
}

const AI_NOT_CONFIGURED_MSG: &str = "AI_NOT_CONFIGURED: AI Assistant is disabled. Enable and configure an AI provider in Settings -> AI.";

fn build_briefing_cache_key(
    effective_ai: &AiConfig,
    temp_override: Option<f32>,
    locale: Option<&str>,
    window_hours: u32,
    candidates: &[RagEmailCandidate],
) -> String {
    let temp_tag = temp_override
        .map(|t| format!("t{:.2}", t))
        .unwrap_or_else(|| "td".to_owned());
    let backend_fp = match effective_ai.backend {
        AiBackend::Api => format!(
            "api:{:?}:{:?}:{}:{}:{}",
            effective_ai.api_protocol,
            effective_ai.reasoning_effort,
            temp_tag,
            effective_ai.base_url.trim(),
            effective_ai.model.trim()
        ),
        AiBackend::Cli => format!(
            "cli:{:?}:{:?}:{:?}:{}:{}:{}",
            effective_ai.cli_preset,
            effective_ai.cli_protocol,
            effective_ai.reasoning_effort,
            temp_tag,
            effective_ai.cli_model.trim(),
            effective_ai.cli_command.trim()
        ),
    };
    let mut tuples: Vec<String> = candidates
        .iter()
        .map(|c| {
            format!(
                "{}|{}|{}|{}|{}|{}|{:?}|{:?}",
                c.message_id.as_str(),
                c.date_ts,
                c.is_read as u8,
                c.is_starred as u8,
                c.needs_reply as u8,
                c.category.as_str(),
                c.snooze_until_ts,
                c.follow_up_at_ts
            )
        })
        .collect();
    tuples.sort();
    // FNV-1a 64-bit deterministic hash over sorted candidate tuples
    let mut hash: u64 = 0xcbf29ce484222325;
    for entry in &tuples {
        for b in entry.as_bytes() {
            hash ^= *b as u64;
            hash = hash.wrapping_mul(0x100000001b3);
        }
        hash ^= b'\n' as u64;
        hash = hash.wrapping_mul(0x100000001b3);
    }
    let lang = locale
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("auto");
    format!("ai.daily_briefing:{lang}:{window_hours}:{backend_fp}:{hash:016x}")
}

fn is_bill_or_delivery_candidate(c: &RagEmailCandidate) -> bool {
    let haystack = format!(
        "{} {} {} {}",
        c.sender_name,
        c.sender_addr,
        c.subject,
        c.attachment_names.join(" ")
    )
    .to_ascii_lowercase();
    const KEYWORDS: &[&str] = &[
        "invoice", "receipt", "billing", "quote", "payment", "stripe", "cloudops", "shipping",
        "delivery", "shipment", "order", "账单", "发票", "收据", "报价", "快递", "物流",
    ];
    KEYWORDS.iter().any(|kw| haystack.contains(kw))
}

fn demo_briefing_item(
    c: &RagEmailCandidate,
    summary: String,
    urgency: BriefingUrgency,
) -> BriefingItem {
    BriefingItem {
        message_id: c.message_id.clone(),
        sender_name: c.sender_name.clone(),
        subject: c.subject.clone(),
        summary,
        urgency,
        date_ts: c.date_ts,
        is_read: c.is_read,
        is_starred: c.is_starred,
        is_snoozed: c.snooze_until_ts.is_some(),
        is_archived: false,
    }
}

fn build_demo_daily_briefing(
    candidates: &[RagEmailCandidate],
    window_hours: u32,
    now_ts: i64,
    locale: Option<&str>,
) -> AiDailyBriefingResult {
    let is_zh = locale
        .map(str::trim)
        .is_some_and(|l| l.to_ascii_lowercase().starts_with("zh"));

    if candidates.is_empty() {
        let headline = if is_zh {
            format!("过去 {window_hours} 小时内收件箱非常安静，暂无待处理重点邮件。")
        } else {
            format!("Your inbox has been quiet over the last {window_hours} hours.")
        };
        return AiDailyBriefingResult {
            headline,
            generated_at_ts: now_ts,
            window_hours,
            analyzed_count: 0,
            sections: Vec::new(),
        };
    }

    let (mut urgent_items, mut bill_items, mut followup_items, mut highlight_items) =
        (Vec::new(), Vec::new(), Vec::new(), Vec::new());

    for c in candidates {
        let short_snippet: String = c.snippet.trim().chars().take(120).collect();
        if c.needs_reply {
            let summary = if !c.attachment_names.is_empty() {
                if is_zh {
                    format!(
                        "{} 发来需回复邮件（含附件 {}）：{}",
                        c.sender_name,
                        c.attachment_names.join("、"),
                        short_snippet
                    )
                } else {
                    format!(
                        "{} is waiting for your reply (attachments: {}): {}",
                        c.sender_name,
                        c.attachment_names.join(", "),
                        short_snippet
                    )
                }
            } else if is_zh {
                format!("{} 正在等待回复：{}", c.sender_name, short_snippet)
            } else {
                format!(
                    "{} is waiting for a reply: {}",
                    c.sender_name, short_snippet
                )
            };
            urgent_items.push(demo_briefing_item(c, summary, BriefingUrgency::High));
        } else if c.follow_up_at_ts.is_some() || c.snooze_until_ts.is_some() {
            let summary = match (c.snooze_until_ts.is_some(), is_zh) {
                (true, true) => format!("已延后提醒的邮件（{}）：{}", c.sender_name, short_snippet),
                (true, false) => format!("Snoozed reminder from {}: {}", c.sender_name, short_snippet),
                (false, true) => format!("已设跟进提醒：{}", short_snippet),
                (false, false) => format!("Scheduled follow-up reminder: {}", short_snippet),
            };
            followup_items.push(demo_briefing_item(c, summary, BriefingUrgency::Normal));
        } else if is_bill_or_delivery_candidate(c) {
            let summary = if !c.attachment_names.is_empty() {
                if is_zh {
                    format!(
                        "{} 账单/收据（附件：{}）：{}",
                        c.sender_name,
                        c.attachment_names.join("、"),
                        short_snippet
                    )
                } else {
                    format!(
                        "{} billing notice (attachments: {}): {}",
                        c.sender_name,
                        c.attachment_names.join(", "),
                        short_snippet
                    )
                }
            } else if is_zh {
                format!("{} 账单动态：{}", c.sender_name, short_snippet)
            } else {
                format!("{} billing update: {}", c.sender_name, short_snippet)
            };
            bill_items.push(demo_briefing_item(c, summary, BriefingUrgency::Normal));
        } else if (!c.is_read || c.is_starred)
            && highlight_items.len() < 4
            && !c.subject.to_ascii_lowercase().contains("verify")
            && !c.subject.contains("验证码")
        {
            let urgency = if c.subject.to_ascii_lowercase().contains("failed") {
                BriefingUrgency::High
            } else {
                BriefingUrgency::Low
            };
            highlight_items.push(demo_briefing_item(c, short_snippet, urgency));
        }
    }

    let mut sections = Vec::new();
    for (kind, zh, en, items) in [
        (BriefingSectionKind::UrgentReplies, "待优先回复", "Urgent Replies", urgent_items),
        (BriefingSectionKind::BillsAndDeliveries, "账单与物流", "Bills & Deliveries", bill_items),
        (BriefingSectionKind::FollowUps, "跟进与稍后处理", "Follow-Ups & Snoozed", followup_items),
        (BriefingSectionKind::Highlights, "重要动态", "Highlights", highlight_items),
    ] {
        if !items.is_empty() {
            sections.push(BriefingSection {
                kind,
                title: if is_zh { zh } else { en }.to_owned(),
                items,
            });
        }
    }

    let urgent_n = sections
        .iter()
        .find(|s| s.kind == BriefingSectionKind::UrgentReplies)
        .map(|s| s.items.len())
        .unwrap_or(0);
    let bills_n = sections
        .iter()
        .find(|s| s.kind == BriefingSectionKind::BillsAndDeliveries)
        .map(|s| s.items.len())
        .unwrap_or(0);
    let follow_n = sections
        .iter()
        .find(|s| s.kind == BriefingSectionKind::FollowUps)
        .map(|s| s.items.len())
        .unwrap_or(0);

    let headline = if is_zh {
        format!(
            "过去 {window_hours} 小时共分析 {} 封邮件：{urgent_n} 封待回复、{bills_n} 封账单/收据、{follow_n} 项跟进提醒。",
            candidates.len()
        )
    } else {
        format!(
            "Analyzed {} emails from the last {window_hours}h: {urgent_n} urgent replies, {bills_n} bills/receipts, and {follow_n} follow-ups.",
            candidates.len()
        )
    };

    let raw = AiDailyBriefingResult {
        headline,
        generated_at_ts: now_ts,
        window_hours,
        analyzed_count: candidates.len(),
        sections,
    };
    sanitize_briefing_result(raw, candidates)
}

pub(super) async fn handle_ai_daily_briefing(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiDailyBriefingParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let window_hours = p.window_hours.unwrap_or(48).clamp(1, 720);
    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    let settings = state.store.get_settings().await.unwrap_or_default();
    let (effective_ai, temp_override) = settings.ai.resolved_for_scenario(AiScenario::Analysis);
    let output_lang = effective_ai.resolved_output_language(p.locale.as_deref());

    if !settings.ai.is_configured() && !state.config.demo_mode {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, AI_NOT_CONFIGURED_MSG);
    }

    let candidates = match state
        .store
        .collect_briefing_candidates(window_hours, now, 24)
        .await
    {
        Ok(c) => c,
        Err(e) => return map_store_err(id, e),
    };

    if settings.ai.is_configured() {
        let cache_key = build_briefing_cache_key(
            &effective_ai,
            temp_override,
            output_lang.as_deref(),
            window_hours,
            &candidates,
        );
        if !p.force_refresh
            && let Ok(Some(cached_json)) = state.store.get_ai_cache(cache_key.clone()).await
            && let Ok(cached) = serde_json::from_str::<AiDailyBriefingResult>(&cached_json)
        {
            let hydrated = sanitize_briefing_result(cached, &candidates);
            return RpcResponse::ok(id, serde_json::to_value(hydrated).unwrap_or(Value::Null));
        }

        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::for_scenario(&settings.ai, api_key, AiScenario::Analysis) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };

        return match client
            .generate_daily_briefing(&candidates, window_hours, output_lang.as_deref())
            .await
        {
            Ok(res) => {
                if let Ok(json_str) = serde_json::to_string(&res) {
                    let _ = state
                        .store
                        .set_ai_cache(cache_key, "ai.daily_briefing".to_owned(), json_str)
                        .await;
                }
                RpcResponse::ok(id, serde_json::to_value(res).unwrap_or(Value::Null))
            }
            Err(plume_core::CoreError::InvalidArgument(msg)) => {
                RpcResponse::err(id, ERR_INVALID_PARAMS, msg)
            }
            Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
    }

    let demo_res = build_demo_daily_briefing(
        &candidates,
        window_hours,
        now,
        output_lang.as_deref().or(p.locale.as_deref()),
    );
    RpcResponse::ok(id, serde_json::to_value(demo_res).unwrap_or(Value::Null))
}

fn build_demo_suggested_follow_ups(
    question: &str,
    history: &[AiAskHistoryTurn],
    focused: &[&RagEmailCandidate],
    is_zh: bool,
) -> Vec<String> {
    let first_sender = focused
        .first()
        .map(|c| c.sender_name.trim())
        .filter(|s| !s.is_empty());
    let has_attachments = focused.iter().any(|c| !c.attachment_names.is_empty());
    let has_billing = focused.iter().any(|c| is_bill_or_delivery_candidate(c));

    let mut pool = Vec::with_capacity(5);
    if is_zh {
        if has_billing {
            pool.push("把上面提到的费用和到期时间汇总成清单".to_owned());
        }
        if has_attachments {
            pool.push("列出这些邮件里的所有附件名称和核心要点".to_owned());
        }
        pool.push(first_sender.map_or_else(
            || "据此帮我起草一封礼貌的英文跟进邮件".to_owned(),
            |s| format!("据此帮我起草一封发给 {s} 的跟进邮件"),
        ));
        pool.push("把这些邮件里的关键条款和截止日期翻译成中文要点".to_owned());
        pool.push("其中哪些事项最紧急，需要我今天优先回复？".to_owned());
    } else {
        if has_billing {
            pool.push("Summarize the amounts and due dates mentioned above".to_owned());
        }
        if has_attachments {
            pool.push("List every attachment mentioned and its key details".to_owned());
        }
        pool.push(first_sender.map_or_else(
            || "Draft a concise follow-up email based on these threads".to_owned(),
            |s| format!("Draft a concise follow-up email to {s}"),
        ));
        pool.push("Highlight key clauses and deadlines from these emails".to_owned());
        pool.push("Which of these items is most urgent for today?".to_owned());
    }

    let asked: HashSet<String> = history
        .iter()
        .map(|t| t.question.trim().to_ascii_lowercase())
        .chain(std::iter::once(question.trim().to_ascii_lowercase()))
        .collect();
    pool.retain(|q| !asked.contains(&q.to_ascii_lowercase()));
    pool.truncate(3);
    pool
}

fn build_demo_ask_inbox_conversational(
    question: &str,
    history: &[AiAskHistoryTurn],
    candidates: &[RagEmailCandidate],
    locale: Option<&str>,
) -> (AiAskInboxResult, Vec<String>) {
    let is_zh = match locale.map(str::trim).filter(|s| !s.is_empty()) {
        Some(l) => l.to_ascii_lowercase().starts_with("zh"),
        None => question
            .chars()
            .any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
    };

    if candidates.is_empty() {
        let answer = if is_zh {
            "在本地收件箱中未找到与该问题匹配的邮件，请尝试换一个关键词或发件人名称。".to_owned()
        } else {
            "No matching emails were found in the local mailbox. Try a different sender name, subject keyword, or attachment filename."
                .to_owned()
        };
        return (
            AiAskInboxResult {
                answer,
                citations: Vec::new(),
                retrieved_count: 0,
            },
            Vec::new(),
        );
    }

    let entity_keywords: Vec<String> = extract_rag_keywords(question)
        .into_iter()
        .filter(|kw| !is_generic_rag_intent_token(kw))
        .map(|kw| kw.to_ascii_lowercase())
        .collect();

    let prior_cited: HashSet<&str> = history
        .last()
        .map(|t| t.cited_message_ids.iter().map(String::as_str).collect())
        .unwrap_or_default();

    let focused: Vec<&RagEmailCandidate> =
        if !prior_cited.is_empty() && is_follow_up_like_question(question, entity_keywords.len()) {
            let from_prior: Vec<&RagEmailCandidate> = candidates
                .iter()
                .filter(|c| prior_cited.contains(c.message_id.as_str()))
                .take(4)
                .collect();
            if !from_prior.is_empty() {
                from_prior
            } else {
                candidates.iter().take(4).collect()
            }
        } else if !entity_keywords.is_empty() {
            let entity_hits: Vec<&RagEmailCandidate> = candidates
                .iter()
                .filter(|c| {
                    let haystack = format!(
                        "{} {} {} {} {} {}",
                        c.sender_name,
                        c.sender_addr,
                        c.subject,
                        c.snippet,
                        c.excerpt,
                        c.attachment_names.join(" ")
                    )
                    .to_ascii_lowercase();
                    entity_keywords.iter().any(|kw| haystack.contains(kw))
                })
                .collect();
            if !entity_hits.is_empty() {
                entity_hits.into_iter().take(4).collect()
            } else {
                candidates.iter().take(4).collect()
            }
        } else {
            candidates.iter().take(4).collect()
        };

    let q_lower = question.to_ascii_lowercase();
    let is_follow_up = !history.is_empty();
    let is_draft_follow_up = question.contains("起草")
        || question.contains("草稿")
        || q_lower.contains("draft")
        || q_lower.contains("follow-up")
        || q_lower.contains("follow up");
    let is_translate_follow_up =
        question.contains("翻译") || question.contains("翻成") || q_lower.contains("translate");

    let mut lines = Vec::with_capacity(focused.len() + 2);
    let intro = match (is_zh, is_follow_up, is_draft_follow_up, is_translate_follow_up) {
        (true, true, true, _) => format!(
            "结合上一轮讨论与 {} 封关联邮件，建议的跟进要点如下（可直接点击下方「转为跟进草稿」打开撰写窗口）：",
            focused.len()
        ),
        (true, true, false, true) => format!(
            "结合上一轮上下文，已定位到 {} 封关联邮件的关键中文要点（下方引用卡片支持一键切换双语译文）：",
            focused.len()
        ),
        (true, true, false, false) => format!(
            "承接上一轮对话，基于 {} 封关联邮件为你补充整理如下：",
            focused.len()
        ),
        (true, false, _, _) => format!(
            "根据本地检索到的 {} 封相关邮件，为你整理结果如下：",
            focused.len()
        ),
        (false, true, true, _) => format!(
            "Continuing from our previous turn across {} linked emails, here are the recommended follow-up points (click \"Turn into Draft\" below to compose):",
            focused.len()
        ),
        (false, true, false, true) => format!(
            "Continuing from the prior turn, here are the key points across {} linked emails (use the bilingual toggle on each citation card below for side-by-side translation):",
            focused.len()
        ),
        (false, true, false, false) => format!(
            "Following up on the previous turn across {} matching emails:",
            focused.len()
        ),
        (false, false, _, _) => format!(
            "Based on {} matching emails retrieved locally:",
            focused.len()
        ),
    };
    lines.push(intro);
    for c in &focused {
        let short_snippet: String = c.snippet.trim().chars().take(120).collect();
        let line = if is_zh {
            if !c.attachment_names.is_empty() {
                format!(
                    "• {}（《{}》）包含附件：{}。摘要：{}",
                    c.sender_name, c.subject, c.attachment_names.join("、"), short_snippet
                )
            } else {
                format!("• {}（《{}》）：{}", c.sender_name, c.subject, short_snippet)
            }
        } else if !c.attachment_names.is_empty() {
            format!(
                "• {} — \"{}\" (attachments: {}): {}",
                c.sender_name, c.subject, c.attachment_names.join(", "), short_snippet
            )
        } else {
            format!("• {} — \"{}\": {}", c.sender_name, c.subject, short_snippet)
        };
        lines.push(line);
    }

    let cited_ids: Vec<String> = focused.iter().map(|c| c.message_id.0.clone()).collect();
    let citations = sanitize_ask_citations(&cited_ids, candidates);
    let follow_ups = build_demo_suggested_follow_ups(question, history, &focused, is_zh);

    (
        AiAskInboxResult {
            answer: lines.join("\n"),
            citations,
            retrieved_count: candidates.len(),
        },
        follow_ups,
    )
}

pub(super) async fn handle_ai_ask_inbox(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiAskInboxParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let question = p.question.trim();
    if question.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "question must not be empty");
    }

    let settings = state.store.get_settings().await.unwrap_or_default();
    let (effective_ai, _) = settings.ai.resolved_for_scenario(AiScenario::Analysis);
    let output_lang = effective_ai.resolved_output_language(p.locale.as_deref());

    if !settings.ai.is_configured() && !state.config.demo_mode {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, AI_NOT_CONFIGURED_MSG);
    }

    let since_ts = p.window_hours.map(|hours| {
        let clamped = i64::from(hours.clamp(1, 8760));
        time::OffsetDateTime::now_utc()
            .unix_timestamp()
            .saturating_sub(clamped * 3600)
    });
    let sender = p
        .sender
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let filter = plume_store::RagRetrievalFilter {
        account_id: p.account_id,
        since_ts,
        sender,
        vip_only: p.vip_only.unwrap_or(false),
        has_attachment: p.has_attachment.unwrap_or(false),
    };

    let pinned_ids = collect_pinned_cited_ids(&p.conversation_history, 6);
    let pinned_candidates = if pinned_ids.is_empty() {
        Vec::new()
    } else {
        state
            .store
            .fetch_rag_candidates_by_ids(pinned_ids, filter.clone())
            .await
            .unwrap_or_default()
    };

    let expanded_query = expand_cross_language_rag_query(question, &p.conversation_history);
    let retrieved_candidates = match state
        .store
        .retrieve_inbox_rag_context_filtered(expanded_query, filter, 10)
        .await
    {
        Ok(c) => c,
        Err(e) => return map_store_err(id, e),
    };

    let current_entity_count = extract_rag_keywords(question)
        .iter()
        .filter(|kw| !is_generic_rag_intent_token(kw))
        .count();
    let prioritize_pinned = is_follow_up_like_question(question, current_entity_count);
    let candidates = merge_pinned_rag_candidates(
        pinned_candidates,
        retrieved_candidates,
        prioritize_pinned,
        12,
    );

    if settings.ai.is_configured() {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::for_scenario(&settings.ai, api_key, AiScenario::Analysis) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
        let history_tuples: Vec<(String, String, Vec<String>)> = p
            .conversation_history
            .iter()
            .map(|t| {
                (
                    t.question.clone(),
                    t.answer.clone(),
                    t.cited_message_ids.clone(),
                )
            })
            .collect();
        return match client
            .ask_inbox_conversational(
                question,
                &history_tuples,
                &candidates,
                output_lang.as_deref(),
            )
            .await
        {
            Ok((base, suggested_follow_ups)) => {
                let payload = AiAskInboxRpcResponse {
                    base,
                    suggested_follow_ups,
                };
                RpcResponse::ok(id, serde_json::to_value(payload).unwrap_or(Value::Null))
            }
            Err(plume_core::CoreError::InvalidArgument(msg)) => {
                RpcResponse::err(id, ERR_INVALID_PARAMS, msg)
            }
            Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
    }

    let (base, suggested_follow_ups) = build_demo_ask_inbox_conversational(
        question,
        &p.conversation_history,
        &candidates,
        output_lang.as_deref().or(p.locale.as_deref()),
    );
    let payload = AiAskInboxRpcResponse {
        base,
        suggested_follow_ups,
    };
    RpcResponse::ok(id, serde_json::to_value(payload).unwrap_or(Value::Null))
}
