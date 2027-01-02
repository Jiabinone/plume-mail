#![forbid(unsafe_code)]

use crate::ai_cmd::AiAction;
use crate::ai_ops_cmd::{
    AiAutopilotAction, AiGlossaryAction, AiMemoryAction, AiResilienceAction,
};
use crate::hygiene_format::format_bytes;
use plume_core::AiTestResult;
use plume_protocol::{
    AiAutopilotCandidateStatus, AiAutopilotDryRunResult, AiAutopilotResetLogResult,
    AiAutopilotRunEntry, AiAutopilotRunNowResult, AiAutopilotStatusResult, AiResetCircuitResult,
    AiResilienceStatusResult, TranslationGlossaryDeleteResult, TranslationGlossaryListResult,
    TranslationGlossaryMatchPreviewResult, TranslationGlossaryRecord,
    TranslationGlossaryUpsertResult, TranslationMemoryListResult, TranslationMemoryMutationResult,
    TranslationMemorySummaryResult,
};
use serde_json::Value;

/// Print formatted human-readable output for `plume ai <glossary|memory|autopilot|resilience>`.
pub fn print_ai_ops_human(action: &AiAction, val: &Value) {
    println!("{}", format_ai_ops_human(action, val));
}

/// Format RPC results for `plume ai <glossary|memory|autopilot|resilience>` into terminal text.
pub fn format_ai_ops_human(action: &AiAction, val: &Value) -> String {
    match action {
        AiAction::Glossary { action } => format_glossary(action, val),
        AiAction::Memory { action } => format_memory(action, val),
        AiAction::Autopilot { action } => format_autopilot(action, val),
        AiAction::Resilience { action } => format_resilience(action, val),
        _ => pretty_fallback(val),
    }
}

fn format_glossary(action: &AiGlossaryAction, val: &Value) -> String {
    match action {
        AiGlossaryAction::List { .. } => {
            let Ok(res) = serde_json::from_value::<TranslationGlossaryListResult>(val.clone())
            else {
                return pretty_fallback(val);
            };
            let demo = if res.is_demo_seeded { " [demo seeded]" } else { "" };
            let mut out = vec![format!(
                "Translation Glossary ({} total, {} enabled){demo}",
                res.entries.len(),
                res.enabled_count
            )];
            append_glossary_table(&mut out, &res.entries, "  (no glossary rules found)");
            out.join("\n")
        }
        AiGlossaryAction::Upsert { .. } => {
            let Ok(res) = serde_json::from_value::<TranslationGlossaryUpsertResult>(val.clone())
            else {
                return pretty_fallback(val);
            };
            let mut out = vec![format!(
                "Glossary Updated (upserted {}, total {})",
                res.upserted_count, res.total_count
            )];
            append_glossary_table(&mut out, &res.entries, "  (no glossary rules)");
            out.join("\n")
        }
        AiGlossaryAction::Delete { .. } => {
            let Ok(res) = serde_json::from_value::<TranslationGlossaryDeleteResult>(val.clone())
            else {
                return pretty_fallback(val);
            };
            format!("Glossary Delete: removed {} rule(s)", res.deleted_count)
        }
        AiGlossaryAction::MatchPreview { .. } => {
            let Ok(res) =
                serde_json::from_value::<TranslationGlossaryMatchPreviewResult>(val.clone())
            else {
                return pretty_fallback(val);
            };
            let demo = if res.is_demo_seeded { " [demo seeded]" } else { "" };
            let mut out = vec![
                format!("Glossary Match Preview{demo}"),
                format!(
                    "Matched: {} | Enabled in Store: {} | Effective Injections: {}",
                    res.matched_entries.len(),
                    res.total_enabled_in_store,
                    res.effective_injection_count
                ),
            ];
            append_glossary_table(
                &mut out,
                &res.matched_entries,
                "  (no literal matches; top active rules auto-inject up to cap)",
            );
            out.join("\n")
        }
    }
}

fn append_glossary_table(
    out: &mut Vec<String>,
    entries: &[TranslationGlossaryRecord],
    empty_msg: &str,
) {
    if entries.is_empty() {
        out.push(empty_msg.to_owned());
        return;
    }
    out.push(String::new());
    let rows = entries
        .iter()
        .map(|e| {
            let target = if e.preserve_original || e.target_term.trim().is_empty() {
                "[preserve]".to_owned()
            } else {
                truncate_chars(&e.target_term, 24)
            };
            [
                truncate_chars(&e.id, 24),
                truncate_chars(&e.source_term, 22),
                target,
                truncate_chars(&e.domain, 14),
                if e.is_enabled { "enabled" } else { "disabled" }.to_owned(),
                truncate_chars(&e.note, 34),
            ]
        })
        .collect();
    out.push(format_table(
        ["ID", "Source", "Target / Mode", "Domain", "State", "Note"],
        rows,
    ));
}

fn format_memory(action: &AiMemoryAction, val: &Value) -> String {
    match action {
        AiMemoryAction::Summary => {
            let Ok(res) = serde_json::from_value::<TranslationMemorySummaryResult>(val.clone())
            else {
                return pretty_fallback(val);
            };
            let demo = if res.is_demo_seeded { " [demo seeded]" } else { "" };
            let mut out = vec![
                format!("Translation Memory Summary{demo}"),
                format!(
                    "Entries: {} | Storage: {}",
                    res.total_entries,
                    format_bytes(res.total_bytes)
                ),
            ];
            if res.oldest_created_at_ts.is_some() || res.newest_created_at_ts.is_some() {
                let oldest = res.oldest_created_at_ts.map(format_utc_ts).unwrap_or_else(|| "—".to_owned());
                let newest = res.newest_created_at_ts.map(format_utc_ts).unwrap_or_else(|| "—".to_owned());
                out.push(format!("Window:  {oldest} -> {newest}"));
            }
            if !res.by_kind.is_empty() {
                out.push("\nBy Kind:".to_owned());
                let rows = res
                    .by_kind
                    .iter()
                    .map(|k| [k.kind.clone(), k.count.to_string(), format_bytes(k.total_bytes)])
                    .collect();
                out.push(format_table(["Kind", "Entries", "Size"], rows));
            }
            if !res.by_target_language.is_empty() {
                out.push("\nBy Target Language:".to_owned());
                let rows = res
                    .by_target_language
                    .iter()
                    .map(|l| [l.target_language.clone(), l.count.to_string(), format_bytes(l.total_bytes)])
                    .collect();
                out.push(format_table(["Language", "Entries", "Size"], rows));
            }
            if !res.sender_overrides.is_empty() {
                out.push("\nSender Overrides:".to_owned());
                let rows = res
                    .sender_overrides
                    .iter()
                    .map(|o| {
                        let auto = o.auto_translate.map(yes_no).unwrap_or("default").to_owned();
                        [
                            truncate_chars(&o.sender_addr, 30),
                            auto,
                            o.display_mode.clone().unwrap_or_else(|| "default".to_owned()),
                            o.engine.clone().unwrap_or_else(|| "default".to_owned()),
                        ]
                    })
                    .collect();
                out.push(format_table(["Sender", "Auto", "Display", "Engine"], rows));
            }
            out.join("\n")
        }
        AiMemoryAction::List { .. } => {
            let Ok(res) = serde_json::from_value::<TranslationMemoryListResult>(val.clone()) else {
                return pretty_fallback(val);
            };
            let demo = if res.is_demo_seeded { " [demo seeded]" } else { "" };
            let mut out = vec![format!(
                "Translation Memory Entries ({} shown of {} matched){demo}",
                res.entries.len(),
                res.total_matched
            )];
            if res.entries.is_empty() {
                out.push("  (no translation memory entries matched)".to_owned());
                return out.join("\n");
            }
            out.push(String::new());
            let rows = res
                .entries
                .iter()
                .map(|e| {
                    [
                        truncate_chars(&e.cache_key, 34),
                        e.kind.clone(),
                        e.target_language.clone(),
                        format_bytes(e.byte_size),
                        truncate_chars(&e.subject_preview, 40),
                    ]
                })
                .collect();
            out.push(format_table(
                ["Cache Key", "Kind", "Lang", "Size", "Subject Preview"],
                rows,
            ));
            out.join("\n")
        }
        AiMemoryAction::Delete { .. } => format_memory_mutation("Delete", val),
        AiMemoryAction::Purge { .. } => format_memory_mutation("Purge", val),
    }
}

fn format_memory_mutation(label: &str, val: &Value) -> String {
    let Ok(res) = serde_json::from_value::<TranslationMemoryMutationResult>(val.clone()) else {
        return pretty_fallback(val);
    };
    format!(
        "Translation Memory {label}: deleted {} entry/entries, reclaimed {}",
        res.deleted_count,
        format_bytes(res.reclaimed_bytes)
    )
}

fn format_autopilot(action: &AiAutopilotAction, val: &Value) -> String {
    match action {
        AiAutopilotAction::Status => {
            let Ok(res) = serde_json::from_value::<AiAutopilotStatusResult>(val.clone()) else {
                return pretty_fallback(val);
            };
            format_autopilot_status(&res)
        }
        AiAutopilotAction::DryRun => {
            let Ok(res) = serde_json::from_value::<AiAutopilotDryRunResult>(val.clone()) else {
                return pretty_fallback(val);
            };
            let demo = if res.is_demo { " [demo]" } else { "" };
            let mut out = vec![
                format!("AI Autopilot Dry-Run{demo}"),
                format!(
                    "Eligible: {} of {} candidate(s) | Est. Tokens: {} | Budget Remaining: {}/{} calls, {}/{} tokens",
                    res.eligible_count,
                    res.candidates.len(),
                    res.estimated_total_tokens,
                    res.budget.remaining_calls,
                    res.budget.daily_call_cap,
                    res.budget.remaining_tokens,
                    res.budget.daily_token_cap
                ),
            ];
            if res.candidates.is_empty() {
                out.push("  (no inbox candidates)".to_owned());
                return out.join("\n");
            }
            out.push(String::new());
            let rows = res
                .candidates
                .iter()
                .map(|c| {
                    [
                        truncate_chars(&c.message_id, 18),
                        candidate_status_label(c.status).to_owned(),
                        format!("{}->{}", c.detected_language, c.target_language),
                        c.estimated_tokens.to_string(),
                        truncate_chars(&c.sender_domain, 20),
                        truncate_chars(&c.reason, 38),
                    ]
                })
                .collect();
            out.push(format_table(
                ["Message", "Status", "Lang", "Est.Tok", "Domain", "Reason"],
                rows,
            ));
            out.join("\n")
        }
        AiAutopilotAction::RunNow { .. } => {
            let Ok(res) = serde_json::from_value::<AiAutopilotRunNowResult>(val.clone()) else {
                return pretty_fallback(val);
            };
            let mut out = vec![
                "AI Autopilot Run Complete".to_owned(),
                format!(
                    "Processed: {} (warmed {}, classified {}, skipped {}) | Budget Capped: {}",
                    res.processed_count,
                    res.warmed_count,
                    res.classified_count,
                    res.skipped_count,
                    yes_no(res.budget_capped)
                ),
                format!(
                    "Budget:    Calls {}/{} | Tokens {}/{}",
                    res.status.budget.calls_today,
                    res.status.budget.daily_call_cap,
                    res.status.budget.tokens_today,
                    res.status.budget.daily_token_cap
                ),
            ];
            append_autopilot_runs(&mut out, &res.entries);
            out.join("\n")
        }
        AiAutopilotAction::ResetLog => {
            let Ok(res) = serde_json::from_value::<AiAutopilotResetLogResult>(val.clone()) else {
                return pretty_fallback(val);
            };
            format!(
                "AI Autopilot Log Reset: cleared {} entry/entries\n\n{}",
                res.cleared_count,
                format_autopilot_status(&res.status)
            )
        }
    }
}

fn format_autopilot_status(res: &AiAutopilotStatusResult) -> String {
    let demo = if res.is_demo { " [demo]" } else { "" };
    let mut out = vec![
        format!("AI Autopilot Status{demo}"),
        format!(
            "Config:    enabled={} | pretranslate={} | auto_classify={} | vip_primary_only={} | max_per_tick={}",
            yes_no(res.config.enabled),
            yes_no(res.config.pretranslate_foreign),
            yes_no(res.config.auto_classify_inbox),
            yes_no(res.config.vip_and_primary_only),
            res.config.max_per_tick
        ),
        format!(
            "Budget:    Calls {}/{} (rem {}) | Tokens {}/{} (rem {}) | Exhausted: {}",
            res.budget.calls_today,
            res.budget.daily_call_cap,
            res.budget.remaining_calls,
            res.budget.tokens_today,
            res.budget.daily_token_cap,
            res.budget.remaining_tokens,
            yes_no(res.budget.budget_exhausted)
        ),
        format!(
            "Activity:  pending {} | warmed_today {} | privacy_skipped {} | last_run {}",
            res.pending_candidate_count,
            res.warmed_today,
            res.skipped_privacy_today,
            res.last_run_ts.map(format_utc_ts).unwrap_or_else(|| "never".to_owned())
        ),
    ];
    if !res.config.excluded_sender_domains.is_empty() {
        out.push(format!("Excluded:  {}", res.config.excluded_sender_domains.join(", ")));
    }
    append_autopilot_runs(&mut out, &res.recent_runs);
    out.join("\n")
}

fn append_autopilot_runs(out: &mut Vec<String>, runs: &[AiAutopilotRunEntry]) {
    if runs.is_empty() {
        return;
    }
    out.push(format!("\nRecent Runs ({}):", runs.len()));
    let rows = runs
        .iter()
        .map(|r| {
            [
                r.outcome.clone(),
                r.action.clone(),
                truncate_chars(&r.message_id, 16),
                format!("{}->{}", r.detected_language, r.target_language),
                r.tokens_used.to_string(),
                format!("{} ms", r.latency_ms),
                truncate_chars(&r.reason, 36),
            ]
        })
        .collect();
    out.push(format_table(
        ["Outcome", "Action", "Message", "Lang", "Tokens", "Latency", "Reason"],
        rows,
    ));
}

fn format_resilience(action: &AiResilienceAction, val: &Value) -> String {
    match action {
        AiResilienceAction::Status => {
            let Ok(res) = serde_json::from_value::<AiResilienceStatusResult>(val.clone()) else {
                return pretty_fallback(val);
            };
            format_resilience_status(&res)
        }
        AiResilienceAction::TestFallback { .. } => {
            let Ok(res) = serde_json::from_value::<AiTestResult>(val.clone()) else {
                return pretty_fallback(val);
            };
            let status = if res.ok { "PASS" } else { "FAIL" };
            let proto = res.protocol_used.as_deref().unwrap_or("none");
            format!(
                "AI Fallback Probe\nStatus:   {status} | Protocol: {proto} | Latency: {} ms\nMessage:  {}",
                res.latency_ms, res.message
            )
        }
        AiResilienceAction::ResetCircuit => {
            let Ok(res) = serde_json::from_value::<AiResetCircuitResult>(val.clone()) else {
                return pretty_fallback(val);
            };
            format!(
                "Circuit Breaker Reset: {}\n\n{}",
                yes_no(res.reset),
                format_resilience_status(&res.status)
            )
        }
    }
}

fn format_resilience_status(res: &AiResilienceStatusResult) -> String {
    let demo = if res.is_demo_seeded { " [demo seeded]" } else { "" };
    let mut out = vec![
        format!("AI Resilience & Circuit Breaker{demo}"),
        format!(
            "Circuit:   {} | Failures: {}/{} | Cooldown: {}s / {}s",
            res.circuit_state.to_ascii_uppercase(),
            res.consecutive_failures,
            res.failure_threshold,
            res.cooldown_remaining_secs,
            res.cooldown_secs
        ),
        format!(
            "Counters:  retries {} (max {}) | failovers {} | primary_failures {}",
            res.total_retries, res.max_retries, res.total_failovers, res.total_primary_failures
        ),
        format!(
            "Fallback:  enabled={} | configured={} | target={}",
            yes_no(res.fallback_enabled),
            yes_no(res.fallback_configured),
            res.fallback_target
        ),
    ];
    if let Some(err) = res.last_error.as_deref().filter(|s| !s.trim().is_empty()) {
        out.push(format!("Last Err:  {err}"));
    }
    if let Some(ts) = res.last_failover_ts {
        out.push(format!("Failover:  {}", format_utc_ts(ts)));
    }
    if !res.recent_events.is_empty() {
        out.push(format!("\nRecent Events ({}):", res.recent_events.len()));
        let rows = res
            .recent_events
            .iter()
            .map(|ev| {
                [
                    ev.kind.clone(),
                    truncate_chars(&ev.target, 22),
                    format!("{} ms", ev.latency_ms),
                    truncate_chars(&ev.detail, 52),
                ]
            })
            .collect();
        out.push(format_table(["Kind", "Target", "Latency", "Detail"], rows));
    }
    out.join("\n")
}

fn candidate_status_label(status: AiAutopilotCandidateStatus) -> &'static str {
    match status {
        AiAutopilotCandidateStatus::EligibleTranslate => "eligible_translate",
        AiAutopilotCandidateStatus::EligibleClassify => "eligible_classify",
        AiAutopilotCandidateStatus::SkippedCached => "skipped_cached",
        AiAutopilotCandidateStatus::SkippedSameLanguage => "skipped_same_lang",
        AiAutopilotCandidateStatus::SkippedExcludedDomain => "skipped_privacy",
        AiAutopilotCandidateStatus::SkippedBudgetCap => "skipped_budget",
    }
}

fn yes_no(b: bool) -> &'static str {
    if b { "yes" } else { "no" }
}

fn format_utc_ts(ts: i64) -> String {
    match time::OffsetDateTime::from_unix_timestamp(ts) {
        Ok(dt) => format!(
            "{:04}-{:02}-{:02} {:02}:{:02} UTC",
            dt.year(),
            u8::from(dt.month()),
            dt.day(),
            dt.hour(),
            dt.minute()
        ),
        Err(_) => ts.to_string(),
    }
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
                    format!("{c}{}", " ".repeat(widths[i].saturating_sub(c.chars().count())))
                }
            })
            .collect::<Vec<_>>()
            .join("  ")
    };
    let mut lines = Vec::with_capacity(rows.len() + 1);
    lines.push(fmt_row(headers));
    for row in &rows {
        lines.push(fmt_row(std::array::from_fn(|i| row[i].as_str())));
    }
    lines.join("\n")
}

fn truncate_chars(s: &str, max_chars: usize) -> String {
    let clean = s.replace(['\r', '\n'], " ");
    let mut chars = clean.trim().chars();
    let prefix: String = chars.by_ref().take(max_chars).collect();
    if chars.next().is_some() && max_chars > 1 {
        format!("{}…", prefix.chars().take(max_chars - 1).collect::<String>())
    } else {
        prefix
    }
}

fn pretty_fallback(val: &Value) -> String {
    serde_json::to_string_pretty(val).unwrap_or_else(|_| "{}".to_owned())
}
