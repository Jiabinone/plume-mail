mod acp;
mod batch_analyze;
mod batch_analyze_stream;
mod briefing;
mod briefing_stream;
mod cli;
mod complete_stream;
pub mod observability;
mod parsers;
mod providers;
pub mod resilience;
mod rules_search;
mod streaming;
mod streaming_reasoning;
mod streaming_tasks_reasoning;
mod tasks;
mod translation;

#[cfg(test)]
mod tests;

use std::time::{Duration, Instant};

use plume_core::{
    AiBackend, AiConfig, AiScenario, CoreError, MailCategory, Result, RuleAction, RuleCondition,
    RuleMatchMode, SecretValue,
};
use serde::{Deserialize, Serialize};

pub use batch_analyze::{
    AiBatchAnalyzeOutput, AiBatchFactRowOutput, AiBatchTriageItemOutput, BatchEmailInput,
    MAX_BATCH_ANALYZE_MESSAGES, detect_text_language, normalize_batch_mode,
};
pub use cli::detect_local_clis;
pub use observability::{
    AiTelemetryEntry, AiTelemetryEvent, AiTelemetrySink, MAX_AI_TELEMETRY_ENTRIES,
    all_telemetry_entries, clear_ai_telemetry, hydrate_ai_telemetry, record_ai_telemetry,
    set_ai_telemetry_sink, telemetry_entries,
};
pub use parsers::{
    parse_ai_otp_output, parse_polished_email_output, parse_streaming_summary, reply_subject_for,
};
pub use resilience::{
    AiResilienceEvent, AiResilienceSnapshot, CircuitState, is_transient_error, reset_circuit,
    resilience_snapshot,
};
pub use streaming_reasoning::StreamedReasoningOutput;
pub use translation::{
    TranslationGlossaryItem, TranslationReasoningStreamOutput, TranslationStreamOutput,
    parse_streaming_translation_output,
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
    pub(crate) fallback_api_key: Option<SecretValue>,
    pub(crate) is_fallback_client: bool,
    pub(crate) http: reqwest::Client,
    pub(crate) scenario: AiScenario,
    pub(crate) temperature_override: Option<f32>,
}

impl AiClient {
    pub fn new(config: AiConfig, api_key: Option<SecretValue>) -> Result<Self> {
        Self::with_scenario(config, api_key, AiScenario::General, None)
    }

    pub fn for_scenario(
        config: &AiConfig,
        api_key: Option<SecretValue>,
        scenario: AiScenario,
    ) -> Result<Self> {
        let (effective, temperature_override) = config.resolved_for_scenario(scenario);
        Self::with_scenario(effective, api_key, scenario, temperature_override)
    }

    /// Attaches an optional vault-resolved API key for the secondary fallback endpoint.
    pub fn with_fallback_key(mut self, key: Option<SecretValue>) -> Self {
        self.fallback_api_key = key;
        self
    }

    /// Marks this client as a direct fallback/probe client that bypasses the primary circuit breaker.
    pub fn with_fallback_role(mut self, is_fallback: bool) -> Self {
        self.is_fallback_client = is_fallback;
        self
    }

    /// Builds a single-hop fallback `AiClient` when fallback cascade is configured.
    pub fn build_fallback_client(&self) -> Result<Option<Self>> {
        if self.is_fallback_client || !self.config.fallback.is_configured() {
            return Ok(None);
        }
        let fb_config = self.config.fallback.to_ai_config(&self.config);
        let client = Self::with_scenario(
            fb_config,
            self.fallback_api_key.clone(),
            self.scenario,
            self.temperature_override,
        )?
        .with_fallback_role(true);
        Ok(Some(client))
    }

    fn with_scenario(
        config: AiConfig,
        api_key: Option<SecretValue>,
        scenario: AiScenario,
        temperature_override: Option<f32>,
    ) -> Result<Self> {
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
            fallback_api_key: None,
            is_fallback_client: false,
            http,
            scenario,
            temperature_override,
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
        resilience::execute_with_resilience(self, system, user).await
    }

    pub(crate) async fn complete_once_raw(
        &self,
        system: &str,
        user: &str,
    ) -> Result<(String, String)> {
        match self.config.backend {
            AiBackend::Api => self.complete_api(system, user).await,
            AiBackend::Cli => {
                let started = Instant::now();
                let model_label = self.cli_model_label();
                let res = self.complete_cli(system, user).await;
                let latency_ms = started.elapsed().as_millis() as u64;
                match &res {
                    Ok((_, proto)) => {
                        let base_proto = if proto.starts_with("acp") {
                            proto.as_str()
                        } else {
                            "cli"
                        };
                        let tagged_proto = if self.is_fallback_client
                            && !base_proto.ends_with("|fallback")
                        {
                            format!("{base_proto}|fallback")
                        } else {
                            base_proto.to_owned()
                        };
                        record_ai_telemetry(AiTelemetryEvent {
                            scenario: self.scenario,
                            model: &model_label,
                            protocol: &tagged_proto,
                            sse_fallback: false,
                            reasoning_chunks: 0,
                            latency_ms,
                            input_tokens: None,
                            output_tokens: None,
                            reasoning_tokens: None,
                            ok: true,
                            error_summary: None,
                        });
                    }
                    Err(err) => {
                        let msg = err.to_string();
                        let tagged_proto = if self.is_fallback_client {
                            "cli|fallback"
                        } else {
                            "cli"
                        };
                        record_ai_telemetry(AiTelemetryEvent {
                            scenario: self.scenario,
                            model: &model_label,
                            protocol: tagged_proto,
                            sse_fallback: false,
                            reasoning_chunks: 0,
                            latency_ms,
                            input_tokens: None,
                            output_tokens: None,
                            reasoning_tokens: None,
                            ok: false,
                            error_summary: Some(&msg),
                        });
                    }
                }
                res
            }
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
            AiBackend::Cli => {
                let started = Instant::now();
                let model_label = self.cli_model_label();
                let res = self.complete_cli_stream(system, user, &mut on_delta).await;
                let latency_ms = started.elapsed().as_millis() as u64;
                match &res {
                    Ok(_) => record_ai_telemetry(AiTelemetryEvent {
                        scenario: self.scenario,
                        model: &model_label,
                        protocol: "cli",
                        sse_fallback: false,
                        reasoning_chunks: 0,
                        latency_ms,
                        input_tokens: None,
                        output_tokens: None,
                        reasoning_tokens: None,
                        ok: true,
                        error_summary: None,
                    }),
                    Err(err) => {
                        let msg = err.to_string();
                        record_ai_telemetry(AiTelemetryEvent {
                            scenario: self.scenario,
                            model: &model_label,
                            protocol: "cli",
                            sse_fallback: false,
                            reasoning_chunks: 0,
                            latency_ms,
                            input_tokens: None,
                            output_tokens: None,
                            reasoning_tokens: None,
                            ok: false,
                            error_summary: Some(&msg),
                        });
                    }
                }
                res
            }
        }
    }

    fn cli_model_label(&self) -> String {
        let m = self.config.cli_model.trim();
        if !m.is_empty() {
            m.to_owned()
        } else {
            format!("cli:{:?}", self.config.cli_preset).to_ascii_lowercase()
        }
    }
}
