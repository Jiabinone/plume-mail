use super::ai_glossary::merge_stored_glossary_for_text;
use super::ai_resilience::resolve_fallback_api_key;
use super::ai_stream::{chunk_text_for_demo, resolve_stream_id};
use super::{DEMO_AI_STREAM_CHUNK_DELAY_MS, parse_params};
use crate::{ActiveAiStream, DaemonState};
use plume_ai::{AiClient, TranslationGlossaryItem};
use plume_core::{AiBackend, AiScenario, MessageId};
use plume_protocol::{
    AiTranslateResult, AiTranslateStreamParams, AiTranslateStreamResult, DaemonEvent, ERR_INTERNAL,
    ERR_INVALID_PARAMS, RpcResponse,
};
use serde_json::Value;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

pub(super) async fn handle_ai_translate_stream(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiTranslateStreamParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };

    let settings = state.store.get_settings().await.unwrap_or_default();
    let stream_id = resolve_stream_id(p.stream_id);
    let target_language = p
        .target_language
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or(settings.ai.target_language.as_str())
        .to_owned();
    let tone = normalize_tone(p.tone.as_deref());
    let message_id = p
        .message_id
        .clone()
        .unwrap_or_else(|| MessageId("translate:stream".to_owned()));

    if p.subject.trim().is_empty() && p.body.trim().is_empty() {
        return RpcResponse::ok(
            id,
            serde_json::to_value(AiTranslateStreamResult {
                stream_id,
                cached: Some(AiTranslateResult {
                    target_language,
                    translated_subject: String::new(),
                    translated_body: String::new(),
                }),
            })
            .unwrap_or(Value::Null),
        );
    }

    let backend_fp = if settings.ai.enabled {
        ai_backend_fingerprint(&settings)
    } else if state.config.demo_mode {
        "demo".to_owned()
    } else {
        return RpcResponse::err(
            id,
            ERR_INVALID_PARAMS,
            "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
        );
    };

    let combined_text = format!("{}\n{}", p.subject, p.body);
    let glossary_items =
        merge_stored_glossary_for_text(state, &combined_text, p.glossary).await;

    let cache_key = build_translate_stream_cache_key(
        &message_id,
        &p.subject,
        &p.body,
        &target_language,
        tone,
        &glossary_items,
        &backend_fp,
    );

    if !p.force_refresh
        && let Ok(Some(cached_json)) = state.store.get_ai_cache(cache_key.clone()).await
        && let Ok(parsed) = serde_json::from_str::<AiTranslateResult>(&cached_json)
    {
        return RpcResponse::ok(
            id,
            serde_json::to_value(AiTranslateStreamResult {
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
        let fallback_key = resolve_fallback_api_key(state, &settings.ai);
        let client = match AiClient::for_scenario(&settings.ai, api_key, AiScenario::Translation) {
            Ok(c) => c.with_fallback_key(fallback_key),
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };

        let st_bg = Arc::clone(state);
        let sid_bg = stream_id.clone();
        let mid_bg = message_id.clone();
        let subject_bg = p.subject.clone();
        let body_bg = p.body.clone();
        let lang_bg = target_language.clone();
        let tone_bg = tone.to_owned();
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

            let events_tx_reasoning = st_bg.events_tx.clone();
            let sid_reasoning = sid_bg.clone();
            let mid_reasoning = mid_bg.clone();
            let canceled_reasoning = Arc::clone(&canceled_bg);

            let res = client
                .translate_stream_with_reasoning(
                    &subject_bg,
                    &body_bg,
                    &lang_bg,
                    &tone_bg,
                    &glossary_items,
                    move |delta| {
                        if canceled_delta.load(Ordering::Relaxed) || delta.is_empty() {
                            return;
                        }
                        let _ = events_tx.send(DaemonEvent::AiStreamDelta {
                            stream_id: sid_delta.clone(),
                            message_id: mid_delta.clone(),
                            kind: "translate".to_owned(),
                            delta,
                        });
                    },
                    move |delta| {
                        if canceled_reasoning.load(Ordering::Relaxed) || delta.is_empty() {
                            return;
                        }
                        let _ = events_tx_reasoning.send(DaemonEvent::AiStreamDelta {
                            stream_id: sid_reasoning.clone(),
                            message_id: mid_reasoning.clone(),
                            kind: "translate_reasoning".to_owned(),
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
                    let result = AiTranslateResult {
                        target_language: lang_bg,
                        translated_subject: output.translated_subject,
                        translated_body: output.translated_body,
                    };
                    let val = serde_json::to_value(&result).unwrap_or(Value::Null);
                    let _ = st_bg
                        .store
                        .set_ai_cache(cache_key, "ai.translate_stream".to_owned(), val.to_string())
                        .await;
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "translate".to_owned(),
                        result: val,
                    });
                }
                Err(err) => {
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamError {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "translate".to_owned(),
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
                message_id,
                kind: "translate".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return RpcResponse::ok(
            id,
            serde_json::to_value(AiTranslateStreamResult {
                stream_id,
                cached: None,
            })
            .unwrap_or(Value::Null),
        );
    }

    // Demo mode streaming simulation with live reasoning trace and glossary rule application.
    let demo_reasoning = build_demo_translation_reasoning(&target_language, tone, &glossary_items);
    let reasoning_chunks = split_demo_reasoning_steps(&demo_reasoning);
    let (demo_subject, demo_body, full_stream_payload) = build_demo_streaming_translation(
        &p.subject,
        &p.body,
        &target_language,
        tone,
        &glossary_items,
    );
    let chunks = chunk_text_for_demo(&full_stream_payload, 18);

    let st_bg = Arc::clone(state);
    let sid_bg = stream_id.clone();
    let mid_bg = message_id.clone();
    let lang_bg = target_language.clone();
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
                kind: "translate_reasoning".to_owned(),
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
                kind: "translate".to_owned(),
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

        let result = AiTranslateResult {
            target_language: lang_bg,
            translated_subject: demo_subject,
            translated_body: demo_body,
        };
        let val = serde_json::to_value(&result).unwrap_or(Value::Null);
        let _ = st_bg
            .store
            .set_ai_cache(cache_key, "ai.translate_stream".to_owned(), val.to_string())
            .await;
        let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
            stream_id: sid_bg,
            message_id: mid_bg,
            kind: "translate".to_owned(),
            result: val,
        });
    });

    streams.insert(
        stream_id.clone(),
        ActiveAiStream {
            run_id,
            message_id,
            kind: "translate".to_owned(),
            canceled,
            abort_handle: handle.abort_handle(),
        },
    );
    drop(streams);

    RpcResponse::ok(
        id,
        serde_json::to_value(AiTranslateStreamResult {
            stream_id,
            cached: None,
        })
        .unwrap_or(Value::Null),
    )
}

pub(super) fn normalize_tone(tone: Option<&str>) -> &'static str {
    match tone.map(|s| s.trim().to_ascii_lowercase()).as_deref() {
        Some("formal") => "formal",
        Some("technical") => "technical",
        Some("literal") => "literal",
        _ => "natural",
    }
}

fn ai_backend_fingerprint(settings: &plume_core::AppSettings) -> String {
    let (effective_ai, temp_override) = settings
        .ai
        .resolved_for_scenario(AiScenario::Translation);
    let temp_tag = temp_override
        .map(|t| format!("t{:.2}", t))
        .unwrap_or_else(|| "td".to_owned());
    match effective_ai.backend {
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
    }
}

fn fnv1a64(input: &str) -> u64 {
    let mut hash: u64 = 0xcbf2_9ce4_8422_2325;
    for byte in input.as_bytes() {
        hash ^= u64::from(*byte);
        hash = hash.wrapping_mul(0x0000_0100_0000_01b3);
    }
    hash
}

fn glossary_fingerprint(glossary: &[TranslationGlossaryItem]) -> String {
    let mut canonical: Vec<String> = glossary
        .iter()
        .filter_map(|item| {
            let src = item.source.trim();
            if src.is_empty() {
                return None;
            }
            let target = item.target.as_deref().map(str::trim).unwrap_or("");
            let note = item.note.as_deref().map(str::trim).unwrap_or("");
            Some(format!(
                "{}|{}|{}|{}",
                src.to_ascii_lowercase(),
                if item.preserve_original { "1" } else { "0" },
                target,
                note
            ))
        })
        .collect();
    if canonical.is_empty() {
        return "none".to_owned();
    }
    canonical.sort();
    format!("{:016x}", fnv1a64(&canonical.join("\n")))
}

fn build_translate_stream_cache_key(
    message_id: &MessageId,
    subject: &str,
    body: &str,
    target_language: &str,
    tone: &str,
    glossary: &[TranslationGlossaryItem],
    backend_fp: &str,
) -> String {
    let content_hash = fnv1a64(&format!("{subject}\n---\n{body}"));
    let g_fp = glossary_fingerprint(glossary);
    format!(
        "ai.translate_stream:{}:{content_hash:016x}:{target_language}:{tone}:{g_fp}:{backend_fp}",
        message_id.0
    )
}

fn build_demo_translation_reasoning(
    target_language: &str,
    tone: &str,
    glossary: &[TranslationGlossaryItem],
) -> String {
    let is_zh = target_language.to_ascii_lowercase().starts_with("zh");
    let active_terms: Vec<&str> = glossary
        .iter()
        .map(|g| g.source.trim())
        .filter(|s| !s.is_empty())
        .collect();
    let sample: Vec<&str> = active_terms.iter().copied().take(3).collect();

    if is_zh {
        let tone_label = match tone {
            "formal" => "正式商务",
            "technical" => "专业技术",
            "literal" => "忠实直译",
            _ => "自然地道",
        };
        let glossary_step = if active_terms.is_empty() {
            "2. 未配置强制术语规则，自动保留品牌名、数值、日期与链接原文。".to_owned()
        } else {
            format!(
                "2. 已锁定 {} 条术语词库约束（如：{}），逐段校验原词保留与指定译法。",
                active_terms.len(),
                sample.join("、")
            )
        };
        format!(
            "1. 识别目标语言（{target_language}）并选定「{tone_label}」语域风格。\n{glossary_step}\n3. 严格对齐 SUBJECT 与 [SEG N] 段落边界，开始流式输出译文。"
        )
    } else {
        let tone_label = match tone {
            "formal" => "formal business",
            "technical" => "technical engineering",
            "literal" => "faithful literal",
            _ => "natural idiomatic",
        };
        let glossary_step = if active_terms.is_empty() {
            "2. No custom glossary overrides active; preserving brands, numbers, dates, and URLs verbatim.".to_owned()
        } else {
            format!(
                "2. Locking {} glossary rule(s) (e.g. {}) to verify exact preservation and target mappings.",
                active_terms.len(),
                sample.join(", ")
            )
        };
        format!(
            "1. Targeting {target_language} with a {tone_label} register.\n{glossary_step}\n3. Preserving SUBJECT and [SEG N] segment boundaries before streaming output."
        )
    }
}

fn split_demo_reasoning_steps(reasoning: &str) -> Vec<String> {
    let lines: Vec<&str> = reasoning.lines().filter(|l| !l.trim().is_empty()).collect();
    let last = lines.len().saturating_sub(1);
    lines
        .into_iter()
        .enumerate()
        .map(|(i, line)| if i < last { format!("{line}\n") } else { line.to_owned() })
        .collect()
}

fn build_demo_streaming_translation(
    subject: &str,
    body: &str,
    target_language: &str,
    tone: &str,
    glossary: &[TranslationGlossaryItem],
) -> (String, String, String) {
    let is_zh = target_language.to_ascii_lowercase().starts_with("zh");
    let tone_tag = match (is_zh, tone) {
        (true, "formal") => "[商务译文]",
        (true, "technical") => "[技术译文]",
        (true, "literal") => "[直译]",
        (true, _) => "[译文]",
        (false, "formal") => "[Formal]",
        (false, "technical") => "[Technical]",
        (false, "literal") => "[Literal]",
        (false, _) => "[Translated]",
    };

    let trimmed_subject = subject.trim();
    let translated_subject = if trimmed_subject.is_empty() {
        String::new()
    } else {
        let applied = apply_demo_glossary(trimmed_subject, glossary);
        format!("{tone_tag} {applied}")
    };

    let has_seg_markers = body.contains("[SEG 0]") || body.contains("[SEG ");
    let translated_body = if has_seg_markers {
        body.lines()
            .map(|line| {
                let trimmed = line.trim();
                if let Some((marker, rest)) = split_seg_line(trimmed) {
                    let applied = apply_demo_glossary(rest, glossary);
                    format!("{marker} {tone_tag} {applied}")
                } else if trimmed.is_empty() {
                    String::new()
                } else {
                    let applied = apply_demo_glossary(trimmed, glossary);
                    format!("{tone_tag} {applied}")
                }
            })
            .collect::<Vec<_>>()
            .join("\n")
    } else if body.trim().is_empty() {
        String::new()
    } else {
        let applied = apply_demo_glossary(body.trim(), glossary);
        format!("{tone_tag} {applied}")
    };

    let stream_payload = if !translated_subject.is_empty() {
        if translated_body.is_empty() {
            format!("SUBJECT: {translated_subject}")
        } else {
            format!("SUBJECT: {translated_subject}\n{translated_body}")
        }
    } else {
        translated_body.clone()
    };

    (translated_subject, translated_body, stream_payload)
}

fn split_seg_line(line: &str) -> Option<(&str, &str)> {
    if !line.starts_with("[SEG ") {
        return None;
    }
    let close_idx = line.find(']')?;
    let marker = &line[..=close_idx];
    let rest = line[close_idx + 1..].trim();
    Some((marker, rest))
}

pub(super) fn apply_demo_glossary(input: &str, glossary: &[TranslationGlossaryItem]) -> String {
    let mut out = input.to_owned();
    for item in glossary {
        let source = item.source.trim();
        if source.is_empty() {
            continue;
        }
        let replacement = if item.preserve_original {
            source
        } else {
            match item
                .target
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
            {
                Some(t) => t,
                None => source,
            }
        };
        out = replace_case_insensitive(&out, source, replacement);
    }
    out
}

fn replace_case_insensitive(haystack: &str, needle: &str, replacement: &str) -> String {
    let needle_lower = needle.to_ascii_lowercase();
    if needle_lower.is_empty() {
        return haystack.to_owned();
    }
    let haystack_lower = haystack.to_ascii_lowercase();
    // Only perform byte-indexed case-insensitive scan when lengths match (ASCII-safe);
    // otherwise fall back to exact string replacement so non-ASCII indices never panic.
    if haystack_lower.len() != haystack.len() || needle_lower.len() != needle.len() {
        return haystack.replace(needle, replacement);
    }

    let mut result = String::with_capacity(haystack.len());
    let mut cursor = 0usize;
    while let Some(pos) = haystack_lower[cursor..].find(&needle_lower) {
        let abs = cursor + pos;
        result.push_str(&haystack[cursor..abs]);
        result.push_str(replacement);
        cursor = abs + needle_lower.len();
    }
    result.push_str(&haystack[cursor..]);
    result
}
