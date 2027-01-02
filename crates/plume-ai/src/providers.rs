use std::collections::BTreeMap;
use std::time::Instant;

use plume_core::{AiBackend, AiModelInfo, AiTestResult, CoreError, OpenAiProtocol, Result};
use serde::Serialize;
use serde_json::Value;

use crate::AiClient;
use crate::acp;
use crate::cli::{SandboxDirGuard, create_sandbox_dir, expanded_path_env};
use crate::observability::{AiTelemetryEvent, record_ai_telemetry};
use crate::streaming::parse_responses_sse_body;

#[derive(Serialize)]
pub(crate) struct ChatRequest<'a> {
    pub(crate) model: &'a str,
    pub(crate) messages: Vec<ChatMessage<'a>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub(crate) temperature: Option<f32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub(crate) reasoning_effort: Option<&'a str>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub(crate) stream: Option<bool>,
}

#[derive(Serialize)]
pub(crate) struct ChatMessage<'a> {
    pub(crate) role: &'a str,
    pub(crate) content: &'a str,
}

#[derive(Serialize)]
pub(crate) struct ReasoningOptions<'a> {
    pub(crate) effort: &'a str,
}

#[derive(Serialize)]
pub(crate) struct ResponsesRequest<'a> {
    pub(crate) model: &'a str,
    pub(crate) instructions: &'a str,
    pub(crate) input: &'a str,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub(crate) temperature: Option<f32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub(crate) reasoning: Option<ReasoningOptions<'a>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub(crate) stream: Option<bool>,
}

impl AiClient {
    pub async fn list_models(&self) -> Result<Vec<AiModelInfo>> {
        if self.config.backend == AiBackend::Cli {
            let (program, args, _) = self.resolve_acp_command()?;
            let sandbox_dir = create_sandbox_dir()?;
            let _guard = SandboxDirGuard(sandbox_dir.clone());
            return acp::list_models_via_acp(
                &program,
                &args,
                &sandbox_dir,
                &expanded_path_env(),
                self.config.cli_timeout_secs,
            )
            .await;
        }
        let base = self.config.base_url.trim().trim_end_matches('/');
        if base.is_empty() {
            return Err(CoreError::InvalidArgument(
                "AI base URL is empty".to_owned(),
            ));
        }
        let endpoint = format!("{base}/models");
        let mut req = self.http.get(&endpoint);
        if let Some(key) = &self.api_key {
            let trimmed = key.expose().trim();
            if !trimmed.is_empty() {
                req = req.bearer_auth(trimmed);
            }
        }
        let resp = req
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("fetch models failed: {e}")))?;
        if !resp.status().is_success() {
            let status = resp.status();
            let text = resp.text().await.unwrap_or_default();
            return Err(CoreError::Protocol(format!(
                "models endpoint error {status}: {}",
                truncate_error(&text, 240)
            )));
        }
        let val: Value = resp
            .json()
            .await
            .map_err(|e| CoreError::Protocol(format!("invalid models response json: {e}")))?;
        let models = parse_models_json(&val);
        if models.is_empty() {
            return Err(CoreError::Protocol(
                "upstream /models returned no models".to_owned(),
            ));
        }
        Ok(models)
    }

    pub async fn test_connection(&self) -> AiTestResult {
        let started = Instant::now();
        match self
            .complete_with_meta(
                "You are a connectivity probe. Reply with exactly: OK",
                "ping",
            )
            .await
        {
            Ok((text, protocol_used)) => {
                let latency_ms = started.elapsed().as_millis() as u64;
                let preview = truncate_error(text.trim(), 80);
                let base_msg = if preview.is_empty() { "OK" } else { &preview };
                let model = match self.config.backend {
                    AiBackend::Api => self.config.model.trim(),
                    AiBackend::Cli => self.config.cli_model.trim(),
                };
                let message = if model.is_empty() {
                    format!("{base_msg} ({protocol_used}, {latency_ms} ms)")
                } else {
                    format!("{base_msg} ({protocol_used} · {model}, {latency_ms} ms)")
                };
                AiTestResult { ok: true, message, protocol_used: Some(protocol_used), latency_ms }
            }
            Err(e) => AiTestResult {
                ok: false,
                message: e.to_string(),
                protocol_used: None,
                latency_ms: started.elapsed().as_millis() as u64,
            },
        }
    }

    pub(crate) async fn complete_api(&self, system: &str, user: &str) -> Result<(String, String)> {
        let base = self.config.base_url.trim().trim_end_matches('/');
        if base.is_empty() {
            return Err(CoreError::InvalidArgument(
                "AI base URL is empty".to_owned(),
            ));
        }
        if self.config.model.trim().is_empty() {
            return Err(CoreError::InvalidArgument("AI model is empty".to_owned()));
        }

        match self.config.api_protocol {
            OpenAiProtocol::ChatCompletions => {
                let out = self.complete_chat_completions(base, system, user).await?;
                Ok((out, "chat_completions".to_owned()))
            }
            OpenAiProtocol::Responses => {
                let out = self.complete_responses(base, system, user).await?;
                Ok((out, "responses".to_owned()))
            }
            OpenAiProtocol::Auto => {
                let prefer_responses = self.config.model.to_ascii_lowercase().contains("codex");
                if prefer_responses {
                    match self.complete_responses(base, system, user).await {
                        Ok(out) => Ok((out, "responses".to_owned())),
                        Err(err) if is_protocol_fallback_error(&err) => {
                            let out = self.complete_chat_completions(base, system, user).await?;
                            Ok((out, "chat_completions".to_owned()))
                        }
                        Err(err) => Err(err),
                    }
                } else {
                    match self.complete_chat_completions(base, system, user).await {
                        Ok(out) => Ok((out, "chat_completions".to_owned())),
                        Err(err) if is_protocol_fallback_error(&err) => {
                            let out = self.complete_responses(base, system, user).await?;
                            Ok((out, "responses".to_owned()))
                        }
                        Err(err) => Err(err),
                    }
                }
            }
        }
    }

    pub(crate) fn resolve_chat_temperature(&self, reasoning_effort: Option<&str>) -> Option<f32> {
        if reasoning_effort.is_some() || is_reasoning_model(&self.config.model) {
            None
        } else {
            Some(self.temperature_override.unwrap_or(0.2).clamp(0.0, 1.5))
        }
    }

    pub(crate) fn resolve_responses_temperature(
        &self,
        reasoning_effort: Option<&str>,
    ) -> Option<f32> {
        if reasoning_effort.is_some() || is_reasoning_model(&self.config.model) {
            None
        } else {
            self.temperature_override.map(|t| t.clamp(0.0, 1.5))
        }
    }

    pub(crate) fn record_provider_telemetry(
        &self,
        protocol: &str,
        sse_fallback: bool,
        reasoning_chunks: u64,
        latency_ms: u64,
        usage: Option<ResponsesUsage>,
        err: Option<&str>,
    ) {
        let model = self.config.model.trim();
        let effective_proto = if self.is_fallback_client && !protocol.ends_with("|fallback") {
            format!("{protocol}|fallback")
        } else {
            protocol.to_owned()
        };
        log_ai_observability(
            model,
            &effective_proto,
            sse_fallback,
            reasoning_chunks,
            latency_ms,
            usage,
        );
        record_ai_telemetry(AiTelemetryEvent {
            scenario: self.scenario,
            model,
            protocol: &effective_proto,
            sse_fallback,
            reasoning_chunks,
            latency_ms,
            input_tokens: usage.and_then(|u| u.input_tokens),
            output_tokens: usage.and_then(|u| u.output_tokens),
            reasoning_tokens: usage.and_then(|u| u.reasoning_tokens),
            ok: err.is_none(),
            error_summary: err,
        });
    }

    async fn complete_chat_completions(
        &self,
        base: &str,
        system: &str,
        user: &str,
    ) -> Result<String> {
        let endpoint = format!("{base}/chat/completions");
        let reasoning_effort = self.config.reasoning_effort.as_api_str();
        let temperature = self.resolve_chat_temperature(reasoning_effort);
        let req_body = ChatRequest {
            model: self.config.model.trim(),
            messages: vec![
                ChatMessage {
                    role: "system",
                    content: system,
                },
                ChatMessage {
                    role: "user",
                    content: user,
                },
            ],
            temperature,
            reasoning_effort,
            stream: None,
        };
        let mut req = self.http.post(&endpoint).json(&req_body);
        if let Some(key) = &self.api_key {
            let trimmed = key.expose().trim();
            if !trimmed.is_empty() {
                req = req.bearer_auth(trimmed);
            }
        }
        let started = Instant::now();
        let resp = match req.send().await {
            Ok(r) => r,
            Err(e) => {
                let msg = format!("ai request failed: {e}");
                self.record_provider_telemetry(
                    "chat_completions",
                    false,
                    0,
                    started.elapsed().as_millis() as u64,
                    None,
                    Some(&msg),
                );
                return Err(CoreError::Network(msg));
            }
        };
        if !resp.status().is_success() {
            let status = resp.status();
            let text = resp.text().await.unwrap_or_default();
            let msg = format!("ai error {status}: {}", truncate_error(&text, 320));
            self.record_provider_telemetry(
                "chat_completions",
                false,
                0,
                started.elapsed().as_millis() as u64,
                None,
                Some(&msg),
            );
            return Err(CoreError::Protocol(msg));
        }
        let val: Value = match resp.json().await {
            Ok(v) => v,
            Err(e) => {
                let msg = format!("invalid ai response json: {e}");
                self.record_provider_telemetry(
                    "chat_completions",
                    false,
                    0,
                    started.elapsed().as_millis() as u64,
                    None,
                    Some(&msg),
                );
                return Err(CoreError::Protocol(msg));
            }
        };
        let usage = extract_responses_usage(&val);
        let latency_ms = started.elapsed().as_millis() as u64;
        match extract_chat_completions_text(&val) {
            Some(text) => {
                self.record_provider_telemetry("chat_completions", false, 0, latency_ms, usage, None);
                Ok(text)
            }
            None => {
                let msg = "ai returned empty choices";
                self.record_provider_telemetry(
                    "chat_completions",
                    false,
                    0,
                    latency_ms,
                    usage,
                    Some(msg),
                );
                Err(CoreError::Protocol(msg.to_owned()))
            }
        }
    }

    async fn complete_responses(&self, base: &str, system: &str, user: &str) -> Result<String> {
        let started = Instant::now();
        let endpoint = format!("{base}/responses");
        let reasoning_effort = self.config.reasoning_effort.as_api_str();
        let reasoning = reasoning_effort.map(|effort| ReasoningOptions { effort });
        let temperature = self.resolve_responses_temperature(reasoning_effort);
        let req_body = ResponsesRequest {
            model: self.config.model.trim(),
            instructions: system,
            input: user,
            temperature,
            reasoning,
            stream: None,
        };
        let mut req = self.http.post(&endpoint).json(&req_body);
        if let Some(key) = &self.api_key {
            let trimmed = key.expose().trim();
            if !trimmed.is_empty() {
                req = req.bearer_auth(trimmed);
            }
        }
        let resp = match req.send().await {
            Ok(r) => r,
            Err(e) => {
                let msg = format!("ai responses request failed: {e}");
                self.record_provider_telemetry(
                    "responses",
                    false,
                    0,
                    started.elapsed().as_millis() as u64,
                    None,
                    Some(&msg),
                );
                return Err(CoreError::Network(msg));
            }
        };
        if !resp.status().is_success() {
            let status = resp.status();
            let text = resp.text().await.unwrap_or_default();
            let msg = format!("ai responses error {status}: {}", truncate_error(&text, 320));
            self.record_provider_telemetry(
                "responses",
                false,
                0,
                started.elapsed().as_millis() as u64,
                None,
                Some(&msg),
            );
            return Err(CoreError::Protocol(msg));
        }
        let content_type = resp
            .headers()
            .get(reqwest::header::CONTENT_TYPE)
            .and_then(|v| v.to_str().ok())
            .unwrap_or_default()
            .to_ascii_lowercase();
        let raw_body = match resp.text().await {
            Ok(b) => b,
            Err(e) => {
                let msg = format!("ai responses read failed: {e}");
                self.record_provider_telemetry(
                    "responses",
                    false,
                    0,
                    started.elapsed().as_millis() as u64,
                    None,
                    Some(&msg),
                );
                return Err(CoreError::Network(msg));
            }
        };

        let is_sse = content_type.contains("text/event-stream") || looks_like_sse(&raw_body);
        let parsed = if is_sse {
            parse_responses_sse_body(&raw_body).map(|(text, usage)| (text, usage, true))
        } else {
            match serde_json::from_str::<Value>(&raw_body) {
                Ok(val) => Ok((
                    extract_responses_text(&val),
                    extract_responses_usage(&val),
                    false,
                )),
                Err(_) if raw_body.contains("data:") => {
                    parse_responses_sse_body(&raw_body).map(|(text, usage)| (text, usage, true))
                }
                Err(json_err) => Err(CoreError::Protocol(format!(
                    "invalid responses api json: {json_err}"
                ))),
            }
        };

        let latency_ms = started.elapsed().as_millis() as u64;
        let (text_opt, usage, sse_fallback) = match parsed {
            Ok(v) => v,
            Err(err) => {
                let msg = err.to_string();
                self.record_provider_telemetry("responses", is_sse, 0, latency_ms, None, Some(&msg));
                return Err(err);
            }
        };

        match text_opt {
            Some(text) => {
                self.record_provider_telemetry("responses", sse_fallback, 0, latency_ms, usage, None);
                Ok(text)
            }
            None => {
                let msg = "responses api returned empty output";
                self.record_provider_telemetry(
                    "responses",
                    sse_fallback,
                    0,
                    latency_ms,
                    usage,
                    Some(msg),
                );
                Err(CoreError::Protocol(msg.to_owned()))
            }
        }
    }
}

pub(crate) fn log_ai_observability(
    model: &str,
    protocol: &str,
    sse_fallback: bool,
    reasoning_chunks: u64,
    latency_ms: u64,
    usage: Option<ResponsesUsage>,
) {
    tracing::debug!(
        model,
        protocol,
        sse_fallback,
        reasoning_chunks,
        latency_ms,
        input_tokens = ?usage.and_then(|u| u.input_tokens),
        output_tokens = ?usage.and_then(|u| u.output_tokens),
        reasoning_tokens = ?usage.and_then(|u| u.reasoning_tokens),
        "ai provider request completed"
    );
}

#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub(crate) struct ResponsesUsage {
    pub(crate) input_tokens: Option<u64>,
    pub(crate) output_tokens: Option<u64>,
    pub(crate) reasoning_tokens: Option<u64>,
}

pub(crate) fn is_reasoning_model(model: &str) -> bool {
    let lower = model.trim().to_ascii_lowercase();
    lower.starts_with("o1")
        || lower.starts_with("o3")
        || lower.starts_with("o4")
        || lower.starts_with("gpt-5")
        || lower.contains("codex")
        || lower.contains("deepseek-r1")
        || lower.contains("deepseek-reasoner")
        || lower.contains("deepseek-v4")
        || lower.contains("qwq")
}

pub(crate) fn is_protocol_fallback_error(err: &CoreError) -> bool {
    let CoreError::Protocol(msg) = err else {
        return false;
    };
    let lower = msg.to_ascii_lowercase();
    if lower.contains("404") || lower.contains("405") {
        return true;
    }
    if lower.contains("400") || lower.contains("422") {
        return lower.contains("responses")
            || lower.contains("chat/completions")
            || lower.contains("not supported")
            || lower.contains("unsupported")
            || lower.contains("unknown endpoint")
            || lower.contains("invalid url")
            || lower.contains("only supported");
    }
    false
}

pub(crate) fn extract_chat_completions_text(val: &Value) -> Option<String> {
    let message = val.get("choices")?.as_array()?.first()?.get("message")?;
    if let Some(s) = message.get("content").and_then(Value::as_str) {
        let trimmed = s.trim();
        if !trimmed.is_empty() {
            return Some(trimmed.to_owned());
        }
    }
    if let Some(parts) = message.get("content").and_then(Value::as_array) {
        let joined: String = parts
            .iter()
            .filter_map(|p| p.get("text").and_then(Value::as_str))
            .collect::<Vec<_>>()
            .join("");
        let trimmed = joined.trim();
        if !trimmed.is_empty() {
            return Some(trimmed.to_owned());
        }
    }
    None
}

pub(crate) fn extract_text_field(val: &Value) -> Option<&str> {
    val.as_str().or_else(|| val.get("value").and_then(Value::as_str))
}

pub(crate) fn extract_responses_usage(val: &Value) -> Option<ResponsesUsage> {
    let usage = val.get("usage").or_else(|| val.pointer("/response/usage"))?;
    let input_tokens = usage.get("input_tokens").or_else(|| usage.get("prompt_tokens")).and_then(Value::as_u64);
    let output_tokens = usage.get("output_tokens").or_else(|| usage.get("completion_tokens")).and_then(Value::as_u64);
    let reasoning_tokens = usage
        .pointer("/output_tokens_details/reasoning_tokens")
        .or_else(|| usage.pointer("/completion_tokens_details/reasoning_tokens"))
        .or_else(|| usage.get("reasoning_tokens"))
        .and_then(Value::as_u64);
    if input_tokens.is_none() && output_tokens.is_none() && reasoning_tokens.is_none() {
        return None;
    }
    Some(ResponsesUsage { input_tokens, output_tokens, reasoning_tokens })
}

pub(crate) fn extract_responses_text(val: &Value) -> Option<String> {
    for candidate in [val.get("output_text"), val.pointer("/response/output_text")] {
        if let Some(text) = candidate.and_then(extract_text_field) {
            let trimmed = text.trim();
            if !trimmed.is_empty() {
                return Some(trimmed.to_owned());
            }
        }
    }
    let outputs = val
        .get("output")
        .or_else(|| val.pointer("/response/output"))
        .and_then(Value::as_array)?;
    let mut chunks = Vec::new();
    for item in outputs {
        let item_type = item
            .get("type")
            .and_then(Value::as_str)
            .unwrap_or_default();
        if matches!(item_type, "reasoning" | "reasoning_summary") {
            continue;
        }
        if let Some(contents) = item.get("content").and_then(Value::as_array) {
            for content in contents {
                let kind = content
                    .get("type")
                    .and_then(Value::as_str)
                    .unwrap_or_default();
                if matches!(kind, "reasoning" | "reasoning_text" | "summary_text") {
                    continue;
                }
                if (kind == "output_text" || kind == "text" || kind.is_empty())
                    && let Some(text) = content.get("text").and_then(extract_text_field)
                    && !text.trim().is_empty()
                {
                    chunks.push(text);
                }
            }
        } else if let Some(text) = item.get("text").and_then(extract_text_field)
            && !text.trim().is_empty()
        {
            chunks.push(text);
        }
    }
    if !chunks.is_empty() {
        return Some(chunks.join("\n").trim().to_owned());
    }
    None
}

fn looks_like_sse(body: &str) -> bool {
    let trimmed = body.trim_start();
    trimmed.starts_with("event:") || trimmed.starts_with("data:")
}

fn parse_models_json(val: &Value) -> Vec<AiModelInfo> {
    let list = val
        .get("data")
        .and_then(Value::as_array)
        .or_else(|| val.get("models").and_then(Value::as_array))
        .or_else(|| val.as_array());

    let Some(items) = list else {
        return Vec::new();
    };

    let mut dedup: BTreeMap<String, Option<String>> = BTreeMap::new();
    for item in items {
        if let Some(id) = item.as_str() {
            let trimmed = id.trim();
            if !trimmed.is_empty() {
                dedup.entry(trimmed.to_owned()).or_insert(None);
            }
        } else if let Some(obj) = item.as_object() {
            let id = obj
                .get("id")
                .or_else(|| obj.get("name"))
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty());
            if let Some(id) = id {
                let owned_by = obj
                    .get("owned_by")
                    .and_then(Value::as_str)
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(ToOwned::to_owned);
                dedup.entry(id.to_owned()).or_insert(owned_by);
            }
        }
    }

    dedup
        .into_iter()
        .map(|(id, owned_by)| AiModelInfo { id, owned_by })
        .collect()
}

pub(crate) fn truncate_error(s: &str, max_chars: usize) -> String {
    let trimmed = s.trim();
    if trimmed.chars().count() <= max_chars {
        trimmed.to_owned()
    } else {
        let mut out: String = trimmed.chars().take(max_chars).collect();
        out.push('…');
        out
    }
}
