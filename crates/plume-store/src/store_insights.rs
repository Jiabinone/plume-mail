#![forbid(unsafe_code)]

use crate::{Store, StoreResult, ops};
use plume_core::{AccountId, InboxInsightsReport};

impl Store {
    /// Computes local SQLite inbox activity and triage insights for the given rolling window.
    pub async fn get_inbox_insights(
        &self,
        window_days: u32,
        account_id: Option<AccountId>,
    ) -> StoreResult<InboxInsightsReport> {
        self.exec(move |conn| ops::get_inbox_insights(conn, window_days, account_id.as_ref()))
            .await
    }
}
