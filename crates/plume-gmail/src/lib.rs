mod mime;
mod sync;

#[cfg(test)]
mod label_tests;
#[cfg(test)]
mod tests;

use async_trait::async_trait;
use base64::{Engine as _, engine::general_purpose::URL_SAFE_NO_PAD};
use plume_core::{AccountConfig, CoreError, MailSender, Result, SecretValue, SendRequest};
use serde::Deserialize;
use std::collections::HashMap;
use std::sync::RwLock;

pub struct GmailBackend {
    pub(crate) account: AccountConfig,
    pub(crate) access_token: SecretValue,
    pub(crate) base_url: String,
    pub(crate) http: reqwest::Client,
    pub(crate) uid_to_gmail_id: RwLock<HashMap<u32, String>>,
    pub(crate) label_id_to_name: RwLock<HashMap<String, String>>,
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

    pub(crate) async fn fetch_gmail_labels(&self) -> Result<Vec<GmailLabel>> {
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

    pub(crate) fn uid_from_gmail_id(id: &str) -> u32 {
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
pub(crate) struct GmailLabel {
    pub(crate) id: String,
    pub(crate) name: String,
    #[serde(rename = "type", default)]
    pub(crate) r#type: Option<String>,
    #[serde(rename = "messagesUnread", default)]
    pub(crate) messages_unread: u64,
    #[serde(rename = "messagesTotal", default)]
    pub(crate) messages_total: u64,
}

pub(crate) fn is_user_gmail_label(label: &GmailLabel) -> bool {
    match label.r#type.as_deref() {
        Some(kind) => {
            kind.eq_ignore_ascii_case("user") && !plume_core::is_system_gmail_label(&label.id)
        }
        None => !plume_core::is_system_gmail_label(&label.id),
    }
}

#[derive(Deserialize)]
pub(crate) struct ListMessagesResponse {
    #[serde(default)]
    pub(crate) messages: Vec<GmailMessageRef>,
}

#[derive(Deserialize)]
pub(crate) struct GmailMessageRef {
    pub(crate) id: String,
}

#[derive(Deserialize)]
pub(crate) struct GmailMessageRaw {
    pub(crate) id: String,
    #[serde(default)]
    pub(crate) snippet: String,
    #[serde(rename = "labelIds", default)]
    pub(crate) label_ids: Vec<String>,
    #[serde(rename = "internalDate", default)]
    pub(crate) internal_date: Option<String>,
    #[serde(default)]
    pub(crate) payload: Option<GmailPayload>,
}

#[derive(Deserialize)]
pub(crate) struct GmailPayload {
    #[serde(default)]
    pub(crate) headers: Vec<GmailHeader>,
    #[serde(default)]
    pub(crate) body: Option<GmailBody>,
}

#[derive(Deserialize)]
pub(crate) struct GmailHeader {
    pub(crate) name: String,
    pub(crate) value: String,
}

#[derive(Deserialize)]
pub(crate) struct GmailBody {
    #[serde(default)]
    pub(crate) data: Option<String>,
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
