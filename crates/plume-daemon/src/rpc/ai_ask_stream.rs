#![forbid(unsafe_code)]

use std::collections::HashSet;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

use plume_ai::AiClient;
use plume_core::{
    AiAskInboxResult, AiScenario, MessageId, RagEmailCandidate, extract_rag_keywords,
    is_generic_rag_intent_token, sanitize_ask_citations,
};
use plume_protocol::{
    AiAskHistoryTurn, AiAskInboxStreamParams, AiAskInboxStreamResult, DaemonEvent, ERR_INTERNAL,
    ERR_INVALID_PARAMS, RpcResponse,
};
use serde_json::{Value, json};

use super::ai_briefing_rag::{
    collect_pinned_cited_ids, expand_cross_language_rag_query, is_follow_up_like_question,
    merge_pinned_rag_candidates,
};
use super::ai_stream::{chunk_text_for_demo, resolve_stream_id};
use super::{DEMO_AI_STREAM_CHUNK_DELAY_MS, map_store_err, parse_params};
use crate::{ActiveAiStream, DaemonState};

const AI_NOT_CONFIGURED_MSG: &str = "AI_NOT_CONFIGURED: AI Assistant is disabled. Enable and configure an AI provider in Settings -> AI.";
const ASK_STREAM_MESSAGE_MARKER: &str = "ask_inbox:stream";

pub(super) async fn handle_ai_ask_inbox_stream(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiAskInboxStreamParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let question = p.question.trim().to_owned();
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

    let expanded_query = expand_cross_language_rag_query(&question, &p.conversation_history);
    let retrieved_candidates = match state
        .store
        .retrieve_inbox_rag_context_filtered(expanded_query, filter, 10)
        .await
    {
        Ok(c) => c,
        Err(e) => return map_store_err(id, e),
    };

    let current_entity_count = extract_rag_keywords(&question)
        .iter()
        .filter(|kw| !is_generic_rag_intent_token(kw))
        .count();
    let prioritize_pinned = is_follow_up_like_question(&question, current_entity_count);
    let candidates = merge_pinned_rag_candidates(
        pinned_candidates,
        retrieved_candidates,
        prioritize_pinned,
        12,
    );

    let stream_id = resolve_stream_id(p.stream_id);
    let retrieved_count = candidates.len();
    let msg_marker = MessageId(ASK_STREAM_MESSAGE_MARKER.to_owned());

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

        let st_bg = Arc::clone(state);
        let sid_bg = stream_id.clone();
        let mid_bg = msg_marker.clone();
        let run_id = crate::next_ai_stream_run_id();
        let canceled = Arc::new(AtomicBool::new(false));
        let canceled_bg = Arc::clone(&canceled);

        let mut streams = state.active_ai_streams.lock().await;
        if let Some(prev) = streams.remove(&stream_id) {
            prev.canceled.store(true, Ordering::Relaxed);
            prev.abort_handle.abort();
        }

        let handle = tokio::spawn(async move {
            let tx_answer = st_bg.events_tx.clone();
            let sid_answer = sid_bg.clone();
            let mid_answer = mid_bg.clone();
            let cancel_answer = Arc::clone(&canceled_bg);

            let tx_reasoning = st_bg.events_tx.clone();
            let sid_reasoning = sid_bg.clone();
            let mid_reasoning = mid_bg.clone();
            let cancel_reasoning = Arc::clone(&canceled_bg);

            let res = client
                .ask_inbox_conversational_stream(
                    &question,
                    &history_tuples,
                    &candidates,
                    output_lang.as_deref(),
                    move |delta| {
                        if cancel_answer.load(Ordering::Relaxed) || delta.is_empty() {
                            return;
                        }
                        let _ = tx_answer.send(DaemonEvent::AiStreamDelta {
                            stream_id: sid_answer.clone(),
                            message_id: mid_answer.clone(),
                            kind: "ask_inbox".to_owned(),
                            delta,
                        });
                    },
                    move |delta| {
                        if cancel_reasoning.load(Ordering::Relaxed) || delta.is_empty() {
                            return;
                        }
                        let _ = tx_reasoning.send(DaemonEvent::AiStreamDelta {
                            stream_id: sid_reasoning.clone(),
                            message_id: mid_reasoning.clone(),
                            kind: "ask_inbox_reasoning".to_owned(),
                            delta,
                        });
                    },
                )
                .await;

            if canceled_bg.load(Ordering::Relaxed) {
                return;
            }
            let still_active = {
                let mut guard = st_bg.active_ai_streams.lock().await;
                if guard
                    .get(&sid_bg)
                    .is_some_and(|entry| entry.run_id == run_id)
                {
                    guard.remove(&sid_bg);
                    true
                } else {
                    false
                }
            };
            if !still_active || canceled_bg.load(Ordering::Relaxed) {
                return;
            }

            match res {
                Ok((base, suggested_follow_ups, reasoning_summary)) => {
                    let payload = json!({
                        "answer": base.answer,
                        "citations": base.citations,
                        "retrieved_count": base.retrieved_count,
                        "suggested_follow_ups": suggested_follow_ups,
                        "reasoning_summary": reasoning_summary,
                    });
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "ask_inbox".to_owned(),
                        result: payload,
                    });
                }
                Err(err) => {
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamError {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "ask_inbox".to_owned(),
                        error: err.to_string(),
                        canceled: false,
                    });
                }
            }
        });

        streams.insert(
            stream_id.clone(),
            ActiveAiStream {
                run_id,
                message_id: msg_marker,
                kind: "ask_inbox".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return RpcResponse::ok(
            id,
            serde_json::to_value(AiAskInboxStreamResult {
                stream_id,
                retrieved_count,
            })
            .unwrap_or(Value::Null),
        );
    }

    // Demo mode: stream realistic bilingual reasoning trace followed by grounded answer + citations.
    let effective_locale = output_lang.as_deref().or(p.locale.as_deref());
    let (demo_base, demo_follow_ups, demo_reasoning) = build_demo_ask_stream_bundle(
        &question,
        &p.conversation_history,
        &candidates,
        effective_locale,
    );
    let reasoning_chunks = chunk_text_for_demo(&demo_reasoning, 14);
    let answer_chunks = chunk_text_for_demo(&demo_base.answer, 12);

    let st_bg = Arc::clone(state);
    let sid_bg = stream_id.clone();
    let mid_bg = msg_marker.clone();
    let run_id = crate::next_ai_stream_run_id();
    let canceled = Arc::new(AtomicBool::new(false));
    let canceled_bg = Arc::clone(&canceled);

    let mut streams = state.active_ai_streams.lock().await;
    if let Some(prev) = streams.remove(&stream_id) {
        prev.canceled.store(true, Ordering::Relaxed);
        prev.abort_handle.abort();
    }

    let handle = tokio::spawn(async move {
        for delta in reasoning_chunks {
            if canceled_bg.load(Ordering::Relaxed) {
                return;
            }
            let _ = st_bg.events_tx.send(DaemonEvent::AiStreamDelta {
                stream_id: sid_bg.clone(),
                message_id: mid_bg.clone(),
                kind: "ask_inbox_reasoning".to_owned(),
                delta,
            });
            tokio::time::sleep(std::time::Duration::from_millis(
                DEMO_AI_STREAM_CHUNK_DELAY_MS,
            ))
            .await;
        }

        for delta in answer_chunks {
            if canceled_bg.load(Ordering::Relaxed) {
                return;
            }
            let _ = st_bg.events_tx.send(DaemonEvent::AiStreamDelta {
                stream_id: sid_bg.clone(),
                message_id: mid_bg.clone(),
                kind: "ask_inbox".to_owned(),
                delta,
            });
            tokio::time::sleep(std::time::Duration::from_millis(
                DEMO_AI_STREAM_CHUNK_DELAY_MS,
            ))
            .await;
        }

        if canceled_bg.load(Ordering::Relaxed) {
            return;
        }
        let still_active = {
            let mut guard = st_bg.active_ai_streams.lock().await;
            if guard
                .get(&sid_bg)
                .is_some_and(|entry| entry.run_id == run_id)
            {
                guard.remove(&sid_bg);
                true
            } else {
                false
            }
        };
        if !still_active || canceled_bg.load(Ordering::Relaxed) {
            return;
        }

        let payload = json!({
            "answer": demo_base.answer,
            "citations": demo_base.citations,
            "retrieved_count": demo_base.retrieved_count,
            "suggested_follow_ups": demo_follow_ups,
            "reasoning_summary": demo_reasoning,
        });
        let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
            stream_id: sid_bg,
            message_id: mid_bg,
            kind: "ask_inbox".to_owned(),
            result: payload,
        });
    });

    streams.insert(
        stream_id.clone(),
        ActiveAiStream {
            run_id,
            message_id: msg_marker,
            kind: "ask_inbox".to_owned(),
            canceled,
            abort_handle: handle.abort_handle(),
        },
    );
    drop(streams);

    RpcResponse::ok(
        id,
        serde_json::to_value(AiAskInboxStreamResult {
            stream_id,
            retrieved_count,
        })
        .unwrap_or(Value::Null),
    )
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

fn build_demo_ask_stream_bundle(
    question: &str,
    history: &[AiAskHistoryTurn],
    candidates: &[RagEmailCandidate],
    locale: Option<&str>,
) -> (AiAskInboxResult, Vec<String>, String) {
    let is_zh = match locale.map(str::trim).filter(|s| !s.is_empty()) {
        Some(l) => l.to_ascii_lowercase().starts_with("zh"),
        None => question
            .chars()
            .any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
    };

    if candidates.is_empty() {
        let reasoning = if is_zh {
            format!(
                "1. 解析提问「{}」并执行本地 FTS5 与双语同义词检索。\n2. 在当前筛选范围内未命中相关邮件，准备返回空结果提示与改写建议。",
                question.trim()
            )
        } else {
            format!(
                "1. Parsed query \"{}\" and expanded cross-language mailbox keywords.\n2. Local FTS5 index returned 0 matching emails in the active scope; preparing guidance to broaden filters.",
                question.trim()
            )
        };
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
            reasoning,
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

    let sample_subjects: String = focused
        .iter()
        .take(3)
        .map(|c| {
            if is_zh {
                format!("{}《{}》", c.sender_name, c.subject)
            } else {
                format!("{} — \"{}\"", c.sender_name, c.subject)
            }
        })
        .collect::<Vec<_>>()
        .join(if is_zh { "、" } else { "; " });

    let attachment_count = focused.iter().filter(|c| !c.attachment_names.is_empty()).count();
    let reasoning = if is_zh {
        let mut steps = vec![
            format!(
                "1. 检索本地邮箱索引与跨语言同义词：共召回 {} 封候选邮件，聚焦 {} 封高相关邮件。",
                candidates.len(),
                focused.len()
            ),
            format!("2. 逐封核对发件人与主题：{}。", sample_subjects),
        ];
        if attachment_count > 0 {
            steps.push(format!(
                "3. 交叉核验其中 {} 封含附件邮件的金额、日期与核心要点，生成带可点击引用的精炼回答。",
                attachment_count
            ));
        } else {
            steps.push(
                "3. 交叉核验时间线、待回复状态与多轮上下文，整理要点与推荐追问。".to_owned(),
            );
        }
        steps.join("\n")
    } else {
        let mut steps = vec![
            format!(
                "1. Searched local FTS5 index with cross-language expansion: retrieved {} candidates and focused on the top {} matches.",
                candidates.len(),
                focused.len()
            ),
            format!("2. Inspecting key threads & senders: {}.", sample_subjects),
        ];
        if attachment_count > 0 {
            steps.push(format!(
                "3. Cross-checking dates, amounts, and attachment details across {} thread(s) with files before grounding citations.",
                attachment_count
            ));
        } else {
            steps.push(
                "3. Cross-checking dates, senders, and prior turn context to synthesize grounded takeaways and follow-ups."
                    .to_owned(),
            );
        }
        steps.join("\n")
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
                    c.sender_name,
                    c.subject,
                    c.attachment_names.join("、"),
                    short_snippet
                )
            } else {
                format!("• {}（《{}》）：{}", c.sender_name, c.subject, short_snippet)
            }
        } else if !c.attachment_names.is_empty() {
            format!(
                "• {} — \"{}\" (attachments: {}): {}",
                c.sender_name,
                c.subject,
                c.attachment_names.join(", "),
                short_snippet
            )
        } else {
            format!("• {} — \"{}\": {}", c.sender_name, c.subject, short_snippet)
        };
        lines.push(line);
    }

    let cited_ids: Vec<String> = focused.iter().map(|c| c.message_id.0.clone()).collect();
    let citations = sanitize_ask_citations(&cited_ids, candidates);
    let follow_ups = build_demo_follow_ups(question, history, &focused, is_zh);

    (
        AiAskInboxResult {
            answer: lines.join("\n"),
            citations,
            retrieved_count: candidates.len(),
        },
        follow_ups,
        reasoning,
    )
}

fn build_demo_follow_ups(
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
