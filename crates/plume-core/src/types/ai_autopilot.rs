#![forbid(unsafe_code)]

use serde::{Deserialize, Serialize};
use std::collections::HashSet;

use super::default_true;

pub const AI_AUTOPILOT_MIN_DAILY_CALL_CAP: u32 = 1;
pub const AI_AUTOPILOT_MAX_DAILY_CALL_CAP: u32 = 500;
pub const AI_AUTOPILOT_DEFAULT_DAILY_CALL_CAP: u32 = 40;

pub const AI_AUTOPILOT_MIN_DAILY_TOKEN_CAP: u64 = 5_000;
pub const AI_AUTOPILOT_MAX_DAILY_TOKEN_CAP: u64 = 5_000_000;
pub const AI_AUTOPILOT_DEFAULT_DAILY_TOKEN_CAP: u64 = 120_000;

pub const AI_AUTOPILOT_MIN_MAX_PER_TICK: u8 = 1;
pub const AI_AUTOPILOT_MAX_MAX_PER_TICK: u8 = 10;
pub const AI_AUTOPILOT_DEFAULT_MAX_PER_TICK: u8 = 3;

fn default_daily_call_cap() -> u32 {
    AI_AUTOPILOT_DEFAULT_DAILY_CALL_CAP
}

fn default_daily_token_cap() -> u64 {
    AI_AUTOPILOT_DEFAULT_DAILY_TOKEN_CAP
}

fn default_max_per_tick() -> u8 {
    AI_AUTOPILOT_DEFAULT_MAX_PER_TICK
}

/// Normalizes a sender domain entry for autopilot privacy exclusion lists.
///
/// Strips whitespace, leading `@`, `*.`, `.`, optional URL scheme/path, and lowercases.
/// Returns `None` if the input is empty, contains whitespace, lacks a dot, or exceeds 253 chars.
pub fn normalize_autopilot_domain(raw: &str) -> Option<String> {
    let mut cleaned = raw.trim().to_ascii_lowercase();
    if let Some(rest) = cleaned.strip_prefix("https://") {
        cleaned = rest.to_owned();
    } else if let Some(rest) = cleaned.strip_prefix("http://") {
        cleaned = rest.to_owned();
    }
    if let Some((_, after_at)) = cleaned.rsplit_once('@') {
        cleaned = after_at.to_owned();
    }
    if let Some((host, _)) = cleaned.split_once('/') {
        cleaned = host.to_owned();
    }
    if let Some((host, _)) = cleaned.split_once(':') {
        cleaned = host.to_owned();
    }
    let cleaned = cleaned
        .trim_start_matches("*.")
        .trim_start_matches('.')
        .trim_end_matches('.')
        .trim();

    if cleaned.is_empty()
        || cleaned.len() > 253
        || !cleaned.contains('.')
        || cleaned.chars().any(|c| c.is_whitespace() || c.is_control())
        || cleaned.contains("..")
    {
        return None;
    }
    Some(cleaned.to_owned())
}

/// Extracts a normalized lowercase domain from an email address (`user@example.com` -> `example.com`).
pub fn extract_autopilot_sender_domain(address: &str) -> String {
    let trimmed = address.trim().trim_matches(|c| c == '<' || c == '>');
    let raw_domain = trimmed
        .rsplit_once('@')
        .map(|(_, d)| d)
        .unwrap_or(trimmed);
    normalize_autopilot_domain(raw_domain).unwrap_or_else(|| raw_domain.trim().to_ascii_lowercase())
}

/// Persistent configuration for background AI pre-translation, smart triage,
/// privacy domain exclusions, and hard daily call/token budget caps.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiAutopilotConfig {
    #[serde(default)]
    pub enabled: bool,
    #[serde(default = "default_true")]
    pub pretranslate_foreign: bool,
    #[serde(default = "default_true")]
    pub auto_classify_inbox: bool,
    #[serde(default = "default_true")]
    pub vip_and_primary_only: bool,
    #[serde(default)]
    pub excluded_sender_domains: Vec<String>,
    #[serde(default = "default_daily_call_cap")]
    pub daily_call_cap: u32,
    #[serde(default = "default_daily_token_cap")]
    pub daily_token_cap: u64,
    #[serde(default = "default_max_per_tick")]
    pub max_per_tick: u8,
}

impl Default for AiAutopilotConfig {
    fn default() -> Self {
        Self {
            enabled: false,
            pretranslate_foreign: true,
            auto_classify_inbox: true,
            vip_and_primary_only: true,
            excluded_sender_domains: Vec::new(),
            daily_call_cap: default_daily_call_cap(),
            daily_token_cap: default_daily_token_cap(),
            max_per_tick: default_max_per_tick(),
        }
    }
}

impl AiAutopilotConfig {
    /// Returns a clamped and normalized copy safe for daemon execution and budget enforcement.
    pub fn sanitized(&self) -> Self {
        let mut seen = HashSet::new();
        let mut domains = Vec::with_capacity(self.excluded_sender_domains.len());
        for raw in &self.excluded_sender_domains {
            if let Some(norm) = normalize_autopilot_domain(raw)
                && seen.insert(norm.clone())
            {
                domains.push(norm);
            }
        }
        Self {
            enabled: self.enabled,
            pretranslate_foreign: self.pretranslate_foreign,
            auto_classify_inbox: self.auto_classify_inbox,
            vip_and_primary_only: self.vip_and_primary_only,
            excluded_sender_domains: domains,
            daily_call_cap: self
                .daily_call_cap
                .clamp(AI_AUTOPILOT_MIN_DAILY_CALL_CAP, AI_AUTOPILOT_MAX_DAILY_CALL_CAP),
            daily_token_cap: self
                .daily_token_cap
                .clamp(AI_AUTOPILOT_MIN_DAILY_TOKEN_CAP, AI_AUTOPILOT_MAX_DAILY_TOKEN_CAP),
            max_per_tick: self
                .max_per_tick
                .clamp(AI_AUTOPILOT_MIN_MAX_PER_TICK, AI_AUTOPILOT_MAX_MAX_PER_TICK),
        }
    }

    /// Returns `true` if `sender_domain` matches any configured excluded domain
    /// (exact match or subdomain suffix match).
    pub fn is_domain_excluded(&self, sender_domain: &str) -> bool {
        let Some(candidate) = normalize_autopilot_domain(sender_domain) else {
            return false;
        };
        self.excluded_sender_domains.iter().any(|entry| {
            let Some(rule) = normalize_autopilot_domain(entry) else {
                return false;
            };
            candidate == rule
                || (candidate.len() > rule.len()
                    && candidate.ends_with(&rule)
                    && candidate.as_bytes().get(candidate.len() - rule.len() - 1) == Some(&b'.'))
        })
    }
}
