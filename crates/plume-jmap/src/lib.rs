use async_trait::async_trait;
use plume_core::{
    AccountConfig, AttachmentMeta, CoreError, DraftRequest, EmailAddress, FetchedMessage,
    FolderInfo, FolderPath, MailBackend, MailSender, MessageFlagsUpdate, MessageUid, Result,
    SecretValue, SendRequest, SpecialUse, SyncDelta,
};
use serde::Deserialize;

pub struct JmapBackend {
    account: AccountConfig,
    token: SecretValue,
    session_url: String,
    http: reqwest::Client,
}

#[derive(Deserialize)]
struct JmapSession {
    #[serde(rename = "apiUrl")]
    api_url: String,
    #[serde(rename = "uploadUrl", default)]
    upload_url: Option<String>,
    #[serde(rename = "primaryAccounts")]
    primary_accounts: serde_json::Map<String, serde_json::Value>,
}

struct DiscoveredSession {
    api_url: String,
    upload_url: Option<String>,
    account_id: String,
}

const JMAP_HTTP_CONNECT_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(15);
const JMAP_HTTP_REQUEST_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(30);

fn build_jmap_http_client(
    proxy: Option<&str>,
    connect_timeout: std::time::Duration,
    request_timeout: std::time::Duration,
) -> Result<reqwest::Client> {
    let mut builder = reqwest::Client::builder()
        .connect_timeout(connect_timeout)
        .timeout(request_timeout)
        .user_agent("Plume-JMAP/0.1");
    if let Some(p) = proxy.filter(|s| !s.trim().is_empty()) {
        let proxy = reqwest::Proxy::all(p)
            .map_err(|e| CoreError::Proxy(format!("invalid jmap proxy: {e}")))?;
        builder = builder.proxy(proxy);
    }
    builder
        .build()
        .map_err(|e| CoreError::Network(format!("build jmap client: {e}")))
}

impl JmapBackend {
    pub fn new(account: AccountConfig, token: SecretValue) -> Result<Self> {
        let session_url = account
            .jmap_session_url
            .clone()
            .unwrap_or_else(|| "https://api.fastmail.com/jmap/session".to_owned());
        let http = build_jmap_http_client(
            account.proxy.as_deref(),
            JMAP_HTTP_CONNECT_TIMEOUT,
            JMAP_HTTP_REQUEST_TIMEOUT,
        )?;
        Ok(Self {
            account,
            token,
            session_url,
            http,
        })
    }

    async fn discover(&self) -> Result<DiscoveredSession> {
        let resp = self
            .http
            .get(&self.session_url)
            .bearer_auth(self.token.expose())
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("jmap session: {e}")))?;
        if !resp.status().is_success() {
            return Err(CoreError::Auth(format!(
                "jmap session status {}",
                resp.status()
            )));
        }
        let session: JmapSession = resp
            .json()
            .await
            .map_err(|e| CoreError::Protocol(format!("jmap session json: {e}")))?;
        let account_id = session
            .primary_accounts
            .get("urn:ietf:params:jmap:mail")
            .and_then(|v| v.as_str())
            .ok_or_else(|| CoreError::Protocol("jmap session missing mail account".to_owned()))?
            .to_owned();
        Ok(DiscoveredSession {
            api_url: session.api_url,
            upload_url: session.upload_url,
            account_id,
        })
    }

    fn percent_encode_path_segment(input: &str) -> String {
        let mut out = String::with_capacity(input.len());
        for b in input.bytes() {
            if b.is_ascii_alphanumeric() || matches!(b, b'-' | b'.' | b'_' | b'~') {
                out.push(b as char);
            } else {
                use std::fmt::Write as _;
                let _ = write!(&mut out, "%{b:02X}");
            }
        }
        out
    }

    fn resolve_upload_url(session_url: &str, template: &str, account_id: &str) -> Result<String> {
        let encoded_id = Self::percent_encode_path_segment(account_id);
        let resolved = template.replace("{accountId}", &encoded_id);
        let parsed = url::Url::parse(&resolved).map_err(|e| {
            CoreError::Protocol(format!("invalid jmap uploadUrl '{resolved}': {e}"))
        })?;
        let session_is_https = url::Url::parse(session_url)
            .map(|u| u.scheme().eq_ignore_ascii_case("https"))
            .unwrap_or_else(|_| {
                session_url
                    .trim_start()
                    .to_ascii_lowercase()
                    .starts_with("https://")
            });
        if session_is_https && parsed.scheme() != "https" {
            return Err(CoreError::Protocol(format!(
                "refusing insecure jmap uploadUrl scheme '{}' for https session",
                parsed.scheme()
            )));
        }
        if !matches!(parsed.scheme(), "http" | "https") {
            return Err(CoreError::Protocol(format!(
                "unsupported jmap uploadUrl scheme '{}'",
                parsed.scheme()
            )));
        }
        Ok(parsed.to_string())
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

#[async_trait]
impl MailBackend for JmapBackend {
    async fn list_folders(&self) -> Result<Vec<FolderInfo>> {
        let DiscoveredSession {
            api_url,
            account_id: acct_id,
            ..
        } = self.discover().await?;
        let body = serde_json::json!({
            "using": ["urn:ietf:params:jmap:core", "urn:ietf:params:jmap:mail"],
            "methodCalls": [
                ["Mailbox/get", { "accountId": acct_id }, "m0"]
            ]
        });
        let resp = self
            .http
            .post(&api_url)
            .bearer_auth(self.token.expose())
            .json(&body)
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("jmap Mailbox/get: {e}")))?;
        let val: serde_json::Value = resp
            .json()
            .await
            .map_err(|e| CoreError::Protocol(format!("jmap json: {e}")))?;
        let list = val["methodResponses"][0][1]["list"]
            .as_array()
            .cloned()
            .unwrap_or_default();
        Ok(list
            .into_iter()
            .filter_map(|m| {
                let id = m["id"].as_str()?.to_owned();
                let name = m["name"].as_str().unwrap_or(&id).to_owned();
                let role = m["role"].as_str().unwrap_or("");
                let special_use = match role {
                    "inbox" => SpecialUse::Inbox,
                    "sent" => SpecialUse::Sent,
                    "drafts" => SpecialUse::Drafts,
                    "trash" => SpecialUse::Trash,
                    "archive" => SpecialUse::Archive,
                    "junk" => SpecialUse::Junk,
                    _ => SpecialUse::Custom,
                };
                Some(FolderInfo {
                    account_id: self.account.id.clone(),
                    path: FolderPath::new(id),
                    display_name: name,
                    special_use,
                    unread_count: m["unreadEmails"].as_u64().unwrap_or(0),
                    total_count: m["totalEmails"].as_u64().unwrap_or(0),
                })
            })
            .collect())
    }

    async fn sync_folder(
        &self,
        folder: &FolderPath,
        _since_uid: Option<u32>,
        limit: usize,
    ) -> Result<SyncDelta> {
        let DiscoveredSession {
            api_url,
            account_id: acct_id,
            ..
        } = self.discover().await?;
        let body = serde_json::json!({
            "using": ["urn:ietf:params:jmap:core", "urn:ietf:params:jmap:mail"],
            "methodCalls": [
                ["Email/query", { "accountId": acct_id, "filter": { "inMailbox": folder.as_str() }, "sort": [{ "property": "receivedAt", "isAscending": false }], "limit": limit }, "q0"],
                ["Email/get", { "accountId": acct_id, "#ids": { "resultOf": "q0", "name": "Email/query", "path": "/ids" }, "properties": ["id", "messageId", "subject", "from", "to", "replyTo", "header:Authentication-Results:all", "preview", "receivedAt", "keywords", "size"] }, "g0"]
            ]
        });
        let resp = self
            .http
            .post(&api_url)
            .bearer_auth(self.token.expose())
            .json(&body)
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("jmap sync: {e}")))?;
        let val: serde_json::Value = resp
            .json()
            .await
            .map_err(|e| CoreError::Protocol(format!("jmap sync json: {e}")))?;
        let list = val["methodResponses"][1][1]["list"]
            .as_array()
            .cloned()
            .unwrap_or_default();
        let now = time::OffsetDateTime::now_utc().unix_timestamp();
        let messages: Vec<FetchedMessage> = list
            .into_iter()
            .filter_map(|e| {
                let id = e["id"].as_str()?;
                let from_obj = e["from"].as_array().and_then(|a| a.first());
                let from = EmailAddress::new(
                    from_obj
                        .and_then(|f| f["name"].as_str())
                        .map(ToOwned::to_owned),
                    from_obj
                        .and_then(|f| f["email"].as_str())
                        .unwrap_or("unknown@jmap"),
                );
                let kw = e["keywords"].as_object();
                let preview = e["preview"].as_str().unwrap_or("").to_owned();
                let reply_to = e["replyTo"]
                    .as_array()
                    .and_then(|a| a.first())
                    .and_then(|r| r["email"].as_str())
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(ToOwned::to_owned);
                let auth_headers: Vec<&str> = e["header:Authentication-Results:all"]
                    .as_array()
                    .map(|arr| {
                        arr.iter()
                            .filter_map(|v| v.as_str())
                            .map(str::trim)
                            .filter(|s| !s.is_empty())
                            .collect()
                    })
                    .unwrap_or_default();
                let authentication_results = if auth_headers.is_empty() {
                    None
                } else {
                    Some(auth_headers.join("\n"))
                };
                Some(FetchedMessage {
                    uid: MessageUid(Self::uid_from_id(id)),
                    message_id_header: e["messageId"]
                        .as_array()
                        .and_then(|a| a.first())
                        .and_then(|v| v.as_str())
                        .map(ToOwned::to_owned),
                    in_reply_to: None,
                    references: vec![],
                    subject: e["subject"].as_str().unwrap_or("(No Subject)").to_owned(),
                    from,
                    to: vec![],
                    cc: vec![],
                    date_ts: now,
                    snippet: preview.clone(),
                    text_body: preview,
                    html_body: None,
                    is_read: kw.is_some_and(|k| k.contains_key("$seen")),
                    is_starred: kw.is_some_and(|k| k.contains_key("$flagged")),
                    is_draft: kw.is_some_and(|k| k.contains_key("$draft")),
                    is_automated: false,
                    list_unsubscribe: None,
                    list_unsubscribe_post: None,
                    authentication_results,
                    reply_to,
                    attachments: vec![],
                    raw_size: e["size"].as_u64().unwrap_or(0),
                    remote_labels: Vec::new(),
                })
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
            "jmap message uid {uid} not cached"
        )))
    }

    async fn fetch_attachment(
        &self,
        _folder: &FolderPath,
        uid: MessageUid,
        part_id: &str,
    ) -> Result<(AttachmentMeta, Vec<u8>)> {
        Err(CoreError::NotFound(format!(
            "jmap attachment {uid}/{part_id}"
        )))
    }

    async fn search_remote(
        &self,
        _folder: &FolderPath,
        query: &str,
        limit: usize,
    ) -> Result<Vec<MessageUid>> {
        let DiscoveredSession {
            api_url,
            account_id: acct_id,
            ..
        } = self.discover().await?;
        let body = serde_json::json!({
            "using": ["urn:ietf:params:jmap:core", "urn:ietf:params:jmap:mail"],
            "methodCalls": [
                ["Email/query", { "accountId": acct_id, "filter": { "text": query }, "limit": limit }, "q0"]
            ]
        });
        let resp = self
            .http
            .post(&api_url)
            .bearer_auth(self.token.expose())
            .json(&body)
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("jmap search: {e}")))?;
        let val: serde_json::Value = resp
            .json()
            .await
            .map_err(|e| CoreError::Protocol(format!("jmap search json: {e}")))?;
        let ids = val["methodResponses"][0][1]["ids"]
            .as_array()
            .cloned()
            .unwrap_or_default();
        Ok(ids
            .into_iter()
            .filter_map(|v| v.as_str().map(|s| MessageUid(Self::uid_from_id(s))))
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

    async fn save_draft(&self, _draft: &DraftRequest) -> Result<MessageUid> {
        Ok(MessageUid(
            time::OffsetDateTime::now_utc().unix_timestamp() as u32
        ))
    }
}

#[async_trait]
impl MailSender for JmapBackend {
    async fn send_message(&self, req: &SendRequest) -> Result<Vec<u8>> {
        let DiscoveredSession {
            api_url,
            upload_url,
            account_id: acct_id,
        } = self.discover().await?;

        let map_addr = |a: &EmailAddress| serde_json::json!({ "name": a.name, "email": a.address });
        let to_arr: Vec<_> = req.to.iter().map(map_addr).collect();
        let cc_arr: Vec<_> = req.cc.iter().map(map_addr).collect();
        let bcc_arr: Vec<_> = req.bcc.iter().map(map_addr).collect();

        let mut uploaded_attachments = Vec::with_capacity(req.attachments.len());
        if !req.attachments.is_empty() {
            let template = upload_url
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .ok_or_else(|| {
                    CoreError::Protocol(
                        "jmap session missing uploadUrl required to upload attachments".to_owned(),
                    )
                })?;
            let resolved_upload_url =
                Self::resolve_upload_url(&self.session_url, template, &acct_id)?;
            for att in &req.attachments {
                let bytes = std::fs::read(&att.path).map_err(|e| {
                    CoreError::Io(std::io::Error::new(
                        e.kind(),
                        format!("read attachment '{}': {e}", att.filename),
                    ))
                })?;
                let up_resp = self
                    .http
                    .post(&resolved_upload_url)
                    .bearer_auth(self.token.expose())
                    .header(reqwest::header::CONTENT_TYPE, &att.content_type)
                    .body(bytes)
                    .send()
                    .await
                    .map_err(|e| CoreError::Network(format!("jmap blob upload: {e}")))?;
                if !up_resp.status().is_success() {
                    return Err(CoreError::Protocol(format!(
                        "jmap blob upload status {}",
                        up_resp.status()
                    )));
                }
                let up_val: serde_json::Value = up_resp
                    .json()
                    .await
                    .map_err(|e| CoreError::Protocol(format!("jmap blob upload json: {e}")))?;
                let blob_id = up_val["blobId"]
                    .as_str()
                    .filter(|s| !s.is_empty())
                    .ok_or_else(|| {
                        CoreError::Protocol("jmap blob upload response missing blobId".to_owned())
                    })?;
                uploaded_attachments.push(serde_json::json!({
                    "blobId": blob_id,
                    "type": att.content_type,
                    "name": att.filename,
                    "disposition": "attachment"
                }));
            }
        }

        let mut body_values = serde_json::Map::new();
        body_values.insert(
            "1".to_owned(),
            serde_json::json!({ "value": req.text_body }),
        );
        let mut draft_obj = serde_json::json!({
            "from": [{ "name": self.account.email.name, "email": self.account.email.address }],
            "to": to_arr,
            "subject": req.subject,
            "textBody": [{ "partId": "1", "type": "text/plain" }],
        });
        if let Some(obj) = draft_obj.as_object_mut() {
            if !cc_arr.is_empty() {
                obj.insert("cc".to_owned(), serde_json::Value::Array(cc_arr));
            }
            if !bcc_arr.is_empty() {
                obj.insert("bcc".to_owned(), serde_json::Value::Array(bcc_arr));
            }
            if let Some(in_reply_to) = &req.in_reply_to {
                obj.insert("inReplyTo".to_owned(), serde_json::json!([in_reply_to]));
            }
            if !req.references.is_empty() {
                obj.insert("references".to_owned(), serde_json::json!(req.references));
            }
            if let Some(html) = &req.html_body {
                body_values.insert("2".to_owned(), serde_json::json!({ "value": html }));
                obj.insert(
                    "htmlBody".to_owned(),
                    serde_json::json!([{ "partId": "2", "type": "text/html" }]),
                );
            }
            if !uploaded_attachments.is_empty() {
                obj.insert(
                    "attachments".to_owned(),
                    serde_json::Value::Array(uploaded_attachments),
                );
            }
            obj.insert(
                "bodyValues".to_owned(),
                serde_json::Value::Object(body_values),
            );
        }

        let body = serde_json::json!({
            "using": ["urn:ietf:params:jmap:core", "urn:ietf:params:jmap:mail", "urn:ietf:params:jmap:submission"],
            "methodCalls": [
                ["Email/set", {
                    "accountId": acct_id,
                    "create": {
                        "draft1": draft_obj
                    }
                }, "e0"]
            ]
        });
        let resp = self
            .http
            .post(&api_url)
            .bearer_auth(self.token.expose())
            .json(&body)
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("jmap send: {e}")))?;
        if !resp.status().is_success() {
            return Err(CoreError::Protocol(format!(
                "jmap send status {}",
                resp.status()
            )));
        }
        Ok(Vec::new())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use plume_core::{AccountColor, AccountId, AccountProtocol, OutboxAttachmentRef};
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    async fn read_http_request(sock: &mut tokio::net::TcpStream) -> (String, String, Vec<u8>) {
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
                let first_line = headers_str.lines().next().unwrap_or("").to_owned();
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
                    let body = req_buf[body_start..body_start + content_len].to_vec();
                    return (first_line, headers_str, body);
                }
            }
        }
        (String::new(), String::new(), Vec::new())
    }

    #[tokio::test]
    async fn send_message_uploads_blobs_and_includes_cc_bcc_threading_and_attachments() {
        let tmp_path =
            std::env::temp_dir().join(format!("plume-jmap-att-{}.pdf", std::process::id()));
        let att_bytes = b"%PDF-1.7\njmap-blob-payload";
        std::fs::write(&tmp_path, att_bytes).unwrap();

        let uploaded_blob = std::sync::Arc::new(tokio::sync::Mutex::new(Vec::<u8>::new()));
        let uploaded_ct = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));
        let api_payload = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));

        let ub = uploaded_blob.clone();
        let uct = uploaded_ct.clone();
        let ap = api_payload.clone();

        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = tokio::spawn(async move {
            for _ in 0..3 {
                let (mut sock, _) = listener.accept().await.unwrap();
                let (first_line, headers, body) = read_http_request(&mut sock).await;
                let resp_body = if first_line.starts_with("GET /jmap/session") {
                    serde_json::json!({
                        "apiUrl": format!("http://{addr}/jmap/api"),
                        "uploadUrl": format!("http://{addr}/jmap/upload/{{accountId}}"),
                        "primaryAccounts": {
                            "urn:ietf:params:jmap:mail": "acct-42"
                        }
                    })
                    .to_string()
                } else if first_line.starts_with("POST /jmap/upload/acct-42") {
                    *ub.lock().await = body.clone();
                    let ct = headers
                        .lines()
                        .find_map(|l| {
                            let (k, v) = l.split_once(':')?;
                            k.eq_ignore_ascii_case("content-type")
                                .then(|| v.trim().to_owned())
                        })
                        .unwrap_or_default();
                    *uct.lock().await = ct;
                    serde_json::json!({
                        "accountId": "acct-42",
                        "blobId": "blob-999",
                        "type": "application/pdf",
                        "size": body.len()
                    })
                    .to_string()
                } else if first_line.starts_with("POST /jmap/api") {
                    *ap.lock().await = String::from_utf8_lossy(&body).into_owned();
                    serde_json::json!({
                        "methodResponses": [
                            ["Email/set", { "created": { "draft1": { "id": "em-1" } } }, "e0"]
                        ]
                    })
                    .to_string()
                } else {
                    panic!("unexpected request: {first_line}");
                };
                let resp = format!(
                    "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                    resp_body.len(),
                    resp_body
                );
                sock.write_all(resp.as_bytes()).await.unwrap();
            }
        });

        let acct = AccountConfig {
            id: AccountId::new("fastmail"),
            display_name: "Fastmail".to_owned(),
            email: EmailAddress::new(Some("Jiabin".to_owned()), "me@fastmail.com"),
            color: AccountColor::Purple,
            protocol: AccountProtocol::Jmap,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: Some(format!("http://{addr}/jmap/session")),
            oauth: None,
            secret: None,
            signature: None,
        };
        let backend = JmapBackend::new(acct, SecretValue::new("jmap-tok")).unwrap();
        let req = SendRequest {
            account_id: AccountId::new("fastmail"),
            idempotency_key: "k-jmap-1".to_owned(),
            to: vec![EmailAddress::new(Some("Bob".to_owned()), "bob@example.com")],
            cc: vec![EmailAddress::new(
                Some("Carol".to_owned()),
                "carol@example.com",
            )],
            bcc: vec![EmailAddress::new(
                Some("Audit".to_owned()),
                "audit@example.com",
            )],
            subject: "JMAP Specs".to_owned(),
            text_body: "Attached specs.".to_owned(),
            html_body: None,
            in_reply_to: Some("<parent-1@example.com>".to_owned()),
            references: vec![
                "<root-0@example.com>".to_owned(),
                "<parent-1@example.com>".to_owned(),
            ],
            attachments: vec![OutboxAttachmentRef {
                upload_id: "u-jmap-1".to_owned(),
                filename: "specs.pdf".to_owned(),
                content_type: "application/pdf".to_owned(),
                path: tmp_path.display().to_string(),
            }],
            undo_window_secs: None,
            send_at_ts: None,
            follow_up_after_secs: None,
            draft_uid: None,
        };

        backend.send_message(&req).await.unwrap();
        server.await.unwrap();

        assert_eq!(*uploaded_blob.lock().await, att_bytes);
        assert_eq!(*uploaded_ct.lock().await, "application/pdf");

        let api_json: serde_json::Value = serde_json::from_str(&api_payload.lock().await).unwrap();
        let draft = &api_json["methodCalls"][0][1]["create"]["draft1"];
        assert_eq!(draft["to"][0]["email"], "bob@example.com");
        assert_eq!(draft["cc"][0]["email"], "carol@example.com");
        assert_eq!(draft["bcc"][0]["email"], "audit@example.com");
        assert_eq!(
            draft["inReplyTo"],
            serde_json::json!(["<parent-1@example.com>"])
        );
        assert_eq!(
            draft["references"],
            serde_json::json!(["<root-0@example.com>", "<parent-1@example.com>"])
        );
        let atts = draft["attachments"].as_array().expect("jmap attachments");
        assert_eq!(atts.len(), 1);
        assert_eq!(atts[0]["blobId"], "blob-999");
        assert_eq!(atts[0]["name"], "specs.pdf");
        assert_eq!(atts[0]["type"], "application/pdf");

        let _ = std::fs::remove_file(&tmp_path);
    }

    #[tokio::test]
    async fn send_message_with_attachments_fails_cleanly_when_session_lacks_upload_url() {
        let tmp_path =
            std::env::temp_dir().join(format!("plume-jmap-nourl-{}.txt", std::process::id()));
        std::fs::write(&tmp_path, b"hello").unwrap();

        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = tokio::spawn(async move {
            let (mut sock, _) = listener.accept().await.unwrap();
            let _ = read_http_request(&mut sock).await;
            let resp_body = serde_json::json!({
                "apiUrl": format!("http://{addr}/jmap/api"),
                "primaryAccounts": { "urn:ietf:params:jmap:mail": "acct-42" }
            })
            .to_string();
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                resp_body.len(),
                resp_body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        });

        let acct = AccountConfig {
            id: AccountId::new("fastmail"),
            display_name: "Fastmail".to_owned(),
            email: EmailAddress::new(None, "me@fastmail.com"),
            color: AccountColor::Purple,
            protocol: AccountProtocol::Jmap,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: Some(format!("http://{addr}/jmap/session")),
            oauth: None,
            secret: None,
            signature: None,
        };
        let backend = JmapBackend::new(acct, SecretValue::new("jmap-tok")).unwrap();
        let req = SendRequest {
            account_id: AccountId::new("fastmail"),
            idempotency_key: "k-jmap-2".to_owned(),
            to: vec![EmailAddress::new(None, "bob@example.com")],
            cc: vec![],
            bcc: vec![],
            subject: "No Upload URL".to_owned(),
            text_body: "Body".to_owned(),
            html_body: None,
            in_reply_to: None,
            references: vec![],
            attachments: vec![OutboxAttachmentRef {
                upload_id: "u1".to_owned(),
                filename: "note.txt".to_owned(),
                content_type: "text/plain".to_owned(),
                path: tmp_path.display().to_string(),
            }],
            undo_window_secs: None,
            send_at_ts: None,
            follow_up_after_secs: None,
            draft_uid: None,
        };

        let err = backend.send_message(&req).await.unwrap_err();
        assert!(err.to_string().contains("uploadUrl"));
        server.await.unwrap();
        let _ = std::fs::remove_file(&tmp_path);
    }

    #[test]
    fn resolve_upload_url_rejects_https_to_http_downgrade_and_encodes_account_id() {
        let downgrade = JmapBackend::resolve_upload_url(
            "https://api.fastmail.com/jmap/session",
            "http://evil.example/upload/{accountId}",
            "acct-42",
        );
        assert!(
            downgrade.is_err(),
            "must reject http:// uploadUrl when session_url is https://"
        );

        let encoded = JmapBackend::resolve_upload_url(
            "https://api.fastmail.com/jmap/session",
            "https://api.fastmail.com/jmap/upload/{accountId}/",
            "acct/42?x=1#frag",
        )
        .unwrap();
        assert_eq!(
            encoded,
            "https://api.fastmail.com/jmap/upload/acct%2F42%3Fx%3D1%23frag/"
        );
    }

    #[tokio::test]
    async fn sync_folder_extracts_authentication_results_and_reply_to() {
        let api_payload = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));
        let ap = api_payload.clone();

        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = tokio::spawn(async move {
            for _ in 0..2 {
                let (mut sock, _) = listener.accept().await.unwrap();
                let (first_line, _headers, body) = read_http_request(&mut sock).await;
                let resp_body = if first_line.starts_with("GET /jmap/session") {
                    serde_json::json!({
                        "apiUrl": format!("http://{addr}/jmap/api"),
                        "primaryAccounts": {
                            "urn:ietf:params:jmap:mail": "acct-42"
                        }
                    })
                    .to_string()
                } else if first_line.starts_with("POST /jmap/api") {
                    *ap.lock().await = String::from_utf8_lossy(&body).into_owned();
                    serde_json::json!({
                        "methodResponses": [
                            ["Email/query", { "ids": ["jm-1"] }, "q0"],
                            ["Email/get", {
                                "list": [{
                                    "id": "jm-1",
                                    "messageId": ["<jm-1@example.com>"],
                                    "subject": "JMAP Security Test",
                                    "from": [{ "name": "Sender", "email": "sender@example.com" }],
                                    "replyTo": [{ "name": "Ops", "email": "ops@reply.example" }],
                                    "header:Authentication-Results:all": [
                                        "mx.fastmail.com; spf=pass; dkim=pass; dmarc=pass",
                                        "relay.old.example; spf=fail; dkim=fail; dmarc=fail"
                                    ],
                                    "preview": "Hello",
                                    "keywords": {},
                                    "size": 512
                                }]
                            }, "g0"]
                        ]
                    })
                    .to_string()
                } else {
                    panic!("unexpected jmap request: {first_line}");
                };
                let resp = format!(
                    "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                    resp_body.len(),
                    resp_body
                );
                sock.write_all(resp.as_bytes()).await.unwrap();
            }
        });

        let acct = AccountConfig {
            id: AccountId::new("fastmail"),
            display_name: "Fastmail".to_owned(),
            email: EmailAddress::new(None, "me@fastmail.com"),
            color: AccountColor::Purple,
            protocol: AccountProtocol::Jmap,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: Some(format!("http://{addr}/jmap/session")),
            oauth: None,
            secret: None,
            signature: None,
        };
        let backend = JmapBackend::new(acct, SecretValue::new("jmap-tok")).unwrap();
        let delta = backend
            .sync_folder(&FolderPath::new("mb-inbox"), None, 10)
            .await
            .unwrap();
        server.await.unwrap();

        let req_json: serde_json::Value = serde_json::from_str(&api_payload.lock().await).unwrap();
        let props = req_json["methodCalls"][1][1]["properties"]
            .as_array()
            .expect("Email/get properties");
        assert!(props.iter().any(|p| p.as_str() == Some("replyTo")));
        assert!(
            props
                .iter()
                .any(|p| p.as_str() == Some("header:Authentication-Results:all"))
        );

        assert_eq!(delta.messages.len(), 1);
        let msg = &delta.messages[0];
        let auth_raw = msg
            .authentication_results
            .as_deref()
            .expect("Authentication-Results must be extracted");
        assert!(auth_raw.contains('\n'));
        let auth = plume_core::parse_authentication_results(Some(auth_raw));
        assert_eq!(auth.spf, plume_core::AuthCheckStatus::Pass);
        assert_eq!(auth.dkim, plume_core::AuthCheckStatus::Pass);
        assert_eq!(auth.dmarc, plume_core::AuthCheckStatus::Pass);
        assert_eq!(msg.reply_to.as_deref(), Some("ops@reply.example"));
    }

    fn sample_jmap_account(proxy: Option<&str>, session_url: Option<&str>) -> AccountConfig {
        AccountConfig {
            id: AccountId::new("fastmail"),
            display_name: "Fastmail".to_owned(),
            email: EmailAddress::new(None, "me@fastmail.com"),
            color: AccountColor::Purple,
            protocol: AccountProtocol::Jmap,
            enabled: true,
            proxy: proxy.map(str::to_owned),
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: session_url.map(str::to_owned),
            oauth: None,
            secret: None,
            signature: None,
        }
    }

    #[test]
    fn jmap_client_initialization_accepts_valid_config_and_rejects_invalid_proxy() {
        let default_backend =
            JmapBackend::new(sample_jmap_account(None, None), SecretValue::new("tok")).unwrap();
        assert_eq!(
            default_backend.session_url,
            "https://api.fastmail.com/jmap/session"
        );
        assert!(
            JmapBackend::new(
                sample_jmap_account(Some("   "), None),
                SecretValue::new("tok")
            )
            .is_ok()
        );
        assert!(
            JmapBackend::new(
                sample_jmap_account(Some("http://127.0.0.1:8080"), None),
                SecretValue::new("tok"),
            )
            .is_ok()
        );

        let err = JmapBackend::new(
            sample_jmap_account(Some("://bad-proxy"), None),
            SecretValue::new("tok"),
        )
        .err()
        .expect("invalid proxy URL must return Proxy error");
        assert!(
            matches!(err, CoreError::Proxy(_)),
            "expected CoreError::Proxy, got: {err:?}"
        );
        assert_eq!(
            JMAP_HTTP_CONNECT_TIMEOUT,
            std::time::Duration::from_secs(15)
        );
        assert_eq!(
            JMAP_HTTP_REQUEST_TIMEOUT,
            std::time::Duration::from_secs(30)
        );
    }

    #[tokio::test]
    async fn jmap_http_client_times_out_stalled_endpoint() {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let _server = tokio::spawn(async move {
            let (_sock, _) = listener.accept().await.unwrap();
            tokio::time::sleep(std::time::Duration::from_secs(2)).await;
        });

        let client = build_jmap_http_client(
            None,
            std::time::Duration::from_millis(100),
            std::time::Duration::from_millis(150),
        )
        .unwrap();
        let err = client
            .get(format!("http://{addr}/jmap/session"))
            .send()
            .await
            .unwrap_err();
        assert!(err.is_timeout(), "expected timeout error, got: {err}");
    }
}
