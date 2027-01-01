use super::automation_ops::{clamp_u64_param, opt_nonempty_str};
use super::tools::{McpServerConfig, RpcBackend, ToolTier, req_str, rpc_request};
use plume_core::{CachePruneRequest, MessageId};
use plume_protocol::{
    RpcRequest, STORAGE_EVICT_CACHE_MAX_IDS, StorageCleanupDuplicatesParams,
    StorageEvictCacheParams,
};
use serde_json::{Value, json};

const MIN_LIMIT: u64 = 1;
const DEFAULT_SPACE_HOGS_LIMIT: u64 = 10;
const MAX_SPACE_HOGS_LIMIT: u64 = 100;
const DEFAULT_DUPLICATES_LIMIT: u64 = 50;
const MAX_DUPLICATES_LIMIT: u64 = 200;

/// Permission tier lookup for Mailbox Hygiene, Deduplication, Cache Maintenance,
/// and Outbox Recovery MCP tools.
pub fn hygiene_ops_tool_tier(name: &str) -> Option<ToolTier> {
    match name {
        "plume_storage_space_hogs"
        | "plume_scan_duplicates"
        | "plume_list_muted_threads"
        | "plume_get_outbox_request" => Some(ToolTier::ReadOnly),
        "plume_evict_message_cache"
        | "plume_cleanup_duplicates"
        | "plume_prune_cache"
        | "plume_vacuum_storage"
        | "plume_discard_outbox" => Some(ToolTier::Triage),
        "plume_retry_outbox" => Some(ToolTier::Send),
        _ => None,
    }
}

/// Return MCP `tools/list` descriptors for Hygiene & Outbox Recovery tools visible under `config`.
pub fn hygiene_ops_tools(config: &McpServerConfig) -> Vec<Value> {
    let mut tools = readonly_tools();
    if config.allow_triage {
        tools.extend(triage_tools());
    }
    if config.allow_send {
        tools.extend(send_tools());
    }
    tools
}

fn readonly_tools() -> Vec<Value> {
    vec![
        json!({
            "name": "plume_storage_space_hogs",
            "description": "Identify the heaviest cached messages and senders by local body and attachment size (limit 1..=100, default 10, read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "account_id": {
                        "type": "string",
                        "description": "Optional account ID filter."
                    },
                    "limit": {
                        "type": "integer",
                        "minimum": MIN_LIMIT,
                        "maximum": MAX_SPACE_HOGS_LIMIT,
                        "description": "Maximum heaviest messages and senders to return (clamped to 1..=100, default 10)."
                    }
                },
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_scan_duplicates",
            "description": "Scan local messages for duplicate groups and reclaimable size (limit 1..=200, default 50, read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "account_id": {
                        "type": "string",
                        "description": "Optional account ID filter."
                    },
                    "limit": {
                        "type": "integer",
                        "minimum": MIN_LIMIT,
                        "maximum": MAX_DUPLICATES_LIMIT,
                        "description": "Maximum duplicate groups to return (clamped to 1..=200, default 50)."
                    }
                },
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_muted_threads",
            "description": "List all currently muted conversation thread IDs (read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {},
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_get_outbox_request",
            "description": "Inspect the metadata and SendRequest payload structure for an outbox item without credentials (read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "outbox_id": {
                        "type": "string",
                        "description": "Target outbox item ID to inspect."
                    }
                },
                "required": ["outbox_id"],
                "additionalProperties": false
            }
        }),
    ]
}

fn triage_tools() -> Vec<Value> {
    vec![
        json!({
            "name": "plume_evict_message_cache",
            "description": "Evict locally cached bodies and attachments for specified message_ids while preserving message metadata and search index (requires --allow-triage).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "message_ids": {
                        "type": "array",
                        "items": { "type": "string" },
                        "minItems": 1,
                        "maxItems": STORAGE_EVICT_CACHE_MAX_IDS,
                        "description": "Non-empty list of message IDs whose cached bodies and attachments should be evicted."
                    }
                },
                "required": ["message_ids"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_cleanup_duplicates",
            "description": "Delete redundant duplicate message copies by message_ids while safely refusing to delete the last copy in any group (requires --allow-triage).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "message_ids": {
                        "type": "array",
                        "items": { "type": "string" },
                        "minItems": 1,
                        "description": "Non-empty list of redundant duplicate message IDs to remove."
                    }
                },
                "required": ["message_ids"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_prune_cache",
            "description": "Prune aged attachment cache files and/or clear AI cache entries while preserving metadata (requires --allow-triage).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "older_than_days": {
                        "type": "integer",
                        "minimum": 0,
                        "description": "Remove cached attachment files older than this many days (daemon default 30; 0 removes all)."
                    },
                    "prune_attachments": {
                        "type": "boolean",
                        "description": "Whether to prune cached attachment files (default true; set false to clear AI cache only)."
                    },
                    "include_ai_cache": {
                        "type": "boolean",
                        "description": "Also clear cached AI responses."
                    }
                },
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_vacuum_storage",
            "description": "Run SQLite VACUUM to compact the local mail database and reclaim free pages (requires --allow-triage).",
            "inputSchema": {
                "type": "object",
                "properties": {},
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_discard_outbox",
            "description": "Permanently discard a failed or canceled outbox item by outbox_id (requires --allow-triage).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "outbox_id": {
                        "type": "string",
                        "description": "Target failed or canceled outbox item ID to discard."
                    }
                },
                "required": ["outbox_id"],
                "additionalProperties": false
            }
        }),
    ]
}

fn send_tools() -> Vec<Value> {
    vec![json!({
        "name": "plume_retry_outbox",
        "description": "Re-queue a failed outbox item for immediate SMTP delivery (requires --allow-send).",
        "inputSchema": {
            "type": "object",
            "properties": {
                "outbox_id": {
                    "type": "string",
                    "description": "Target failed outbox item ID to retry."
                }
            },
            "required": ["outbox_id"],
            "additionalProperties": false
        }
    })]
}

/// Dispatch a Hygiene or Outbox Recovery tool call if owned by `hygiene_ops`.
pub async fn call_hygiene_ops_tool<B: RpcBackend>(
    name: &str,
    args: &Value,
    backend: &B,
) -> Option<Result<Value, String>> {
    match name {
        "plume_storage_space_hogs" => Some(dispatch_space_hogs(args, backend).await),
        "plume_scan_duplicates" => Some(dispatch_scan_duplicates(args, backend).await),
        "plume_list_muted_threads" => Some(
            backend
                .call(&RpcRequest::new("threads.list_muted", json!({})))
                .await,
        ),
        "plume_get_outbox_request" => {
            Some(dispatch_outbox_id("outbox.get_request", args, backend).await)
        }
        "plume_evict_message_cache" => Some(dispatch_evict_cache(args, backend).await),
        "plume_cleanup_duplicates" => Some(dispatch_cleanup_duplicates(args, backend).await),
        "plume_prune_cache" => Some(dispatch_prune_cache(args, backend).await),
        "plume_vacuum_storage" => Some(
            backend
                .call(&RpcRequest::new("storage.vacuum", json!({})))
                .await,
        ),
        "plume_discard_outbox" => Some(dispatch_outbox_id("outbox.discard", args, backend).await),
        "plume_retry_outbox" => Some(dispatch_outbox_id("outbox.retry", args, backend).await),
        _ => None,
    }
}

/// Read-only MCP resources exposed for Duplicate Scan and Muted Threads.
pub fn hygiene_ops_resources() -> Vec<Value> {
    vec![
        json!({
            "uri": "plume://storage/duplicates",
            "name": "Duplicate Message Scan",
            "description": "Detected duplicate local message groups and reclaimable storage.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://threads/muted",
            "name": "Muted Threads",
            "description": "Conversation thread IDs currently muted.",
            "mimeType": "application/json"
        }),
    ]
}

/// Read a Hygiene MCP resource by URI.
pub async fn read_hygiene_ops_resource<B: RpcBackend>(
    uri: &str,
    backend: &B,
) -> Option<Result<Value, (i32, String)>> {
    match uri {
        "plume://storage/duplicates" => Some(
            backend
                .call(&RpcRequest::new("storage.scan_duplicates", json!({})))
                .await
                .map_err(|e| (-32603, e)),
        ),
        "plume://threads/muted" => Some(
            backend
                .call(&RpcRequest::new("threads.list_muted", json!({})))
                .await
                .map_err(|e| (-32603, e)),
        ),
        _ => None,
    }
}

fn req_message_ids(args: &Value) -> Result<Vec<MessageId>, String> {
    let arr = args
        .get("message_ids")
        .and_then(Value::as_array)
        .ok_or_else(|| {
            "missing or invalid parameter 'message_ids': must be a JSON array".to_owned()
        })?;
    if arr.is_empty() {
        return Err("parameter 'message_ids' must not be empty".to_owned());
    }
    let mut ids = Vec::with_capacity(arr.len());
    for item in arr {
        let raw = item
            .as_str()
            .ok_or_else(|| "parameter 'message_ids' must contain only strings".to_owned())?;
        let trimmed = raw.trim();
        if trimmed.is_empty() {
            return Err("parameter 'message_ids' must not contain empty strings".to_owned());
        }
        ids.push(MessageId::new(trimmed));
    }
    Ok(ids)
}

fn opt_bool(args: &Value, key: &str) -> Result<Option<bool>, String> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(None),
        Some(v) => v
            .as_bool()
            .map(Some)
            .ok_or_else(|| format!("invalid parameter '{key}': must be a boolean")),
    }
}

fn opt_u32(args: &Value, key: &str) -> Result<Option<u32>, String> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(None),
        Some(v) => {
            let n = v.as_u64().ok_or_else(|| {
                format!("invalid parameter '{key}': must be a non-negative integer")
            })?;
            let val = u32::try_from(n)
                .map_err(|_| format!("invalid parameter '{key}': value {n} out of range"))?;
            Ok(Some(val))
        }
    }
}

async fn dispatch_space_hogs<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let account_id = opt_nonempty_str(args, "account_id")?;
    let limit = clamp_u64_param(
        args,
        "limit",
        MIN_LIMIT,
        MAX_SPACE_HOGS_LIMIT,
        DEFAULT_SPACE_HOGS_LIMIT,
    )?;
    let mut params = json!({ "limit": limit });
    if let Some(acc) = account_id {
        params["account_id"] = json!(acc);
    }
    backend
        .call(&RpcRequest::new("storage.space_hogs", params))
        .await
}

async fn dispatch_scan_duplicates<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let account_id = opt_nonempty_str(args, "account_id")?;
    let limit = clamp_u64_param(
        args,
        "limit",
        MIN_LIMIT,
        MAX_DUPLICATES_LIMIT,
        DEFAULT_DUPLICATES_LIMIT,
    )?;
    let mut params = json!({ "limit": limit });
    if let Some(acc) = account_id {
        params["account_id"] = json!(acc);
    }
    backend
        .call(&RpcRequest::new("storage.scan_duplicates", params))
        .await
}

async fn dispatch_outbox_id<B: RpcBackend>(
    method: &str,
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let outbox_id = req_str(args, "outbox_id")?;
    backend
        .call(&RpcRequest::new(method, json!({ "outbox_id": outbox_id })))
        .await
}

async fn dispatch_evict_cache<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let message_ids = req_message_ids(args)?;
    let payload = StorageEvictCacheParams { message_ids };
    payload.validate()?;
    let req = rpc_request("storage.evict_message_cache", payload)?;
    backend.call(&req).await
}

async fn dispatch_cleanup_duplicates<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let message_ids = req_message_ids(args)?;
    let req = rpc_request(
        "storage.cleanup_duplicates",
        StorageCleanupDuplicatesParams { message_ids },
    )?;
    backend.call(&req).await
}

async fn dispatch_prune_cache<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let older_than_days = opt_u32(args, "older_than_days")?;
    let prune_attachments = opt_bool(args, "prune_attachments")?;
    let include_ai_cache = opt_bool(args, "include_ai_cache")?;

    let payload = if prune_attachments == Some(false) {
        if older_than_days.is_some() {
            return Err(
                "contradictory parameters: prune_attachments=false cannot be combined with older_than_days"
                    .to_owned(),
            );
        }
        CachePruneRequest {
            older_than_days: None,
            include_ai_cache,
            ai_cache_only: Some(true),
        }
    } else {
        CachePruneRequest {
            older_than_days,
            include_ai_cache,
            ai_cache_only: None,
        }
    };
    payload.validate()?;
    let req = rpc_request("storage.prune_cache", payload)?;
    backend.call(&req).await
}
