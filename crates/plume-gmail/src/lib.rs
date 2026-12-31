use async_trait::async_trait;
use base64::{Engine as _, engine::general_purpose::URL_SAFE_NO_PAD};
use lettre::message::{Attachment, Mailbox, MultiPart, SinglePart, header::ContentType};
use plume_core::{
    AccountConfig, AttachmentMeta, CoreError, DraftRequest, EmailAddress, FetchedMessage,
    FolderInfo, FolderPath, MailBackend, MailSender, MessageFlagsUpdate, MessageUid, Result,
    SecretValue, SendRequest, SpecialUse, SyncDelta,
};
use serde::Deserialize;
use std::collections::{HashMap, HashSet};
use std::sync::RwLock;

pub struct GmailBackend {
    account: AccountConfig,
    access_token: SecretValue,
    base_url: String,
    http: reqwest::Client,
    uid_to_gmail_id: RwLock<HashMap<u32, String>>,
    label_id_to_name: RwLock<HashMap<String, String>>,
}

impl GmailBackend {
    pub fn new(account: AccountConfig, access_token: SecretValue) -> Result<Self> {
        Self::with_base_url(
            account,
            access_token,
            "https://gmail.googleapis.com/gmail/v1/users/me".to_owned(),
        )
    }

    pub fn with_base_url(
        account: AccountConfig,
        access_token: SecretValue,
        base_url: String,
    ) -> Result<Self> {
        let http = plume_oauth::build_http_client(account.proxy.as_deref())?;
        Ok(Self {
            account,
            access_token,
            base_url,
            http,
            uid_to_gmail_id: RwLock::new(HashMap::new()),
            label_id_to_name: RwLock::new(HashMap::new()),
        })
    }

    async fn fetch_gmail_labels(&self) -> Result<Vec<GmailLabel>> {
        let url = format!("{}/labels", self.base_url);
        let resp = self
            .http
            .get(&url)
            .bearer_auth(self.access_token.expose())
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("gmail labels: {e}")))?;
        if !resp.status().is_success() {
            return Err(CoreError::Protocol(format!(
                "gmail labels status {}",
                resp.status()
            )));
        }
        let parsed: LabelsResponse = resp
            .json()
            .await
            .map_err(|e| CoreError::Protocol(format!("gmail labels json: {e}")))?;
        Ok(parsed.labels)
    }

    fn uid_from_gmail_id(id: &str) -> u32 {
        let mut h: u32 = 2166136261;
        for b in id.as_bytes() {
            h ^= u32::from(*b);
            h = h.wrapping_mul(16777619);
        }
        h.max(1)
    }

    fn build_raw_mime(&self, req: &SendRequest) -> Result<Vec<u8>> {
        let from_mailbox = format_mailbox(
            self.account.email.name.as_deref(),
            &self.account.email.address,
        )?;
        let mut builder = lettre::Message::builder()
            .from(from_mailbox)
            .subject(&req.subject)
            .message_id(Some(format!("<{}@plume.local>", uuid::Uuid::new_v4())));

        for to in &req.to {
            builder = builder.to(format_mailbox(to.name.as_deref(), &to.address)?);
        }
        for cc in &req.cc {
            builder = builder.cc(format_mailbox(cc.name.as_deref(), &cc.address)?);
        }
        for bcc in &req.bcc {
            builder = builder.bcc(format_mailbox(bcc.name.as_deref(), &bcc.address)?);
        }
        // Gmail API `messages.send` relies on the `Bcc:` header in `raw` to deliver to
        // BCC recipients (and strips it server-side before delivering to To/Cc).
        if !req.bcc.is_empty() {
            builder = builder.keep_bcc();
        }
        if let Some(reply_to) = &req.in_reply_to {
            builder = builder.in_reply_to(reply_to.clone());
        }
        if !req.references.is_empty() {
            builder = builder.references(req.references.join(" "));
        }

        let body_part = if let Some(html) = &req.html_body {
            MultiPart::alternative_plain_html(req.text_body.clone(), html.clone())
        } else {
            MultiPart::mixed().singlepart(SinglePart::plain(req.text_body.clone()))
        };

        let message = if req.attachments.is_empty() {
            builder
                .multipart(body_part)
                .map_err(|e| CoreError::Protocol(format!("build gmail mime message: {e}")))?
        } else {
            let mut mixed = MultiPart::mixed().multipart(body_part);
            for att in &req.attachments {
                let bytes = std::fs::read(&att.path).map_err(|e| {
                    CoreError::Io(std::io::Error::new(
                        e.kind(),
                        format!("read attachment '{}': {e}", att.filename),
                    ))
                })?;
                let ct = parse_attachment_content_type(&att.content_type)?;
                mixed = mixed.singlepart(Attachment::new(att.filename.clone()).body(bytes, ct));
            }
            builder
                .multipart(mixed)
                .map_err(|e| CoreError::Protocol(format!("build gmail mime w/ attachments: {e}")))?
        };

        Ok(message.formatted())
    }
}

fn parse_attachment_content_type(raw: &str) -> Result<ContentType> {
    match ContentType::parse(raw) {
        Ok(ct) => Ok(ct),
        Err(_) => ContentType::parse("application/octet-stream")
            .map_err(|e| CoreError::Protocol(format!("parse fallback content type: {e}"))),
    }
}

fn format_mailbox(name: Option<&str>, address: &str) -> Result<Mailbox> {
    let addr = address
        .parse()
        .map_err(|e| CoreError::InvalidArgument(format!("invalid email '{address}': {e}")))?;
    Ok(Mailbox::new(name.map(ToOwned::to_owned), addr))
}

#[derive(Deserialize)]
struct LabelsResponse {
    #[serde(default)]
    labels: Vec<GmailLabel>,
}

#[derive(Deserialize)]
struct GmailLabel {
    id: String,
    name: String,
    #[serde(rename = "type", default)]
    r#type: Option<String>,
    #[serde(rename = "messagesUnread", default)]
    messages_unread: u64,
    #[serde(rename = "messagesTotal", default)]
    messages_total: u64,
}

fn is_user_gmail_label(label: &GmailLabel) -> bool {
    match label.r#type.as_deref() {
        Some(kind) => {
            kind.eq_ignore_ascii_case("user") && !plume_core::is_system_gmail_label(&label.id)
        }
        None => !plume_core::is_system_gmail_label(&label.id),
    }
}

#[derive(Deserialize)]
struct ListMessagesResponse {
    #[serde(default)]
    messages: Vec<GmailMessageRef>,
}

#[derive(Deserialize)]
struct GmailMessageRef {
    id: String,
}

#[derive(Deserialize)]
struct GmailMessageRaw {
    id: String,
    #[serde(default)]
    snippet: String,
    #[serde(rename = "labelIds", default)]
    label_ids: Vec<String>,
    #[serde(rename = "internalDate", default)]
    internal_date: Option<String>,
    #[serde(default)]
    payload: Option<GmailPayload>,
}

#[derive(Deserialize)]
struct GmailPayload {
    #[serde(default)]
    headers: Vec<GmailHeader>,
    #[serde(default)]
    body: Option<GmailBody>,
}

#[derive(Deserialize)]
struct GmailHeader {
    name: String,
    value: String,
}

#[derive(Deserialize)]
struct GmailBody {
    #[serde(default)]
    data: Option<String>,
}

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
        let url = format!("{}/messages", self.base_url);
        let resp = self
            .http
            .get(&url)
            .query(&[("q", query), ("maxResults", &limit.to_string())])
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

/// Extracts and validates an RFC 822 `Message-ID` token for safe use in a Gmail
/// `rfc822msgid:"..."` search query.
///
/// If both `<` and `>` exist, extracts the substring inside the first `<...>`.
/// Rejects empty values or any whitespace, control character, `"`, `\`, `<`, `>`,
/// `(`, `)`, `{`, or `}` to prevent Gmail search operator injection.
fn sanitize_rfc822_message_id(raw_mid: &str) -> Option<&str> {
    let candidate = if let Some(start) = raw_mid.find('<')
        && let Some(rel_end) = raw_mid[start + 1..].find('>')
    {
        &raw_mid[start + 1..start + 1 + rel_end]
    } else {
        raw_mid.trim()
    };
    if candidate.is_empty()
        || candidate.chars().any(|c| {
            c.is_whitespace()
                || c.is_control()
                || matches!(c, '"' | '\\' | '<' | '>' | '(' | ')' | '{' | '}')
        })
    {
        return None;
    }
    Some(candidate)
}

#[async_trait]
impl MailSender for GmailBackend {
    async fn send_message(&self, req: &SendRequest) -> Result<Vec<u8>> {
        let raw = self.build_raw_mime(req)?;
        let url = format!("{}/messages/send", self.base_url);
        let resp = self
            .http
            .post(&url)
            .bearer_auth(self.access_token.expose())
            .json(&serde_json::json!({ "raw": URL_SAFE_NO_PAD.encode(&raw) }))
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("gmail send: {e}")))?;
        if !resp.status().is_success() {
            return Err(CoreError::Protocol(format!(
                "gmail send status {}",
                resp.status()
            )));
        }
        Ok(raw)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use plume_core::{AccountColor, AccountId, AccountProtocol};
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    #[tokio::test]
    async fn lists_gmail_labels_from_mock_server() {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = tokio::spawn(async move {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 2048];
            let _ = sock.read(&mut buf).await.unwrap();
            let body = r#"{"labels":[{"id":"INBOX","name":"INBOX","messagesUnread":3,"messagesTotal":25}]}"#;
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        });

        let acct = AccountConfig {
            id: AccountId::new("gmail"),
            display_name: "Gmail".to_owned(),
            email: EmailAddress::new(None, "me@gmail.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::GmailApi,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
            signature: None,
        };
        let backend =
            GmailBackend::with_base_url(acct, SecretValue::new("tok"), format!("http://{addr}"))
                .unwrap();
        let folders = backend.list_folders().await.unwrap();
        assert_eq!(folders.len(), 1);
        assert_eq!(folders[0].special_use, SpecialUse::Inbox);
        assert_eq!(folders[0].unread_count, 3);
        server.await.unwrap();
    }

    #[tokio::test]
    async fn send_message_transmits_rfc5322_mime_with_cc_bcc_threading_and_attachments() {
        use mail_parser::MessageParser;

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let tmp_path = std::env::temp_dir().join(format!("plume-gmail-att-{short}.pdf"));
        let att_bytes = b"%PDF-1.4\n\x00\xffhello-gmail-att";
        std::fs::write(&tmp_path, att_bytes).unwrap();

        let captured_body = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));
        let captured_srv = captured_body.clone();
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = tokio::spawn(async move {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut req_buf = Vec::new();
            let mut chunk = [0u8; 4096];
            loop {
                let n = sock.read(&mut chunk).await.unwrap();
                if n == 0 {
                    break;
                }
                req_buf.extend_from_slice(&chunk[..n]);
                if let Some(pos) = req_buf.windows(4).position(|w| w == b"\r\n\r\n") {
                    let headers_str = String::from_utf8_lossy(&req_buf[..pos]);
                    let content_len = headers_str
                        .lines()
                        .find_map(|l| {
                            let (k, v) = l.split_once(':')?;
                            k.eq_ignore_ascii_case("content-length")
                                .then(|| v.trim().parse::<usize>().ok())
                                .flatten()
                        })
                        .unwrap_or(0);
                    let body_start = pos + 4;
                    if req_buf.len() >= body_start + content_len {
                        let body =
                            String::from_utf8_lossy(&req_buf[body_start..body_start + content_len])
                                .into_owned();
                        *captured_srv.lock().await = body;
                        break;
                    }
                }
            }
            let resp_body = r#"{"id":"gmail-msg-1","threadId":"t1"}"#;
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                resp_body.len(),
                resp_body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        });

        let acct = AccountConfig {
            id: AccountId::new("gmail"),
            display_name: "Gmail".to_owned(),
            email: EmailAddress::new(Some("Jiabin".to_owned()), "me@gmail.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::GmailApi,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
            signature: None,
        };
        let backend =
            GmailBackend::with_base_url(acct, SecretValue::new("tok"), format!("http://{addr}"))
                .unwrap();

        let req = SendRequest {
            account_id: AccountId::new("gmail"),
            idempotency_key: "k-gmail-1".to_owned(),
            to: vec![EmailAddress::new(Some("Bob".to_owned()), "bob@example.com")],
            cc: vec![EmailAddress::new(
                Some("Carol".to_owned()),
                "carol@example.com",
            )],
            bcc: vec![EmailAddress::new(
                Some("Audit".to_owned()),
                "audit@example.com",
            )],
            subject: "季度评审：Plume 附件测试".to_owned(),
            text_body: "Plain body text".to_owned(),
            html_body: Some("<p>HTML body text</p>".to_owned()),
            in_reply_to: Some("<parent-1@example.com>".to_owned()),
            references: vec![
                "<root-0@example.com>".to_owned(),
                "<parent-1@example.com>".to_owned(),
            ],
            attachments: vec![plume_core::OutboxAttachmentRef {
                upload_id: "u1".to_owned(),
                filename: "deck.pdf".to_owned(),
                content_type: "application/pdf".to_owned(),
                path: tmp_path.display().to_string(),
            }],
            undo_window_secs: None,
            send_at_ts: None,
            follow_up_after_secs: None,
            draft_uid: None,
        };

        let raw_returned = backend.send_message(&req).await.unwrap();
        server.await.unwrap();

        let json_body: serde_json::Value =
            serde_json::from_str(&captured_body.lock().await).unwrap();
        let raw_b64 = json_body["raw"].as_str().unwrap();
        let raw_bytes = URL_SAFE_NO_PAD.decode(raw_b64).unwrap();
        assert_eq!(raw_bytes, raw_returned);

        let parsed = MessageParser::default()
            .parse(&raw_bytes)
            .expect("valid RFC 5322 MIME message");
        assert_eq!(parsed.subject(), Some("季度评审：Plume 附件测试"));
        assert_eq!(
            parsed.from().unwrap().first().unwrap().address(),
            Some("me@gmail.com")
        );
        assert_eq!(
            parsed.to().unwrap().first().unwrap().address(),
            Some("bob@example.com")
        );
        assert_eq!(
            parsed.cc().unwrap().first().unwrap().address(),
            Some("carol@example.com")
        );
        assert_eq!(
            parsed.bcc().unwrap().first().unwrap().address(),
            Some("audit@example.com")
        );
        assert_eq!(
            parsed.in_reply_to().and_then(|l| l.first()),
            Some("parent-1@example.com")
        );
        let refs: Vec<&str> = parsed
            .references()
            .map(|l| l.iter().collect())
            .unwrap_or_default();
        assert_eq!(refs, vec!["root-0@example.com", "parent-1@example.com"]);
        assert!(parsed.body_text(0).unwrap().contains("Plain body text"));
        assert!(
            parsed
                .body_html(0)
                .unwrap()
                .contains("<p>HTML body text</p>")
        );

        let atts: Vec<_> = parsed.attachments().collect();
        assert_eq!(atts.len(), 1);
        assert_eq!(atts[0].attachment_name(), Some("deck.pdf"));
        assert_eq!(atts[0].decoded().as_ref(), att_bytes);

        let _ = std::fs::remove_file(&tmp_path);
    }

    #[tokio::test]
    async fn send_message_supports_bcc_only_recipients() {
        use mail_parser::MessageParser;

        let captured_body = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));
        let captured_srv = captured_body.clone();
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = tokio::spawn(async move {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut req_buf = Vec::new();
            let mut chunk = [0u8; 4096];
            loop {
                let n = sock.read(&mut chunk).await.unwrap();
                if n == 0 {
                    break;
                }
                req_buf.extend_from_slice(&chunk[..n]);
                if let Some(pos) = req_buf.windows(4).position(|w| w == b"\r\n\r\n") {
                    let headers_str = String::from_utf8_lossy(&req_buf[..pos]);
                    let content_len = headers_str
                        .lines()
                        .find_map(|l| {
                            let (k, v) = l.split_once(':')?;
                            k.eq_ignore_ascii_case("content-length")
                                .then(|| v.trim().parse::<usize>().ok())
                                .flatten()
                        })
                        .unwrap_or(0);
                    let body_start = pos + 4;
                    if req_buf.len() >= body_start + content_len {
                        let body =
                            String::from_utf8_lossy(&req_buf[body_start..body_start + content_len])
                                .into_owned();
                        *captured_srv.lock().await = body;
                        break;
                    }
                }
            }
            let resp_body = r#"{"id":"gmail-bcc-only","threadId":"t-bcc"}"#;
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                resp_body.len(),
                resp_body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        });

        let acct = AccountConfig {
            id: AccountId::new("gmail"),
            display_name: "Gmail".to_owned(),
            email: EmailAddress::new(Some("Jiabin".to_owned()), "me@gmail.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::GmailApi,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
            signature: None,
        };
        let backend =
            GmailBackend::with_base_url(acct, SecretValue::new("tok"), format!("http://{addr}"))
                .unwrap();

        let req = SendRequest {
            account_id: AccountId::new("gmail"),
            idempotency_key: "k-gmail-bcc-only".to_owned(),
            to: vec![],
            cc: vec![],
            bcc: vec![EmailAddress::new(
                Some("Alice".to_owned()),
                "alice@example.com",
            )],
            subject: "BCC-only announcement".to_owned(),
            text_body: "Confidential update.".to_owned(),
            html_body: None,
            in_reply_to: None,
            references: vec![],
            attachments: vec![],
            undo_window_secs: None,
            send_at_ts: None,
            follow_up_after_secs: None,
            draft_uid: None,
        };

        let raw_returned = backend.send_message(&req).await.unwrap();
        server.await.unwrap();

        let json_body: serde_json::Value =
            serde_json::from_str(&captured_body.lock().await).unwrap();
        let raw_b64 = json_body["raw"].as_str().unwrap();
        let raw_bytes = URL_SAFE_NO_PAD.decode(raw_b64).unwrap();
        assert_eq!(raw_bytes, raw_returned);

        let raw_str = String::from_utf8_lossy(&raw_bytes);
        assert!(
            raw_str.contains("Bcc:") && raw_str.contains("alice@example.com"),
            "raw MIME must preserve Bcc header for Gmail API: {raw_str}"
        );

        let parsed = MessageParser::default()
            .parse(&raw_bytes)
            .expect("valid RFC 5322 MIME message");
        assert!(parsed.to().is_none());
        assert_eq!(
            parsed.bcc().unwrap().first().unwrap().address(),
            Some("alice@example.com")
        );
    }

    #[tokio::test]
    async fn sync_folder_extracts_authentication_results_and_reply_to() {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = tokio::spawn(async move {
            for _ in 0..3 {
                let (mut sock, _) = listener.accept().await.unwrap();
                let mut buf = [0u8; 4096];
                let n = sock.read(&mut buf).await.unwrap();
                let req = String::from_utf8_lossy(&buf[..n]);
                let first_line = req.lines().next().unwrap_or("");
                let body = if first_line.starts_with("GET /labels") {
                    r#"{"labels":[]}"#.to_owned()
                } else if first_line.starts_with("GET /messages?") {
                    r#"{"messages":[{"id":"m-sec-1"}]}"#.to_owned()
                } else if first_line.starts_with("GET /messages/m-sec-1") {
                    serde_json::json!({
                        "id": "m-sec-1",
                        "snippet": "Verify now",
                        "labelIds": ["INBOX", "UNREAD"],
                        "internalDate": "1700000000000",
                        "payload": {
                            "headers": [
                                { "name": "Authentication-Results", "value": "mx.google.com; spf=fail; dkim=pass; dmarc=fail" },
                                { "name": "Authentication-Results", "value": "relay.other.example; spf=pass; dkim=pass; dmarc=pass" },
                                { "name": "From", "value": "alert@example.com" },
                                { "name": "Reply-To", "value": "Verify Support <verify@reply.example>" },
                                { "name": "Subject", "value": "Security Alert" }
                            ],
                            "body": { "data": URL_SAFE_NO_PAD.encode("Body text") }
                        }
                    })
                    .to_string()
                } else {
                    panic!("unexpected gmail request: {first_line}");
                };
                let resp = format!(
                    "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                    body.len(),
                    body
                );
                sock.write_all(resp.as_bytes()).await.unwrap();
            }
        });

        let acct = AccountConfig {
            id: AccountId::new("gmail"),
            display_name: "Gmail".to_owned(),
            email: EmailAddress::new(None, "me@gmail.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::GmailApi,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
            signature: None,
        };
        let backend =
            GmailBackend::with_base_url(acct, SecretValue::new("tok"), format!("http://{addr}"))
                .unwrap();
        let delta = backend
            .sync_folder(&FolderPath::new("INBOX"), None, 10)
            .await
            .unwrap();
        server.await.unwrap();

        assert_eq!(delta.messages.len(), 1);
        let msg = &delta.messages[0];
        let auth_raw = msg
            .authentication_results
            .as_deref()
            .expect("Authentication-Results must be extracted");
        let auth = plume_core::parse_authentication_results(Some(auth_raw));
        assert_eq!(auth.spf, plume_core::AuthCheckStatus::Fail);
        assert_eq!(auth.dkim, plume_core::AuthCheckStatus::Pass);
        assert_eq!(auth.dmarc, plume_core::AuthCheckStatus::Fail);
        assert_eq!(msg.reply_to.as_deref(), Some("verify@reply.example"));
    }

    #[tokio::test]
    async fn sync_folder_parses_from_display_name_and_quoted_angle_smuggling() {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = tokio::spawn(async move {
            for _ in 0..3 {
                let (mut sock, _) = listener.accept().await.unwrap();
                let mut buf = [0u8; 4096];
                let n = sock.read(&mut buf).await.unwrap();
                let req = String::from_utf8_lossy(&buf[..n]);
                let first_line = req.lines().next().unwrap_or("");
                let body = if first_line.starts_with("GET /labels") {
                    r#"{"labels":[]}"#.to_owned()
                } else if first_line.starts_with("GET /messages?") {
                    r#"{"messages":[{"id":"m-spoof-1"}]}"#.to_owned()
                } else if first_line.starts_with("GET /messages/m-spoof-1") {
                    serde_json::json!({
                        "id": "m-spoof-1",
                        "snippet": "Wire transfer needed",
                        "labelIds": ["INBOX", "UNREAD"],
                        "internalDate": "1700000000000",
                        "payload": {
                            "headers": [
                                { "name": "From", "value": "\"<ceo@acme.com>\" <attacker@gmail.com>" },
                                { "name": "Reply-To", "value": "\"<finance@acme.com>\" <collect@evil.example>" },
                                { "name": "Subject", "value": "Urgent transfer" }
                            ],
                            "body": { "data": URL_SAFE_NO_PAD.encode("Body text") }
                        }
                    })
                    .to_string()
                } else {
                    panic!("unexpected gmail request: {first_line}");
                };
                let resp = format!(
                    "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                    body.len(),
                    body
                );
                sock.write_all(resp.as_bytes()).await.unwrap();
            }
        });

        let acct = AccountConfig {
            id: AccountId::new("gmail"),
            display_name: "Gmail".to_owned(),
            email: EmailAddress::new(None, "me@gmail.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::GmailApi,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
            signature: None,
        };
        let backend =
            GmailBackend::with_base_url(acct, SecretValue::new("tok"), format!("http://{addr}"))
                .unwrap();
        let delta = backend
            .sync_folder(&FolderPath::new("INBOX"), None, 10)
            .await
            .unwrap();
        server.await.unwrap();

        assert_eq!(delta.messages.len(), 1);
        let msg = &delta.messages[0];
        assert_eq!(msg.from.name.as_deref(), Some("<ceo@acme.com>"));
        assert_eq!(msg.from.address, "attacker@gmail.com");
        assert_eq!(msg.reply_to.as_deref(), Some("collect@evil.example"));

        let report = plume_core::analyze_message_security(&plume_core::SecurityAnalysisInput {
            from_name: msg.from.name.as_deref(),
            from_addr: &msg.from.address,
            reply_to: msg.reply_to.as_deref(),
            ..Default::default()
        });
        assert_eq!(report.risk_level, plume_core::SecurityRiskLevel::High);
        assert!(
            report
                .signals
                .iter()
                .any(|s| s.kind == plume_core::SecuritySignalKind::DisplayNameSpoof)
        );
    }

    async fn read_http_request(sock: &mut tokio::net::TcpStream) -> (String, String) {
        let mut req_buf = Vec::new();
        let mut chunk = [0u8; 4096];
        loop {
            let n = sock.read(&mut chunk).await.unwrap();
            if n == 0 {
                break;
            }
            req_buf.extend_from_slice(&chunk[..n]);
            if let Some(pos) = req_buf.windows(4).position(|w| w == b"\r\n\r\n") {
                let headers_str = String::from_utf8_lossy(&req_buf[..pos]).into_owned();
                let content_len = headers_str
                    .lines()
                    .find_map(|l| {
                        let (k, v) = l.split_once(':')?;
                        k.eq_ignore_ascii_case("content-length")
                            .then(|| v.trim().parse::<usize>().ok())
                            .flatten()
                    })
                    .unwrap_or(0);
                let body_start = pos + 4;
                if req_buf.len() >= body_start + content_len {
                    let first_line = headers_str.lines().next().unwrap_or("").to_owned();
                    let body =
                        String::from_utf8_lossy(&req_buf[body_start..body_start + content_len])
                            .into_owned();
                    return (first_line, body);
                }
            }
        }
        (String::new(), String::new())
    }

    fn test_gmail_account() -> AccountConfig {
        AccountConfig {
            id: AccountId::new("gmail"),
            display_name: "Gmail".to_owned(),
            email: EmailAddress::new(None, "me@gmail.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::GmailApi,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
            signature: None,
        }
    }

    #[tokio::test]
    async fn sync_folder_hydrates_user_labels_and_skips_system_labels() {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = tokio::spawn(async move {
            for _ in 0..3 {
                let (mut sock, _) = listener.accept().await.unwrap();
                let (first_line, _) = read_http_request(&mut sock).await;
                let body = if first_line.starts_with("GET /labels") {
                    serde_json::json!({
                        "labels": [
                            { "id": "INBOX", "name": "INBOX", "type": "system" },
                            { "id": "UNREAD", "name": "UNREAD", "type": "system" },
                            { "id": "CATEGORY_PERSONAL", "name": "Personal", "type": "system" },
                            { "id": "Label_vip", "name": "VIP", "type": "user" },
                            { "id": "Label_cn", "name": "重要项目", "type": "user" }
                        ]
                    })
                    .to_string()
                } else if first_line.starts_with("GET /messages?") {
                    r#"{"messages":[{"id":"m-lbl-1"}]}"#.to_owned()
                } else if first_line.starts_with("GET /messages/m-lbl-1") {
                    serde_json::json!({
                        "id": "m-lbl-1",
                        "snippet": "Quarterly update",
                        "labelIds": ["INBOX", "UNREAD", "CATEGORY_PERSONAL", "Label_vip", "Label_cn", "Label_vip"],
                        "internalDate": "1700000000000",
                        "payload": {
                            "headers": [
                                { "name": "From", "value": "boss@example.com" },
                                { "name": "Subject", "value": "Q4 Review" }
                            ],
                            "body": { "data": URL_SAFE_NO_PAD.encode("Body text") }
                        }
                    })
                    .to_string()
                } else {
                    panic!("unexpected gmail request: {first_line}");
                };
                let resp = format!(
                    "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                    body.len(),
                    body
                );
                sock.write_all(resp.as_bytes()).await.unwrap();
            }
        });

        let backend = GmailBackend::with_base_url(
            test_gmail_account(),
            SecretValue::new("tok"),
            format!("http://{addr}"),
        )
        .unwrap();
        let delta = backend
            .sync_folder(&FolderPath::new("INBOX"), None, 10)
            .await
            .unwrap();
        server.await.unwrap();

        assert_eq!(delta.messages.len(), 1);
        assert_eq!(
            delta.messages[0].remote_labels,
            vec!["VIP".to_owned(), "重要项目".to_owned()]
        );
    }

    #[tokio::test]
    async fn sync_message_labels_resolves_creates_and_modifies_cached_uid() {
        let captured_create =
            std::sync::Arc::new(tokio::sync::Mutex::new(None::<serde_json::Value>));
        let captured_modify =
            std::sync::Arc::new(tokio::sync::Mutex::new(None::<serde_json::Value>));
        let create_srv = captured_create.clone();
        let modify_srv = captured_modify.clone();

        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = tokio::spawn(async move {
            // 3 requests for sync_folder + 3 requests for sync_message_labels (GET /labels, POST /labels, POST /modify)
            for _ in 0..6 {
                let (mut sock, _) = listener.accept().await.unwrap();
                let (first_line, req_body) = read_http_request(&mut sock).await;
                let body = if first_line.starts_with("GET /labels") {
                    serde_json::json!({
                        "labels": [
                            { "id": "INBOX", "name": "INBOX", "type": "system" },
                            { "id": "Label_vip", "name": "VIP", "type": "user" },
                            { "id": "Label_old", "name": "Old Tag", "type": "user" }
                        ]
                    })
                    .to_string()
                } else if first_line.starts_with("GET /messages?") {
                    r#"{"messages":[{"id":"m-cached-1"}]}"#.to_owned()
                } else if first_line.starts_with("GET /messages/m-cached-1") {
                    serde_json::json!({
                        "id": "m-cached-1",
                        "snippet": "Hello",
                        "labelIds": ["INBOX", "Label_old"],
                        "internalDate": "1700000000000",
                        "payload": {
                            "headers": [
                                { "name": "From", "value": "alice@example.com" },
                                { "name": "Subject", "value": "Hi" }
                            ],
                            "body": { "data": URL_SAFE_NO_PAD.encode("Hi") }
                        }
                    })
                    .to_string()
                } else if first_line.starts_with("POST /labels") {
                    *create_srv.lock().await = Some(serde_json::from_str(&req_body).unwrap());
                    serde_json::json!({
                        "id": "Label_new",
                        "name": "重要项目",
                        "type": "user"
                    })
                    .to_string()
                } else if first_line.starts_with("POST /messages/m-cached-1/modify") {
                    *modify_srv.lock().await = Some(serde_json::from_str(&req_body).unwrap());
                    r#"{"id":"m-cached-1"}"#.to_owned()
                } else {
                    panic!("unexpected gmail request: {first_line}");
                };
                let resp = format!(
                    "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                    body.len(),
                    body
                );
                sock.write_all(resp.as_bytes()).await.unwrap();
            }
        });

        let backend = GmailBackend::with_base_url(
            test_gmail_account(),
            SecretValue::new("tok"),
            format!("http://{addr}"),
        )
        .unwrap();
        let delta = backend
            .sync_folder(&FolderPath::new("INBOX"), None, 10)
            .await
            .unwrap();
        let uid = delta.messages[0].uid;

        backend
            .sync_message_labels(
                &FolderPath::new("INBOX"),
                uid,
                None,
                &["vip".to_owned(), "重要项目".to_owned()],
                &["old tag".to_owned()],
            )
            .await
            .unwrap();
        server.await.unwrap();

        let created_req = captured_create
            .lock()
            .await
            .clone()
            .expect("POST /labels should be called for missing label");
        assert_eq!(created_req["name"], "重要项目");
        assert_eq!(created_req["labelListVisibility"], "labelShow");
        assert_eq!(created_req["messageListVisibility"], "show");

        let modify_req = captured_modify
            .lock()
            .await
            .clone()
            .expect("POST /messages/{id}/modify should be called");
        assert_eq!(
            modify_req["addLabelIds"],
            serde_json::json!(["Label_vip", "Label_new"])
        );
        assert_eq!(
            modify_req["removeLabelIds"],
            serde_json::json!(["Label_old"])
        );
    }

    #[tokio::test]
    async fn sync_message_labels_falls_back_to_rfc822msgid_lookup() {
        let captured_query = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));
        let captured_modify =
            std::sync::Arc::new(tokio::sync::Mutex::new(None::<serde_json::Value>));
        let query_srv = captured_query.clone();
        let modify_srv = captured_modify.clone();

        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = tokio::spawn(async move {
            // 3 requests: GET /messages?q=rfc822msgid..., GET /labels, POST /messages/m-fb-42/modify
            for _ in 0..3 {
                let (mut sock, _) = listener.accept().await.unwrap();
                let (first_line, req_body) = read_http_request(&mut sock).await;
                let body = if first_line.starts_with("GET /messages?") {
                    *query_srv.lock().await = first_line.clone();
                    r#"{"messages":[{"id":"m-fb-42"}]}"#.to_owned()
                } else if first_line.starts_with("GET /labels") {
                    serde_json::json!({
                        "labels": [
                            { "id": "Label_vip", "name": "VIP", "type": "user" }
                        ]
                    })
                    .to_string()
                } else if first_line.starts_with("POST /messages/m-fb-42/modify") {
                    *modify_srv.lock().await = Some(serde_json::from_str(&req_body).unwrap());
                    r#"{"id":"m-fb-42"}"#.to_owned()
                } else {
                    panic!("unexpected gmail request: {first_line}");
                };
                let resp = format!(
                    "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                    body.len(),
                    body
                );
                sock.write_all(resp.as_bytes()).await.unwrap();
            }
        });

        let backend = GmailBackend::with_base_url(
            test_gmail_account(),
            SecretValue::new("tok"),
            format!("http://{addr}"),
        )
        .unwrap();

        backend
            .sync_message_labels(
                &FolderPath::new("INBOX"),
                MessageUid(99999),
                Some("<msg-abc-123@example.com>"),
                &["VIP".to_owned()],
                &[],
            )
            .await
            .unwrap();
        server.await.unwrap();

        let query_line = captured_query.lock().await.clone();
        assert!(
            query_line.contains("rfc822msgid") && query_line.contains("msg-abc-123"),
            "fallback query should search by rfc822msgid: {query_line}"
        );
        assert!(
            !query_line.contains("%3C") && !query_line.contains('<'),
            "angle brackets should be stripped from rfc822msgid: {query_line}"
        );

        let modify_req = captured_modify
            .lock()
            .await
            .clone()
            .expect("POST /messages/m-fb-42/modify should be called");
        assert_eq!(modify_req["addLabelIds"], serde_json::json!(["Label_vip"]));
        assert_eq!(modify_req["removeLabelIds"], serde_json::json!([]));
    }

    #[tokio::test]
    async fn sync_message_labels_rejects_hostile_rfc822msgid_without_issuing_http_requests() {
        let request_count = std::sync::Arc::new(std::sync::atomic::AtomicUsize::new(0));
        let count_srv = request_count.clone();

        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = tokio::spawn(async move {
            if let Ok(Ok((mut sock, _))) =
                tokio::time::timeout(std::time::Duration::from_millis(150), listener.accept()).await
            {
                count_srv.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
                let _ = read_http_request(&mut sock).await;
                let resp = "HTTP/1.1 500 Internal Server Error\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
                let _ = sock.write_all(resp.as_bytes()).await;
            }
        });

        let backend = GmailBackend::with_base_url(
            test_gmail_account(),
            SecretValue::new("tok"),
            format!("http://{addr}"),
        )
        .unwrap();

        for hostile in [
            "<x@y OR is:starred>",
            "<x@y\" OR is:starred>",
            "<x@y\r\n>",
            "<>",
            "   ",
            "<a@b(c)>",
            "<a@b\\c>",
        ] {
            backend
                .sync_message_labels(
                    &FolderPath::new("INBOX"),
                    MessageUid(88888),
                    Some(hostile),
                    &["VIP".to_owned()],
                    &[],
                )
                .await
                .unwrap();
        }
        server.await.unwrap();

        assert_eq!(
            request_count.load(std::sync::atomic::Ordering::SeqCst),
            0,
            "hostile Message-ID must be rejected before issuing any Gmail HTTP request"
        );
    }

    #[tokio::test]
    async fn sync_message_labels_skips_system_labels_and_recovers_on_409_conflict() {
        let created_names = std::sync::Arc::new(tokio::sync::Mutex::new(Vec::<String>::new()));
        let captured_modify =
            std::sync::Arc::new(tokio::sync::Mutex::new(None::<serde_json::Value>));
        let created_srv = created_names.clone();
        let modify_srv = captured_modify.clone();

        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = tokio::spawn(async move {
            let mut get_labels_calls = 0usize;
            // 3 requests for sync_folder + 4 requests for sync_message_labels:
            // GET /labels (initial), POST /labels (Finance -> 409), GET /labels (refetch), POST /modify
            for _ in 0..7 {
                let (mut sock, _) = listener.accept().await.unwrap();
                let (first_line, req_body) = read_http_request(&mut sock).await;
                let (status, body) = if first_line.starts_with("GET /labels") {
                    get_labels_calls += 1;
                    if get_labels_calls <= 2 {
                        (
                            "200 OK",
                            serde_json::json!({
                                "labels": [
                                    { "id": "INBOX", "name": "INBOX", "type": "system" },
                                    { "id": "IMPORTANT", "name": "IMPORTANT", "type": "system" }
                                ]
                            })
                            .to_string(),
                        )
                    } else {
                        (
                            "200 OK",
                            serde_json::json!({
                                "labels": [
                                    { "id": "INBOX", "name": "INBOX", "type": "system" },
                                    { "id": "IMPORTANT", "name": "IMPORTANT", "type": "system" },
                                    { "id": "Label_fin", "name": "Finance", "type": "user" }
                                ]
                            })
                            .to_string(),
                        )
                    }
                } else if first_line.starts_with("GET /messages?") {
                    ("200 OK", r#"{"messages":[{"id":"m-sys-1"}]}"#.to_owned())
                } else if first_line.starts_with("GET /messages/m-sys-1") {
                    (
                        "200 OK",
                        serde_json::json!({
                            "id": "m-sys-1",
                            "snippet": "Hello",
                            "labelIds": ["INBOX"],
                            "internalDate": "1700000000000",
                            "payload": {
                                "headers": [
                                    { "name": "From", "value": "alice@example.com" },
                                    { "name": "Subject", "value": "Hi" }
                                ],
                                "body": { "data": URL_SAFE_NO_PAD.encode("Hi") }
                            }
                        })
                        .to_string(),
                    )
                } else if first_line.starts_with("POST /labels") {
                    let v: serde_json::Value = serde_json::from_str(&req_body).unwrap();
                    created_srv
                        .lock()
                        .await
                        .push(v["name"].as_str().unwrap_or_default().to_owned());
                    (
                        "409 Conflict",
                        r#"{"error":{"code":409,"message":"Label name exists or conflicts"}}"#
                            .to_owned(),
                    )
                } else if first_line.starts_with("POST /messages/m-sys-1/modify") {
                    *modify_srv.lock().await = Some(serde_json::from_str(&req_body).unwrap());
                    ("200 OK", r#"{"id":"m-sys-1"}"#.to_owned())
                } else {
                    panic!("unexpected gmail request: {first_line}");
                };
                let resp = format!(
                    "HTTP/1.1 {status}\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                    body.len(),
                    body
                );
                sock.write_all(resp.as_bytes()).await.unwrap();
            }
        });

        let backend = GmailBackend::with_base_url(
            test_gmail_account(),
            SecretValue::new("tok"),
            format!("http://{addr}"),
        )
        .unwrap();
        let delta = backend
            .sync_folder(&FolderPath::new("INBOX"), None, 10)
            .await
            .unwrap();
        let uid = delta.messages[0].uid;

        backend
            .sync_message_labels(
                &FolderPath::new("INBOX"),
                uid,
                None,
                &["Important".to_owned(), "Finance".to_owned()],
                &["Starred".to_owned()],
            )
            .await
            .unwrap();
        server.await.unwrap();

        let posted = created_names.lock().await.clone();
        assert_eq!(
            posted,
            vec!["Finance".to_owned()],
            "must skip system label 'Important' and only POST /labels for 'Finance'"
        );

        let modify_req = captured_modify
            .lock()
            .await
            .clone()
            .expect("POST /messages/m-sys-1/modify should be called after 409 recovery");
        assert_eq!(modify_req["addLabelIds"], serde_json::json!(["Label_fin"]));
        assert_eq!(modify_req["removeLabelIds"], serde_json::json!([]));
    }

    #[test]
    fn build_raw_mime_falls_back_to_octet_stream_on_invalid_attachment_mime() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let tmp_path = std::env::temp_dir().join(format!("plume-gmail-bad-mime-{short}.bin"));
        std::fs::write(&tmp_path, b"raw-bytes").unwrap();

        let acct = AccountConfig {
            id: AccountId::new("gmail"),
            display_name: "Gmail".to_owned(),
            email: EmailAddress::new(Some("Jiabin".to_owned()), "me@gmail.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::GmailApi,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
            signature: None,
        };
        let backend = GmailBackend::new(acct, SecretValue::new("tok")).unwrap();
        let req = SendRequest {
            account_id: AccountId::new("gmail"),
            idempotency_key: "k-bad-mime".to_owned(),
            to: vec![EmailAddress::new(None, "bob@example.com")],
            cc: vec![],
            bcc: vec![],
            subject: "Fallback MIME".to_owned(),
            text_body: "Body".to_owned(),
            html_body: None,
            in_reply_to: None,
            references: vec![],
            attachments: vec![plume_core::OutboxAttachmentRef {
                upload_id: "u1".to_owned(),
                filename: "blob.bin".to_owned(),
                content_type: "invalid///mime;type".to_owned(),
                path: tmp_path.display().to_string(),
            }],
            undo_window_secs: None,
            send_at_ts: None,
            follow_up_after_secs: None,
            draft_uid: None,
        };

        let raw = backend.build_raw_mime(&req).unwrap();
        let raw_str = String::from_utf8(raw).unwrap();
        assert!(raw_str.contains("Content-Type: application/octet-stream"));
        assert!(raw_str.contains("filename=\"blob.bin\""));
        let _ = std::fs::remove_file(&tmp_path);
    }
}
