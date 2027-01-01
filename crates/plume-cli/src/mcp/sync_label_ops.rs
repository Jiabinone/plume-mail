use super::automation_ops::{clamp_u64_param, opt_nonempty_str};
use super::tools::{McpServerConfig, RpcBackend, ToolTier, req_str, rpc_request};
use plume_core::{
    AccountId, LABEL_PRESET_COLORS, MailLabel, SYNC_ACTIVITY_DEFAULT_LIMIT,
    SYNC_ACTIVITY_MAX_LIMIT, validate_label_name,
};
use plume_protocol::{
    LabelDeleteParams, LabelMergeParams, LabelReorderParams, LabelUpsertParams, SyncActivityLevel,
    SyncActivityLogParams, SyncClearActivityLogParams,
};
use serde_json::{Value, json};
use std::collections::HashSet;

/// Permission tier lookup for Sync Activity Log and Label Consolidation MCP tools.
pub fn sync_label_ops_tool_tier(name: &str) -> Option<ToolTier> {
    match name {
        "plume_list_sync_activity" => Some(ToolTier::ReadOnly),
        "plume_clear_sync_activity"
        | "plume_upsert_label"
        | "plume_delete_label"
        | "plume_merge_labels"
        | "plume_reorder_labels" => Some(ToolTier::Triage),
        _ => None,
    }
}

/// Return MCP `tools/list` descriptors for Sync Activity & Label Consolidation tools visible under `config`.
pub fn sync_label_ops_tools(config: &McpServerConfig) -> Vec<Value> {
    let mut tools = vec![json!({
        "name": "plume_list_sync_activity",
        "description": "List recent per-account sync lifecycle events, durations, backoff notices, and scrubbed errors (read-only).",
        "inputSchema": {
            "type": "object",
            "properties": {
                "account_id": {
                    "type": "string",
                    "description": "Optional account ID to filter sync activity events."
                },
                "level": {
                    "type": "string",
                    "enum": ["info", "warn", "error"],
                    "description": "Optional severity level filter ('info', 'warn', or 'error')."
                },
                "limit": {
                    "type": "integer",
                    "description": "Maximum activity events to return (1..=250, default 100)."
                }
            },
            "additionalProperties": false
        }
    })];

    if config.allow_triage {
        tools.extend([
            json!({
                "name": "plume_clear_sync_activity",
                "description": "Clear buffered sync activity events globally or for a single account; requires confirm: true (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "account_id": {
                            "type": "string",
                            "description": "Optional account ID; clears buffered activity events for all accounts when omitted."
                        },
                        "confirm": {
                            "type": "boolean",
                            "description": "Safety guard: must be set to true to confirm clearing sync activity log."
                        }
                    },
                    "required": ["confirm"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_upsert_label",
                "description": "Create or update a custom color label with validated id, name, and preset color (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "label": {
                            "type": "object",
                            "description": "MailLabel object with non-empty 'id', valid 'name' (<= 48 chars), and preset 'color'.",
                            "properties": {
                                "id": { "type": "string" },
                                "name": { "type": "string" },
                                "color": {
                                    "type": "string",
                                    "enum": LABEL_PRESET_COLORS
                                },
                                "position": { "type": "integer" },
                                "message_count": { "type": "integer" },
                                "created_at_ts": { "type": "integer" },
                                "updated_at_ts": { "type": "integer" }
                            },
                            "required": ["id", "name", "color"]
                        }
                    },
                    "required": ["label"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_delete_label",
                "description": "Delete a custom color label by ID (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "id": {
                            "type": "string",
                            "description": "Label ID to delete."
                        }
                    },
                    "required": ["id"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_merge_labels",
                "description": "Consolidate one or more source labels into target_label_id, migrating message links atomically (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "source_label_ids": {
                            "type": "array",
                            "items": { "type": "string" },
                            "description": "Non-empty list of source label IDs to merge from (cannot include target_label_id)."
                        },
                        "target_label_id": {
                            "type": "string",
                            "description": "Destination label ID to merge into."
                        },
                        "delete_sources": {
                            "type": "boolean",
                            "description": "Whether to delete source labels after migrating links (defaults to true)."
                        }
                    },
                    "required": ["source_label_ids", "target_label_id"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_reorder_labels",
                "description": "Persist display order for custom labels using an ordered list of label IDs (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "label_ids": {
                            "type": "array",
                            "items": { "type": "string" },
                            "description": "Ordered non-empty array of label IDs."
                        }
                    },
                    "required": ["label_ids"],
                    "additionalProperties": false
                }
            }),
        ]);
    }

    tools
}

/// Dispatch a Sync Activity or Label Consolidation tool call if owned by `sync_label_ops`.
pub async fn call_sync_label_ops_tool<B: RpcBackend>(
    name: &str,
    args: &Value,
    backend: &B,
) -> Option<Result<Value, String>> {
    match name {
        "plume_list_sync_activity" => Some(dispatch_list_sync_activity(args, backend).await),
        "plume_clear_sync_activity" => Some(dispatch_clear_sync_activity(args, backend).await),
        "plume_upsert_label" => Some(dispatch_upsert_label(args, backend).await),
        "plume_delete_label" => Some(dispatch_delete_label(args, backend).await),
        "plume_merge_labels" => Some(dispatch_merge_labels(args, backend).await),
        "plume_reorder_labels" => Some(dispatch_reorder_labels(args, backend).await),
        _ => None,
    }
}

/// Read-only MCP resources exposed by Sync Activity & Label Consolidation Ops.
pub fn sync_label_ops_resources() -> Vec<Value> {
    vec![json!({
        "uri": "plume://sync/activity",
        "name": "Sync Activity Log",
        "description": "Recent per-account sync lifecycle events, durations, backoff notices, and scrubbed diagnostic errors.",
        "mimeType": "application/json"
    })]
}

/// Read a Sync Activity or Label Consolidation MCP resource by URI.
pub async fn read_sync_label_ops_resource<B: RpcBackend>(
    uri: &str,
    backend: &B,
) -> Option<Result<Value, (i32, String)>> {
    match uri {
        "plume://sync/activity" => Some(read_sync_activity_resource(backend).await),
        _ => None,
    }
}

async fn read_sync_activity_resource<B: RpcBackend>(backend: &B) -> Result<Value, (i32, String)> {
    let req = rpc_request("sync.activity_log", SyncActivityLogParams::default())
        .map_err(|e| (-32603, e))?;
    backend.call(&req).await.map_err(|e| (-32603, e))
}

async fn dispatch_list_sync_activity<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let account_id = opt_nonempty_str(args, "account_id")?.map(AccountId::new);
    let level = parse_opt_activity_level(args)?;
    let limit = clamp_u64_param(
        args,
        "limit",
        1,
        SYNC_ACTIVITY_MAX_LIMIT as u64,
        SYNC_ACTIVITY_DEFAULT_LIMIT as u64,
    )? as usize;

    let req = rpc_request(
        "sync.activity_log",
        SyncActivityLogParams {
            account_id,
            level,
            limit: Some(limit),
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_clear_sync_activity<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    if args.get("confirm").and_then(Value::as_bool) != Some(true) {
        return Err(
            "confirmation required: 'plume_clear_sync_activity' requires confirm: true".to_owned(),
        );
    }
    let account_id = opt_nonempty_str(args, "account_id")?.map(AccountId::new);
    let req = rpc_request(
        "sync.clear_activity_log",
        SyncClearActivityLogParams { account_id },
    )?;
    backend.call(&req).await
}

async fn dispatch_upsert_label<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let label_val = args.get("label").filter(|v| v.is_object()).ok_or_else(|| {
        "missing or invalid required parameter 'label': must be a JSON object".to_owned()
    })?;
    let mut label: MailLabel = serde_json::from_value(label_val.clone())
        .map_err(|e| format!("invalid parameter 'label': {e}"))?;

    let trimmed_id = label.id.trim();
    if trimmed_id.is_empty() {
        return Err("invalid parameter 'label.id': must be a non-empty string".to_owned());
    }
    label.id = trimmed_id.to_owned();
    label.name = validate_label_name(&label.name)
        .map_err(|e| format!("invalid parameter 'label.name': {e}"))?;

    let color_lower = label.color.trim().to_ascii_lowercase();
    if !LABEL_PRESET_COLORS.contains(&color_lower.as_str()) {
        return Err(format!(
            "invalid parameter 'label.color': expected one of {}, got '{}'",
            LABEL_PRESET_COLORS.join(", "),
            label.color
        ));
    }
    label.color = color_lower;

    let req = rpc_request("labels.upsert", LabelUpsertParams { label })?;
    backend.call(&req).await
}

async fn dispatch_delete_label<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let id = req_str(args, "id")?.to_owned();
    let req = rpc_request("labels.delete", LabelDeleteParams { id })?;
    backend.call(&req).await
}

async fn dispatch_merge_labels<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let source_label_ids = parse_nonempty_str_array(args, "source_label_ids")?;
    let target_label_id = req_str(args, "target_label_id")?.to_owned();
    if source_label_ids.iter().any(|id| id == &target_label_id) {
        return Err(
            "invalid parameter 'source_label_ids': cannot merge a label into itself".to_owned(),
        );
    }

    let delete_sources = match args.get("delete_sources") {
        None | Some(Value::Null) => true,
        Some(v) => v
            .as_bool()
            .ok_or_else(|| "invalid parameter 'delete_sources': must be a boolean".to_owned())?,
    };

    let req = rpc_request(
        "labels.merge",
        LabelMergeParams {
            source_label_ids,
            target_label_id,
            delete_sources,
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_reorder_labels<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let label_ids = parse_nonempty_str_array(args, "label_ids")?;
    let req = rpc_request("labels.reorder", LabelReorderParams { label_ids })?;
    backend.call(&req).await
}

fn parse_opt_activity_level(args: &Value) -> Result<Option<SyncActivityLevel>, String> {
    match args.get("level") {
        None | Some(Value::Null) => Ok(None),
        Some(Value::String(s)) => match s.trim() {
            "info" => Ok(Some(SyncActivityLevel::Info)),
            "warn" => Ok(Some(SyncActivityLevel::Warn)),
            "error" => Ok(Some(SyncActivityLevel::Error)),
            other => Err(format!(
                "invalid parameter 'level': expected 'info', 'warn', or 'error', got '{other}'"
            )),
        },
        Some(_) => Err("invalid parameter 'level': expected 'info', 'warn', or 'error'".to_owned()),
    }
}

fn parse_nonempty_str_array(args: &Value, key: &str) -> Result<Vec<String>, String> {
    let raw = args.get(key).and_then(Value::as_array).ok_or_else(|| {
        format!("missing or invalid required parameter '{key}': expected array of strings")
    })?;
    if raw.is_empty() {
        return Err(format!(
            "invalid parameter '{key}': must be a non-empty array of strings"
        ));
    }

    let mut out = Vec::with_capacity(raw.len());
    let mut seen = HashSet::with_capacity(raw.len());
    for item in raw {
        let Some(trimmed) = item.as_str().map(str::trim).filter(|s| !s.is_empty()) else {
            return Err(format!(
                "invalid parameter '{key}': must contain only non-empty strings"
            ));
        };
        if seen.insert(trimmed) {
            out.push(trimmed.to_owned());
        }
    }
    Ok(out)
}
