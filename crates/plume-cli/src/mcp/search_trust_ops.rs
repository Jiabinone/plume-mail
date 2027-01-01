use super::sync_label_ops::{
    call_sync_label_ops_tool, read_sync_label_ops_resource, sync_label_ops_resources,
    sync_label_ops_tool_tier, sync_label_ops_tools,
};
use super::tools::{McpServerConfig, RpcBackend, ToolTier, req_str, rpc_request};
use plume_core::SenderPreference;
use plume_protocol::{
    RpcRequest, SearchIndexAction, SearchIndexHealthParams, SearchMaintainIndexParams,
    SenderPrefAddrParams, TrustSenderParams,
};
use serde_json::{Value, json};

/// Permission tier lookup for Search Index Health, Trusted Senders, and Sender Preferences MCP tools.
pub fn search_trust_ops_tool_tier(name: &str) -> Option<ToolTier> {
    match name {
        "plume_search_index_health"
        | "plume_list_trusted_senders"
        | "plume_list_sender_prefs"
        | "plume_get_sender_pref" => Some(ToolTier::ReadOnly),
        "plume_maintain_search_index"
        | "plume_trust_sender"
        | "plume_untrust_sender"
        | "plume_upsert_sender_pref" => Some(ToolTier::Triage),
        _ => sync_label_ops_tool_tier(name),
    }
}

/// Return MCP `tools/list` descriptors for Search Health & Trust Ops tools visible under `config`.
pub fn search_trust_ops_tools(config: &McpServerConfig) -> Vec<Value> {
    let mut tools = vec![
        json!({
            "name": "plume_search_index_health",
            "description": "Inspect FTS5 search index health, per-account coverage, and shadow-table footprint (read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "run_integrity_check": {
                        "type": "boolean",
                        "description": "When true, runs SQLite FTS5 integrity-check (heavier); defaults to false."
                    }
                },
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_trusted_senders",
            "description": "List sender email addresses trusted for automatic remote image loading (read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {},
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_sender_prefs",
            "description": "List all persisted per-sender preferences (VIP, translation, display mode, default category) (read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {},
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_get_sender_pref",
            "description": "Get persisted preferences for a specific sender email address (read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "sender_addr": {
                        "type": "string",
                        "description": "Target sender email address."
                    }
                },
                "required": ["sender_addr"],
                "additionalProperties": false
            }
        }),
    ];

    if config.allow_triage {
        tools.extend([
            json!({
                "name": "plume_maintain_search_index",
                "description": "Run FTS5 search index maintenance: 'integrity_check', 'optimize', or 'rebuild' (rebuild requires confirm: true; requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "action": {
                            "type": "string",
                            "enum": ["integrity_check", "rebuild", "optimize"],
                            "description": "Maintenance action to run on the FTS5 index."
                        },
                        "confirm": {
                            "type": "boolean",
                            "description": "Safety guard: must be set to true when action is 'rebuild'."
                        }
                    },
                    "required": ["action"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_trust_sender",
                "description": "Add a sender email address to the remote-image trusted allowlist (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "sender_address": {
                            "type": "string",
                            "description": "Sender email address to trust for remote images."
                        }
                    },
                    "required": ["sender_address"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_untrust_sender",
                "description": "Remove a sender email address from the remote-image trusted allowlist (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "sender_address": {
                            "type": "string",
                            "description": "Sender email address to untrust."
                        }
                    },
                    "required": ["sender_address"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_upsert_sender_pref",
                "description": "Create or partially update persisted preferences for a sender; omitted optional fields preserve existing values (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "preference": {
                            "type": "object",
                            "description": "Partial or full SenderPreference JSON object with required non-empty 'sender_addr'.",
                            "properties": {
                                "sender_addr": { "type": "string" },
                                "auto_translate": { "type": "boolean" },
                                "display_mode": { "type": "string" },
                                "engine": { "type": "string" },
                                "force_light_paper": { "type": "boolean" },
                                "default_category": { "type": "string" },
                                "is_vip": { "type": "boolean" },
                                "unsubscribed_at_ts": { "type": "integer" }
                            },
                            "required": ["sender_addr"]
                        }
                    },
                    "required": ["preference"],
                    "additionalProperties": false
                }
            }),
        ]);
    }

    tools.extend(sync_label_ops_tools(config));
    tools
}

/// Dispatch a Search Health & Trust Ops tool call if owned by `search_trust_ops`.
pub async fn call_search_trust_ops_tool<B: RpcBackend>(
    name: &str,
    args: &Value,
    backend: &B,
) -> Option<Result<Value, String>> {
    match name {
        "plume_search_index_health" => Some(dispatch_search_index_health(args, backend).await),
        "plume_list_trusted_senders" => Some(
            backend
                .call(&RpcRequest::new("privacy.list_trusted", json!({})))
                .await,
        ),
        "plume_list_sender_prefs" => Some(
            backend
                .call(&RpcRequest::new("sender_prefs.list", json!({})))
                .await,
        ),
        "plume_get_sender_pref" => Some(dispatch_get_sender_pref(args, backend).await),
        "plume_maintain_search_index" => Some(dispatch_maintain_search_index(args, backend).await),
        "plume_trust_sender" => {
            Some(dispatch_trust_sender("privacy.trust_sender", args, backend).await)
        }
        "plume_untrust_sender" => {
            Some(dispatch_trust_sender("privacy.untrust_sender", args, backend).await)
        }
        "plume_upsert_sender_pref" => Some(dispatch_upsert_sender_pref(args, backend).await),
        _ => call_sync_label_ops_tool(name, args, backend).await,
    }
}

/// Read-only MCP resources exposed by Search Health & Trust Ops.
pub fn search_trust_ops_resources() -> Vec<Value> {
    let mut resources = vec![
        json!({
            "uri": "plume://search/index-health",
            "name": "Search Index Health",
            "description": "Diagnostic snapshot of the local SQLite FTS5 search index (without running heavy integrity-check).",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://privacy/trusted-senders",
            "name": "Trusted Senders",
            "description": "Sender email addresses trusted for automatic remote image loading.",
            "mimeType": "application/json"
        }),
    ];
    resources.extend(sync_label_ops_resources());
    resources
}

/// Read a Search Health & Trust Ops MCP resource by URI.
pub async fn read_search_trust_ops_resource<B: RpcBackend>(
    uri: &str,
    backend: &B,
) -> Option<Result<Value, (i32, String)>> {
    match uri {
        "plume://search/index-health" => Some(read_search_index_health_resource(backend).await),
        "plume://privacy/trusted-senders" => Some(
            backend
                .call(&RpcRequest::new("privacy.list_trusted", json!({})))
                .await
                .map_err(|e| (-32603, e)),
        ),
        _ => read_sync_label_ops_resource(uri, backend).await,
    }
}

async fn read_search_index_health_resource<B: RpcBackend>(
    backend: &B,
) -> Result<Value, (i32, String)> {
    let req = rpc_request(
        "search.index_health",
        SearchIndexHealthParams {
            run_integrity_check: Some(false),
        },
    )
    .map_err(|e| (-32603, e))?;
    backend.call(&req).await.map_err(|e| (-32603, e))
}

async fn dispatch_search_index_health<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let run_integrity_check = match args.get("run_integrity_check") {
        None | Some(Value::Null) => false,
        Some(v) => v.as_bool().ok_or_else(|| {
            "invalid parameter 'run_integrity_check': must be a boolean".to_owned()
        })?,
    };
    let req = rpc_request(
        "search.index_health",
        SearchIndexHealthParams {
            run_integrity_check: Some(run_integrity_check),
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_maintain_search_index<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let action_str = req_str(args, "action")?;
    let action = match action_str {
        "integrity_check" => SearchIndexAction::IntegrityCheck,
        "rebuild" => SearchIndexAction::Rebuild,
        "optimize" => SearchIndexAction::Optimize,
        other => {
            return Err(format!(
                "invalid parameter 'action': expected 'integrity_check', 'rebuild', or 'optimize', got '{other}'"
            ));
        }
    };
    if action == SearchIndexAction::Rebuild {
        if args.get("confirm").and_then(Value::as_bool) != Some(true) {
            return Err(
                "confirmation required: 'plume_maintain_search_index' with action 'rebuild' requires confirm: true"
                    .to_owned(),
            );
        }
    } else if let Some(v) = args.get("confirm").filter(|v| !v.is_null())
        && v.as_bool().is_none()
    {
        return Err("invalid parameter 'confirm': must be a boolean".to_owned());
    }
    let req = rpc_request(
        "search.maintain_index",
        SearchMaintainIndexParams { action },
    )?;
    backend.call(&req).await
}

async fn dispatch_trust_sender<B: RpcBackend>(
    method: &str,
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let sender_address = req_str(args, "sender_address")?.to_owned();
    let req = rpc_request(method, TrustSenderParams { sender_address })?;
    backend.call(&req).await
}

async fn dispatch_get_sender_pref<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let sender_addr = req_str(args, "sender_addr")?.to_owned();
    let req = rpc_request("sender_prefs.get", SenderPrefAddrParams { sender_addr })?;
    backend.call(&req).await
}

async fn dispatch_upsert_sender_pref<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let pref_obj = args
        .get("preference")
        .and_then(Value::as_object)
        .ok_or_else(|| {
            "missing or invalid required parameter 'preference': must be a JSON object".to_owned()
        })?;
    let sender_addr = pref_obj
        .get("sender_addr")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .ok_or_else(|| "missing or empty required parameter 'preference.sender_addr'".to_owned())?;

    let mut normalized = pref_obj.clone();
    normalized.insert(
        "sender_addr".to_owned(),
        Value::String(sender_addr.to_owned()),
    );
    let candidate = Value::Object(normalized);
    serde_json::from_value::<SenderPreference>(candidate.clone())
        .map_err(|e| format!("invalid parameter 'preference': {e}"))?;

    // Forward the partial JSON object verbatim so rpc/organization.rs preserves omitted keys.
    let req = RpcRequest::new("sender_prefs.upsert", json!({ "preference": candidate }));
    backend.call(&req).await
}
