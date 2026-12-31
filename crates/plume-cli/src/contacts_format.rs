#![forbid(unsafe_code)]

use plume_core::{MessageSummary, SenderPreference, SenderProfile};

/// Formats `plume contacts list` output for human terminal display.
pub fn format_contacts_list_human(items: &[SenderPreference]) -> String {
    if items.is_empty() {
        return "No matching contacts found.".to_owned();
    }
    let rows: Vec<[String; 7]> = items
        .iter()
        .map(|p| {
            [
                p.sender_addr.clone(),
                if p.is_vip == Some(true) { "yes" } else { "no" }.to_owned(),
                p.default_category
                    .map(|c| c.as_str().to_owned())
                    .unwrap_or_else(|| "-".to_owned()),
                opt_bool_label(p.auto_translate),
                p.display_mode.clone().unwrap_or_else(|| "-".to_owned()),
                p.engine.clone().unwrap_or_else(|| "-".to_owned()),
                opt_bool_label(p.force_light_paper),
            ]
        })
        .collect();

    let headers = [
        "ADDRESS",
        "VIP",
        "CATEGORY",
        "TRANSLATE",
        "MODE",
        "ENGINE",
        "LIGHT_PAPER",
    ];
    let mut w = headers.map(str::len);
    for row in &rows {
        for (idx, cell) in row.iter().enumerate() {
            w[idx] = w[idx].max(cell.len());
        }
    }
    let fmt = |c: [&str; 7]| {
        format!(
            "{:<w0$}  {:<w1$}  {:<w2$}  {:<w3$}  {:<w4$}  {:<w5$}  {}",
            c[0],
            c[1],
            c[2],
            c[3],
            c[4],
            c[5],
            c[6],
            w0 = w[0],
            w1 = w[1],
            w2 = w[2],
            w3 = w[3],
            w4 = w[4],
            w5 = w[5],
        )
    };
    let mut lines = vec![fmt(headers)];
    for r in &rows {
        lines.push(fmt([&r[0], &r[1], &r[2], &r[3], &r[4], &r[5], &r[6]]));
    }
    lines.join("\n")
}

/// Formats `plume contacts dossier` output for human terminal display.
pub fn format_sender_dossier_human(profile: &SenderProfile) -> String {
    let header_name = match profile.sender_name.as_deref().map(str::trim) {
        Some(name) if !name.is_empty() => format!("{name} <{}>", profile.sender_addr),
        _ => profile.sender_addr.clone(),
    };
    let mut badges = Vec::new();
    if profile.is_vip {
        badges.push("[VIP]");
    }
    if profile.is_trusted_remote {
        badges.push("[TRUSTED_REMOTE]");
    }
    let badge_suffix = if badges.is_empty() {
        String::new()
    } else {
        format!(" {}", badges.join(" "))
    };

    let mut lines = vec![
        format!("Sender Dossier: {header_name}{badge_suffix}"),
        format!(
            "Messages: {} total ({} unread) | Attachments: {}",
            profile.total_messages, profile.unread_messages, profile.attachment_count
        ),
        format!(
            "Seen: first {} | last {}",
            profile
                .first_seen_ts
                .map(format_utc_ts)
                .unwrap_or_else(|| "-".to_owned()),
            profile
                .last_seen_ts
                .map(format_utc_ts)
                .unwrap_or_else(|| "-".to_owned())
        ),
    ];

    if let Some(pref) = &profile.preference {
        lines.push(format!("Preferences: {}", format_pref_inline(pref)));
    }
    if profile.recent_messages.is_empty() {
        lines.push("Recent Messages: none".to_owned());
    } else {
        lines.push(format!(
            "Recent Messages ({}):",
            profile.recent_messages.len()
        ));
        for (idx, msg) in profile.recent_messages.iter().enumerate() {
            let subject = if msg.subject.trim().is_empty() {
                "(no subject)"
            } else {
                msg.subject.trim()
            };
            lines.push(format!(
                "  [{}] {} {} | {} | id:{}",
                idx + 1,
                format_msg_flags(msg),
                format_utc_ts(msg.date_ts),
                subject,
                msg.id.as_str()
            ));
        }
    }
    lines.join("\n")
}

/// Formats `plume contacts vip` output for human terminal display.
pub fn format_vip_update_human(email: &str, is_vip: bool) -> String {
    if is_vip {
        format!("Marked {email} as VIP.")
    } else {
        format!("Removed VIP status from {email}.")
    }
}

/// Formats `plume contacts prefs` output for human terminal display.
pub fn format_sender_prefs_human(email: &str, pref: Option<&SenderPreference>) -> String {
    let Some(p) = pref else {
        return format!("No preferences configured for {email}.");
    };
    let mut lines = vec![
        format!("Preferences for {}:", p.sender_addr),
        format!(
            "  vip: {}",
            if p.is_vip == Some(true) { "yes" } else { "no" }
        ),
        format!(
            "  category: {}",
            p.default_category.map(|c| c.as_str()).unwrap_or("-")
        ),
        format!("  auto_translate: {}", opt_bool_label(p.auto_translate)),
        format!(
            "  display_mode: {}",
            p.display_mode.as_deref().unwrap_or("-")
        ),
        format!("  engine: {}", p.engine.as_deref().unwrap_or("-")),
        format!("  light_paper: {}", opt_bool_label(p.force_light_paper)),
    ];
    if let Some(unsub_ts) = p.unsubscribed_at_ts {
        lines.push(format!("  unsubscribed_at: {}", format_utc_ts(unsub_ts)));
    }
    if p.updated_at_ts > 0 {
        lines.push(format!("  updated_at: {}", format_utc_ts(p.updated_at_ts)));
    }
    lines.join("\n")
}

/// Formats `plume contacts prefs --clear` output for human terminal display.
pub fn format_prefs_cleared_human(email: &str, deleted: bool) -> String {
    if deleted {
        format!("Cleared preferences for {email}.")
    } else {
        format!("No preferences found for {email} (nothing cleared).")
    }
}

fn opt_bool_label(val: Option<bool>) -> String {
    match val {
        Some(true) => "yes".to_owned(),
        Some(false) => "no".to_owned(),
        None => "-".to_owned(),
    }
}

fn format_pref_inline(p: &SenderPreference) -> String {
    let mut parts = Vec::new();
    if p.is_vip == Some(true) {
        parts.push("vip=yes".to_owned());
    }
    if let Some(cat) = p.default_category {
        parts.push(format!("category={}", cat.as_str()));
    }
    if let Some(at) = p.auto_translate {
        parts.push(format!("auto_translate={at}"));
    }
    if let Some(dm) = &p.display_mode {
        parts.push(format!("display_mode={dm}"));
    }
    if let Some(eng) = &p.engine {
        parts.push(format!("engine={eng}"));
    }
    if let Some(lp) = p.force_light_paper {
        parts.push(format!("light_paper={lp}"));
    }
    if parts.is_empty() {
        "default".to_owned()
    } else {
        parts.join(", ")
    }
}

fn format_msg_flags(msg: &MessageSummary) -> String {
    let mut flags = Vec::new();
    if !msg.is_read {
        flags.push("[UNREAD]");
    }
    if msg.is_starred {
        flags.push("[STAR]");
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
