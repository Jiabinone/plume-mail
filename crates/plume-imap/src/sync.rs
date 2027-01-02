use async_imap::types::NameAttribute;
use async_trait::async_trait;
use futures_util::TryStreamExt;
use plume_core::{
    AttachmentMeta, CoreError, DraftRequest, FetchedMessage, FolderInfo, FolderPath, MailBackend,
    MessageFlagsUpdate, MessageUid, Result, SpecialUse, SyncDelta,
};
use tokio::net::TcpStream;
use tokio_rustls::client::TlsStream;

use crate::parser::{
    build_imap_keyword_store_commands, extract_attachment_from_raw,
    extract_remote_labels_from_flags, format_uid_sequence_chunks, map_special_use, parse_rfc822,
    sanitize_imap_message_id,
};
use crate::{ImapBackend, logout_with_timeout, mutf7};

#[async_trait]
impl MailBackend for ImapBackend {
    async fn list_folders(&self) -> Result<Vec<FolderInfo>> {
        let (mut session, reused) = self.take_or_connect_session().await?;
        match self.list_folders_on_session(&mut session).await {
            Ok(out) => {
                self.put_session(session).await;
                Ok(out)
            }
            Err(_) if reused => {
                drop(session);
                let mut fresh = self.connect_session().await?;
                let out = self.list_folders_on_session(&mut fresh).await?;
                self.put_session(fresh).await;
                Ok(out)
            }
            Err(err) => Err(err),
        }
    }

    async fn sync_folder(
        &self,
        folder: &FolderPath,
        since_uid: Option<u32>,
        limit: usize,
    ) -> Result<SyncDelta> {
        let (mut session, reused) = self.take_or_connect_session().await?;
        match self
            .sync_folder_on_session(&mut session, folder, since_uid, limit)
            .await
        {
            Ok(delta) => {
                self.put_session(session).await;
                Ok(delta)
            }
            Err(_) if reused => {
                drop(session);
                let mut fresh = self.connect_session().await?;
                let delta = self
                    .sync_folder_on_session(&mut fresh, folder, since_uid, limit)
                    .await?;
                self.put_session(fresh).await;
                Ok(delta)
            }
            Err(err) => Err(err),
        }
    }

    async fn close(&self) {
        let session = { self.session.lock().await.take() };
        if let Some(s) = session {
            logout_with_timeout(s).await;
        }
    }

    async fn fetch_message(&self, folder: &FolderPath, uid: MessageUid) -> Result<FetchedMessage> {
        let mut session = self.connect_session().await?;
        session
            .examine(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap examine: {e}")))?;
        let stream = session
            .uid_fetch(uid.0.to_string(), "(UID FLAGS RFC822.SIZE BODY.PEEK[])")
            .await
            .map_err(|e| CoreError::Protocol(format!("imap uid_fetch: {e}")))?;
        let fetches: Vec<_> = stream
            .try_collect()
            .await
            .map_err(|e| CoreError::Protocol(format!("imap collect: {e}")))?;
        logout_with_timeout(session).await;
        let f = fetches
            .into_iter()
            .next()
            .ok_or_else(|| CoreError::NotFound(format!("uid {uid}")))?;
        let flags: Vec<_> = f.flags().collect();
        let is_read = flags
            .iter()
            .any(|fl| matches!(fl, async_imap::types::Flag::Seen));
        let is_starred = flags
            .iter()
            .any(|fl| matches!(fl, async_imap::types::Flag::Flagged));
        let is_draft = flags
            .iter()
            .any(|fl| matches!(fl, async_imap::types::Flag::Draft));
        let mut parsed = parse_rfc822(
            uid.0,
            f.body().unwrap_or_default(),
            is_read,
            is_starred,
            is_draft,
            u64::from(f.size.unwrap_or(0)),
        );
        parsed.remote_labels = extract_remote_labels_from_flags(&flags);
        Ok(parsed)
    }

    async fn fetch_attachment(
        &self,
        folder: &FolderPath,
        uid: MessageUid,
        part_id: &str,
    ) -> Result<(AttachmentMeta, Vec<u8>)> {
        let (mut session, _reused) = self.take_or_connect_session().await?;
        session
            .examine(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap examine: {e}")))?;
        let stream = session
            .uid_fetch(uid.0.to_string(), "(UID BODY.PEEK[])")
            .await
            .map_err(|e| CoreError::Protocol(format!("imap uid_fetch: {e}")))?;
        let fetches: Vec<_> = stream
            .try_collect()
            .await
            .map_err(|e| CoreError::Protocol(format!("imap collect: {e}")))?;
        self.put_session(session).await;
        let raw = fetches
            .first()
            .and_then(|f| f.body())
            .ok_or_else(|| CoreError::NotFound(format!("message uid {uid}")))?;
        extract_attachment_from_raw(raw, part_id)
    }

    async fn fetch_attachment_by_message_id(
        &self,
        preferred_folder: &FolderPath,
        fallback_folders: &[FolderPath],
        message_id_header: &str,
        part_id: &str,
    ) -> Result<(AttachmentMeta, Vec<u8>)> {
        let Some(clean_mid) = sanitize_imap_message_id(message_id_header) else {
            return Err(CoreError::NotFound("invalid Message-ID header".to_owned()));
        };

        let mut folders_to_scan: Vec<&FolderPath> = Vec::with_capacity(1 + fallback_folders.len());
        folders_to_scan.push(preferred_folder);
        for f in fallback_folders {
            if !folders_to_scan
                .iter()
                .any(|existing| existing.as_str() == f.as_str())
            {
                folders_to_scan.push(f);
            }
        }
        folders_to_scan.truncate(8);

        let (mut session, _reused) = self.take_or_connect_session().await?;
        let query_bracketed = format!("HEADER Message-ID \"<{clean_mid}>\"");
        let query_plain = format!("HEADER Message-ID \"{clean_mid}\"");

        for folder in folders_to_scan {
            if session.examine(folder.as_str()).await.is_err() {
                continue;
            }
            let mut uids = session
                .uid_search(&query_bracketed)
                .await
                .unwrap_or_default();
            if uids.is_empty() {
                uids = session.uid_search(&query_plain).await.unwrap_or_default();
            }
            if let Some(&found_uid) = uids.iter().max() {
                let stream = session
                    .uid_fetch(found_uid.to_string(), "(UID BODY.PEEK[])")
                    .await
                    .map_err(|e| CoreError::Protocol(format!("imap uid_fetch fallback: {e}")))?;
                let fetches: Vec<_> = stream
                    .try_collect()
                    .await
                    .map_err(|e| CoreError::Protocol(format!("imap collect fallback: {e}")))?;
                if let Some(raw) = fetches.first().and_then(|f| f.body()) {
                    self.put_session(session).await;
                    return extract_attachment_from_raw(raw, part_id);
                }
            }
        }

        self.put_session(session).await;
        Err(CoreError::NotFound(format!(
            "message '{clean_mid}' no longer exists on server"
        )))
    }

    async fn search_remote(
        &self,
        folder: &FolderPath,
        query: &str,
        limit: usize,
    ) -> Result<Vec<MessageUid>> {
        let mut session = self.connect_session().await?;
        session
            .examine(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap examine: {e}")))?;
        let is_gmail = self
            .account
            .imap
            .as_ref()
            .is_some_and(|i| i.host.contains("gmail.com"));
        let criteria = build_imap_search_criteria(query, is_gmail);
        let uids = session
            .uid_search(criteria)
            .await
            .map_err(|e| CoreError::Protocol(format!("imap uid_search: {e}")))?;
        logout_with_timeout(session).await;
        let mut list: Vec<u32> = uids.into_iter().collect();
        list.sort_unstable_by(|a, b| b.cmp(a));
        list.truncate(limit);
        Ok(list.into_iter().map(MessageUid).collect())
    }

    async fn set_flags(
        &self,
        folder: &FolderPath,
        uid: MessageUid,
        flags: MessageFlagsUpdate,
    ) -> Result<()> {
        let mut session = self.connect_session().await?;
        session
            .select(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap select: {e}")))?;
        if let Some(read) = flags.read {
            let cmd = if read {
                "+FLAGS (\\Seen)"
            } else {
                "-FLAGS (\\Seen)"
            };
            let stream = session
                .uid_store(uid.0.to_string(), cmd)
                .await
                .map_err(|e| CoreError::Protocol(format!("imap uid_store: {e}")))?;
            let _: Vec<_> = stream.try_collect().await.unwrap_or_default();
        }
        if let Some(starred) = flags.starred {
            let cmd = if starred {
                "+FLAGS (\\Flagged)"
            } else {
                "-FLAGS (\\Flagged)"
            };
            let stream = session
                .uid_store(uid.0.to_string(), cmd)
                .await
                .map_err(|e| CoreError::Protocol(format!("imap uid_store: {e}")))?;
            let _: Vec<_> = stream.try_collect().await.unwrap_or_default();
        }
        logout_with_timeout(session).await;
        Ok(())
    }

    async fn move_message(
        &self,
        from_folder: &FolderPath,
        to_folder: &FolderPath,
        uid: MessageUid,
    ) -> Result<()> {
        self.move_messages_batch(from_folder, to_folder, &[uid])
            .await
    }

    async fn move_messages_batch(
        &self,
        from_folder: &FolderPath,
        to_folder: &FolderPath,
        uids: &[MessageUid],
    ) -> Result<()> {
        let chunks = format_uid_sequence_chunks(uids, 200);
        if chunks.is_empty() {
            return Ok(());
        }
        let mut session = self.connect_session().await?;
        session
            .select(from_folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap select: {e}")))?;

        let mut needs_expunge = false;
        for uid_set in &chunks {
            if let Err(mv_err) = session.uid_mv(uid_set, to_folder.as_str()).await {
                // Fallback for IMAP servers without RFC 6851 MOVE extension: COPY + \Deleted + EXPUNGE
                session
                    .uid_copy(uid_set, to_folder.as_str())
                    .await
                    .map_err(|copy_err| {
                        CoreError::Protocol(format!(
                            "imap uid_mv ({mv_err}) and uid_copy ({copy_err})"
                        ))
                    })?;
                let stream = session
                    .uid_store(uid_set, "+FLAGS (\\Deleted)")
                    .await
                    .map_err(|e| {
                        CoreError::Protocol(format!("imap store deleted after copy: {e}"))
                    })?;
                let _: Vec<_> = stream.try_collect().await.unwrap_or_default();
                needs_expunge = true;
            }
        }
        if needs_expunge {
            let expunge_stream = session
                .expunge()
                .await
                .map_err(|e| CoreError::Protocol(format!("imap expunge after copy: {e}")))?;
            let _: Vec<_> = expunge_stream.try_collect().await.unwrap_or_default();
        }
        logout_with_timeout(session).await;
        Ok(())
    }

    async fn delete_message(&self, folder: &FolderPath, uid: MessageUid) -> Result<()> {
        self.delete_messages_batch(folder, &[uid]).await
    }

    async fn delete_messages_batch(&self, folder: &FolderPath, uids: &[MessageUid]) -> Result<()> {
        let chunks = format_uid_sequence_chunks(uids, 200);
        if chunks.is_empty() {
            return Ok(());
        }
        let mut session = self.connect_session().await?;
        session
            .select(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap select: {e}")))?;
        for uid_set in &chunks {
            let stream = session
                .uid_store(uid_set, "+FLAGS (\\Deleted)")
                .await
                .map_err(|e| CoreError::Protocol(format!("imap store deleted: {e}")))?;
            let _: Vec<_> = stream.try_collect().await.unwrap_or_default();
        }
        let expunge_stream = session
            .expunge()
            .await
            .map_err(|e| CoreError::Protocol(format!("imap expunge: {e}")))?;
        let _: Vec<_> = expunge_stream.try_collect().await.unwrap_or_default();
        logout_with_timeout(session).await;
        Ok(())
    }

    async fn set_flags_batch(
        &self,
        folder: &FolderPath,
        uids: &[MessageUid],
        flags: MessageFlagsUpdate,
    ) -> Result<()> {
        let chunks = format_uid_sequence_chunks(uids, 200);
        if chunks.is_empty() || (flags.read.is_none() && flags.starred.is_none()) {
            return Ok(());
        }
        let mut session = self.connect_session().await?;
        session
            .select(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap select: {e}")))?;
        for uid_set in &chunks {
            if let Some(read) = flags.read {
                let op = if read {
                    "+FLAGS (\\Seen)"
                } else {
                    "-FLAGS (\\Seen)"
                };
                let stream = session
                    .uid_store(uid_set, op)
                    .await
                    .map_err(|e| CoreError::Protocol(format!("imap uid_store seen: {e}")))?;
                let _: Vec<_> = stream.try_collect().await.unwrap_or_default();
            }
            if let Some(starred) = flags.starred {
                let op = if starred {
                    "+FLAGS (\\Flagged)"
                } else {
                    "-FLAGS (\\Flagged)"
                };
                let stream = session
                    .uid_store(uid_set, op)
                    .await
                    .map_err(|e| CoreError::Protocol(format!("imap uid_store flagged: {e}")))?;
                let _: Vec<_> = stream.try_collect().await.unwrap_or_default();
            }
        }
        logout_with_timeout(session).await;
        Ok(())
    }

    async fn save_draft(&self, draft: &DraftRequest) -> Result<MessageUid> {
        use std::sync::atomic::{AtomicU64, Ordering};
        static DRAFT_SEQ: AtomicU64 = AtomicU64::new(1);

        let mut session = self.connect_session().await?;
        let drafts_folder = find_special_mailbox(&mut session, SpecialUse::Drafts, "Drafts").await;
        let to_header = draft
            .to
            .iter()
            .map(|a| a.address.as_str())
            .collect::<Vec<_>>()
            .join(", ");
        let nanos = time::OffsetDateTime::now_utc().unix_timestamp_nanos();
        let seq = DRAFT_SEQ.fetch_add(1, Ordering::Relaxed);
        let draft_msg_id = format!("<plume-draft-{nanos}-{seq}@plume.local>");
        let rfc822 = format!(
            "From: {}\r\nTo: {}\r\nSubject: {}\r\nMessage-ID: {}\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n{}",
            self.account.email.address, to_header, draft.subject, draft_msg_id, draft.text_body
        );
        session
            .append(
                &drafts_folder,
                Some("(\\Draft \\Seen)"),
                None,
                rfc822.as_bytes(),
            )
            .await
            .map_err(|e| CoreError::Protocol(format!("imap append draft: {e}")))?;

        // Resolve the real server-assigned IMAP UID so subsequent updates and deletes target the exact message.
        let mailbox_opt = session.select(&drafts_folder).await.ok();
        let mut resolved_uid: Option<u32> = None;
        if let Ok(found) = session
            .uid_search(format!("HEADER Message-ID \"{draft_msg_id}\""))
            .await
        {
            resolved_uid = found.into_iter().max();
        }
        if resolved_uid.is_none()
            && let Ok(all_uids) = session.uid_search("ALL").await
        {
            resolved_uid = all_uids.into_iter().max();
        }
        if resolved_uid.is_none()
            && let Some(ref mb) = mailbox_opt
            && let Some(uid_next) = mb.uid_next
            && uid_next > 1
        {
            resolved_uid = Some(uid_next - 1);
        }

        let final_uid =
            resolved_uid.unwrap_or_else(|| time::OffsetDateTime::now_utc().unix_timestamp() as u32);

        if let Some(old_uid) = draft.replace_uid
            && old_uid.0 != final_uid
        {
            if let Ok(stream) = session
                .uid_store(old_uid.0.to_string(), "+FLAGS (\\Deleted)")
                .await
            {
                let _: Vec<_> = stream.try_collect().await.unwrap_or_default();
            }
            if let Ok(exp) = session.expunge().await {
                let _: Vec<_> = exp.try_collect().await.unwrap_or_default();
            }
        }
        logout_with_timeout(session).await;
        Ok(MessageUid(final_uid))
    }

    async fn append_sent(&self, raw_rfc822: &[u8]) -> Result<()> {
        let mut session = self.connect_session().await?;
        let sent_folder = find_special_mailbox(&mut session, SpecialUse::Sent, "Sent").await;
        let _ = session
            .append(&sent_folder, Some("(\\Seen)"), None, raw_rfc822)
            .await;
        logout_with_timeout(session).await;
        Ok(())
    }

    async fn sync_message_labels(
        &self,
        folder: &FolderPath,
        uid: MessageUid,
        _message_id_header: Option<&str>,
        add_labels: &[String],
        remove_labels: &[String],
    ) -> Result<()> {
        if uid.0 == 0 {
            return Ok(());
        }
        let commands = build_imap_keyword_store_commands(add_labels, remove_labels);
        if commands.is_empty() {
            return Ok(());
        }
        let (mut session, reused) = self.take_or_connect_session().await?;
        match self
            .sync_message_labels_on_session(&mut session, folder, uid, &commands)
            .await
        {
            Ok(()) => {
                self.put_session(session).await;
                Ok(())
            }
            Err(_) if reused => {
                drop(session);
                let mut fresh = self.connect_session().await?;
                self.sync_message_labels_on_session(&mut fresh, folder, uid, &commands)
                    .await?;
                self.put_session(fresh).await;
                Ok(())
            }
            Err(err) => Err(err),
        }
    }
}

async fn find_special_mailbox(
    session: &mut async_imap::Session<TlsStream<TcpStream>>,
    target: SpecialUse,
    fallback: &str,
) -> String {
    if let Ok(names_stream) = session.list(None, Some("*")).await
        && let Ok(names) = names_stream.try_collect::<Vec<_>>().await
    {
        for name in names {
            if name
                .attributes()
                .iter()
                .any(|a| matches!(a, NameAttribute::NoSelect))
            {
                continue;
            }
            let raw = name.name();
            let decoded = mutf7::decode_mutf7(raw);
            if map_special_use(name.attributes(), &decoded) == target {
                return raw.to_owned();
            }
        }
    }
    fallback.to_owned()
}

fn build_imap_search_criteria(query: &str, is_gmail: bool) -> String {
    let sanitized = query.replace(['\r', '\n'], " ");
    let trimmed = sanitized.trim();
    if is_gmail {
        let expanded = expand_gmail_raw_or_query(trimmed);
        return format!(r#"X-GM-RAW "{}""#, escape_imap_quoted(&expanded));
    }

    let tokens = split_search_tokens(trimmed);
    let has_structured_syntax = tokens
        .iter()
        .any(|t| has_unquoted_pipe(t) || split_imap_field_prefix(t).is_some());
    if !has_structured_syntax {
        return format!(r#"TEXT "{}""#, escape_imap_quoted(trimmed));
    }

    let mut criteria_parts = Vec::with_capacity(tokens.len());
    for token in &tokens {
        let (field, value) = match split_imap_field_prefix(token) {
            Some((f, rest)) => (f, rest),
            None => ("TEXT", token.as_str()),
        };
        if has_unquoted_pipe(value) {
            let alts = split_or_alternatives(value);
            if alts.len() >= 2 {
                criteria_parts.push(build_nested_imap_or(field, &alts));
            } else if let Some(only) = alts.first() {
                criteria_parts.push(format!(r#"{field} "{}""#, escape_imap_quoted(only)));
            }
        } else {
            let cleaned = strip_wrapping_quotes(value);
            if !cleaned.is_empty() {
                criteria_parts.push(format!(r#"{field} "{}""#, escape_imap_quoted(cleaned)));
            }
        }
    }

    if criteria_parts.is_empty() {
        format!(r#"TEXT "{}""#, escape_imap_quoted(trimmed))
    } else {
        criteria_parts.join(" ")
    }
}

fn expand_gmail_raw_or_query(query: &str) -> String {
    if !query.contains('|') {
        return query.to_owned();
    }
    let tokens = split_search_tokens(query);
    let mut out = Vec::with_capacity(tokens.len());
    for token in tokens {
        if has_unquoted_pipe(&token) {
            let (prefix, body) = split_operator_prefix(&token);
            let alts = split_or_alternatives(body);
            if alts.len() >= 2 {
                let formatted: Vec<String> = alts.into_iter().map(quote_gmail_term_if_needed).collect();
                let group = format!("({})", formatted.join(" OR "));
                out.push(match prefix {
                    Some(p) => format!("{p}{group}"),
                    None => group,
                });
            } else if let Some(only) = alts.into_iter().next() {
                let term = quote_gmail_term_if_needed(only);
                out.push(match prefix {
                    Some(p) => format!("{p}{term}"),
                    None => term,
                });
            }
        } else {
            out.push(token);
        }
    }
    out.join(" ")
}

fn build_nested_imap_or(field: &str, terms: &[String]) -> String {
    let mut iter = terms.iter().rev();
    let last = iter.next().expect("non-empty terms");
    let second_last = iter.next().expect("at least two terms");
    let mut acc = format!(
        r#"OR {field} "{}" {field} "{}""#,
        escape_imap_quoted(second_last),
        escape_imap_quoted(last)
    );
    for term in iter {
        acc = format!(r#"OR {field} "{}" ({acc})"#, escape_imap_quoted(term));
    }
    acc
}

fn escape_imap_quoted(input: &str) -> String {
    input.replace('\\', "\\\\").replace('"', "\\\"")
}

fn split_imap_field_prefix(token: &str) -> Option<(&'static str, &str)> {
    let (head, rest) = token.split_once(':')?;
    if rest.is_empty() {
        return None;
    }
    if head.eq_ignore_ascii_case("from") {
        Some(("FROM", rest))
    } else if head.eq_ignore_ascii_case("to") {
        Some(("TO", rest))
    } else if head.eq_ignore_ascii_case("subject") {
        Some(("SUBJECT", rest))
    } else {
        None
    }
}

fn split_operator_prefix(token: &str) -> (Option<&str>, &str) {
    if let Some(colon_idx) = token.find(':') {
        let head = &token[..colon_idx];
        let rest = &token[colon_idx + 1..];
        if !head.is_empty()
            && !rest.is_empty()
            && !head.contains('"')
            && !head.contains('|')
            && head
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')
        {
            return (Some(&token[..=colon_idx]), rest);
        }
    }
    (None, token)
}

fn split_search_tokens(query: &str) -> Vec<String> {
    let mut tokens = Vec::new();
    let mut current = String::new();
    let mut in_quotes = false;
    let mut chars = query.chars();
    while let Some(ch) = chars.next() {
        match ch {
            '"' => {
                in_quotes = !in_quotes;
                current.push(ch);
            }
            '\\' if in_quotes => {
                current.push(ch);
                if let Some(next) = chars.next() {
                    current.push(next);
                }
            }
            c if c.is_whitespace() && !in_quotes => {
                if !current.is_empty() {
                    tokens.push(std::mem::take(&mut current));
                }
            }
            _ => current.push(ch),
        }
    }
    if !current.is_empty() {
        tokens.push(current);
    }
    tokens
}

fn has_unquoted_pipe(token: &str) -> bool {
    let mut in_quotes = false;
    let mut escaped = false;
    for ch in token.chars() {
        if escaped {
            escaped = false;
            continue;
        }
        match ch {
            '\\' if in_quotes => escaped = true,
            '"' => in_quotes = !in_quotes,
            '|' if !in_quotes => return true,
            _ => {}
        }
    }
    false
}

fn split_or_alternatives(token: &str) -> Vec<String> {
    let mut parts = Vec::new();
    let mut current = String::new();
    let mut in_quotes = false;
    let mut escaped = false;
    for ch in token.chars() {
        if escaped {
            current.push(ch);
            escaped = false;
            continue;
        }
        match ch {
            '\\' if in_quotes => escaped = true,
            '"' => {
                in_quotes = !in_quotes;
                current.push(ch);
            }
            '|' if !in_quotes => {
                let cleaned = strip_wrapping_quotes(current.trim());
                if !cleaned.is_empty() {
                    parts.push(cleaned.to_owned());
                }
                current.clear();
            }
            _ => current.push(ch),
        }
    }
    let cleaned = strip_wrapping_quotes(current.trim());
    if !cleaned.is_empty() {
        parts.push(cleaned.to_owned());
    }
    parts
}

fn strip_wrapping_quotes(input: &str) -> &str {
    input
        .strip_prefix('"')
        .and_then(|s| s.strip_suffix('"'))
        .unwrap_or(input)
        .trim()
}

fn quote_gmail_term_if_needed(term: String) -> String {
    if term.chars().any(char::is_whitespace) {
        let escaped = term.replace('"', "\\\"");
        format!(r#""{escaped}""#)
    } else {
        term
    }
}
