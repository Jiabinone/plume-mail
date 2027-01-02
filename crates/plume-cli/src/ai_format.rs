use crate::ai_cmd::AiAction;
use plume_core::{AiParseSearchResult, AiSummaryResult, AiTodoItem};
use plume_protocol::{
    AiBatchAnalyzeResult, AiClassifyMessageResult, AiDraftReplyResult, AiTelemetrySummaryResult,
    AiTranslateResult,
};
use serde_json::Value;

/// Print a human-readable representation of an `ai` RPC result to stdout.
pub fn print_ai_human(action: &AiAction, val: &Value) {
    println!("{}", format_ai_human(action, val));
}

/// Format an `ai` RPC result into clean, terminal-friendly text.
pub fn format_ai_human(action: &AiAction, val: &Value) -> String {
    match action {
        AiAction::Summarize { output_lang, .. } => {
            format_summary(val, output_lang.as_deref())
        }
        AiAction::Translate { .. } | AiAction::TranslateText { .. } => format_translation(val),
        AiAction::Todos { .. } => format_todos(val),
        AiAction::Reply { .. } => format_reply(val),
        AiAction::Classify { .. } => format_classification(val),
        AiAction::Batch { .. } => format_batch_analysis(val),
        AiAction::ParseSearch { .. } => format_parse_search(val),
        AiAction::Telemetry { .. } => format_telemetry(val),
        AiAction::Glossary { .. }
        | AiAction::Memory { .. }
        | AiAction::Autopilot { .. }
        | AiAction::Resilience { .. } => crate::ai_ops_format::format_ai_ops_human(action, val),
    }
}

fn format_summary(val: &Value, output_lang: Option<&str>) -> String {
    let Ok(summary) = serde_json::from_value::<AiSummaryResult>(val.clone()) else {
        return pretty_fallback(val);
    };
    let mut out = Vec::new();
    match output_lang.map(str::trim).filter(|s| !s.is_empty()) {
        Some(lang) => out.push(format!("AI Summary ({lang})")),
        None => out.push("AI Summary".to_owned()),
    }
    out.push(format!("TL;DR: {}", summary.tldr));
    if !summary.bullet_points.is_empty() {
        out.push(String::new());
        out.push("Key Points:".to_owned());
        for point in summary.bullet_points {
            out.push(format!("  • {point}"));
        }
    }
    out.join("\n")
}

fn format_translation(val: &Value) -> String {
    let Ok(tr) = serde_json::from_value::<AiTranslateResult>(val.clone()) else {
        return pretty_fallback(val);
    };
    let mut out = vec![format!("Translation -> {}", tr.target_language)];
    if !tr.translated_subject.trim().is_empty() {
        out.push(format!("Subject: {}", tr.translated_subject));
    }
    if !tr.translated_body.trim().is_empty() {
        out.push(String::new());
        out.push(tr.translated_body);
    }
    out.join("\n")
}

fn format_todos(val: &Value) -> String {
    let Ok(items) = serde_json::from_value::<Vec<AiTodoItem>>(val.clone()) else {
        return pretty_fallback(val);
    };
    let mut out = vec![format!("Action Items ({})", items.len())];
    if items.is_empty() {
        out.push("  (no action items extracted)".to_owned());
        return out.join("\n");
    }
    for (idx, item) in items.iter().enumerate() {
        let due = item
            .due_hint
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(|d| format!(" (Due: {d})"))
            .unwrap_or_default();
        out.push(format!("  {}. [ ] {}{}", idx + 1, item.task, due));
    }
    out.join("\n")
}

fn format_reply(val: &Value) -> String {
    let Ok(draft) = serde_json::from_value::<AiDraftReplyResult>(val.clone()) else {
        return pretty_fallback(val);
    };
    let mut out = vec![
        "AI Reply Draft".to_owned(),
        format!("Subject: {}", draft.subject),
    ];
    if !draft.body.trim().is_empty() {
        out.push(String::new());
        out.push(draft.body);
    }
    out.join("\n")
}

fn format_classification(val: &Value) -> String {
    let Ok(res) = serde_json::from_value::<AiClassifyMessageResult>(val.clone()) else {
        return pretty_fallback(val);
    };
    [
        "Message Classification".to_owned(),
        format!("Message:  {} — {}", res.message.id.as_str(), res.message.subject),
        format!("Sender:   {}", res.message.from.display_label()),
        format!("Category: [{}]", res.category),
        format!("Reason:   {}", res.reason),
    ]
    .join("\n")
}

fn format_batch_analysis(val: &Value) -> String {
    let Ok(res) = serde_json::from_value::<AiBatchAnalyzeResult>(val.clone()) else {
        return pretty_fallback(val);
    };
    let cached_tag = if res.cached { " | cached" } else { "" };
    let mut out = vec![format!(
        "Batch Intelligence ({} messages | mode: {} | lang: {}{})",
        res.analyzed_count, res.mode, res.output_language, cached_tag
    )];
    if !res.languages_detected.is_empty() {
        out.push(format!("Languages: {}", res.languages_detected.join(", ")));
    }
    out.push(format!("Headline:  {}", res.headline));

    if !res.key_findings.is_empty() {
        out.push(String::new());
        out.push("Key Findings:".to_owned());
        for finding in &res.key_findings {
            out.push(format!("  • {finding}"));
        }
    }

    if !res.comparison_rows.is_empty() {
        out.push(String::new());
        out.push("Cross-Language Comparison:".to_owned());
        let rows: Vec<[String; 6]> = res
            .comparison_rows
            .iter()
            .map(|r| {
                [
                    truncate_chars(r.message_id.as_str(), 18),
                    truncate_chars(&r.sender, 20),
                    r.detected_language.to_ascii_uppercase(),
                    truncate_chars(&r.topic, 24),
                    truncate_chars(&r.key_value, 22),
                    truncate_chars(&r.translated_summary, 48),
                ]
            })
            .collect();
        out.push(format_table(
            ["ID", "Sender", "Lang", "Topic", "Key Value", "Summary"],
            rows,
        ));
    }

    if !res.triage_items.is_empty() {
        out.push(String::new());
        out.push("Triage Recommendations:".to_owned());
        for item in &res.triage_items {
            out.push(format!(
                "  [{}] {:<7} ({}) — {}",
                item.priority.to_ascii_uppercase(),
                item.recommended_action,
                item.message_id.as_str(),
                item.reason
            ));
        }
    }

    out.join("\n")
}

fn format_parse_search(val: &Value) -> String {
    let Ok(res) = serde_json::from_value::<AiParseSearchResult>(val.clone()) else {
        return pretty_fallback(val);
    };
    let mut out = vec![
        "Parsed Search Query".to_owned(),
        format!("Query:       {}", res.structured_query),
        format!("Explanation: {}", res.explanation),
    ];

    let mut chips = Vec::new();
    let p = &res.parsed;
    if !p.from.is_empty() {
        chips.push(format!("from:{}", p.from.join(",")));
    }
    if !p.to.is_empty() {
        chips.push(format!("to:{}", p.to.join(",")));
    }
    if let Some(acct) = p.account.as_deref() {
        chips.push(format!("account:{acct}"));
    }
    if let Some(cat) = p.category {
        chips.push(format!("category:{cat}"));
    }
    if !p.labels.is_empty() {
        chips.push(format!("labels:{}", p.labels.join(",")));
    }
    if let Some(read) = p.is_read {
        chips.push(if read { "is:read" } else { "is:unread" }.to_owned());
    }
    if p.is_starred == Some(true) {
        chips.push("is:starred".to_owned());
    }
    if p.is_vip == Some(true) {
        chips.push("is:vip".to_owned());
    }
    if p.has_attachment == Some(true) {
        chips.push("has:attachment".to_owned());
    }
    if let Some(after) = p.after_date.as_deref() {
        chips.push(format!("after:{after}"));
    }
    if let Some(before) = p.before_date.as_deref() {
        chips.push(format!("before:{before}"));
    }
    if !p.text_terms.is_empty() {
        chips.push(format!("terms:{}", p.text_terms.join(" ")));
    }
    if !chips.is_empty() {
        out.push(format!("Filters:     {}", chips.join("  ")));
    }
    out.join("\n")
}

fn format_telemetry(val: &Value) -> String {
    let Ok(t) = serde_json::from_value::<AiTelemetrySummaryResult>(val.clone()) else {
        return pretty_fallback(val);
    };
    let seeded_tag = if t.is_demo_seeded {
        " [demo seeded]"
    } else {
        ""
    };
    let mut out = vec![
        format!("AI Telemetry Summary{seeded_tag}"),
        format!(
            "Calls:     {} total ({} ok, {} err)",
            t.total_calls, t.success_calls, t.error_calls
        ),
        format!(
            "Protocols: Responses {} | Chat Completions {} | CLI {}",
            t.responses_calls, t.chat_completions_calls, t.cli_calls
        ),
        format!(
            "Tokens:    in {} | out {} | reasoning {}",
            t.total_input_tokens, t.total_output_tokens, t.total_reasoning_tokens
        ),
        format!(
            "Latency:   avg {} ms | p95 {} ms",
            t.avg_latency_ms, t.p95_latency_ms
        ),
    ];

    if !t.by_scenario.is_empty() {
        out.push(String::new());
        out.push("By Scenario:".to_owned());
        let rows: Vec<[String; 5]> = t
            .by_scenario
            .iter()
            .map(|s| {
                [
                    s.scenario.as_str().to_owned(),
                    s.calls.to_string(),
                    s.success_calls.to_string(),
                    s.total_tokens.to_string(),
                    format!("{} ms", s.avg_latency_ms),
                ]
            })
            .collect();
        out.push(format_table(
            ["Scenario", "Calls", "OK", "Tokens", "Avg Latency"],
            rows,
        ));
    }

    if !t.recent_records.is_empty() {
        out.push(String::new());
        out.push(format!("Recent Calls ({}):", t.recent_records.len()));
        let rows: Vec<[String; 6]> = t
            .recent_records
            .iter()
            .map(|r| {
                let status = if r.ok { "OK" } else { "ERR" }.to_owned();
                let tok = r.input_tokens.unwrap_or(0) + r.output_tokens.unwrap_or(0);
                [
                    status,
                    r.scenario.as_str().to_owned(),
                    truncate_chars(&r.model, 24),
                    truncate_chars(&r.protocol, 18),
                    format!("{} ms", r.latency_ms),
                    tok.to_string(),
                ]
            })
            .collect();
        out.push(format_table(
            ["Status", "Scenario", "Model", "Protocol", "Latency", "Tokens"],
            rows,
        ));
    }

    out.join("\n")
}

fn format_table<const N: usize>(headers: [&str; N], rows: Vec<[String; N]>) -> String {
    let mut widths = headers.map(|h| h.chars().count());
    for row in &rows {
        for (i, cell) in row.iter().enumerate() {
            widths[i] = widths[i].max(cell.chars().count());
        }
    }
    let fmt_row = |cells: [&str; N]| -> String {
        cells
            .iter()
            .enumerate()
            .map(|(i, c)| {
                if i + 1 == N {
                    (*c).to_owned()
                } else {
                    let pad = widths[i].saturating_sub(c.chars().count());
                    format!("{c}{}", " ".repeat(pad))
                }
            })
            .collect::<Vec<_>>()
            .join("  ")
    };
    let mut lines = Vec::with_capacity(rows.len() + 1);
    lines.push(fmt_row(headers));
    for row in &rows {
        let refs: [&str; N] = std::array::from_fn(|i| row[i].as_str());
        lines.push(fmt_row(refs));
    }
    lines.join("\n")
}

fn truncate_chars(s: &str, max_chars: usize) -> String {
    let clean = s.replace(['\r', '\n'], " ");
    let trimmed = clean.trim();
    let mut chars = trimmed.chars();
    let prefix: String = chars.by_ref().take(max_chars).collect();
    if chars.next().is_some() && max_chars > 1 {
        let short: String = prefix.chars().take(max_chars - 1).collect();
        format!("{short}…")
    } else {
        prefix
    }
}

fn pretty_fallback(val: &Value) -> String {
    serde_json::to_string_pretty(val).unwrap_or_else(|_| "{}".to_owned())
}
