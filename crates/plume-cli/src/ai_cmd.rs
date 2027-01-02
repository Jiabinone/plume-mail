use crate::ai_format;
use crate::ai_ops_cmd::{
    AiAutopilotAction, AiGlossaryAction, AiMemoryAction, AiResilienceAction, build_autopilot_rpc,
    build_glossary_rpc, build_memory_rpc, build_resilience_rpc,
};
use crate::ai_ops_format;
use crate::commands::{CliArgs, ExitCode, rpc_req};
use crate::emit_cli_error;
use crate::format_pretty_json;
use crate::rpc_client::call_rpc_ok;
use clap::Subcommand;
use plume_core::{AiConfig, AppSettings, MessageId};
use plume_protocol::{
    AiBatchAnalyzeParams, AiClassifyMessageParams, AiMessageParams, AiParseSearchParams,
    AiTelemetrySummaryParams, AiTestFallbackParams, RpcRequest, TranslationGlossaryParam,
};
use serde_json::json;
use std::collections::HashSet;

pub const MAX_BATCH_IDS: usize = 25;
pub const MAX_TELEMETRY_LIMIT: usize = 100;

/// Subcommands under `plume ai`.
#[derive(Debug, Clone, Subcommand)]
pub enum AiAction {
    /// Summarize a message into a TL;DR and bullet points
    Summarize {
        message_id: String,
        #[arg(long = "output-lang", short = 'o')]
        output_lang: Option<String>,
    },
    /// Translate a stored message into the target language
    Translate {
        message_id: String,
        #[arg(long, default_value = "zh-Hans")]
        lang: String,
    },
    /// Translate arbitrary subject/body text with optional tone and domain glossary preservation
    TranslateText {
        #[arg(long, default_value = "")]
        subject: String,
        #[arg(long)]
        body: String,
        #[arg(long, default_value = "zh-Hans")]
        lang: String,
        #[arg(long)]
        tone: Option<String>,
        /// Repeatable glossary rules formatted as `source=target` or `source=target:note`
        #[arg(long = "glossary")]
        glossary: Vec<String>,
    },
    /// Extract actionable todo items from a message
    Todos {
        message_id: String,
        #[arg(long = "output-lang", short = 'o')]
        output_lang: Option<String>,
    },
    /// Draft a reply to a message without sending
    Reply {
        message_id: String,
        #[arg(long)]
        instruction: Option<String>,
        #[arg(long = "output-lang", short = 'o')]
        output_lang: Option<String>,
    },
    /// Classify a message category (primary, promotions, newsletters, updates)
    Classify {
        message_id: String,
        #[arg(long = "output-lang", short = 'o')]
        output_lang: Option<String>,
    },
    /// Run cross-language batch intelligence across 1..=25 messages
    Batch {
        #[arg(required = true)]
        message_ids: Vec<String>,
        #[arg(long, default_value = "executive_brief")]
        mode: String,
        #[arg(long = "output-lang", short = 'o')]
        output_lang: Option<String>,
        #[arg(long)]
        force_refresh: bool,
    },
    /// Parse a natural-language search query into structured search operators
    ParseSearch {
        query: String,
        #[arg(long)]
        locale: Option<String>,
    },
    /// Show recent AI protocol, token, and p95 latency telemetry
    Telemetry {
        #[arg(long, default_value_t = 30)]
        limit: usize,
    },
    /// Manage persisted SQLite translation glossary rules
    Glossary {
        #[command(subcommand)]
        action: AiGlossaryAction,
    },
    /// Audit and purge SQLite translation memory cache entries
    Memory {
        #[command(subcommand)]
        action: AiMemoryAction,
    },
    /// Inspect, dry-run, trigger, or clear AI background autopilot
    Autopilot {
        #[command(subcommand)]
        action: AiAutopilotAction,
    },
    /// Inspect AI circuit breaker state and probe fallback providers
    Resilience {
        #[command(subcommand)]
        action: AiResilienceAction,
    },
}

/// Parse a CLI `--glossary` entry (`source=target`, `source=target:note`, or bare `source` to preserve verbatim).
pub fn parse_glossary_entry(raw: &str) -> Result<TranslationGlossaryParam, String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return Err("glossary entry must not be empty".to_owned());
    }

    if let Some((src_raw, rest)) = trimmed.split_once('=') {
        let source = src_raw.trim();
        if source.is_empty() {
            return Err(format!(
                "invalid glossary entry '{raw}': source term before '=' must not be empty"
            ));
        }
        let (target_raw, note_raw) = match rest.split_once(':') {
            Some((t, n)) => (t.trim(), Some(n.trim())),
            None => (rest.trim(), None),
        };
        let target = if target_raw.is_empty() {
            None
        } else {
            Some(target_raw.to_owned())
        };
        let preserve_original = target.is_none();
        let note = note_raw.filter(|n| !n.is_empty()).map(str::to_owned);
        Ok(TranslationGlossaryParam {
            source: source.to_owned(),
            target,
            preserve_original,
            note,
        })
    } else {
        Ok(TranslationGlossaryParam {
            source: trimmed.to_owned(),
            target: None,
            preserve_original: true,
            note: None,
        })
    }
}

/// Validate and normalize CLI batch analysis mode into canonical daemon modes.
pub fn normalize_cli_batch_mode(raw: &str) -> Result<&'static str, String> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "executive_brief" => Ok("executive_brief"),
        "compare_facts" | "compare_quotes" | "comparison" | "compare" => Ok("compare_quotes"),
        "triage_actions" | "priority_triage" | "triage" | "priority" => Ok("priority_triage"),
        "commitments_deadlines" | "deadlines" | "commitments" => Ok("commitments_deadlines"),
        other => Err(format!(
            "unsupported batch mode '{other}'; expected one of: executive_brief, compare_facts, triage_actions, commitments_deadlines, compare_quotes, priority_triage"
        )),
    }
}

fn require_non_empty<'a>(raw: &'a str, label: &str) -> Result<&'a str, String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        Err(format!("{label} must not be empty"))
    } else {
        Ok(trimmed)
    }
}

fn opt_clean(raw: Option<&str>) -> Option<String> {
    raw.map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

/// Build the JSON-RPC request corresponding to an `AiAction`.
pub fn build_ai_rpc_request(action: &AiAction) -> Result<RpcRequest, String> {
    match action {
        AiAction::Summarize {
            message_id,
            output_lang,
        } => {
            let id = require_non_empty(message_id, "message_id")?;
            rpc_req(
                "ai.summarize",
                AiMessageParams {
                    message_id: MessageId::new(id),
                    target_language: None,
                    output_language: opt_clean(output_lang.as_deref()),
                    instruction: None,
                },
            )
        }
        AiAction::Translate { message_id, lang } => {
            let id = require_non_empty(message_id, "message_id")?;
            let target_lang = require_non_empty(lang, "lang")?;
            rpc_req(
                "ai.translate",
                AiMessageParams {
                    message_id: MessageId::new(id),
                    target_language: Some(target_lang.to_owned()),
                    output_language: None,
                    instruction: None,
                },
            )
        }
        AiAction::TranslateText {
            subject,
            body,
            lang,
            tone,
            glossary,
        } => {
            if subject.trim().is_empty() && body.trim().is_empty() {
                return Err("at least one of --subject or --body must be non-empty".to_owned());
            }
            let target_lang = require_non_empty(lang, "lang")?;
            let parsed_glossary = glossary
                .iter()
                .map(|entry| parse_glossary_entry(entry))
                .collect::<Result<Vec<_>, _>>()?;
            let params = json!({
                "subject": subject,
                "body": body,
                "target_language": target_lang,
                "tone": opt_clean(tone.as_deref()),
                "glossary": parsed_glossary,
            });
            Ok(RpcRequest::new("ai.translate_text", params))
        }
        AiAction::Todos {
            message_id,
            output_lang,
        } => {
            let id = require_non_empty(message_id, "message_id")?;
            rpc_req(
                "ai.extract_todos",
                AiMessageParams {
                    message_id: MessageId::new(id),
                    target_language: None,
                    output_language: opt_clean(output_lang.as_deref()),
                    instruction: None,
                },
            )
        }
        AiAction::Reply {
            message_id,
            instruction,
            output_lang,
        } => {
            let id = require_non_empty(message_id, "message_id")?;
            rpc_req(
                "ai.draft_reply",
                AiMessageParams {
                    message_id: MessageId::new(id),
                    target_language: None,
                    output_language: opt_clean(output_lang.as_deref()),
                    instruction: opt_clean(instruction.as_deref()),
                },
            )
        }
        AiAction::Classify {
            message_id,
            output_lang,
        } => {
            let id = require_non_empty(message_id, "message_id")?;
            rpc_req(
                "ai.classify_message",
                AiClassifyMessageParams {
                    message_id: MessageId::new(id),
                    output_language: opt_clean(output_lang.as_deref()),
                },
            )
        }
        AiAction::Batch {
            message_ids,
            mode,
            output_lang,
            force_refresh,
        } => {
            let canonical_mode = normalize_cli_batch_mode(mode)?;
            let mut seen = HashSet::new();
            let mut ids = Vec::new();
            for raw_id in message_ids {
                let trimmed = raw_id.trim();
                if !trimmed.is_empty() && seen.insert(trimmed.to_owned()) {
                    ids.push(MessageId::new(trimmed));
                    if ids.len() >= MAX_BATCH_IDS {
                        break;
                    }
                }
            }
            if ids.is_empty() {
                return Err("at least one non-empty message_id is required".to_owned());
            }
            rpc_req(
                "ai.batch_analyze",
                AiBatchAnalyzeParams {
                    message_ids: ids,
                    mode: canonical_mode.to_owned(),
                    output_language: opt_clean(output_lang.as_deref()),
                    ui_locale: None,
                    force_refresh: *force_refresh,
                },
            )
        }
        AiAction::ParseSearch { query, locale } => {
            let q = require_non_empty(query, "query")?;
            rpc_req(
                "ai.parse_search",
                AiParseSearchParams {
                    query: q.to_owned(),
                    locale: opt_clean(locale.as_deref()),
                    today_date: None,
                },
            )
        }
        AiAction::Telemetry { limit } => {
            let clamped = (*limit).clamp(1, MAX_TELEMETRY_LIMIT);
            rpc_req(
                "ai.telemetry_summary",
                AiTelemetrySummaryParams {
                    limit: Some(clamped),
                },
            )
        }
        AiAction::Glossary { action } => build_glossary_rpc(action),
        AiAction::Memory { action } => build_memory_rpc(action),
        AiAction::Autopilot { action } => build_autopilot_rpc(action),
        AiAction::Resilience { action } => build_resilience_rpc(action),
    }
}

/// Execute `plume ai <action>` and render JSON or formatted terminal output.
pub async fn run_ai_command(args: &CliArgs, action: &AiAction) -> i32 {
    let mut req = match build_ai_rpc_request(action) {
        Ok(r) => r,
        Err(msg) => return emit_cli_error(args.json, ExitCode::Usage as i32, &msg),
    };

    if matches!(
        action,
        AiAction::Resilience {
            action: AiResilienceAction::TestFallback { .. }
        }
    ) {
        let ai_config = match call_rpc_ok(args, "get_settings", json!({})).await {
            Ok(val) => serde_json::from_value::<AppSettings>(val)
                .map(|s| s.ai)
                .unwrap_or_else(|_| AiConfig::default()),
            Err(_) => AiConfig::default(),
        };
        match serde_json::to_value(AiTestFallbackParams {
            config: ai_config,
            fallback_api_key_plaintext: None,
        }) {
            Ok(params) => req.params = params,
            Err(e) => {
                return emit_cli_error(
                    args.json,
                    ExitCode::Usage as i32,
                    &format!("serialize ai.test_fallback params: {e}"),
                );
            }
        }
    }

    let result = match call_rpc_ok(args, &req.method, req.params).await {
        Ok(val) => val,
        Err((code, msg)) => return emit_cli_error(args.json, code, &msg),
    };

    if args.json {
        match format_pretty_json(&result) {
            Ok(s) => println!("{s}"),
            Err(e) => return emit_cli_error(true, ExitCode::RemoteError as i32, &e),
        }
    } else if matches!(
        action,
        AiAction::Glossary { .. }
            | AiAction::Memory { .. }
            | AiAction::Autopilot { .. }
            | AiAction::Resilience { .. }
    ) {
        ai_ops_format::print_ai_ops_human(action, &result);
    } else {
        ai_format::print_ai_human(action, &result);
    }

    ExitCode::Ok as i32
}
