use super::{DEMO_AI_STREAM_CHUNK_DELAY_MS, map_store_err, parse_params};
use crate::{ActiveAiStream, DaemonState};
use plume_ai::{AiClient, parse_streaming_summary, reply_subject_for};
use plume_core::{AiBackend, AiScenario, MessageId, SecretValue};
use plume_protocol::{
    AiDraftReplyResult, AiDraftReplyStreamParams, AiDraftReplyStreamResult,
    AiSummarizeStreamParams, AiSummarizeStreamResult, DaemonEvent, ERR_INTERNAL,
    ERR_INVALID_PARAMS, RpcResponse,
};
use serde_json::Value;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

pub(super) async fn resolve_ai_api_key(
    state: &Arc<DaemonState>,
    draft_config: &plume_core::AiConfig,
    draft_plaintext: Option<String>,
) -> Option<SecretValue> {
    if let Some(plain) = draft_plaintext.filter(|s| !s.trim().is_empty()) {
        return Some(SecretValue::new(plain));
    }
    if let Some(vault_id) = draft_config.api_key_vault_id.as_deref()
        && let Ok(secret) = state.vault.get(vault_id)
    {
        return Some(secret);
    }
    if let Ok(saved) = state.store.get_settings().await
        && let Some(vault_id) = saved.ai.api_key_vault_id.as_deref()
        && let Ok(secret) = state.vault.get(vault_id)
    {
        return Some(secret);
    }
    None
}

pub(super) fn build_ai_cache_key_and_lang(
    method: &str,
    scenario: AiScenario,
    message_id: &MessageId,
    settings: &plume_core::AppSettings,
    target_language: Option<&str>,
    output_language: Option<&str>,
) -> (String, Option<String>) {
    let (effective_ai, temp_override) = settings.ai.resolved_for_scenario(scenario);
    let temp_tag = temp_override
        .map(|t| format!("t{:.2}", t))
        .unwrap_or_else(|| "td".to_owned());
    let backend_fingerprint = match effective_ai.backend {
        AiBackend::Api => format!(
            "api:{:?}:{:?}:{}:{}:{}",
            effective_ai.api_protocol,
            effective_ai.reasoning_effort,
            temp_tag,
            effective_ai.base_url.trim(),
            effective_ai.model.trim()
        ),
        AiBackend::Cli => format!(
            "cli:{:?}:{:?}:{:?}:{}:{}",
            effective_ai.cli_preset,
            effective_ai.cli_protocol,
            effective_ai.reasoning_effort,
            effective_ai.cli_model.trim(),
            effective_ai.cli_command.trim()
        ),
    };
    let output_lang = effective_ai.resolved_output_language(output_language);
    let effective_lang = if method == "ai.translate" {
        target_language.unwrap_or(&effective_ai.target_language)
    } else {
        output_lang.as_deref().unwrap_or("auto")
    };
    let cache_key = format!("{method}:{message_id}:{effective_lang}:{backend_fingerprint}");
    (cache_key, output_lang)
}

pub(super) fn resolve_stream_id(requested: Option<String>) -> String {
    requested
        .map(|s| s.trim().to_owned())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| uuid::Uuid::new_v4().to_string())
}

pub(super) fn is_cjk_output(output_lang: Option<&str>, subject: &str, body: &str) -> bool {
    match output_lang {
        Some(lang) if lang.to_ascii_lowercase().starts_with("zh") => true,
        Some(_) => false,
        None => subject
            .chars()
            .chain(body.chars())
            .any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
    }
}

pub(super) fn chunk_text_for_demo(text: &str, chars_per_chunk: usize) -> Vec<String> {
    let mut chunks = Vec::new();
    let mut cur = String::new();
    let mut count = 0usize;
    for ch in text.chars() {
        cur.push(ch);
        count += 1;
        if count >= chars_per_chunk {
            chunks.push(std::mem::take(&mut cur));
            count = 0;
        }
    }
    if !cur.is_empty() {
        chunks.push(cur);
    }
    chunks
}

fn build_demo_summary_reasoning(subject: &str, sender: &str, is_cjk: bool) -> String {
    let subj = subject.trim();
    let from = sender.trim();
    if is_cjk {
        format!(
            "1. 解析主题《{subj}》与发件人（{from}）的核心诉求。\n2. 过滤寒暄与签名，提取核心结论、关键时间节点与待确认事项。\n3. 压缩为 1 句 TL;DR 与精炼要点，保持事实一致。"
        )
    } else {
        format!(
            "1. Parsing subject \"{subj}\" and sender ({from}) to identify the primary intent.\n2. Filtering greetings and signatures to isolate key facts, dates, and action signals.\n3. Condensing into a crisp TL;DR and grounded bullet takeaways."
        )
    }
}

fn build_demo_draft_reasoning(
    subject: &str,
    sender: &str,
    instruction: Option<&str>,
    is_cjk: bool,
) -> String {
    let subj = subject.trim();
    let from = sender.trim();
    if is_cjk {
        let intent_step = match instruction {
            Some(instr) => format!("2. 结合用户指示「{instr}」确定回应立场与礼貌语气。"),
            None => "2. 判断需要礼貌确认并推进，设定清晰、简洁的商务语气。".to_owned(),
        };
        format!(
            "1. 梳理来自 {from} 关于《{subj}》的原信上下文与回复焦点。\n{intent_step}\n3. 组织称呼、核心答复与落款，避免冗余表达。"
        )
    } else {
        let intent_step = match instruction {
            Some(instr) => format!("2. Aligning tone and key commitment with user instruction: \"{instr}\"."),
            None => "2. Selecting a polite, concise confirmation tone matching the sender's context.".to_owned(),
        };
        format!(
            "1. Reviewing thread context for \"{subj}\" from {from}.\n{intent_step}\n3. Structuring greeting, direct response, and sign-off without filler."
        )
    }
}

pub(super) async fn handle_ai_summarize_stream(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiSummarizeStreamParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let stream_id = resolve_stream_id(p.stream_id);
    let detail = match state
        .store
        .get_message_detail(p.message_id.clone(), false, true)
        .await
    {
        Ok(d) => d,
        Err(e) => return map_store_err(id, e),
    };
    let settings = state.store.get_settings().await.unwrap_or_default();
    let (cache_key, output_lang) = build_ai_cache_key_and_lang(
        "ai.summarize",
        AiScenario::Analysis,
        &p.message_id,
        &settings,
        None,
        p.output_language.as_deref(),
    );

    if let Ok(Some(cached)) = state.store.get_ai_cache(cache_key.clone()).await
        && let Ok(parsed) = serde_json::from_str::<plume_core::AiSummaryResult>(&cached)
    {
        return RpcResponse::ok(
            id,
            serde_json::to_value(AiSummarizeStreamResult {
                stream_id,
                cached: Some(parsed),
            })
            .unwrap_or(Value::Null),
        );
    }

    if settings.ai.enabled {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::for_scenario(&settings.ai, api_key, AiScenario::Analysis) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };

        let st_bg = Arc::clone(state);
        let sid_bg = stream_id.clone();
        let mid_bg = p.message_id.clone();
        let run_id = crate::next_ai_stream_run_id();
        let canceled = Arc::new(AtomicBool::new(false));
        let canceled_bg = Arc::clone(&canceled);
        let mut streams = state.active_ai_streams.lock().await;
        if let Some(prev) = streams.remove(&stream_id) {
            prev.canceled.store(true, Ordering::Relaxed);
            prev.abort_handle.abort();
        }
        let handle = tokio::spawn(async move {
            let events_tx = st_bg.events_tx.clone();
            let sid_delta = sid_bg.clone();
            let mid_delta = mid_bg.clone();
            let canceled_delta = Arc::clone(&canceled_bg);

            let events_tx_r = st_bg.events_tx.clone();
            let sid_r = sid_bg.clone();
            let mid_r = mid_bg.clone();
            let canceled_r = Arc::clone(&canceled_bg);

            let res = client
                .summarize_stream_with_reasoning(
                    &detail.summary.subject,
                    &detail.text_body,
                    output_lang.as_deref(),
                    move |delta| {
                        if canceled_delta.load(Ordering::Relaxed) || delta.is_empty() {
                            return;
                        }
                        let _ = events_tx.send(DaemonEvent::AiStreamDelta {
                            stream_id: sid_delta.clone(),
                            message_id: mid_delta.clone(),
                            kind: "summarize".to_owned(),
                            delta,
                        });
                    },
                    move |delta| {
                        if canceled_r.load(Ordering::Relaxed) || delta.is_empty() {
                            return;
                        }
                        let _ = events_tx_r.send(DaemonEvent::AiStreamDelta {
                            stream_id: sid_r.clone(),
                            message_id: mid_r.clone(),
                            kind: "summarize_reasoning".to_owned(),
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
                Ok((summary, _reasoning)) => {
                    let val = serde_json::to_value(&summary).unwrap_or(Value::Null);
                    let _ = st_bg
                        .store
                        .set_ai_cache(cache_key, "ai.summarize".to_owned(), val.to_string())
                        .await;
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "summarize".to_owned(),
                        result: val,
                    });
                }
                Err(err) => {
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamError {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "summarize".to_owned(),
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
                message_id: p.message_id,
                kind: "summarize".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return RpcResponse::ok(
            id,
            serde_json::to_value(AiSummarizeStreamResult {
                stream_id,
                cached: None,
            })
            .unwrap_or(Value::Null),
        );
    }

    if state.config.demo_mode {
        let is_cjk = is_cjk_output(
            output_lang.as_deref(),
            &detail.summary.subject,
            &detail.text_body,
        );
        let full_text = if is_cjk {
            format!(
                "摘要：《{}》：{}\n- 发件人：{}\n- 在「设置 → AI 助手」配置 OpenAI 兼容接口即可启用实时大模型分析。",
                detail.summary.subject,
                detail.summary.snippet,
                detail.summary.from.display_label()
            )
        } else {
            format!(
                "Summary of \"{}\": {}\n- Sender: {}\n- Configure your OpenAI-compatible API endpoint in Settings -> AI Assistant for live LLM analysis.",
                detail.summary.subject,
                detail.summary.snippet,
                detail.summary.from.display_label()
            )
        };
        let demo_reasoning = build_demo_summary_reasoning(
            &detail.summary.subject,
            detail.summary.from.display_label(),
            is_cjk,
        );
        let reasoning_chunks = chunk_text_for_demo(&demo_reasoning, 18);
        let chunks = chunk_text_for_demo(&full_text, 10);

        let st_bg = Arc::clone(state);
        let sid_bg = stream_id.clone();
        let mid_bg = p.message_id.clone();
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
                    kind: "summarize_reasoning".to_owned(),
                    delta,
                });
                tokio::time::sleep(std::time::Duration::from_millis(
                    DEMO_AI_STREAM_CHUNK_DELAY_MS,
                ))
                .await;
            }
            for delta in chunks {
                if canceled_bg.load(Ordering::Relaxed) {
                    return;
                }
                let _ = st_bg.events_tx.send(DaemonEvent::AiStreamDelta {
                    stream_id: sid_bg.clone(),
                    message_id: mid_bg.clone(),
                    kind: "summarize".to_owned(),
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
            let summary = parse_streaming_summary(&full_text);
            let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
                stream_id: sid_bg,
                message_id: mid_bg,
                kind: "summarize".to_owned(),
                result: serde_json::to_value(summary).unwrap_or(Value::Null),
            });
        });
        streams.insert(
            stream_id.clone(),
            ActiveAiStream {
                run_id,
                message_id: p.message_id,
                kind: "summarize".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return RpcResponse::ok(
            id,
            serde_json::to_value(AiSummarizeStreamResult {
                stream_id,
                cached: None,
            })
            .unwrap_or(Value::Null),
        );
    }

    RpcResponse::err(
        id,
        ERR_INVALID_PARAMS,
        "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
    )
}

pub(super) async fn handle_ai_draft_reply_stream(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiDraftReplyStreamParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let stream_id = resolve_stream_id(p.stream_id);
    let detail = match state
        .store
        .get_message_detail(p.message_id.clone(), false, true)
        .await
    {
        Ok(d) => d,
        Err(e) => return map_store_err(id, e),
    };
    let settings = state.store.get_settings().await.unwrap_or_default();
    let (effective_ai, _) = settings.ai.resolved_for_scenario(AiScenario::Compose);
    let output_lang = effective_ai.resolved_output_language(p.output_language.as_deref());
    let reply_subject = reply_subject_for(&detail.summary.subject);

    if settings.ai.enabled {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::for_scenario(&settings.ai, api_key, AiScenario::Compose) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };

        let st_bg = Arc::clone(state);
        let sid_bg = stream_id.clone();
        let mid_bg = p.message_id.clone();
        let instruction = p.instruction.clone();
        let run_id = crate::next_ai_stream_run_id();
        let canceled = Arc::new(AtomicBool::new(false));
        let canceled_bg = Arc::clone(&canceled);
        let mut streams = state.active_ai_streams.lock().await;
        if let Some(prev) = streams.remove(&stream_id) {
            prev.canceled.store(true, Ordering::Relaxed);
            prev.abort_handle.abort();
        }
        let handle = tokio::spawn(async move {
            let events_tx = st_bg.events_tx.clone();
            let sid_delta = sid_bg.clone();
            let mid_delta = mid_bg.clone();
            let canceled_delta = Arc::clone(&canceled_bg);

            let events_tx_r = st_bg.events_tx.clone();
            let sid_r = sid_bg.clone();
            let mid_r = mid_bg.clone();
            let canceled_r = Arc::clone(&canceled_bg);

            let res = client
                .draft_reply_stream_with_reasoning(
                    &detail.summary.subject,
                    detail.summary.from.display_label(),
                    &detail.text_body,
                    instruction.as_deref(),
                    output_lang.as_deref(),
                    move |delta| {
                        if canceled_delta.load(Ordering::Relaxed) || delta.is_empty() {
                            return;
                        }
                        let _ = events_tx.send(DaemonEvent::AiStreamDelta {
                            stream_id: sid_delta.clone(),
                            message_id: mid_delta.clone(),
                            kind: "draft_reply".to_owned(),
                            delta,
                        });
                    },
                    move |delta| {
                        if canceled_r.load(Ordering::Relaxed) || delta.is_empty() {
                            return;
                        }
                        let _ = events_tx_r.send(DaemonEvent::AiStreamDelta {
                            stream_id: sid_r.clone(),
                            message_id: mid_r.clone(),
                            kind: "draft_reply_reasoning".to_owned(),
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
                Ok((subject, body, _reasoning)) => {
                    let val = serde_json::to_value(AiDraftReplyResult { subject, body })
                        .unwrap_or(Value::Null);
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "draft_reply".to_owned(),
                        result: val,
                    });
                }
                Err(err) => {
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamError {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "draft_reply".to_owned(),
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
                message_id: p.message_id,
                kind: "draft_reply".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return RpcResponse::ok(
            id,
            serde_json::to_value(AiDraftReplyStreamResult {
                stream_id,
                subject: reply_subject,
            })
            .unwrap_or(Value::Null),
        );
    }

    if state.config.demo_mode {
        let is_cjk = is_cjk_output(
            output_lang.as_deref(),
            &detail.summary.subject,
            &detail.text_body,
        );
        let instr_note = p
            .instruction
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty());
        let body = if is_cjk {
            if let Some(instr) = instr_note {
                format!(
                    "你好，{}：\n\n感谢来信沟通《{}》。根据你的指示（{}），我这边已按此安排回复并跟进。\n\n祝好，",
                    detail.summary.from.display_label(),
                    detail.summary.subject,
                    instr
                )
            } else {
                format!(
                    "你好，{}：\n\n感谢来信沟通《{}》。我这边已确认没有问题，按计划推进即可。\n\n祝好，",
                    detail.summary.from.display_label(),
                    detail.summary.subject
                )
            }
        } else if let Some(instr) = instr_note {
            format!(
                "Hi {},\n\nThanks for reaching out regarding \"{}\". Following up as requested ({}).\n\nBest,",
                detail.summary.from.display_label(),
                detail.summary.subject,
                instr
            )
        } else {
            format!(
                "Hi {},\n\nThanks for reaching out regarding \"{}\". Everything looks good on my end—let's proceed as planned.\n\nBest,",
                detail.summary.from.display_label(),
                detail.summary.subject
            )
        };
        let demo_reasoning = build_demo_draft_reasoning(
            &detail.summary.subject,
            detail.summary.from.display_label(),
            instr_note,
            is_cjk,
        );
        let reasoning_chunks = chunk_text_for_demo(&demo_reasoning, 18);
        let chunks = chunk_text_for_demo(&body, 10);

        let st_bg = Arc::clone(state);
        let sid_bg = stream_id.clone();
        let mid_bg = p.message_id.clone();
        let subj_bg = reply_subject.clone();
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
                    kind: "draft_reply_reasoning".to_owned(),
                    delta,
                });
                tokio::time::sleep(std::time::Duration::from_millis(
                    DEMO_AI_STREAM_CHUNK_DELAY_MS,
                ))
                .await;
            }
            for delta in chunks {
                if canceled_bg.load(Ordering::Relaxed) {
                    return;
                }
                let _ = st_bg.events_tx.send(DaemonEvent::AiStreamDelta {
                    stream_id: sid_bg.clone(),
                    message_id: mid_bg.clone(),
                    kind: "draft_reply".to_owned(),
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
            let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
                stream_id: sid_bg,
                message_id: mid_bg,
                kind: "draft_reply".to_owned(),
                result: serde_json::to_value(AiDraftReplyResult {
                    subject: subj_bg,
                    body,
                })
                .unwrap_or(Value::Null),
            });
        });
        streams.insert(
            stream_id.clone(),
            ActiveAiStream {
                run_id,
                message_id: p.message_id,
                kind: "draft_reply".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return RpcResponse::ok(
            id,
            serde_json::to_value(AiDraftReplyStreamResult {
                stream_id,
                subject: reply_subject,
            })
            .unwrap_or(Value::Null),
        );
    }

    RpcResponse::err(
        id,
        ERR_INVALID_PARAMS,
        "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
    )
}
