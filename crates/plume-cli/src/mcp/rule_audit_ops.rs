use super::automation_ops::{clamp_u64_param, opt_nonempty_str};
use super::tools::{MAX_LIST_LIMIT, McpServerConfig, RpcBackend, ToolTier, req_str, rpc_request};
use plume_core::{
    MailCategory, MailRule, MessageId, RULE_EXECUTION_LOG_DEFAULT_LIMIT,
    RULE_EXECUTION_LOG_MAX_LIMIT,
};
use plume_protocol::{
    MessageSetCategoryParams, RpcRequest, RuleAuditLogClearParams, RuleAuditLogListParams,
    RulePreviewParams,
};
use serde_json::{Value, json};

const MIN_LIMIT: u64 = 1;
const DEFAULT_AUDIT_LIMIT: u64 = RULE_EXECUTION_LOG_DEFAULT_LIMIT as u64;
const MAX_AUDIT_LIMIT: u64 = RULE_EXECUTION_LOG_MAX_LIMIT as u64;
const DEFAULT_RULE_PREVIEW_LIMIT: u64 = 20;
const MAX_RULE_PREVIEW_LIMIT: u64 = MAX_LIST_LIMIT as u64;

/// Permission tier lookup for Rule Audit Log, Hit Stats, Templates, Rule Preview, and Category MCP tools.
pub fn rule_audit_ops_tool_tier(name: &str) -> Option<ToolTier> {
    match name {
        "plume_list_rule_audit_log"
        | "plume_list_rule_hit_stats"
        | "plume_list_templates"
        | "plume_preview_rule" => Some(ToolTier::ReadOnly),
        "plume_clear_rule_audit_log" | "plume_set_message_category" => Some(ToolTier::Triage),
        _ => None,
    }
}

/// Return MCP `tools/list` descriptors for Rule Audit, Preview, Templates, and Category tools.
pub fn rule_audit_ops_tools(config: &McpServerConfig) -> Vec<Value> {
    let mut tools = vec![
        json!({
            "name": "plume_list_rule_audit_log",
            "description": "List recent smart mail rule execution audit log entries, optionally filtered by rule_id or account_id (limit 1..=200, default 50, read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "rule_id": {
                        "type": "string",
                        "description": "Optional rule ID filter."
                    },
                    "account_id": {
                        "type": "string",
                        "description": "Optional account ID filter."
                    },
                    "limit": {
                        "type": "integer",
                        "minimum": MIN_LIMIT,
                        "maximum": MAX_AUDIT_LIMIT,
                        "description": "Maximum log entries to return (clamped to 1..=200, default 50)."
                    }
                },
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_rule_hit_stats",
            "description": "List aggregated hit counts and latest execution timestamps per smart mail rule from the audit log (read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {},
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_templates",
            "description": "List saved quick-reply templates with shortcuts and usage counts (read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {},
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_preview_rule",
            "description": "Dry-run an existing smart mail rule by rule_id against inbox messages without modifying state (limit 1..=50, default 20, read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "rule_id": {
                        "type": "string",
                        "description": "Target mail rule ID to look up and preview."
                    },
                    "limit": {
                        "type": "integer",
                        "minimum": MIN_LIMIT,
                        "maximum": MAX_RULE_PREVIEW_LIMIT,
                        "description": "Maximum sample matching messages to return (clamped to 1..=50, default 20)."
                    }
                },
                "required": ["rule_id"],
                "additionalProperties": false
            }
        }),
    ];

    if config.allow_triage {
        tools.extend([
            json!({
                "name": "plume_clear_rule_audit_log",
                "description": "Clear persisted rule execution audit log entries, optionally scoped by rule_id and/or older_than_days (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "rule_id": {
                            "type": "string",
                            "description": "Optional rule ID filter; omit to clear across all rules."
                        },
                        "older_than_days": {
                            "type": "integer",
                            "minimum": 0,
                            "description": "Optional age threshold in days; omit to clear all matching entries."
                        }
                    },
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_set_message_category",
                "description": "Override the smart inbox category (primary, promotions, newsletters, updates) on a message and optionally persist the sender preference (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "message_id": {
                            "type": "string",
                            "description": "Target message ID."
                        },
                        "category": {
                            "type": "string",
                            "enum": ["primary", "promotions", "newsletters", "updates"],
                            "description": "Target category: primary, promotions, newsletters, or updates."
                        },
                        "apply_to_sender": {
                            "type": "boolean",
                            "description": "Also apply this category preference to future emails from the sender (default false)."
                        }
                    },
                    "required": ["message_id", "category"],
                    "additionalProperties": false
                }
            }),
        ]);
    }

    tools
}

/// Dispatch a Rule Audit, Preview, Templates, or Category tool call if owned by `rule_audit_ops`.
pub async fn call_rule_audit_ops_tool<B: RpcBackend>(
    name: &str,
    args: &Value,
    backend: &B,
) -> Option<Result<Value, String>> {
    match name {
        "plume_list_rule_audit_log" => Some(dispatch_list_rule_audit_log(args, backend).await),
        "plume_list_rule_hit_stats" => Some(
            backend
                .call(&RpcRequest::new("rules.hit_stats", json!({})))
                .await,
        ),
        "plume_list_templates" => Some(
            backend
                .call(&RpcRequest::new("templates.list", json!({})))
                .await,
        ),
        "plume_preview_rule" => Some(dispatch_preview_rule(args, backend).await),
        "plume_clear_rule_audit_log" => Some(dispatch_clear_rule_audit_log(args, backend).await),
        "plume_set_message_category" => Some(dispatch_set_message_category(args, backend).await),
        _ => None,
    }
}

/// Read-only MCP resources exposed for Rule Audit Log, Hit Stats, and Reply Templates.
pub fn rule_audit_ops_resources() -> Vec<Value> {
    vec![
        json!({
            "uri": "plume://rules/audit-log",
            "name": "Rule Execution Audit Log",
            "description": "Up to 50 most recent smart mail rule execution audit entries.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://rules/hit-stats",
            "name": "Rule Hit Statistics",
            "description": "Aggregated hit counts and latest execution timestamps per mail rule.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://templates",
            "name": "Reply Templates",
            "description": "Saved quick-reply email templates and shortcuts.",
            "mimeType": "application/json"
        }),
    ]
}

/// Read a Rule Audit Log, Hit Stats, or Templates MCP resource by URI.
pub async fn read_rule_audit_ops_resource<B: RpcBackend>(
    uri: &str,
    backend: &B,
) -> Option<Result<Value, (i32, String)>> {
    match uri {
        "plume://rules/audit-log" => Some(read_audit_log_resource(backend).await),
        "plume://rules/hit-stats" => Some(
            backend
                .call(&RpcRequest::new("rules.hit_stats", json!({})))
                .await
                .map_err(|e| (-32603, e)),
        ),
        "plume://templates" => Some(
            backend
                .call(&RpcRequest::new("templates.list", json!({})))
                .await
                .map_err(|e| (-32603, e)),
        ),
        _ => None,
    }
}

async fn read_audit_log_resource<B: RpcBackend>(backend: &B) -> Result<Value, (i32, String)> {
    let req = rpc_request(
        "rules.audit_log",
        RuleAuditLogListParams {
            rule_id: None,
            account_id: None,
            limit: Some(RULE_EXECUTION_LOG_DEFAULT_LIMIT),
        },
    )
    .map_err(|e| (-32603, e))?;
    backend.call(&req).await.map_err(|e| (-32603, e))
}

async fn dispatch_list_rule_audit_log<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let rule_id = opt_nonempty_str(args, "rule_id")?;
    let account_id = opt_nonempty_str(args, "account_id")?;
    let limit = clamp_u64_param(
        args,
        "limit",
        MIN_LIMIT,
        MAX_AUDIT_LIMIT,
        DEFAULT_AUDIT_LIMIT,
    )? as usize;

    let req = rpc_request(
        "rules.audit_log",
        RuleAuditLogListParams {
            rule_id,
            account_id,
            limit: Some(limit),
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_preview_rule<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let rule_id = req_str(args, "rule_id")?;
    let limit = clamp_u64_param(
        args,
        "limit",
        MIN_LIMIT,
        MAX_RULE_PREVIEW_LIMIT,
        DEFAULT_RULE_PREVIEW_LIMIT,
    )? as usize;

    let list_val = backend
        .call(&RpcRequest::new("rules.list", json!({})))
        .await?;
    let rules = extract_mail_rules(list_val)?;
    let rule = rules
        .into_iter()
        .find(|r| r.id == rule_id)
        .ok_or_else(|| format!("rule '{rule_id}' not found"))?;

    let req = rpc_request(
        "rules.preview",
        RulePreviewParams {
            rule,
            limit: Some(limit),
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_clear_rule_audit_log<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let rule_id = opt_nonempty_str(args, "rule_id")?;
    let older_than_days = opt_u32_param(args, "older_than_days")?;

    let req = rpc_request(
        "rules.clear_audit_log",
        RuleAuditLogClearParams {
            rule_id,
            older_than_days,
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_set_message_category<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let message_id = MessageId::new(req_str(args, "message_id")?);
    let category = parse_strict_category(args)?;
    let apply_to_sender = opt_bool_param(args, "apply_to_sender")?.unwrap_or(false);

    let req = rpc_request(
        "messages.set_category",
        MessageSetCategoryParams {
            message_id,
            category,
            apply_to_sender,
        },
    )?;
    backend.call(&req).await
}

fn extract_mail_rules(val: Value) -> Result<Vec<MailRule>, String> {
    let target = match val {
        Value::Array(_) => val,
        Value::Object(mut obj) => obj.remove("rules").unwrap_or(Value::Null),
        _ => Value::Null,
    };
    serde_json::from_value(target)
        .map_err(|e| format!("invalid rules.list response from daemon: {e}"))
}

fn parse_strict_category(args: &Value) -> Result<MailCategory, String> {
    let raw = req_str(args, "category")?;
    match raw.to_ascii_lowercase().as_str() {
        "primary" => Ok(MailCategory::Primary),
        "promotions" => Ok(MailCategory::Promotions),
        "newsletters" => Ok(MailCategory::Newsletters),
        "updates" => Ok(MailCategory::Updates),
        _ => Err(format!(
            "invalid parameter 'category': '{raw}'; expected one of primary, promotions, newsletters, updates"
        )),
    }
}

fn opt_bool_param(args: &Value, key: &str) -> Result<Option<bool>, String> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(None),
        Some(v) => v
            .as_bool()
            .map(Some)
            .ok_or_else(|| format!("invalid parameter '{key}': must be a boolean")),
    }
}

fn opt_u32_param(args: &Value, key: &str) -> Result<Option<u32>, String> {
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
