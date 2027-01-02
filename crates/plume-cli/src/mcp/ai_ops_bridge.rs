#![forbid(unsafe_code)]

use super::tools::{McpServerConfig, RpcBackend, ToolTier, opt_str, req_str, rpc_request};
use crate::ai_ops_cmd::{
    MAX_GLOSSARY_PREVIEW_LIMIT, MAX_MEMORY_LIST_LIMIT, MAX_MEMORY_PURGE_DAYS,
    normalize_memory_kind,
};
use plume_core::{
    AI_AUTOPILOT_MAX_MAX_PER_TICK, AI_AUTOPILOT_MIN_MAX_PER_TICK, AiConfig, AppSettings,
};
use plume_protocol::{
    AiAutopilotRunNowParams, AiTestFallbackParams, RpcRequest, TranslationGlossaryDeleteParams,
    TranslationGlossaryListParams, TranslationGlossaryMatchPreviewParams,
    TranslationGlossaryUpsertItem, TranslationGlossaryUpsertParams, TranslationMemoryDeleteParams,
    TranslationMemoryListParams, TranslationMemoryPurgeParams,
};
use serde_json::{Value, json};

const DEFAULT_PREVIEW_LIMIT: usize = 40;
const DEFAULT_MEMORY_LIMIT: usize = 50;
const MAX_BATCH_IDS: usize = 100;

/// Permission tier lookup for AI Glossary, Translation Memory, Autopilot, and Resilience MCP tools.
pub fn ai_ops_bridge_tool_tier(name: &str) -> Option<ToolTier> {
    match name {
        "plume_ai_glossary_list"
        | "plume_ai_glossary_match_preview"
        | "plume_ai_translation_memory_summary"
        | "plume_ai_translation_memory_list"
        | "plume_ai_autopilot_status"
        | "plume_ai_autopilot_dry_run"
        | "plume_ai_resilience_status"
        | "plume_ai_resilience_test_fallback" => Some(ToolTier::ReadOnly),
        "plume_ai_glossary_upsert"
        | "plume_ai_glossary_delete"
        | "plume_ai_translation_memory_delete"
        | "plume_ai_translation_memory_purge"
        | "plume_ai_autopilot_run_now"
        | "plume_ai_resilience_reset_circuit" => Some(ToolTier::Triage),
        _ => None,
    }
}

fn empty_schema_tool(name: &str, description: &str) -> Value {
    json!({
        "name": name,
        "description": description,
        "inputSchema": { "type": "object", "properties": {}, "additionalProperties": false }
    })
}

/// Return MCP `tools/list` descriptors for AI ops bridge tools visible under `config`.
pub fn ai_ops_bridge_tools(config: &McpServerConfig) -> Vec<Value> {
    let mut tools = vec![
        json!({
            "name": "plume_ai_glossary_list",
            "description": "List persisted SQLite translation glossary rules with optional query, domain, and enabled_only filters.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "query": { "type": "string", "description": "Optional substring filter over source, target, or note." },
                    "domain": { "type": "string", "description": "Optional domain filter (e.g. \"engineering\", \"legal\", \"business\", \"general\")." },
                    "enabled_only": { "type": "boolean", "description": "When true, return only enabled glossary rules." }
                },
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_ai_glossary_match_preview",
            "description": "Preview which enabled SQLite glossary rules match a sample text and how many rules will be injected.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "text": { "type": "string", "description": "Non-empty sample subject or body text to match against stored glossary rules." },
                    "max_items": {
                        "type": "integer",
                        "minimum": 1,
                        "maximum": MAX_GLOSSARY_PREVIEW_LIMIT,
                        "description": "Maximum matched rules to return (clamped to 1..=100, default 40)."
                    }
                },
                "required": ["text"],
                "additionalProperties": false
            }
        }),
        empty_schema_tool(
            "plume_ai_translation_memory_summary",
            "Inspect SQLite translation memory totals, byte breakdown by kind/target language, and sender overrides.",
        ),
        json!({
            "name": "plume_ai_translation_memory_list",
            "description": "List cached translation memory entries with optional search query, cache kind, target language, and pagination.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "query": { "type": "string", "description": "Optional search filter over cache key, subject preview, or body preview." },
                    "kind": { "type": "string", "enum": ["reader", "stream", "list_row"], "description": "Optional translation cache kind filter." },
                    "target_language": { "type": "string", "description": "Optional target language code filter (e.g. \"zh-Hans\", \"en\")." },
                    "limit": { "type": "integer", "minimum": 1, "maximum": MAX_MEMORY_LIST_LIMIT, "description": "Maximum entries to return (1..=200, default 50)." },
                    "offset": { "type": "integer", "minimum": 0, "description": "Pagination offset (default 0)." }
                },
                "additionalProperties": false
            }
        }),
        empty_schema_tool(
            "plume_ai_autopilot_status",
            "Inspect AI autopilot configuration, daily call/token budget usage, pending candidate count, and recent runs.",
        ),
        empty_schema_tool(
            "plume_ai_autopilot_dry_run",
            "Run a zero-cost AI autopilot dry-run to evaluate eligible inbox messages and estimated tokens.",
        ),
        empty_schema_tool(
            "plume_ai_resilience_status",
            "Inspect primary AI circuit breaker state, retry/failover counters, fallback configuration, and recent events.",
        ),
        json!({
            "name": "plume_ai_resilience_test_fallback",
            "description": "Probe the saved secondary fallback AI provider/CLI configuration.",
            "inputSchema": {
                "type": "object",
                "properties": { "prompt": { "type": "string", "description": "Optional diagnostic note for the probe." } },
                "additionalProperties": false
            }
        }),
    ];

    if config.allow_triage {
        tools.extend([
            json!({
                "name": "plume_ai_glossary_upsert",
                "description": "Insert or update one or more SQLite translation glossary rules (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "entries": {
                            "type": "array",
                            "minItems": 1,
                            "maxItems": MAX_BATCH_IDS,
                            "description": "Non-empty list of glossary rules to upsert.",
                            "items": {
                                "type": "object",
                                "properties": {
                                    "id": { "type": "string", "description": "Optional existing glossary rule ID to update." },
                                    "source_term": { "type": "string", "description": "Non-empty source term to match." },
                                    "target_term": { "type": "string", "description": "Target translation; omit or set preserve_original=true to keep verbatim." },
                                    "preserve_original": { "type": "boolean", "description": "Keep source_term verbatim without translating." },
                                    "note": { "type": "string", "description": "Optional disambiguation or domain note." },
                                    "domain": { "type": "string", "description": "Domain tag (defaults to \"general\")." },
                                    "is_enabled": { "type": "boolean", "description": "Whether rule is active (defaults to true)." }
                                },
                                "required": ["source_term"],
                                "additionalProperties": false
                            }
                        }
                    },
                    "required": ["entries"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_ai_glossary_delete",
                "description": "Delete SQLite translation glossary rules by ID (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "ids": { "type": "array", "items": { "type": "string" }, "minItems": 1, "maxItems": MAX_BATCH_IDS, "description": "Non-empty list of glossary rule IDs to delete." }
                    },
                    "required": ["ids"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_ai_translation_memory_delete",
                "description": "Delete specific cached translation memory entries by cache_key (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "cache_keys": { "type": "array", "items": { "type": "string" }, "minItems": 1, "maxItems": MAX_BATCH_IDS, "description": "Non-empty list of translation cache keys to delete." }
                    },
                    "required": ["cache_keys"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_ai_translation_memory_purge",
                "description": "Purge cached translation memory entries matching optional kind, target_language, and age filters (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "kind": { "type": "string", "enum": ["reader", "stream", "list_row"], "description": "Optional translation cache kind filter." },
                        "target_language": { "type": "string", "description": "Optional target language code filter." },
                        "older_than_days": { "type": "integer", "minimum": 0, "maximum": MAX_MEMORY_PURGE_DAYS, "description": "Optional age threshold in days (0..=3650)." }
                    },
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_ai_autopilot_run_now",
                "description": "Execute one AI autopilot batch immediately respecting daily call/token budget caps (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "max_items": {
                            "type": "integer",
                            "minimum": AI_AUTOPILOT_MIN_MAX_PER_TICK,
                            "maximum": AI_AUTOPILOT_MAX_MAX_PER_TICK,
                            "description": "Optional max messages to process in this run (clamped to 1..=10)."
                        }
                    },
                    "additionalProperties": false
                }
            }),
            empty_schema_tool(
                "plume_ai_resilience_reset_circuit",
                "Manually reset the primary AI circuit breaker back to closed (requires --allow-triage).",
            ),
        ]);
    }

    tools
}

/// Dispatch an AI ops bridge MCP tool call if `name` belongs to this module.
pub async fn call_ai_ops_bridge_tool<B: RpcBackend>(
    name: &str,
    args: &Value,
    backend: &B,
) -> Option<Result<Value, String>> {
    match name {
        "plume_ai_glossary_list" => Some(dispatch_glossary_list(args, backend).await),
        "plume_ai_glossary_match_preview" => {
            Some(dispatch_glossary_match_preview(args, backend).await)
        }
        "plume_ai_glossary_upsert" => Some(dispatch_glossary_upsert(args, backend).await),
        "plume_ai_glossary_delete" => Some(dispatch_glossary_delete(args, backend).await),
        "plume_ai_translation_memory_summary" => Some(
            backend
                .call(&RpcRequest::new("ai.translation_memory_summary", json!({})))
                .await,
        ),
        "plume_ai_translation_memory_list" => Some(dispatch_memory_list(args, backend).await),
        "plume_ai_translation_memory_delete" => Some(dispatch_memory_delete(args, backend).await),
        "plume_ai_translation_memory_purge" => Some(dispatch_memory_purge(args, backend).await),
        "plume_ai_autopilot_status" => Some(
            backend
                .call(&RpcRequest::new("ai.autopilot_status", json!({})))
                .await,
        ),
        "plume_ai_autopilot_dry_run" => Some(
            backend
                .call(&RpcRequest::new("ai.autopilot_dry_run", json!({})))
                .await,
        ),
        "plume_ai_autopilot_run_now" => Some(dispatch_autopilot_run_now(args, backend).await),
        "plume_ai_resilience_status" => Some(
            backend
                .call(&RpcRequest::new("ai.resilience_status", json!({})))
                .await,
        ),
        "plume_ai_resilience_test_fallback" => {
            Some(dispatch_resilience_test_fallback(args, backend).await)
        }
        "plume_ai_resilience_reset_circuit" => Some(
            backend
                .call(&RpcRequest::new("ai.reset_circuit", json!({})))
                .await,
        ),
        _ => None,
    }
}

/// Live read-only MCP resources exposed by `ai_ops_bridge`.
pub fn ai_ops_bridge_resources() -> Vec<Value> {
    vec![
        json!({
            "uri": "plume://ai/glossary",
            "name": "Translation Glossary",
            "description": "Persisted SQLite translation glossary rules.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://ai/translation-memory",
            "name": "Translation Memory Summary",
            "description": "Cached translation memory counts, byte breakdown, and sender overrides.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://ai/autopilot-status",
            "name": "AI Autopilot Status",
            "description": "AI autopilot configuration, daily budget usage, and recent activity log.",
            "mimeType": "application/json"
        }),
    ]
}

/// Read a live MCP resource owned by `ai_ops_bridge`.
pub async fn read_ai_ops_bridge_resource<B: RpcBackend>(
    uri: &str,
    backend: &B,
) -> Option<Result<Value, (i32, String)>> {
    match uri {
        "plume://ai/glossary" => {
            let res = match rpc_request("ai.glossary_list", TranslationGlossaryListParams::default())
            {
                Ok(req) => backend.call(&req).await.map_err(|e| (-32603, e)),
                Err(e) => Err((-32603, e)),
            };
            Some(res)
        }
        "plume://ai/translation-memory" => Some(
            backend
                .call(&RpcRequest::new("ai.translation_memory_summary", json!({})))
                .await
                .map_err(|e| (-32603, e)),
        ),
        "plume://ai/autopilot-status" => Some(
            backend
                .call(&RpcRequest::new("ai.autopilot_status", json!({})))
                .await
                .map_err(|e| (-32603, e)),
        ),
        _ => None,
    }
}

fn opt_bool(obj: &Value, key: &str, ctx: &str) -> Result<Option<bool>, String> {
    match obj.get(key) {
        None | Some(Value::Null) => Ok(None),
        Some(v) => v
            .as_bool()
            .map(Some)
            .ok_or_else(|| format!("invalid params: {ctx}'{key}' must be a boolean")),
    }
}

fn opt_u64(args: &Value, key: &str, err_desc: &str) -> Result<Option<u64>, String> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(None),
        Some(v) => v
            .as_u64()
            .map(Some)
            .ok_or_else(|| format!("invalid params: parameter '{key}' must be {err_desc}")),
    }
}

fn parse_nonempty_str_list(args: &Value, key: &str) -> Result<Vec<String>, String> {
    let arr = args
        .get(key)
        .and_then(Value::as_array)
        .ok_or_else(|| format!("missing or invalid array parameter '{key}'"))?;
    let mut out = Vec::with_capacity(arr.len().min(MAX_BATCH_IDS));
    for item in arr.iter().take(MAX_BATCH_IDS) {
        let s = item
            .as_str()
            .map(str::trim)
            .filter(|v| !v.is_empty())
            .ok_or_else(|| {
                format!("invalid params: every entry in '{key}' must be a non-empty string")
            })?;
        out.push(s.to_owned());
    }
    if out.is_empty() {
        return Err(format!("invalid params: '{key}' must contain at least one non-empty string"));
    }
    Ok(out)
}

async fn dispatch_glossary_list<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let enabled_only = opt_bool(args, "enabled_only", "parameter ")?.unwrap_or(false);
    let req = rpc_request(
        "ai.glossary_list",
        TranslationGlossaryListParams {
            query: opt_str(args, "query").map(str::to_owned),
            domain: opt_str(args, "domain").map(str::to_owned),
            enabled_only,
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_glossary_match_preview<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let text = req_str(args, "text").map_err(|e| format!("invalid params: {e}"))?;
    let max_items = opt_u64(args, "max_items", "a positive integer")?
        .map(|n| usize::try_from(n).unwrap_or(MAX_GLOSSARY_PREVIEW_LIMIT).clamp(1, MAX_GLOSSARY_PREVIEW_LIMIT))
        .unwrap_or(DEFAULT_PREVIEW_LIMIT);
    let req = rpc_request(
        "ai.glossary_match_preview",
        TranslationGlossaryMatchPreviewParams {
            text: text.to_owned(),
            max_items: Some(max_items),
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_glossary_upsert<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let raw_entries = args
        .get("entries")
        .and_then(Value::as_array)
        .ok_or_else(|| "missing or invalid array parameter 'entries'".to_owned())?;
    if raw_entries.is_empty() {
        return Err("invalid params: 'entries' must not be empty".to_owned());
    }

    let mut entries = Vec::with_capacity(raw_entries.len().min(MAX_BATCH_IDS));
    for (idx, item) in raw_entries.iter().take(MAX_BATCH_IDS).enumerate() {
        if !item.is_object() {
            return Err(format!("invalid params: entries[{idx}] must be an object with 'source_term'"));
        }
        let ctx = format!("entries[{idx}].");
        let source_term = req_str(item, "source_term")
            .map_err(|_| format!("invalid params: entries[{idx}].source_term must be a non-empty string"))?
            .to_owned();
        let raw_target = opt_str(item, "target_term").unwrap_or("");
        let preserve_flag = opt_bool(item, "preserve_original", &ctx)?.unwrap_or(false);
        let preserve_original = preserve_flag || raw_target.is_empty();
        entries.push(TranslationGlossaryUpsertItem {
            id: opt_str(item, "id").map(str::to_owned),
            source_term,
            target_term: if preserve_original { String::new() } else { raw_target.to_owned() },
            preserve_original,
            note: opt_str(item, "note").unwrap_or("").to_owned(),
            domain: opt_str(item, "domain")
                .map(str::to_ascii_lowercase)
                .unwrap_or_else(|| "general".to_owned()),
            is_enabled: opt_bool(item, "is_enabled", &ctx)?.unwrap_or(true),
        });
    }

    let req = rpc_request("ai.glossary_upsert", TranslationGlossaryUpsertParams { entries })?;
    backend.call(&req).await
}

async fn dispatch_glossary_delete<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let ids = parse_nonempty_str_list(args, "ids")?;
    let req = rpc_request("ai.glossary_delete", TranslationGlossaryDeleteParams { ids })?;
    backend.call(&req).await
}

async fn dispatch_memory_list<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let kind = match opt_str(args, "kind") {
        None => None,
        Some(raw) => normalize_memory_kind(raw)?,
    };
    let limit = opt_u64(args, "limit", "a positive integer")?
        .map(|n| usize::try_from(n).unwrap_or(MAX_MEMORY_LIST_LIMIT).clamp(1, MAX_MEMORY_LIST_LIMIT))
        .unwrap_or(DEFAULT_MEMORY_LIMIT);
    let offset = opt_u64(args, "offset", "a non-negative integer")?
        .map(|n| usize::try_from(n).unwrap_or(usize::MAX))
        .unwrap_or(0);
    let req = rpc_request(
        "ai.translation_memory_list",
        TranslationMemoryListParams {
            query: opt_str(args, "query").map(str::to_owned),
            kind,
            target_language: opt_str(args, "target_language").map(str::to_owned),
            limit: Some(limit),
            offset: Some(offset),
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_memory_delete<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let cache_keys = parse_nonempty_str_list(args, "cache_keys")?;
    let req = rpc_request(
        "ai.translation_memory_delete",
        TranslationMemoryDeleteParams { cache_keys },
    )?;
    backend.call(&req).await
}

async fn dispatch_memory_purge<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let kind = match opt_str(args, "kind") {
        None => None,
        Some(raw) => normalize_memory_kind(raw)?,
    };
    let older_than_days = opt_u64(args, "older_than_days", "a non-negative integer")?
        .map(|n| u32::try_from(n).unwrap_or(MAX_MEMORY_PURGE_DAYS).min(MAX_MEMORY_PURGE_DAYS));
    let req = rpc_request(
        "ai.translation_memory_purge",
        TranslationMemoryPurgeParams {
            kind,
            target_language: opt_str(args, "target_language").map(str::to_owned),
            older_than_days,
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_autopilot_run_now<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let max_items = opt_u64(args, "max_items", "a positive integer")?.map(|n| {
        u8::try_from(n)
            .unwrap_or(AI_AUTOPILOT_MAX_MAX_PER_TICK)
            .clamp(AI_AUTOPILOT_MIN_MAX_PER_TICK, AI_AUTOPILOT_MAX_MAX_PER_TICK)
    });
    let req = rpc_request("ai.autopilot_run_now", AiAutopilotRunNowParams { max_items })?;
    backend.call(&req).await
}

async fn dispatch_resilience_test_fallback<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    if let Some(v) = args.get("prompt").filter(|v| !v.is_null()) {
        let valid = v.as_str().map(str::trim).is_some_and(|s| !s.is_empty());
        if !valid {
            return Err("invalid params: parameter 'prompt' must be a non-empty string".to_owned());
        }
    }

    let ai_config = match backend.call(&RpcRequest::new("get_settings", json!({}))).await {
        Ok(val) => serde_json::from_value::<AppSettings>(val)
            .map(|s| s.ai)
            .unwrap_or_else(|_| AiConfig::default()),
        Err(_) => AiConfig::default(),
    };

    let req = rpc_request(
        "ai.test_fallback",
        AiTestFallbackParams {
            config: ai_config,
            fallback_api_key_plaintext: None,
        },
    )?;
    backend.call(&req).await
}
