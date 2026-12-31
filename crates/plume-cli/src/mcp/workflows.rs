use super::tools::{
    MAX_LIST_LIMIT, McpServerConfig, RpcBackend, ToolTier, clamp_limit, opt_str, req_str,
    rpc_request, truncate_message_body, truncate_str_chars,
};
use plume_core::{AccountId, DraftRequest, EmailAddress, MessageId, MessageUid};
use plume_protocol::{
    AiDailyBriefingParams, AttachmentsListParams, MessageIdParams, MessageSetLabelsParams,
    RpcRequest,
};
use serde_json::{Value, json};

const DEFAULT_THREAD_LIMIT: usize = 20;

/// Permission tier lookup for Agent workflow tools.
pub fn workflow_tool_tier(name: &str) -> Option<ToolTier> {
    match name {
        "plume_read_thread"
        | "plume_list_labels"
        | "plume_list_attachments"
        | "plume_daily_briefing" => Some(ToolTier::ReadOnly),
        "plume_apply_label" | "plume_save_draft" => Some(ToolTier::Triage),
        _ => None,
    }
}

/// Return MCP `tools/list` descriptors for workflow tools visible under `config`.
pub fn workflow_tools(config: &McpServerConfig) -> Vec<Value> {
    let mut tools = vec![
        json!({
            "name": "plume_read_thread",
            "description": "Read all messages in a conversation thread by any message_id in the thread, with bounded item count and safe text truncation.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "message_id": {
                        "type": "string",
                        "description": "Target message ID belonging to the conversation thread."
                    },
                    "limit": {
                        "type": "integer",
                        "minimum": 1,
                        "maximum": MAX_LIST_LIMIT,
                        "description": "Maximum thread messages to return (clamped to 1..=50, default 20)."
                    },
                    "max_body_chars": {
                        "type": "integer",
                        "minimum": 1,
                        "description": "Optional snippet/body character cap (clamped to server max_body_chars)."
                    }
                },
                "required": ["message_id"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_labels",
            "description": "List all configured Plume color labels.",
            "inputSchema": {
                "type": "object",
                "properties": {},
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_attachments",
            "description": "List indexed email attachments across accounts with optional category, account, and search filters (limit 1..=50).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "category": {
                        "type": "string",
                        "description": "Optional category filter: all, pdf_invoice, images, documents, archives, other."
                    },
                    "account_id": {
                        "type": "string",
                        "description": "Optional account ID filter."
                    },
                    "query": {
                        "type": "string",
                        "description": "Optional search query matching filename, sender, or subject."
                    },
                    "limit": {
                        "type": "integer",
                        "minimum": 1,
                        "maximum": MAX_LIST_LIMIT,
                        "description": "Maximum attachments to return (clamped to 1..=50, default 20)."
                    }
                },
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_daily_briefing",
            "description": "Retrieve the local AI daily inbox briefing (urgent replies, bills/deliveries, follow-ups, highlights).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "output_language": {
                        "type": "string",
                        "description": "Optional output language hint (e.g. \"en\", \"zh-Hans\")."
                    },
                    "locale": {
                        "type": "string",
                        "description": "Optional BCP-47 locale alias for output_language."
                    },
                    "window_hours": {
                        "type": "integer",
                        "minimum": 1,
                        "maximum": 720,
                        "description": "Optional lookback window in hours (default 48)."
                    },
                    "force_refresh": {
                        "type": "boolean",
                        "description": "Set true to bypass cached briefing and regenerate."
                    }
                },
                "additionalProperties": false
            }
        }),
    ];

    if config.allow_triage {
        tools.extend([
            json!({
                "name": "plume_apply_label",
                "description": "Replace the label set on a message using Plume label IDs (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "message_id": {
                            "type": "string",
                            "description": "Target message ID."
                        },
                        "label_ids": {
                            "type": "array",
                            "items": { "type": "string" },
                            "description": "List of label IDs to apply to the message (pass [] to clear)."
                        }
                    },
                    "required": ["message_id", "label_ids"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_save_draft",
                "description": "Save or update an email draft for human review without ever sending mail (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "account_id": {
                            "type": "string",
                            "description": "Account ID to save the draft under."
                        },
                        "to": {
                            "type": "array",
                            "items": { "type": "string" },
                            "description": "Recipient email addresses."
                        },
                        "cc": {
                            "type": "array",
                            "items": { "type": "string" },
                            "description": "Optional CC recipient email addresses."
                        },
                        "subject": {
                            "type": "string",
                            "description": "Draft email subject."
                        },
                        "text_body": {
                            "type": "string",
                            "description": "Plain-text draft body."
                        },
                        "in_reply_to": {
                            "type": "string",
                            "description": "Optional Message-ID header of the email being replied to."
                        },
                        "draft_uid": {
                            "type": "integer",
                            "minimum": 1,
                            "description": "Optional existing draft UID to replace."
                        }
                    },
                    "required": ["account_id", "to", "subject", "text_body"],
                    "additionalProperties": false
                }
            }),
        ]);
    }

    tools
}

/// Dispatch a workflow tool call if `name` is owned by `workflows`.
pub async fn call_workflow_tool<B: RpcBackend>(
    name: &str,
    args: &Value,
    config: &McpServerConfig,
    backend: &B,
) -> Option<Result<Value, String>> {
    match name {
        "plume_read_thread" => Some(dispatch_read_thread(args, config, backend).await),
        "plume_list_labels" => Some(
            backend
                .call(&RpcRequest::new("labels.list", json!({})))
                .await,
        ),
        "plume_list_attachments" => Some(dispatch_list_attachments(args, backend).await),
        "plume_daily_briefing" => Some(dispatch_daily_briefing(args, backend).await),
        "plume_apply_label" => Some(dispatch_apply_label(args, backend).await),
        "plume_save_draft" => Some(dispatch_save_draft(args, backend).await),
        _ => None,
    }
}

/// Additional read-only MCP resources exposed by Agent workflows.
pub fn workflow_resources() -> Vec<Value> {
    vec![
        json!({
            "uri": "plume://labels",
            "name": "Plume Labels",
            "description": "Configured color labels for organizing messages.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://briefing/daily",
            "name": "Daily Inbox Briefing",
            "description": "AI-generated daily briefing of urgent replies, bills, and follow-ups.",
            "mimeType": "application/json"
        }),
    ]
}

/// Read a workflow-owned MCP resource by URI.
pub async fn read_workflow_resource<B: RpcBackend>(
    uri: &str,
    backend: &B,
) -> Option<Result<Value, (i32, String)>> {
    match uri {
        "plume://labels" => Some(
            backend
                .call(&RpcRequest::new("labels.list", json!({})))
                .await
                .map_err(|e| (-32603, e)),
        ),
        "plume://briefing/daily" => {
            let res = match rpc_request("ai.daily_briefing", AiDailyBriefingParams::default()) {
                Ok(req) => backend.call(&req).await.map_err(|e| (-32603, e)),
                Err(e) => Err((-32603, e)),
            };
            Some(res)
        }
        _ => None,
    }
}

fn truncate_thread_item(val: &mut Value, max_chars: usize) {
    truncate_message_body(val, max_chars);
    if let Some(obj) = val.as_object_mut()
        && let Some(snippet) = obj.get("snippet").and_then(Value::as_str)
        && let Some(cut) = truncate_str_chars(snippet, max_chars)
    {
        obj.insert("snippet".to_owned(), Value::String(cut));
        obj.insert("snippet_truncated".to_owned(), Value::Bool(true));
    }
}

async fn dispatch_read_thread<B: RpcBackend>(
    args: &Value,
    config: &McpServerConfig,
    backend: &B,
) -> Result<Value, String> {
    let message_id = req_str(args, "message_id")?;
    let limit = clamp_limit(args, DEFAULT_THREAD_LIMIT);
    let server_cap = config.max_body_chars.max(1);
    let max_chars = args
        .get("max_body_chars")
        .and_then(Value::as_u64)
        .map(|n| (n as usize).clamp(1, server_cap))
        .unwrap_or(server_cap);

    let req = rpc_request(
        "messages.thread",
        MessageIdParams {
            message_id: MessageId::new(message_id),
        },
    )?;
    let mut val = backend.call(&req).await?;

    match &mut val {
        Value::Array(items) => {
            items.truncate(limit);
            for item in items.iter_mut() {
                truncate_thread_item(item, max_chars);
            }
        }
        Value::Object(obj) => {
            for key in ["messages", "items"] {
                if let Some(Value::Array(items)) = obj.get_mut(key) {
                    items.truncate(limit);
                    for item in items.iter_mut() {
                        truncate_thread_item(item, max_chars);
                    }
                    break;
                }
            }
        }
        _ => {}
    }

    Ok(val)
}

async fn dispatch_list_attachments<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let params = AttachmentsListParams {
        category: opt_str(args, "category").map(str::to_owned),
        account_id: opt_str(args, "account_id").map(AccountId::new),
        query: opt_str(args, "query").map(str::to_owned),
        limit: clamp_limit(args, 20),
        offset: 0,
    };
    let req = rpc_request("attachments.list", params)?;
    backend.call(&req).await
}

async fn dispatch_daily_briefing<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let locale = opt_str(args, "output_language")
        .or_else(|| opt_str(args, "locale"))
        .map(str::to_owned);
    let window_hours = match args.get("window_hours") {
        None | Some(Value::Null) => None,
        Some(v) => {
            let hours = v
                .as_u64()
                .filter(|&n| n > 0)
                .ok_or_else(|| "parameter 'window_hours' must be a positive integer".to_owned())?;
            Some((hours.min(720)) as u32)
        }
    };
    let force_refresh = match args.get("force_refresh") {
        None | Some(Value::Null) => false,
        Some(Value::Bool(b)) => *b,
        Some(_) => return Err("parameter 'force_refresh' must be a boolean".to_owned()),
    };

    let req = rpc_request(
        "ai.daily_briefing",
        AiDailyBriefingParams {
            locale,
            window_hours,
            force_refresh,
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_apply_label<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let message_id = req_str(args, "message_id")?;
    let raw_labels = args
        .get("label_ids")
        .and_then(Value::as_array)
        .ok_or_else(|| {
            "missing or invalid required parameter 'label_ids': expected array of strings"
                .to_owned()
        })?;

    let mut label_ids = Vec::with_capacity(raw_labels.len());
    for item in raw_labels {
        let s = item
            .as_str()
            .map(str::trim)
            .filter(|v| !v.is_empty())
            .ok_or_else(|| {
                "parameter 'label_ids' must contain only non-empty strings".to_owned()
            })?;
        label_ids.push(s.to_owned());
    }

    let req = rpc_request(
        "messages.set_labels",
        MessageSetLabelsParams {
            message_id: MessageId::new(message_id),
            label_ids,
        },
    )?;
    backend.call(&req).await
}

fn parse_email_array(args: &Value, key: &str, required: bool) -> Result<Vec<EmailAddress>, String> {
    let Some(raw) = args.get(key) else {
        if required {
            return Err(format!("missing required parameter '{key}'"));
        }
        return Ok(Vec::new());
    };
    if raw.is_null() {
        if required {
            return Err(format!("missing required parameter '{key}'"));
        }
        return Ok(Vec::new());
    }
    let arr = raw
        .as_array()
        .ok_or_else(|| format!("parameter '{key}' must be an array of email address strings"))?;

    let mut out = Vec::with_capacity(arr.len());
    for item in arr {
        let addr = item
            .as_str()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .ok_or_else(|| {
                format!("parameter '{key}' must contain only non-empty email address strings")
            })?;
        out.push(EmailAddress::new(None, addr));
    }
    Ok(out)
}

async fn dispatch_save_draft<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let account_id = req_str(args, "account_id")?;
    let to = parse_email_array(args, "to", true)?;
    let cc = parse_email_array(args, "cc", false)?;
    let subject = args
        .get("subject")
        .and_then(Value::as_str)
        .ok_or_else(|| "missing required parameter 'subject'".to_owned())?;
    let text_body = args
        .get("text_body")
        .and_then(Value::as_str)
        .ok_or_else(|| "missing required parameter 'text_body'".to_owned())?;
    let in_reply_to = opt_str(args, "in_reply_to").map(str::to_owned);

    let replace_uid = match args.get("draft_uid") {
        None | Some(Value::Null) => None,
        Some(v) => {
            let uid = v
                .as_u64()
                .and_then(|n| u32::try_from(n).ok())
                .filter(|&n| n > 0)
                .ok_or_else(|| {
                    "parameter 'draft_uid' must be a positive 32-bit integer".to_owned()
                })?;
            Some(MessageUid(uid))
        }
    };

    let draft = DraftRequest {
        account_id: AccountId::new(account_id),
        replace_uid,
        to,
        cc,
        bcc: vec![],
        subject: subject.to_owned(),
        text_body: text_body.to_owned(),
        html_body: None,
        in_reply_to,
        references: vec![],
    };
    let req = rpc_request("drafts.save", draft)?;
    backend.call(&req).await
}
