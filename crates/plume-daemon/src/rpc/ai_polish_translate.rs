use super::ai_resilience::resolve_fallback_api_key;
use super::ai_stream::{chunk_text_for_demo, is_cjk_output, resolve_stream_id};
use super::{DEMO_AI_POLISH_CHUNK_DELAY_MS, map_store_err, parse_params};
use crate::{ActiveAiStream, DaemonState};
use plume_ai::AiClient;
use plume_core::{AiScenario, MessageId};
use plume_protocol::{
    AiCancelStreamParams, AiCancelStreamResult, AiCompleteTextParams, AiCompleteTextResult,
    AiDraftReplyResult, AiPolishTextStreamParams, AiPolishTextStreamResult, AiTranslateResult,
    DaemonEvent, ERR_INTERNAL, ERR_INVALID_PARAMS, RpcResponse, TranslationGlossaryParam,
};
use serde_json::Value;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

pub(super) async fn dispatch(
    state: &Arc<DaemonState>,
    id: String,
    method: &str,
    params: Value,
) -> RpcResponse {
    match method {
        "translation.cache_get" => {
            #[derive(serde::Deserialize)]
            struct Params {
                key: String,
            }
            let p: Params = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let trimmed = p.key.trim();
            if trimmed.is_empty() {
                return RpcResponse::ok(id, serde_json::json!({ "content_json": Value::Null }));
            }
            let cache_key = format!("tr:{trimmed}");
            match state.store.get_ai_cache(cache_key).await {
                Ok(content_json) => {
                    RpcResponse::ok(id, serde_json::json!({ "content_json": content_json }))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "translation.cache_set" => {
            #[derive(serde::Deserialize)]
            struct Params {
                key: String,
                content_json: String,
            }
            let p: Params = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let trimmed = p.key.trim();
            if trimmed.is_empty() {
                return RpcResponse::err(id, ERR_INVALID_PARAMS, "key must not be empty");
            }
            let cache_key = format!("tr:{trimmed}");
            match state
                .store
                .set_ai_cache(cache_key, "email_translation".to_owned(), p.content_json)
                .await
            {
                Ok(()) => RpcResponse::ok(id, serde_json::json!({ "ok": true })),
                Err(e) => map_store_err(&id, e),
            }
        }
        _ => unreachable!("unexpected rpc method routed to submodule: {method}"),
    }
}

pub(super) async fn handle_ai_polish_text_stream(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiPolishTextStreamParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let should_polish_subject = p.include_subject && !p.subject.trim().is_empty();
    if p.body.trim().is_empty() && !should_polish_subject {
        return RpcResponse::err(
            id,
            ERR_INVALID_PARAMS,
            "Draft body or subject is empty; nothing to polish.",
        );
    }

    let stream_id = resolve_stream_id(p.stream_id);
    let settings = state.store.get_settings().await.unwrap_or_default();
    let msg_marker = MessageId("compose:polish".to_owned());

    if settings.ai.enabled {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let fallback_key = resolve_fallback_api_key(state, &settings.ai);
        let client = match AiClient::for_scenario(&settings.ai, api_key, AiScenario::Compose) {
            Ok(c) => c.with_fallback_key(fallback_key),
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };

        let st_bg = Arc::clone(state);
        let sid_bg = stream_id.clone();
        let mid_bg = msg_marker.clone();
        let subject = p.subject.clone();
        let body = p.body.clone();
        let style = p.style.clone();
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
            let res = client
                .polish_text_stream(
                    &subject,
                    &body,
                    &style,
                    should_polish_subject,
                    move |delta| {
                        if canceled_delta.load(Ordering::Relaxed) {
                            return;
                        }
                        let _ = events_tx.send(DaemonEvent::AiStreamDelta {
                            stream_id: sid_delta.clone(),
                            message_id: mid_delta.clone(),
                            kind: "polish_text".to_owned(),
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
                Ok((polished_subject, polished_body)) => {
                    let val = serde_json::to_value(AiDraftReplyResult {
                        subject: polished_subject,
                        body: polished_body,
                    })
                    .unwrap_or(Value::Null);
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamCompleted {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "polish_text".to_owned(),
                        result: val,
                    });
                }
                Err(err) => {
                    let _ = st_bg.events_tx.send(DaemonEvent::AiStreamError {
                        stream_id: sid_bg,
                        message_id: mid_bg,
                        kind: "polish_text".to_owned(),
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
                kind: "polish_text".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return RpcResponse::ok(
            id,
            serde_json::to_value(AiPolishTextStreamResult { stream_id }).unwrap_or(Value::Null),
        );
    }

    if state.config.demo_mode {
        let is_cjk = is_cjk_output(None, &p.subject, &p.body);
        let style_key = p.style.trim().to_ascii_lowercase();
        let (demo_subject, demo_body) = demo_polished_draft(
            &p.subject,
            &p.body,
            &style_key,
            should_polish_subject,
            is_cjk,
        );
        let stream_payload = if should_polish_subject && !demo_subject.trim().is_empty() {
            format!("SUBJECT: {demo_subject}\n---\n{demo_body}")
        } else {
            demo_body.clone()
        };
        let chunks = chunk_text_for_demo(&stream_payload, 12);

        let st_bg = Arc::clone(state);
        let sid_bg = stream_id.clone();
        let mid_bg = msg_marker.clone();
        let subj_bg = demo_subject.clone();
        let body_bg = demo_body.clone();
        let run_id = crate::next_ai_stream_run_id();
        let canceled = Arc::new(AtomicBool::new(false));
        let canceled_bg = Arc::clone(&canceled);
        let mut streams = state.active_ai_streams.lock().await;
        if let Some(prev) = streams.remove(&stream_id) {
            prev.canceled.store(true, Ordering::Relaxed);
            prev.abort_handle.abort();
        }
        let handle = tokio::spawn(async move {
            for delta in chunks {
                if canceled_bg.load(Ordering::Relaxed) {
                    return;
                }
                let _ = st_bg.events_tx.send(DaemonEvent::AiStreamDelta {
                    stream_id: sid_bg.clone(),
                    message_id: mid_bg.clone(),
                    kind: "polish_text".to_owned(),
                    delta,
                });
                tokio::time::sleep(std::time::Duration::from_millis(
                    DEMO_AI_POLISH_CHUNK_DELAY_MS,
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
                kind: "polish_text".to_owned(),
                result: serde_json::to_value(AiDraftReplyResult {
                    subject: subj_bg,
                    body: body_bg,
                })
                .unwrap_or(Value::Null),
            });
        });
        streams.insert(
            stream_id.clone(),
            ActiveAiStream {
                run_id,
                message_id: msg_marker,
                kind: "polish_text".to_owned(),
                canceled,
                abort_handle: handle.abort_handle(),
            },
        );
        drop(streams);

        return RpcResponse::ok(
            id,
            serde_json::to_value(AiPolishTextStreamResult { stream_id }).unwrap_or(Value::Null),
        );
    }

    RpcResponse::err(
        id,
        ERR_INVALID_PARAMS,
        "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
    )
}

fn demo_polished_draft(
    subject: &str,
    body: &str,
    style: &str,
    include_subject: bool,
    is_cjk: bool,
) -> (String, String) {
    let trimmed_subj = subject.trim();
    let trimmed_body = body.trim();
    if is_cjk {
        let polished_subj = if !include_subject || trimmed_subj.is_empty() {
            trimmed_subj.to_owned()
        } else {
            match style {
                "professional" => format!("【时间确认】{trimmed_subj}"),
                "concise" => trimmed_subj
                    .replace("关于", "")
                    .replace("的时间确认", "时间确认"),
                "polite" => format!("烦请确认：{trimmed_subj}"),
                _ => trimmed_subj.to_owned(),
            }
        };
        let polished_body = match style {
            "professional" => "Alex 您好：\n\n感谢您昨日在电话中同步最新进展。我们已完成下周二上午 10:00 产品发布评审会的议程整理，并附上最终版测试清单供会前查阅。\n\n如上述时间方便，烦请回复确认；若需调整至周三下午，我们也可随时配合协调。\n\n顺颂商祺，\nJiabin".to_owned(),
            "concise" => "Alex 你好：\n\n下周二上午 10:00 产品发布评审议程与最终测试清单已备好。请确认该时间是否合适；如需改期至周三下午请告知。\n\n祝好，\nJiabin".to_owned(),
            "polite" => "Alex 你好：\n\n非常感谢昨天电话中的细致同步！这边已整理好下周二上午 10:00 的产品发布评审议程，并随信附上最终版测试清单。\n\n不知道这个时间你是否方便？如果周三下午更合适，我们也可以灵活配合调整，辛苦回复告知即可。\n\n祝好，\nJiabin".to_owned(),
            _ => {
                if trimmed_body.contains("10:00") {
                    "Alex 你好，\n\n感谢昨天电话同步最新进展。下周二上午 10:00 的产品发布评审议程已整理完毕，随信附上最终版测试清单。\n\n如该时间方便，请回复确认；若需改至周三下午，我们也可配合调整。\n\n祝好，\nJiabin".to_owned()
                } else {
                    format!("{trimmed_body}\n\n（已完成表达润色，保留原有核心信息。）")
                }
            }
        };
        (polished_subj, polished_body)
    } else {
        let polished_subj = if !include_subject || trimmed_subj.is_empty() {
            trimmed_subj.to_owned()
        } else {
            match style {
                "professional" => format!("Confirmation: {trimmed_subj}"),
                "concise" => trimmed_subj.replace("Confirming ", ""),
                "polite" => format!("Quick check-in: {trimmed_subj}"),
                _ => trimmed_subj.to_owned(),
            }
        };
        let polished_body = match style {
            "professional" => "Hi Alex,\n\nThank you for the update on yesterday's call. We have finalized the agenda for Tuesday's 10:00 AM product launch review and attached the final release checklist for your review.\n\nPlease confirm if this slot works for you, or let us know if Wednesday afternoon would be preferable.\n\nBest regards,\nJiabin".to_owned(),
            "concise" => "Hi Alex,\n\nTuesday's 10:00 AM launch review agenda and final release checklist are ready. Please confirm if this time works, or let me know if Wednesday afternoon is better.\n\nBest,\nJiabin".to_owned(),
            "polite" => "Hi Alex,\n\nThanks so much for walking us through the latest progress yesterday! We've put together the agenda for Tuesday's 10:00 AM product launch review along with the final release checklist.\n\nWould that time still work on your end? If Wednesday afternoon is easier for you, we're happy to shift things around.\n\nWarm regards,\nJiabin".to_owned(),
            _ => {
                if trimmed_body.contains("10:00") {
                    "Hi Alex,\n\nThanks for the update on yesterday's call. We've finalized the agenda for Tuesday's 10:00 AM product launch review and included the final release checklist.\n\nPlease let us know if that time works for you, or if Wednesday afternoon would be better.\n\nBest regards,\nJiabin".to_owned()
                } else {
                    trimmed_body.to_owned()
                }
            }
        };
        (polished_subj, polished_body)
    }
}

pub(super) async fn handle_ai_cancel_stream(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiCancelStreamParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let removed = {
        let mut streams = state.active_ai_streams.lock().await;
        streams.remove(&p.stream_id)
    };
    if let Some(active) = removed {
        active.canceled.store(true, Ordering::Relaxed);
        active.abort_handle.abort();
        let _ = state.events_tx.send(DaemonEvent::AiStreamError {
            stream_id: p.stream_id,
            message_id: active.message_id,
            kind: active.kind,
            error: "Canceled".to_owned(),
            canceled: true,
        });
        RpcResponse::ok(
            id,
            serde_json::to_value(AiCancelStreamResult { canceled: true }).unwrap_or(Value::Null),
        )
    } else {
        RpcResponse::ok(
            id,
            serde_json::to_value(AiCancelStreamResult { canceled: false }).unwrap_or(Value::Null),
        )
    }
}

#[derive(serde::Deserialize)]
#[serde(deny_unknown_fields)]
struct AiTranslateTextParams {
    #[serde(default)]
    subject: String,
    body: String,
    #[serde(default)]
    target_language: Option<String>,
    #[serde(default)]
    tone: Option<String>,
    #[serde(default)]
    glossary: Vec<TranslationGlossaryParam>,
}

pub(super) async fn handle_ai_translate_text(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiTranslateTextParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let settings = state.store.get_settings().await.unwrap_or_default();
    let lang = p
        .target_language
        .filter(|s| !s.trim().is_empty())
        .unwrap_or_else(|| settings.ai.target_language.clone());

    if p.subject.trim().is_empty() && p.body.trim().is_empty() {
        return RpcResponse::ok(
            id,
            serde_json::to_value(AiTranslateResult {
                target_language: lang,
                translated_subject: String::new(),
                translated_body: String::new(),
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
        let combined_text = format!("{}\n{}", p.subject, p.body);
        let glossary_items =
            super::ai_glossary::merge_stored_glossary_for_text(state, &combined_text, p.glossary)
                .await;
        return match client
            .translate_with_options(&p.subject, &p.body, &lang, p.tone.as_deref(), &glossary_items)
            .await
        {
            Ok((translated_subject, translated_body)) => RpcResponse::ok(
                id,
                serde_json::to_value(AiTranslateResult {
                    target_language: lang,
                    translated_subject,
                    translated_body,
                })
                .unwrap_or(Value::Null),
            ),
            Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
    }

    if state.config.demo_mode {
        let prefix = demo_translation_prefix(&lang);
        let translated_subject = if p.subject.trim().is_empty() {
            String::new()
        } else {
            format!("{prefix} {}", p.subject)
        };
        let translated_body = if p.body.trim().is_empty() {
            String::new()
        } else if let Some(segmented) = demo_translate_segmented_body(&p.body, &lang) {
            segmented
        } else {
            format!("{prefix}\n{}", p.body)
        };
        return RpcResponse::ok(
            id,
            serde_json::to_value(AiTranslateResult {
                target_language: lang,
                translated_subject,
                translated_body,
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

pub(super) async fn handle_ai_complete_text(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiCompleteTextParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    if p.prompt.trim().is_empty() {
        return RpcResponse::ok(
            id,
            serde_json::to_value(AiCompleteTextResult {
                text: String::new(),
            })
            .unwrap_or(Value::Null),
        );
    }

    let settings = state.store.get_settings().await.unwrap_or_default();
    if !settings.ai.enabled {
        return RpcResponse::err(
            id,
            ERR_INVALID_PARAMS,
            "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
        );
    }

    let api_key = settings
        .ai
        .api_key_vault_id
        .as_deref()
        .and_then(|k| state.vault.get(k).ok());
    let fallback_key = resolve_fallback_api_key(state, &settings.ai);
    let scenario = p.scenario.unwrap_or(AiScenario::Analysis);
    let client = match AiClient::for_scenario(&settings.ai, api_key, scenario) {
        Ok(c) => c.with_fallback_key(fallback_key),
        Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
    };
    let glossary_items: Vec<plume_ai::TranslationGlossaryItem> = p
        .glossary
        .into_iter()
        .filter(|g| !g.source.trim().is_empty())
        .map(|g| plume_ai::TranslationGlossaryItem {
            source: g.source,
            target: g.target,
            preserve_original: g.preserve_original,
            note: g.note,
        })
        .collect();

    match client
        .complete_text(
            p.system.as_deref(),
            &p.prompt,
            p.output_language.as_deref(),
            p.response_format.as_deref(),
            &glossary_items,
        )
        .await
    {
        Ok(text) => RpcResponse::ok(
            id,
            serde_json::to_value(AiCompleteTextResult { text }).unwrap_or(Value::Null),
        ),
        Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
    }
}

fn demo_translation_prefix(target_language: &str) -> &'static str {
    let norm = target_language.trim().to_ascii_lowercase();
    if norm.starts_with("zh") {
        "[译文]"
    } else if norm.starts_with("ja") {
        "[翻訳]"
    } else if norm.starts_with("ko") {
        "[번역]"
    } else if norm.starts_with("fr") {
        "[Traduction]"
    } else if norm.starts_with("de") {
        "[Übersetzung]"
    } else if norm.starts_with("es") {
        "[Traducción]"
    } else {
        "[Translated]"
    }
}

fn parse_seg_marker_line(line: &str) -> Option<(usize, &str)> {
    let trimmed = line.trim_start();
    let rest = trimmed
        .strip_prefix("[SEG ")
        .or_else(|| trimmed.strip_prefix("[seg "))?;
    let end_bracket = rest.find(']')?;
    let idx_str = rest[..end_bracket].trim();
    if idx_str.is_empty() || !idx_str.chars().all(|c| c.is_ascii_digit()) {
        return None;
    }
    let idx = idx_str.parse::<usize>().ok()?;
    let remainder = rest[end_bracket + 1..].trim();
    Some((idx, remainder))
}

fn demo_translate_segmented_body(body: &str, target_language: &str) -> Option<String> {
    if !body.contains("[SEG ") && !body.contains("[seg ") {
        return None;
    }
    let mut segments: Vec<(usize, Vec<String>)> = Vec::new();
    for line in body.lines() {
        if let Some((idx, remainder)) = parse_seg_marker_line(line) {
            let mut lines = Vec::new();
            if !remainder.is_empty() {
                lines.push(remainder.to_owned());
            }
            segments.push((idx, lines));
        } else if let Some((_, lines)) = segments.last_mut() {
            lines.push(line.to_owned());
        }
    }
    if segments.is_empty() {
        return None;
    }
    let prefix = demo_translation_prefix(target_language);
    let mut out = Vec::with_capacity(segments.len());
    for (idx, lines) in segments {
        let joined = lines.join("\n").trim().to_owned();
        if joined.is_empty() {
            out.push(format!("[SEG {idx}]\n"));
        } else {
            out.push(format!("[SEG {idx}]\n{prefix} {joined}"));
        }
    }
    Some(out.join("\n\n"))
}
