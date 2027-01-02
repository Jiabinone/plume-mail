use async_trait::async_trait;
use base64::{Engine as _, engine::general_purpose::URL_SAFE_NO_PAD};
use plume_core::{
    AttachmentMeta, CoreError, DraftRequest, EmailAddress, FetchedMessage, FolderInfo, FolderPath,
    MailBackend, MessageFlagsUpdate, MessageUid, Result, SpecialUse, SyncDelta,
};
use std::collections::{HashMap, HashSet};

use crate::mime::sanitize_rfc822_message_id;
use crate::{GmailBackend, GmailLabel, GmailMessageRaw, ListMessagesResponse, is_user_gmail_label};

#[async_trait]
impl MailBackend for GmailBackend {
    async fn list_folders(&self) -> Result<Vec<FolderInfo>> {
        let labels = self.fetch_gmail_labels().await?;
        Ok(labels
            .into_iter()
            .map(|l| {
                let special_use = match l.id.as_str() {
                    "INBOX" => SpecialUse::Inbox,
                    "SENT" => SpecialUse::Sent,
                    "DRAFT" => SpecialUse::Drafts,
                    "TRASH" => SpecialUse::Trash,
                    "SPAM" => SpecialUse::Junk,
                    "STARRED" => SpecialUse::Flagged,
                    _ => SpecialUse::Custom,
                };
                FolderInfo {
                    account_id: self.account.id.clone(),
                    path: FolderPath::new(l.id),
                    display_name: l.name,
                    special_use,
                    unread_count: l.messages_unread,
                    total_count: l.messages_total,
                }
            })
            .collect())
    }

    async fn sync_folder(
        &self,
        folder: &FolderPath,
        _since_uid: Option<u32>,
        limit: usize,
    ) -> Result<SyncDelta> {
        // Best-effort refresh of Gmail user labels so inbound messages hydrate custom label names.
        if let Ok(labels) = self.fetch_gmail_labels().await
            && let Ok(mut map) = self.label_id_to_name.write()
        {
            for label in labels {
                if is_user_gmail_label(&label)
                    && let Ok(clean_name) = plume_core::validate_label_name(&label.name)
                {
                    map.insert(label.id, clean_name);
                }
            }
        }

        let url = format!(
            "{}/messages?labelIds={}&maxResults={limit}",
            self.base_url,
            folder.as_str()
        );
        let resp = self
            .http
            .get(&url)
            .bearer_auth(self.access_token.expose())
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("gmail list messages: {e}")))?;
        if !resp.status().is_success() {
            return Err(CoreError::Protocol(format!(
                "gmail list status {}",
                resp.status()
            )));
        }
        let list: ListMessagesResponse = resp
            .json()
            .await
            .map_err(|e| CoreError::Protocol(format!("gmail list json: {e}")))?;
        let mut messages = Vec::new();
        for mref in list.messages {
            let murl = format!("{}/messages/{}?format=full", self.base_url, mref.id);
            let mresp = self
                .http
                .get(&murl)
                .bearer_auth(self.access_token.expose())
                .send()
                .await
                .map_err(|e| CoreError::Network(format!("gmail get msg: {e}")))?;
            if !mresp.status().is_success() {
                continue;
            }
            if let Ok(raw) = mresp.json::<GmailMessageRaw>().await {
                let uid = Self::uid_from_gmail_id(&raw.id);
                if let Ok(mut map) = self.uid_to_gmail_id.write() {
                    map.insert(uid, raw.id.clone());
                }
                let remote_labels = {
                    let mut out = Vec::new();
                    if let Ok(map) = self.label_id_to_name.read() {
                        let mut seen = HashSet::new();
                        for lid in &raw.label_ids {
                            if plume_core::is_system_gmail_label(lid) {
                                continue;
                            }
                            if let Some(name) = map.get(lid)
                                && seen.insert(name.clone())
                            {
                                out.push(name.clone());
                            }
                        }
                    }
                    out
                };
                let headers = raw
                    .payload
                    .as_ref()
                    .map(|p| p.headers.as_slice())
                    .unwrap_or(&[]);
                let hdr = |k: &str| {
                    headers
                        .iter()
                        .find(|h| h.name.eq_ignore_ascii_case(k))
                        .map(|h| h.value.clone())
                };
                let text_body = raw
                    .payload
                    .as_ref()
                    .and_then(|p| p.body.as_ref())
                    .and_then(|b| b.data.as_deref())
                    .and_then(|d| URL_SAFE_NO_PAD.decode(d).ok())
                    .and_then(|b| String::from_utf8(b).ok())
                    .unwrap_or_else(|| raw.snippet.clone());
                let date_ts = raw
                    .internal_date
                    .as_deref()
                    .and_then(|s| s.parse::<i64>().ok())
                    .map(|ms| ms / 1000)
                    .unwrap_or_else(|| time::OffsetDateTime::now_utc().unix_timestamp());
                let list_unsubscribe = hdr("List-Unsubscribe");
                let list_unsubscribe_post = hdr("List-Unsubscribe-Post");
                let auth_headers: Vec<&str> = headers
                    .iter()
                    .filter(|h| h.name.eq_ignore_ascii_case("Authentication-Results"))
                    .map(|h| h.value.trim())
                    .filter(|v| !v.is_empty())
                    .collect();
                let authentication_results = if auth_headers.is_empty() {
                    None
                } else {
                    Some(auth_headers.join("\n"))
                };
                let reply_to = hdr("Reply-To").and_then(|raw| {
                    let trimmed = raw.trim();
                    if trimmed.is_empty() {
                        None
                    } else {
                        plume_core::security::parse_mailbox(trimmed)
                            .1
                            .or_else(|| Some(trimmed.to_owned()))
                    }
                });
                let raw_from = hdr("From").unwrap_or_else(|| "unknown@gmail.com".to_owned());
                let (from_name, from_addr) = plume_core::security::parse_mailbox(&raw_from);
                let from = EmailAddress::new(
                    from_name,
                    from_addr.unwrap_or_else(|| {
                        let t = raw_from.trim();
                        if t.is_empty() {
                            "unknown@gmail.com".to_owned()
                        } else {
                            t.to_owned()
                        }
                    }),
                );
                let is_automated = list_unsubscribe.is_some()
                    || hdr("List-Id").is_some()
                    || hdr("Auto-Submitted").is_some_and(|v| {
                        let low = v.trim().to_ascii_lowercase();
                        !low.is_empty() && low != "no"
                    })
                    || hdr("Precedence").is_some_and(|v| {
                        matches!(
                            v.trim().to_ascii_lowercase().as_str(),
                            "bulk" | "list" | "junk" | "auto_reply"
                        )
                    });
                messages.push(FetchedMessage {
                    uid: MessageUid(uid),
                    message_id_header: hdr("Message-ID"),
                    in_reply_to: hdr("In-Reply-To"),
                    references: vec![],
                    subject: hdr("Subject").unwrap_or_else(|| "(No Subject)".to_owned()),
                    from,
                    to: vec![],
                    cc: vec![],
                    date_ts,
                    snippet: raw.snippet,
                    text_body,
                    html_body: None,
                    is_read: !raw.label_ids.iter().any(|l| l == "UNREAD"),
                    is_starred: raw.label_ids.iter().any(|l| l == "STARRED"),
                    is_draft: raw.label_ids.iter().any(|l| l == "DRAFT"),
                    is_automated,
                    list_unsubscribe,
                    list_unsubscribe_post,
                    authentication_results,
                    reply_to,
                    attachments: vec![],
                    raw_size: 0,
                    remote_labels,
                });
            }
        }
        Ok(SyncDelta {
            uid_validity: None,
            highest_uid: messages.iter().map(|m| m.uid.0).max(),
            messages,
        })
    }

    async fn fetch_message(&self, _folder: &FolderPath, uid: MessageUid) -> Result<FetchedMessage> {
        Err(CoreError::NotFound(format!(
            "gmail fetch by numeric uid {uid} requires cached message"
        )))
    }

    async fn fetch_attachment(
        &self,
        _folder: &FolderPath,
        uid: MessageUid,
        part_id: &str,
    ) -> Result<(AttachmentMeta, Vec<u8>)> {
        Err(CoreError::NotFound(format!(
            "gmail attachment {uid}/{part_id} not available"
        )))
    }

    async fn search_remote(
        &self,
        _folder: &FolderPath,
        query: &str,
        limit: usize,
    ) -> Result<Vec<MessageUid>> {
        let expanded_query = expand_gmail_or_query(query);
        let url = format!("{}/messages", self.base_url);
        let resp = self
            .http
            .get(&url)
            .query(&[
                ("q", expanded_query.as_str()),
                ("maxResults", &limit.to_string()),
            ])
            .bearer_auth(self.access_token.expose())
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("gmail search: {e}")))?;
        let list: ListMessagesResponse = resp
            .json()
            .await
            .map_err(|e| CoreError::Protocol(format!("gmail search json: {e}")))?;
        Ok(list
            .messages
            .into_iter()
            .map(|m| MessageUid(Self::uid_from_gmail_id(&m.id)))
            .collect())
    }

    async fn set_flags(
        &self,
        _folder: &FolderPath,
        _uid: MessageUid,
        _flags: MessageFlagsUpdate,
    ) -> Result<()> {
        Ok(())
    }

    async fn move_message(
        &self,
        _from: &FolderPath,
        _to: &FolderPath,
        _uid: MessageUid,
    ) -> Result<()> {
        Ok(())
    }

    async fn delete_message(&self, _folder: &FolderPath, _uid: MessageUid) -> Result<()> {
        Ok(())
    }

    async fn save_draft(&self, draft: &DraftRequest) -> Result<MessageUid> {
        let to_hdr = draft
            .to
            .iter()
            .map(|a| a.address.as_str())
            .collect::<Vec<_>>()
            .join(", ");
        let raw = format!(
            "From: {}\r\nTo: {}\r\nSubject: {}\r\n\r\n{}",
            self.account.email.address, to_hdr, draft.subject, draft.text_body
        );
        let url = format!("{}/drafts", self.base_url);
        let resp = self
            .http
            .post(&url)
            .bearer_auth(self.access_token.expose())
            .json(&serde_json::json!({ "message": { "raw": URL_SAFE_NO_PAD.encode(raw.as_bytes()) } }))
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("gmail save draft: {e}")))?;
        if !resp.status().is_success() {
            return Err(CoreError::Protocol(format!(
                "gmail draft status {}",
                resp.status()
            )));
        }
        Ok(MessageUid(
            time::OffsetDateTime::now_utc().unix_timestamp() as u32
        ))
    }

    async fn sync_message_labels(
        &self,
        _folder: &FolderPath,
        uid: MessageUid,
        message_id_header: Option<&str>,
        add_labels: &[String],
        remove_labels: &[String],
    ) -> Result<()> {
        if add_labels.is_empty() && remove_labels.is_empty() {
            return Ok(());
        }

        // Resolve Gmail string message ID from cache, falling back to rfc822msgid search.
        let mut resolved_msg_id = self
            .uid_to_gmail_id
            .read()
            .ok()
            .and_then(|map| map.get(&uid.0).cloned());

        if resolved_msg_id.is_none()
            && let Some(raw_mid) = message_id_header
            && let Some(clean_mid) = sanitize_rfc822_message_id(raw_mid)
        {
            let url = format!("{}/messages", self.base_url);
            let query = format!("rfc822msgid:\"{clean_mid}\"");
            if let Ok(resp) = self
                .http
                .get(&url)
                .query(&[("q", query.as_str()), ("maxResults", "1")])
                .bearer_auth(self.access_token.expose())
                .send()
                .await
                && resp.status().is_success()
                && let Ok(list) = resp.json::<ListMessagesResponse>().await
                && let Some(first) = list.messages.into_iter().next()
            {
                if let Ok(mut map) = self.uid_to_gmail_id.write() {
                    map.insert(uid.0, first.id.clone());
                }
                resolved_msg_id = Some(first.id);
            }
        }

        let Some(msg_id) = resolved_msg_id else {
            return Ok(());
        };

        // Fetch current Gmail labels and build case-insensitive name -> id map for user labels.
        let labels = self.fetch_gmail_labels().await?;
        let mut name_lower_to_id: HashMap<String, String> = HashMap::new();
        {
            let mut cache_guard = self.label_id_to_name.write().ok();
            for label in labels {
                if is_user_gmail_label(&label)
                    && let Ok(clean_name) = plume_core::validate_label_name(&label.name)
                {
                    name_lower_to_id.insert(clean_name.to_lowercase(), label.id.clone());
                    if let Some(ref mut cache) = cache_guard {
                        cache.insert(label.id, clean_name);
                    }
                }
            }
        }

        let mut add_ids = Vec::new();
        let mut add_seen = HashSet::new();
        for raw_name in add_labels {
            let Ok(clean_name) = plume_core::validate_label_name(raw_name) else {
                continue;
            };
            if plume_core::is_system_gmail_label(&clean_name) {
                continue;
            }
            let key = clean_name.to_lowercase();
            let label_id = if let Some(existing) = name_lower_to_id.get(&key) {
                existing.clone()
            } else {
                let url = format!("{}/labels", self.base_url);
                let resp = self
                    .http
                    .post(&url)
                    .bearer_auth(self.access_token.expose())
                    .json(&serde_json::json!({
                        "name": clean_name,
                        "labelListVisibility": "labelShow",
                        "messageListVisibility": "show"
                    }))
                    .send()
                    .await
                    .map_err(|e| CoreError::Network(format!("gmail create label: {e}")))?;
                if resp.status() == reqwest::StatusCode::CONFLICT {
                    let refreshed = self.fetch_gmail_labels().await?;
                    let mut cache_guard = self.label_id_to_name.write().ok();
                    for label in refreshed {
                        if is_user_gmail_label(&label)
                            && let Ok(lbl_name) = plume_core::validate_label_name(&label.name)
                        {
                            name_lower_to_id.insert(lbl_name.to_lowercase(), label.id.clone());
                            if let Some(ref mut cache) = cache_guard {
                                cache.insert(label.id, lbl_name);
                            }
                        }
                    }
                    let Some(existing) = name_lower_to_id.get(&key).cloned() else {
                        continue;
                    };
                    existing
                } else if !resp.status().is_success() {
                    return Err(CoreError::Protocol(format!(
                        "gmail create label status {}",
                        resp.status()
                    )));
                } else {
                    let created: GmailLabel = resp.json().await.map_err(|e| {
                        CoreError::Protocol(format!("gmail create label json: {e}"))
                    })?;
                    name_lower_to_id.insert(key, created.id.clone());
                    if let Ok(mut cache) = self.label_id_to_name.write() {
                        cache.insert(created.id.clone(), created.name.clone());
                    }
                    created.id
                }
            };
            if add_seen.insert(label_id.clone()) {
                add_ids.push(label_id);
            }
        }

        let mut remove_ids = Vec::new();
        let mut remove_seen = HashSet::new();
        for raw_name in remove_labels {
            let Ok(clean_name) = plume_core::validate_label_name(raw_name) else {
                continue;
            };
            if plume_core::is_system_gmail_label(&clean_name) {
                continue;
            }
            if let Some(existing) = name_lower_to_id.get(&clean_name.to_lowercase())
                && remove_seen.insert(existing.clone())
            {
                remove_ids.push(existing.clone());
            }
        }

        if add_ids.is_empty() && remove_ids.is_empty() {
            return Ok(());
        }

        let url = format!("{}/messages/{}/modify", self.base_url, msg_id);
        let resp = self
            .http
            .post(&url)
            .bearer_auth(self.access_token.expose())
            .json(&serde_json::json!({
                "addLabelIds": add_ids,
                "removeLabelIds": remove_ids
            }))
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("gmail modify labels: {e}")))?;
        if !resp.status().is_success() {
            return Err(CoreError::Protocol(format!(
                "gmail modify labels status {}",
                resp.status()
            )));
        }
        Ok(())
    }
}

fn expand_gmail_or_query(query: &str) -> String {
    let sanitized = query.replace(['\r', '\n'], " ");
    let trimmed = sanitized.trim();
    if !trimmed.contains('|') {
        return trimmed.to_owned();
    }
    let tokens = split_gmail_search_tokens(trimmed);
    let mut out = Vec::with_capacity(tokens.len());
    for token in tokens {
        if has_unquoted_pipe(&token) {
            let (prefix, body) = split_operator_prefix(&token);
            let alts = split_or_alternatives(body);
            if alts.len() >= 2 {
                let formatted: Vec<String> = alts.into_iter().map(quote_term_if_needed).collect();
                let group = format!("({})", formatted.join(" OR "));
                out.push(match prefix {
                    Some(p) => format!("{p}{group}"),
                    None => group,
                });
            } else if let Some(only) = alts.into_iter().next() {
                let term = quote_term_if_needed(only);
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

fn split_gmail_search_tokens(query: &str) -> Vec<String> {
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

fn quote_term_if_needed(term: String) -> String {
    if term.chars().any(char::is_whitespace) {
        let escaped = term.replace('"', "\\\"");
        format!(r#""{escaped}""#)
    } else {
        term
    }
}
