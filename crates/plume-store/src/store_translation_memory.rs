#![forbid(unsafe_code)]

use crate::ops::{
    StoredTranslationMemoryList, StoredTranslationMemorySummary,
};
use crate::{Store, StoreResult, ops};

impl Store {
    /// Summarizes cached translation entries in `ai_cache` and sender-level translation overrides.
    pub async fn translation_memory_summary(&self) -> StoreResult<StoredTranslationMemorySummary> {
        self.exec(|conn| ops::translation_memory_summary(conn)).await
    }

    /// Queries paginated translation memory entries with optional search, kind, and language filters.
    pub async fn translation_memory_list(
        &self,
        query: Option<String>,
        kind: Option<String>,
        target_language: Option<String>,
        limit: usize,
        offset: usize,
    ) -> StoreResult<StoredTranslationMemoryList> {
        self.exec(move |conn| {
            ops::translation_memory_list(
                conn,
                query.as_deref(),
                kind.as_deref(),
                target_language.as_deref(),
                limit,
                offset,
            )
        })
        .await
    }

    /// Deletes specific translation cache entries by `cache_key` and returns `(deleted_count, reclaimed_bytes)`.
    pub async fn translation_memory_delete(
        &self,
        cache_keys: Vec<String>,
    ) -> StoreResult<(u64, u64)> {
        self.exec(move |conn| ops::translation_memory_delete(conn, &cache_keys))
            .await
    }

    /// Purges translation cache entries matching optional kind, target language, and age filters.
    pub async fn translation_memory_purge(
        &self,
        kind: Option<String>,
        target_language: Option<String>,
        older_than_days: Option<u32>,
        now_ts: i64,
    ) -> StoreResult<(u64, u64)> {
        self.exec(move |conn| {
            ops::translation_memory_purge(
                conn,
                kind.as_deref(),
                target_language.as_deref(),
                older_than_days,
                now_ts,
            )
        })
        .await
    }
}
