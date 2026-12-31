use std::collections::BTreeMap;
use std::time::Instant;

use plume_core::{AiBackend, AiModelInfo, AiTestResult, CoreError, OpenAiProtocol, Result};
use serde::Serialize;
use serde_json::Value;

use crate::AiClient;
use crate::acp;
use crate::cli::{SandboxDirGuard, create_sandbox_dir, expanded_path_env};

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
                let preview = truncate_error(text.trim(), 80);
                AiTestResult {
                    ok: true,
                    message: if preview.is_empty() {
                        "OK".to_owned()
                    } else {
                        preview
                    },
                    protocol_used: Some(protocol_used),
                    latency_ms: started.elapsed().as_millis() as u64,
                }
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

    async fn complete_chat_completions(
        &self,
        base: &str,
        system: &str,
        user: &str,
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
            stream: None,
        };
        let mut req = self.http.post(&endpoint).json(&req_body);
        if let Some(key) = &self.api_key {
            let trimmed = key.expose().trim();
            if !trimmed.is_empty() {
                req = req.bearer_auth(trimmed);
            }
        }
        let resp = req
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("ai request failed: {e}")))?;
        if !resp.status().is_success() {
            let status = resp.status();
            let text = resp.text().await.unwrap_or_default();
            return Err(CoreError::Protocol(format!(
                "ai error {status}: {}",
                truncate_error(&text, 320)
            )));
        }
        let val: Value = resp
            .json()
            .await
            .map_err(|e| CoreError::Protocol(format!("invalid ai response json: {e}")))?;
        extract_chat_completions_text(&val)
            .ok_or_else(|| CoreError::Protocol("ai returned empty choices".to_owned()))
    }

    async fn complete_responses(&self, base: &str, system: &str, user: &str) -> Result<String> {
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
            stream: None,
        };
        let mut req = self.http.post(&endpoint).json(&req_body);
        if let Some(key) = &self.api_key {
            let trimmed = key.expose().trim();
            if !trimmed.is_empty() {
                req = req.bearer_auth(trimmed);
            }
        }
        let resp = req
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("ai responses request failed: {e}")))?;
        if !resp.status().is_success() {
            let status = resp.status();
            let text = resp.text().await.unwrap_or_default();
            return Err(CoreError::Protocol(format!(
                "ai responses error {status}: {}",
                truncate_error(&text, 320)
            )));
        }
        let val: Value = resp
            .json()
            .await
            .map_err(|e| CoreError::Protocol(format!("invalid responses api json: {e}")))?;
        extract_responses_text(&val)
            .ok_or_else(|| CoreError::Protocol("responses api returned empty output".to_owned()))
    }
}

pub(crate) fn is_reasoning_model(model: &str) -> bool {
    let lower = model.trim().to_ascii_lowercase();
    lower.starts_with("o1")
        || lower.starts_with("o3")
        || lower.starts_with("o4")
        || lower.starts_with("gpt-5")
        || lower.contains("codex")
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

pub(crate) fn extract_responses_text(val: &Value) -> Option<String> {
    if let Some(s) = val.get("output_text").and_then(Value::as_str) {
        let trimmed = s.trim();
        if !trimmed.is_empty() {
            return Some(trimmed.to_owned());
        }
    }
    if let Some(outputs) = val.get("output").and_then(Value::as_array) {
        let mut chunks = Vec::new();
        for item in outputs {
            if let Some(contents) = item.get("content").and_then(Value::as_array) {
                for content in contents {
                    let kind = content
                        .get("type")
                        .and_then(Value::as_str)
                        .unwrap_or_default();
                    if (kind == "output_text" || kind == "text" || kind.is_empty())
                        && let Some(text) = content.get("text").and_then(Value::as_str)
                        && !text.trim().is_empty()
                    {
                        chunks.push(text);
                    }
                }
            }
        }
        if !chunks.is_empty() {
            return Some(chunks.join("\n").trim().to_owned());
        }
    }
    None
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
