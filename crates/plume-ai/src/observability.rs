use std::collections::{HashSet, VecDeque};
use std::sync::{Arc, Mutex, OnceLock};
use std::time::{SystemTime, UNIX_EPOCH};

use plume_core::AiScenario;
use serde::{Deserialize, Serialize};

pub const MAX_AI_TELEMETRY_ENTRIES: usize = 120;
const MAX_ERROR_SUMMARY_CHARS: usize = 200;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiTelemetryEntry {
    pub id: String,
    pub timestamp_ts: i64,
    pub scenario: AiScenario,
    pub model: String,
    pub protocol: String,
    pub sse_fallback: bool,
    pub reasoning_chunks: u64,
    pub latency_ms: u64,
    #[serde(default)]
    pub input_tokens: Option<u64>,
    #[serde(default)]
    pub output_tokens: Option<u64>,
    #[serde(default)]
    pub reasoning_tokens: Option<u64>,
    pub ok: bool,
    #[serde(default)]
    pub error_summary: Option<String>,
}

pub struct AiTelemetryEvent<'a> {
    pub scenario: AiScenario,
    pub model: &'a str,
    pub protocol: &'a str,
    pub sse_fallback: bool,
    pub reasoning_chunks: u64,
    pub latency_ms: u64,
    pub input_tokens: Option<u64>,
    pub output_tokens: Option<u64>,
    pub reasoning_tokens: Option<u64>,
    pub ok: bool,
    pub error_summary: Option<&'a str>,
}

pub type AiTelemetrySink = Arc<dyn Fn(&AiTelemetryEntry) + Send + Sync>;

fn telemetry_buffer() -> &'static Mutex<VecDeque<AiTelemetryEntry>> {
    static BUFFER: OnceLock<Mutex<VecDeque<AiTelemetryEntry>>> = OnceLock::new();
    BUFFER.get_or_init(|| Mutex::new(VecDeque::with_capacity(MAX_AI_TELEMETRY_ENTRIES)))
}

fn telemetry_sink() -> &'static Mutex<Option<AiTelemetrySink>> {
    static SINK: OnceLock<Mutex<Option<AiTelemetrySink>>> = OnceLock::new();
    SINK.get_or_init(|| Mutex::new(None))
}

/// Registers or clears an optional persistence sink invoked whenever `record_ai_telemetry` records an entry.
pub fn set_ai_telemetry_sink(sink: Option<AiTelemetrySink>) {
    let mut guard = telemetry_sink()
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    *guard = sink;
}

/// Loads persisted telemetry entries into the in-memory ring buffer on startup in chronological order
/// (oldest first, deduplicated by `id`, capped to `MAX_AI_TELEMETRY_ENTRIES`) without invoking the sink.
pub fn hydrate_ai_telemetry(entries: Vec<AiTelemetryEntry>) {
    let mut guard = telemetry_buffer()
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner());

    let mut seen_ids: HashSet<String> = guard.iter().map(|e| e.id.clone()).collect();
    let mut merged: Vec<AiTelemetryEntry> = entries
        .into_iter()
        .rev()
        .filter(|entry| !entry.id.is_empty() && seen_ids.insert(entry.id.clone()))
        .collect();
    merged.extend(guard.drain(..));
    merged.sort_by_key(|entry| entry.timestamp_ts);

    let skip = merged.len().saturating_sub(MAX_AI_TELEMETRY_ENTRIES);
    for entry in merged.into_iter().skip(skip) {
        guard.push_back(entry);
    }
}

fn now_unix_ts() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0)
}

/// Sanitizes an error summary to ensure no bearer tokens or secret keys leak and length is bounded.
pub fn sanitize_error_summary(raw: &str) -> String {
    let mut cleaned = String::with_capacity(raw.len().min(MAX_ERROR_SUMMARY_CHARS + 4));
    let mut tokens = raw.split_whitespace().peekable();
    while let Some(tok) = tokens.next() {
        if !cleaned.is_empty() {
            cleaned.push(' ');
        }
        let lower = tok.to_ascii_lowercase();
        if lower == "bearer" || lower.starts_with("authorization:") {
            cleaned.push_str(tok);
            if tokens.peek().is_some() {
                let _ = tokens.next();
                cleaned.push_str(" [REDACTED]");
            }
            continue;
        }
        if tok.starts_with("sk-")
            || tok.starts_with("sk_")
            || tok.starts_with("pk-")
            || lower.contains("api_key=")
            || lower.contains("apikey=")
            || lower.contains("token=")
        {
            cleaned.push_str("[REDACTED]");
            continue;
        }
        cleaned.push_str(tok);
    }

    let trimmed = cleaned.trim();
    if trimmed.chars().count() <= MAX_ERROR_SUMMARY_CHARS {
        trimmed.to_owned()
    } else {
        let mut out: String = trimmed.chars().take(MAX_ERROR_SUMMARY_CHARS).collect();
        out.push('…');
        out
    }
}

pub fn record_ai_telemetry(event: AiTelemetryEvent<'_>) {
    let entry = AiTelemetryEntry {
        id: uuid::Uuid::new_v4().to_string(),
        timestamp_ts: now_unix_ts(),
        scenario: event.scenario,
        model: event.model.trim().to_owned(),
        protocol: event.protocol.trim().to_owned(),
        sse_fallback: event.sse_fallback,
        reasoning_chunks: event.reasoning_chunks,
        latency_ms: event.latency_ms,
        input_tokens: event.input_tokens,
        output_tokens: event.output_tokens,
        reasoning_tokens: event.reasoning_tokens,
        ok: event.ok,
        error_summary: event
            .error_summary
            .map(sanitize_error_summary)
            .filter(|s| !s.is_empty()),
    };

    {
        let mut guard = telemetry_buffer()
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner());
        while guard.len() >= MAX_AI_TELEMETRY_ENTRIES {
            guard.pop_front();
        }
        guard.push_back(entry.clone());
    }

    let sink = telemetry_sink()
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
        .clone();
    if let Some(sink) = sink {
        sink(&entry);
    }
}

/// Returns up to `limit` most recent telemetry entries (newest first).
pub fn telemetry_entries(limit: usize) -> Vec<AiTelemetryEntry> {
    let cap = limit.clamp(1, MAX_AI_TELEMETRY_ENTRIES);
    let guard = telemetry_buffer()
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    guard.iter().rev().take(cap).cloned().collect()
}

/// Returns all buffered telemetry entries (newest first) for aggregate metrics computation.
pub fn all_telemetry_entries() -> Vec<AiTelemetryEntry> {
    let guard = telemetry_buffer()
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    guard.iter().rev().cloned().collect()
}

/// Clears the telemetry ring buffer and returns how many entries were removed.
pub fn clear_ai_telemetry() -> usize {
    let mut guard = telemetry_buffer()
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    let count = guard.len();
    guard.clear();
    count
}
