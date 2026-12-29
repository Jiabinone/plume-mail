use async_trait::async_trait;
use base64::{Engine as _, engine::general_purpose::URL_SAFE_NO_PAD};
use lettre::message::{
    Attachment, Mailbox, MultiPart, SinglePart,
    header::ContentType,
};
use plume_core::{
    AccountConfig, AttachmentMeta, CoreError, DraftRequest, EmailAddress, FetchedMessage,
    FolderInfo, FolderPath, MailBackend, MailSender, MessageFlagsUpdate, MessageUid, Result,
    SecretValue, SendRequest, SpecialUse, SyncDelta,
};
use serde::Deserialize;

pub struct GmailBackend {
    account: AccountConfig,
    access_token: SecretValue,
    base_url: String,
    http: reqwest::Client,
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
        })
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
                let ct = ContentType::parse(&att.content_type)
                    .unwrap_or_else(|_| ContentType::parse("application/octet-stream").unwrap());
                mixed = mixed.singlepart(Attachment::new(att.filename.clone()).body(bytes, ct));
            }
            builder
                .multipart(mixed)
                .map_err(|e| CoreError::Protocol(format!("build gmail mime w/ attachments: {e}")))?
        };

        Ok(message.formatted())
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
    #[serde(rename = "messagesUnread", default)]
    messages_unread: u64,
    #[serde(rename = "messagesTotal", default)]
    messages_total: u64,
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
        Ok(parsed
            .labels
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
                        let body = String::from_utf8_lossy(
                            &req_buf[body_start..body_start + content_len],
                        )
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
            cc: vec![EmailAddress::new(Some("Carol".to_owned()), "carol@example.com")],
            bcc: vec![EmailAddress::new(Some("Audit".to_owned()), "audit@example.com")],
            subject: "季度评审：Plume 附件测试".to_owned(),
            text_body: "Plain body text".to_owned(),
            html_body: Some("<p>HTML body text</p>".to_owned()),
            in_reply_to: Some("<parent-1@example.com>".to_owned()),
            references: vec!["<root-0@example.com>".to_owned(), "<parent-1@example.com>".to_owned()],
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
        assert!(parsed.body_html(0).unwrap().contains("<p>HTML body text</p>"));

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
                        let body = String::from_utf8_lossy(
                            &req_buf[body_start..body_start + content_len],
                        )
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
            for _ in 0..2 {
                let (mut sock, _) = listener.accept().await.unwrap();
                let mut buf = [0u8; 4096];
                let n = sock.read(&mut buf).await.unwrap();
                let req = String::from_utf8_lossy(&buf[..n]);
                let first_line = req.lines().next().unwrap_or("");
                let body = if first_line.starts_with("GET /messages?") {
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
            for _ in 0..2 {
                let (mut sock, _) = listener.accept().await.unwrap();
                let mut buf = [0u8; 4096];
                let n = sock.read(&mut buf).await.unwrap();
                let req = String::from_utf8_lossy(&buf[..n]);
                let first_line = req.lines().next().unwrap_or("");
                let body = if first_line.starts_with("GET /messages?") {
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
        assert!(report
            .signals
            .iter()
            .any(|s| s.kind == plume_core::SecuritySignalKind::DisplayNameSpoof));
    }
}
