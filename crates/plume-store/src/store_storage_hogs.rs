#![forbid(unsafe_code)]

use crate::{Store, StoreResult, ops};
use plume_core::{AccountId, EvictMessageCacheResult, MessageId, StorageSpaceHogsReport};
use std::path::PathBuf;

impl Store {
    /// Computes the heaviest locally cached messages and senders ranked by total cached bytes.
    pub async fn compute_storage_space_hogs(
        &self,
        account_id: Option<AccountId>,
        limit: usize,
    ) -> StoreResult<StorageSpaceHogsReport> {
        self.exec(move |conn| ops::compute_storage_space_hogs(conn, account_id.as_ref(), limit))
            .await
    }

    /// Evicts cached bodies and local attachment cache files for the specified message IDs
    /// without deleting `messages` metadata or `message_attachments` index rows.
    pub async fn evict_message_cache(
        &self,
        attachment_cache_dir: Option<PathBuf>,
        message_ids: Vec<MessageId>,
    ) -> StoreResult<EvictMessageCacheResult> {
        self.exec(move |conn| {
            ops::evict_message_cache(conn, attachment_cache_dir.as_deref(), &message_ids)
        })
        .await
    }
}
