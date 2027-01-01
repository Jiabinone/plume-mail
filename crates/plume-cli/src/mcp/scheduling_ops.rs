use super::automation_ops::{clamp_u64_param, opt_nonempty_str};
use super::tools::{McpServerConfig, RpcBackend, ToolTier, req_str};
use plume_protocol::RpcRequest;
use serde_json::{Value, json};

const MIN_LIMIT: u64 = 1;
const MAX_RUN_OR_LOG_LIMIT: u64 = 200;
const DEFAULT_RUN_OR_LOG_LIMIT: u64 = 50;
const MAX_OOO_PREVIEW_LIMIT: u64 = 100;
const DEFAULT_OOO_PREVIEW_LIMIT: u64 = 20;
const MIN_PREVIEW_COUNT: u64 = 1;
const MAX_PREVIEW_COUNT: u64 = 20;
const DEFAULT_PREVIEW_COUNT: u64 = 5;

/// Permission tier lookup for Recurring Scheduled Emails and Out-of-Office MCP tools.
pub fn scheduling_ops_tool_tier(name: &str) -> Option<ToolTier> {
    match name {
        "plume_list_recurring"
        | "plume_list_recurring_runs"
        | "plume_preview_recurring"
        | "plume_list_ooo"
        | "plume_get_ooo"
        | "plume_preview_ooo"
        | "plume_list_ooo_log" => Some(ToolTier::ReadOnly),
        "plume_set_recurring_paused"
        | "plume_delete_recurring"
        | "plume_set_ooo"
        | "plume_clear_ooo_log" => Some(ToolTier::Triage),
        "plume_upsert_recurring" | "plume_run_recurring_now" => Some(ToolTier::Send),
        _ => None,
    }
}

/// Return MCP `tools/list` descriptors for Recurring Scheduled Emails and Out-of-Office tools.
pub fn scheduling_ops_tools(config: &McpServerConfig) -> Vec<Value> {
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
            "name": "plume_list_recurring",
            "description": "List recurring scheduled email rules, optionally filtered by account_id (read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "account_id": {
                        "type": "string",
                        "description": "Optional account ID filter."
                    }
                },
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_recurring_runs",
            "description": "List execution history entries for a recurring schedule (limit 1..=200, default 50, read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "schedule_id": {
                        "type": "string",
                        "description": "Target recurring schedule ID."
                    },
                    "limit": {
                        "type": "integer",
                        "minimum": MIN_LIMIT,
                        "maximum": MAX_RUN_OR_LOG_LIMIT,
                        "description": "Maximum run entries to return (clamped to 1..=200, default 50)."
                    }
                },
                "required": ["schedule_id"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_preview_recurring",
            "description": "Preview upcoming run timestamps for a RecurringSchedule object without saving or sending (count 1..=20, default 5, read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "schedule": {
                        "type": "object",
                        "description": "RecurringSchedule JSON object to evaluate."
                    },
                    "count": {
                        "type": "integer",
                        "minimum": MIN_PREVIEW_COUNT,
                        "maximum": MAX_PREVIEW_COUNT,
                        "description": "Number of upcoming runs to preview (clamped to 1..=20, default 5)."
                    },
                    "from_ts": {
                        "type": "integer",
                        "description": "Optional starting Unix epoch timestamp in seconds."
                    }
                },
                "required": ["schedule"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_ooo",
            "description": "List all configured per-account Out-of-Office auto-reply settings (read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {},
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_get_ooo",
            "description": "Get the Out-of-Office auto-reply configuration for a specific account_id (read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "account_id": {
                        "type": "string",
                        "description": "Target account ID."
                    }
                },
                "required": ["account_id"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_preview_ooo",
            "description": "Dry-run Out-of-Office RFC 3834 eligibility against recent inbox messages for an account (limit 1..=100, default 20, read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "account_id": {
                        "type": "string",
                        "description": "Target account ID."
                    },
                    "config": {
                        "type": "object",
                        "description": "Optional OutOfOfficeConfig JSON object override to preview before saving."
                    },
                    "limit": {
                        "type": "integer",
                        "minimum": MIN_LIMIT,
                        "maximum": MAX_OOO_PREVIEW_LIMIT,
                        "description": "Maximum recent messages to evaluate (clamped to 1..=100, default 20)."
                    }
                },
                "required": ["account_id"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_ooo_log",
            "description": "List per-sender Out-of-Office cooldown reply log entries for an account (limit 1..=200, default 50, read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "account_id": {
                        "type": "string",
                        "description": "Target account ID."
                    },
                    "limit": {
                        "type": "integer",
                        "minimum": MIN_LIMIT,
                        "maximum": MAX_RUN_OR_LOG_LIMIT,
                        "description": "Maximum log entries to return (clamped to 1..=200, default 50)."
                    }
                },
                "required": ["account_id"],
                "additionalProperties": false
            }
        }),
    ]
}

fn triage_tools() -> Vec<Value> {
    vec![
        json!({
            "name": "plume_set_recurring_paused",
            "description": "Pause or resume a recurring scheduled email rule by id (requires --allow-triage).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "id": {
                        "type": "string",
                        "description": "Target recurring schedule ID."
                    },
                    "paused": {
                        "type": "boolean",
                        "description": "Set true to pause or false to resume."
                    }
                },
                "required": ["id", "paused"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_delete_recurring",
            "description": "Delete a recurring scheduled email rule by id (requires --allow-triage).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "id": {
                        "type": "string",
                        "description": "Target recurring schedule ID to delete."
                    }
                },
                "required": ["id"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_set_ooo",
            "description": "Create or update an Out-of-Office auto-reply configuration (requires --allow-triage).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "config": {
                        "type": "object",
                        "description": "OutOfOfficeConfig JSON object."
                    }
                },
                "required": ["config"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_clear_ooo_log",
            "description": "Clear Out-of-Office cooldown log entries for an account, optionally restricted to one sender_addr (requires --allow-triage).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "account_id": {
                        "type": "string",
                        "description": "Target account ID."
                    },
                    "sender_addr": {
                        "type": "string",
                        "description": "Optional sender email address to reset cooldown for."
                    }
                },
                "required": ["account_id"],
                "additionalProperties": false
            }
        }),
    ]
}

fn send_tools() -> Vec<Value> {
    vec![
        json!({
            "name": "plume_upsert_recurring",
            "description": "Create or update a recurring scheduled email rule that dispatches outgoing mail on cadence (requires --allow-send).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "schedule": {
                        "type": "object",
                        "description": "RecurringSchedule JSON object."
                    }
                },
                "required": ["schedule"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_run_recurring_now",
            "description": "Immediately enqueue a manual send for an existing recurring schedule (requires --allow-send).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "id": {
                        "type": "string",
                        "description": "Target recurring schedule ID to trigger immediately."
                    }
                },
                "required": ["id"],
                "additionalProperties": false
            }
        }),
    ]
}

/// Dispatch a Recurring Scheduled Emails or Out-of-Office tool call if owned by `scheduling_ops`.
pub async fn call_scheduling_ops_tool<B: RpcBackend>(
    name: &str,
    args: &Value,
    backend: &B,
) -> Option<Result<Value, String>> {
    match name {
        "plume_list_recurring" => Some(dispatch_list_recurring(args, backend).await),
        "plume_list_recurring_runs" => Some(dispatch_list_recurring_runs(args, backend).await),
        "plume_preview_recurring" => Some(dispatch_preview_recurring(args, backend).await),
        "plume_list_ooo" => Some(
            backend
                .call(&RpcRequest::new("accounts.list_ooo", json!({})))
                .await,
        ),
        "plume_get_ooo" => Some(dispatch_get_ooo(args, backend).await),
        "plume_preview_ooo" => Some(dispatch_preview_ooo(args, backend).await),
        "plume_list_ooo_log" => Some(dispatch_list_ooo_log(args, backend).await),
        "plume_set_recurring_paused" => Some(dispatch_set_recurring_paused(args, backend).await),
        "plume_delete_recurring" => Some(dispatch_delete_recurring(args, backend).await),
        "plume_set_ooo" => Some(dispatch_set_ooo(args, backend).await),
        "plume_clear_ooo_log" => Some(dispatch_clear_ooo_log(args, backend).await),
        "plume_upsert_recurring" => Some(dispatch_upsert_recurring(args, backend).await),
        "plume_run_recurring_now" => Some(dispatch_run_recurring_now(args, backend).await),
        _ => None,
    }
}

/// Read-only MCP resources exposed for Recurring Scheduled Emails and Out-of-Office configs.
pub fn scheduling_ops_resources() -> Vec<Value> {
    vec![
        json!({
            "uri": "plume://automation/recurring",
            "name": "Recurring Scheduled Emails",
            "description": "Configured recurring scheduled email rules.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://accounts/ooo",
            "name": "Out-of-Office Configurations",
            "description": "Configured per-account Out-of-Office auto-responder settings.",
            "mimeType": "application/json"
        }),
    ]
}

/// Read a Recurring Scheduled Emails or Out-of-Office MCP resource by URI.
pub async fn read_scheduling_ops_resource<B: RpcBackend>(
    uri: &str,
    backend: &B,
) -> Option<Result<Value, (i32, String)>> {
    match uri {
        "plume://automation/recurring" => Some(
            backend
                .call(&RpcRequest::new("recurring.list", json!({})))
                .await
                .map_err(|e| (-32603, e)),
        ),
        "plume://accounts/ooo" => Some(
            backend
                .call(&RpcRequest::new("accounts.list_ooo", json!({})))
                .await
                .map_err(|e| (-32603, e)),
        ),
        _ => None,
    }
}

fn req_obj<'a>(args: &'a Value, key: &str) -> Result<&'a Value, String> {
    args.get(key)
        .filter(|v| v.is_object())
        .ok_or_else(|| format!("missing or invalid parameter '{key}': must be a JSON object"))
}

fn opt_obj<'a>(args: &'a Value, key: &str) -> Result<Option<&'a Value>, String> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(None),
        Some(v) if v.is_object() => Ok(Some(v)),
        Some(_) => Err(format!("invalid parameter '{key}': must be a JSON object")),
    }
}

fn opt_i64(args: &Value, key: &str) -> Result<Option<i64>, String> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(None),
        Some(v) => v
            .as_i64()
            .map(Some)
            .ok_or_else(|| format!("invalid parameter '{key}': must be an integer")),
    }
}

fn req_bool(args: &Value, key: &str) -> Result<bool, String> {
    args.get(key)
        .and_then(Value::as_bool)
        .ok_or_else(|| format!("missing or invalid boolean parameter '{key}'"))
}

fn unwrap_object_wrapper<'a>(val: &'a Value, wrapper_key: &str) -> &'a Value {
    if let Some(obj) = val.as_object()
        && obj.len() == 1
        && let Some(inner) = obj.get(wrapper_key)
        && inner.is_object()
    {
        return inner;
    }
    val
}

async fn dispatch_list_recurring<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let params = match opt_nonempty_str(args, "account_id")? {
        Some(account_id) => json!({ "account_id": account_id }),
        None => json!({}),
    };
    backend
        .call(&RpcRequest::new("recurring.list", params))
        .await
}

async fn dispatch_list_recurring_runs<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let schedule_id = req_str(args, "schedule_id")?;
    let limit = clamp_u64_param(
        args,
        "limit",
        MIN_LIMIT,
        MAX_RUN_OR_LOG_LIMIT,
        DEFAULT_RUN_OR_LOG_LIMIT,
    )?;
    backend
        .call(&RpcRequest::new(
            "recurring.list_runs",
            json!({ "schedule_id": schedule_id, "limit": limit }),
        ))
        .await
}

async fn dispatch_preview_recurring<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let schedule = unwrap_object_wrapper(req_obj(args, "schedule")?, "schedule");
    let count = clamp_u64_param(
        args,
        "count",
        MIN_PREVIEW_COUNT,
        MAX_PREVIEW_COUNT,
        DEFAULT_PREVIEW_COUNT,
    )?;
    let from_ts = opt_i64(args, "from_ts")?;
    let mut params = json!({
        "schedule": schedule,
        "count": count,
    });
    if let Some(ts) = from_ts {
        params["from_ts"] = json!(ts);
    }
    backend
        .call(&RpcRequest::new("recurring.preview", params))
        .await
}

async fn dispatch_get_ooo<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let account_id = req_str(args, "account_id")?;
    backend
        .call(&RpcRequest::new(
            "accounts.get_ooo",
            json!({ "account_id": account_id }),
        ))
        .await
}

async fn dispatch_preview_ooo<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let account_id = req_str(args, "account_id")?;
    let config = opt_obj(args, "config")?.map(|v| unwrap_object_wrapper(v, "config"));
    let limit = clamp_u64_param(
        args,
        "limit",
        MIN_LIMIT,
        MAX_OOO_PREVIEW_LIMIT,
        DEFAULT_OOO_PREVIEW_LIMIT,
    )?;
    let mut params = json!({
        "account_id": account_id,
        "limit": limit,
    });
    if let Some(cfg) = config {
        params["config"] = cfg.clone();
    }
    backend
        .call(&RpcRequest::new("accounts.preview_ooo", params))
        .await
}

async fn dispatch_list_ooo_log<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let account_id = req_str(args, "account_id")?;
    let limit = clamp_u64_param(
        args,
        "limit",
        MIN_LIMIT,
        MAX_RUN_OR_LOG_LIMIT,
        DEFAULT_RUN_OR_LOG_LIMIT,
    )?;
    backend
        .call(&RpcRequest::new(
            "accounts.list_ooo_log",
            json!({ "account_id": account_id, "limit": limit }),
        ))
        .await
}

async fn dispatch_set_recurring_paused<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let id = req_str(args, "id")?;
    let paused = req_bool(args, "paused")?;
    backend
        .call(&RpcRequest::new(
            "recurring.set_paused",
            json!({ "id": id, "paused": paused }),
        ))
        .await
}

async fn dispatch_delete_recurring<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let id = req_str(args, "id")?;
    backend
        .call(&RpcRequest::new("recurring.delete", json!({ "id": id })))
        .await
}

async fn dispatch_set_ooo<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let config = unwrap_object_wrapper(req_obj(args, "config")?, "config");
    backend
        .call(&RpcRequest::new(
            "accounts.set_ooo",
            json!({ "config": config }),
        ))
        .await
}

async fn dispatch_clear_ooo_log<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let account_id = req_str(args, "account_id")?;
    let mut params = json!({ "account_id": account_id });
    if let Some(sender_addr) = opt_nonempty_str(args, "sender_addr")? {
        params["sender_addr"] = json!(sender_addr);
    }
    backend
        .call(&RpcRequest::new("accounts.clear_ooo_log", params))
        .await
}

async fn dispatch_upsert_recurring<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let schedule = unwrap_object_wrapper(req_obj(args, "schedule")?, "schedule");
    backend
        .call(&RpcRequest::new(
            "recurring.upsert",
            json!({ "schedule": schedule }),
        ))
        .await
}

async fn dispatch_run_recurring_now<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let id = req_str(args, "id")?;
    backend
        .call(&RpcRequest::new("recurring.run_now", json!({ "id": id })))
        .await
}
