#![forbid(unsafe_code)]

use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

use plume_ai::{AiClient, TranslationGlossaryItem};
use plume_core::{AiScenario, MessageId};
use plume_protocol::{
    AiCompleteTextStreamParams, AiCompleteTextStreamResult, AiDraftReplyResult, DaemonEvent,
    ERR_INTERNAL, ERR_INVALID_PARAMS, RpcResponse, TranslationGlossaryParam,
};
use serde_json::Value;

use super::ai_glossary::merge_stored_glossary_for_text;
use super::ai_resilience::resolve_fallback_api_key;
use super::ai_stream::{chunk_text_for_demo, is_cjk_output, resolve_stream_id};
use super::{DEMO_AI_STREAM_CHUNK_DELAY_MS, ok_serialized, parse_params};
use crate::{ActiveAiStream, DaemonState};

const COMPLETE_STREAM_MESSAGE_MARKER: &str = "ai:complete_stream";

pub(super) async fn handle_ai_complete_text_stream(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiCompleteTextStreamParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    if p.prompt.trim().is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "prompt must not be empty");
    }

    let stream_id = resolve_stream_id(p.stream_id);
    let scenario = p.scenario.unwrap_or(AiScenario::Analysis);
    let scenario_label = scenario.as_str().to_owned();
    let msg_marker = MessageId(COMPLETE_STREAM_MESSAGE_MARKER.to_owned());

    let settings = state.store.get_settings().await.unwrap_or_default();
    let (effective_ai, _) = settings.ai.resolved_for_scenario(scenario);
    let output_lang = effective_ai.resolved_output_language(p.output_language.as_deref());

    let inject_stored = p.inject_stored_glossary.unwrap_or(true);
    let glossary_items = if inject_stored {
        merge_stored_glossary_for_text(state, &p.prompt, p.glossary).await
    } else {
        map_request_glossary_items(p.glossary)
    };
    let glossary_injected_count = glossary_items.len();

    if settings.ai.enabled {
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

        let st_bg = Arc::clone(state);
        let sid_bg = stream_id.clone();
        let mid_bg = msg_marker.clone();
        let system_bg = p.system;
        let prompt_bg = p.prompt;
        let output_lang_bg = output_lang;
        let response_format_bg = p.response_format;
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

            let mut on_text = move |delta: String| {
                if cancel_text.load(Ordering::Relaxed) || delta.is_empty() {
                    return;
                }
                let _ = tx_text.send(DaemonEvent::AiStreamDelta {
                    stream_id: sid_text.clone(),
                    message_id: mid_text.clone(),
                    kind: "complete_text".to_owned(),
                    delta,
                });
            };
            let mut on_reasoning = move |delta: String| {
                if cancel_reasoning.load(Ordering::Relaxed) || delta.is_empty() {
                    return;
                }
                let _ = tx_reasoning.send(DaemonEvent::AiStreamDelta {
                    stream_id: sid_reasoning.clone(),
                    message_id: mid_reasoning.clone(),
                    kind: "complete_text_reasoning".to_owned(),
                    delta,
                });
            };

            let res = client
                .complete_text_stream_with_reasoning(
                    system_bg.as_deref(),
                    &prompt_bg,
                    output_lang_bg.as_deref(),
                    response_format_bg.as_deref(),
                    &glossary_items,
                    &mut on_text,
                    &mut on_reasoning,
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
                Ok(out) => {
                    let val = serde_json::to_value(AiDraftReplyResult {
                        subject: String::new(),
                        body: out.text,
                    })
                    .unwrap_or(Value::Null);
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "complete_text".to_owned(),
                        result: val,
                    });
                }
                Err(err) => {
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamError {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "complete_text".to_owned(),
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
                kind: "complete_text".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return ok_serialized(
            id,
            AiCompleteTextStreamResult {
                stream_id,
                scenario: scenario_label,
                glossary_injected_count,
                is_demo: false,
            },
        );
    }

    if state.config.demo_mode {
        let wants_json = p
            .response_format
            .as_deref()
            .map(str::trim)
            .is_some_and(|fmt| fmt.eq_ignore_ascii_case("json"));
        let is_cjk = is_cjk_output(output_lang.as_deref(), "", &p.prompt);
        let (demo_reasoning, demo_answer) = build_demo_complete_stream_bundle(
            &p.prompt,
            scenario,
            wants_json,
            is_cjk,
            &glossary_items,
        );
        let reasoning_chunks = chunk_text_for_demo(&demo_reasoning, 16);
        let answer_chunks = chunk_text_for_demo(&demo_answer, 12);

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
                    kind: "complete_text_reasoning".to_owned(),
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
                    kind: "complete_text".to_owned(),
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

            let val = serde_json::to_value(AiDraftReplyResult {
                subject: String::new(),
                body: demo_answer,
            })
            .unwrap_or(Value::Null);
            let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
                stream_id: sid_bg,
                message_id: mid_bg,
                kind: "complete_text".to_owned(),
                result: val,
            });
        });

        streams.insert(
            stream_id.clone(),
            ActiveAiStream {
                run_id,
                message_id: msg_marker,
                kind: "complete_text".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return ok_serialized(
            id,
            AiCompleteTextStreamResult {
                stream_id,
                scenario: scenario_label,
                glossary_injected_count,
                is_demo: true,
            },
        );
    }

    RpcResponse::err(
        id,
        ERR_INVALID_PARAMS,
        "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
    )
}

fn map_request_glossary_items(
    items: Vec<TranslationGlossaryParam>,
) -> Vec<TranslationGlossaryItem> {
    items
        .into_iter()
        .filter(|g| !g.source.trim().is_empty())
        .map(|g| {
            let trimmed_target = g
                .target
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(ToOwned::to_owned);
            let preserve_original = g.preserve_original || trimmed_target.is_none();
            let trimmed_note = g
                .note
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(ToOwned::to_owned);
            TranslationGlossaryItem {
                source: g.source.trim().to_owned(),
                target: if preserve_original {
                    None
                } else {
                    trimmed_target
                },
                preserve_original,
                note: trimmed_note,
            }
        })
        .collect()
}

fn build_demo_complete_stream_bundle(
    prompt: &str,
    scenario: AiScenario,
    wants_json: bool,
    is_cjk: bool,
    glossary: &[TranslationGlossaryItem],
) -> (String, String) {
    let prompt_preview: String = prompt
        .trim()
        .replace('\n', " ")
        .chars()
        .take(72)
        .collect();
    let glossary_names: Vec<String> = glossary
        .iter()
        .take(5)
        .map(|g| match &g.target {
            Some(tgt) if !g.preserve_original => format!("{} → {}", g.source, tgt),
            _ => format!("{} (verbatim)", g.source),
        })
        .collect();

    let reasoning = if is_cjk {
        let glossary_step = if glossary_names.is_empty() {
            "2. 未附加术语锁定规则，直接按目标语言自然表达输出。".to_owned()
        } else {
            format!(
                "2. 已注入 {} 条 SQLite 术语规则：{}。",
                glossary.len(),
                glossary_names.join("；")
            )
        };
        let format_step = if wants_json {
            "3. 校验 JSON Schema 字段完整性，去除 Markdown 代码围栏后开始流式输出。"
        } else {
            "3. 核对事实细节、数字与双语语气一致性，通过 Responses API 增量通道输出正文。"
        };
        format!(
            "1. 解析路由场景（{}）与用户输入焦点：「{}」。\n{}\n{}",
            scenario.as_str(),
            prompt_preview,
            glossary_step,
            format_step
        )
    } else {
        let glossary_step = if glossary_names.is_empty() {
            "2. No locked glossary rules active; optimizing for natural bilingual clarity."
                .to_owned()
        } else {
            format!(
                "2. Enforcing {} injected SQLite glossary constraint(s): {}.",
                glossary.len(),
                glossary_names.join("; ")
            )
        };
        let format_step = if wants_json {
            "3. Validating strict JSON schema keys without code fences before streaming output."
        } else {
            "3. Verifying factual details, tone register, and bilingual terminology before streaming deltas."
        };
        format!(
            "1. Routing request under `{}` scenario for prompt: \"{}\".\n{}\n{}",
            scenario.as_str(),
            prompt_preview,
            glossary_step,
            format_step
        )
    };

    if wants_json {
        let locked_terms: Vec<String> = glossary.iter().take(5).map(|g| g.source.clone()).collect();
        let summary_text = if is_cjk {
            "已完成结构化关键事实抽取（演示流式响应），保留全部时间节点、金额与合同条款。"
        } else {
            "Structured fact extraction completed (demo streaming response) with dates, amounts, and commitments preserved."
        };
        let action_text = if is_cjk {
            "在周四 17:00 前确认保密协议 (NDA) 与服务级别协议 (SLA) 修订版本并回传签字页。"
        } else {
            "Confirm the NDA and SLA revision before Thursday 17:00 and return the signed addendum."
        };
        let json_val = serde_json::json!({
            "mode": "demo_stream",
            "scenario": scenario.as_str(),
            "summary": summary_text,
            "key_facts": [
                { "label": if is_cjk { "核心期限" } else { "Deadline" }, "value": "Thursday 17:00 UTC+8" },
                { "label": if is_cjk { "合规条款" } else { "Compliance" }, "value": "NDA + 99.95% SLA" },
                { "label": if is_cjk { "结算单据" } else { "Billing" }, "value": "Invoice #INV-2026-0418" }
            ],
            "next_action": action_text,
            "glossary_terms_applied": locked_terms
        });
        let pretty = serde_json::to_string_pretty(&json_val).unwrap_or_else(|_| json_val.to_string());
        return (reasoning, pretty);
    }

    let answer = match (scenario, is_cjk) {
        (AiScenario::Translation, true) => {
            "【双语术语锁定译文】\n\n团队已完成 Plume Mail 的 Responses API 流式通道联调。请于本周四 17:00 前确认保密协议 (NDA) 与服务级别协议 (SLA) 的最终修订条款，并在验收后同步更新对应的账单发票。\n\n要点核对：\n• 品牌与协议专名保持原貌：Plume Mail、Responses API\n• 商务术语严格对齐词库：保密协议 (NDA)、服务级别协议 (SLA)、账单发票"
                .to_owned()
        }
        (AiScenario::Translation, false) => {
            "[Glossary-Locked Translation]\n\nThe team has completed integration testing for the Plume Mail Responses API streaming pipeline. Please confirm the final NDA and SLA revisions by Thursday at 17:00 and reconcile the corresponding Invoice once sign-off is complete.\n\nTerminology verification:\n• Brand & protocol preserved verbatim: Plume Mail, Responses API\n• Locked business terms aligned consistently: NDA, SLA, Invoice"
                .to_owned()
        }
        (AiScenario::Compose, true) => {
            "各位好：\n\n感谢此前在项目评审中的细致反馈。我们已基于 Plume Mail 的 Responses API 流式引擎完成核心验证，现将下一步时间节点与关键交付物同步如下：\n\n1. 周三下午 15:00 前完成服务级别协议 (SLA) 指标复核与保密协议 (NDA) 终版确认；\n2. 周四上午发出正式账单发票及上线检查清单；\n3. 如需调整任何条款细节，欢迎直接回复本邮件，我们将第一时间配合跟进。\n\n顺颂商祺"
                .to_owned()
        }
        (AiScenario::Compose, false) => {
            "Hi everyone,\n\nThank you for the thoughtful feedback during our review. We have verified the core streaming workflow on the Plume Mail Responses API pipeline and aligned the next milestones below:\n\n1. Finalize the SLA uptime metrics and NDA redlines by Wednesday at 15:00;\n2. Issue the updated Invoice and launch readiness checklist Thursday morning;\n3. Please reply directly if any clause needs adjustment—we will turn edits around promptly.\n\nBest regards,"
                .to_owned()
        }
        (_, true) => {
            "【流式推理结果（演示模式）】\n\n核心结论：该请求已在 Plume Mail 的 Responses API 通用流式引擎中完成分步推理与术语对齐。\n\n关键拆解：\n• 风险与边界：涉及保密协议 (NDA) 续签期限与 99.95% 服务级别协议 (SLA) 赔偿上限，建议在签署前由法务复核自动续约条款。\n• 财务与交付：对应账单发票按季度结算，验收通过后 15 个工作日内完成打款。\n• 下一步建议：直接点击下方「发送到撰写」，即可将上述整理好的正文带入邮件草稿继续微调。"
                .to_owned()
        }
        (_, false) => {
            "[Live Reasoning Output (Demo Mode)]\n\nExecutive Takeaway: This prompt was evaluated through Plume Mail's Responses API streaming completion pipeline with live reasoning trace and terminology enforcement.\n\nKey Breakdown:\n• Risk & Scope: Review the NDA renewal window and the 99.95% SLA credit cap before final sign-off.\n• Commercial Terms: Quarterly Invoice settlement applies within 15 business days after acceptance.\n• Next Step: Click \"Send to Compose\" below to hand off this draft straight into a new email."
                .to_owned()
        }
    };

    (reasoning, answer)
}
