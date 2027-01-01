use super::automation_ops::{
    automation_ops_resources, automation_ops_tool_tier, automation_ops_tools,
    call_automation_ops_tool, read_automation_ops_resource,
};
use super::governance::{
    call_governance_tool, governance_resources, governance_tool_tier, governance_tools,
    read_governance_resource,
};
use super::inbox_ops::{
    call_inbox_ops_tool, inbox_ops_resources, inbox_ops_tool_tier, inbox_ops_tools,
    read_inbox_ops_resource,
};
use super::outbox_receipts_ops::{
    call_outbox_receipts_tool, outbox_receipts_resources, outbox_receipts_tool_tier,
    outbox_receipts_tools, read_outbox_receipts_resource,
};
use super::security_ops::{
    call_security_ops_tool, read_security_ops_resource, security_ops_resources,
    security_ops_tool_tier, security_ops_tools,
};
use super::workflows::{
    call_workflow_tool, read_workflow_resource, workflow_resources, workflow_tool_tier,
    workflow_tools,
};
use plume_core::{
    AccountId, EmailAddress, FolderPath, MessageFlagsUpdate, MessageId, SendRequest, SmartFolder,
};
use plume_protocol::{
    FollowUpSetParams, MessageFlagsParams, MessageIdParams, MessageMoveParams, MessageReadParams,
    MessageSearchParams, MessagesListParams, RpcRequest, SnoozeSetParams,
};
use serde_json::{Value, json};
use std::future::Future;
use std::pin::Pin;

pub const DEFAULT_MAX_BODY_CHARS: usize = 8000;
pub const MIN_SEND_UNDO_SECS: u64 = 5;
pub const MAX_LIST_LIMIT: usize = 50;

#[derive(Debug, Clone)]
pub struct McpServerConfig {
    pub allow_triage: bool,
    pub allow_send: bool,
    pub max_body_chars: usize,
}

impl Default for McpServerConfig {
    fn default() -> Self {
        Self {
            allow_triage: false,
            allow_send: false,
            max_body_chars: DEFAULT_MAX_BODY_CHARS,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ToolTier {
    ReadOnly,
    Triage,
    Send,
}

pub trait RpcBackend {
    fn call<'a>(
        &'a self,
        req: &'a RpcRequest,
    ) -> Pin<Box<dyn Future<Output = Result<Value, String>> + 'a>>;
}

pub fn tool_tier(name: &str) -> Option<ToolTier> {
    match name {
        "plume_status"
        | "plume_list_accounts"
        | "plume_list_folders"
        | "plume_list_messages"
        | "plume_read_message"
        | "plume_search_messages"
        | "plume_list_otps" => Some(ToolTier::ReadOnly),
        "plume_flag_message"
        | "plume_move_message"
        | "plume_snooze_message"
        | "plume_followup_message" => Some(ToolTier::Triage),
        "plume_send_message" => Some(ToolTier::Send),
        _ => workflow_tool_tier(name)
            .or_else(|| inbox_ops_tool_tier(name))
            .or_else(|| security_ops_tool_tier(name))
            .or_else(|| outbox_receipts_tool_tier(name))
            .or_else(|| governance_tool_tier(name))
            .or_else(|| automation_ops_tool_tier(name)),
    }
}

pub fn list_tools(config: &McpServerConfig) -> Vec<Value> {
    let mut tools = vec![
        json!({
            "name": "plume_status",
            "description": "Show Plume daemon health status and smart folder unread counts.",
            "inputSchema": {
                "type": "object",
                "properties": {},
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_accounts",
            "description": "List configured email accounts (metadata only, zero credential exposure).",
            "inputSchema": {
                "type": "object",
                "properties": {},
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_folders",
            "description": "List folders for all accounts or a specific account.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "account": { "type": "string", "description": "Optional account ID to filter folders." }
                },
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_messages",
            "description": "List messages by smart folder view, account, folder, unread filter, and limit (1..=50).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "smart": {
                        "type": "string",
                        "description": "Smart view (e.g. unified_inbox, needs_reply, follow_up, snoozed, verification_codes, starred, drafts, sent)."
                    },
                    "account": { "type": "string", "description": "Optional account ID." },
                    "folder": { "type": "string", "description": "Optional folder path (e.g. INBOX)." },
                    "unread": { "type": "boolean", "description": "Only return unread messages." },
                    "limit": {
                        "type": "integer",
                        "minimum": 1,
                        "maximum": MAX_LIST_LIMIT,
                        "description": "Maximum messages to return (clamped to 1..=50, default 20)."
                    }
                },
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_read_message",
            "description": "Read a message by message_id with remote images blocked and safe body truncation.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "message_id": { "type": "string", "description": "Target message ID." },
                    "max_body_chars": {
                        "type": "integer",
                        "minimum": 1,
                        "description": "Optional body character cap (clamped to server max_body_chars)."
                    }
                },
                "required": ["message_id"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_search_messages",
            "description": "Search local messages using Plume FTS5 trigram index.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "query": { "type": "string", "description": "Search query string." },
                    "account": { "type": "string", "description": "Optional account ID filter." },
                    "limit": {
                        "type": "integer",
                        "minimum": 1,
                        "maximum": MAX_LIST_LIMIT,
                        "description": "Maximum results (clamped to 1..=50, default 20)."
                    }
                },
                "required": ["query"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_otps",
            "description": "List recently extracted one-time verification codes (OTPs).",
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
                "name": "plume_flag_message",
                "description": "Update read or starred flags on a message (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "message_id": { "type": "string" },
                        "read": { "type": "boolean" },
                        "starred": { "type": "boolean" }
                    },
                    "required": ["message_id"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_move_message",
                "description": "Move a message to another folder (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "message_id": { "type": "string" },
                        "to_folder": { "type": "string" }
                    },
                    "required": ["message_id", "to_folder"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_snooze_message",
                "description": "Snooze a message until a unix timestamp or cancel snooze (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "message_id": { "type": "string" },
                        "until_ts": { "type": "integer", "description": "Future Unix timestamp in seconds." },
                        "cancel": { "type": "boolean", "description": "Set true to cancel an active snooze." }
                    },
                    "required": ["message_id"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_followup_message",
                "description": "Set or dismiss a follow-up reminder on a message (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "message_id": { "type": "string" },
                        "remind_at_ts": { "type": "integer", "description": "Future Unix timestamp in seconds." },
                        "dismiss": { "type": "boolean", "description": "Set true to dismiss follow-up." }
                    },
                    "required": ["message_id"],
                    "additionalProperties": false
                }
            }),
        ]);
    }

    if config.allow_send {
        tools.push(json!({
            "name": "plume_send_message",
            "description": "Enqueue an email via Plume idempotent Outbox with mandatory undo safety window >= 5s (requires --allow-send).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "account": { "type": "string", "description": "Account ID to send from." },
                    "idempotency_key": { "type": "string", "description": "Non-empty unique idempotency key." },
                    "to": {
                        "type": "array",
                        "items": { "type": "string" },
                        "minItems": 1,
                        "description": "Non-empty list of recipient email addresses."
                    },
                    "cc": {
                        "type": "array",
                        "items": { "type": "string" },
                        "description": "Optional CC recipient email addresses."
                    },
                    "subject": { "type": "string" },
                    "body": { "type": "string" },
                    "undo_secs": {
                        "type": "integer",
                        "minimum": MIN_SEND_UNDO_SECS,
                        "description": "Undo safety window in seconds (minimum 5, default 5)."
                    },
                    "send_at_ts": {
                        "type": "integer",
                        "description": "Optional scheduled send Unix timestamp in seconds."
                    }
                },
                "required": ["account", "idempotency_key", "to", "subject", "body"],
                "additionalProperties": false
            }
        }));
    }

    tools.extend(workflow_tools(config));
    tools.extend(inbox_ops_tools(config));
    tools.extend(security_ops_tools(config));
    tools.extend(outbox_receipts_tools(config));
    tools.extend(governance_tools(config));
    tools.extend(automation_ops_tools(config));
    tools
}

pub fn list_resources() -> Vec<Value> {
    let mut resources = vec![
        json!({
            "uri": "plume://status",
            "name": "Plume Status",
            "description": "Daemon health and smart folder unread counts.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://inbox/recent",
            "name": "Recent Unified Inbox",
            "description": "Up to 20 most recent messages in the unified inbox.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://otps/recent",
            "name": "Recent Verification Codes",
            "description": "Recently extracted one-time verification codes (OTPs).",
            "mimeType": "application/json"
        }),
    ];
    resources.extend(workflow_resources());
    resources.extend(inbox_ops_resources());
    resources.extend(security_ops_resources());
    resources.extend(outbox_receipts_resources());
    resources.extend(governance_resources());
    resources.extend(automation_ops_resources());
    resources
}

fn tool_ok(val: &Value) -> Value {
    let text = serde_json::to_string_pretty(val).unwrap_or_else(|_| "{}".to_owned());
    json!({
        "content": [{ "type": "text", "text": text }],
        "isError": false
    })
}

fn tool_err(msg: impl Into<String>) -> Value {
    json!({
        "content": [{ "type": "text", "text": msg.into() }],
        "isError": true
    })
}

pub(super) fn req_str<'a>(args: &'a Value, key: &str) -> Result<&'a str, String> {
    args.get(key)
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .ok_or_else(|| format!("missing or empty required parameter '{key}'"))
}

pub(super) fn opt_str<'a>(args: &'a Value, key: &str) -> Option<&'a str> {
    args.get(key)
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
}

pub(super) fn clamp_limit(args: &Value, default_limit: usize) -> usize {
    args.get("limit")
        .and_then(Value::as_u64)
        .map(|n| (n as usize).clamp(1, MAX_LIST_LIMIT))
        .unwrap_or(default_limit)
}

pub(super) fn truncate_str_chars(s: &str, max_chars: usize) -> Option<String> {
    let mut chars = s.chars();
    let prefix: String = chars.by_ref().take(max_chars).collect();
    if chars.next().is_some() {
        Some(format!("{prefix}\n... [truncated]"))
    } else {
        None
    }
}

pub fn truncate_message_body(val: &mut Value, max_chars: usize) {
    let cap = max_chars.max(1);
    if let Some(obj) = val.as_object_mut() {
        let mut truncated = false;
        for field in [
            "text_body",
            "html_body",
            "sanitized_html",
            "body_text",
            "body_html",
        ] {
            if let Some(s) = obj.get(field).and_then(Value::as_str)
                && let Some(cut) = truncate_str_chars(s, cap)
            {
                obj.insert(field.to_owned(), Value::String(cut));
                truncated = true;
            }
        }
        if truncated {
            obj.insert("body_truncated".to_owned(), Value::Bool(true));
        }
        if let Some(nested) = obj.get_mut("message") {
            truncate_message_body(nested, cap);
        }
    }
}

pub(super) fn rpc_request<T: serde::Serialize>(
    method: &str,
    params: T,
) -> Result<RpcRequest, String> {
    let val = serde_json::to_value(params)
        .map_err(|e| format!("failed to serialize {method} params: {e}"))?;
    Ok(RpcRequest::new(method, val))
}

pub async fn call_tool<B: RpcBackend>(
    name: &str,
    args: &Value,
    config: &McpServerConfig,
    backend: &B,
) -> Value {
    let Some(tier) = tool_tier(name) else {
        return tool_err(format!("unknown tool '{name}'"));
    };

    match tier {
        ToolTier::ReadOnly => {}
        ToolTier::Triage if !config.allow_triage => {
            return tool_err(format!(
                "permission denied: tool '{name}' requires starting the server with --allow-triage"
            ));
        }
        ToolTier::Send if !config.allow_send => {
            return tool_err(format!(
                "permission denied: tool '{name}' requires starting the server with --allow-send"
            ));
        }
        _ => {}
    }

    match dispatch_tool(name, args, config, backend).await {
        Ok(val) => tool_ok(&val),
        Err(msg) => tool_err(msg),
    }
}

async fn dispatch_tool<B: RpcBackend>(
    name: &str,
    args: &Value,
    config: &McpServerConfig,
    backend: &B,
) -> Result<Value, String> {
    match name {
        "plume_status" => backend.call(&RpcRequest::new("status", json!({}))).await,
        "plume_list_accounts" => {
            backend
                .call(&RpcRequest::new("accounts.list", json!({})))
                .await
        }
        "plume_list_folders" => {
            let account = opt_str(args, "account");
            backend
                .call(&RpcRequest::new(
                    "folders.list",
                    json!({ "account_id": account }),
                ))
                .await
        }
        "plume_list_messages" => {
            let account = opt_str(args, "account");
            let folder = opt_str(args, "folder");
            let smart = opt_str(args, "smart");
            let smart_folder = match smart {
                Some(s) => Some(
                    serde_json::from_value::<SmartFolder>(Value::String(s.to_owned()))
                        .map_err(|_| format!("invalid smart folder '{s}'"))?,
                ),
                None if account.is_none() && folder.is_none() => Some(SmartFolder::UnifiedInbox),
                None => None,
            };
            let params = MessagesListParams {
                smart_folder,
                account_id: account.map(AccountId::new),
                folder: folder.map(FolderPath::new),
                unread_only: args.get("unread").and_then(Value::as_bool).unwrap_or(false),
                sender: None,
                category_filter: None,
                label_id: None,
                limit: clamp_limit(args, 20),
                offset: 0,
            };
            let req = rpc_request("messages.list", params)?;
            backend.call(&req).await
        }
        "plume_read_message" => {
            let message_id = req_str(args, "message_id")?;
            let max_chars = args
                .get("max_body_chars")
                .and_then(Value::as_u64)
                .map(|n| (n as usize).clamp(1, config.max_body_chars.max(1)))
                .unwrap_or_else(|| config.max_body_chars.max(1));
            let req = rpc_request(
                "messages.read",
                MessageReadParams {
                    message_id: MessageId::new(message_id),
                    allow_remote: false,
                },
            )?;
            let mut val = backend.call(&req).await?;
            truncate_message_body(&mut val, max_chars);
            Ok(val)
        }
        "plume_search_messages" => {
            let query = req_str(args, "query")?;
            let account = opt_str(args, "account");
            let req = rpc_request(
                "messages.search",
                MessageSearchParams {
                    query: query.to_owned(),
                    account_id: account.map(AccountId::new),
                    folder: None,
                    remote: false,
                    limit: clamp_limit(args, 20),
                },
            )?;
            backend.call(&req).await
        }
        "plume_list_otps" => backend.call(&RpcRequest::new("otp.list", json!({}))).await,
        "plume_flag_message" => {
            let message_id = req_str(args, "message_id")?;
            let read = args.get("read").and_then(Value::as_bool);
            let starred = args.get("starred").and_then(Value::as_bool);
            if read.is_none() && starred.is_none() {
                return Err("provide at least one of 'read' or 'starred'".to_owned());
            }
            let req = rpc_request(
                "messages.set_flags",
                MessageFlagsParams {
                    message_id: MessageId::new(message_id),
                    flags: MessageFlagsUpdate {
                        read,
                        starred,
                        needs_reply: None,
                        pinned: None,
                    },
                },
            )?;
            backend.call(&req).await
        }
        "plume_move_message" => {
            let message_id = req_str(args, "message_id")?;
            let to_folder = req_str(args, "to_folder")?;
            let req = rpc_request(
                "messages.move",
                MessageMoveParams {
                    message_id: MessageId::new(message_id),
                    to_folder: FolderPath::new(to_folder),
                },
            )?;
            backend.call(&req).await
        }
        "plume_snooze_message" => {
            let message_id = req_str(args, "message_id")?;
            let cancel = args.get("cancel").and_then(Value::as_bool).unwrap_or(false);
            let req = if cancel {
                rpc_request(
                    "snooze.cancel",
                    MessageIdParams {
                        message_id: MessageId::new(message_id),
                    },
                )?
            } else {
                let until_ts = args
                    .get("until_ts")
                    .and_then(Value::as_i64)
                    .ok_or_else(|| "provide 'until_ts' or set 'cancel': true".to_owned())?;
                rpc_request(
                    "snooze.set",
                    SnoozeSetParams {
                        message_id: MessageId::new(message_id),
                        until_ts,
                    },
                )?
            };
            backend.call(&req).await
        }
        "plume_followup_message" => {
            let message_id = req_str(args, "message_id")?;
            let dismiss = args
                .get("dismiss")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let req = if dismiss {
                rpc_request(
                    "followup.dismiss",
                    MessageIdParams {
                        message_id: MessageId::new(message_id),
                    },
                )?
            } else {
                let remind_at_ts = args
                    .get("remind_at_ts")
                    .and_then(Value::as_i64)
                    .ok_or_else(|| "provide 'remind_at_ts' or set 'dismiss': true".to_owned())?;
                rpc_request(
                    "followup.set",
                    FollowUpSetParams {
                        message_id: MessageId::new(message_id),
                        remind_at_ts,
                    },
                )?
            };
            backend.call(&req).await
        }
        "plume_send_message" => dispatch_send_message(args, backend).await,
        _ => match call_workflow_tool(name, args, config, backend).await {
            Some(res) => res,
            None => match call_inbox_ops_tool(name, args, backend).await {
                Some(res) => res,
                None => match call_security_ops_tool(name, args, config, backend).await {
                    Some(res) => res,
                    None => match call_outbox_receipts_tool(name, args, backend).await {
                        Some(res) => res,
                        None => match call_governance_tool(name, args, backend).await {
                            Some(res) => res,
                            None => match call_automation_ops_tool(name, args, backend).await {
                                Some(res) => res,
                                None => Err(format!("unknown tool '{name}'")),
                            },
                        },
                    },
                },
            },
        },
    }
}

async fn dispatch_send_message<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let account = req_str(args, "account")?;
    let idempotency_key = req_str(args, "idempotency_key")?;
    let subject = args
        .get("subject")
        .and_then(Value::as_str)
        .ok_or_else(|| "missing required parameter 'subject'".to_owned())?;
    let body = args
        .get("body")
        .and_then(Value::as_str)
        .ok_or_else(|| "missing required parameter 'body'".to_owned())?;

    let to_list: Vec<EmailAddress> = args
        .get("to")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(|addr| EmailAddress::new(None, addr))
                .collect()
        })
        .unwrap_or_default();
    if to_list.is_empty() {
        return Err("parameter 'to' must be a non-empty array of email addresses".to_owned());
    }

    let cc_list: Vec<EmailAddress> = args
        .get("cc")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(|addr| EmailAddress::new(None, addr))
                .collect()
        })
        .unwrap_or_default();

    let undo_secs = match args.get("undo_secs") {
        None | Some(Value::Null) => MIN_SEND_UNDO_SECS,
        Some(v) => {
            let n = v.as_u64().ok_or_else(|| {
                "parameter 'undo_secs' must be a positive integer >= 5".to_owned()
            })?;
            if n < MIN_SEND_UNDO_SECS {
                return Err(format!(
                    "safety violation: 'undo_secs' must be >= {MIN_SEND_UNDO_SECS} seconds so undo window cannot be bypassed"
                ));
            }
            n
        }
    };

    let send_at_ts = args.get("send_at_ts").and_then(Value::as_i64);

    let send_req = SendRequest {
        account_id: AccountId::new(account),
        idempotency_key: idempotency_key.to_owned(),
        to: to_list,
        cc: cc_list,
        bcc: vec![],
        subject: subject.to_owned(),
        text_body: body.to_owned(),
        html_body: None,
        in_reply_to: None,
        references: vec![],
        attachments: vec![],
        undo_window_secs: Some(undo_secs),
        send_at_ts,
        follow_up_after_secs: None,
        draft_uid: None,
        auto_submitted: None,
    };
    let req = rpc_request("send.enqueue", send_req)?;
    backend.call(&req).await
}

pub async fn read_resource<B: RpcBackend>(uri: &str, backend: &B) -> Result<Value, (i32, String)> {
    let val = match uri {
        "plume://status" => backend
            .call(&RpcRequest::new("status", json!({})))
            .await
            .map_err(|e| (-32603, e))?,
        "plume://inbox/recent" => {
            let req = rpc_request(
                "messages.list",
                MessagesListParams {
                    smart_folder: Some(SmartFolder::UnifiedInbox),
                    account_id: None,
                    folder: None,
                    unread_only: false,
                    sender: None,
                    category_filter: None,
                    label_id: None,
                    limit: 20,
                    offset: 0,
                },
            )
            .map_err(|e| (-32603, e))?;
            backend.call(&req).await.map_err(|e| (-32603, e))?
        }
        "plume://otps/recent" => backend
            .call(&RpcRequest::new("otp.list", json!({})))
            .await
            .map_err(|e| (-32603, e))?,
        _ => match read_workflow_resource(uri, backend).await {
            Some(res) => res?,
            None => match read_inbox_ops_resource(uri, backend).await {
                Some(res) => res?,
                None => match read_security_ops_resource(uri, backend).await {
                    Some(res) => res?,
                    None => match read_outbox_receipts_resource(uri, backend).await {
                        Some(res) => res?,
                        None => match read_governance_resource(uri, backend).await {
                            Some(res) => res?,
                            None => match read_automation_ops_resource(uri, backend).await {
                                Some(res) => res?,
                                None => {
                                    return Err((-32602, format!("unknown resource URI '{uri}'")));
                                }
                            },
                        },
                    },
                },
            },
        },
    };

    let text = serde_json::to_string_pretty(&val).unwrap_or_else(|_| "{}".to_owned());
    Ok(json!({
        "contents": [{
            "uri": uri,
            "mimeType": "application/json",
            "text": text
        }]
    }))
}
