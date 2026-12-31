use plume_core::{
    MailLabel, MailRule, MessageSummary, RuleAction, RuleActionKind, RuleMatchMode, RuleRunResult,
};
use plume_protocol::InboxInsightsReport;

use super::RulesBatchRunSummary;

/// Formats a `messages.thread` result into a chronological terminal timeline.
pub fn format_thread_human(messages: &[MessageSummary]) -> String {
    if messages.is_empty() {
        return "Thread is empty (0 messages).".to_owned();
    }
    let subject = messages
        .iter()
        .map(|m| m.subject.trim())
        .find(|s| !s.is_empty())
        .unwrap_or("(no subject)");
    let muted_tag = if messages.iter().any(|m| m.is_muted) {
        " [MUTED]"
    } else {
        ""
    };

    let mut lines = vec![format!(
        "Thread: {subject} ({} message(s)){muted_tag}",
        messages.len()
    )];
    for (idx, msg) in messages.iter().enumerate() {
        let flags_str = format_message_flags(msg);
        let sender = format_sender(msg.from.name.as_deref(), &msg.from.address);
        let date = format_utc_ts(msg.date_ts);
        let sid = short_id(msg.id.as_str());
        lines.push(format!(
            "[{}] {} {} | {} | id:{}",
            idx + 1,
            flags_str,
            sender,
            date,
            sid
        ));
        if !msg.labels.is_empty() {
            let lbls = msg
                .labels
                .iter()
                .map(|l| format!("{} ({})", l.name, l.color))
                .collect::<Vec<_>>()
                .join(", ");
            lines.push(format!("    labels: {lbls}"));
        }
        let snippet = truncate_single_line(&msg.snippet, 90);
        if !snippet.is_empty() {
            lines.push(format!("    {snippet}"));
        }
    }
    lines.join("\n")
}

/// Formats a `labels.list` result for human-readable output.
pub fn format_labels_list_human(labels: &[MailLabel]) -> String {
    if labels.is_empty() {
        return "No custom labels.".to_owned();
    }
    let mut lines = vec![format!("Labels ({}):", labels.len())];
    for lbl in labels {
        lines.push(format!(
            "  - {} (id: {}, color: {}, messages: {})",
            lbl.name, lbl.id, lbl.color, lbl.message_count
        ));
    }
    lines.join("\n")
}

/// Formats a `labels.upsert` result for human-readable output.
pub fn format_label_created_human(label: &MailLabel) -> String {
    format!(
        "Created label \"{}\" (id: {}, color: {})",
        label.name, label.id, label.color
    )
}

/// Formats a `labels.delete` result for human-readable output.
pub fn format_label_deleted_human(label_id: &str, deleted: bool) -> String {
    if deleted {
        format!("Deleted label {label_id}.")
    } else {
        format!("Label {label_id} not found (not deleted).")
    }
}

/// Formats a `messages.set_labels` result for human-readable output.
pub fn format_labels_set_human(message_id: &str, labels: &[MailLabel], cleared: bool) -> String {
    if labels.is_empty() {
        let verb = if cleared { "Cleared all" } else { "Cleared" };
        return format!("{verb} labels on message {message_id}.");
    }
    let joined = labels
        .iter()
        .map(|l| format!("{} ({})", l.name, l.id))
        .collect::<Vec<_>>()
        .join(", ");
    format!(
        "Updated labels on message {message_id} ({}): {joined}",
        labels.len()
    )
}

/// Formats a `rules.list` result for human-readable output.
pub fn format_rules_list_human(rules: &[MailRule]) -> String {
    if rules.is_empty() {
        return "No mail rules configured.".to_owned();
    }
    let mut lines = vec![format!("Mail Rules ({}):", rules.len())];
    for rule in rules {
        let state = if rule.enabled { "[ON]" } else { "[OFF]" };
        let scope = rule
            .account_id
            .as_ref()
            .map(|a| a.as_str())
            .unwrap_or("all");
        let mode = match rule.match_mode {
            RuleMatchMode::All => "all",
            RuleMatchMode::Any => "any",
        };
        lines.push(format!(
            "  {state} {} (id: {}, scope: {scope}, match: {mode}, {} cond(s), hits: {})",
            rule.name,
            rule.id,
            rule.conditions.len(),
            rule.hit_count
        ));
        lines.push(format!(
            "      actions: {}",
            format_rule_actions(&rule.actions)
        ));
    }
    lines.join("\n")
}

/// Formats a single `rules.run` result for human-readable output.
pub fn format_rule_run_human(rule_id: &str, res: &RuleRunResult) -> String {
    let updated = res.affected_message_ids.len();
    let mut lines = vec![format!(
        "Rule {rule_id}: matched {} message(s), updated {updated} message(s).",
        res.matched_count
    )];
    if !res.affected_account_ids.is_empty() {
        let accts = res
            .affected_account_ids
            .iter()
            .map(|a| a.as_str())
            .collect::<Vec<_>>()
            .join(", ");
        lines.push(format!("  Affected accounts: {accts}"));
    }
    lines.join("\n")
}

/// Formats an aggregated `plume rules run` batch result for human-readable output.
pub fn format_rules_batch_run_human(summary: &RulesBatchRunSummary) -> String {
    if summary.rules_executed == 0 {
        return match &summary.account_id {
            Some(acct) => format!("No enabled rules matched account scope '{acct}'."),
            None => "No enabled rules to run.".to_owned(),
        };
    }
    let mut lines = vec![format!(
        "Executed {} enabled rule(s): matched {} match(es), updated {} unique message(s).",
        summary.rules_executed, summary.total_matched, summary.total_updated
    )];
    for run in &summary.runs {
        lines.push(format!(
            "  - {} ({}): matched {}, updated {}",
            run.rule_name, run.rule_id, run.matched_count, run.updated_count
        ));
    }
    lines.join("\n")
}

/// Formats an `inbox.insights` report for human-readable output.
pub fn format_insights_human(report: &InboxInsightsReport) -> String {
    let scope = report
        .account_id
        .as_ref()
        .map(|a| a.as_str())
        .unwrap_or("all accounts");
    let ov = &report.overview;
    let peak = match ov.peak_hour_utc {
        Some(h) => format!(" | Peak Hour: {h:02}:00 UTC"),
        None => String::new(),
    };
    let mut lines = vec![
        format!(
            "Inbox Insights (last {} days, scope: {scope})",
            ov.window_days
        ),
        format!(
            "  Received: {} ({:.1}/day) | Read Rate: {:.1}%{peak}",
            ov.total_received, ov.avg_per_day, ov.read_rate_pct
        ),
        format!(
            "  Unread: {} | Needs Reply: {} | Starred: {}",
            ov.unread_count, ov.needs_reply_count, ov.starred_count
        ),
    ];
    if !report.categories.is_empty() {
        lines.push("Categories:".to_owned());
        for item in &report.categories {
            lines.push(format!(
                "  - {}: {} ({:.1}%)",
                item.category, item.count, item.share_pct
            ));
        }
    }
    if !report.top_senders.is_empty() {
        lines.push("Top Senders:".to_owned());
        for (idx, sender) in report.top_senders.iter().enumerate() {
            let label = format_sender(sender.sender_name.as_deref(), &sender.sender_addr);
            lines.push(format!(
                "  {}. {label} — {} msg(s) ({} unread, {:.1}% read)",
                idx + 1,
                sender.total_count,
                sender.unread_count,
                sender.read_rate_pct
            ));
        }
    }
    if ov.total_received == 0 && report.categories.is_empty() && report.top_senders.is_empty() {
        lines.push("  No inbox activity recorded in this window.".to_owned());
    }
    lines.join("\n")
}

fn format_message_flags(msg: &MessageSummary) -> String {
    let mut flags = Vec::new();
    if !msg.is_read {
        flags.push("[UNREAD]");
    }
    if msg.is_starred {
        flags.push("[STAR]");
    }
    if msg.is_draft {
        flags.push("[DRAFT]");
    }
    if msg.needs_reply {
        flags.push("[NEEDS_REPLY]");
    }
    if msg.has_attachments {
        flags.push("[ATT]");
    }
    if flags.is_empty() {
        "[READ]".to_owned()
    } else {
        flags.concat()
    }
}

fn format_rule_actions(actions: &[RuleAction]) -> String {
    if actions.is_empty() {
        return "none".to_owned();
    }
    actions
        .iter()
        .map(|a| match a.kind {
            RuleActionKind::MarkRead => "mark_read".to_owned(),
            RuleActionKind::Star => "star".to_owned(),
            RuleActionKind::Archive => "archive".to_owned(),
            RuleActionKind::MoveToFolder => {
                format!("move_to_folder({})", a.value.as_deref().unwrap_or(""))
            }
            RuleActionKind::SetCategory => {
                format!("set_category({})", a.value.as_deref().unwrap_or(""))
            }
            RuleActionKind::MarkNeedsReply => {
                format!("mark_needs_reply({})", a.value.as_deref().unwrap_or("true"))
            }
        })
        .collect::<Vec<_>>()
        .join(", ")
}

fn format_sender(name: Option<&str>, address: &str) -> String {
    match name.map(str::trim).filter(|s| !s.is_empty()) {
        Some(n) => format!("{n} <{address}>"),
        None => address.to_owned(),
    }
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

fn short_id(id: &str) -> String {
    const MAX_CHARS: usize = 20;
    if id.chars().count() <= MAX_CHARS {
        id.to_owned()
    } else {
        let prefix: String = id.chars().take(MAX_CHARS - 3).collect();
        format!("{prefix}...")
    }
}

fn truncate_single_line(raw: &str, max_chars: usize) -> String {
    let collapsed: String = raw.split_whitespace().collect::<Vec<_>>().join(" ");
    if collapsed.chars().count() <= max_chars {
        collapsed
    } else {
        let prefix: String = collapsed
            .chars()
            .take(max_chars.saturating_sub(3))
            .collect();
        format!("{prefix}...")
    }
}
