use super::{map_store_err, parse_params};
use crate::DaemonState;
use plume_ai::AiClient;
use plume_core::{
    AiAskInboxResult, AiBackend, AiDailyBriefingResult, BriefingItem, BriefingSection,
    BriefingSectionKind, BriefingUrgency, RagEmailCandidate, extract_rag_keywords,
    is_generic_rag_intent_token, sanitize_ask_citations, sanitize_briefing_result,
};
use plume_protocol::{
    AiAskInboxParams, AiDailyBriefingParams, ERR_INTERNAL, ERR_INVALID_PARAMS, RpcResponse,
};
use serde_json::Value;
use std::sync::Arc;

const AI_NOT_CONFIGURED_MSG: &str = "AI_NOT_CONFIGURED: AI Assistant is disabled. Enable and configure an AI provider in Settings -> AI.";

fn build_briefing_cache_key(
    settings: &plume_core::AppSettings,
    locale: Option<&str>,
    window_hours: u32,
    candidates: &[RagEmailCandidate],
) -> String {
    let backend_fp = match settings.ai.backend {
        AiBackend::Api => format!(
            "api:{:?}:{:?}:{}:{}",
            settings.ai.api_protocol,
            settings.ai.reasoning_effort,
            settings.ai.base_url.trim(),
            settings.ai.model.trim()
        ),
        AiBackend::Cli => format!(
            "cli:{:?}:{:?}:{:?}:{}:{}",
            settings.ai.cli_preset,
            settings.ai.cli_protocol,
            settings.ai.reasoning_effort,
            settings.ai.cli_model.trim(),
            settings.ai.cli_command.trim()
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

    let mut urgent_items = Vec::new();
    let mut bill_items = Vec::new();
    let mut followup_items = Vec::new();
    let mut highlight_items = Vec::new();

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
            urgent_items.push(BriefingItem {
                message_id: c.message_id.clone(),
                sender_name: c.sender_name.clone(),
                subject: c.subject.clone(),
                summary,
                urgency: BriefingUrgency::High,
                date_ts: c.date_ts,
                is_read: c.is_read,
                is_starred: c.is_starred,
                is_snoozed: c.snooze_until_ts.is_some(),
                is_archived: false,
            });
        } else if c.follow_up_at_ts.is_some() || c.snooze_until_ts.is_some() {
            let summary = if c.snooze_until_ts.is_some() {
                if is_zh {
                    format!("已延后提醒的邮件（{}）：{}", c.sender_name, short_snippet)
                } else {
                    format!("Snoozed reminder from {}: {}", c.sender_name, short_snippet)
                }
            } else if is_zh {
                format!("已设跟进提醒：{}", short_snippet)
            } else {
                format!("Scheduled follow-up reminder: {}", short_snippet)
            };
            followup_items.push(BriefingItem {
                message_id: c.message_id.clone(),
                sender_name: c.sender_name.clone(),
                subject: c.subject.clone(),
                summary,
                urgency: BriefingUrgency::Normal,
                date_ts: c.date_ts,
                is_read: c.is_read,
                is_starred: c.is_starred,
                is_snoozed: c.snooze_until_ts.is_some(),
                is_archived: false,
            });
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
            bill_items.push(BriefingItem {
                message_id: c.message_id.clone(),
                sender_name: c.sender_name.clone(),
                subject: c.subject.clone(),
                summary,
                urgency: BriefingUrgency::Normal,
                date_ts: c.date_ts,
                is_read: c.is_read,
                is_starred: c.is_starred,
                is_snoozed: c.snooze_until_ts.is_some(),
                is_archived: false,
            });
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
            highlight_items.push(BriefingItem {
                message_id: c.message_id.clone(),
                sender_name: c.sender_name.clone(),
                subject: c.subject.clone(),
                summary: short_snippet,
                urgency,
                date_ts: c.date_ts,
                is_read: c.is_read,
                is_starred: c.is_starred,
                is_snoozed: c.snooze_until_ts.is_some(),
                is_archived: false,
            });
        }
    }

    let mut sections = Vec::new();
    if !urgent_items.is_empty() {
        sections.push(BriefingSection {
            kind: BriefingSectionKind::UrgentReplies,
            title: if is_zh {
                "待优先回复".to_owned()
            } else {
                "Urgent Replies".to_owned()
            },
            items: urgent_items,
        });
    }
    if !bill_items.is_empty() {
        sections.push(BriefingSection {
            kind: BriefingSectionKind::BillsAndDeliveries,
            title: if is_zh {
                "账单与物流".to_owned()
            } else {
                "Bills & Deliveries".to_owned()
            },
            items: bill_items,
        });
    }
    if !followup_items.is_empty() {
        sections.push(BriefingSection {
            kind: BriefingSectionKind::FollowUps,
            title: if is_zh {
                "跟进与稍后处理".to_owned()
            } else {
                "Follow-Ups & Snoozed".to_owned()
            },
            items: followup_items,
        });
    }
    if !highlight_items.is_empty() {
        sections.push(BriefingSection {
            kind: BriefingSectionKind::Highlights,
            title: if is_zh {
                "重要动态".to_owned()
            } else {
                "Highlights".to_owned()
            },
            items: highlight_items,
        });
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
    let output_lang = settings.ai.resolved_output_language(p.locale.as_deref());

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
        let cache_key =
            build_briefing_cache_key(&settings, output_lang.as_deref(), window_hours, &candidates);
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
        let client = match AiClient::new(settings.ai.clone(), api_key) {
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

fn build_demo_ask_inbox(
    question: &str,
    candidates: &[RagEmailCandidate],
    locale: Option<&str>,
) -> AiAskInboxResult {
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
        return AiAskInboxResult {
            answer,
            citations: Vec::new(),
            retrieved_count: 0,
        };
    }

    let entity_keywords: Vec<String> = extract_rag_keywords(question)
        .into_iter()
        .filter(|kw| !is_generic_rag_intent_token(kw))
        .map(|kw| kw.to_ascii_lowercase())
        .collect();

    let focused: Vec<&RagEmailCandidate> = if !entity_keywords.is_empty() {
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

    let mut lines = Vec::with_capacity(focused.len() + 1);
    if is_zh {
        lines.push(format!(
            "根据本地检索到的 {} 封相关邮件，为你整理结果如下：",
            focused.len()
        ));
        for c in &focused {
            let short_snippet: String = c.snippet.trim().chars().take(120).collect();
            if !c.attachment_names.is_empty() {
                lines.push(format!(
                    "• {}（《{}》）包含附件：{}。摘要：{}",
                    c.sender_name,
                    c.subject,
                    c.attachment_names.join("、"),
                    short_snippet
                ));
            } else {
                lines.push(format!(
                    "• {}（《{}》）：{}",
                    c.sender_name, c.subject, short_snippet
                ));
            }
        }
    } else {
        lines.push(format!(
            "Based on {} matching emails retrieved locally:",
            focused.len()
        ));
        for c in &focused {
            let short_snippet: String = c.snippet.trim().chars().take(120).collect();
            if !c.attachment_names.is_empty() {
                lines.push(format!(
                    "• {} — \"{}\" (attachments: {}): {}",
                    c.sender_name,
                    c.subject,
                    c.attachment_names.join(", "),
                    short_snippet
                ));
            } else {
                lines.push(format!(
                    "• {} — \"{}\": {}",
                    c.sender_name, c.subject, short_snippet
                ));
            }
        }
    }

    let cited_ids: Vec<String> = focused.iter().map(|c| c.message_id.0.clone()).collect();
    let citations = sanitize_ask_citations(&cited_ids, candidates);

    AiAskInboxResult {
        answer: lines.join("\n"),
        citations,
        retrieved_count: candidates.len(),
    }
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
    let output_lang = settings.ai.resolved_output_language(p.locale.as_deref());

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

    let candidates = match state
        .store
        .retrieve_inbox_rag_context_filtered(question.to_owned(), filter, 10)
        .await
    {
        Ok(c) => c,
        Err(e) => return map_store_err(id, e),
    };

    if settings.ai.is_configured() {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::new(settings.ai.clone(), api_key) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
        return match client
            .ask_inbox(question, &candidates, output_lang.as_deref())
            .await
        {
            Ok(res) => RpcResponse::ok(id, serde_json::to_value(res).unwrap_or(Value::Null)),
            Err(plume_core::CoreError::InvalidArgument(msg)) => {
                RpcResponse::err(id, ERR_INVALID_PARAMS, msg)
            }
            Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
    }

    let demo_res = build_demo_ask_inbox(
        question,
        &candidates,
        output_lang.as_deref().or(p.locale.as_deref()),
    );
    RpcResponse::ok(id, serde_json::to_value(demo_res).unwrap_or(Value::Null))
}
