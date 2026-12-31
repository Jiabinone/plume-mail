use serde_json::{Value, json};

const ERR_INVALID_PARAMS: i32 = -32602;
const DEFAULT_LIMIT: usize = 20;
const MAX_LIMIT: usize = 50;

/// Return MCP `prompts/list` metadata for all built-in email copilot workflows.
pub fn list_prompts() -> Vec<Value> {
    vec![
        json!({
            "name": "morning_briefing",
            "description": "Generate a structured morning email briefing covering urgent replies, bills/deliveries, follow-ups, and verification codes.",
            "arguments": [
                {
                    "name": "language",
                    "description": "Output language: \"en\" or \"zh\" (optional, defaults to \"en\").",
                    "required": false
                },
                {
                    "name": "limit",
                    "description": "Maximum messages to inspect per view (optional integer, 1..=50, default 20).",
                    "required": false
                }
            ]
        }),
        json!({
            "name": "inbox_zero_triage",
            "description": "Triage unread messages for inbox-zero: summarize, classify priority, suggest or apply labels/snooze/archive, and save safe reply drafts without sending.",
            "arguments": [
                {
                    "name": "account",
                    "description": "Optional account ID to scope triage.",
                    "required": false
                },
                {
                    "name": "max_messages",
                    "description": "Maximum unread messages to triage (optional integer, 1..=50, default 20).",
                    "required": false
                }
            ]
        }),
        json!({
            "name": "draft_reply",
            "description": "Read the full conversation thread and save a safe reply draft via plume_save_draft (never sends autonomously).",
            "arguments": [
                {
                    "name": "message_id",
                    "description": "Target message ID to reply to.",
                    "required": true
                },
                {
                    "name": "tone",
                    "description": "Reply tone: \"concise\", \"warm\", or \"formal\" (optional, defaults to \"concise\").",
                    "required": false
                },
                {
                    "name": "instructions",
                    "description": "Additional drafting instructions or key points to include (optional).",
                    "required": false
                }
            ]
        }),
        json!({
            "name": "extract_action_items",
            "description": "Search recent or matching emails and extract concrete action items, owners, deadlines, and follow-up suggestions.",
            "arguments": [
                {
                    "name": "query",
                    "description": "Optional search query to focus extraction (e.g. project name or sender).",
                    "required": false
                },
                {
                    "name": "limit",
                    "description": "Maximum messages to analyze (optional integer, 1..=50, default 20).",
                    "required": false
                }
            ]
        }),
    ]
}

/// Render a built-in MCP prompt for `prompts/get`.
pub fn get_prompt(name: &str, args: &Value) -> Result<Value, (i32, String)> {
    match name {
        "morning_briefing" => render_morning_briefing(args),
        "inbox_zero_triage" => render_inbox_zero_triage(args),
        "draft_reply" => render_draft_reply(args),
        "extract_action_items" => render_extract_action_items(args),
        _ => Err((ERR_INVALID_PARAMS, format!("unknown prompt '{name}'"))),
    }
}

fn opt_str<'a>(args: &'a Value, key: &str) -> Result<Option<&'a str>, (i32, String)> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(None),
        Some(Value::String(s)) => {
            let trimmed = s.trim();
            if trimmed.is_empty() {
                Ok(None)
            } else {
                Ok(Some(trimmed))
            }
        }
        Some(_) => Err((
            ERR_INVALID_PARAMS,
            format!("prompt argument '{key}' must be a string"),
        )),
    }
}

fn opt_clamped_limit(args: &Value, key: &str, default_val: usize) -> Result<usize, (i32, String)> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(default_val),
        Some(Value::Number(n)) => n
            .as_u64()
            .map(|v| (v as usize).clamp(1, MAX_LIMIT))
            .ok_or_else(|| {
                (
                    ERR_INVALID_PARAMS,
                    format!("prompt argument '{key}' must be a positive integer"),
                )
            }),
        Some(Value::String(s)) => {
            let trimmed = s.trim();
            if trimmed.is_empty() {
                return Ok(default_val);
            }
            trimmed
                .parse::<u64>()
                .map(|v| (v as usize).clamp(1, MAX_LIMIT))
                .map_err(|_| {
                    (
                        ERR_INVALID_PARAMS,
                        format!("prompt argument '{key}' must be a positive integer"),
                    )
                })
        }
        Some(_) => Err((
            ERR_INVALID_PARAMS,
            format!("prompt argument '{key}' must be an integer"),
        )),
    }
}

fn prompt_result(description: &str, text: String) -> Value {
    json!({
        "description": description,
        "messages": [
            {
                "role": "user",
                "content": {
                    "type": "text",
                    "text": text
                }
            }
        ]
    })
}

fn render_morning_briefing(args: &Value) -> Result<Value, (i32, String)> {
    let language = opt_str(args, "language")?.unwrap_or("en");
    let limit = opt_clamped_limit(args, "limit", DEFAULT_LIMIT)?;
    let lang_hint = if language.to_ascii_lowercase().starts_with("zh") {
        "Respond in Simplified Chinese (zh-Hans)."
    } else {
        "Respond in English (en)."
    };

    let text = format!(
        "Prepare my Plume Mail morning briefing ({lang_hint} Inspect up to {limit} messages per view).\n\n\
        Workflow:\n\
        1. Call `plume_daily_briefing` with `output_language: \"{language}\"` to retrieve the structured local briefing.\n\
        2. Cross-check `plume_list_messages` for `smart: \"needs_reply\"` (limit {limit}) and `smart: \"follow_up\"` (limit {limit}), plus `plume_list_otps` for any recent verification codes.\n\
        3. For any high-urgency thread needing context, call `plume_read_thread`.\n\
        4. Present a concise executive summary grouped into: Urgent Replies, Bills & Receipts, Follow-Ups, and Recent OTPs. Do not modify or send any email."
    );

    Ok(prompt_result(
        "Morning briefing workflow across urgent replies, bills, follow-ups, and OTPs.",
        text,
    ))
}

fn render_inbox_zero_triage(args: &Value) -> Result<Value, (i32, String)> {
    let account = opt_str(args, "account")?;
    let max_messages = opt_clamped_limit(args, "max_messages", DEFAULT_LIMIT)?;
    let scope_note = match account {
        Some(acct) => format!("Scope exclusively to account `{acct}`."),
        None => "Cover all connected accounts in the unified inbox.".to_owned(),
    };

    let text = format!(
        "Help me triage my inbox toward Inbox Zero (up to {max_messages} unread messages). {scope_note}\n\n\
        Workflow:\n\
        1. Call `plume_list_labels` to discover available label IDs, and `plume_list_messages` with `unread: true`, `limit: {max_messages}`{}.\n\
        2. For multi-message conversations or unclear context, call `plume_read_thread` or `plume_read_message`.\n\
        3. Categorize each message into: (a) Needs Reply, (b) Actionable / Follow-up, (c) Reference / Label & Archive, or (d) Low-priority / Snooze.\n\
        4. If triage tools (`--allow-triage`) are enabled, apply agreed labels via `plume_apply_label`, mark flags/snooze/follow-up, or save proposed reply drafts via `plume_save_draft`. NEVER call `plume_send_message` without explicit confirmation.",
        account
            .map(|a| format!(", `account: \"{a}\"`"))
            .unwrap_or_default()
    );

    Ok(prompt_result(
        "Inbox Zero triage workflow using labels, thread context, and safe drafts.",
        text,
    ))
}

fn render_draft_reply(args: &Value) -> Result<Value, (i32, String)> {
    let message_id = opt_str(args, "message_id")?.ok_or_else(|| {
        (
            ERR_INVALID_PARAMS,
            "missing or empty required prompt argument 'message_id'".to_owned(),
        )
    })?;
    let tone = opt_str(args, "tone")?.unwrap_or("concise");
    let instructions = opt_str(args, "instructions")?;

    let tone_guidance = match tone.to_ascii_lowercase().as_str() {
        "warm" => "Use a warm, appreciative, collaborative tone.",
        "formal" => "Use a formal, polished, executive-ready tone.",
        _ => "Use a concise, clear, direct tone.",
    };
    let extra = match instructions {
        Some(inst) => format!("\nUser instructions: {inst}"),
        None => String::new(),
    };

    let text = format!(
        "Draft a safe reply to message `{message_id}`.\n\
        Tone: `{tone}` — {tone_guidance}{extra}\n\n\
        Workflow:\n\
        1. Call `plume_read_thread` with `message_id: \"{message_id}\"` (and `plume_read_message` if you need full body text) to understand the full conversation, sender address, subject, and `message_id_header`.\n\
        2. Compose a well-structured reply addressing every open question.\n\
        3. Call `plume_save_draft` with `account_id`, `to`, `subject` (preserving `Re: `), `text_body`, and `in_reply_to` (from the target message's `message_id_header`).\n\
        4. NEVER send the email. Present the saved draft details and `draft_uid` / `message_id` for human review."
    );

    Ok(prompt_result(
        "Read thread context and save a safe reply draft for human review.",
        text,
    ))
}

fn render_extract_action_items(args: &Value) -> Result<Value, (i32, String)> {
    let query = opt_str(args, "query")?;
    let limit = opt_clamped_limit(args, "limit", DEFAULT_LIMIT)?;

    let fetch_step = match query {
        Some(q) => {
            format!("Call `plume_search_messages` with `query: \"{q}\"` and `limit: {limit}`.")
        }
        None => format!(
            "Call `plume_list_messages` with `smart: \"needs_reply\"`, `limit: {limit}`, and check `smart: \"follow_up\"`."
        ),
    };

    let text = format!(
        "Extract concrete action items from my emails (analyzing up to {limit} messages).\n\n\
        Workflow:\n\
        1. {fetch_step}\n\
        2. Use `plume_read_thread` on relevant threads so decisions or replies later in the thread are not missed.\n\
        3. Output a structured checklist with: Action Item, Owner (me vs. counterparty), Deadline/Timeframe, Source Subject & Sender, and `message_id`.\n\
        4. Offer to set follow-up reminders (`plume_followup_message`) or apply tracking labels (`plume_apply_label`) if helpful."
    );

    Ok(prompt_result(
        "Extract structured action items, owners, and deadlines from email threads.",
        text,
    ))
}
