use serde_json::{Value, json};

const ERR_INVALID_PARAMS: i32 = -32602;
const DEFAULT_LIMIT: usize = 20;
const MAX_LIMIT: usize = 50;
const DEFAULT_SENDER_WINDOW_HOURS: usize = 168;
const MAX_SENDER_WINDOW_HOURS: usize = 720;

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
        json!({
            "name": "receipts_expense_digest",
            "description": "Aggregate PDF receipts and invoices via plume_expense_summary and produce an expense report grouped by vendor and currency.",
            "arguments": [
                {
                    "name": "account",
                    "description": "Optional account ID to scope the expense digest.",
                    "required": false
                },
                {
                    "name": "language",
                    "description": "Output language: \"en\" or \"zh\" (optional, defaults to \"en\").",
                    "required": false
                },
                {
                    "name": "limit",
                    "description": "Maximum receipts to inspect (optional integer, 1..=50, default 20).",
                    "required": false
                }
            ]
        }),
        json!({
            "name": "security_privacy_review",
            "description": "Run a guided security and privacy review using plume_security_audit and plume_privacy_stats with prioritized remediation options.",
            "arguments": [
                {
                    "name": "account",
                    "description": "Optional account ID to scope the security audit.",
                    "required": false
                },
                {
                    "name": "language",
                    "description": "Output language: \"en\" or \"zh\" (optional, defaults to \"en\").",
                    "required": false
                },
                {
                    "name": "limit",
                    "description": "Maximum recent messages to scan in the audit (optional integer, 1..=50, default 20).",
                    "required": false
                }
            ]
        }),
        json!({
            "name": "sender_briefing",
            "description": "Combine sender correspondence profile and recent RAG context into a concise executive dossier before replying.",
            "arguments": [
                {
                    "name": "sender",
                    "description": "Sender email address or name to profile.",
                    "required": true
                },
                {
                    "name": "window_hours",
                    "description": "Optional lookback window in hours for recent context (1..=720, default 168).",
                    "required": false
                }
            ]
        }),
        json!({
            "name": "automation_maintenance_audit",
            "description": "Audit active mail automation rules, dry-run retention sweep policies, and inspect or remediate stuck offline queue mutations.",
            "arguments": [
                {
                    "name": "language",
                    "description": "Output language: \"en\" or \"zh\" (optional, defaults to \"en\").",
                    "required": false
                }
            ]
        }),
        json!({
            "name": "bilingual_translate_and_reply",
            "description": "Translate an incoming foreign-language message with glossary preservation, extract action items, draft a reply, and verify via back-translation (never auto-sending).",
            "arguments": [
                {
                    "name": "message_id",
                    "description": "Target message ID to translate and reply to.",
                    "required": true
                },
                {
                    "name": "target_language",
                    "description": "Target language for reading and back-translating (optional, defaults to \"zh-Hans\").",
                    "required": false
                },
                {
                    "name": "reply_tone",
                    "description": "Desired reply tone: \"concise\", \"warm\", \"formal\", or \"technical\" (optional).",
                    "required": false
                }
            ]
        }),
        json!({
            "name": "multilingual_batch_executive_brief",
            "description": "Gather cross-language emails from a smart folder, run batch fact comparison and priority triage, and synthesize a unified bilingual briefing.",
            "arguments": [
                {
                    "name": "smart",
                    "description": "Smart folder view to inspect, e.g. \"needs_reply\", \"unified_inbox\", \"follow_up\" (optional, defaults to \"needs_reply\").",
                    "required": false
                },
                {
                    "name": "output_language",
                    "description": "Output language for the briefing, e.g. \"zh-Hans\" or \"en\" (optional, defaults to \"zh-Hans\").",
                    "required": false
                },
                {
                    "name": "limit",
                    "description": "Maximum messages to fetch and batch-analyze (optional integer, 1..=25, default 10).",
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
        "receipts_expense_digest" => render_receipts_expense_digest(args),
        "security_privacy_review" => render_security_privacy_review(args),
        "sender_briefing" => render_sender_briefing(args),
        "automation_maintenance_audit" => render_automation_maintenance_audit(args),
        "bilingual_translate_and_reply" => render_bilingual_translate_and_reply(args),
        "multilingual_batch_executive_brief" => render_multilingual_batch_executive_brief(args),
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

fn opt_clamped_usize(
    args: &Value,
    key: &str,
    default_val: usize,
    min_val: usize,
    max_val: usize,
) -> Result<usize, (i32, String)> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(default_val),
        Some(Value::Number(n)) => n
            .as_u64()
            .filter(|&v| v > 0)
            .map(|v| (v as usize).clamp(min_val, max_val))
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
                .ok()
                .filter(|&v| v > 0)
                .map(|v| (v as usize).clamp(min_val, max_val))
                .ok_or_else(|| {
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

fn opt_clamped_limit(args: &Value, key: &str, default_val: usize) -> Result<usize, (i32, String)> {
    opt_clamped_usize(args, key, default_val, 1, MAX_LIMIT)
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

fn language_hint(language: &str) -> &'static str {
    if language.to_ascii_lowercase().starts_with("zh") {
        "Respond in Simplified Chinese (zh-Hans)."
    } else {
        "Respond in English (en)."
    }
}

fn render_morning_briefing(args: &Value) -> Result<Value, (i32, String)> {
    let language = opt_str(args, "language")?.unwrap_or("en");
    let limit = opt_clamped_limit(args, "limit", DEFAULT_LIMIT)?;
    let lang_hint = language_hint(language);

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

fn render_receipts_expense_digest(args: &Value) -> Result<Value, (i32, String)> {
    let account = opt_str(args, "account")?;
    let language = opt_str(args, "language")?.unwrap_or("en");
    let limit = opt_clamped_limit(args, "limit", DEFAULT_LIMIT)?;
    let lang_hint = language_hint(language);
    let scope_note = match account {
        Some(acct) => format!("Scope exclusively to account `{acct}`."),
        None => "Cover all connected accounts.".to_owned(),
    };
    let acct_arg = account
        .map(|a| format!(", `account_id: \"{a}\"`"))
        .unwrap_or_default();

    let text = format!(
        "Prepare a receipt and invoice expense digest ({lang_hint} Inspect up to {limit} receipts). {scope_note}\n\n\
        Workflow:\n\
        1. Call `plume_expense_summary` with `limit: {limit}`{acct_arg} to obtain deterministic currency totals (`by_currency`) and vendor groupings (`by_vendor`).\n\
        2. Cross-check `plume_list_attachments` with `category: \"pdf_invoice\"`, `limit: {limit}`{acct_arg} and call `plume_read_message` on any receipt lacking a detected amount when line-item totals are needed.\n\
        3. Present a clean expense report grouped by vendor and currency, separating confirmed totals from items without a parsed amount. Never fabricate numbers or modify emails."
    );

    Ok(prompt_result(
        "Guided receipt and invoice expense digest grouped by vendor and currency.",
        text,
    ))
}

fn render_security_privacy_review(args: &Value) -> Result<Value, (i32, String)> {
    let account = opt_str(args, "account")?;
    let language = opt_str(args, "language")?.unwrap_or("en");
    let limit = opt_clamped_limit(args, "limit", DEFAULT_LIMIT)?;
    let lang_hint = language_hint(language);
    let scope_note = match account {
        Some(acct) => format!("Scope audit findings to account `{acct}`."),
        None => "Audit across all connected accounts.".to_owned(),
    };
    let acct_arg = account
        .map(|a| format!(", `account_id: \"{a}\"`"))
        .unwrap_or_default();

    let text = format!(
        "Conduct a Plume Mail security and privacy review ({lang_hint} Scan up to {limit} recent messages). {scope_note}\n\n\
        Workflow:\n\
        1. Call `plume_security_audit` with `limit: {limit}`{acct_arg} to review phishing signals, spoofing alerts, and SPF/DKIM/DMARC findings.\n\
        2. Call `plume_privacy_stats` to inspect tracker-blocking telemetry and current sender domain trust policies.\n\
        3. For high-risk messages needing verification, inspect metadata via `plume_read_message` (remote images remain blocked).\n\
        4. Present prioritized findings (Critical/High/Medium/Low) alongside safe remediation options (`plume_set_domain_policy`, `plume_move_message`, or `plume_create_tempmail` for untrusted signups). Do not alter policies or move messages without explicit user confirmation."
    );

    Ok(prompt_result(
        "Guided security and privacy audit with prioritized findings and safe remediation options.",
        text,
    ))
}

fn render_sender_briefing(args: &Value) -> Result<Value, (i32, String)> {
    let sender = opt_str(args, "sender")?.ok_or_else(|| {
        (
            ERR_INVALID_PARAMS,
            "missing or empty required prompt argument 'sender'".to_owned(),
        )
    })?;
    let window_hours = opt_clamped_usize(
        args,
        "window_hours",
        DEFAULT_SENDER_WINDOW_HOURS,
        1,
        MAX_SENDER_WINDOW_HOURS,
    )?;

    let text = format!(
        "Prepare an executive sender dossier for `{sender}` (lookback window: {window_hours} hours) before drafting a reply.\n\n\
        Workflow:\n\
        1. Call `plume_sender_profile` with `sender_addr: \"{sender}\"` to inspect VIP/trust status, unread count, attachment volume, and recent correspondence.\n\
        2. Call `plume_ask_inbox` with `sender: \"{sender}\"`, `window_hours: {window_hours}`, and a synthesis question covering open questions, pending commitments, and recent decisions.\n\
        3. For any active thread needing full context, call `plume_read_thread`.\n\
        4. Present a concise briefing covering: Relationship & VIP Status, Recent Activity & Open Threads, Commitments / Risks, and Recommended Reply Angle. Do not modify flags or send email unless explicitly asked."
    );

    Ok(prompt_result(
        "Executive sender dossier combining sender profile and recent inbox RAG context.",
        text,
    ))
}

fn render_automation_maintenance_audit(args: &Value) -> Result<Value, (i32, String)> {
    let language = opt_str(args, "language")?.unwrap_or("en");
    let lang_hint = language_hint(language);

    let text = format!(
        "Conduct a Plume Mail automation, retention, and offline sync queue maintenance audit ({lang_hint}).\n\n\
        Workflow:\n\
        1. Call `plume_list_rules` to inspect configured Smart Mail Rules (enabled vs. disabled, priority order, and hit counts).\n\
        2. Call `plume_list_retention_policies` and dry-run each active policy via `plume_preview_retention_policy` (`sample_limit: 10`) before proposing any cleanup sweep.\n\
        3. Call `plume_list_offline_queue` to inspect pending, retrying, and failed offline mutations along with attempt counts and last errors.\n\
        4. Present a concise audit report and safe remediation plan. Only execute `--allow-triage` actions (`plume_run_rule`, `plume_run_retention_policy`, `plume_retry_offline_queue`, or `plume_discard_offline_mutation`) after explicit user confirmation."
    );

    Ok(prompt_result(
        "Guided audit of automation rules, dry-run retention policies, and offline queue remediation.",
        text,
    ))
}

fn render_bilingual_translate_and_reply(args: &Value) -> Result<Value, (i32, String)> {
    let message_id = opt_str(args, "message_id")?.ok_or_else(|| {
        (
            ERR_INVALID_PARAMS,
            "missing or empty required prompt argument 'message_id'".to_owned(),
        )
    })?;
    let target_language = opt_str(args, "target_language")?.unwrap_or("zh-Hans");
    let reply_tone = opt_str(args, "reply_tone")?;
    let tone_line = match reply_tone {
        Some(tone) => format!("Desired reply tone: `{tone}`."),
        None => "Use a clear, natural, professional reply tone matching the thread.".to_owned(),
    };
    let draft_instr = reply_tone
        .map(|t| format!(", `instruction: \"Use a {t} tone\"`"))
        .unwrap_or_default();

    let text = format!(
        "Translate message `{message_id}` into `{target_language}` with domain terminology preservation, prepare a cross-language reply, and verify accuracy via back-translation.\n\
        {tone_line}\n\n\
        Workflow:\n\
        1. Call `plume_read_message` (and `plume_read_thread` if part of a conversation) for `message_id: \"{message_id}\"` to inspect the original language, sender, subject, and any product/technical terms.\n\
        2. Call `plume_ai_translate_message` with `message_id: \"{message_id}\"` and `target_language: \"{target_language}\"` (or `plume_ai_translate_text` with `glossary` entries if specific brands, identifiers, or terms must stay verbatim).\n\
        3. Call `plume_ai_extract_todos` with `message_id: \"{message_id}\"` and `output_language: \"{target_language}\"` to verify all commitments and deadlines.\n\
        4. Call `plume_ai_draft_reply` with `message_id: \"{message_id}\"`{draft_instr} to generate a reply draft in the sender's language.\n\
        5. Verify fidelity by calling `plume_ai_translate_text` on the drafted reply with `target_language: \"{target_language}\"` (applying the same glossary rules) as a back-translation check.\n\
        6. Optionally save the verified draft via `plume_save_draft` when `--allow-triage` is enabled, but NEVER send autonomously. Present the translation, extracted todos, draft reply, and back-translation side by side for human approval."
    );

    Ok(prompt_result(
        "Bilingual translate, extract todos, draft reply, and back-translate verification workflow.",
        text,
    ))
}

fn render_multilingual_batch_executive_brief(args: &Value) -> Result<Value, (i32, String)> {
    let smart = opt_str(args, "smart")?.unwrap_or("needs_reply");
    let output_language = opt_str(args, "output_language")?.unwrap_or("zh-Hans");
    let limit = opt_clamped_usize(args, "limit", 10, 1, 25)?;
    let lang_hint = language_hint(output_language);

    let text = format!(
        "Prepare a multilingual batch executive brief from smart view `{smart}` (up to {limit} messages; {lang_hint}).\n\n\
        Workflow:\n\
        1. Call `plume_list_messages` with `smart: \"{smart}\"` and `limit: {limit}` to collect the target `message_id` list across languages.\n\
        2. If no messages are returned, report that `{smart}` is clear and stop. Otherwise pass the collected `message_ids` to `plume_ai_batch_analyze` with `mode: \"compare_facts\"` and `output_language: \"{output_language}\"` to extract a unified cross-language fact comparison table.\n\
        3. Run `plume_ai_batch_analyze` on the same `message_ids` with `mode: \"triage_actions\"` and `output_language: \"{output_language}\"` to generate P0/P1/P2 priorities and recommended actions.\n\
        4. Synthesize a concise executive briefing containing: (a) Headline & Detected Languages, (b) Cross-Language Fact Comparison Table, (c) Prioritized Action Plan (P0 urgent, P1 follow-up, P2 archive/snooze), and (d) Safe Next Steps. Never modify flags, move messages, or send email without explicit user confirmation."
    );

    Ok(prompt_result(
        "Multilingual batch executive brief combining fact comparison and priority triage.",
        text,
    ))
}
