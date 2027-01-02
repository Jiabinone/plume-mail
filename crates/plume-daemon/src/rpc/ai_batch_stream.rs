#![forbid(unsafe_code)]

use std::collections::HashSet;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

use plume_ai::{
    AiClient, BatchEmailInput, MAX_BATCH_ANALYZE_MESSAGES, TranslationGlossaryItem,
    normalize_batch_mode,
};
use plume_core::{AiScenario, MessageId};
use plume_protocol::{
    AiBatchAnalyzeResult, AiBatchAnalyzeStreamParams, AiBatchAnalyzeStreamStartResult, DaemonEvent,
    ERR_INTERNAL, ERR_INVALID_PARAMS, ERR_NOT_FOUND, RpcResponse,
};
use serde_json::Value;

use super::ai_batch::{
    build_batch_cache_key, build_batch_input, build_demo_batch_result, map_ai_output,
};
use super::ai_glossary::merge_stored_glossary_for_text;
use super::ai_resilience::resolve_fallback_api_key;
use super::ai_stream::{chunk_text_for_demo, resolve_stream_id};
use super::{DEMO_AI_STREAM_CHUNK_DELAY_MS, ok_serialized, parse_params};
use crate::{ActiveAiStream, DaemonState};

const AI_NOT_CONFIGURED_MSG: &str = "AI_NOT_CONFIGURED: AI Assistant is disabled. Enable and configure an AI provider in Settings -> AI.";
const BATCH_STREAM_MESSAGE_MARKER: &str = "batch_analyze:stream";
const MAX_GLOSSARY_INJECT_COUNT: usize = 40;

pub(super) async fn handle_ai_batch_analyze_stream(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiBatchAnalyzeStreamParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };

    let mut unique_ids = Vec::new();
    let mut seen = HashSet::new();
    for raw_id in p.message_ids {
        let trimmed = raw_id.trim();
        if trimmed.is_empty() {
            continue;
        }
        if seen.insert(trimmed.to_owned()) {
            unique_ids.push(MessageId::new(trimmed));
            if unique_ids.len() >= MAX_BATCH_ANALYZE_MESSAGES {
                break;
            }
        }
    }

    if unique_ids.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "message_ids must not be empty");
    }

    let settings = state.store.get_settings().await.unwrap_or_default();
    if !settings.ai.is_configured() && !state.config.demo_mode {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, AI_NOT_CONFIGURED_MSG);
    }

    let mut inputs = Vec::with_capacity(unique_ids.len());
    for msg_id in unique_ids {
        if let Ok(detail) = state.store.get_message_detail(msg_id, false, true).await {
            inputs.push(build_batch_input(&detail));
        }
    }

    if inputs.is_empty() {
        return RpcResponse::err(
            id,
            ERR_NOT_FOUND,
            "no matching messages found for batch analysis",
        );
    }

    let mode = normalize_batch_mode(&p.mode);
    let scenario = if mode == "priority_triage" || mode == "triage" {
        AiScenario::Triage
    } else {
        AiScenario::Analysis
    };
    let (effective_ai, temp_override) = settings.ai.resolved_for_scenario(scenario);
    let output_lang = effective_ai.resolved_output_language(p.output_language.as_deref());
    let stream_id = resolve_stream_id(p.stream_id);
    let analyzed_count = inputs.len();

    let glossary_items = if p.inject_stored_glossary {
        let combined_text = inputs
            .iter()
            .map(|item| format!("{}\n{}\n{}", item.subject, item.snippet, item.body_excerpt))
            .collect::<Vec<_>>()
            .join("\n");
        let mut loaded =
            merge_stored_glossary_for_text(state, &combined_text, Vec::new()).await;
        loaded.truncate(MAX_GLOSSARY_INJECT_COUNT);
        loaded
    } else {
        Vec::new()
    };
    let glossary_injected_count = glossary_items.len();

    let base_cache_key = build_batch_cache_key(
        &effective_ai,
        scenario,
        temp_override,
        mode,
        output_lang.as_deref(),
        &inputs,
    );
    let cache_key = format!(
        "{base_cache_key}:g:{}",
        batch_glossary_fingerprint(&glossary_items)
    );

    if settings.ai.is_configured() {
        if !p.force_refresh
            && let Ok(Some(cached_json)) = state.store.get_ai_cache(cache_key.clone()).await
            && let Ok(mut cached) = serde_json::from_str::<AiBatchAnalyzeResult>(&cached_json)
        {
            cached.cached = true;
            return ok_serialized(
                id,
                AiBatchAnalyzeStreamStartResult {
                    stream_id,
                    cached: true,
                    glossary_injected_count,
                    analyzed_count,
                    result: Some(cached),
                },
            );
        }

        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let fallback_key = resolve_fallback_api_key(state, &settings.ai);
        let client = match AiClient::for_scenario(&settings.ai, api_key, scenario) {
            Ok(c) => c.with_fallback_key(fallback_key),
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };

        let msg_marker = MessageId(BATCH_STREAM_MESSAGE_MARKER.to_owned());
        let st_bg = Arc::clone(state);
        let sid_bg = stream_id.clone();
        let mid_bg = msg_marker.clone();
        let mode_bg = mode.to_owned();
        let output_lang_bg = output_lang;
        let run_id = crate::next_ai_stream_run_id();
        let canceled = Arc::new(AtomicBool::new(false));
        let canceled_bg = Arc::clone(&canceled);

        let mut streams = state.active_ai_streams.lock().await;
        if let Some(prev) = streams.remove(&stream_id) {
            prev.canceled.store(true, Ordering::Relaxed);
            prev.abort_handle.abort();
        }

        let handle = tokio::spawn(async move {
            let tx_text = st_bg.events_tx.clone();
            let sid_text = sid_bg.clone();
            let mid_text = mid_bg.clone();
            let cancel_text = Arc::clone(&canceled_bg);

            let tx_reasoning = st_bg.events_tx.clone();
            let sid_reasoning = sid_bg.clone();
            let mid_reasoning = mid_bg.clone();
            let cancel_reasoning = Arc::clone(&canceled_bg);

            let res = client
                .analyze_message_batch_stream(
                    &inputs,
                    &mode_bg,
                    output_lang_bg.as_deref(),
                    &glossary_items,
                    move |delta| {
                        if cancel_text.load(Ordering::Relaxed) || delta.is_empty() {
                            return;
                        }
                        let _ = tx_text.send(DaemonEvent::AiStreamDelta {
                            stream_id: sid_text.clone(),
                            message_id: mid_text.clone(),
                            kind: "batch_analyze".to_owned(),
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
                            kind: "batch_analyze_reasoning".to_owned(),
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
                Ok(output) => {
                    let result = map_ai_output(output, false);
                    if let Ok(json_str) = serde_json::to_string(&result) {
                        let _ = st_bg
                            .store
                            .set_ai_cache(
                                cache_key,
                                "ai.batch_analyze_stream".to_owned(),
                                json_str.clone(),
                            )
                            .await;
                        let _ = st_bg.events_tx.send(DaemonEvent::AiStreamDelta {
                            stream_id: sid_bg.clone(),
                            message_id: mid_bg.clone(),
                            kind: "batch_analyze_payload".to_owned(),
                            delta: json_str,
                        });
                    }
                    let val = serde_json::to_value(&result).unwrap_or(Value::Null);
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "batch_analyze".to_owned(),
                        result: val,
                    });
                }
                Err(err) => {
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamError {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "batch_analyze".to_owned(),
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
                kind: "batch_analyze".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return ok_serialized(
            id,
            AiBatchAnalyzeStreamStartResult {
                stream_id,
                cached: false,
                glossary_injected_count,
                analyzed_count,
                result: None,
            },
        );
    }

    // Demo mode: stream realistic reasoning steps + executive summary deltas + completed result.
    let explicit_req = p.output_language.as_deref().map(str::trim).filter(|s| {
        !s.is_empty() && !s.eq_ignore_ascii_case("auto") && !s.eq_ignore_ascii_case("follow_target")
    });
    let explicit_cfg = Some(settings.ai.output_language.trim()).filter(|s| {
        !s.is_empty() && !s.eq_ignore_ascii_case("auto") && !s.eq_ignore_ascii_case("follow_target")
    });
    let ui_locale = p.ui_locale.as_deref().map(str::trim).filter(|s| !s.is_empty());
    let resolved_demo_lang = explicit_req
        .or(explicit_cfg)
        .or(ui_locale)
        .or_else(|| output_lang.as_deref().map(str::trim).filter(|s| !s.is_empty()));

    let demo_result = build_demo_batch_result(&inputs, mode, resolved_demo_lang);
    let is_zh = demo_result
        .output_language
        .to_ascii_lowercase()
        .starts_with("zh");
    let reasoning_steps =
        build_demo_reasoning_steps(&inputs, mode, &demo_result, glossary_injected_count, is_zh);
    let prose_preview = build_demo_prose_preview(&demo_result);
    let prose_chunks = chunk_text_for_demo(&prose_preview, 14);

    let msg_marker = MessageId(BATCH_STREAM_MESSAGE_MARKER.to_owned());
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
        for step in reasoning_steps {
            if canceled_bg.load(Ordering::Relaxed) {
                return;
            }
            let _ = st_bg.events_tx.send(DaemonEvent::AiStreamDelta {
                stream_id: sid_bg.clone(),
                message_id: mid_bg.clone(),
                kind: "batch_analyze_reasoning".to_owned(),
                delta: step,
            });
            tokio::time::sleep(std::time::Duration::from_millis(
                DEMO_AI_STREAM_CHUNK_DELAY_MS * 2,
            ))
            .await;
        }

        for chunk in prose_chunks {
            if canceled_bg.load(Ordering::Relaxed) {
                return;
            }
            let _ = st_bg.events_tx.send(DaemonEvent::AiStreamDelta {
                stream_id: sid_bg.clone(),
                message_id: mid_bg.clone(),
                kind: "batch_analyze".to_owned(),
                delta: chunk,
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

        if let Ok(json_str) = serde_json::to_string(&demo_result) {
            let _ = st_bg.events_tx.send(DaemonEvent::AiStreamDelta {
                stream_id: sid_bg.clone(),
                message_id: mid_bg.clone(),
                kind: "batch_analyze_payload".to_owned(),
                delta: json_str,
            });
        }
        let val = serde_json::to_value(&demo_result).unwrap_or(Value::Null);
        let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
            stream_id: sid_bg,
            message_id: mid_bg,
            kind: "batch_analyze".to_owned(),
            result: val,
        });
    });

    streams.insert(
        stream_id.clone(),
        ActiveAiStream {
            run_id,
            message_id: msg_marker,
            kind: "batch_analyze".to_owned(),
            canceled,
            abort_handle: handle.abort_handle(),
        },
    );
    drop(streams);

    ok_serialized(
        id,
        AiBatchAnalyzeStreamStartResult {
            stream_id,
            cached: false,
            glossary_injected_count,
            analyzed_count,
            result: None,
        },
    )
}

fn batch_glossary_fingerprint(glossary: &[TranslationGlossaryItem]) -> String {
    let mut entries: Vec<String> = glossary
        .iter()
        .filter_map(|item| {
            let src = item.source.trim();
            if src.is_empty() {
                return None;
            }
            let target = item.target.as_deref().map(str::trim).unwrap_or("");
            Some(format!(
                "{}|{}|{}",
                src.to_ascii_lowercase(),
                if item.preserve_original { "1" } else { "0" },
                target
            ))
        })
        .collect();
    if entries.is_empty() {
        return "none".to_owned();
    }
    entries.sort();
    let mut hash: u64 = 0xcbf2_9ce4_8422_2325;
    for entry in &entries {
        for b in entry.as_bytes() {
            hash ^= u64::from(*b);
            hash = hash.wrapping_mul(0x0000_0100_0000_01b3);
        }
        hash ^= u64::from(b'\n');
        hash = hash.wrapping_mul(0x0000_0100_0000_01b3);
    }
    format!("{hash:016x}")
}

fn build_demo_reasoning_steps(
    inputs: &[BatchEmailInput],
    mode: &str,
    result: &AiBatchAnalyzeResult,
    glossary_count: usize,
    is_zh: bool,
) -> Vec<String> {
    let langs = result
        .languages_detected
        .iter()
        .map(|l| l.to_ascii_uppercase())
        .collect::<Vec<_>>()
        .join("/");
    let p0 = result.triage_items.iter().filter(|t| t.priority == "p0").count();
    let p2 = result.triage_items.iter().filter(|t| t.priority == "p2").count();

    if is_zh {
        let mode_label = match mode {
            "compare_quotes" => "报价对比",
            "commitments_deadlines" => "承诺与截止日",
            "priority_triage" => "智能分拣",
            _ => "综合简报",
        };
        let step1 = format!(
            "1. 扫描选中的 {} 封邮件（语种：{}），启用「{}」研判视角。\n",
            inputs.len(),
            langs,
            mode_label
        );
        let step2 = if glossary_count > 0 {
            format!(
                "2. 已注入 {} 条 SQLite 术语词库规则，正在交叉核验金额、截止日与待回复承诺。\n",
                glossary_count
            )
        } else {
            "2. 正在交叉核验各发件人的关键数值、截止时间与附件上下文。\n".to_owned()
        };
        let step3 = format!(
            "3. 已归类 {p0} 封 P0 紧急事项与 {p2} 封 P2 可归档候选，开始流式输出双语核心结论与对比矩阵。"
        );
        vec![step1, step2, step3]
    } else {
        let mode_label = match mode {
            "compare_quotes" => "Compare Quotes",
            "commitments_deadlines" => "Commitments & Deadlines",
            "priority_triage" => "Priority Triage",
            _ => "Executive Brief",
        };
        let step1 = format!(
            "1. Scanning {} selected emails (languages: {}) under the {} lens.\n",
            inputs.len(),
            langs,
            mode_label
        );
        let step2 = if glossary_count > 0 {
            format!(
                "2. Locked {} SQLite glossary rule(s); cross-checking figures, deadlines, and reply commitments.\n",
                glossary_count
            )
        } else {
            "2. Cross-checking key figures, due dates, and attachment context across senders.\n"
                .to_owned()
        };
        let step3 = format!(
            "3. Partitioned {p0} P0 urgent item(s) and {p2} P2 archive candidate(s); streaming executive brief and structured matrix."
        );
        vec![step1, step2, step3]
    }
}

fn build_demo_prose_preview(result: &AiBatchAnalyzeResult) -> String {
    let mut lines = Vec::with_capacity(result.key_findings.len() + 2);
    lines.push(result.headline.clone());
    if !result.key_findings.is_empty() {
        lines.push(String::new());
        for finding in &result.key_findings {
            lines.push(format!("- {finding}"));
        }
    }
    lines.join("\n")
}
