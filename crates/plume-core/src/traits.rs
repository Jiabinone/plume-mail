use crate::error::Result;
use crate::types::{
    AttachmentMeta, DraftRequest, EmailAddress, FolderInfo, FolderPath, MessageUid, SendRequest,
};
use async_trait::async_trait;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct MessageFlagsUpdate {
    pub read: Option<bool>,
    pub starred: Option<bool>,
    #[serde(default)]
    pub needs_reply: Option<bool>,
    #[serde(default)]
    pub pinned: Option<bool>,
}

#[derive(Debug, Clone)]
pub struct FetchedMessage {
    pub uid: MessageUid,
    pub message_id_header: Option<String>,
    pub in_reply_to: Option<String>,
    pub references: Vec<String>,
    pub subject: String,
    pub from: EmailAddress,
    pub to: Vec<EmailAddress>,
    pub cc: Vec<EmailAddress>,
    pub date_ts: i64,
    pub snippet: String,
    pub text_body: String,
    pub html_body: Option<String>,
    pub is_read: bool,
    pub is_starred: bool,
    pub is_draft: bool,
    pub is_automated: bool,
    pub list_unsubscribe: Option<String>,
    pub list_unsubscribe_post: Option<String>,
    pub authentication_results: Option<String>,
    pub reply_to: Option<String>,
    pub attachments: Vec<AttachmentMeta>,
    pub raw_size: u64,
    pub remote_labels: Vec<String>,
}

#[derive(Debug, Clone, Default)]
pub struct SyncDelta {
    pub uid_validity: Option<u32>,
    pub highest_uid: Option<u32>,
    pub messages: Vec<FetchedMessage>,
}

#[async_trait]
pub trait MailBackend: Send + Sync {
    async fn list_folders(&self) -> Result<Vec<FolderInfo>>;

    async fn sync_folder(
        &self,
        folder: &FolderPath,
        since_uid: Option<u32>,
        limit: usize,
    ) -> Result<SyncDelta>;

    async fn fetch_message(&self, folder: &FolderPath, uid: MessageUid) -> Result<FetchedMessage>;

    async fn fetch_attachment(
        &self,
        folder: &FolderPath,
        uid: MessageUid,
        part_id: &str,
    ) -> Result<(AttachmentMeta, Vec<u8>)>;

    /// Fallback attachment fetch locating the current remote UID via RFC 5322 `Message-ID`
    /// when a cached UID has become stale (e.g. after archiving or cross-folder moves on IMAP).
    async fn fetch_attachment_by_message_id(
        &self,
        preferred_folder: &FolderPath,
        fallback_folders: &[FolderPath],
        message_id_header: &str,
        part_id: &str,
    ) -> Result<(AttachmentMeta, Vec<u8>)> {
        let _ = (
            preferred_folder,
            fallback_folders,
            message_id_header,
            part_id,
        );
        Err(crate::error::CoreError::NotFound(
            "message not found on remote server".to_owned(),
        ))
    }

    async fn search_remote(
        &self,
        folder: &FolderPath,
        query: &str,
        limit: usize,
    ) -> Result<Vec<MessageUid>>;

    async fn set_flags(
        &self,
        folder: &FolderPath,
        uid: MessageUid,
        flags: MessageFlagsUpdate,
    ) -> Result<()>;

    async fn move_message(
        &self,
        from_folder: &FolderPath,
        to_folder: &FolderPath,
        uid: MessageUid,
    ) -> Result<()>;

    async fn move_messages_batch(
        &self,
        from_folder: &FolderPath,
        to_folder: &FolderPath,
        uids: &[MessageUid],
    ) -> Result<()> {
        for &uid in uids {
            self.move_message(from_folder, to_folder, uid).await?;
        }
        Ok(())
    }

    async fn delete_message(&self, folder: &FolderPath, uid: MessageUid) -> Result<()>;

    async fn delete_messages_batch(&self, folder: &FolderPath, uids: &[MessageUid]) -> Result<()> {
        for &uid in uids {
            self.delete_message(folder, uid).await?;
        }
        Ok(())
    }

    async fn set_flags_batch(
        &self,
        folder: &FolderPath,
        uids: &[MessageUid],
        flags: MessageFlagsUpdate,
    ) -> Result<()> {
        for &uid in uids {
            self.set_flags(folder, uid, flags.clone()).await?;
        }
        Ok(())
    }

    async fn save_draft(&self, draft: &DraftRequest) -> Result<MessageUid>;

    async fn append_sent(&self, raw_rfc822: &[u8]) -> Result<()> {
        let _ = raw_rfc822;
        Ok(())
    }

    async fn sync_message_labels(
        &self,
        folder: &FolderPath,
        uid: MessageUid,
        message_id_header: Option<&str>,
        add_labels: &[String],
        remove_labels: &[String],
    ) -> Result<()> {
        let _ = (folder, uid, message_id_header, add_labels, remove_labels);
        Ok(())
    }

    /// Gracefully closes any pooled/reused transport session held by this backend instance.
    async fn close(&self) {}
}

#[async_trait]
pub trait MailSender: Send + Sync {
    /// Sends an email and returns the raw RFC 822 message bytes for archiving into `\Sent`.
    async fn send_message(&self, req: &SendRequest) -> Result<Vec<u8>>;
}
