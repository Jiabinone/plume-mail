use async_trait::async_trait;
use plume_core::{
    AccountConfig, AttachmentMeta, CoreError, DraftRequest, EmailAddress, FetchedMessage,
    FolderInfo, FolderPath, MailBackend, MailSender, MessageFlagsUpdate, MessageUid, Result,
    SecretValue, SendRequest, SpecialUse, SyncDelta,
};
use serde::Deserialize;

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
    #[serde(default)]
    body: Option<GraphBody>,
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
            "{}/mailFolders/{}/messages?$top={limit}",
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
                    attachments: vec![],
                    raw_size: 0,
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
                ("$search", format!("\"{query}\"")),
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
        let to_recips: Vec<_> = req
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
                "message": {
                    "subject": req.subject,
                    "body": {
                        "contentType": if req.html_body.is_some() { "HTML" } else { "Text" },
                        "content": req.html_body.as_deref().unwrap_or(&req.text_body)
                    },
                    "toRecipients": to_recips
                },
                "saveToSentItems": true
            }))
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("graph sendMail: {e}")))?;
        if !resp.status().is_success() {
            return Err(CoreError::Protocol(format!(
                "graph sendMail status {}",
                resp.status()
            )));
        }
        Ok(Vec::new())
    }
}
