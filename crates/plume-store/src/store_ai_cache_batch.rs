#![forbid(unsafe_code)]

use std::collections::HashMap;

use crate::{Store, StoreResult, ops};

impl Store {
    /// Fetches multiple `ai_cache` entries by key in chunked `IN (...)` queries.
    pub async fn get_ai_cache_batch(
        &self,
        keys: Vec<String>,
    ) -> StoreResult<HashMap<String, String>> {
        self.exec(move |conn| ops::get_ai_cache_batch(conn, &keys))
            .await
    }

    /// Upserts multiple `(cache_key, kind, content_json)` entries into `ai_cache`
    /// inside a single SQLite transaction.
    pub async fn set_ai_cache_batch(
        &self,
        entries: Vec<(String, String, String)>,
    ) -> StoreResult<()> {
        self.exec(move |conn| ops::set_ai_cache_batch(conn, &entries))
            .await
    }
}
