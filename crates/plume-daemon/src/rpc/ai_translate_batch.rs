#![forbid(unsafe_code)]

use std::collections::HashSet;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

use plume_ai::{AiClient, TranslationGlossaryItem};
use plume_core::{AiScenario, MessageId};
use plume_protocol::{
    AiTranslateBatchStreamParams, AiTranslateBatchStreamResult, BatchTranslateRowInput,
    BatchTranslatedRowItem, DaemonEvent, ERR_INTERNAL, ERR_INVALID_PARAMS, RpcResponse,
};
use serde::Serialize;
use serde_json::{Value, json};

use super::ai_glossary::merge_stored_glossary_for_text;
use super::ai_resilience::resolve_fallback_api_key;
use super::ai_stream::resolve_stream_id;
use super::ai_translate_stream::{apply_demo_glossary, normalize_tone};
use super::{ok_serialized, parse_params};
use crate::{ActiveAiStream, DaemonState};

const MAX_BATCH_ITEMS: usize = 24;
const BATCH_CHUNK_SIZE: usize = 6;
const BATCH_MARKER: &str = "translate_batch";
const LIST_ROW_CACHE_KIND: &str = "email_translation";
const DEMO_BATCH_ITEM_DELAY_MS: u64 = if cfg!(test) { 2 } else { 45 };

#[derive(Serialize)]
struct PersistedListRowTranslation<'a> {
    #[serde(rename = "messageId")]
    message_id: &'a str,
    #[serde(rename = "targetLanguage")]
    target_language: &'a str,
    #[serde(rename = "sourceLanguageCode", skip_serializing_if = "Option::is_none")]
    source_language_code: Option<&'a str>,
    #[serde(rename = "translatedSubject")]
    translated_subject: &'a str,
    #[serde(rename = "translatedSnippet")]
    translated_snippet: &'a str,
}

struct BatchStreamJob {
    stream_id: String,
    target_language: String,
    tone: String,
    uncached_items: Vec<BatchTranslateRowInput>,
    glossary: Vec<TranslationGlossaryItem>,
    initial_completed: u32,
    total_count: u32,
}

#[derive(Clone, Copy)]
struct ChunkEmitCtx<'a> {
    state: &'a Arc<DaemonState>,
    stream_id: &'a str,
    message_id: &'a MessageId,
    target_language: &'a str,
    total_count: u32,
    canceled: &'a Arc<AtomicBool>,
}

pub(super) async fn handle_ai_translate_batch_stream(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiTranslateBatchStreamParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };

    let settings = state.store.get_settings().await.unwrap_or_default();
    let stream_id = resolve_stream_id(p.stream_id);
    let raw_target = p
        .target_language
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or(settings.ai.target_language.as_str());
    let target_language = canonical_target_language(raw_target);
    let tone = normalize_tone(p.tone.as_deref());
    let items = sanitize_batch_inputs(p.items);
    let total_count = items.len() as u32;
    let is_demo = !settings.ai.enabled && state.config.demo_mode;

    if items.is_empty() {
        return batch_ack(id, stream_id, target_language, Vec::new(), 0, 0, is_demo);
    }

    let mut cached_items: Vec<BatchTranslatedRowItem> = Vec::new();
    let mut uncached_items: Vec<BatchTranslateRowInput> = Vec::new();
    if !p.force_refresh {
        let keys: Vec<String> = items
            .iter()
            .map(|item| list_row_cache_key(&item.message_id, &target_language))
            .collect();
        let cached_map = state.store.get_ai_cache_batch(keys).await.unwrap_or_default();
        for item in items {
            let key = list_row_cache_key(&item.message_id, &target_language);
            let next_completed = (cached_items.len() + 1) as u32;
            if let Some(raw_json) = cached_map.get(&key)
                && let Some(parsed) =
                    parse_cached_row(raw_json, &item, &target_language, next_completed, total_count)
            {
                cached_items.push(parsed);
                continue;
            }
            uncached_items.push(item);
        }
    } else {
        uncached_items = items;
    }

    let pending_count = uncached_items.len() as u32;
    if uncached_items.is_empty() {
        return batch_ack(id, stream_id, target_language, cached_items, 0, total_count, is_demo);
    }

    let combined_text = uncached_items
        .iter()
        .map(|row| format!("{}\n{}", row.subject, row.snippet))
        .collect::<Vec<_>>()
        .join("\n");
    let glossary = merge_stored_glossary_for_text(state, &combined_text, p.glossary).await;
    let job = BatchStreamJob {
        stream_id: stream_id.clone(),
        target_language: target_language.clone(),
        tone: tone.to_owned(),
        uncached_items,
        glossary,
        initial_completed: cached_items.len() as u32,
        total_count,
    };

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
        spawn_batch_stream(state, Some(client), job).await;
        return batch_ack(id, stream_id, target_language, cached_items, pending_count, total_count, false);
    }

    if state.config.demo_mode {
        spawn_batch_stream(state, None, job).await;
        return batch_ack(id, stream_id, target_language, cached_items, pending_count, total_count, true);
    }

    RpcResponse::err(
        id,
        ERR_INVALID_PARAMS,
        "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
    )
}

fn batch_ack(
    id: &str,
    stream_id: String,
    target_language: String,
    cached_items: Vec<BatchTranslatedRowItem>,
    pending_count: u32,
    total_count: u32,
    is_demo: bool,
) -> RpcResponse {
    ok_serialized(id, AiTranslateBatchStreamResult {
        stream_id, target_language, cached_items, pending_count, total_count, is_demo,
    })
}

async fn spawn_batch_stream(state: &Arc<DaemonState>, live_client: Option<AiClient>, job: BatchStreamJob) {
    let stream_id = job.stream_id.clone();
    let st_bg = Arc::clone(state);
    let msg_marker = MessageId(BATCH_MARKER.to_owned());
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
        match live_client {
            Some(client) => run_live_job(st_bg, client, job, mid_bg, run_id, canceled_bg).await,
            None => run_demo_job(st_bg, job, mid_bg, run_id, canceled_bg).await,
        }
    });

    streams.insert(stream_id, ActiveAiStream {
        run_id, message_id: msg_marker, kind: BATCH_MARKER.to_owned(), canceled, abort_handle: handle.abort_handle(),
    });
}

async fn run_live_job(
    state: Arc<DaemonState>,
    client: AiClient,
    job: BatchStreamJob,
    mid: MessageId,
    run_id: u64,
    canceled: Arc<AtomicBool>,
) {
    let BatchStreamJob { stream_id, target_language, tone, uncached_items, glossary, initial_completed, total_count } = job;
    let mut completed_count = initial_completed;

    for chunk in uncached_items.chunks(BATCH_CHUNK_SIZE) {
        if canceled.load(Ordering::Relaxed) {
            return;
        }
        let system_prompt = build_batch_system_prompt(&target_language, &tone, &glossary, chunk.len());
        let user_prompt = build_batch_user_prompt(chunk);
        let mut parser = IncrementalSegParser::new();
        let mut emitted_indices: HashSet<usize> = HashSet::new();
        let ctx = ChunkEmitCtx {
            state: &state, stream_id: &stream_id, message_id: &mid, target_language: &target_language, total_count, canceled: &canceled,
        };

        let stream_res = run_chunk_stream(&client, &system_prompt, &user_prompt, ctx, chunk, &mut parser, &mut emitted_indices, &mut completed_count).await;
        if canceled.load(Ordering::Relaxed) {
            return;
        }

        let effective_res = match stream_res {
            Ok(text) => Ok(text),
            Err(primary_err) if emitted_indices.is_empty() => match client.build_fallback_client() {
                Ok(Some(fb_client)) => {
                    parser.clear();
                    run_chunk_stream(&fb_client, &system_prompt, &user_prompt, ctx, chunk, &mut parser, &mut emitted_indices, &mut completed_count).await
                }
                _ => Err(primary_err),
            },
            Err(err) => Err(err),
        };
        if canceled.load(Ordering::Relaxed) {
            return;
        }

        if let Err(err) = effective_res {
            if release_active_stream(&state, &stream_id, run_id, &canceled).await {
                let _ = state.events_tx.send(DaemonEvent::AiStreamError {
                    stream_id, message_id: mid, kind: BATCH_MARKER.to_owned(), error: err.to_string(), canceled: false,
                });
            }
            return;
        }

        let mut batch_persist: Vec<(String, String, String)> = Vec::new();
        for (seg_idx, block_body) in parser.finish() {
            if seg_idx < chunk.len() && emitted_indices.insert(seg_idx) {
                let row = &chunk[seg_idx];
                let (subj, snip) = parse_segment_fields(&block_body, &row.subject, &row.snippet);
                completed_count = completed_count.saturating_add(1).min(total_count);
                let item = make_row_item(row, &target_language, subj, snip, completed_count, total_count);
                if let Some(entry) = make_cache_entry(&item) {
                    batch_persist.push(entry);
                }
                emit_batch_item(&state, &stream_id, &mid, &item);
            }
        }
        for (seg_idx, row) in chunk.iter().enumerate() {
            if emitted_indices.insert(seg_idx) {
                completed_count = completed_count.saturating_add(1).min(total_count);
                let item = make_row_item(row, &target_language, normalize_single_line(&row.subject), normalize_single_line(&row.snippet), completed_count, total_count);
                emit_batch_item(&state, &stream_id, &mid, &item);
            }
        }
        if !batch_persist.is_empty() {
            let _ = state.store.set_ai_cache_batch(batch_persist).await;
        }
    }

    if release_active_stream(&state, &stream_id, run_id, &canceled).await {
        let _ = state.events_tx.send(DaemonEvent::AiStreamCompleted {
            stream_id, message_id: mid, kind: BATCH_MARKER.to_owned(),
            result: json!({ "completed_count": completed_count, "total_count": total_count }),
        });
    }
}

async fn run_demo_job(state: Arc<DaemonState>, job: BatchStreamJob, mid: MessageId, run_id: u64, canceled: Arc<AtomicBool>) {
    let BatchStreamJob { stream_id, target_language, tone, uncached_items, glossary, initial_completed, total_count } = job;
    let mut completed_count = initial_completed;

    for row in &uncached_items {
        if canceled.load(Ordering::Relaxed) {
            return;
        }
        tokio::time::sleep(std::time::Duration::from_millis(DEMO_BATCH_ITEM_DELAY_MS)).await;
        if canceled.load(Ordering::Relaxed) {
            return;
        }
        let (subj, snip) = build_demo_row_translation(row, &target_language, &tone, &glossary);
        completed_count = completed_count.saturating_add(1).min(total_count);
        let item = make_row_item(row, &target_language, subj, snip, completed_count, total_count);
        if let Some((cache_key, kind, json_str)) = make_cache_entry(&item) {
            let _ = state.store.set_ai_cache(cache_key, kind, json_str).await;
        }
        emit_batch_item(&state, &stream_id, &mid, &item);
    }

    if release_active_stream(&state, &stream_id, run_id, &canceled).await {
        let _ = state.events_tx.send(DaemonEvent::AiStreamCompleted {
            stream_id, message_id: mid, kind: BATCH_MARKER.to_owned(),
            result: json!({ "completed_count": completed_count, "total_count": total_count }),
        });
    }
}

#[allow(clippy::too_many_arguments)]
async fn run_chunk_stream(
    client: &AiClient,
    system_prompt: &str,
    user_prompt: &str,
    ctx: ChunkEmitCtx<'_>,
    chunk: &[BatchTranslateRowInput],
    parser: &mut IncrementalSegParser,
    emitted_indices: &mut HashSet<usize>,
    completed_count: &mut u32,
) -> plume_core::Result<String> {
    client
        .complete_stream(system_prompt, user_prompt, |delta| {
            if ctx.canceled.load(Ordering::Relaxed) || delta.is_empty() {
                return;
            }
            parser.push_delta(&delta);
            for (seg_idx, block_body) in parser.drain_completed() {
                if seg_idx >= chunk.len() || !emitted_indices.insert(seg_idx) {
                    continue;
                }
                let row = &chunk[seg_idx];
                let (subj, snip) = parse_segment_fields(&block_body, &row.subject, &row.snippet);
                *completed_count = completed_count.saturating_add(1).min(ctx.total_count);
                let item =
                    make_row_item(row, ctx.target_language, subj, snip, *completed_count, ctx.total_count);
                if let Some((cache_key, kind, json_str)) = make_cache_entry(&item) {
                    let store = ctx.state.store.clone();
                    tokio::spawn(async move {
                        let _ = store.set_ai_cache(cache_key, kind, json_str).await;
                    });
                }
                emit_batch_item(ctx.state, ctx.stream_id, ctx.message_id, &item);
            }
        })
        .await
}

fn make_row_item(
    row: &BatchTranslateRowInput,
    target_language: &str,
    translated_subject: String,
    translated_snippet: String,
    completed_count: u32,
    total_count: u32,
) -> BatchTranslatedRowItem {
    BatchTranslatedRowItem {
        message_id: row.message_id.clone(),
        target_language: target_language.to_owned(),
        source_language_code: row.source_language_code.clone(),
        translated_subject,
        translated_snippet,
        from_cache: false,
        completed_count,
        total_count,
    }
}

async fn release_active_stream(state: &Arc<DaemonState>, stream_id: &str, run_id: u64, canceled: &Arc<AtomicBool>) -> bool {
    if canceled.load(Ordering::Relaxed) {
        return false;
    }
    let still_active = {
        let mut guard = state.active_ai_streams.lock().await;
        if guard.get(stream_id).is_some_and(|e| e.run_id == run_id) {
            guard.remove(stream_id);
            true
        } else {
            false
        }
    };
    still_active && !canceled.load(Ordering::Relaxed)
}

fn emit_batch_item(state: &Arc<DaemonState>, stream_id: &str, mid: &MessageId, item: &BatchTranslatedRowItem) {
    if let Ok(delta) = serde_json::to_string(item) {
        let _ = state.events_tx.send(DaemonEvent::AiStreamDelta {
            stream_id: stream_id.to_owned(), message_id: mid.clone(), kind: "translate_batch_item".to_owned(), delta,
        });
    }
}

fn make_cache_entry(item: &BatchTranslatedRowItem) -> Option<(String, String, String)> {
    let payload = PersistedListRowTranslation {
        message_id: &item.message_id,
        target_language: &item.target_language,
        source_language_code: item.source_language_code.as_deref(),
        translated_subject: &item.translated_subject,
        translated_snippet: &item.translated_snippet,
    };
    let json_str = serde_json::to_string(&payload).ok()?;
    Some((list_row_cache_key(&item.message_id, &item.target_language), LIST_ROW_CACHE_KIND.to_owned(), json_str))
}

fn list_row_cache_key(message_id: &str, target_language: &str) -> String {
    format!("tr:list_row|{message_id}|{target_language}")
}

fn sanitize_batch_inputs(items: Vec<BatchTranslateRowInput>) -> Vec<BatchTranslateRowInput> {
    let mut out = Vec::with_capacity(items.len().min(MAX_BATCH_ITEMS));
    let mut seen: HashSet<String> = HashSet::new();
    for item in items {
        let message_id = item.message_id.trim().to_owned();
        if message_id.is_empty() || !seen.insert(message_id.clone()) {
            continue;
        }
        let subject = normalize_single_line(&item.subject);
        let snippet = normalize_single_line(&item.snippet);
        if subject.is_empty() && snippet.is_empty() {
            continue;
        }
        let source_language_code = item
            .source_language_code
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(ToOwned::to_owned);
        out.push(BatchTranslateRowInput { message_id, subject, snippet, source_language_code });
        if out.len() >= MAX_BATCH_ITEMS {
            break;
        }
    }
    out
}

fn canonical_target_language(raw: &str) -> String {
    let normalized = plume_store::ops::normalize_language_code(raw);
    if normalized == "unknown" || normalized == "zh-Hant" {
        "zh-Hans".to_owned()
    } else {
        normalized
    }
}

fn normalize_single_line(raw: &str) -> String {
    raw.split_whitespace().collect::<Vec<_>>().join(" ")
}

fn parse_cached_row(
    raw_json: &str,
    input: &BatchTranslateRowInput,
    target_language: &str,
    completed_count: u32,
    total_count: u32,
) -> Option<BatchTranslatedRowItem> {
    let val: Value = serde_json::from_str(raw_json).ok()?;
    let obj = val.as_object()?;
    let raw_subj = obj.get("translatedSubject").or_else(|| obj.get("translated_subject")).and_then(Value::as_str).map(str::trim).unwrap_or("");
    let raw_snip = obj.get("translatedSnippet").or_else(|| obj.get("translated_snippet")).and_then(Value::as_str).map(str::trim).unwrap_or("");
    if raw_subj.is_empty() && raw_snip.is_empty() {
        return None;
    }
    let source_language_code = obj
        .get("sourceLanguageCode")
        .or_else(|| obj.get("source_language_code"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(ToOwned::to_owned)
        .or_else(|| input.source_language_code.clone());
    Some(BatchTranslatedRowItem {
        message_id: input.message_id.clone(),
        target_language: target_language.to_owned(),
        source_language_code,
        translated_subject: if raw_subj.is_empty() { normalize_single_line(&input.subject) } else { raw_subj.to_owned() },
        translated_snippet: if raw_snip.is_empty() { normalize_single_line(&input.snippet) } else { raw_snip.to_owned() },
        from_cache: true,
        completed_count,
        total_count,
    })
}

fn build_batch_system_prompt(target_language: &str, tone: &str, glossary: &[TranslationGlossaryItem], count: usize) -> String {
    let lang_desc = match target_language {
        "zh-Hans" => "Simplified Chinese (zh-Hans)",
        "en" => "English",
        "ja" => "Japanese",
        "ko" => "Korean",
        "fr" => "French",
        "de" => "German",
        "es" => "Spanish",
        other => other,
    };
    let tone_rule = match tone {
        "formal" => "Formal business register: polished, concise, executive-ready phrasing.",
        "technical" => "Technical register: precise terminology; preserve API names, flags, and metrics.",
        "literal" => "Faithful literal translation closely following the original wording.",
        _ => "Natural, fluent, concise inbox-list translation.",
    };
    let last_idx = count.saturating_sub(1);
    let mut system = format!(
        "You are an expert bilingual email list translator. Translate each email subject and snippet into {lang_desc}.\n\
         Style & Tone: {tone_rule}\n\
         Preserve verification codes, numbers, dates, order IDs, URLs, and email addresses verbatim.\n\
         Output format (PLAIN TEXT ONLY — strictly NO JSON, NO markdown code fences, NO extra commentary):\n\
         For every item i from 0 to {last_idx} in exact ascending order, output:\n\
         [SEG i]\nSUBJECT: <single-line translated subject>\nSNIPPET: <single-line translated snippet>\n\
         Keep every [SEG i] header on its own line. Never merge, skip, or reorder items."
    );
    let glossary_lines: Vec<String> = glossary
        .iter()
        .filter_map(|item| {
            let src = item.source.trim();
            if src.is_empty() {
                return None;
            }
            let target = item.target.as_deref().map(str::trim).filter(|s| !s.is_empty());
            let mut rule = if item.preserve_original || target.is_none() {
                format!("- \"{src}\" => KEEP ORIGINAL VERBATIM")
            } else {
                let mapped = target?;
                format!("- \"{src}\" => MUST translate as \"{mapped}\"")
            };
            if let Some(note) = item.note.as_deref().map(str::trim).filter(|s| !s.is_empty()) {
                rule.push_str(&format!(" [{note}]"));
            }
            Some(rule)
        })
        .take(40)
        .collect();
    if !glossary_lines.is_empty() {
        system.push_str("\n\nSTRICT TERMINOLOGY GLOSSARY (follow without exception):\n");
        system.push_str(&glossary_lines.join("\n"));
    }
    system
}

fn build_batch_user_prompt(items: &[BatchTranslateRowInput]) -> String {
    items
        .iter()
        .enumerate()
        .map(|(idx, item)| format!("[SEG {idx}]\nSUBJECT: {}\nSNIPPET: {}", normalize_single_line(&item.subject), normalize_single_line(&item.snippet)))
        .collect::<Vec<_>>()
        .join("\n\n")
}

struct IncrementalSegParser {
    buffer: String,
}

impl IncrementalSegParser {
    fn new() -> Self { Self { buffer: String::new() } }
    fn clear(&mut self) { self.buffer.clear(); }
    fn push_delta(&mut self, delta: &str) { self.buffer.push_str(delta); }

    fn scan_markers(&self, require_newline: bool) -> Vec<(usize, usize, usize, String)> {
        let mut markers = Vec::new();
        let mut offset = 0usize;
        for line in self.buffer.split_inclusive('\n') {
            let line_end = offset + line.len();
            if (!require_newline || line.ends_with('\n'))
                && let Some((seg_idx, inline_rest)) = parse_seg_header_line(line.trim_end_matches(['\r', '\n']))
            {
                markers.push((offset, line_end, seg_idx, inline_rest.to_owned()));
            }
            offset = line_end;
        }
        markers
    }

    fn slice_body(&self, body_start: usize, body_end: usize, inline_rest: &str) -> String {
        let mut body = String::new();
        if !inline_rest.is_empty() {
            body.push_str(inline_rest);
            body.push('\n');
        }
        if body_start <= body_end {
            body.push_str(&self.buffer[body_start..body_end]);
        }
        body
    }

    fn drain_completed(&mut self) -> Vec<(usize, String)> {
        let markers = self.scan_markers(true);
        if markers.len() < 2 {
            return Vec::new();
        }
        let completed = markers
            .windows(2)
            .map(|pair| (pair[0].2, self.slice_body(pair[0].1, pair[1].0, &pair[0].3)))
            .collect();
        if let Some(last) = markers.last()
            && last.0 > 0
        {
            self.buffer.drain(..last.0);
        }
        completed
    }

    fn finish(self) -> Vec<(usize, String)> {
        if self.buffer.trim().is_empty() {
            return Vec::new();
        }
        let markers = self.scan_markers(false);
        markers
            .iter()
            .enumerate()
            .map(|(i, (_, body_start, seg_idx, inline_rest))| {
                let body_end = markers.get(i + 1).map(|m| m.0).unwrap_or(self.buffer.len());
                (*seg_idx, self.slice_body(*body_start, body_end, inline_rest))
            })
            .collect()
    }
}

fn parse_seg_header_line(line: &str) -> Option<(usize, &str)> {
    let trimmed = line.trim();
    let rest = trimmed.strip_prefix("[SEG ").or_else(|| trimmed.strip_prefix("[seg ")).or_else(|| trimmed.strip_prefix("[Seg "))?;
    let end_bracket = rest.find(']')?;
    let digits = rest[..end_bracket].trim();
    if digits.is_empty() || !digits.chars().all(|c| c.is_ascii_digit()) {
        return None;
    }
    Some((digits.parse::<usize>().ok()?, rest[end_bracket + 1..].trim()))
}

fn parse_segment_fields(block: &str, fallback_subject: &str, fallback_snippet: &str) -> (String, String) {
    let normalized = block.replace("\r\n", "\n").replace('\r', "\n");
    let mut subject: Option<String> = None;
    let mut snippet_parts: Vec<String> = Vec::new();
    let mut loose_lines: Vec<String> = Vec::new();
    let mut in_snippet = false;

    for raw_line in normalized.lines() {
        let trimmed = raw_line.trim();
        if trimmed.is_empty() || trimmed.starts_with("```") {
            continue;
        }
        if let Some(val) = strip_field_prefix(trimmed, &["SUBJECT:", "SUBJECT：", "Subject:", "主题:", "主题："]) {
            subject = Some(val.to_owned());
            in_snippet = false;
        } else if let Some(val) = strip_field_prefix(trimmed, &["SNIPPET:", "SNIPPET：", "Snippet:", "PREVIEW:", "摘要:", "摘要："]) {
            if !val.is_empty() {
                snippet_parts.push(val.to_owned());
            }
            in_snippet = true;
        } else if in_snippet {
            snippet_parts.push(trimmed.to_owned());
        } else {
            loose_lines.push(trimmed.to_owned());
        }
    }
    if subject.is_none() && snippet_parts.is_empty() && !loose_lines.is_empty() {
        subject = Some(loose_lines.remove(0));
        snippet_parts = loose_lines;
    }
    let resolved_subject = subject
        .map(|s| normalize_single_line(&s))
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| normalize_single_line(fallback_subject));
    let resolved_snippet = normalize_single_line(&snippet_parts.join(" "));
    (
        resolved_subject,
        if resolved_snippet.is_empty() { normalize_single_line(fallback_snippet) } else { resolved_snippet },
    )
}

fn strip_field_prefix<'a>(line: &'a str, prefixes: &[&str]) -> Option<&'a str> {
    prefixes.iter().find_map(|prefix| line.strip_prefix(prefix).map(str::trim))
}

fn build_demo_row_translation(
    row: &BatchTranslateRowInput,
    target_language: &str,
    tone: &str,
    glossary: &[TranslationGlossaryItem],
) -> (String, String) {
    if let Some((subj, snip)) = lookup_demo_fixture(&row.message_id, target_language) {
        return (apply_demo_glossary(subj, glossary), apply_demo_glossary(snip, glossary));
    }
    let tag = demo_language_tone_tag(target_language, tone);
    let subj = apply_demo_glossary(&row.subject, glossary);
    let snip = apply_demo_glossary(&row.snippet, glossary);
    (
        if subj.is_empty() { String::new() } else { format!("{tag} {subj}") },
        if snip.is_empty() { String::new() } else { format!("{tag} {snip}") },
    )
}

fn demo_language_tone_tag(target_language: &str, tone: &str) -> &'static str {
    let norm = target_language.to_ascii_lowercase();
    if norm.starts_with("zh") {
        match tone { "formal" => "[商务译文]", "technical" => "[技术译文]", "literal" => "[直译]", _ => "[译文]" }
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
        match tone { "formal" => "[Formal]", "technical" => "[Technical]", "literal" => "[Literal]", _ => "[Translated]" }
    }
}

const DEMO_ZH_FIXTURES: &[(&str, &str, &str)] = &[
    ("gmail:INBOX:101", "[GitHub] 请验证您的设备", "检测到一次新的登录尝试，需要进一步验证。验证码：482910（15 分钟内有效）。"),
    ("gmail:INBOX:102", "Interface Craft #148 — 打造流畅的原生 macOS 应用", "为什么临界阻尼弹簧、视觉光学字号与零延迟直接交互，定义了真正出色的桌面软件。"),
    ("gmail:Archive:1102", "Interface Craft #148 — 打造流畅的原生 macOS 应用", "为什么临界阻尼弹簧、视觉光学字号与零延迟直接交互，定义了真正出色的桌面软件。"),
    ("icloud:INBOX:301", "验证您的 Apple 账户", "输入此验证码以继续操作：839201"),
    ("gmail:INBOX:105", "限时闪购：极简桌面配件全场 65 折", "专属优惠：今晚活动结束前结账使用优惠码 DESK35 即可享折扣。随时可退订。"),
    ("gmail:INBOX:106", "Cloud Weekly #214 — 零停机 SQLite WAL 分片与边缘 KV", "本周精选：在边缘节点运行 SQLite WAL、Rust 异步取消常见陷阱以及 FinOps 性能基准。"),
    ("gmail:INBOX:107", "Cloud Weekly #213 — OpenTelemetry 成本陷阱与 eBPF 链路追踪", "高基数追踪标签如何推高可观测性账单，以及 eBPF 尾部采样如何帮助降本。"),
    ("gmail:INBOX:108", "Cloud Weekly #212 — 80 毫秒以内的容器冷启动优化", "OCI 镜像层懒加载、Firecracker 快照恢复与冷启动性能分析实战。"),
    ("gmail:INBOX:109", "需要处理：检测到异常的 PayPal 登录尝试", "我们检测到您的 PayPal 账户存在异常登录尝试。请在 24 小时内验证身份以避免临时受限。"),
    ("gmail:INBOX:110", "您的 2026 年 12 月 Stripe 收据", "感谢您支付 $49.00。随信附上 PDF 收据及 Q4 发布资源归档包。"),
    ("gmail:INBOX:112", "Crafting Systems #48 — 本地优先 SQLite 引擎与原生 UI 工艺", "聚焦零卡顿 macOS 渲染、SQLite WAL 压缩与克制软件设计的独立技术周刊。"),
    ("gmail:INBOX:113", "回复：Q1 发布媒体资料包 — 18:00 前最终定稿", "附上最终版新闻稿文案与客户引语，已延后至今日晚些时候做最终审阅。"),
    ("work:INBOX:203", "Q1 云基础设施续约报价单", "随信附上您的 Q1 专属 ARM64 集群续约报价单。已延后至明天上午处理。"),
    ("work:Sent:204", "面向外部智能体的 API 契约提案", "Hi David，分享 Plume 守护进程集成的 JSON-RPC + SSE 契约方案，欢迎反馈建议。"),
    ("work:Drafts:205", "Plume v0.1 发布说明（草稿）", "重点亮点：更快的统一收件箱同步、精简的 Mac 界面、一键复制验证码、撤销发送与稍后处理。"),
    ("work:INBOX:206", "[plume-mail] 运行失败：CI - main (7f3a1c2)", "main 分支上的 CI 工作流运行失败。点击查看工作流运行与 cargo test 日志。"),
    ("work:INBOX:209", "API 限流与 Webhook 重试契约确认", "能否确认 Webhook 重试退避上限设为 15 分钟是否符合你们守护进程的需求？"),
    ("work:INBOX:210", "年度供应商主服务协议（MSA）续签 — 可选补充条款", "想确认一下贵团队今年续签是否需要增加可选的数据驻留补充条款。"),
    ("work:INBOX:211", "关于 Plume Studio 获客线索流程的简短沟通", "Hi Jiabin — 注意到 Plume Studio 正在扩大原生 macOS 工程团队。周二方便聊 15 分钟吗？"),
    ("work:INBOX:212", "资深 Rust 系统工程师 — 创始团队（远程）", "Hi Jiabin，就一家 A 轮开发者工具团队的资深 Rust + macOS 系统工程师岗位与您联系。"),
    ("icloud:INBOX:303", "航班确认 NH860 上海浦东 → 东京羽田（预订号：PL9K4M）", "您的全日空 NH860 航班（上海浦东 PVG → 东京羽田 HND）已确认。确认码：PL9K4M。"),
    ("icloud:INBOX:304", "年度租约续签方案（请于下周五前确认）", "请在下周五前查看您的 12 个月续租条款与车位方案。已延后至本周晚些时候处理。"),
];

const DEMO_EN_FIXTURES: &[(&str, &str, &str)] = &[
    ("work:INBOX:207", "Invitation: Q1 Product Architecture Review", "Invited to Q1 Architecture Review · Tomorrow 14:00–15:00 (Asia/Shanghai) · Shanghai R&D 5F / Zoom"),
    ("work:INBOX:201", "Re: Plume macOS Native Client Visual & Interaction Sign-Off", "The 3-pane frosted layout and OTP pill feel crisp and restrained. Updated icon specs and shortcut table attached—confirm before 4 PM?"),
    ("work:INBOX:200", "Plume macOS Native Client Visual & Interaction Sign-Off", "Compiled the initial macOS SwiftUI UI audit checklist covering light/dark contrast, type hierarchy, and shortcut reachability."),
    ("work:INBOX:202", "[Alibaba Cloud] Sign-In Verification Code", "Your verification code is 739204, valid for 5 minutes. Do not share this code with anyone."),
    ("gmail:INBOX:103", "Weekend Hike + Coffee Route Confirmation", "Does departing at 9:00 AM Saturday work? We can meet at the pour-over café at the trailhead and chat about your Rust project."),
    ("gmail:INBOX:104", "Navicat Year-End Appreciation Sale | 30% Off Perpetual Licenses", "Limited-time year-end offer: save 30% on new perpetual licenses! Unsubscribe anytime if you no longer wish to receive promos."),
    ("gmail:Archive:1104", "Navicat Year-End Appreciation Sale | 30% Off Perpetual Licenses", "Limited-time year-end offer: save 30% on new perpetual licenses! Unsubscribe anytime if you no longer wish to receive promos."),
    ("gmail:INBOX:111", "PhotonPay Service Agreement Update Notice", "Thank you for your continued trust. Updated terms take effect on January 5, 2027—please review them at your convenience."),
    ("icloud:INBOX:302", "Shipping Notification: Your Apple Studio Display Order", "Your order has shipped via SF Express (Tracking: SF1482903371625) and is expected to arrive tomorrow."),
];

const DEMO_JA_FIXTURES: &[(&str, &str, &str)] = &[
    ("work:INBOX:207", "招待：Q1 プロダクトアーキテクチャレビュー", "Q1 アーキテクチャレビューへのご招待 · 明日 14:00–15:00 (Asia/Shanghai) · 上海 R&D 5F / Zoom"),
    ("gmail:INBOX:101", "[GitHub] デバイスの確認をお願いします", "新しいサインイン試行を検出しました。確認コード：482910（15分間有効）。"),
    ("icloud:INBOX:303", "搭乗予約確認 NH860 上海浦東 → 東京羽田（予約番号：PL9K4M）", "ANA NH860便（上海浦東 PVG → 東京羽田 HND）のご予約が確定しました。確認コード：PL9K4M。"),
];

fn lookup_demo_fixture(message_id: &str, target_language: &str) -> Option<(&'static str, &'static str)> {
    let table = match target_language {
        "zh-Hans" => DEMO_ZH_FIXTURES,
        "en" => DEMO_EN_FIXTURES,
        "ja" => DEMO_JA_FIXTURES,
        _ => return None,
    };
    table.iter().find(|(id, _, _)| *id == message_id).map(|(_, subj, snip)| (*subj, *snip))
}
