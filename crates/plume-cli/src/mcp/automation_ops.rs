use super::hygiene_ops::{
    call_hygiene_ops_tool, hygiene_ops_resources, hygiene_ops_tool_tier, hygiene_ops_tools,
    read_hygiene_ops_resource,
};
use super::ops_control::{
    call_ops_control_tool, ops_control_resources, ops_control_tool_tier, ops_control_tools,
    read_ops_control_resource,
};
use super::rule_audit_ops::{
    call_rule_audit_ops_tool, read_rule_audit_ops_resource, rule_audit_ops_resources,
    rule_audit_ops_tool_tier, rule_audit_ops_tools,
};
use super::scheduling_ops::{
    call_scheduling_ops_tool, read_scheduling_ops_resource, scheduling_ops_resources,
    scheduling_ops_tool_tier, scheduling_ops_tools,
};
use super::search_trust_ops::{
    call_search_trust_ops_tool, read_search_trust_ops_resource, search_trust_ops_resources,
    search_trust_ops_tool_tier, search_trust_ops_tools,
};
use super::tools::{MAX_LIST_LIMIT, McpServerConfig, RpcBackend, ToolTier, req_str, rpc_request};
use plume_protocol::{
    OfflineQueueDiscardParams, OfflineQueueRetryParams, RetentionPolicyIdParams,
    RetentionPreviewParams, RpcRequest, RuleRunParams,
};
use serde_json::{Value, json};

const MIN_PREVIEW_SAMPLE_LIMIT: u64 = 1;
const MAX_PREVIEW_SAMPLE_LIMIT: u64 = MAX_LIST_LIMIT as u64;
const DEFAULT_PREVIEW_SAMPLE_LIMIT: u64 = 10;

/// Permission tier lookup for Automation Rules, Retention Policies, and Offline Queue MCP tools.
pub fn automation_ops_tool_tier(name: &str) -> Option<ToolTier> {
    match name {
        "plume_list_rules"
        | "plume_list_retention_policies"
        | "plume_preview_retention_policy"
        | "plume_list_offline_queue" => Some(ToolTier::ReadOnly),
        "plume_run_rule"
        | "plume_run_retention_policy"
        | "plume_retry_offline_queue"
        | "plume_discard_offline_mutation" => Some(ToolTier::Triage),
        _ => scheduling_ops_tool_tier(name)
            .or_else(|| hygiene_ops_tool_tier(name))
            .or_else(|| rule_audit_ops_tool_tier(name))
            .or_else(|| ops_control_tool_tier(name))
            .or_else(|| search_trust_ops_tool_tier(name)),
    }
}

/// Return MCP `tools/list` descriptors for Automation and Offline Queue tools visible under `config`.
pub fn automation_ops_tools(config: &McpServerConfig) -> Vec<Value> {
    let mut tools = vec![
        json!({
            "name": "plume_list_rules",
            "description": "List configured Smart Mail Rules along with enabled and total rule counts (read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {},
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_retention_policies",
            "description": "List configured Retention & Auto-Sweep policies (read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {},
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_preview_retention_policy",
            "description": "Dry-run a retention policy to inspect matched count and sample messages before sweeping (sample_limit 1..=50, default 10).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "policy_id": {
                        "type": "string",
                        "description": "Target retention policy ID to preview."
                    },
                    "sample_limit": {
                        "type": "integer",
                        "minimum": MIN_PREVIEW_SAMPLE_LIMIT,
                        "maximum": MAX_PREVIEW_SAMPLE_LIMIT,
                        "description": "Maximum sample messages to return (clamped to 1..=50, default 10)."
                    }
                },
                "required": ["policy_id"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_offline_queue",
            "description": "List pending, retrying, and failed mutations in the offline sync queue (read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {},
                "additionalProperties": false
            }
        }),
    ];

    if config.allow_triage {
        tools.extend([
            json!({
                "name": "plume_run_rule",
                "description": "Retroactively execute an existing Smart Mail Rule by rule_id (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "rule_id": {
                            "type": "string",
                            "description": "Target mail rule ID to execute."
                        }
                    },
                    "required": ["rule_id"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_run_retention_policy",
                "description": "Execute a configured retention archive/cleanup sweep by policy_id (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "policy_id": {
                            "type": "string",
                            "description": "Target retention policy ID to execute."
                        }
                    },
                    "required": ["policy_id"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_retry_offline_queue",
                "description": "Retry a specific offline mutation by mutation_id, or omit mutation_id to retry all queued/failed mutations (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "mutation_id": {
                            "type": "string",
                            "description": "Optional offline mutation ID to retry; omit to retry all queued or failed items."
                        }
                    },
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_discard_offline_mutation",
                "description": "Permanently discard an unrecoverable offline mutation by mutation_id (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "mutation_id": {
                            "type": "string",
                            "description": "Required offline mutation ID to discard."
                        }
                    },
                    "required": ["mutation_id"],
                    "additionalProperties": false
                }
            }),
        ]);
    }

    tools.extend(scheduling_ops_tools(config));
    tools.extend(hygiene_ops_tools(config));
    tools.extend(rule_audit_ops_tools(config));
    tools.extend(ops_control_tools(config));
    tools.extend(search_trust_ops_tools(config));
    tools
}

/// Dispatch an Automation or Offline Queue tool call if `name` is owned by `automation_ops`.
pub async fn call_automation_ops_tool<B: RpcBackend>(
    name: &str,
    args: &Value,
    backend: &B,
) -> Option<Result<Value, String>> {
    match name {
        "plume_list_rules" => Some(dispatch_list_rules(backend).await),
        "plume_list_retention_policies" => Some(dispatch_list_retention(backend).await),
        "plume_preview_retention_policy" => Some(dispatch_preview_retention(args, backend).await),
        "plume_list_offline_queue" => Some(dispatch_list_offline_queue(backend).await),
        "plume_run_rule" => Some(dispatch_run_rule(args, backend).await),
        "plume_run_retention_policy" => Some(dispatch_run_retention(args, backend).await),
        "plume_retry_offline_queue" => Some(dispatch_retry_offline_queue(args, backend).await),
        "plume_discard_offline_mutation" => {
            Some(dispatch_discard_offline_mutation(args, backend).await)
        }
        _ => match call_scheduling_ops_tool(name, args, backend).await {
            Some(res) => Some(res),
            None => match call_hygiene_ops_tool(name, args, backend).await {
                Some(res) => Some(res),
                None => match call_rule_audit_ops_tool(name, args, backend).await {
                    Some(res) => Some(res),
                    None => match call_ops_control_tool(name, args, backend).await {
                        Some(res) => Some(res),
                        None => call_search_trust_ops_tool(name, args, backend).await,
                    },
                },
            },
        },
    }
}

/// Read-only MCP resources exposed for Automation Rules, Retention Policies, and Offline Queue.
pub fn automation_ops_resources() -> Vec<Value> {
    let mut resources = vec![
        json!({
            "uri": "plume://automation/rules",
            "name": "Automation Rules",
            "description": "Configured Smart Mail Rules with enabled and total counts.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://automation/retention",
            "name": "Retention Policies",
            "description": "Configured Retention & Auto-Sweep policies.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://sync/offline-queue",
            "name": "Offline Mutation Queue",
            "description": "Pending, retrying, and failed mutations in the offline sync queue.",
            "mimeType": "application/json"
        }),
    ];
    resources.extend(scheduling_ops_resources());
    resources.extend(hygiene_ops_resources());
    resources.extend(rule_audit_ops_resources());
    resources.extend(ops_control_resources());
    resources.extend(search_trust_ops_resources());
    resources
}

/// Read an Automation or Offline Queue MCP resource by URI.
pub async fn read_automation_ops_resource<B: RpcBackend>(
    uri: &str,
    backend: &B,
) -> Option<Result<Value, (i32, String)>> {
    match uri {
        "plume://automation/rules" => {
            Some(dispatch_list_rules(backend).await.map_err(|e| (-32603, e)))
        }
        "plume://automation/retention" => Some(
            dispatch_list_retention(backend)
                .await
                .map_err(|e| (-32603, e)),
        ),
        "plume://sync/offline-queue" => Some(
            dispatch_list_offline_queue(backend)
                .await
                .map_err(|e| (-32603, e)),
        ),
        _ => match read_scheduling_ops_resource(uri, backend).await {
            Some(res) => Some(res),
            None => match read_hygiene_ops_resource(uri, backend).await {
                Some(res) => Some(res),
                None => match read_rule_audit_ops_resource(uri, backend).await {
                    Some(res) => Some(res),
                    None => match read_ops_control_resource(uri, backend).await {
                        Some(res) => Some(res),
                        None => read_search_trust_ops_resource(uri, backend).await,
                    },
                },
            },
        },
    }
}

pub(super) fn clamp_u64_param(
    args: &Value,
    key: &str,
    min: u64,
    max: u64,
    default: u64,
) -> Result<u64, String> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(default),
        Some(v) => v.as_u64().map(|n| n.clamp(min, max)).ok_or_else(|| {
            format!("invalid params: parameter '{key}' must be a non-negative integer")
        }),
    }
}

pub(super) fn opt_nonempty_str(args: &Value, key: &str) -> Result<Option<String>, String> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(None),
        Some(Value::String(s)) => {
            let trimmed = s.trim();
            if trimmed.is_empty() {
                Err(format!(
                    "parameter '{key}' must be a non-empty string when provided"
                ))
            } else {
                Ok(Some(trimmed.to_owned()))
            }
        }
        Some(_) => Err(format!(
            "parameter '{key}' must be a non-empty string when provided"
        )),
    }
}

fn extract_rules_vec(val: &Value) -> Vec<Value> {
    match val {
        Value::Array(items) => items.clone(),
        Value::Object(obj) => obj
            .get("rules")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default(),
        _ => Vec::new(),
    }
}

async fn dispatch_list_rules<B: RpcBackend>(backend: &B) -> Result<Value, String> {
    let val = backend
        .call(&RpcRequest::new("rules.list", json!({})))
        .await?;
    let rules = extract_rules_vec(&val);
    let total_count = rules.len();
    let enabled_count = rules
        .iter()
        .filter(|rule| rule.get("enabled").and_then(Value::as_bool) == Some(true))
        .count();

    Ok(json!({
        "total_count": total_count,
        "enabled_count": enabled_count,
        "rules": rules,
    }))
}

async fn dispatch_list_retention<B: RpcBackend>(backend: &B) -> Result<Value, String> {
    backend
        .call(&RpcRequest::new("retention.list", json!({})))
        .await
}

async fn dispatch_preview_retention<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let policy_id = req_str(args, "policy_id")?.to_owned();
    let sample_limit = clamp_u64_param(
        args,
        "sample_limit",
        MIN_PREVIEW_SAMPLE_LIMIT,
        MAX_PREVIEW_SAMPLE_LIMIT,
        DEFAULT_PREVIEW_SAMPLE_LIMIT,
    )? as usize;

    let req = rpc_request(
        "retention.preview",
        RetentionPreviewParams {
            policy_id,
            sample_limit,
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_list_offline_queue<B: RpcBackend>(backend: &B) -> Result<Value, String> {
    backend
        .call(&RpcRequest::new("offline_queue.list", json!({})))
        .await
}

async fn dispatch_run_rule<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let rule_id = req_str(args, "rule_id")?.to_owned();
    let req = rpc_request("rules.run", RuleRunParams { rule_id })?;
    backend.call(&req).await
}

async fn dispatch_run_retention<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let policy_id = req_str(args, "policy_id")?.to_owned();
    let req = rpc_request("retention.run", RetentionPolicyIdParams { policy_id })?;
    backend.call(&req).await
}

async fn dispatch_retry_offline_queue<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let mutation_id = opt_nonempty_str(args, "mutation_id")?;
    let req = rpc_request(
        "offline_queue.retry_now",
        OfflineQueueRetryParams { mutation_id },
    )?;
    backend.call(&req).await
}

async fn dispatch_discard_offline_mutation<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let mutation_id = req_str(args, "mutation_id")?.to_owned();
    let req = rpc_request(
        "offline_queue.discard",
        OfflineQueueDiscardParams { mutation_id },
    )?;
    backend.call(&req).await
}
