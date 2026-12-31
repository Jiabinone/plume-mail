use super::markdown_html::{html_to_markdown, normalize_markdown_whitespace, strip_quoted_replies};
use super::{
    ExportManifest, ExportReport, ExportedMessageEntry, compute_manifest_entries_sha,
    format_iso_utc, hex_encode, sanitize_filename_component, sha256_hex,
};
use plume_core::{AttachmentMeta, EmailAddress, MessageDetail};
use sha2::{Digest, Sha256};
use std::collections::{HashMap, HashSet};
use std::fmt::Write as _;
use std::path::{Component, Path};
use time::OffsetDateTime;

/// Options controlling Markdown knowledge-base export formatting.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct MarkdownExportOptions {
    pub group_threads: bool,
    pub strip_quotes: bool,
}

fn yaml_quote(raw: &str) -> String {
    let mut out = String::with_capacity(raw.len() + 2);
    out.push('"');
    for ch in raw.chars() {
        match ch {
            '\\' => out.push_str("\\\\"),
            '"' => out.push_str("\\\""),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if c.is_control() => {}
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

fn write_yaml_list(out: &mut String, key: &str, items: &[String]) {
    if items.is_empty() {
        let _ = writeln!(out, "{key}: []");
        return;
    }
    let _ = writeln!(out, "{key}:");
    for item in items {
        let _ = writeln!(out, "  - {}", yaml_quote(item));
    }
}

fn format_email_display(addr: &EmailAddress) -> String {
    let email = addr.address.trim();
    match addr
        .name
        .as_deref()
        .map(str::trim)
        .filter(|n| !n.is_empty())
    {
        Some(name) if !email.is_empty() => format!("{name} <{email}>"),
        Some(name) => name.to_owned(),
        None => email.to_owned(),
    }
}

fn sanitize_single_line(raw: &str, fallback: &str) -> String {
    let joined: String = raw
        .chars()
        .map(|c| if c.is_control() { ' ' } else { c })
        .collect::<String>()
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ");
    if joined.is_empty() {
        fallback.to_owned()
    } else {
        joined
    }
}

fn format_human_size(bytes: u64) -> String {
    for &(unit, label) in &[
        (1024 * 1024 * 1024, "GB"),
        (1024 * 1024, "MB"),
        (1024, "KB"),
    ] {
        if bytes >= unit {
            let tenths = (bytes.saturating_mul(10) + unit / 2) / unit;
            return if tenths.is_multiple_of(10) {
                format!("{} {label}", tenths / 10)
            } else {
                format!("{}.{} {label}", tenths / 10, tenths % 10)
            };
        }
    }
    format!("{bytes} B")
}

fn append_attachments_table(out: &mut String, heading: &str, attachments: &[AttachmentMeta]) {
    if attachments.is_empty() {
        return;
    }
    let _ = writeln!(
        out,
        "\n{heading}\n\n| Filename | Content-Type | Size |\n| --- | --- | --- |"
    );
    for att in attachments {
        let name = sanitize_single_line(&att.filename, "").replace('|', "\\|");
        let ctype = sanitize_single_line(&att.content_type, "").replace('|', "\\|");
        let _ = writeln!(
            out,
            "| {name} | {ctype} | {} |",
            format_human_size(att.size_bytes)
        );
    }
}

fn effective_thread_id(detail: &MessageDetail) -> &str {
    if detail.summary.thread_id.trim().is_empty() {
        detail.summary.id.as_str()
    } else {
        detail.summary.thread_id.as_str()
    }
}

fn render_body(detail: &MessageDetail, opts: MarkdownExportOptions) -> String {
    let raw = if !detail.text_body.trim().is_empty() {
        normalize_markdown_whitespace(&detail.text_body)
    } else if let Some(html) = detail
        .sanitized_html
        .as_deref()
        .filter(|h| !h.trim().is_empty())
        .or_else(|| detail.html_body.as_deref().filter(|h| !h.trim().is_empty()))
    {
        html_to_markdown(html)
    } else {
        String::new()
    };
    if opts.strip_quotes {
        strip_quoted_replies(&raw)
    } else {
        raw
    }
}

/// Renders a single message as a Markdown note with YAML frontmatter and optional attachments table.
pub fn render_message_markdown(detail: &MessageDetail, opts: MarkdownExportOptions) -> String {
    let mut out = String::new();
    let to_list: Vec<String> = detail.summary.to.iter().map(format_email_display).collect();
    let cc_list: Vec<String> = detail.cc.iter().map(format_email_display).collect();
    let label_list: Vec<String> = detail
        .summary
        .labels
        .iter()
        .map(|l| l.name.clone())
        .collect();
    let subject = sanitize_single_line(&detail.summary.subject, "Untitled");

    out.push_str("---\n");
    let _ = writeln!(out, "id: {}", yaml_quote(detail.summary.id.as_str()));
    let _ = writeln!(out, "thread_id: {}", yaml_quote(&detail.summary.thread_id));
    let _ = writeln!(
        out,
        "account_id: {}",
        yaml_quote(detail.summary.account_id.as_str())
    );
    let _ = writeln!(
        out,
        "folder: {}",
        yaml_quote(detail.summary.folder_path.as_str())
    );
    let _ = writeln!(out, "subject: {}", yaml_quote(&detail.summary.subject));
    let _ = writeln!(
        out,
        "from: {}",
        yaml_quote(&format_email_display(&detail.summary.from))
    );
    write_yaml_list(&mut out, "to", &to_list);
    write_yaml_list(&mut out, "cc", &cc_list);
    let _ = writeln!(
        out,
        "date: {}",
        yaml_quote(&format_iso_utc(detail.summary.date_ts))
    );
    write_yaml_list(&mut out, "labels", &label_list);
    let _ = writeln!(out, "attachments_count: {}", detail.attachments.len());
    out.push_str("---\n\n");

    let _ = writeln!(out, "# {subject}");
    let body = render_body(detail, opts);
    if !body.is_empty() {
        let _ = writeln!(out, "\n{body}");
    }
    append_attachments_table(&mut out, "## Attachments", &detail.attachments);
    if !out.ends_with('\n') {
        out.push('\n');
    }
    out
}

/// Renders a chronological thread of messages into a single Markdown note with unified frontmatter.
pub fn render_thread_markdown(messages: &[&MessageDetail], opts: MarkdownExportOptions) -> String {
    if messages.is_empty() {
        return String::new();
    }
    let mut sorted = messages.to_vec();
    sorted.sort_by(|a, b| {
        a.summary
            .date_ts
            .cmp(&b.summary.date_ts)
            .then_with(|| a.summary.id.as_str().cmp(b.summary.id.as_str()))
    });

    let earliest = sorted[0];
    let latest = sorted[sorted.len() - 1];
    let thread_id = effective_thread_id(earliest);
    let raw_subject = sorted
        .iter()
        .map(|m| m.summary.subject.as_str())
        .find(|s| !s.trim().is_empty())
        .unwrap_or(&earliest.summary.subject);
    let heading_subject = sanitize_single_line(raw_subject, "Untitled Thread");

    let mut seen_addrs = HashSet::new();
    let mut participants = Vec::new();
    let mut seen_labels = HashSet::new();
    let mut labels = Vec::new();
    for msg in &sorted {
        for addr in std::iter::once(&msg.summary.from)
            .chain(&msg.summary.to)
            .chain(&msg.cc)
        {
            let key = addr.address.trim().to_ascii_lowercase();
            if !key.is_empty() && seen_addrs.insert(key) {
                participants.push(format_email_display(addr));
            }
        }
        for lbl in &msg.summary.labels {
            if seen_labels.insert(lbl.name.clone()) {
                labels.push(lbl.name.clone());
            }
        }
    }

    let mut out = String::new();
    out.push_str("---\n");
    let _ = writeln!(out, "thread_id: {}", yaml_quote(thread_id));
    let _ = writeln!(out, "subject: {}", yaml_quote(raw_subject));
    let _ = writeln!(out, "message_count: {}", sorted.len());
    write_yaml_list(&mut out, "participants", &participants);
    let _ = writeln!(
        out,
        "date_start: {}",
        yaml_quote(&format_iso_utc(earliest.summary.date_ts))
    );
    let _ = writeln!(
        out,
        "date_end: {}",
        yaml_quote(&format_iso_utc(latest.summary.date_ts))
    );
    write_yaml_list(&mut out, "labels", &labels);
    out.push_str("---\n\n");
    let _ = writeln!(out, "# {heading_subject}");

    for (idx, msg) in sorted.iter().enumerate() {
        if idx > 0 {
            out.push_str("\n---\n");
        }
        let sender = sanitize_single_line(&format_email_display(&msg.summary.from), "Unknown");
        let date = format_iso_utc(msg.summary.date_ts);
        let _ = writeln!(out, "\n## {sender} — {date}");
        let body = render_body(msg, opts);
        if !body.is_empty() {
            let _ = writeln!(out, "\n{body}");
        }
        append_attachments_table(&mut out, "### Attachments", &msg.attachments);
    }
    if !out.ends_with('\n') {
        out.push('\n');
    }
    out
}

fn group_messages_by_thread(details: &[MessageDetail]) -> Vec<Vec<&MessageDetail>> {
    let mut order = Vec::new();
    let mut groups: HashMap<String, Vec<&MessageDetail>> = HashMap::new();
    for detail in details {
        let key = if detail.summary.thread_id.trim().is_empty() {
            format!("msg:{}", detail.summary.id.as_str())
        } else {
            format!("thr:{}", detail.summary.thread_id)
        };
        if let Some(bucket) = groups.get_mut(&key) {
            bucket.push(detail);
        } else {
            order.push(key.clone());
            groups.insert(key, vec![detail]);
        }
    }
    order
        .into_iter()
        .filter_map(|k| groups.remove(&k))
        .collect()
}

fn build_unique_markdown_filename(
    date_ts: i64,
    subject: &str,
    id_seed: &str,
    used_names: &mut HashSet<String>,
) -> String {
    let dt = OffsetDateTime::from_unix_timestamp(date_ts).unwrap_or(OffsetDateTime::UNIX_EPOCH);
    let date_prefix = format!("{:04}-{:02}-{:02}", dt.year(), dt.month() as u8, dt.day());
    let stem = sanitize_filename_component(subject, 64);
    let mut hasher = Sha256::new();
    hasher.update(id_seed.as_bytes());
    let short_id = &hex_encode(&hasher.finalize())[..8];
    let mut candidate = format!("{date_prefix}_{stem}_{short_id}.md");
    let mut suffix = 1usize;
    while used_names.contains(&candidate) {
        suffix += 1;
        candidate = format!("{date_prefix}_{stem}_{short_id}_{suffix}.md");
    }
    used_names.insert(candidate.clone());
    candidate
}

/// Exports messages (or grouped threads) into a single `.md` file and returns an `ExportReport`.
pub fn export_markdown_file(
    details: &[MessageDetail],
    output: &Path,
    opts: MarkdownExportOptions,
) -> Result<ExportReport, String> {
    if let Some(parent) = output.parent().filter(|p| !p.as_os_str().is_empty()) {
        std::fs::create_dir_all(parent)
            .map_err(|e| format!("create output parent dir {}: {e}", parent.display()))?;
    }
    let notes: Vec<String> = if opts.group_threads {
        group_messages_by_thread(details)
            .into_iter()
            .map(|group| render_thread_markdown(&group, opts))
            .collect()
    } else {
        details
            .iter()
            .map(|d| render_message_markdown(d, opts))
            .collect()
    };

    let mut content = notes
        .into_iter()
        .map(|s| s.trim_end().to_owned())
        .filter(|s| !s.is_empty())
        .collect::<Vec<_>>()
        .join("\n\n");
    if !content.is_empty() {
        content.push('\n');
    }

    let bytes = content.into_bytes();
    let total_bytes = bytes.len() as u64;
    let sha256 = sha256_hex(&bytes);
    std::fs::write(output, &bytes)
        .map_err(|e| format!("write markdown file {}: {e}", output.display()))?;

    Ok(ExportReport {
        format: "markdown".to_owned(),
        output_path: output.display().to_string(),
        exported_count: details.len(),
        total_bytes,
        sha256,
        manifest_path: None,
    })
}

/// Exports messages (or grouped threads) as individual `.md` notes in `output_dir` plus `manifest.json`.
pub fn export_markdown_dir(
    details: &[MessageDetail],
    output_dir: &Path,
    opts: MarkdownExportOptions,
) -> Result<ExportReport, String> {
    std::fs::create_dir_all(output_dir)
        .map_err(|e| format!("create output dir {}: {e}", output_dir.display()))?;

    let mut used_names = HashSet::new();
    let mut entries = Vec::new();
    let mut total_bytes = 0u64;

    let note_items: Vec<(&MessageDetail, &str, String)> = if opts.group_threads {
        group_messages_by_thread(details)
            .into_iter()
            .map(|mut group| {
                group.sort_by(|a, b| {
                    a.summary
                        .date_ts
                        .cmp(&b.summary.date_ts)
                        .then_with(|| a.summary.id.as_str().cmp(b.summary.id.as_str()))
                });
                let rep = group[0];
                (
                    rep,
                    effective_thread_id(rep),
                    render_thread_markdown(&group, opts),
                )
            })
            .collect()
    } else {
        details
            .iter()
            .map(|d| (d, d.summary.id.as_str(), render_message_markdown(d, opts)))
            .collect()
    };

    entries.reserve(note_items.len());
    for (rep, id_seed, rendered) in note_items {
        let filename = build_unique_markdown_filename(
            rep.summary.date_ts,
            &rep.summary.subject,
            id_seed,
            &mut used_names,
        );
        let entry = write_markdown_note_file(output_dir, &filename, rep, rendered)?;
        total_bytes += entry.size_bytes;
        entries.push(entry);
    }

    let manifest_sha = compute_manifest_entries_sha(&entries);
    let manifest = ExportManifest {
        format: "markdown".to_owned(),
        exported_at_ts: OffsetDateTime::now_utc().unix_timestamp(),
        message_count: entries.len(),
        total_bytes,
        sha256: manifest_sha,
        messages: entries,
    };

    let manifest_path = output_dir.join("manifest.json");
    let manifest_bytes = serde_json::to_vec_pretty(&manifest)
        .map_err(|e| format!("serialize manifest.json: {e}"))?;
    std::fs::write(&manifest_path, &manifest_bytes)
        .map_err(|e| format!("write manifest.json: {e}"))?;

    Ok(ExportReport {
        format: "markdown".to_owned(),
        output_path: output_dir.display().to_string(),
        exported_count: details.len(),
        total_bytes,
        sha256: sha256_hex(&manifest_bytes),
        manifest_path: Some(manifest_path.display().to_string()),
    })
}

fn write_markdown_note_file(
    output_dir: &Path,
    filename: &str,
    rep: &MessageDetail,
    rendered: String,
) -> Result<ExportedMessageEntry, String> {
    let rel = Path::new(filename);
    let mut comps = rel.components();
    match (comps.next(), comps.next()) {
        (Some(Component::Normal(_)), None) => {}
        _ => return Err(format!("unsafe generated filename '{filename}'")),
    }
    let bytes = rendered.into_bytes();
    let size_bytes = bytes.len() as u64;
    let file_sha = sha256_hex(&bytes);
    let file_path = output_dir.join(rel);
    std::fs::write(&file_path, &bytes)
        .map_err(|e| format!("write markdown {}: {e}", file_path.display()))?;

    Ok(ExportedMessageEntry {
        message_id: rep.summary.id.as_str().to_owned(),
        account_id: rep.summary.account_id.as_str().to_owned(),
        folder_path: rep.summary.folder_path.as_str().to_owned(),
        subject: rep.summary.subject.clone(),
        from: rep.summary.from.address.clone(),
        date_ts: rep.summary.date_ts,
        filename: filename.to_owned(),
        size_bytes,
        sha256: file_sha,
    })
}
