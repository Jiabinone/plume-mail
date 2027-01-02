use super::ai_ops_bridge::{
    ai_ops_bridge_resources, ai_ops_bridge_tool_tier, ai_ops_bridge_tools,
    call_ai_ops_bridge_tool, read_ai_ops_bridge_resource,
};
use super::ai_translate_ops::{
    ai_translate_ops_resources, ai_translate_ops_tool_tier, ai_translate_ops_tools,
    call_ai_translate_ops_tool, read_ai_translate_ops_resource,
};
use super::tools::{
    MAX_LIST_LIMIT, McpServerConfig, RpcBackend, ToolTier, clamp_limit, opt_str, req_str,
    rpc_request,
};
use plume_core::{AccountId, DEFAULT_INSIGHTS_WINDOW_DAYS, ScreenerDecision};
use plume_protocol::{
    InboxInsightsParams, RpcRequest, ScreenerDecideParams, ScreenerListParams,
    SubscriptionArchiveSenderParams,
};
use serde_json::{Map, Value, json};

const MIN_ASK_WINDOW_HOURS: u64 = 1;
const MAX_ASK_WINDOW_HOURS: u64 = 8760;
const MIN_INSIGHTS_DAYS: u64 = 7;
const MAX_INSIGHTS_DAYS: u64 = 90;

/// Permission tier lookup for Inbox Operations MCP tools.
pub fn inbox_ops_tool_tier(name: &str) -> Option<ToolTier> {
    match name {
        "plume_ask_inbox"
        | "plume_list_screener_pending"
        | "plume_list_subscriptions"
        | "plume_sync_health"
        | "plume_inbox_insights" => Some(ToolTier::ReadOnly),
        "plume_decide_screener" | "plume_archive_subscription" => Some(ToolTier::Triage),
        _ => ai_translate_ops_tool_tier(name).or_else(|| ai_ops_bridge_tool_tier(name)),
    }
}

/// Return MCP `tools/list` descriptors for Inbox Operations tools visible under `config`.
pub fn inbox_ops_tools(config: &McpServerConfig) -> Vec<Value> {
    let mut tools = vec![
        json!({
            "name": "plume_ask_inbox",
            "description": "Ask a natural-language question over the local mailbox using FTS5 RAG and get a grounded answer with citations.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "question": {
                        "type": "string",
                        "description": "Non-empty natural-language question to answer from local email context."
                    },
                    "account_id": {
                        "type": "string",
                        "description": "Optional account ID to restrict RAG retrieval."
                    },
                    "window_hours": {
                        "type": "integer",
                        "minimum": MIN_ASK_WINDOW_HOURS,
                        "maximum": MAX_ASK_WINDOW_HOURS,
                        "description": "Optional lookback window in hours (clamped to 1..=8760)."
                    },
                    "output_language": {
                        "type": "string",
                        "description": "Optional BCP-47 output language hint (e.g. \"en\", \"zh-Hans\")."
                    },
                    "sender": {
                        "type": "string",
                        "description": "Optional sender name or email address filter (case-insensitive substring)."
                    },
                    "vip_only": {
                        "type": "boolean",
                        "description": "When true, restrict RAG retrieval to VIP senders."
                    },
                    "has_attachment": {
                        "type": "boolean",
                        "description": "When true, restrict RAG retrieval to messages with attachments."
                    }
                },
                "required": ["question"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_screener_pending",
            "description": "List pending first-time senders awaiting screening decisions (limit 1..=50).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "limit": {
                        "type": "integer",
                        "minimum": 1,
                        "maximum": MAX_LIST_LIMIT,
                        "description": "Maximum pending senders to return (clamped to 1..=50, default 50)."
                    }
                },
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_subscriptions",
            "description": "List aggregated newsletter and promotional senders with volume and read stats (limit 1..=50).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "limit": {
                        "type": "integer",
                        "minimum": 1,
                        "maximum": MAX_LIST_LIMIT,
                        "description": "Maximum subscription senders to return (clamped to 1..=50, default 50)."
                    }
                },
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_sync_health",
            "description": "Inspect per-account sync status and pending offline mutation queue.",
            "inputSchema": {
                "type": "object",
                "properties": {},
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_inbox_insights",
            "description": "Retrieve local SQLite inbox activity, triage, and top sender analytics (days clamped 7..=90).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "days": {
                        "type": "integer",
                        "minimum": MIN_INSIGHTS_DAYS,
                        "maximum": MAX_INSIGHTS_DAYS,
                        "description": "Lookback window in days (clamped to 7..=90, default 30)."
                    },
                    "account_id": {
                        "type": "string",
                        "description": "Optional account ID filter."
                    }
                },
                "additionalProperties": false
            }
        }),
    ];

    if config.allow_triage {
        tools.extend([
            json!({
                "name": "plume_decide_screener",
                "description": "Approve (inbox), route to feed (feed), or block (block) a pending first-time sender (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "sender_addr": {
                            "type": "string",
                            "description": "Email address of the first-time sender."
                        },
                        "decision": {
                            "type": "string",
                            "enum": ["inbox", "feed", "block"],
                            "description": "Screening decision: inbox, feed, or block."
                        },
                        "display_name": {
                            "type": "string",
                            "description": "Optional sender display name."
                        }
                    },
                    "required": ["sender_addr", "decision"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_archive_subscription",
                "description": "Archive all existing inbox messages from a subscription sender (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "sender_addr": {
                            "type": "string",
                            "description": "Email address of the subscription sender to archive."
                        }
                    },
                    "required": ["sender_addr"],
                    "additionalProperties": false
                }
            }),
        ]);
    }

    tools.extend(ai_translate_ops_tools(config));
    tools.extend(ai_ops_bridge_tools(config));
    tools
}

/// Dispatch an Inbox Operations tool call if `name` is owned by `inbox_ops`.
pub async fn call_inbox_ops_tool<B: RpcBackend>(
    name: &str,
    args: &Value,
    backend: &B,
) -> Option<Result<Value, String>> {
    match name {
        "plume_ask_inbox" => Some(dispatch_ask_inbox(args, backend).await),
        "plume_list_screener_pending" => Some(dispatch_list_screener_pending(args, backend).await),
        "plume_list_subscriptions" => Some(dispatch_list_subscriptions(args, backend).await),
        "plume_sync_health" => Some(fetch_combined_sync_health(backend).await),
        "plume_inbox_insights" => Some(dispatch_inbox_insights(args, backend).await),
        "plume_decide_screener" => Some(dispatch_decide_screener(args, backend).await),
        "plume_archive_subscription" => Some(dispatch_archive_subscription(args, backend).await),
        _ => match call_ai_translate_ops_tool(name, args, backend).await {
            Some(res) => Some(res),
            None => call_ai_ops_bridge_tool(name, args, backend).await,
        },
    }
}

/// Additional read-only MCP resources exposed by Inbox Operations.
pub fn inbox_ops_resources() -> Vec<Value> {
    let mut resources = vec![
        json!({
            "uri": "plume://screener/pending",
            "name": "Pending Screener Senders",
            "description": "First-time senders awaiting screening approval.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://subscriptions",
            "name": "Inbox Subscriptions",
            "description": "Aggregated newsletter and promotional senders with read stats.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://sync/health",
            "name": "Sync Health & Offline Queue",
            "description": "Per-account sync telemetry and pending offline mutation queue.",
            "mimeType": "application/json"
        }),
    ];
    resources.extend(ai_translate_ops_resources());
    resources.extend(ai_ops_bridge_resources());
    resources
}

/// Read an Inbox Operations MCP resource by URI.
pub async fn read_inbox_ops_resource<B: RpcBackend>(
    uri: &str,
    backend: &B,
) -> Option<Result<Value, (i32, String)>> {
    match uri {
        "plume://screener/pending" => {
            let res = match rpc_request(
                "screener.list_pending",
                ScreenerListParams {
                    limit: MAX_LIST_LIMIT,
                },
            ) {
                Ok(req) => backend.call(&req).await.map_err(|e| (-32603, e)),
                Err(e) => Err((-32603, e)),
            };
            Some(res)
        }
        "plume://subscriptions" => Some(
            backend
                .call(&RpcRequest::new("subscriptions.list", json!({})))
                .await
                .map_err(|e| (-32603, e)),
        ),
        "plume://sync/health" => Some(
            fetch_combined_sync_health(backend)
                .await
                .map_err(|e| (-32603, e)),
        ),
        _ => match read_ai_translate_ops_resource(uri, backend).await {
            Some(res) => Some(res),
            None => read_ai_ops_bridge_resource(uri, backend).await,
        },
    }
}

async fn fetch_combined_sync_health<B: RpcBackend>(backend: &B) -> Result<Value, String> {
    let sync_health = backend
        .call(&RpcRequest::new("sync.health", json!({})))
        .await?;
    let offline_queue = backend
        .call(&RpcRequest::new("offline_queue.list", json!({})))
        .await?;
    Ok(json!({
        "sync_health": sync_health,
        "offline_queue": offline_queue,
    }))
}

fn opt_bool(args: &Value, key: &str) -> Result<Option<bool>, String> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(None),
        Some(v) => v
            .as_bool()
            .map(Some)
            .ok_or_else(|| format!("invalid params: parameter '{key}' must be a boolean")),
    }
}

async fn dispatch_ask_inbox<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let question = req_str(args, "question").map_err(|e| format!("invalid params: {e}"))?;
    let account_id = opt_str(args, "account_id")
        .or_else(|| opt_str(args, "account"))
        .map(str::to_owned);
    let locale = opt_str(args, "output_language")
        .or_else(|| opt_str(args, "locale"))
        .map(str::to_owned);
    let window_hours = match args.get("window_hours") {
        None | Some(Value::Null) => None,
        Some(v) => {
            let hours = v.as_u64().ok_or_else(|| {
                "invalid params: parameter 'window_hours' must be a non-negative integer".to_owned()
            })?;
            Some(hours.clamp(MIN_ASK_WINDOW_HOURS, MAX_ASK_WINDOW_HOURS) as u32)
        }
    };
    let sender = opt_str(args, "sender").map(str::to_owned);
    let vip_only = opt_bool(args, "vip_only")?;
    let has_attachment = opt_bool(args, "has_attachment")?;

    let mut payload = Map::new();
    payload.insert("question".to_owned(), Value::String(question.to_owned()));
    if let Some(acct) = account_id {
        payload.insert("account_id".to_owned(), Value::String(acct));
    }
    if let Some(lang) = locale {
        payload.insert("locale".to_owned(), Value::String(lang));
    }
    if let Some(hours) = window_hours {
        payload.insert("window_hours".to_owned(), json!(hours));
    }
    if let Some(s) = sender {
        payload.insert("sender".to_owned(), Value::String(s));
    }
    if let Some(vip) = vip_only {
        payload.insert("vip_only".to_owned(), Value::Bool(vip));
    }
    if let Some(att) = has_attachment {
        payload.insert("has_attachment".to_owned(), Value::Bool(att));
    }

    backend
        .call(&RpcRequest::new("ai.ask_inbox", Value::Object(payload)))
        .await
}

async fn dispatch_list_screener_pending<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let limit = clamp_limit(args, MAX_LIST_LIMIT);
    let req = rpc_request("screener.list_pending", ScreenerListParams { limit })?;
    backend.call(&req).await
}

async fn dispatch_list_subscriptions<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let limit = clamp_limit(args, MAX_LIST_LIMIT);
    let mut val = backend
        .call(&RpcRequest::new("subscriptions.list", json!({})))
        .await?;
    match &mut val {
        Value::Array(items) => items.truncate(limit),
        Value::Object(obj) => {
            for key in ["subscriptions", "items"] {
                if let Some(Value::Array(items)) = obj.get_mut(key) {
                    items.truncate(limit);
                    break;
                }
            }
        }
        _ => {}
    }
    Ok(val)
}

async fn dispatch_inbox_insights<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let days = match args.get("days") {
        None | Some(Value::Null) => DEFAULT_INSIGHTS_WINDOW_DAYS,
        Some(v) => {
            let n = v.as_u64().ok_or_else(|| {
                "invalid params: parameter 'days' must be a non-negative integer".to_owned()
            })?;
            n.clamp(MIN_INSIGHTS_DAYS, MAX_INSIGHTS_DAYS) as u32
        }
    };
    let account_id = opt_str(args, "account_id")
        .or_else(|| opt_str(args, "account"))
        .map(AccountId::new);

    let req = rpc_request(
        "inbox.insights",
        InboxInsightsParams {
            window_days: Some(days),
            account_id,
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_decide_screener<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let sender_addr = opt_str(args, "sender_addr")
        .or_else(|| opt_str(args, "sender_address"))
        .ok_or_else(|| {
            "invalid params: missing or empty required parameter 'sender_addr'".to_owned()
        })?;
    let decision_raw = req_str(args, "decision").map_err(|e| format!("invalid params: {e}"))?;
    let decision = match decision_raw.trim().to_ascii_lowercase().as_str() {
        "inbox" => ScreenerDecision::ApprovedPrimary,
        "feed" => ScreenerDecision::ApprovedFeed,
        "block" => ScreenerDecision::ScreenedOut,
        other => {
            return Err(format!(
                "invalid params: unsupported decision '{other}'; expected one of 'inbox', 'feed', or 'block'"
            ));
        }
    };
    let display_name = opt_str(args, "display_name").unwrap_or("").to_owned();

    let req = rpc_request(
        "screener.decide",
        ScreenerDecideParams {
            sender_address: sender_addr.to_owned(),
            display_name,
            decision,
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_archive_subscription<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let sender_addr = req_str(args, "sender_addr").map_err(|e| format!("invalid params: {e}"))?;
    let req = rpc_request(
        "subscriptions.archive_sender",
        SubscriptionArchiveSenderParams {
            sender_addr: sender_addr.to_owned(),
        },
    )?;
    backend.call(&req).await
}
