use super::automation_ops::{clamp_u64_param, opt_nonempty_str};
use super::tools::{McpServerConfig, RpcBackend, ToolTier, req_str, rpc_request};
use plume_core::{AccountId, MailRule, MessageId, normalize_rule, validate_rule};
use plume_protocol::{
    AccountIdParams, RuleDeleteParams, RuleUpsertParams, ScreenerListParams, ScreenerResetParams,
    SenderPrefAddrParams, SubscriptionUnsubscribeParams,
};
use serde_json::{Value, json};

const MIN_SCREENER_LIMIT: u64 = 1;
const MAX_SCREENER_LIMIT: u64 = 100;
const DEFAULT_SCREENER_LIMIT: u64 = 50;

/// Permission tier lookup for Account Sync, Rules CRUD, Screener Reset, and Sender Governance tools.
pub fn ops_control_tool_tier(name: &str) -> Option<ToolTier> {
    match name {
        "plume_list_screener_decisions" => Some(ToolTier::ReadOnly),
        "plume_sync_account"
        | "plume_upsert_rule"
        | "plume_delete_rule"
        | "plume_reset_screener"
        | "plume_reset_sender_prefs" => Some(ToolTier::Triage),
        "plume_unsubscribe_sender" => Some(ToolTier::Send),
        _ => None,
    }
}

/// Return MCP `tools/list` descriptors for Ops Control tools visible under `config`.
pub fn ops_control_tools(config: &McpServerConfig) -> Vec<Value> {
    let mut tools = vec![json!({
        "name": "plume_list_screener_decisions",
        "description": "List persisted sender screening decisions (approved, feed, blocked) and summary counts (limit 1..=100, default 50, read-only).",
        "inputSchema": {
            "type": "object",
            "properties": {
                "limit": {
                    "type": "integer",
                    "minimum": MIN_SCREENER_LIMIT,
                    "maximum": MAX_SCREENER_LIMIT,
                    "description": "Maximum screener decision records to return (clamped to 1..=100, default 50)."
                }
            },
            "additionalProperties": false
        }
    })];

    if config.allow_triage {
        tools.extend([
            json!({
                "name": "plume_sync_account",
                "description": "Trigger an immediate IMAP/Gmail/Graph/JMAP sync for an account by account_id (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "account_id": {
                            "type": "string",
                            "description": "Target account ID to synchronize immediately."
                        }
                    },
                    "required": ["account_id"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_upsert_rule",
                "description": "Create or update a Smart Mail Rule validated against the MailRule schema (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "rule": {
                            "type": "object",
                            "description": "Full MailRule JSON object (id, name, enabled, match_mode, conditions, actions, etc.)."
                        }
                    },
                    "required": ["rule"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_delete_rule",
                "description": "Permanently delete a Smart Mail Rule by rule_id; requires explicit confirm: true (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "rule_id": {
                            "type": "string",
                            "description": "Target mail rule ID to delete."
                        },
                        "confirm": {
                            "type": "boolean",
                            "description": "Safety guard: must be set to true to confirm rule deletion."
                        }
                    },
                    "required": ["rule_id", "confirm"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_reset_screener",
                "description": "Reset a sender's screener decision back to pending review (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "sender_address": {
                            "type": "string",
                            "description": "Sender email address whose screener decision should be reset."
                        }
                    },
                    "required": ["sender_address"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_reset_sender_prefs",
                "description": "Delete persisted sender preferences (VIP/category/feed overrides) for sender_addr (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "sender_addr": {
                            "type": "string",
                            "description": "Sender email address whose persisted preferences should be deleted."
                        }
                    },
                    "required": ["sender_addr"],
                    "additionalProperties": false
                }
            }),
        ]);
    }

    if config.allow_send {
        tools.push(json!({
            "name": "plume_unsubscribe_sender",
            "description": "Execute RFC 8058 one-click unsubscribe (outbound HTTP POST) or return unsubscribe target for sender_addr; requires explicit confirm: true (requires --allow-send).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "sender_addr": {
                        "type": "string",
                        "description": "Sender email address to unsubscribe from."
                    },
                    "message_id": {
                        "type": "string",
                        "description": "Optional message ID providing List-Unsubscribe header context."
                    },
                    "archive_existing": {
                        "type": "boolean",
                        "description": "Also archive existing inbox messages from this sender (default false)."
                    },
                    "confirm": {
                        "type": "boolean",
                        "description": "Safety guard: must be set to true to confirm outbound unsubscribe."
                    }
                },
                "required": ["sender_addr", "confirm"],
                "additionalProperties": false
            }
        }));
    }

    tools
}

/// Dispatch an Ops Control tool call if owned by `ops_control`.
pub async fn call_ops_control_tool<B: RpcBackend>(
    name: &str,
    args: &Value,
    backend: &B,
) -> Option<Result<Value, String>> {
    match name {
        "plume_list_screener_decisions" => {
            Some(dispatch_list_screener_decisions(args, backend).await)
        }
        "plume_sync_account" => Some(dispatch_sync_account(args, backend).await),
        "plume_upsert_rule" => Some(dispatch_upsert_rule(args, backend).await),
        "plume_delete_rule" => Some(dispatch_delete_rule(args, backend).await),
        "plume_reset_screener" => Some(dispatch_reset_screener(args, backend).await),
        "plume_reset_sender_prefs" => Some(dispatch_reset_sender_prefs(args, backend).await),
        "plume_unsubscribe_sender" => Some(dispatch_unsubscribe_sender(args, backend).await),
        _ => None,
    }
}

/// Read-only MCP resources exposed by Ops Control.
pub fn ops_control_resources() -> Vec<Value> {
    vec![json!({
        "uri": "plume://screener/decisions",
        "name": "Screener Decisions",
        "description": "Up to 50 persisted sender screening decisions and summary counts.",
        "mimeType": "application/json"
    })]
}

/// Read an Ops Control MCP resource by URI.
pub async fn read_ops_control_resource<B: RpcBackend>(
    uri: &str,
    backend: &B,
) -> Option<Result<Value, (i32, String)>> {
    match uri {
        "plume://screener/decisions" => Some(read_screener_decisions_resource(backend).await),
        _ => None,
    }
}

async fn read_screener_decisions_resource<B: RpcBackend>(
    backend: &B,
) -> Result<Value, (i32, String)> {
    let req = rpc_request(
        "screener.list_decisions",
        ScreenerListParams {
            limit: DEFAULT_SCREENER_LIMIT as usize,
        },
    )
    .map_err(|e| (-32603, e))?;
    backend.call(&req).await.map_err(|e| (-32603, e))
}

async fn dispatch_list_screener_decisions<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let limit = clamp_u64_param(
        args,
        "limit",
        MIN_SCREENER_LIMIT,
        MAX_SCREENER_LIMIT,
        DEFAULT_SCREENER_LIMIT,
    )? as usize;

    let req = rpc_request("screener.list_decisions", ScreenerListParams { limit })?;
    backend.call(&req).await
}

async fn dispatch_sync_account<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let account_id = req_str(args, "account_id")?;
    let req = rpc_request(
        "accounts.sync_now",
        AccountIdParams {
            account_id: AccountId::new(account_id),
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_upsert_rule<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let rule_val = args.get("rule").filter(|v| v.is_object()).ok_or_else(|| {
        "missing or invalid required parameter 'rule': must be a JSON object".to_owned()
    })?;
    let mut rule: MailRule = serde_json::from_value(rule_val.clone())
        .map_err(|e| format!("invalid parameter 'rule': {e}"))?;
    normalize_rule(&mut rule);
    validate_rule(&rule)?;
    let req = rpc_request("rules.upsert", RuleUpsertParams { rule })?;
    backend.call(&req).await
}

async fn dispatch_delete_rule<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    require_confirm(args, "plume_delete_rule")?;
    let rule_id = req_str(args, "rule_id")?.to_owned();
    let req = rpc_request("rules.delete", RuleDeleteParams { rule_id })?;
    backend.call(&req).await
}

async fn dispatch_reset_screener<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let sender_address = req_str(args, "sender_address")?.to_owned();
    let req = rpc_request("screener.reset", ScreenerResetParams { sender_address })?;
    backend.call(&req).await
}

async fn dispatch_reset_sender_prefs<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let sender_addr = req_str(args, "sender_addr")?.to_owned();
    let req = rpc_request("sender_prefs.delete", SenderPrefAddrParams { sender_addr })?;
    backend.call(&req).await
}

async fn dispatch_unsubscribe_sender<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    require_confirm(args, "plume_unsubscribe_sender")?;
    let sender_addr = req_str(args, "sender_addr")?.to_owned();
    let message_id = opt_nonempty_str(args, "message_id")?.map(MessageId::new);
    let archive_existing = opt_bool_param(args, "archive_existing")?.unwrap_or(false);

    let req = rpc_request(
        "subscriptions.unsubscribe",
        SubscriptionUnsubscribeParams {
            sender_addr,
            message_id,
            archive_existing,
        },
    )?;
    backend.call(&req).await
}

fn require_confirm(args: &Value, tool_name: &str) -> Result<(), String> {
    match args.get("confirm").and_then(Value::as_bool) {
        Some(true) => Ok(()),
        _ => Err(format!(
            "confirmation required: '{tool_name}' requires confirm: true"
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
