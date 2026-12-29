use async_trait::async_trait;
use base64::{Engine as _, engine::general_purpose::URL_SAFE_NO_PAD};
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
                    from: EmailAddress::new(
                        None,
                        hdr("From").unwrap_or_else(|| "unknown@gmail.com".to_owned()),
                    ),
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
        let to_hdr = req
            .to
            .iter()
            .map(|a| a.address.as_str())
            .collect::<Vec<_>>()
            .join(", ");
        let raw = format!(
            "From: {}\r\nTo: {}\r\nSubject: {}\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n{}",
            self.account.email.address, to_hdr, req.subject, req.text_body
        );
        let url = format!("{}/messages/send", self.base_url);
        let resp = self
            .http
            .post(&url)
            .bearer_auth(self.access_token.expose())
            .json(&serde_json::json!({ "raw": URL_SAFE_NO_PAD.encode(raw.as_bytes()) }))
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("gmail send: {e}")))?;
        if !resp.status().is_success() {
            return Err(CoreError::Protocol(format!(
                "gmail send status {}",
                resp.status()
            )));
        }
        Ok(raw.into_bytes())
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
}
