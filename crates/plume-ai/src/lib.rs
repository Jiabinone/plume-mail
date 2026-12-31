mod acp;
mod briefing;
mod cli;
mod parsers;
mod providers;
mod rules_search;
mod streaming;
mod tasks;

#[cfg(test)]
mod tests;

use std::time::Duration;

use plume_core::{
    AiBackend, AiConfig, CoreError, MailCategory, Result, RuleAction, RuleCondition, RuleMatchMode,
    SecretValue,
};
use serde::{Deserialize, Serialize};

pub use cli::detect_local_clis;
pub use parsers::{
    parse_ai_otp_output, parse_polished_email_output, parse_streaming_summary, reply_subject_for,
};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiClassification {
    pub category: MailCategory,
    pub reason: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiOtpResult {
    pub is_otp: bool,
    pub code: Option<String>,
    pub service: Option<String>,
}

#[derive(Debug, Clone, Copy)]
pub struct SubscriptionDigestInput<'a> {
    pub message_id: &'a str,
    pub sender_name: &'a str,
    pub subject: &'a str,
    pub snippet: &'a str,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiSubscriptionDigestOutputItem {
    #[serde(default)]
    pub message_id: String,
    #[serde(default)]
    pub sender_name: String,
    #[serde(default)]
    pub subject: String,
    #[serde(default)]
    pub takeaway: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiSubscriptionDigestOutput {
    #[serde(default)]
    pub headline: String,
    #[serde(default)]
    pub items: Vec<AiSubscriptionDigestOutputItem>,
}

/// Structured mail rule draft emitted by the AI model prior to validation and [`MailRule`] construction.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiParsedRuleDraft {
    /// Short, user-facing display name for the proposed rule.
    pub name: String,
    /// Logical combinator (`all` or `any`) across all rule conditions.
    #[serde(default)]
    pub match_mode: RuleMatchMode,
    /// Non-empty list of deterministic matching predicates (1..=10).
    pub conditions: Vec<RuleCondition>,
    /// Non-empty list of non-destructive actions to execute when matched (1..=6).
    pub actions: Vec<RuleAction>,
    /// Whether lower-priority rules should stop executing after this rule matches.
    #[serde(default)]
    pub stop_processing: bool,
    /// Concise explanation describing what the proposed rule matches and does.
    #[serde(default)]
    pub explanation: String,
}

#[derive(Clone)]
pub struct AiClient {
    pub(crate) config: AiConfig,
    pub(crate) api_key: Option<SecretValue>,
    pub(crate) http: reqwest::Client,
}

impl AiClient {
    pub fn new(config: AiConfig, api_key: Option<SecretValue>) -> Result<Self> {
        let mut builder = reqwest::Client::builder()
            .connect_timeout(Duration::from_secs(20))
            .timeout(Duration::from_secs(120))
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

    pub(crate) async fn complete(&self, system: &str, user: &str) -> Result<String> {
        let (text, _) = self.complete_with_meta(system, user).await?;
        Ok(text)
    }

    pub(crate) async fn complete_with_meta(
        &self,
        system: &str,
        user: &str,
    ) -> Result<(String, String)> {
        match self.config.backend {
            AiBackend::Api => self.complete_api(system, user).await,
            AiBackend::Cli => self.complete_cli(system, user).await,
        }
    }

    pub async fn complete_stream<F>(
        &self,
        system: &str,
        user: &str,
        mut on_delta: F,
    ) -> Result<String>
    where
        F: FnMut(String) + Send,
    {
        match self.config.backend {
            AiBackend::Api => self.complete_api_stream(system, user, &mut on_delta).await,
            AiBackend::Cli => self.complete_cli_stream(system, user, &mut on_delta).await,
        }
    }
}
