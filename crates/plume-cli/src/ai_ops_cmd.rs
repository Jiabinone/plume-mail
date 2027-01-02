#![forbid(unsafe_code)]

use crate::commands::rpc_req;
use clap::Subcommand;
use plume_core::{AI_AUTOPILOT_MAX_MAX_PER_TICK, AI_AUTOPILOT_MIN_MAX_PER_TICK, AiConfig};
use plume_protocol::{
    AiAutopilotRunNowParams, AiTestFallbackParams, RpcRequest, TranslationGlossaryDeleteParams,
    TranslationGlossaryListParams, TranslationGlossaryMatchPreviewParams,
    TranslationGlossaryUpsertItem, TranslationGlossaryUpsertParams, TranslationMemoryDeleteParams,
    TranslationMemoryListParams, TranslationMemoryPurgeParams,
};
use serde_json::json;

pub const MAX_GLOSSARY_PREVIEW_LIMIT: usize = 100;
pub const MAX_MEMORY_LIST_LIMIT: usize = 200;
pub const MAX_MEMORY_PURGE_DAYS: u32 = 3650;

/// Subcommands under `plume ai glossary`.
#[derive(Debug, Clone, Subcommand)]
pub enum AiGlossaryAction {
    /// List SQLite translation glossary rules
    List {
        #[arg(long)]
        enabled_only: bool,
        #[arg(long)]
        query: Option<String>,
        #[arg(long)]
        domain: Option<String>,
    },
    /// Insert or update a SQLite translation glossary rule
    Upsert {
        #[arg(long)]
        id: Option<String>,
        #[arg(long)]
        source: String,
        #[arg(long)]
        target: Option<String>,
        #[arg(long)]
        preserve_original: bool,
        #[arg(long)]
        note: Option<String>,
        #[arg(long, default_value = "general")]
        domain: String,
        #[arg(long)]
        enabled: Option<bool>,
    },
    /// Delete a SQLite translation glossary rule by ID
    Delete { id: String },
    /// Preview which enabled glossary rules match the supplied sample text
    MatchPreview {
        text: String,
        #[arg(long, default_value_t = 40)]
        limit: usize,
    },
}

/// Subcommands under `plume ai memory`.
#[derive(Debug, Clone, Subcommand)]
pub enum AiMemoryAction {
    /// Show translation memory entry counts, byte totals, and sender overrides
    Summary,
    /// List cached translation memory entries with optional filters
    List {
        #[arg(long)]
        query: Option<String>,
        #[arg(long)]
        kind: Option<String>,
        #[arg(long)]
        target_language: Option<String>,
        #[arg(long, default_value_t = 50)]
        limit: usize,
        #[arg(long, default_value_t = 0)]
        offset: usize,
    },
    /// Delete a specific cached translation memory entry by cache key
    Delete { cache_key: String },
    /// Purge cached translation memory entries matching optional filters
    Purge {
        #[arg(long)]
        kind: Option<String>,
        #[arg(long)]
        target_language: Option<String>,
        #[arg(long)]
        older_than_days: Option<u32>,
    },
}

/// Subcommands under `plume ai autopilot`.
#[derive(Debug, Clone, Subcommand)]
pub enum AiAutopilotAction {
    /// Show autopilot configuration, daily call/token budget, and recent run log
    Status,
    /// Preview eligible inbox messages with zero LLM calls and zero token cost
    DryRun,
    /// Execute one autopilot batch immediately respecting daily budget caps
    RunNow {
        #[arg(long)]
        max_items: Option<u8>,
        #[arg(long)]
        force: bool,
    },
    /// Clear the daemon's in-memory autopilot activity log
    ResetLog,
}

/// Subcommands under `plume ai resilience`.
#[derive(Debug, Clone, Subcommand)]
pub enum AiResilienceAction {
    /// Show primary AI circuit breaker state, retry/failover counts, and recent events
    Status,
    /// Probe the configured secondary fallback AI provider/CLI
    TestFallback {
        #[arg(long)]
        prompt: Option<String>,
    },
    /// Manually reset the primary AI circuit breaker back to closed
    ResetCircuit,
}

pub(crate) fn require_non_empty<'a>(raw: &'a str, label: &str) -> Result<&'a str, String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        Err(format!("{label} must not be empty"))
    } else {
        Ok(trimmed)
    }
}

pub(crate) fn opt_clean(raw: Option<&str>) -> Option<String> {
    raw.map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

/// Validate and normalize translation memory cache kind filter.
pub fn normalize_memory_kind(raw: &str) -> Result<Option<String>, String> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "" | "all" => Ok(None),
        "reader" | "email_translation" => Ok(Some("reader".to_owned())),
        "stream" | "ai.translate_stream" => Ok(Some("stream".to_owned())),
        "list_row" | "list" => Ok(Some("list_row".to_owned())),
        other => Err(format!(
            "unsupported translation memory kind '{other}'; expected one of: reader, stream, list_row, all"
        )),
    }
}

fn normalize_opt_memory_kind(raw: Option<&str>) -> Result<Option<String>, String> {
    match raw {
        None => Ok(None),
        Some(s) => normalize_memory_kind(s),
    }
}

/// Build the JSON-RPC request for `plume ai glossary ...`.
pub fn build_glossary_rpc(action: &AiGlossaryAction) -> Result<RpcRequest, String> {
    match action {
        AiGlossaryAction::List {
            enabled_only,
            query,
            domain,
        } => rpc_req(
            "ai.glossary_list",
            TranslationGlossaryListParams {
                query: opt_clean(query.as_deref()),
                domain: opt_clean(domain.as_deref()),
                enabled_only: *enabled_only,
            },
        ),
        AiGlossaryAction::Upsert {
            id,
            source,
            target,
            preserve_original,
            note,
            domain,
            enabled,
        } => {
            let source_term = require_non_empty(source, "source")?.to_owned();
            let clean_target = opt_clean(target.as_deref()).unwrap_or_default();
            let effective_preserve = *preserve_original || clean_target.is_empty();
            let target_term = if effective_preserve {
                String::new()
            } else {
                clean_target
            };
            let clean_domain = opt_clean(Some(domain.as_str()))
                .map(|d| d.to_ascii_lowercase())
                .unwrap_or_else(|| "general".to_owned());

            rpc_req(
                "ai.glossary_upsert",
                TranslationGlossaryUpsertParams {
                    entries: vec![TranslationGlossaryUpsertItem {
                        id: opt_clean(id.as_deref()),
                        source_term,
                        target_term,
                        preserve_original: effective_preserve,
                        note: opt_clean(note.as_deref()).unwrap_or_default(),
                        domain: clean_domain,
                        is_enabled: enabled.unwrap_or(true),
                    }],
                },
            )
        }
        AiGlossaryAction::Delete { id } => {
            let clean_id = require_non_empty(id, "id")?;
            rpc_req(
                "ai.glossary_delete",
                TranslationGlossaryDeleteParams {
                    ids: vec![clean_id.to_owned()],
                },
            )
        }
        AiGlossaryAction::MatchPreview { text, limit } => {
            let clean_text = require_non_empty(text, "text")?;
            let clamped = (*limit).clamp(1, MAX_GLOSSARY_PREVIEW_LIMIT);
            rpc_req(
                "ai.glossary_match_preview",
                TranslationGlossaryMatchPreviewParams {
                    text: clean_text.to_owned(),
                    max_items: Some(clamped),
                },
            )
        }
    }
}

/// Build the JSON-RPC request for `plume ai memory ...`.
pub fn build_memory_rpc(action: &AiMemoryAction) -> Result<RpcRequest, String> {
    match action {
        AiMemoryAction::Summary => Ok(RpcRequest::new("ai.translation_memory_summary", json!({}))),
        AiMemoryAction::List {
            query,
            kind,
            target_language,
            limit,
            offset,
        } => {
            let norm_kind = normalize_opt_memory_kind(kind.as_deref())?;
            let clamped = (*limit).clamp(1, MAX_MEMORY_LIST_LIMIT);
            rpc_req(
                "ai.translation_memory_list",
                TranslationMemoryListParams {
                    query: opt_clean(query.as_deref()),
                    kind: norm_kind,
                    target_language: opt_clean(target_language.as_deref()),
                    limit: Some(clamped),
                    offset: Some(*offset),
                },
            )
        }
        AiMemoryAction::Delete { cache_key } => {
            let key = require_non_empty(cache_key, "cache_key")?;
            rpc_req(
                "ai.translation_memory_delete",
                TranslationMemoryDeleteParams {
                    cache_keys: vec![key.to_owned()],
                },
            )
        }
        AiMemoryAction::Purge {
            kind,
            target_language,
            older_than_days,
        } => {
            let norm_kind = normalize_opt_memory_kind(kind.as_deref())?;
            rpc_req(
                "ai.translation_memory_purge",
                TranslationMemoryPurgeParams {
                    kind: norm_kind,
                    target_language: opt_clean(target_language.as_deref()),
                    older_than_days: older_than_days.map(|d| d.min(MAX_MEMORY_PURGE_DAYS)),
                },
            )
        }
    }
}

/// Build the JSON-RPC request for `plume ai autopilot ...`.
pub fn build_autopilot_rpc(action: &AiAutopilotAction) -> Result<RpcRequest, String> {
    match action {
        AiAutopilotAction::Status => Ok(RpcRequest::new("ai.autopilot_status", json!({}))),
        AiAutopilotAction::DryRun => Ok(RpcRequest::new("ai.autopilot_dry_run", json!({}))),
        AiAutopilotAction::RunNow {
            max_items,
            force: _,
        } => rpc_req(
            "ai.autopilot_run_now",
            AiAutopilotRunNowParams {
                max_items: max_items.map(|n| {
                    n.clamp(AI_AUTOPILOT_MIN_MAX_PER_TICK, AI_AUTOPILOT_MAX_MAX_PER_TICK)
                }),
            },
        ),
        AiAutopilotAction::ResetLog => Ok(RpcRequest::new("ai.autopilot_reset_log", json!({}))),
    }
}

/// Build the JSON-RPC request for `plume ai resilience ...`.
pub fn build_resilience_rpc(action: &AiResilienceAction) -> Result<RpcRequest, String> {
    match action {
        AiResilienceAction::Status => Ok(RpcRequest::new("ai.resilience_status", json!({}))),
        AiResilienceAction::TestFallback { prompt } => {
            if let Some(raw_prompt) = prompt.as_deref() {
                require_non_empty(raw_prompt, "prompt")?;
            }
            rpc_req(
                "ai.test_fallback",
                AiTestFallbackParams {
                    config: AiConfig::default(),
                    fallback_api_key_plaintext: None,
                },
            )
        }
        AiResilienceAction::ResetCircuit => Ok(RpcRequest::new("ai.reset_circuit", json!({}))),
    }
}
