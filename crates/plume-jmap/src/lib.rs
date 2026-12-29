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
    #[serde(rename = "primaryAccounts")]
    primary_accounts: serde_json::Map<String, serde_json::Value>,
}

impl JmapBackend {
    pub fn new(account: AccountConfig, token: SecretValue) -> Result<Self> {
        let session_url = account
            .jmap_session_url
            .clone()
            .unwrap_or_else(|| "https://api.fastmail.com/jmap/session".to_owned());
        let mut builder = reqwest::Client::builder()
            .timeout(std::time::Duration::from_secs(30))
            .user_agent("Plume-JMAP/0.1");
        if let Some(p) = account.proxy.as_deref().filter(|s| !s.trim().is_empty()) {
            let proxy = reqwest::Proxy::all(p)
                .map_err(|e| CoreError::Proxy(format!("invalid jmap proxy: {e}")))?;
            builder = builder.proxy(proxy);
        }
        let http = builder
            .build()
            .map_err(|e| CoreError::Network(format!("build jmap client: {e}")))?;
        Ok(Self {
            account,
            token,
            session_url,
            http,
        })
    }

    async fn discover(&self) -> Result<(String, String)> {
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
        Ok((session.api_url, account_id))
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
        let (api_url, acct_id) = self.discover().await?;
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
        let (api_url, acct_id) = self.discover().await?;
        let body = serde_json::json!({
            "using": ["urn:ietf:params:jmap:core", "urn:ietf:params:jmap:mail"],
            "methodCalls": [
                ["Email/query", { "accountId": acct_id, "filter": { "inMailbox": folder.as_str() }, "sort": [{ "property": "receivedAt", "isAscending": false }], "limit": limit }, "q0"],
                ["Email/get", { "accountId": acct_id, "#ids": { "resultOf": "q0", "name": "Email/query", "path": "/ids" }, "properties": ["id", "messageId", "subject", "from", "to", "preview", "receivedAt", "keywords", "size"] }, "g0"]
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
                    attachments: vec![],
                    raw_size: e["size"].as_u64().unwrap_or(0),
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
        let (api_url, acct_id) = self.discover().await?;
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
        let (api_url, acct_id) = self.discover().await?;
        let to_arr: Vec<_> = req
            .to
            .iter()
            .map(|a| serde_json::json!({ "name": a.name, "email": a.address }))
            .collect();
        let body = serde_json::json!({
            "using": ["urn:ietf:params:jmap:core", "urn:ietf:params:jmap:mail", "urn:ietf:params:jmap:submission"],
            "methodCalls": [
                ["Email/set", {
                    "accountId": acct_id,
                    "create": {
                        "draft1": {
                            "from": [{ "email": self.account.email.address }],
                            "to": to_arr,
                            "subject": req.subject,
                            "textBody": [{ "partId": "1", "type": "text/plain" }],
                            "bodyValues": { "1": { "value": req.text_body } }
                        }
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
