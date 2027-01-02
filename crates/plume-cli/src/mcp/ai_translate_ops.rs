use super::tools::{McpServerConfig, RpcBackend, ToolTier, opt_str, req_str, rpc_request};
use plume_core::MessageId;
use plume_protocol::{
    AiBatchAnalyzeParams, AiClassifyMessageParams, AiMessageParams, AiTelemetrySummaryParams,
    RpcRequest, TranslationGlossaryParam,
};
use serde_json::{Value, json};
use std::collections::HashSet;

const MAX_GLOSSARY_ENTRIES: usize = 64;
const MAX_BATCH_IDS: usize = 25;
const DEFAULT_TELEMETRY_LIMIT: usize = 30;
const MAX_TELEMETRY_LIMIT: usize = 100;

/// Permission tier lookup for AI & Bilingual Translation Copilot MCP tools.
pub fn ai_translate_ops_tool_tier(name: &str) -> Option<ToolTier> {
    match name {
        "plume_ai_translate_message"
        | "plume_ai_translate_text"
        | "plume_ai_summarize_message"
        | "plume_ai_extract_todos"
        | "plume_ai_classify_message"
        | "plume_ai_draft_reply"
        | "plume_ai_batch_analyze"
        | "plume_ai_telemetry_summary" => Some(ToolTier::ReadOnly),
        _ => None,
    }
}

/// Return MCP `tools/list` descriptors for AI & Bilingual Translation Copilot tools.
pub fn ai_translate_ops_tools(_config: &McpServerConfig) -> Vec<Value> {
    vec![
        json!({
            "name": "plume_ai_translate_message",
            "description": "Translate a stored email message subject and body into a target language.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "message_id": {
                        "type": "string",
                        "description": "Target message ID to translate."
                    },
                    "target_language": {
                        "type": "string",
                        "description": "Target BCP-47 language code (e.g. \"zh-Hans\", \"en\", \"ja\")."
                    }
                },
                "required": ["message_id"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_ai_translate_text",
            "description": "Translate arbitrary subject/body text into a target language with optional tone and domain glossary preservation (up to 64 rules).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "subject": {
                        "type": "string",
                        "description": "Optional email subject text to translate."
                    },
                    "body": {
                        "type": "string",
                        "description": "Email body or segment text to translate."
                    },
                    "target_language": {
                        "type": "string",
                        "description": "Target BCP-47 language code (e.g. \"zh-Hans\", \"en\", \"ja\")."
                    },
                    "tone": {
                        "type": "string",
                        "description": "Optional translation register/tone (e.g. \"natural\", \"formal\", \"technical\", \"literal\")."
                    },
                    "glossary": {
                        "type": "array",
                        "maxItems": MAX_GLOSSARY_ENTRIES,
                        "description": "Optional terminology rules (capped at 64 entries) preserving or forcing exact translations.",
                        "items": {
                            "type": "object",
                            "properties": {
                                "source": { "type": "string", "description": "Source term to constrain." },
                                "target": { "type": "string", "description": "Required target translation; omit or set preserve_original=true to keep verbatim." },
                                "preserve_original": { "type": "boolean", "description": "Keep source term verbatim in output." },
                                "note": { "type": "string", "description": "Optional disambiguation context note." }
                            },
                            "required": ["source"],
                            "additionalProperties": false
                        }
                    }
                },
                "required": ["body"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_ai_summarize_message",
            "description": "Summarize a message into a TL;DR and key bullet points in an optional output language.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "message_id": { "type": "string", "description": "Target message ID to summarize." },
                    "output_language": {
                        "type": "string",
                        "description": "Optional BCP-47 output language (e.g. \"zh-Hans\", \"en\")."
                    }
                },
                "required": ["message_id"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_ai_extract_todos",
            "description": "Extract structured action items and due hints from a message.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "message_id": { "type": "string", "description": "Target message ID." },
                    "output_language": {
                        "type": "string",
                        "description": "Optional BCP-47 output language for extracted todo descriptions."
                    }
                },
                "required": ["message_id"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_ai_classify_message",
            "description": "Classify a message into primary, promotions, newsletters, or updates with rationale.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "message_id": { "type": "string", "description": "Target message ID." },
                    "output_language": {
                        "type": "string",
                        "description": "Optional BCP-47 output language for the classification rationale."
                    }
                },
                "required": ["message_id"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_ai_draft_reply",
            "description": "Generate a reply draft text for a message without saving or sending it.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "message_id": { "type": "string", "description": "Target message ID to reply to." },
                    "instruction": {
                        "type": "string",
                        "description": "Optional guidance, key points, or desired tone for the reply."
                    },
                    "output_language": {
                        "type": "string",
                        "description": "Optional BCP-47 output language for the reply draft."
                    }
                },
                "required": ["message_id"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_ai_batch_analyze",
            "description": "Run cross-language batch intelligence across 1..=25 messages for executive briefing, fact comparison, or priority triage.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "message_ids": {
                        "type": "array",
                        "items": { "type": "string" },
                        "minItems": 1,
                        "maxItems": MAX_BATCH_IDS,
                        "description": "Non-empty list of message IDs to analyze together (clamped to 1..=25)."
                    },
                    "mode": {
                        "type": "string",
                        "enum": [
                            "executive_brief",
                            "compare_facts",
                            "triage_actions",
                            "commitments_deadlines",
                            "compare_quotes",
                            "priority_triage"
                        ],
                        "description": "Analysis lens: executive_brief (default), compare_facts/compare_quotes, triage_actions/priority_triage, or commitments_deadlines."
                    },
                    "output_language": {
                        "type": "string",
                        "description": "Optional BCP-47 output language (e.g. \"zh-Hans\", \"en\")."
                    },
                    "force_refresh": {
                        "type": "boolean",
                        "description": "When true, bypass cached batch analysis."
                    }
                },
                "required": ["message_ids"],
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_ai_telemetry_summary",
            "description": "Inspect AI call volume, protocol split (Responses vs Chat vs CLI), token totals, and p95 latency telemetry.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "limit": {
                        "type": "integer",
                        "minimum": 1,
                        "maximum": MAX_TELEMETRY_LIMIT,
                        "description": "Maximum recent call records to include (clamped to 1..=100, default 30)."
                    }
                },
                "additionalProperties": false
            }
        }),
    ]
}

/// Dispatch an AI & Bilingual Translation Copilot tool call if owned by `ai_translate_ops`.
pub async fn call_ai_translate_ops_tool<B: RpcBackend>(
    name: &str,
    args: &Value,
    backend: &B,
) -> Option<Result<Value, String>> {
    match name {
        "plume_ai_translate_message" => Some(dispatch_translate_message(args, backend).await),
        "plume_ai_translate_text" => Some(dispatch_translate_text(args, backend).await),
        "plume_ai_summarize_message" => {
            Some(dispatch_ai_message("ai.summarize", args, backend).await)
        }
        "plume_ai_extract_todos" => {
            Some(dispatch_ai_message("ai.extract_todos", args, backend).await)
        }
        "plume_ai_classify_message" => Some(dispatch_classify_message(args, backend).await),
        "plume_ai_draft_reply" => Some(dispatch_draft_reply(args, backend).await),
        "plume_ai_batch_analyze" => Some(dispatch_batch_analyze(args, backend).await),
        "plume_ai_telemetry_summary" => Some(dispatch_telemetry_summary(args, backend).await),
        _ => None,
    }
}

/// Additional read-only MCP resources exposed by `ai_translate_ops`.
pub fn ai_translate_ops_resources() -> Vec<Value> {
    vec![json!({
        "uri": "plume://ai/telemetry",
        "name": "AI Telemetry Summary",
        "description": "Live AI protocol, scenario, token usage, and p95 latency telemetry.",
        "mimeType": "application/json"
    })]
}

/// Read an `ai_translate_ops` MCP resource by URI.
pub async fn read_ai_translate_ops_resource<B: RpcBackend>(
    uri: &str,
    backend: &B,
) -> Option<Result<Value, (i32, String)>> {
    match uri {
        "plume://ai/telemetry" => {
            let res = match rpc_request(
                "ai.telemetry_summary",
                AiTelemetrySummaryParams {
                    limit: Some(DEFAULT_TELEMETRY_LIMIT),
                },
            ) {
                Ok(req) => backend.call(&req).await.map_err(|e| (-32603, e)),
                Err(e) => Err((-32603, e)),
            };
            Some(res)
        }
        _ => None,
    }
}

async fn dispatch_translate_message<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let message_id = req_str(args, "message_id")?;
    let target_language = opt_str(args, "target_language").map(str::to_owned);
    let req = rpc_request(
        "ai.translate",
        AiMessageParams {
            message_id: MessageId::new(message_id),
            target_language,
            output_language: None,
            instruction: None,
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_translate_text<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let subject = match args.get("subject") {
        None | Some(Value::Null) => "",
        Some(v) => v
            .as_str()
            .ok_or_else(|| "invalid params: parameter 'subject' must be a string".to_owned())?,
    };
    let body = args
        .get("body")
        .and_then(Value::as_str)
        .ok_or_else(|| "missing required string parameter 'body'".to_owned())?;
    if subject.trim().is_empty() && body.trim().is_empty() {
        return Err("invalid params: at least one of 'subject' or 'body' must be non-empty".to_owned());
    }

    let target_language = opt_str(args, "target_language").map(str::to_owned);
    let tone = opt_str(args, "tone").map(str::to_owned);
    let glossary = parse_glossary_array(args.get("glossary"))?;

    let payload = json!({
        "subject": subject,
        "body": body,
        "target_language": target_language,
        "tone": tone,
        "glossary": glossary,
    });
    backend
        .call(&RpcRequest::new("ai.translate_text", payload))
        .await
}

fn parse_glossary_array(val: Option<&Value>) -> Result<Vec<TranslationGlossaryParam>, String> {
    let Some(raw) = val else {
        return Ok(Vec::new());
    };
    if raw.is_null() {
        return Ok(Vec::new());
    }
    let arr = raw
        .as_array()
        .ok_or_else(|| "invalid params: parameter 'glossary' must be an array".to_owned())?;
    let mut out = Vec::with_capacity(arr.len().min(MAX_GLOSSARY_ENTRIES));
    for (idx, item) in arr.iter().take(MAX_GLOSSARY_ENTRIES).enumerate() {
        let obj = item.as_object().ok_or_else(|| {
            format!("invalid params: glossary[{idx}] must be an object with 'source'")
        })?;
        let source = obj
            .get("source")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .ok_or_else(|| {
                format!("invalid params: glossary[{idx}].source must be a non-empty string")
            })?;
        let target = match obj.get("target") {
            None | Some(Value::Null) => None,
            Some(v) => {
                let s = v.as_str().ok_or_else(|| {
                    format!("invalid params: glossary[{idx}].target must be a string")
                })?;
                let trimmed = s.trim();
                if trimmed.is_empty() {
                    None
                } else {
                    Some(trimmed.to_owned())
                }
            }
        };
        let preserve_original = match obj.get("preserve_original") {
            None | Some(Value::Null) => target.is_none(),
            Some(v) => v.as_bool().ok_or_else(|| {
                format!("invalid params: glossary[{idx}].preserve_original must be a boolean")
            })?,
        };
        let note = match obj.get("note") {
            None | Some(Value::Null) => None,
            Some(v) => {
                let s = v.as_str().ok_or_else(|| {
                    format!("invalid params: glossary[{idx}].note must be a string")
                })?;
                let trimmed = s.trim();
                if trimmed.is_empty() {
                    None
                } else {
                    Some(trimmed.to_owned())
                }
            }
        };
        out.push(TranslationGlossaryParam {
            source: source.to_owned(),
            target,
            preserve_original,
            note,
        });
    }
    Ok(out)
}

async fn dispatch_ai_message<B: RpcBackend>(
    method: &str,
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let message_id = req_str(args, "message_id")?;
    let output_language = opt_str(args, "output_language").map(str::to_owned);
    let req = rpc_request(
        method,
        AiMessageParams {
            message_id: MessageId::new(message_id),
            target_language: None,
            output_language,
            instruction: None,
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_classify_message<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let message_id = req_str(args, "message_id")?;
    let output_language = opt_str(args, "output_language").map(str::to_owned);
    let req = rpc_request(
        "ai.classify_message",
        AiClassifyMessageParams {
            message_id: MessageId::new(message_id),
            output_language,
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_draft_reply<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let message_id = req_str(args, "message_id")?;
    let instruction = opt_str(args, "instruction").map(str::to_owned);
    let output_language = opt_str(args, "output_language").map(str::to_owned);
    let req = rpc_request(
        "ai.draft_reply",
        AiMessageParams {
            message_id: MessageId::new(message_id),
            target_language: None,
            output_language,
            instruction,
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_batch_analyze<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let raw_ids = args
        .get("message_ids")
        .and_then(Value::as_array)
        .ok_or_else(|| "missing or invalid array parameter 'message_ids'".to_owned())?;

    let mut seen = HashSet::new();
    let mut message_ids = Vec::new();
    for item in raw_ids {
        let Some(raw) = item.as_str() else {
            return Err("invalid params: every entry in 'message_ids' must be a string".to_owned());
        };
        let trimmed = raw.trim();
        if !trimmed.is_empty() && seen.insert(trimmed.to_owned()) {
            message_ids.push(MessageId::new(trimmed));
            if message_ids.len() >= MAX_BATCH_IDS {
                break;
            }
        }
    }
    if message_ids.is_empty() {
        return Err("invalid params: 'message_ids' must contain at least one non-empty ID".to_owned());
    }

    let mode_raw = opt_str(args, "mode").unwrap_or("executive_brief");
    let mode = crate::ai_cmd::normalize_cli_batch_mode(mode_raw)?;
    let output_language = opt_str(args, "output_language").map(str::to_owned);
    let force_refresh = match args.get("force_refresh") {
        None | Some(Value::Null) => false,
        Some(v) => v.as_bool().ok_or_else(|| {
            "invalid params: parameter 'force_refresh' must be a boolean".to_owned()
        })?,
    };

    let req = rpc_request(
        "ai.batch_analyze",
        AiBatchAnalyzeParams {
            message_ids,
            mode: mode.to_owned(),
            output_language,
            ui_locale: None,
            force_refresh,
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_telemetry_summary<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let limit = match args.get("limit") {
        None | Some(Value::Null) => DEFAULT_TELEMETRY_LIMIT,
        Some(v) => {
            let n = v.as_u64().ok_or_else(|| {
                "invalid params: parameter 'limit' must be a positive integer".to_owned()
            })?;
            usize::try_from(n)
                .unwrap_or(MAX_TELEMETRY_LIMIT)
                .clamp(1, MAX_TELEMETRY_LIMIT)
        }
    };
    let req = rpc_request(
        "ai.telemetry_summary",
        AiTelemetrySummaryParams { limit: Some(limit) },
    )?;
    backend.call(&req).await
}
