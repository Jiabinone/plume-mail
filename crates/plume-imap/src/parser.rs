use async_imap::types::NameAttribute;
use mail_parser::MessageParser;
use plume_core::{
    AttachmentMeta, CoreError, EmailAddress, FetchedMessage, MessageUid, Result, SpecialUse,
};

pub fn extract_remote_labels_from_flags<'a>(flags: &[async_imap::types::Flag<'a>]) -> Vec<String> {
    let mut out = Vec::new();
    let mut seen = std::collections::HashSet::new();
    for flag in flags {
        if let async_imap::types::Flag::Custom(cow) = flag
            && let Some(label) = plume_core::decode_imap_keyword(cow.as_ref())
            && seen.insert(label.clone())
        {
            out.push(label);
        }
    }
    out
}

/// Builds RFC 3501 `UID STORE` flag command strings (`+FLAGS.SILENT (...)` / `-FLAGS.SILENT (...)`)
/// for Plume custom labels, strictly validating every encoded keyword atom.
pub fn build_imap_keyword_store_commands(
    add_labels: &[String],
    remove_labels: &[String],
) -> Vec<String> {
    let encode_unique_atoms = |labels: &[String]| -> Vec<String> {
        let mut atoms = Vec::new();
        let mut seen = std::collections::HashSet::new();
        for label in labels {
            if let Ok(atom) = plume_core::encode_imap_keyword(label)
                && plume_core::is_valid_imap_atom(&atom)
                && seen.insert(atom.clone())
            {
                atoms.push(atom);
            }
        }
        atoms
    };

    let mut commands = Vec::new();
    let add_atoms = encode_unique_atoms(add_labels);
    if !add_atoms.is_empty() {
        commands.push(format!("+FLAGS.SILENT ({})", add_atoms.join(" ")));
    }
    let remove_atoms = encode_unique_atoms(remove_labels);
    if !remove_atoms.is_empty() {
        commands.push(format!("-FLAGS.SILENT ({})", remove_atoms.join(" ")));
    }
    commands
}

pub fn parse_rfc822(
    uid: u32,
    raw: &[u8],
    is_read: bool,
    is_starred: bool,
    is_draft: bool,
    raw_size: u64,
) -> FetchedMessage {
    let parser = MessageParser::default();
    let Some(msg) = parser.parse(raw) else {
        return FetchedMessage {
            uid: MessageUid(uid),
            message_id_header: None,
            in_reply_to: None,
            references: vec![],
            subject: "(Unparseable message)".to_owned(),
            from: EmailAddress::new(None, "unknown@localhost"),
            to: vec![],
            cc: vec![],
            date_ts: time::OffsetDateTime::now_utc().unix_timestamp(),
            snippet: String::new(),
            text_body: String::new(),
            html_body: None,
            is_read,
            is_starred,
            is_draft,
            is_automated: false,
            list_unsubscribe: None,
            list_unsubscribe_post: None,
            authentication_results: None,
            reply_to: None,
            attachments: vec![],
            raw_size,
            remote_labels: vec![],
        };
    };

    let from = msg
        .from()
        .and_then(|a| a.first())
        .map(|a| {
            EmailAddress::new(
                a.name().map(ToOwned::to_owned),
                a.address().unwrap_or("unknown@localhost"),
            )
        })
        .unwrap_or_else(|| EmailAddress::new(None, "unknown@localhost"));

    let to = msg
        .to()
        .map(|list| {
            list.mailboxes()
                .filter_map(|a| {
                    a.address()
                        .map(|addr| EmailAddress::new(a.name().map(ToOwned::to_owned), addr))
                })
                .collect()
        })
        .unwrap_or_default();

    let cc = msg
        .cc()
        .map(|list| {
            list.mailboxes()
                .filter_map(|a| {
                    a.address()
                        .map(|addr| EmailAddress::new(a.name().map(ToOwned::to_owned), addr))
                })
                .collect()
        })
        .unwrap_or_default();

    let text_body = msg.body_text(0).map(|s| s.into_owned()).unwrap_or_default();
    let html_body = msg.body_html(0).map(|s| s.into_owned());
    let snippet: String = text_body
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .chars()
        .take(180)
        .collect();

    let attachments: Vec<AttachmentMeta> = msg
        .attachments()
        .enumerate()
        .filter_map(|(i, att)| {
            let content_type = att
                .content_type()
                .map(|ct| format!("{}/{}", ct.ctype(), ct.subtype().unwrap_or("octet-stream")))
                .unwrap_or_else(|| "application/octet-stream".to_owned());
            let explicit_name = att
                .attachment_name()
                .map(str::trim)
                .filter(|s| !s.is_empty());
            if plume_core::is_non_user_attachment(&content_type, explicit_name.is_some()) {
                return None;
            }
            let disposition = att.content_disposition().map(|cd| cd.ctype());
            let content_id = att.content_id().map(ToOwned::to_owned);
            let is_inline = plume_core::is_inline_attachment(
                disposition,
                content_id.as_deref(),
                &content_type,
                html_body.as_deref(),
            );
            Some(AttachmentMeta {
                part_id: i.to_string(),
                filename: explicit_name.unwrap_or("attachment.bin").to_owned(),
                content_type,
                size_bytes: att.decoded_len() as u64,
                content_id,
                is_inline,
            })
        })
        .collect();

    let in_reply_to = msg
        .in_reply_to()
        .and_then(|l| l.first())
        .map(ToOwned::to_owned);
    let references: Vec<String> = msg
        .references()
        .map(|l| l.iter().map(ToOwned::to_owned).collect())
        .unwrap_or_default();

    let list_unsubscribe = extract_raw_header(&msg, raw, "List-Unsubscribe");
    let list_unsubscribe_post = extract_raw_header(&msg, raw, "List-Unsubscribe-Post");
    let authentication_results =
        extract_raw_header_joined(&msg, raw, "Authentication-Results", "\n");
    let reply_to = msg
        .reply_to()
        .and_then(|l| l.first())
        .and_then(|a| a.address())
        .map(ToOwned::to_owned)
        .or_else(|| extract_raw_header(&msg, raw, "Reply-To"));

    let is_automated = list_unsubscribe.is_some()
        || msg.headers().iter().any(|h| {
            let header_name = h.name();
            let name = header_name.as_str();
            if name.eq_ignore_ascii_case("List-Unsubscribe")
                || name.eq_ignore_ascii_case("List-Id")
                || name.eq_ignore_ascii_case("X-Auto-Response-Suppress")
            {
                return true;
            }
            if name.eq_ignore_ascii_case("Auto-Submitted") {
                let val = h
                    .value()
                    .as_text()
                    .unwrap_or("")
                    .trim()
                    .to_ascii_lowercase();
                return !val.is_empty() && val != "no";
            }
            if name.eq_ignore_ascii_case("Precedence") {
                let val = h
                    .value()
                    .as_text()
                    .unwrap_or("")
                    .trim()
                    .to_ascii_lowercase();
                return matches!(val.as_str(), "bulk" | "list" | "junk" | "auto_reply");
            }
            false
        });

    FetchedMessage {
        uid: MessageUid(uid),
        message_id_header: msg.message_id().map(ToOwned::to_owned),
        in_reply_to,
        references,
        subject: msg.subject().unwrap_or("(No Subject)").to_owned(),
        from,
        to,
        cc,
        date_ts: msg
            .date()
            .map(|d| d.to_timestamp())
            .unwrap_or_else(|| time::OffsetDateTime::now_utc().unix_timestamp()),
        snippet,
        text_body,
        html_body,
        is_read,
        is_starred,
        is_draft,
        is_automated,
        list_unsubscribe,
        list_unsubscribe_post,
        authentication_results,
        reply_to,
        attachments,
        raw_size,
        remote_labels: vec![],
    }
}

fn extract_raw_header(
    msg: &mail_parser::Message<'_>,
    raw: &[u8],
    target_name: &str,
) -> Option<String> {
    extract_raw_header_joined(msg, raw, target_name, ", ")
}

fn extract_raw_header_joined(
    msg: &mail_parser::Message<'_>,
    raw: &[u8],
    target_name: &str,
    separator: &str,
) -> Option<String> {
    let mut parts: Vec<String> = Vec::new();
    for h in msg.headers() {
        if !h.name().as_str().eq_ignore_ascii_case(target_name) {
            continue;
        }
        let raw_slice = raw
            .get(h.offset_start() as usize..h.offset_end() as usize)
            .map(|b| String::from_utf8_lossy(b).into_owned());
        if let Some(s) = raw_slice {
            let trimmed = s.trim();
            if !trimmed.is_empty() {
                parts.push(trimmed.to_owned());
                continue;
            }
        }
        match h.value() {
            mail_parser::HeaderValue::Text(t) => {
                let trimmed = t.trim();
                if !trimmed.is_empty() {
                    parts.push(trimmed.to_owned());
                }
            }
            mail_parser::HeaderValue::TextList(list) => {
                for item in list.iter() {
                    let trimmed = item.trim();
                    if !trimmed.is_empty() {
                        parts.push(trimmed.to_owned());
                    }
                }
            }
            other => {
                if let Some(t) = other.as_text() {
                    let trimmed = t.trim();
                    if !trimmed.is_empty() {
                        parts.push(trimmed.to_owned());
                    }
                }
            }
        }
    }
    if parts.is_empty() {
        None
    } else {
        Some(parts.join(separator))
    }
}

pub(crate) fn clean_folder_display_name(decoded: &str) -> String {
    let trimmed = decoded.trim();
    for prefix in ["[Gmail]/", "[gmail]/", "[Google Mail]/", "[google mail]/"] {
        if let Some(rest) = trimmed.strip_prefix(prefix) {
            let clean = rest.trim();
            if !clean.is_empty() {
                return clean.to_owned();
            }
        }
    }
    trimmed.to_owned()
}

pub(crate) fn map_special_use(attrs: &[NameAttribute<'_>], display_name: &str) -> SpecialUse {
    for attr in attrs {
        let lower = format!("{attr:?}").to_ascii_lowercase();
        if lower.contains("sent") {
            return SpecialUse::Sent;
        } else if lower.contains("draft") {
            return SpecialUse::Drafts;
        } else if lower.contains("trash") {
            return SpecialUse::Trash;
        } else if lower.contains("archive") {
            return SpecialUse::Archive;
        } else if lower.contains("junk") {
            return SpecialUse::Junk;
        } else if lower.contains("all") {
            return SpecialUse::All;
        } else if lower.contains("flagged") {
            return SpecialUse::Flagged;
        }
    }
    let lower = display_name.to_ascii_lowercase();
    if lower == "inbox" || display_name == "收件箱" {
        SpecialUse::Inbox
    } else if lower.contains("sent") || display_name.contains("已发送") {
        SpecialUse::Sent
    } else if lower.contains("draft") || display_name.contains("草稿") {
        SpecialUse::Drafts
    } else if lower.contains("trash")
        || lower.contains("deleted")
        || display_name.contains("已删除")
    {
        SpecialUse::Trash
    } else if lower.contains("archive") || display_name.contains("归档") {
        SpecialUse::Archive
    } else if lower.contains("junk") || lower.contains("spam") || display_name.contains("垃圾") {
        SpecialUse::Junk
    } else {
        SpecialUse::Custom
    }
}

/// Returns true when `EXAMINE` already proves there are zero messages newer than `since_uid`.
pub(crate) fn should_skip_incremental_fetch(
    exists: u32,
    uid_next: Option<u32>,
    since_uid: u32,
) -> bool {
    if exists == 0 {
        return true;
    }
    if let Some(next) = uid_next
        && next > 0
        && next <= since_uid.saturating_add(1)
    {
        return true;
    }
    false
}

/// Groups `(uid, size_bytes)` items into batches capped by message count and total byte size.
/// Any single message larger than `max_bytes_per_batch` is placed in its own 1-message batch.
pub(crate) fn batch_uids_by_size(
    items: &[(u32, u64)],
    max_msgs_per_batch: usize,
    max_bytes_per_batch: u64,
) -> Vec<Vec<MessageUid>> {
    let max_msgs = max_msgs_per_batch.max(1);
    let mut batches: Vec<Vec<MessageUid>> = Vec::new();
    let mut current: Vec<MessageUid> = Vec::new();
    let mut current_bytes: u64 = 0;

    for &(uid, size) in items {
        let exceeds_msgs = current.len() >= max_msgs;
        let exceeds_bytes =
            !current.is_empty() && current_bytes.saturating_add(size) > max_bytes_per_batch;
        if exceeds_msgs || exceeds_bytes {
            batches.push(std::mem::take(&mut current));
            current_bytes = 0;
        }
        current.push(MessageUid(uid));
        current_bytes = current_bytes.saturating_add(size);
        if size >= max_bytes_per_batch {
            batches.push(std::mem::take(&mut current));
            current_bytes = 0;
        }
    }
    if !current.is_empty() {
        batches.push(current);
    }
    batches
}

/// Compresses a slice of IMAP UIDs into RFC 3501 sequence-set chunks (e.g. `"101:105,108,110:115"`),
/// keeping at most `max_ranges_per_chunk` comma-separated tokens per command so lines stay compact.
pub(crate) fn format_uid_sequence_chunks(
    uids: &[MessageUid],
    max_ranges_per_chunk: usize,
) -> Vec<String> {
    if uids.is_empty() {
        return Vec::new();
    }
    let mut sorted: Vec<u32> = uids.iter().map(|u| u.0).filter(|&u| u > 0).collect();
    if sorted.is_empty() {
        return Vec::new();
    }
    sorted.sort_unstable();
    sorted.dedup();

    let mut ranges: Vec<String> = Vec::new();
    let mut start = sorted[0];
    let mut end = sorted[0];
    for &uid in &sorted[1..] {
        if uid == end.saturating_add(1) {
            end = uid;
        } else {
            if start == end {
                ranges.push(start.to_string());
            } else {
                ranges.push(format!("{start}:{end}"));
            }
            start = uid;
            end = uid;
        }
    }
    if start == end {
        ranges.push(start.to_string());
    } else {
        ranges.push(format!("{start}:{end}"));
    }

    let step = max_ranges_per_chunk.max(1);
    ranges.chunks(step).map(|c| c.join(",")).collect()
}

pub(crate) fn extract_attachment_from_raw(
    raw: &[u8],
    part_id: &str,
) -> Result<(AttachmentMeta, Vec<u8>)> {
    let idx: usize = part_id
        .parse()
        .map_err(|_| CoreError::InvalidArgument(format!("invalid part_id '{part_id}'")))?;
    let msg = MessageParser::default()
        .parse(raw)
        .ok_or_else(|| CoreError::Protocol("failed to parse MIME message".to_owned()))?;
    let att = msg
        .attachments()
        .nth(idx)
        .ok_or_else(|| CoreError::NotFound(format!("attachment part {part_id}")))?;
    let filename = att.attachment_name().unwrap_or("attachment.bin").to_owned();
    let content_type = att
        .content_type()
        .map(|ct| format!("{}/{}", ct.ctype(), ct.subtype().unwrap_or("octet-stream")))
        .unwrap_or_else(|| "application/octet-stream".to_owned());
    let html_body = msg.body_html(0).map(|s| s.into_owned());
    let disposition = att.content_disposition().map(|cd| cd.ctype());
    let content_id = att.content_id().map(ToOwned::to_owned);
    let is_inline = plume_core::is_inline_attachment(
        disposition,
        content_id.as_deref(),
        &content_type,
        html_body.as_deref(),
    );
    let data = att.decoded().into_owned();
    Ok((
        AttachmentMeta {
            part_id: part_id.to_owned(),
            filename,
            content_type,
            size_bytes: data.len() as u64,
            content_id,
            is_inline,
        },
        data,
    ))
}

/// Sanitizes an RFC 5322 `Message-ID` header for safe interpolation inside an IMAP
/// `HEADER Message-ID "..."` quoted string (prevents CRLF/quote/parenthesis injection).
pub(crate) fn sanitize_imap_message_id(raw: &str) -> Option<String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return None;
    }
    let core = if let (Some(lt), Some(gt)) = (trimmed.find('<'), trimmed.find('>'))
        && lt < gt
    {
        trimmed[lt + 1..gt].trim()
    } else {
        trimmed.trim_matches(['<', '>']).trim()
    };
    if core.is_empty() || core.len() > 255 {
        return None;
    }
    if core.chars().any(|c| {
        c.is_control()
            || c.is_whitespace()
            || matches!(c, '"' | '\\' | '<' | '>' | '(' | ')' | '{' | '}')
    }) {
        return None;
    }
    Some(core.to_owned())
}
