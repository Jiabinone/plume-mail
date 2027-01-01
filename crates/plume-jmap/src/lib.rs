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
            if let Some(auto_val) = req
                .auto_submitted
                .as_deref()
                .and_then(plume_core::sanitize_header_value)
            {
                obj.insert(
                    "header:Auto-Submitted".to_owned(),
                    serde_json::json!(auto_val),
                );
                obj.insert(
                    "header:X-Auto-Response-Suppress".to_owned(),
                    serde_json::json!("All"),
                );
                obj.insert(
                    "header:Precedence".to_owned(),
                    serde_json::json!("auto_reply"),
                );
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
mod tests;
