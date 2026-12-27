use plume_core::{AiConfig, AiSummaryResult, AiTodoItem, CoreError, Result, SecretValue};
use serde::{Deserialize, Serialize};

#[derive(Clone)]
pub struct AiClient {
    config: AiConfig,
    api_key: Option<SecretValue>,
    http: reqwest::Client,
}

#[derive(Serialize)]
struct ChatRequest<'a> {
    model: &'a str,
    messages: Vec<ChatMessage<'a>>,
    temperature: f32,
}

#[derive(Serialize)]
struct ChatMessage<'a> {
    role: &'a str,
    content: &'a str,
}

#[derive(Deserialize)]
struct ChatResponse {
    choices: Vec<ChatChoice>,
}

#[derive(Deserialize)]
struct ChatChoice {
    message: ChatChoiceMessage,
}

#[derive(Deserialize)]
struct ChatChoiceMessage {
    content: String,
}

impl AiClient {
    pub fn new(config: AiConfig, api_key: Option<SecretValue>) -> Result<Self> {
        let mut builder = reqwest::Client::builder()
            .timeout(std::time::Duration::from_secs(45))
            .user_agent("Plume-AI/0.1");
        if let Some(p) = config.proxy.as_deref().filter(|s| !s.trim().is_empty()) {
            let proxy = reqwest::Proxy::all(p)
                .map_err(|e| CoreError::Proxy(format!("invalid ai proxy: {e}")))?;
            builder = builder.proxy(proxy);
        }
        let http = builder
            .build()
            .map_err(|e| CoreError::Network(format!("build ai client: {e}")))?;
        Ok(Self {
            config,
            api_key,
            http,
        })
    }

    async fn complete(&self, system: &str, user: &str) -> Result<String> {
        let endpoint = format!(
            "{}/chat/completions",
            self.config.base_url.trim_end_matches('/')
        );
        let req_body = ChatRequest {
            model: &self.config.model,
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
            temperature: 0.2,
        };
        let mut req = self.http.post(&endpoint).json(&req_body);
        if let Some(key) = &self.api_key {
            req = req.bearer_auth(key.expose());
        }
        let resp = req
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("ai request failed: {e}")))?;
        if !resp.status().is_success() {
            let status = resp.status();
            let text = resp.text().await.unwrap_or_default();
            return Err(CoreError::Protocol(format!("ai error {status}: {text}")));
        }
        let parsed: ChatResponse = resp
            .json()
            .await
            .map_err(|e| CoreError::Protocol(format!("invalid ai response json: {e}")))?;
        parsed
            .choices
            .into_iter()
            .next()
            .map(|c| c.message.content.trim().to_owned())
            .ok_or_else(|| CoreError::Protocol("ai returned empty choices".to_owned()))
    }

    pub async fn summarize(&self, subject: &str, body: &str) -> Result<AiSummaryResult> {
        let prompt = format!(
            "Subject: {subject}\n\nBody:\n{}",
            body.chars().take(6000).collect::<String>()
        );
        let raw = self
            .complete(
                "You are a concise email assistant. Return JSON strictly matching {\"tldr\": \"...\", \"bullet_points\": [\"...\"]}. Respond in the email's language.",
                &prompt,
            )
            .await?;
        let cleaned = strip_code_fences(&raw);
        if let Ok(parsed) = serde_json::from_str::<AiSummaryResult>(cleaned) {
            return Ok(parsed);
        }
        Ok(AiSummaryResult {
            tldr: raw,
            bullet_points: Vec::new(),
        })
    }

    pub async fn translate(
        &self,
        subject: &str,
        body: &str,
        target_language: &str,
    ) -> Result<(String, String)> {
        let prompt = format!(
            "Target language: {target_language}\nSubject: {subject}\n\nBody:\n{}",
            body.chars().take(6000).collect::<String>()
        );
        let raw = self
            .complete(
                "Translate the email subject and body accurately into the target language. Return JSON strictly matching {\"translated_subject\": \"...\", \"translated_body\": \"...\"}.",
                &prompt,
            )
            .await?;
        let cleaned = strip_code_fences(&raw);
        #[derive(Deserialize)]
        struct TransOut {
            translated_subject: String,
            translated_body: String,
        }
        if let Ok(parsed) = serde_json::from_str::<TransOut>(cleaned) {
            return Ok((parsed.translated_subject, parsed.translated_body));
        }
        Ok((subject.to_owned(), raw))
    }

    pub async fn extract_todos(&self, subject: &str, body: &str) -> Result<Vec<AiTodoItem>> {
        let prompt = format!(
            "Subject: {subject}\n\nBody:\n{}",
            body.chars().take(6000).collect::<String>()
        );
        let raw = self
            .complete(
                "Extract actionable to-do items from this email. Return a JSON array of objects: [{\"task\": \"...\", \"due_hint\": null or \"...\"}]. Return [] if no action is required.",
                &prompt,
            )
            .await?;
        let cleaned = strip_code_fences(&raw);
        Ok(serde_json::from_str::<Vec<AiTodoItem>>(cleaned).unwrap_or_default())
    }

    pub async fn draft_reply(
        &self,
        subject: &str,
        from: &str,
        body: &str,
        instruction: Option<&str>,
    ) -> Result<(String, String)> {
        let instr = instruction.unwrap_or("Write a polite, concise reply.");
        let prompt = format!(
            "From: {from}\nSubject: {subject}\nInstruction: {instr}\n\nOriginal Email:\n{}",
            body.chars().take(5000).collect::<String>()
        );
        let reply_body = self
            .complete(
                "Draft a natural, concise email reply body only (no subject line, no markdown fences).",
                &prompt,
            )
            .await?;
        let reply_subject = if subject.to_ascii_lowercase().starts_with("re:") {
            subject.to_owned()
        } else {
            format!("Re: {subject}")
        };
        Ok((reply_subject, reply_body))
    }
}

fn strip_code_fences(s: &str) -> &str {
    let trimmed = s.trim();
    if let Some(rest) = trimmed.strip_prefix("```json") {
        rest.trim().strip_suffix("```").unwrap_or(rest).trim()
    } else if let Some(rest) = trimmed.strip_prefix("```") {
        rest.trim().strip_suffix("```").unwrap_or(rest).trim()
    } else {
        trimmed
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    #[tokio::test]
    async fn summarize_calls_openai_compatible_endpoint() {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = tokio::spawn(async move {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 4096];
            let _ = sock.read(&mut buf).await.unwrap();
            let body = r#"{"choices":[{"message":{"content":"{\"tldr\":\"Q4 budget approved\",\"bullet_points\":[\"Proceed with hiring\"]}"}}]}"#;
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        });

        let cfg = AiConfig {
            enabled: true,
            base_url: format!("http://{addr}/v1"),
            model: "test-model".to_owned(),
            api_key_vault_id: None,
            target_language: "zh-CN".to_owned(),
            proxy: None,
        };
        let client = AiClient::new(cfg, Some(SecretValue::new("sk-test"))).unwrap();
        let res = client
            .summarize("Budget", "We approved the Q4 budget.")
            .await
            .unwrap();
        assert_eq!(res.tldr, "Q4 budget approved");
        assert_eq!(res.bullet_points, vec!["Proceed with hiring".to_owned()]);
        server.await.unwrap();
    }
}
