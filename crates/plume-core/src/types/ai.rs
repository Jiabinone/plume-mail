use serde::{Deserialize, Serialize};

use super::{AiAutopilotConfig, AiFallbackConfig, default_true};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AiBackend {
    #[default]
    Api,
    Cli,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum OpenAiProtocol {
    #[default]
    Auto,
    ChatCompletions,
    Responses,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ReasoningEffort {
    #[default]
    Default,
    None,
    Low,
    Medium,
    High,
    Xhigh,
}

impl ReasoningEffort {
    pub fn as_api_str(self) -> Option<&'static str> {
        match self {
            Self::Default => None,
            Self::None => Some("none"),
            Self::Low => Some("low"),
            Self::Medium => Some("medium"),
            Self::High => Some("high"),
            Self::Xhigh => Some("xhigh"),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AiCliPreset {
    #[default]
    Agy,
    Codex,
    Custom,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AiCliProtocol {
    #[default]
    AcpFirst,
    Acp,
    Headless,
}

fn default_cli_timeout_secs() -> u64 {
    90
}

fn default_ai_output_lang() -> String {
    "follow_target".to_owned()
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiModelInfo {
    pub id: String,
    #[serde(default)]
    pub owned_by: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiCliInfo {
    pub preset: AiCliPreset,
    pub name: String,
    pub binary_name: String,
    #[serde(default)]
    pub path: Option<String>,
    pub available: bool,
    #[serde(default)]
    pub acp_available: bool,
    #[serde(default)]
    pub acp_path: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiTestResult {
    pub ok: bool,
    pub message: String,
    #[serde(default)]
    pub protocol_used: Option<String>,
    pub latency_ms: u64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AiScenario {
    Translation,
    Analysis,
    Compose,
    Triage,
    #[default]
    General,
}

impl AiScenario {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Translation => "translation",
            Self::Analysis => "analysis",
            Self::Compose => "compose",
            Self::Triage => "triage",
            Self::General => "general",
        }
    }
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiScenarioRoute {
    #[serde(default)]
    pub enabled: bool,
    #[serde(default)]
    pub model: Option<String>,
    #[serde(default)]
    pub reasoning_effort: Option<ReasoningEffort>,
    #[serde(default)]
    pub temperature_x100: Option<u16>,
    #[serde(default)]
    pub output_language: Option<String>,
}

impl AiScenarioRoute {
    pub fn temperature_f32(&self) -> Option<f32> {
        self.temperature_x100.map(|v| f32::from(v.min(150)) / 100.0)
    }
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiScenarioRoutes {
    #[serde(default)]
    pub translation: AiScenarioRoute,
    #[serde(default)]
    pub analysis: AiScenarioRoute,
    #[serde(default)]
    pub compose: AiScenarioRoute,
    #[serde(default)]
    pub triage: AiScenarioRoute,
}

impl AiScenarioRoutes {
    pub fn route_for(&self, scenario: AiScenario) -> Option<&AiScenarioRoute> {
        match scenario {
            AiScenario::Translation => Some(&self.translation),
            AiScenario::Analysis => Some(&self.analysis),
            AiScenario::Compose => Some(&self.compose),
            AiScenario::Triage => Some(&self.triage),
            AiScenario::General => None,
        }
    }

    pub fn active_override_count(&self) -> usize {
        [&self.translation, &self.analysis, &self.compose, &self.triage]
            .into_iter()
            .filter(|r| r.enabled)
            .count()
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiConfig {
    pub enabled: bool,
    #[serde(default)]
    pub backend: AiBackend,
    #[serde(default)]
    pub api_protocol: OpenAiProtocol,
    #[serde(default)]
    pub reasoning_effort: ReasoningEffort,
    pub base_url: String,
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
    #[serde(default = "default_cli_timeout_secs")]
    pub cli_timeout_secs: u64,
    #[serde(default = "default_target_lang")]
    pub target_language: String,
    #[serde(default = "default_ai_output_lang")]
    pub output_language: String,
    #[serde(default)]
    pub auto_summarize: bool,
    #[serde(default)]
    pub proxy: Option<String>,
    #[serde(default)]
    pub scenario_routes: AiScenarioRoutes,
    #[serde(default)]
    pub fallback: AiFallbackConfig,
    #[serde(default)]
    pub autopilot: AiAutopilotConfig,
}

impl AiConfig {
    /// Returns `true` when AI is enabled and its active backend has minimum required configuration.
    pub fn is_configured(&self) -> bool {
        if !self.enabled {
            return false;
        }
        match self.backend {
            AiBackend::Api => !self.base_url.trim().is_empty() && !self.model.trim().is_empty(),
            AiBackend::Cli => match self.cli_preset {
                AiCliPreset::Custom => !self.cli_command.trim().is_empty(),
                AiCliPreset::Agy | AiCliPreset::Codex => true,
            },
        }
    }

    pub fn resolved_output_language(&self, override_lang: Option<&str>) -> Option<String> {
        let raw = override_lang
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .unwrap_or_else(|| self.output_language.trim());
        if raw.eq_ignore_ascii_case("auto") {
            None
        } else if raw.is_empty() || raw.eq_ignore_ascii_case("follow_target") {
            let target = self.target_language.trim();
            if target.is_empty() {
                None
            } else {
                Some(target.to_owned())
            }
        } else {
            Some(raw.to_owned())
        }
    }

    /// Resolves an effective `AiConfig` and optional temperature override for a given scenario.
    /// When the scenario route is disabled (or `General`), inherits global `AiConfig` verbatim.
    pub fn resolved_for_scenario(&self, scenario: AiScenario) -> (AiConfig, Option<f32>) {
        let Some(route) = self.scenario_routes.route_for(scenario) else {
            return (self.clone(), None);
        };
        if !route.enabled {
            return (self.clone(), None);
        }

        let mut effective = self.clone();
        if let Some(model) = route
            .model
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
        {
            match effective.backend {
                AiBackend::Api => effective.model = model.to_owned(),
                AiBackend::Cli => effective.cli_model = model.to_owned(),
            }
        }
        if let Some(effort) = route.reasoning_effort {
            effective.reasoning_effort = effort;
        }
        if let Some(lang) = route
            .output_language
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
        {
            effective.output_language = lang.to_owned();
        }
        (effective, route.temperature_f32())
    }
}

impl Default for AiConfig {
    fn default() -> Self {
        Self {
            enabled: false,
            backend: AiBackend::Api,
            api_protocol: OpenAiProtocol::Auto,
            reasoning_effort: ReasoningEffort::Default,
            base_url: "https://api.openai.com/v1".to_owned(),
            model: "gpt-4o-mini".to_owned(),
            api_key_vault_id: None,
            cli_preset: AiCliPreset::Agy,
            cli_protocol: AiCliProtocol::AcpFirst,
            cli_command: String::new(),
            cli_model: String::new(),
            cli_timeout_secs: default_cli_timeout_secs(),
            target_language: default_target_lang(),
            output_language: default_ai_output_lang(),
            auto_summarize: false,
            proxy: None,
            scenario_routes: AiScenarioRoutes::default(),
            fallback: AiFallbackConfig::default(),
            autopilot: AiAutopilotConfig::default(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AppSettings {
    #[serde(default = "default_language")]
    pub language: String,
    #[serde(default = "default_true")]
    pub block_remote_images: bool,
    #[serde(default = "default_undo_secs")]
    pub default_undo_window_secs: u64,
    #[serde(default)]
    pub auto_copy_otp: bool,
    #[serde(default = "default_true")]
    pub notifications_enabled: bool,
    #[serde(default = "default_true")]
    pub imap_idle_enabled: bool,
    #[serde(default = "default_background_sync_interval_secs")]
    pub background_sync_interval_secs: u64,
    #[serde(default = "default_temp_domain")]
    pub temp_mail_domain: String,
    #[serde(default)]
    pub ai: AiConfig,
}

impl Default for AppSettings {
    fn default() -> Self {
        Self {
            language: default_language(),
            block_remote_images: true,
            default_undo_window_secs: default_undo_secs(),
            auto_copy_otp: false,
            notifications_enabled: true,
            imap_idle_enabled: true,
            background_sync_interval_secs: default_background_sync_interval_secs(),
            temp_mail_domain: default_temp_domain(),
            ai: AiConfig::default(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiSummaryResult {
    pub tldr: String,
    pub bullet_points: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiTodoItem {
    pub task: String,
    pub due_hint: Option<String>,
}

fn default_undo_secs() -> u64 {
    5
}

fn default_target_lang() -> String {
    "zh-CN".to_owned()
}

fn default_temp_domain() -> String {
    "temp.plume.local".to_owned()
}

fn default_language() -> String {
    "system".to_owned()
}

fn default_background_sync_interval_secs() -> u64 {
    60
}
