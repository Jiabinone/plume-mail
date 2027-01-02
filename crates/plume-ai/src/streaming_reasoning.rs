#![forbid(unsafe_code)]

use std::sync::atomic::{AtomicBool, Ordering};
use std::time::Instant;

use plume_core::{AiBackend, CoreError, OpenAiProtocol, Result};
use serde::Serialize;
use serde_json::Value;

use crate::AiClient;
use crate::providers::{
    ChatMessage, ChatRequest, ReasoningOptions, ResponsesRequest, ResponsesUsage,
    extract_chat_completions_text, extract_responses_text, extract_responses_usage,
    extract_text_field, is_protocol_fallback_error, truncate_error,
};
use crate::streaming::extract_chat_delta_text;

/// Combined text and reasoning trace returned by [`AiClient::complete_with_reasoning_stream`].
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct StreamedReasoningOutput {
    pub text: String,
    pub reasoning: String,
}

impl AiClient {
    /// Streams both answer text deltas (`on_text`) and model reasoning/thinking deltas
    /// (`on_reasoning`) across Responses API, Chat Completions, and CLI fallback backends.
    pub async fn complete_with_reasoning_stream(
        &self,
        system: &str,
        user: &str,
        on_text: &mut (dyn FnMut(String) + Send),
        on_reasoning: &mut (dyn FnMut(String) + Send),
    ) -> Result<StreamedReasoningOutput> {
        match self.config.backend {
            AiBackend::Api => {
                self.complete_api_with_reasoning_stream(system, user, on_text, on_reasoning)
                    .await
            }
            AiBackend::Cli => {
                let text = self
                    .complete_stream(system, user, on_text)
                    .await?;
                Ok(StreamedReasoningOutput {
                    text,
                    reasoning: String::new(),
                })
            }
        }
    }

    async fn complete_api_with_reasoning_stream(
        &self,
        system: &str,
        user: &str,
        on_text: &mut (dyn FnMut(String) + Send),
        on_reasoning: &mut (dyn FnMut(String) + Send),
    ) -> Result<StreamedReasoningOutput> {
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
                self.complete_chat_completions_reasoning_stream(
                    base,
                    system,
                    user,
                    on_text,
                    on_reasoning,
                )
                .await
            }
            OpenAiProtocol::Responses => {
                self.complete_responses_reasoning_stream(base, system, user, on_text, on_reasoning)
                    .await
            }
            OpenAiProtocol::Auto => {
                let prefer_responses = self.config.model.to_ascii_lowercase().contains("codex");
                let emitted = AtomicBool::new(false);
                let first_res = {
                    let mut tracked_text = |chunk: String| {
                        emitted.store(true, Ordering::Relaxed);
                        on_text(chunk);
                    };
                    let mut tracked_reasoning = |chunk: String| {
                        emitted.store(true, Ordering::Relaxed);
                        on_reasoning(chunk);
                    };
                    if prefer_responses {
                        self.complete_responses_reasoning_stream(
                            base,
                            system,
                            user,
                            &mut tracked_text,
                            &mut tracked_reasoning,
                        )
                        .await
                    } else {
                        self.complete_chat_completions_reasoning_stream(
                            base,
                            system,
                            user,
                            &mut tracked_text,
                            &mut tracked_reasoning,
                        )
                        .await
                    }
                };
                match first_res {
                    Ok(out) => Ok(out),
                    Err(err)
                        if !emitted.load(Ordering::Relaxed) && is_protocol_fallback_error(&err) =>
                    {
                        if prefer_responses {
                            self.complete_chat_completions_reasoning_stream(
                                base,
                                system,
                                user,
                                on_text,
                                on_reasoning,
                            )
                            .await
                        } else {
                            self.complete_responses_reasoning_stream(
                                base,
                                system,
                                user,
                                on_text,
                                on_reasoning,
                            )
                            .await
                        }
                    }
                    Err(err) => Err(err),
                }
            }
        }
    }

    async fn send_stream_request<B: Serialize>(
        &self,
        endpoint: &str,
        body: &B,
        protocol: &str,
        err_prefix: &str,
    ) -> Result<(reqwest::Response, Instant)> {
        let mut req = self.http.post(endpoint).json(body);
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
                let msg = format!("{err_prefix} request failed: {e}");
                self.record_provider_telemetry(
                    protocol,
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
            let msg = format!("{err_prefix} error {status}: {}", truncate_error(&text, 320));
            self.record_provider_telemetry(
                protocol,
                false,
                0,
                started.elapsed().as_millis() as u64,
                None,
                Some(&msg),
            );
            return Err(CoreError::Protocol(msg));
        }
        Ok((resp, started))
    }

    async fn complete_chat_completions_reasoning_stream(
        &self,
        base: &str,
        system: &str,
        user: &str,
        on_text: &mut (dyn FnMut(String) + Send),
        on_reasoning: &mut (dyn FnMut(String) + Send),
    ) -> Result<StreamedReasoningOutput> {
        let endpoint = format!("{base}/chat/completions");
        let reasoning_effort = self.config.reasoning_effort.as_api_str();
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
            temperature: self.resolve_chat_temperature(reasoning_effort),
            reasoning_effort,
            stream: Some(true),
        };
        let (resp, started) = self
            .send_stream_request(&endpoint, &req_body, "chat_completions_stream", "ai stream")
            .await?;

        if is_non_sse_json_response(&resp) {
            return self
                .finish_non_sse_json(
                    resp,
                    started,
                    "chat_completions_stream",
                    "ai returned empty choices",
                    extract_chat_completions_text,
                    extract_chat_reasoning_text,
                    on_text,
                    on_reasoning,
                )
                .await;
        }

        let mut acc = ChatReasoningSseAcc::default();
        let raw_body = match drain_sse_stream(resp, |line| {
            acc.feed_line(line, on_text, on_reasoning);
            acc.done
        })
        .await
        {
            Ok(b) => b,
            Err(e) => {
                let msg = format!("ai stream read failed: {e}");
                self.record_provider_telemetry(
                    "chat_completions_stream",
                    false,
                    acc.reasoning_chunks,
                    started.elapsed().as_millis() as u64,
                    acc.usage,
                    Some(&msg),
                );
                return Err(CoreError::Network(msg));
            }
        };

        self.finalize_streamed_output(
            "chat_completions_stream",
            "ai stream returned empty text",
            started,
            &raw_body,
            acc.full_text,
            acc.full_reasoning,
            acc.reasoning_chunks,
            acc.usage,
            acc.stream_err,
            extract_chat_completions_text,
            extract_chat_reasoning_text,
            on_text,
            on_reasoning,
        )
    }

    async fn complete_responses_reasoning_stream(
        &self,
        base: &str,
        system: &str,
        user: &str,
        on_text: &mut (dyn FnMut(String) + Send),
        on_reasoning: &mut (dyn FnMut(String) + Send),
    ) -> Result<StreamedReasoningOutput> {
        let endpoint = format!("{base}/responses");
        let reasoning_effort = self.config.reasoning_effort.as_api_str();
        let req_body = ResponsesRequest {
            model: self.config.model.trim(),
            instructions: system,
            input: user,
            temperature: self.resolve_responses_temperature(reasoning_effort),
            reasoning: reasoning_effort.map(|effort| ReasoningOptions { effort }),
            stream: Some(true),
        };
        let (resp, started) = self
            .send_stream_request(
                &endpoint,
                &req_body,
                "responses_stream",
                "ai responses stream",
            )
            .await?;

        if is_non_sse_json_response(&resp) {
            return self
                .finish_non_sse_json(
                    resp,
                    started,
                    "responses_stream",
                    "responses api returned empty output",
                    extract_responses_text,
                    extract_responses_reasoning,
                    on_text,
                    on_reasoning,
                )
                .await;
        }

        let mut acc = ResponsesReasoningSseAcc::default();
        let raw_body = match drain_sse_stream(resp, |line| {
            acc.feed_line(line, on_text, on_reasoning);
            acc.done
        })
        .await
        {
            Ok(b) => b,
            Err(e) => {
                let msg = format!("ai responses stream read failed: {e}");
                self.record_provider_telemetry(
                    "responses_stream",
                    false,
                    acc.reasoning_chunks,
                    started.elapsed().as_millis() as u64,
                    acc.usage,
                    Some(&msg),
                );
                return Err(CoreError::Network(msg));
            }
        };

        self.finalize_streamed_output(
            "responses_stream",
            "responses api stream returned empty output",
            started,
            &raw_body,
            acc.full_text,
            acc.full_reasoning,
            acc.reasoning_chunks,
            acc.usage,
            acc.stream_err,
            extract_responses_text,
            extract_responses_reasoning,
            on_text,
            on_reasoning,
        )
    }

    #[allow(clippy::too_many_arguments)]
    async fn finish_non_sse_json(
        &self,
        resp: reqwest::Response,
        started: Instant,
        protocol: &str,
        empty_msg: &str,
        extract_text: fn(&Value) -> Option<String>,
        extract_reasoning: fn(&Value) -> Option<String>,
        on_text: &mut (dyn FnMut(String) + Send),
        on_reasoning: &mut (dyn FnMut(String) + Send),
    ) -> Result<StreamedReasoningOutput> {
        let val: Value = match resp.json().await {
            Ok(v) => v,
            Err(e) => {
                let msg = format!("invalid ai response json: {e}");
                self.record_provider_telemetry(
                    protocol,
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
        let reasoning = extract_reasoning(&val).unwrap_or_default();
        let Some(text) = extract_text(&val) else {
            self.record_provider_telemetry(protocol, false, 0, latency_ms, usage, Some(empty_msg));
            return Err(CoreError::Protocol(empty_msg.to_owned()));
        };
        self.record_provider_telemetry(
            protocol,
            false,
            u64::from(!reasoning.is_empty()),
            latency_ms,
            usage,
            None,
        );
        if !reasoning.is_empty() {
            on_reasoning(reasoning.clone());
        }
        on_text(text.clone());
        Ok(StreamedReasoningOutput { text, reasoning })
    }

    #[allow(clippy::too_many_arguments)]
    fn finalize_streamed_output(
        &self,
        protocol: &str,
        empty_msg: &str,
        started: Instant,
        raw_body: &[u8],
        full_text: String,
        mut full_reasoning: String,
        reasoning_chunks: u64,
        usage: Option<ResponsesUsage>,
        stream_err: Option<CoreError>,
        extract_text: fn(&Value) -> Option<String>,
        extract_reasoning: fn(&Value) -> Option<String>,
        on_text: &mut (dyn FnMut(String) + Send),
        on_reasoning: &mut (dyn FnMut(String) + Send),
    ) -> Result<StreamedReasoningOutput> {
        let latency_ms = started.elapsed().as_millis() as u64;
        if let Some(err) = stream_err {
            let msg = err.to_string();
            self.record_provider_telemetry(
                protocol,
                false,
                reasoning_chunks,
                latency_ms,
                usage,
                Some(&msg),
            );
            return Err(err);
        }

        if full_text.is_empty()
            && let Ok(val) = serde_json::from_slice::<Value>(raw_body)
            && let Some(text) = extract_text(&val)
        {
            if full_reasoning.is_empty()
                && let Some(r) = extract_reasoning(&val)
            {
                full_reasoning = r.clone();
                on_reasoning(r);
            }
            let u = extract_responses_usage(&val).or(usage);
            self.record_provider_telemetry(protocol, false, reasoning_chunks, latency_ms, u, None);
            on_text(text.clone());
            return Ok(StreamedReasoningOutput {
                text,
                reasoning: full_reasoning,
            });
        }

        if full_text.trim().is_empty() {
            self.record_provider_telemetry(
                protocol,
                false,
                reasoning_chunks,
                latency_ms,
                usage,
                Some(empty_msg),
            );
            return Err(CoreError::Protocol(empty_msg.to_owned()));
        }

        self.record_provider_telemetry(protocol, false, reasoning_chunks, latency_ms, usage, None);
        Ok(StreamedReasoningOutput {
            text: full_text,
            reasoning: full_reasoning,
        })
    }
}

fn is_non_sse_json_response(resp: &reqwest::Response) -> bool {
    let ct = resp
        .headers()
        .get(reqwest::header::CONTENT_TYPE)
        .and_then(|v| v.to_str().ok())
        .unwrap_or_default()
        .to_ascii_lowercase();
    ct.contains("application/json") && !ct.contains("text/event-stream")
}

async fn drain_sse_stream<F>(
    mut resp: reqwest::Response,
    mut on_line: F,
) -> std::result::Result<Vec<u8>, reqwest::Error>
where
    F: FnMut(&str) -> bool,
{
    let mut raw_body = Vec::new();
    let mut line_buf = Vec::new();
    let mut done = false;

    while !done {
        let Some(chunk) = resp.chunk().await? else {
            break;
        };
        raw_body.extend_from_slice(&chunk);
        line_buf.extend_from_slice(&chunk);
        while let Some(pos) = line_buf.iter().position(|&b| b == b'\n') {
            let line_bytes: Vec<u8> = line_buf.drain(..=pos).collect();
            let line = String::from_utf8_lossy(&line_bytes[..line_bytes.len() - 1]);
            done = on_line(&line);
            if done {
                break;
            }
        }
    }
    if !done && !line_buf.is_empty() {
        let line = String::from_utf8_lossy(&line_buf);
        let _ = on_line(&line);
    }
    Ok(raw_body)
}

#[derive(Default)]
struct ChatReasoningSseAcc {
    full_text: String,
    full_reasoning: String,
    done: bool,
    stream_err: Option<CoreError>,
    reasoning_chunks: u64,
    usage: Option<ResponsesUsage>,
}

impl ChatReasoningSseAcc {
    fn feed_line(
        &mut self,
        raw_line: &str,
        on_text: &mut (dyn FnMut(String) + Send),
        on_reasoning: &mut (dyn FnMut(String) + Send),
    ) {
        let line = raw_line.trim_end_matches('\r');
        let Some(rest) = line.strip_prefix("data:") else {
            return;
        };
        let payload = rest.trim();
        if payload.is_empty() {
            return;
        }
        if payload == "[DONE]" {
            self.done = true;
            return;
        }
        let Ok(val) = serde_json::from_str::<Value>(payload) else {
            return;
        };
        if let Some(err_val) = val.get("error").filter(|e| !e.is_null()) {
            let msg = err_val
                .get("message")
                .and_then(Value::as_str)
                .map(ToOwned::to_owned)
                .unwrap_or_else(|| err_val.to_string());
            self.stream_err = Some(CoreError::Protocol(msg));
            self.done = true;
            return;
        }
        if let Some(u) = extract_responses_usage(&val) {
            self.usage = Some(u);
        }
        if let Some(r_delta) = extract_chat_reasoning_delta(&val)
            && !r_delta.is_empty()
        {
            self.reasoning_chunks += 1;
            self.full_reasoning.push_str(&r_delta);
            on_reasoning(r_delta);
        }
        if let Some(t_delta) = extract_chat_delta_text(&val)
            && !t_delta.is_empty()
        {
            self.full_text.push_str(&t_delta);
            on_text(t_delta);
        }
    }
}

#[derive(Default)]
struct ResponsesReasoningSseAcc {
    current_event: String,
    full_text: String,
    full_reasoning: String,
    done: bool,
    stream_err: Option<CoreError>,
    reasoning_chunks: u64,
    usage: Option<ResponsesUsage>,
}

impl ResponsesReasoningSseAcc {
    fn feed_line(
        &mut self,
        raw_line: &str,
        on_text: &mut (dyn FnMut(String) + Send),
        on_reasoning: &mut (dyn FnMut(String) + Send),
    ) {
        let line = raw_line.trim_end_matches('\r');
        if line.is_empty() {
            self.current_event.clear();
            return;
        }
        if let Some(ev) = line.strip_prefix("event:") {
            self.current_event = ev.trim().to_owned();
            return;
        }
        let Some(rest) = line.strip_prefix("data:") else {
            return;
        };
        let payload = rest.trim();
        if payload.is_empty() {
            return;
        }
        if payload == "[DONE]" {
            self.done = true;
            return;
        }
        let Ok(val) = serde_json::from_str::<Value>(payload) else {
            return;
        };
        let ev_type = val
            .get("type")
            .and_then(Value::as_str)
            .unwrap_or(self.current_event.as_str());

        let mut text_chunk: Option<String> = None;
        let mut reasoning_chunk: Option<String> = None;

        match ev_type {
            "response.output_text.delta" => {
                if let Some(delta) = val.get("delta").and_then(Value::as_str)
                    && !delta.is_empty()
                {
                    text_chunk = Some(delta.to_owned());
                }
            }
            "response.output_text.done" => {
                if self.full_text.is_empty()
                    && let Some(text) = val.get("text").and_then(extract_text_field)
                    && !text.trim().is_empty()
                {
                    text_chunk = Some(text.to_owned());
                }
            }
            "response.content_part.done" => {
                if self.full_text.is_empty()
                    && let Some(part) = val.get("part")
                {
                    let kind = part.get("type").and_then(Value::as_str).unwrap_or_default();
                    if !matches!(kind, "reasoning" | "reasoning_text" | "summary_text")
                        && let Some(text) = part.get("text").and_then(extract_text_field)
                        && !text.trim().is_empty()
                    {
                        text_chunk = Some(text.to_owned());
                    }
                }
            }
            "response.reasoning_summary_text.delta" | "response.reasoning_text.delta" => {
                self.reasoning_chunks += 1;
                if let Some(delta) = val.get("delta").and_then(extract_text_field)
                    && !delta.is_empty()
                {
                    reasoning_chunk = Some(delta.to_owned());
                }
            }
            "response.reasoning_summary_text.done" | "response.reasoning_text.done" => {
                self.reasoning_chunks += 1;
                if self.full_reasoning.is_empty()
                    && let Some(text) = val.get("text").and_then(extract_text_field)
                    && !text.trim().is_empty()
                {
                    reasoning_chunk = Some(text.to_owned());
                }
            }
            "response.reasoning_summary_part.added" => {
                self.reasoning_chunks += 1;
                if !self.full_reasoning.is_empty() && !self.full_reasoning.ends_with('\n') {
                    reasoning_chunk = Some("\n".to_owned());
                }
            }
            "response.reasoning_summary_part.done" => {
                self.reasoning_chunks += 1;
                if self.full_reasoning.is_empty()
                    && let Some(text) = val.pointer("/part/text").and_then(extract_text_field)
                    && !text.trim().is_empty()
                {
                    reasoning_chunk = Some(text.to_owned());
                }
            }
            "response.completed" => {
                if let Some(resp_obj) = val.get("response") {
                    self.usage = extract_responses_usage(resp_obj).or(self.usage);
                    if self.full_reasoning.is_empty()
                        && let Some(r) = extract_responses_reasoning(resp_obj)
                    {
                        reasoning_chunk = Some(r);
                    }
                    if self.full_text.is_empty()
                        && let Some(text) = extract_responses_text(resp_obj)
                    {
                        text_chunk = Some(text);
                    }
                } else {
                    self.usage = extract_responses_usage(&val).or(self.usage);
                }
                self.done = true;
            }
            "response.failed" | "error" => {
                let msg = val
                    .pointer("/error/message")
                    .or_else(|| val.pointer("/response/error/message"))
                    .and_then(Value::as_str)
                    .unwrap_or("responses stream failed");
                self.stream_err = Some(CoreError::Protocol(msg.to_owned()));
                self.done = true;
            }
            _ => {}
        }

        if let Some(r) = reasoning_chunk {
            self.full_reasoning.push_str(&r);
            on_reasoning(r);
        }
        if let Some(t) = text_chunk {
            self.full_text.push_str(&t);
            on_text(t);
        }
    }
}

fn extract_chat_reasoning_delta(val: &Value) -> Option<String> {
    let delta = val.get("choices")?.as_array()?.first()?.get("delta")?;
    let field = delta
        .get("reasoning_content")
        .or_else(|| delta.get("reasoning"))?;
    if let Some(s) = field.as_str()
        && !s.is_empty()
    {
        return Some(s.to_owned());
    }
    if let Some(parts) = field.as_array() {
        let joined: String = parts
            .iter()
            .filter_map(|p| p.get("text").and_then(Value::as_str))
            .collect();
        if !joined.is_empty() {
            return Some(joined);
        }
    }
    None
}

fn extract_chat_reasoning_text(val: &Value) -> Option<String> {
    let message = val.get("choices")?.as_array()?.first()?.get("message")?;
    let field = message
        .get("reasoning_content")
        .or_else(|| message.get("reasoning"))?;
    field
        .as_str()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(ToOwned::to_owned)
}

fn extract_responses_reasoning(val: &Value) -> Option<String> {
    let outputs = val
        .get("output")
        .or_else(|| val.pointer("/response/output"))
        .and_then(Value::as_array)?;
    let mut chunks = Vec::new();
    for item in outputs {
        let item_type = item.get("type").and_then(Value::as_str).unwrap_or_default();
        if !matches!(item_type, "reasoning" | "reasoning_summary") {
            continue;
        }
        for key in ["summary", "content"] {
            if let Some(entries) = item.get(key).and_then(Value::as_array) {
                for entry in entries {
                    if let Some(text) = entry.get("text").and_then(extract_text_field)
                        && !text.trim().is_empty()
                    {
                        chunks.push(text.trim());
                    }
                }
            }
        }
    }
    (!chunks.is_empty()).then(|| chunks.join("\n"))
}
