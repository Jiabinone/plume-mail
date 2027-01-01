#![forbid(unsafe_code)]

use serde_json::Value;

/// Formats byte count into human-readable units.
pub fn format_bytes(bytes: u64) -> String {
    let b = bytes as f64;
    if bytes >= 1024 * 1024 * 1024 {
        format!("{:.2} GB", b / (1024.0 * 1024.0 * 1024.0))
    } else if bytes >= 1024 * 1024 {
        format!("{:.2} MB", b / (1024.0 * 1024.0))
    } else if bytes >= 1024 {
        format!("{:.1} KB", b / 1024.0)
    } else {
        format!("{bytes} B")
    }
}

fn format_utc_datetime(ts: i64) -> String {
    match time::OffsetDateTime::from_unix_timestamp(ts) {
        Ok(dt) => format!(
            "{:04}-{:02}-{:02} {:02}:{:02}:{:02} UTC",
            dt.year(),
            u8::from(dt.month()),
            dt.day(),
            dt.hour(),
            dt.minute(),
            dt.second()
        ),
        Err(_) => ts.to_string(),
    }
}

fn format_table<const N: usize>(headers: [&str; N], rows: Vec<[String; N]>) -> String {
    let mut widths = headers.map(str::len);
    for row in &rows {
        for (i, cell) in row.iter().enumerate() {
            widths[i] = widths[i].max(cell.len());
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
                    format!("{c:<w$}", w = widths[i])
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

fn str_or_dash(val: &Value, key: &str) -> String {
    val.get(key)
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("-")
        .to_owned()
}

fn u64_at(val: &Value, key: &str) -> u64 {
    val.get(key).and_then(Value::as_u64).unwrap_or(0)
}

fn ts_or(val: &Value, key: &str, fallback: &str) -> String {
    val.get(key)
        .and_then(Value::as_i64)
        .map(format_utc_datetime)
        .unwrap_or_else(|| fallback.to_owned())
}

fn items_from<'a>(val: &'a Value, key: &str) -> &'a [Value] {
    val.get(key)
        .and_then(Value::as_array)
        .or_else(|| val.as_array())
        .map(Vec::as_slice)
        .unwrap_or(&[])
}

/// Formats `storage.space_hogs` response for terminal display.
pub fn format_space_hogs_human(val: &Value) -> String {
    let msgs = items_from(val, "top_messages");
    let senders = items_from(val, "top_senders");
    let reclaimable = u64_at(val, "total_reclaimable_bytes");
    if msgs.is_empty() && senders.is_empty() {
        return "No cached messages or attachments contributing to storage footprint.".to_owned();
    }
    let mut sections = vec![format!(
        "Total Reclaimable Cache: {}",
        format_bytes(reclaimable)
    )];
    if !msgs.is_empty() {
        let rows = msgs
            .iter()
            .map(|m| {
                [
                    str_or_dash(m, "message_id"),
                    str_or_dash(m, "account_id"),
                    format_bytes(u64_at(m, "total_bytes")),
                    format_bytes(u64_at(m, "body_bytes")),
                    format!(
                        "{} ({})",
                        format_bytes(u64_at(m, "attachment_bytes")),
                        u64_at(m, "attachment_count")
                    ),
                    str_or_dash(m, "from_address"),
                    str_or_dash(m, "subject"),
                ]
            })
            .collect();
        sections.push(format!(
            "Top Messages:\n{}",
            format_table(
                [
                    "MESSAGE ID",
                    "ACCOUNT",
                    "TOTAL",
                    "BODY",
                    "ATTACHMENTS",
                    "FROM",
                    "SUBJECT"
                ],
                rows
            )
        ));
    }
    if !senders.is_empty() {
        let rows = senders
            .iter()
            .map(|s| {
                [
                    str_or_dash(s, "sender_address"),
                    u64_at(s, "message_count").to_string(),
                    u64_at(s, "attachment_count").to_string(),
                    format_bytes(u64_at(s, "total_bytes")),
                ]
            })
            .collect();
        sections.push(format!(
            "Top Senders:\n{}",
            format_table(["SENDER", "MESSAGES", "ATTACHMENTS", "TOTAL"], rows)
        ));
    }
    sections.join("\n\n")
}

/// Formats `storage.evict_message_cache` response for terminal display.
pub fn format_evict_cache_human(val: &Value) -> String {
    format!(
        "Evicted cache for {} message(s): reclaimed {} body + {} attachments (metadata preserved).",
        u64_at(val, "evicted_messages"),
        format_bytes(u64_at(val, "reclaimed_body_bytes")),
        format_bytes(u64_at(val, "reclaimed_attachment_bytes")),
    )
}

/// Formats `storage.scan_duplicates` response for terminal display.
pub fn format_scan_duplicates_human(val: &Value) -> String {
    let groups = items_from(val, "groups");
    if groups.is_empty() {
        return "No duplicate messages found.".to_owned();
    }
    let header = format!(
        "Duplicate Scan: {} group(s), {} redundant copy(ies), reclaimable {}",
        u64_at(val, "total_groups"),
        u64_at(val, "total_redundant_copies"),
        format_bytes(u64_at(val, "total_reclaimable_bytes")),
    );
    let rows = groups
        .iter()
        .map(|g| {
            let keep_id = g
                .get("keep_copy")
                .map_or_else(|| "-".to_owned(), |c| str_or_dash(c, "message_id"));
            let redundant = g
                .get("redundant_copies")
                .and_then(Value::as_array)
                .map(|a| {
                    a.iter()
                        .filter_map(|c| c.get("message_id").and_then(Value::as_str))
                        .collect::<Vec<_>>()
                        .join(",")
                })
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| "-".to_owned());
            [
                keep_id,
                redundant,
                format_bytes(u64_at(g, "reclaimable_bytes")),
                str_or_dash(g, "from_addr"),
                str_or_dash(g, "subject"),
            ]
        })
        .collect();
    format!(
        "{header}\n{}",
        format_table(
            ["KEEP ID", "REDUNDANT IDS", "RECLAIMABLE", "FROM", "SUBJECT"],
            rows
        )
    )
}

/// Formats `storage.cleanup_duplicates` response for terminal display.
pub fn format_cleanup_duplicates_human(val: &Value) -> String {
    format!(
        "Removed {} duplicate copy(ies), skipped {} last-copy safeguard(s), reclaimed {}.",
        u64_at(val, "removed_count"),
        u64_at(val, "skipped_last_copy_count"),
        format_bytes(u64_at(val, "reclaimed_bytes")),
    )
}

/// Formats `storage.prune_cache` response for terminal display.
pub fn format_prune_cache_human(val: &Value) -> String {
    format!(
        "Pruned {} attachment file(s) ({}), cleared {} AI cache entry(ies) ({}), total reclaimed {}.",
        u64_at(val, "pruned_attachments"),
        format_bytes(u64_at(val, "reclaimed_attachment_bytes")),
        u64_at(val, "cleared_ai_entries"),
        format_bytes(u64_at(val, "reclaimed_ai_bytes")),
        format_bytes(u64_at(val, "total_reclaimed_bytes")),
    )
}

/// Formats `storage.vacuum` response for terminal display.
pub fn format_vacuum_human(val: &Value) -> String {
    format!(
        "SQLite VACUUM complete: {} -> {} (reclaimed {}).",
        format_bytes(u64_at(val, "before_bytes")),
        format_bytes(u64_at(val, "after_bytes")),
        format_bytes(u64_at(val, "reclaimed_bytes")),
    )
}

/// Formats `outbox.list` response for terminal display.
pub fn format_outbox_list_human(val: &Value) -> String {
    let items = items_from(val, "items");
    if items.is_empty() {
        return "Outbox is empty.".to_owned();
    }
    let rows = items
        .iter()
        .map(|item| {
            [
                str_or_dash(item, "id"),
                str_or_dash(item, "status"),
                str_or_dash(item, "account_id"),
                u64_at(item, "attempts").to_string(),
                format_recipients(item.get("to")),
                str_or_dash(item, "subject"),
                str_or_dash(item, "last_error"),
            ]
        })
        .collect();
    format_table(
        [
            "ID",
            "STATUS",
            "ACCOUNT",
            "ATTEMPTS",
            "TO",
            "SUBJECT",
            "LAST ERROR",
        ],
        rows,
    )
}

/// Formats `outbox.get_request` response for terminal display.
pub fn format_outbox_inspect_human(val: &Value) -> String {
    let item = val.get("item").unwrap_or(val);
    let req = val.get("request").unwrap_or(&Value::Null);
    let to_list = format_recipients(req.get("to").or_else(|| item.get("to")));
    let cc_list = format_recipients(req.get("cc"));
    let att_count = req
        .get("attachments")
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    let body_chars = req
        .get("text_body")
        .and_then(Value::as_str)
        .map_or(0, |s| s.chars().count());
    format!(
        "Outbox ID: {}\nStatus: {}\nAccount: {}\nAttempts: {}\nCreated: {}\nUpdated: {}\nLast Error: {}\nTo: {to_list}\nCc: {cc_list}\nSubject: {}\nAttachments: {att_count}\nText Body Length: {body_chars} chars",
        str_or_dash(item, "id"),
        str_or_dash(item, "status"),
        str_or_dash(item, "account_id"),
        u64_at(item, "attempts"),
        ts_or(item, "created_at_ts", "-"),
        ts_or(item, "updated_at_ts", "-"),
        str_or_dash(item, "last_error"),
        str_or_dash(req, "subject"),
    )
}

/// Formats `outbox.retry` response for terminal display.
pub fn format_outbox_retry_human(val: &Value) -> String {
    format!(
        "Re-queued outbox item {} (status={}, account={}).",
        str_or_dash(val, "id"),
        str_or_dash(val, "status"),
        str_or_dash(val, "account_id"),
    )
}

/// Formats `outbox.discard` response for terminal display.
pub fn format_outbox_discard_human(val: &Value) -> String {
    format!(
        "Discarded outbox item {} (previous status={}, account={}).",
        str_or_dash(val, "id"),
        str_or_dash(val, "status"),
        str_or_dash(val, "account_id"),
    )
}

/// Formats `threads.list_muted` response for terminal display.
pub fn format_muted_threads_human(val: &Value) -> String {
    let threads: Vec<&str> = val
        .as_array()
        .map(|a| a.iter().filter_map(Value::as_str).collect())
        .unwrap_or_default();
    if threads.is_empty() {
        return "No muted threads.".to_owned();
    }
    let mut lines = vec![format!("Muted Threads ({}):", threads.len())];
    lines.extend(threads.into_iter().map(|tid| format!("- {tid}")));
    lines.join("\n")
}

fn format_recipients(val: Option<&Value>) -> String {
    let Some(Value::Array(arr)) = val else {
        return "-".to_owned();
    };
    let addrs: Vec<&str> = arr
        .iter()
        .filter_map(|v| {
            v.as_str()
                .or_else(|| v.get("address").and_then(Value::as_str))
        })
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .collect();
    if addrs.is_empty() {
        "-".to_owned()
    } else {
        addrs.join(", ")
    }
}
