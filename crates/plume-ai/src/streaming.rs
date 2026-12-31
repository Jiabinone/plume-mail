use plume_core::{CoreError, OpenAiProtocol, Result};
use serde_json::Value;

use crate::AiClient;
use crate::providers::{
    ChatMessage, ChatRequest, ReasoningOptions, ResponsesRequest, extract_chat_completions_text,
    extract_responses_text, is_protocol_fallback_error, is_reasoning_model, truncate_error,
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
        let temperature = if reasoning_effort.is_some() || is_reasoning_model(&self.config.model) {
            None
        } else {
            Some(0.2)
        };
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
        let mut resp = req
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("ai stream request failed: {e}")))?;
        if !resp.status().is_success() {
            let status = resp.status();
            let text = resp.text().await.unwrap_or_default();
            return Err(CoreError::Protocol(format!(
                "ai error {status}: {}",
                truncate_error(&text, 320)
            )));
        }

        let content_type = resp
            .headers()
            .get(reqwest::header::CONTENT_TYPE)
            .and_then(|v| v.to_str().ok())
            .unwrap_or_default()
            .to_ascii_lowercase();
        if content_type.contains("application/json") && !content_type.contains("text/event-stream")
        {
            let val: Value = resp
                .json()
                .await
                .map_err(|e| CoreError::Protocol(format!("invalid ai response json: {e}")))?;
            let text = extract_chat_completions_text(&val)
                .ok_or_else(|| CoreError::Protocol("ai returned empty choices".to_owned()))?;
            on_delta(text.clone());
            return Ok(text);
        }

        let mut full_text = String::new();
        let mut raw_body = Vec::new();
        let mut line_buf = Vec::new();
        let mut done = false;
        let mut stream_err: Option<CoreError> = None;

        let mut handle_line = |line: &str,
                               full_text: &mut String,
                               done: &mut bool,
                               stream_err: &mut Option<CoreError>| {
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
                if let Some(delta) = extract_chat_delta_text(&val)
                    && !delta.is_empty()
                {
                    full_text.push_str(&delta);
                    on_delta(delta);
                }
            }
        };

        while !done
            && let Some(chunk) = resp
                .chunk()
                .await
                .map_err(|e| CoreError::Network(format!("ai stream read failed: {e}")))?
        {
            raw_body.extend_from_slice(&chunk);
            line_buf.extend_from_slice(&chunk);
            while let Some(pos) = line_buf.iter().position(|&b| b == b'\n') {
                let line_bytes: Vec<u8> = line_buf.drain(..=pos).collect();
                let line = String::from_utf8_lossy(&line_bytes[..line_bytes.len() - 1]);
                handle_line(&line, &mut full_text, &mut done, &mut stream_err);
                if done {
                    break;
                }
            }
        }
        if !done && !line_buf.is_empty() {
            let line = String::from_utf8_lossy(&line_buf);
            handle_line(&line, &mut full_text, &mut done, &mut stream_err);
        }

        if let Some(err) = stream_err {
            return Err(err);
        }

        if full_text.is_empty()
            && let Ok(val) = serde_json::from_slice::<Value>(&raw_body)
            && let Some(text) = extract_chat_completions_text(&val)
        {
            on_delta(text.clone());
            return Ok(text);
        }

        if full_text.trim().is_empty() {
            return Err(CoreError::Protocol(
                "ai stream returned empty text".to_owned(),
            ));
        }
        Ok(full_text)
    }

    async fn complete_responses_stream(
        &self,
        base: &str,
        system: &str,
        user: &str,
        on_delta: &mut (dyn FnMut(String) + Send),
    ) -> Result<String> {
        let endpoint = format!("{base}/responses");
        let reasoning = self
            .config
            .reasoning_effort
            .as_api_str()
            .map(|effort| ReasoningOptions { effort });
        let req_body = ResponsesRequest {
            model: self.config.model.trim(),
            instructions: system,
            input: user,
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
        let mut resp = req
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("ai responses stream request failed: {e}")))?;
        if !resp.status().is_success() {
            let status = resp.status();
            let text = resp.text().await.unwrap_or_default();
            return Err(CoreError::Protocol(format!(
                "ai responses error {status}: {}",
                truncate_error(&text, 320)
            )));
        }

        let content_type = resp
            .headers()
            .get(reqwest::header::CONTENT_TYPE)
            .and_then(|v| v.to_str().ok())
            .unwrap_or_default()
            .to_ascii_lowercase();
        if content_type.contains("application/json") && !content_type.contains("text/event-stream")
        {
            let val: Value = resp
                .json()
                .await
                .map_err(|e| CoreError::Protocol(format!("invalid responses api json: {e}")))?;
            let text = extract_responses_text(&val).ok_or_else(|| {
                CoreError::Protocol("responses api returned empty output".to_owned())
            })?;
            on_delta(text.clone());
            return Ok(text);
        }

        let mut full_text = String::new();
        let mut raw_body = Vec::new();
        let mut line_buf = Vec::new();
        let mut current_event = String::new();
        let mut done = false;
        let mut stream_err: Option<CoreError> = None;

        let mut handle_line = |line: &str,
                               current_event: &mut String,
                               full_text: &mut String,
                               done: &mut bool,
                               stream_err: &mut Option<CoreError>| {
            let line = line.trim_end_matches('\r');
            if line.is_empty() {
                current_event.clear();
                return;
            }
            if let Some(ev) = line.strip_prefix("event:") {
                *current_event = ev.trim().to_owned();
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
                *done = true;
                return;
            }
            if let Ok(val) = serde_json::from_str::<Value>(payload) {
                let ev_type = val
                    .get("type")
                    .and_then(Value::as_str)
                    .unwrap_or(current_event.as_str());
                match ev_type {
                    "response.output_text.delta" => {
                        if let Some(delta) = val.get("delta").and_then(Value::as_str)
                            && !delta.is_empty()
                        {
                            full_text.push_str(delta);
                            on_delta(delta.to_owned());
                        }
                    }
                    "response.completed" => {
                        if full_text.is_empty()
                            && let Some(resp_obj) = val.get("response")
                            && let Some(text) = extract_responses_text(resp_obj)
                        {
                            full_text.push_str(&text);
                            on_delta(text);
                        }
                        *done = true;
                    }
                    "response.failed" | "error" => {
                        let msg = val
                            .pointer("/error/message")
                            .or_else(|| val.pointer("/response/error/message"))
                            .and_then(Value::as_str)
                            .unwrap_or("responses stream failed");
                        *stream_err = Some(CoreError::Protocol(msg.to_owned()));
                        *done = true;
                    }
                    _ => {}
                }
            }
        };

        while !done
            && let Some(chunk) = resp
                .chunk()
                .await
                .map_err(|e| CoreError::Network(format!("ai responses stream read failed: {e}")))?
        {
            raw_body.extend_from_slice(&chunk);
            line_buf.extend_from_slice(&chunk);
            while let Some(pos) = line_buf.iter().position(|&b| b == b'\n') {
                let line_bytes: Vec<u8> = line_buf.drain(..=pos).collect();
                let line = String::from_utf8_lossy(&line_bytes[..line_bytes.len() - 1]);
                handle_line(
                    &line,
                    &mut current_event,
                    &mut full_text,
                    &mut done,
                    &mut stream_err,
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
                &mut current_event,
                &mut full_text,
                &mut done,
                &mut stream_err,
            );
        }

        if let Some(err) = stream_err {
            return Err(err);
        }

        if full_text.is_empty()
            && let Ok(val) = serde_json::from_slice::<Value>(&raw_body)
            && let Some(text) = extract_responses_text(&val)
        {
            on_delta(text.clone());
            return Ok(text);
        }

        if full_text.trim().is_empty() {
            return Err(CoreError::Protocol(
                "responses api stream returned empty output".to_owned(),
            ));
        }
        Ok(full_text)
    }
}

fn extract_chat_delta_text(val: &Value) -> Option<String> {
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
