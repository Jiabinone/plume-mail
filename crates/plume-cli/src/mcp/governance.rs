use super::tools::{MAX_LIST_LIMIT, McpServerConfig, RpcBackend, ToolTier, req_str, rpc_request};
use plume_protocol::{
    OutboxListParams, RpcRequest, SenderProfileParams, SenderVipSetParams, ThreadMuteParams,
};
use serde_json::{Value, json};

/// Permission tier lookup for Governance MCP tools.
pub fn governance_tool_tier(name: &str) -> Option<ToolTier> {
    match name {
        "plume_sender_profile" | "plume_list_saved_searches" | "plume_storage_stats" => {
            Some(ToolTier::ReadOnly)
        }
        "plume_set_sender_vip" | "plume_mute_thread" => Some(ToolTier::Triage),
        _ => None,
    }
}

/// Return MCP `tools/list` descriptors for Governance tools visible under `config`.
pub fn governance_tools(config: &McpServerConfig) -> Vec<Value> {
    let mut tools = vec![
        json!({
            "name": "plume_sender_profile",
            "description": "Retrieve a sender's correspondence dossier: VIP/trust status, unread count, attachment count, and recent emails.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "sender_addr": {
                        "type": "string",
                        "description": "Sender email address to profile."
                    },
                    "recent_limit": {
                        "type": "integer",
                        "minimum": 1,
                        "maximum": MAX_LIST_LIMIT,
                        "description": "Optional maximum recent messages to include (clamped to 1..=50, daemon default 5)."
                    }
                },
                "required": ["sender_addr"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_saved_searches",
            "description": "List all saved smart views and their structured search queries.",
            "inputSchema": {
                "type": "object",
                "properties": {},
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_storage_stats",
            "description": "Inspect local SQLite database/WAL size, body/AI/attachment cache sizes, and per-account breakdown.",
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
                "name": "plume_set_sender_vip",
                "description": "Promote or demote a sender's VIP status (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "sender_addr": {
                            "type": "string",
                            "description": "Sender email address."
                        },
                        "is_vip": {
                            "type": "boolean",
                            "description": "True to mark sender as VIP, false to remove VIP status."
                        }
                    },
                    "required": ["sender_addr", "is_vip"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_mute_thread",
                "description": "Mute or unmute a conversation thread (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "thread_id": {
                            "type": "string",
                            "description": "Target thread ID."
                        },
                        "muted": {
                            "type": "boolean",
                            "description": "True to mute the thread, false to unmute."
                        }
                    },
                    "required": ["thread_id", "muted"],
                    "additionalProperties": false
                }
            }),
        ]);
    }

    tools
}

/// Dispatch a Governance tool call if `name` is owned by `governance`.
pub async fn call_governance_tool<B: RpcBackend>(
    name: &str,
    args: &Value,
    backend: &B,
) -> Option<Result<Value, String>> {
    match name {
        "plume_sender_profile" => Some(dispatch_sender_profile(args, backend).await),
        "plume_list_saved_searches" => Some(
            backend
                .call(&RpcRequest::new("saved_searches.list", json!({})))
                .await,
        ),
        "plume_storage_stats" => Some(
            backend
                .call(&RpcRequest::new("storage.stats", json!({})))
                .await,
        ),
        "plume_set_sender_vip" => Some(dispatch_set_sender_vip(args, backend).await),
        "plume_mute_thread" => Some(dispatch_mute_thread(args, backend).await),
        _ => None,
    }
}

/// Additional read-only MCP resources exposed by Governance.
pub fn governance_resources() -> Vec<Value> {
    vec![
        json!({
            "uri": "plume://outbox",
            "name": "Outbox Queue",
            "description": "Scheduled, undo-window, queued, and failed outbound messages.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://rules",
            "name": "Mail Rules",
            "description": "Configured smart mail automation rules.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://storage/stats",
            "name": "Storage Statistics",
            "description": "Local SQLite database, WAL, body, AI, and attachment cache sizes.",
            "mimeType": "application/json"
        }),
    ]
}

/// Read a Governance-owned MCP resource by URI.
pub async fn read_governance_resource<B: RpcBackend>(
    uri: &str,
    backend: &B,
) -> Option<Result<Value, (i32, String)>> {
    match uri {
        "plume://outbox" => {
            let res = match rpc_request(
                "outbox.list",
                OutboxListParams {
                    pending_only: false,
                },
            ) {
                Ok(req) => backend.call(&req).await.map_err(|e| (-32603, e)),
                Err(e) => Err((-32603, e)),
            };
            Some(res)
        }
        "plume://rules" => Some(
            backend
                .call(&RpcRequest::new("rules.list", json!({})))
                .await
                .map_err(|e| (-32603, e)),
        ),
        "plume://storage/stats" => Some(
            backend
                .call(&RpcRequest::new("storage.stats", json!({})))
                .await
                .map_err(|e| (-32603, e)),
        ),
        _ => None,
    }
}

fn req_bool(args: &Value, key: &str) -> Result<bool, String> {
    args.get(key)
        .and_then(Value::as_bool)
        .ok_or_else(|| format!("missing or invalid required boolean parameter '{key}'"))
}

fn parse_recent_limit(args: &Value) -> Result<Option<usize>, String> {
    match args.get("recent_limit") {
        None | Some(Value::Null) => Ok(None),
        Some(v) => v
            .as_u64()
            .filter(|&n| n > 0)
            .map(|n| Some((n as usize).clamp(1, MAX_LIST_LIMIT)))
            .ok_or_else(|| "parameter 'recent_limit' must be a positive integer".to_owned()),
    }
}

async fn dispatch_sender_profile<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let sender_addr = req_str(args, "sender_addr")?;
    let recent_limit = parse_recent_limit(args)?;
    let req = rpc_request(
        "senders.profile",
        SenderProfileParams {
            sender_addr: sender_addr.to_owned(),
            recent_limit,
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_set_sender_vip<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let sender_addr = req_str(args, "sender_addr")?;
    let is_vip = req_bool(args, "is_vip")?;
    let req = rpc_request(
        "senders.set_vip",
        SenderVipSetParams {
            sender_addr: sender_addr.to_owned(),
            is_vip,
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_mute_thread<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let thread_id = req_str(args, "thread_id")?;
    let muted = req_bool(args, "muted")?;
    let req = rpc_request(
        "threads.set_muted",
        ThreadMuteParams {
            thread_id: thread_id.to_owned(),
            muted,
        },
    )?;
    backend.call(&req).await
}
