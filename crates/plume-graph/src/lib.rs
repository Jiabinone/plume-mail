use async_trait::async_trait;
use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use plume_core::{
    AccountConfig, AttachmentMeta, CoreError, DraftRequest, EmailAddress, FetchedMessage,
    FolderInfo, FolderPath, MailBackend, MailSender, MessageFlagsUpdate, MessageUid, Result,
    SecretValue, SendRequest, SpecialUse, SyncDelta,
};
use serde::Deserialize;

mod search;

pub struct GraphBackend {
    account: AccountConfig,
    access_token: SecretValue,
    base_url: String,
    http: reqwest::Client,
}

impl GraphBackend {
    pub fn new(account: AccountConfig, access_token: SecretValue) -> Result<Self> {
        Self::with_base_url(
            account,
            access_token,
            "https://graph.microsoft.com/v1.0/me".to_owned(),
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

    fn uid_from_id(id: &str) -> u32 {
        let mut h: u32 = 2166136261;
        for b in id.as_bytes() {
            h ^= u32::from(*b);
            h = h.wrapping_mul(16777619);
        }
        h.max(1)
    }
}

#[derive(Deserialize)]
struct GraphFoldersResp {
    #[serde(default)]
    value: Vec<GraphFolder>,
}

#[derive(Deserialize)]
struct GraphFolder {
    id: String,
    #[serde(rename = "displayName")]
    display_name: String,
    #[serde(rename = "unreadItemCount", default)]
    unread_item_count: u64,
    #[serde(rename = "totalItemCount", default)]
    total_item_count: u64,
}

#[derive(Deserialize)]
struct GraphMessagesResp {
    #[serde(default)]
    value: Vec<GraphMessage>,
}

#[derive(Deserialize)]
struct GraphMessage {
    id: String,
    #[serde(default)]
    subject: Option<String>,
    #[serde(rename = "bodyPreview", default)]
    body_preview: String,
    #[serde(rename = "isRead", default)]
    is_read: bool,
    #[serde(rename = "isDraft", default)]
    is_draft: bool,
    #[serde(default)]
    from: Option<GraphRecipient>,
    #[serde(rename = "replyTo", default)]
    reply_to: Vec<GraphRecipient>,
    #[serde(default)]
    body: Option<GraphBody>,
    #[serde(rename = "internetMessageHeaders", default)]
    internet_message_headers: Vec<GraphHeader>,
}

#[derive(Deserialize)]
struct GraphHeader {
    name: String,
    value: String,
}

#[derive(Deserialize)]
struct GraphRecipient {
    #[serde(rename = "emailAddress")]
    email_address: GraphEmailAddress,
}

#[derive(Deserialize)]
struct GraphEmailAddress {
    name: Option<String>,
    address: String,
}

#[derive(Deserialize)]
struct GraphBody {
    #[serde(rename = "contentType")]
    content_type: String,
    content: String,
}

#[async_trait]
impl MailBackend for GraphBackend {
    async fn list_folders(&self) -> Result<Vec<FolderInfo>> {
        let url = format!("{}/mailFolders", self.base_url);
        let resp = self
            .http
            .get(&url)
            .bearer_auth(self.access_token.expose())
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("graph folders: {e}")))?;
        if !resp.status().is_success() {
            return Err(CoreError::Protocol(format!(
                "graph folders status {}",
                resp.status()
            )));
        }
        let parsed: GraphFoldersResp = resp
            .json()
            .await
            .map_err(|e| CoreError::Protocol(format!("graph folders json: {e}")))?;
        Ok(parsed
            .value
            .into_iter()
            .map(|f| {
                let lower = f.display_name.to_ascii_lowercase();
                let special_use = if lower.contains("inbox") {
                    SpecialUse::Inbox
                } else if lower.contains("sent") {
                    SpecialUse::Sent
                } else if lower.contains("draft") {
                    SpecialUse::Drafts
                } else if lower.contains("deleted") || lower.contains("trash") {
                    SpecialUse::Trash
                } else if lower.contains("archive") {
                    SpecialUse::Archive
                } else if lower.contains("junk") {
                    SpecialUse::Junk
                } else {
                    SpecialUse::Custom
                };
                FolderInfo {
                    account_id: self.account.id.clone(),
                    path: FolderPath::new(f.id),
                    display_name: f.display_name,
                    special_use,
                    unread_count: f.unread_item_count,
                    total_count: f.total_item_count,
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
            "{}/mailFolders/{}/messages?$top={limit}&$select=id,subject,bodyPreview,isRead,isDraft,from,replyTo,body,internetMessageHeaders",
            self.base_url,
            folder.as_str()
        );
        let resp = self
            .http
            .get(&url)
            .bearer_auth(self.access_token.expose())
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("graph sync: {e}")))?;
        if !resp.status().is_success() {
            return Err(CoreError::Protocol(format!(
                "graph sync status {}",
                resp.status()
            )));
        }
        let parsed: GraphMessagesResp = resp
            .json()
            .await
            .map_err(|e| CoreError::Protocol(format!("graph sync json: {e}")))?;
        let now = time::OffsetDateTime::now_utc().unix_timestamp();
        let messages: Vec<FetchedMessage> = parsed
            .value
            .into_iter()
            .map(|m| {
                let uid = Self::uid_from_id(&m.id);
                let from = m
                    .from
                    .map(|r| EmailAddress::new(r.email_address.name, r.email_address.address))
                    .unwrap_or_else(|| EmailAddress::new(None, "unknown@outlook.com"));
                let (text_body, html_body) = match m.body {
                    Some(b) if b.content_type.eq_ignore_ascii_case("html") => {
                        (m.body_preview.clone(), Some(b.content))
                    }
                    Some(b) => (b.content, None),
                    None => (m.body_preview.clone(), None),
                };
                let auth_headers: Vec<&str> = m
                    .internet_message_headers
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
                let reply_to = m
                    .reply_to
                    .into_iter()
                    .map(|r| r.email_address.address.trim().to_owned())
                    .find(|addr| !addr.is_empty())
                    .or_else(|| {
                        m.internet_message_headers
                            .iter()
                            .find(|h| h.name.eq_ignore_ascii_case("Reply-To"))
                            .and_then(|h| {
                                let trimmed = h.value.trim();
                                if trimmed.is_empty() {
                                    None
                                } else {
                                    plume_core::security::normalize_email_address(trimmed)
                                        .or_else(|| Some(trimmed.to_owned()))
                                }
                            })
                    });
                FetchedMessage {
                    uid: MessageUid(uid),
                    message_id_header: Some(m.id),
                    in_reply_to: None,
                    references: vec![],
                    subject: m.subject.unwrap_or_else(|| "(No Subject)".to_owned()),
                    from,
                    to: vec![],
                    cc: vec![],
                    date_ts: now,
                    snippet: m.body_preview,
                    text_body,
                    html_body,
                    is_read: m.is_read,
                    is_starred: false,
                    is_draft: m.is_draft,
                    is_automated: false,
                    list_unsubscribe: None,
                    list_unsubscribe_post: None,
                    authentication_results,
                    reply_to,
                    attachments: vec![],
                    raw_size: 0,
                    remote_labels: Vec::new(),
                }
            })
            .collect();
        Ok(SyncDelta {
            uid_validity: None,
            highest_uid: messages.iter().map(|m| m.uid.0).max(),
            messages,
        })
    }

    async fn fetch_message(&self, _folder: &FolderPath, uid: MessageUid) -> Result<FetchedMessage> {
        Err(CoreError::NotFound(format!(
            "graph fetch uid {uid} not cached"
        )))
    }

    async fn fetch_attachment(
        &self,
        _folder: &FolderPath,
        uid: MessageUid,
        part_id: &str,
    ) -> Result<(AttachmentMeta, Vec<u8>)> {
        Err(CoreError::NotFound(format!(
            "graph attachment {uid}/{part_id}"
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
            .query(&[
                ("$search", search::build_graph_search_param(query)),
                ("$top", limit.to_string()),
            ])
            .bearer_auth(self.access_token.expose())
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("graph search: {e}")))?;
        let parsed: GraphMessagesResp = resp
            .json()
            .await
            .map_err(|e| CoreError::Protocol(format!("graph search json: {e}")))?;
        Ok(parsed
            .value
            .into_iter()
            .map(|m| MessageUid(Self::uid_from_id(&m.id)))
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
        let url = format!("{}/messages", self.base_url);
        let to_recips: Vec<_> = draft
            .to
            .iter()
            .map(
                |a| serde_json::json!({ "emailAddress": { "address": a.address, "name": a.name } }),
            )
            .collect();
        let resp = self
            .http
            .post(&url)
            .bearer_auth(self.access_token.expose())
            .json(&serde_json::json!({
                "subject": draft.subject,
                "body": { "contentType": "Text", "content": draft.text_body },
                "toRecipients": to_recips
            }))
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("graph draft: {e}")))?;
        if !resp.status().is_success() {
            return Err(CoreError::Protocol(format!(
                "graph draft status {}",
                resp.status()
            )));
        }
        Ok(MessageUid(
            time::OffsetDateTime::now_utc().unix_timestamp() as u32
        ))
    }
}

#[async_trait]
impl MailSender for GraphBackend {
    async fn send_message(&self, req: &SendRequest) -> Result<Vec<u8>> {
        let url = format!("{}/sendMail", self.base_url);
        let map_recip = |a: &EmailAddress| serde_json::json!({ "emailAddress": { "address": a.address, "name": a.name } });
        let to_recips: Vec<_> = req.to.iter().map(map_recip).collect();
        let cc_recips: Vec<_> = req.cc.iter().map(map_recip).collect();
        let bcc_recips: Vec<_> = req.bcc.iter().map(map_recip).collect();

        let mut message = serde_json::json!({
            "subject": req.subject,
            "body": {
                "contentType": if req.html_body.is_some() { "HTML" } else { "Text" },
                "content": req.html_body.as_deref().unwrap_or(&req.text_body)
            },
            "toRecipients": to_recips
        });

        if let Some(obj) = message.as_object_mut() {
            if !cc_recips.is_empty() {
                obj.insert(
                    "ccRecipients".to_owned(),
                    serde_json::Value::Array(cc_recips),
                );
            }
            if !bcc_recips.is_empty() {
                obj.insert(
                    "bccRecipients".to_owned(),
                    serde_json::Value::Array(bcc_recips),
                );
            }
            if let Some(auto_val) = req
                .auto_submitted
                .as_deref()
                .and_then(plume_core::sanitize_header_value)
            {
                obj.insert(
                    "internetMessageHeaders".to_owned(),
                    serde_json::json!([
                        { "name": "Auto-Submitted", "value": auto_val },
                        { "name": "X-Auto-Response-Suppress", "value": "All" }
                    ]),
                );
            }
            if !req.attachments.is_empty() {
                let mut atts = Vec::with_capacity(req.attachments.len());
                for att in &req.attachments {
                    let bytes = std::fs::read(&att.path).map_err(|e| {
                        CoreError::Io(std::io::Error::new(
                            e.kind(),
                            format!("read attachment '{}': {e}", att.filename),
                        ))
                    })?;
                    atts.push(serde_json::json!({
                        "@odata.type": "#microsoft.graph.fileAttachment",
                        "name": att.filename,
                        "contentType": att.content_type,
                        "contentBytes": B64.encode(bytes)
                    }));
                }
                obj.insert("attachments".to_owned(), serde_json::Value::Array(atts));
            }
        }

        let resp = self
            .http
            .post(&url)
            .bearer_auth(self.access_token.expose())
            .json(&serde_json::json!({
                "message": message,
                "saveToSentItems": true
            }))
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("graph sendMail: {e}")))?;
        let status = resp.status();
        if status == reqwest::StatusCode::BAD_REQUEST
            && let Some(obj) = message.as_object_mut()
            && obj.get("internetMessageHeaders").is_some()
        {
            // Some Exchange Online tenants reject non-`X-` `Auto-Submitted`; retry with `X-Auto-Response-Suppress: All` only.
            obj.insert(
                "internetMessageHeaders".to_owned(),
                serde_json::json!([{ "name": "X-Auto-Response-Suppress", "value": "All" }]),
            );
            let retry = self
                .http
                .post(&url)
                .bearer_auth(self.access_token.expose())
                .json(&serde_json::json!({ "message": message, "saveToSentItems": true }))
                .send()
                .await
                .map_err(|e| CoreError::Network(format!("graph sendMail retry: {e}")))?;
            if !retry.status().is_success() {
                return Err(CoreError::Protocol(format!(
                    "graph sendMail status {}",
                    retry.status()
                )));
            }
            return Ok(Vec::new());
        }
        if !status.is_success() {
            return Err(CoreError::Protocol(format!(
                "graph sendMail status {status}"
            )));
        }
        Ok(Vec::new())
    }
}

#[cfg(test)]
mod ooo_fallback_tests;

#[cfg(test)]
mod tests {
    use super::*;
    use plume_core::{AccountColor, AccountId, AccountProtocol, OutboxAttachmentRef};
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    #[tokio::test]
    async fn send_message_includes_cc_bcc_and_file_attachments_in_graph_payload() {
        let tmp_path =
            std::env::temp_dir().join(format!("plume-graph-att-{}.bin", std::process::id()));
        let att_bytes = b"\x89PNG\r\n\x1a\ngraph-bytes";
        std::fs::write(&tmp_path, att_bytes).unwrap();

        let captured = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));
        let captured_srv = captured.clone();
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
            let resp = "HTTP/1.1 202 Accepted\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
            sock.write_all(resp.as_bytes()).await.unwrap();
        });

        let acct = AccountConfig {
            id: AccountId::new("outlook"),
            display_name: "Outlook".to_owned(),
            email: EmailAddress::new(Some("Jiabin".to_owned()), "me@outlook.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::MicrosoftGraph,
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
            GraphBackend::with_base_url(acct, SecretValue::new("tok"), format!("http://{addr}"))
                .unwrap();

        let req = SendRequest {
            account_id: AccountId::new("outlook"),
            idempotency_key: "k-graph-1".to_owned(),
            to: vec![EmailAddress::new(Some("Bob".to_owned()), "bob@example.com")],
            cc: vec![EmailAddress::new(
                Some("Carol".to_owned()),
                "carol@example.com",
            )],
            bcc: vec![EmailAddress::new(
                Some("Audit".to_owned()),
                "audit@example.com",
            )],
            subject: "Graph Test".to_owned(),
            text_body: "Hello Graph".to_owned(),
            html_body: None,
            in_reply_to: None,
            references: vec![],
            attachments: vec![OutboxAttachmentRef {
                upload_id: "u-graph-1".to_owned(),
                filename: "screenshot.png".to_owned(),
                content_type: "image/png".to_owned(),
                path: tmp_path.display().to_string(),
            }],
            undo_window_secs: None,
            send_at_ts: None,
            follow_up_after_secs: None,
            draft_uid: None,
            auto_submitted: Some("auto-replied".to_owned()),
        };

        backend.send_message(&req).await.unwrap();
        server.await.unwrap();

        let payload: serde_json::Value = serde_json::from_str(&captured.lock().await).unwrap();
        let msg = &payload["message"];
        assert_eq!(
            msg["internetMessageHeaders"],
            serde_json::json!([
                { "name": "Auto-Submitted", "value": "auto-replied" },
                { "name": "X-Auto-Response-Suppress", "value": "All" }
            ])
        );
        assert_eq!(
            msg["toRecipients"][0]["emailAddress"]["address"],
            "bob@example.com"
        );
        assert_eq!(
            msg["ccRecipients"][0]["emailAddress"]["address"],
            "carol@example.com"
        );
        assert_eq!(
            msg["bccRecipients"][0]["emailAddress"]["address"],
            "audit@example.com"
        );

        let atts = msg["attachments"].as_array().expect("attachments array");
        assert_eq!(atts.len(), 1);
        assert_eq!(atts[0]["@odata.type"], "#microsoft.graph.fileAttachment");
        assert_eq!(atts[0]["name"], "screenshot.png");
        assert_eq!(atts[0]["contentType"], "image/png");
        assert_eq!(atts[0]["contentBytes"], B64.encode(att_bytes));

        let _ = std::fs::remove_file(&tmp_path);
    }

    #[tokio::test]
    async fn sync_folder_extracts_authentication_results_and_reply_to() {
        let captured_req = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));
        let captured_srv = captured_req.clone();
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = tokio::spawn(async move {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 4096];
            let n = sock.read(&mut buf).await.unwrap();
            let req = String::from_utf8_lossy(&buf[..n]);
            let first_line = req.lines().next().unwrap_or("").to_owned();
            *captured_srv.lock().await = first_line;
            let body = serde_json::json!({
                "value": [{
                    "id": "graph-msg-1",
                    "subject": "Account Notice",
                    "bodyPreview": "Please review",
                    "isRead": false,
                    "isDraft": false,
                    "from": {
                        "emailAddress": { "name": "Sender", "address": "sender@example.com" }
                    },
                    "replyTo": [{
                        "emailAddress": { "name": "Billing", "address": "billing@reply.example" }
                    }],
                    "body": { "contentType": "Text", "content": "Please review" },
                    "internetMessageHeaders": [
                        { "name": "Authentication-Results", "value": "spf=pass; dkim=fail; dmarc=fail" },
                        { "name": "X-Other", "value": "ignored" }
                    ]
                }]
            })
            .to_string();
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        });

        let acct = AccountConfig {
            id: AccountId::new("outlook"),
            display_name: "Outlook".to_owned(),
            email: EmailAddress::new(None, "me@outlook.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::MicrosoftGraph,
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
            GraphBackend::with_base_url(acct, SecretValue::new("tok"), format!("http://{addr}"))
                .unwrap();
        let delta = backend
            .sync_folder(&FolderPath::new("INBOX"), None, 10)
            .await
            .unwrap();
        server.await.unwrap();

        let req_line = captured_req.lock().await.clone();
        assert!(
            req_line.contains("replyTo") && req_line.contains("internetMessageHeaders"),
            "Graph sync request should select replyTo and internetMessageHeaders: {req_line}"
        );
        assert_eq!(delta.messages.len(), 1);
        let msg = &delta.messages[0];
        let auth_raw = msg
            .authentication_results
            .as_deref()
            .expect("Authentication-Results must be extracted");
        let auth = plume_core::parse_authentication_results(Some(auth_raw));
        assert_eq!(auth.spf, plume_core::AuthCheckStatus::Pass);
        assert_eq!(auth.dkim, plume_core::AuthCheckStatus::Fail);
        assert_eq!(auth.dmarc, plume_core::AuthCheckStatus::Fail);
        assert_eq!(msg.reply_to.as_deref(), Some("billing@reply.example"));
    }

    #[tokio::test]
    async fn send_message_omits_rfc3834_headers_when_crlf_injected() {
        let captured = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));
        let captured_srv = captured.clone();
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
                    let body = String::from_utf8_lossy(&req_buf[pos + 4..]).into_owned();
                    if !body.is_empty() {
                        *captured_srv.lock().await = body;
                        break;
                    }
                }
            }
            let resp = "HTTP/1.1 202 Accepted\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
            sock.write_all(resp.as_bytes()).await.unwrap();
        });
        let acct = AccountConfig {
            id: AccountId::new("outlook"),
            display_name: "Outlook".to_owned(),
            email: EmailAddress::new(None, "me@outlook.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::MicrosoftGraph,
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
            GraphBackend::with_base_url(acct, SecretValue::new("tok"), format!("http://{addr}"))
                .unwrap();
        let req = SendRequest {
            account_id: AccountId::new("outlook"),
            idempotency_key: "k-graph-crlf".to_owned(),
            to: vec![EmailAddress::new(None, "bob@example.com")],
            cc: vec![],
            bcc: vec![],
            subject: "Graph Test".to_owned(),
            text_body: "Hello".to_owned(),
            html_body: None,
            in_reply_to: None,
            references: vec![],
            attachments: vec![],
            undo_window_secs: None,
            send_at_ts: None,
            follow_up_after_secs: None,
            draft_uid: None,
            auto_submitted: Some("auto-replied\r\nBcc: evil@attacker.com".to_owned()),
        };
        backend.send_message(&req).await.unwrap();
        server.await.unwrap();
        let payload: serde_json::Value = serde_json::from_str(&captured.lock().await).unwrap();
        assert!(payload["message"].get("internetMessageHeaders").is_none());
    }
}
