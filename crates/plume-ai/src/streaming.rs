use std::time::Instant;

use plume_core::{CoreError, OpenAiProtocol, Result};
use serde_json::Value;

use crate::AiClient;
use crate::providers::{
    ChatMessage, ChatRequest, ReasoningOptions, ResponsesRequest, ResponsesUsage,
    extract_chat_completions_text, extract_responses_text, extract_responses_usage,
    extract_text_field, is_protocol_fallback_error, truncate_error,
};

impl AiClient {
    pub(crate) async fn complete_api_stream(
        &self,
        system: &str,
        user: &str,
        on_delta: &mut (dyn FnMut(String) + Send),
    ) -> Result<String> {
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
                self.complete_chat_completions_stream(base, system, user, on_delta)
                    .await
            }
            OpenAiProtocol::Responses => {
                self.complete_responses_stream(base, system, user, on_delta)
                    .await
            }
            OpenAiProtocol::Auto => {
                let prefer_responses = self.config.model.to_ascii_lowercase().contains("codex");
                let mut emitted = false;
                let mut tracked = |chunk: String| {
                    emitted = true;
                    on_delta(chunk);
                };
                if prefer_responses {
                    match self
                        .complete_responses_stream(base, system, user, &mut tracked)
                        .await
                    {
                        Ok(out) => Ok(out),
                        Err(err) if !emitted && is_protocol_fallback_error(&err) => {
                            self.complete_chat_completions_stream(base, system, user, on_delta)
                                .await
                        }
                        Err(err) => Err(err),
                    }
                } else {
                    match self
                        .complete_chat_completions_stream(base, system, user, &mut tracked)
                        .await
                    {
                        Ok(out) => Ok(out),
                        Err(err) if !emitted && is_protocol_fallback_error(&err) => {
                            self.complete_responses_stream(base, system, user, on_delta)
                                .await
                        }
                        Err(err) => Err(err),
                    }
                }
            }
        }
    }

    async fn complete_chat_completions_stream(
        &self,
        base: &str,
        system: &str,
        user: &str,
        on_delta: &mut (dyn FnMut(String) + Send),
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
            stream: Some(true),
        };
        let mut req = self.http.post(&endpoint).json(&req_body);
        if let Some(key) = &self.api_key {
            let trimmed = key.expose().trim();
            if !trimmed.is_empty() {
                req = req.bearer_auth(trimmed);
            }
        }
        let started = Instant::now();
        let mut resp = match req.send().await {
            Ok(r) => r,
            Err(e) => {
                let msg = format!("ai stream request failed: {e}");
                self.record_provider_telemetry(
                    "chat_completions_stream",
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
                "chat_completions_stream",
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
        if content_type.contains("application/json") && !content_type.contains("text/event-stream")
        {
            let val: Value = match resp.json().await {
                Ok(v) => v,
                Err(e) => {
                    let msg = format!("invalid ai response json: {e}");
                    self.record_provider_telemetry(
                        "chat_completions_stream",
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
            let Some(text) = extract_chat_completions_text(&val) else {
                let msg = "ai returned empty choices";
                self.record_provider_telemetry(
                    "chat_completions_stream",
                    false,
                    0,
                    latency_ms,
                    usage,
                    Some(msg),
                );
                return Err(CoreError::Protocol(msg.to_owned()));
            };
            self.record_provider_telemetry(
                "chat_completions_stream",
                false,
                0,
                latency_ms,
                usage,
                None,
            );
            on_delta(text.clone());
            return Ok(text);
        }

        let mut full_text = String::new();
        let mut raw_body = Vec::new();
        let mut line_buf = Vec::new();
        let mut done = false;
        let mut stream_err: Option<CoreError> = None;
        let mut reasoning_chunks: u64 = 0;
        let mut usage: Option<ResponsesUsage> = None;

        let mut handle_line = |line: &str,
                               full_text: &mut String,
                               done: &mut bool,
                               stream_err: &mut Option<CoreError>,
                               reasoning_chunks: &mut u64,
                               usage: &mut Option<ResponsesUsage>| {
            let line = line.trim_end_matches('\r');
            let Some(rest) = line.strip_prefix("data:") else {
                return;
            };
            let payload = rest.trim();
            if payload.is_empty() {
                return;
            }
            if payload == "[DONE]" {
                *done = true;
                return;
            }
            if let Ok(val) = serde_json::from_str::<Value>(payload) {
                if let Some(err_val) = val.get("error").filter(|e| !e.is_null()) {
                    let msg = err_val
                        .get("message")
                        .and_then(Value::as_str)
                        .map(ToOwned::to_owned)
                        .unwrap_or_else(|| err_val.to_string());
                    *stream_err = Some(CoreError::Protocol(msg));
                    *done = true;
                    return;
                }
                if let Some(u) = extract_responses_usage(&val) {
                    *usage = Some(u);
                }
                if let Some(delta) = extract_chat_delta_text(&val)
                    && !delta.is_empty()
                {
                    full_text.push_str(&delta);
                    on_delta(delta);
                } else if has_chat_reasoning_delta(&val) {
                    *reasoning_chunks += 1;
                }
            }
        };

        while !done {
            let chunk = match resp.chunk().await {
                Ok(Some(c)) => c,
                Ok(None) => break,
                Err(e) => {
                    let msg = format!("ai stream read failed: {e}");
                    self.record_provider_telemetry(
                        "chat_completions_stream",
                        false,
                        reasoning_chunks,
                        started.elapsed().as_millis() as u64,
                        usage,
                        Some(&msg),
                    );
                    return Err(CoreError::Network(msg));
                }
            };
            raw_body.extend_from_slice(&chunk);
            line_buf.extend_from_slice(&chunk);
            while let Some(pos) = line_buf.iter().position(|&b| b == b'\n') {
                let line_bytes: Vec<u8> = line_buf.drain(..=pos).collect();
                let line = String::from_utf8_lossy(&line_bytes[..line_bytes.len() - 1]);
                handle_line(
                    &line,
                    &mut full_text,
                    &mut done,
                    &mut stream_err,
                    &mut reasoning_chunks,
                    &mut usage,
                );
                if done {
                    break;
                }
            }
        }
        if !done && !line_buf.is_empty() {
            let line = String::from_utf8_lossy(&line_buf);
            handle_line(
                &line,
                &mut full_text,
                &mut done,
                &mut stream_err,
                &mut reasoning_chunks,
                &mut usage,
            );
        }

        let latency_ms = started.elapsed().as_millis() as u64;
        if let Some(err) = stream_err {
            let msg = err.to_string();
            self.record_provider_telemetry(
                "chat_completions_stream",
                false,
                reasoning_chunks,
                latency_ms,
                usage,
                Some(&msg),
            );
            return Err(err);
        }

        if full_text.is_empty()
            && let Ok(val) = serde_json::from_slice::<Value>(&raw_body)
            && let Some(text) = extract_chat_completions_text(&val)
        {
            let u = extract_responses_usage(&val).or(usage);
            self.record_provider_telemetry(
                "chat_completions_stream",
                false,
                reasoning_chunks,
                latency_ms,
                u,
                None,
            );
            on_delta(text.clone());
            return Ok(text);
        }

        if full_text.trim().is_empty() {
            let msg = "ai stream returned empty text";
            self.record_provider_telemetry(
                "chat_completions_stream",
                false,
                reasoning_chunks,
                latency_ms,
                usage,
                Some(msg),
            );
            return Err(CoreError::Protocol(msg.to_owned()));
        }
        self.record_provider_telemetry(
            "chat_completions_stream",
            false,
            reasoning_chunks,
            latency_ms,
            usage,
            None,
        );
        Ok(full_text)
    }

    async fn complete_responses_stream(
        &self,
        base: &str,
        system: &str,
        user: &str,
        on_delta: &mut (dyn FnMut(String) + Send),
    ) -> Result<String> {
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
            stream: Some(true),
        };
        let mut req = self.http.post(&endpoint).json(&req_body);
        if let Some(key) = &self.api_key {
            let trimmed = key.expose().trim();
            if !trimmed.is_empty() {
                req = req.bearer_auth(trimmed);
            }
        }
        let mut resp = match req.send().await {
            Ok(r) => r,
            Err(e) => {
                let msg = format!("ai responses stream request failed: {e}");
                self.record_provider_telemetry(
                    "responses_stream",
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
                "responses_stream",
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
        if content_type.contains("application/json") && !content_type.contains("text/event-stream")
        {
            let val: Value = match resp.json().await {
                Ok(v) => v,
                Err(e) => {
                    let msg = format!("invalid responses api json: {e}");
                    self.record_provider_telemetry(
                        "responses_stream",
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
            let Some(text) = extract_responses_text(&val) else {
                let msg = "responses api returned empty output";
                self.record_provider_telemetry(
                    "responses_stream",
                    false,
                    0,
                    latency_ms,
                    usage,
                    Some(msg),
                );
                return Err(CoreError::Protocol(msg.to_owned()));
            };
            self.record_provider_telemetry(
                "responses_stream",
                false,
                0,
                latency_ms,
                usage,
                None,
            );
            on_delta(text.clone());
            return Ok(text);
        }

        let mut raw_body = Vec::new();
        let mut line_buf = Vec::new();
        let mut acc = ResponsesSseAcc::default();

        while !acc.done {
            let chunk = match resp.chunk().await {
                Ok(Some(c)) => c,
                Ok(None) => break,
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
            raw_body.extend_from_slice(&chunk);
            line_buf.extend_from_slice(&chunk);
            while let Some(pos) = line_buf.iter().position(|&b| b == b'\n') {
                let line_bytes: Vec<u8> = line_buf.drain(..=pos).collect();
                let line = String::from_utf8_lossy(&line_bytes[..line_bytes.len() - 1]);
                acc.feed_line(&line, Some(on_delta));
                if acc.done {
                    break;
                }
            }
        }
        if !acc.done && !line_buf.is_empty() {
            let line = String::from_utf8_lossy(&line_buf);
            acc.feed_line(&line, Some(on_delta));
        }

        let latency_ms = started.elapsed().as_millis() as u64;
        if let Some(err) = acc.stream_err {
            let msg = err.to_string();
            self.record_provider_telemetry(
                "responses_stream",
                false,
                acc.reasoning_chunks,
                latency_ms,
                acc.usage,
                Some(&msg),
            );
            return Err(err);
        }

        if acc.full_text.is_empty()
            && let Ok(val) = serde_json::from_slice::<Value>(&raw_body)
            && let Some(text) = extract_responses_text(&val)
        {
            acc.usage = extract_responses_usage(&val).or(acc.usage);
            self.record_provider_telemetry(
                "responses_stream",
                false,
                acc.reasoning_chunks,
                latency_ms,
                acc.usage,
                None,
            );
            on_delta(text.clone());
            return Ok(text);
        }

        if acc.full_text.trim().is_empty() {
            let msg = "responses api stream returned empty output";
            self.record_provider_telemetry(
                "responses_stream",
                false,
                acc.reasoning_chunks,
                latency_ms,
                acc.usage,
                Some(msg),
            );
            return Err(CoreError::Protocol(msg.to_owned()));
        }
        self.record_provider_telemetry(
            "responses_stream",
            false,
            acc.reasoning_chunks,
            latency_ms,
            acc.usage,
            None,
        );
        Ok(acc.full_text)
    }
}

#[derive(Default)]
struct ResponsesSseAcc {
    current_event: String,
    full_text: String,
    done: bool,
    stream_err: Option<CoreError>,
    reasoning_chunks: u64,
    usage: Option<ResponsesUsage>,
}

impl ResponsesSseAcc {
    fn feed_line(&mut self, raw_line: &str, on_delta: Option<&mut (dyn FnMut(String) + Send)>) {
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
        let mut chunk_to_emit: Option<String> = None;
        match ev_type {
            "response.output_text.delta" => {
                if let Some(delta) = val.get("delta").and_then(Value::as_str)
                    && !delta.is_empty()
                {
                    chunk_to_emit = Some(delta.to_owned());
                }
            }
            "response.output_text.done" => {
                if self.full_text.is_empty()
                    && let Some(text) = val.get("text").and_then(extract_text_field)
                    && !text.trim().is_empty()
                {
                    chunk_to_emit = Some(text.to_owned());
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
                        chunk_to_emit = Some(text.to_owned());
                    }
                }
            }
            "response.reasoning_summary_text.delta"
            | "response.reasoning_text.delta"
            | "response.reasoning_summary_text.done"
            | "response.reasoning_text.done"
            | "response.reasoning_summary_part.added"
            | "response.reasoning_summary_part.done" => {
                self.reasoning_chunks += 1;
            }
            "response.completed" => {
                if let Some(resp_obj) = val.get("response") {
                    self.usage = extract_responses_usage(resp_obj).or(self.usage);
                    if self.full_text.is_empty()
                        && let Some(text) = extract_responses_text(resp_obj)
                    {
                        chunk_to_emit = Some(text);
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
        if let Some(chunk) = chunk_to_emit {
            self.full_text.push_str(&chunk);
            if let Some(cb) = on_delta {
                cb(chunk);
            }
        }
    }
}

pub(crate) fn parse_responses_sse_body(body: &str) -> Result<(Option<String>, Option<ResponsesUsage>)> {
    let mut acc = ResponsesSseAcc::default();
    for line in body.lines() {
        acc.feed_line(line, None);
        if acc.done {
            break;
        }
    }
    if let Some(err) = acc.stream_err {
        return Err(err);
    }
    let text = (!acc.full_text.trim().is_empty()).then(|| acc.full_text.trim().to_owned());
    Ok((text, acc.usage))
}

fn has_chat_reasoning_delta(val: &Value) -> bool {
    val.get("choices")
        .and_then(Value::as_array)
        .and_then(|arr| arr.first())
        .and_then(|c| c.get("delta"))
        .and_then(|d| d.get("reasoning_content").or_else(|| d.get("reasoning")))
        .and_then(Value::as_str)
        .is_some_and(|s| !s.is_empty())
}

pub(crate) fn extract_chat_delta_text(val: &Value) -> Option<String> {
    let choice = val.get("choices")?.as_array()?.first()?;
    if let Some(delta) = choice.get("delta") {
        if let Some(s) = delta.get("content").and_then(Value::as_str)
            && !s.is_empty()
        {
            return Some(s.to_owned());
        }
        if let Some(parts) = delta.get("content").and_then(Value::as_array) {
            let joined: String = parts
                .iter()
                .filter_map(|p| p.get("text").and_then(Value::as_str))
                .collect();
            if !joined.is_empty() {
                return Some(joined);
            }
        }
    }
    if let Some(message) = choice.get("message")
        && let Some(s) = message.get("content").and_then(Value::as_str)
        && !s.is_empty()
    {
        return Some(s.to_owned());
    }
    None
}
