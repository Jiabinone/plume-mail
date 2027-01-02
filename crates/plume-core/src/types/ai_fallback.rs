use serde::{Deserialize, Serialize};

use super::{
    AiAutopilotConfig, AiBackend, AiCliPreset, AiCliProtocol, AiConfig, AiScenarioRoutes,
    OpenAiProtocol,
};

fn default_max_retries() -> u8 {
    1
}

fn default_circuit_breaker_threshold() -> u8 {
    3
}

fn default_circuit_cooldown_secs() -> u64 {
    60
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiFallbackConfig {
    #[serde(default)]
    pub enabled: bool,
    #[serde(default)]
    pub backend: AiBackend,
    #[serde(default)]
    pub api_protocol: OpenAiProtocol,
    #[serde(default)]
    pub base_url: String,
    #[serde(default)]
    pub model: String,
    #[serde(default)]
    pub api_key_vault_id: Option<String>,
    #[serde(default)]
    pub cli_preset: AiCliPreset,
    #[serde(default)]
    pub cli_protocol: AiCliProtocol,
    #[serde(default)]
    pub cli_command: String,
    #[serde(default)]
    pub cli_model: String,
    #[serde(default = "default_max_retries")]
    pub max_retries: u8,
    #[serde(default = "default_circuit_breaker_threshold")]
    pub circuit_breaker_threshold: u8,
    #[serde(default = "default_circuit_cooldown_secs")]
    pub circuit_cooldown_secs: u64,
}

impl Default for AiFallbackConfig {
    fn default() -> Self {
        Self {
            enabled: false,
            backend: AiBackend::Api,
            api_protocol: OpenAiProtocol::Auto,
            base_url: String::new(),
            model: String::new(),
            api_key_vault_id: None,
            cli_preset: AiCliPreset::Agy,
            cli_protocol: AiCliProtocol::AcpFirst,
            cli_command: String::new(),
            cli_model: String::new(),
            max_retries: default_max_retries(),
            circuit_breaker_threshold: default_circuit_breaker_threshold(),
            circuit_cooldown_secs: default_circuit_cooldown_secs(),
        }
    }
}

impl AiFallbackConfig {
    pub fn effective_max_retries(&self) -> u8 {
        self.max_retries.min(3)
    }

    pub fn effective_threshold(&self) -> u8 {
        self.circuit_breaker_threshold.clamp(2, 10)
    }

    pub fn effective_cooldown_secs(&self) -> u64 {
        self.circuit_cooldown_secs.clamp(15, 600)
    }

    /// Returns `true` if the fallback target has enough backend fields to execute a probe or failover.
    pub fn has_valid_target(&self) -> bool {
        match self.backend {
            AiBackend::Api => !self.base_url.trim().is_empty() && !self.model.trim().is_empty(),
            AiBackend::Cli => match self.cli_preset {
                AiCliPreset::Custom => !self.cli_command.trim().is_empty(),
                AiCliPreset::Agy | AiCliPreset::Codex => true,
            },
        }
    }

    /// Returns `true` when fallback cascade is enabled and its target backend is configured.
    pub fn is_configured(&self) -> bool {
        self.enabled && self.has_valid_target()
    }

    /// Concise display label for telemetry & resilience status views.
    pub fn target_label(&self) -> String {
        match self.backend {
            AiBackend::Api => {
                let model = self.model.trim();
                let base = self.base_url.trim();
                if model.is_empty() && base.is_empty() {
                    "unconfigured".to_owned()
                } else if model.is_empty() {
                    base.to_owned()
                } else {
                    model.to_owned()
                }
            }
            AiBackend::Cli => {
                let model = self.cli_model.trim();
                if !model.is_empty() {
                    format!("cli:{:?}:{model}", self.cli_preset).to_ascii_lowercase()
                } else {
                    format!("cli:{:?}", self.cli_preset).to_ascii_lowercase()
                }
            }
        }
    }

    /// Builds a standalone `AiConfig` representing the fallback backend with nested fallback
    /// disabled to guarantee single-hop failover with zero recursion.
    pub fn to_ai_config(&self, primary: &AiConfig) -> AiConfig {
        AiConfig {
            enabled: true,
            backend: self.backend,
            api_protocol: self.api_protocol,
            reasoning_effort: primary.reasoning_effort,
            base_url: self.base_url.clone(),
            model: self.model.clone(),
            api_key_vault_id: self.api_key_vault_id.clone(),
            cli_preset: self.cli_preset,
            cli_protocol: self.cli_protocol,
            cli_command: self.cli_command.clone(),
            cli_model: self.cli_model.clone(),
            cli_timeout_secs: primary.cli_timeout_secs,
            target_language: primary.target_language.clone(),
            output_language: primary.output_language.clone(),
            auto_summarize: primary.auto_summarize,
            proxy: primary.proxy.clone(),
            scenario_routes: AiScenarioRoutes::default(),
            fallback: AiFallbackConfig {
                enabled: false,
                max_retries: 0,
                ..AiFallbackConfig::default()
            },
            autopilot: AiAutopilotConfig::default(),
        }
    }
}
