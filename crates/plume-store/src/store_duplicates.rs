#![forbid(unsafe_code)]

use crate::{Store, StoreResult, ops};
use plume_core::{AccountId, DuplicateCleanupResult, DuplicateScanReport, MessageId};

impl Store {
    /// Scans local SQLite messages for duplicate copies and ranks canonical keep copies.
    pub async fn scan_duplicate_messages(
        &self,
        account_id: Option<AccountId>,
        limit: usize,
    ) -> StoreResult<DuplicateScanReport> {
        self.exec(move |conn| ops::scan_duplicate_messages(conn, account_id.as_ref(), limit))
            .await
    }

    /// Safely deletes redundant duplicate message copies inside a transaction,
    /// always preserving at least one copy per duplicate group.
    pub async fn cleanup_duplicate_messages(
        &self,
        message_ids: Vec<MessageId>,
    ) -> StoreResult<DuplicateCleanupResult> {
        self.exec(move |conn| ops::cleanup_duplicate_messages(conn, &message_ids))
            .await
    }
}
