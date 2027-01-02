#![forbid(unsafe_code)]

use crate::ops::{StoredTranslationGlossaryEntry, UpsertTranslationGlossaryInput};
use crate::{Store, StoreResult, ops};

impl Store {
    /// Lists persisted translation glossary rules with optional query, domain, and enabled filters.
    pub async fn list_translation_glossary(
        &self,
        query: Option<String>,
        domain: Option<String>,
        enabled_only: bool,
    ) -> StoreResult<Vec<StoredTranslationGlossaryEntry>> {
        self.exec(move |conn| {
            ops::list_translation_glossary(conn, query.as_deref(), domain.as_deref(), enabled_only)
        })
        .await
    }

    /// Upserts a batch of translation glossary entries (case-insensitive dedup by `source_norm`).
    pub async fn upsert_translation_glossary_batch(
        &self,
        entries: Vec<UpsertTranslationGlossaryInput>,
        now_ts: i64,
    ) -> StoreResult<(u64, Vec<StoredTranslationGlossaryEntry>)> {
        self.exec(move |conn| ops::upsert_translation_glossary_batch(conn, &entries, now_ts))
            .await
    }

    /// Atomically replaces the persisted translation glossary table with a full sync snapshot.
    pub async fn replace_translation_glossary(
        &self,
        entries: Vec<UpsertTranslationGlossaryInput>,
        now_ts: i64,
    ) -> StoreResult<Vec<StoredTranslationGlossaryEntry>> {
        self.exec(move |conn| ops::replace_translation_glossary(conn, &entries, now_ts))
            .await
    }

    /// Deletes persisted translation glossary entries by ID and returns the number of rows removed.
    pub async fn delete_translation_glossary(&self, ids: Vec<String>) -> StoreResult<u64> {
        self.exec(move |conn| ops::delete_translation_glossary(conn, &ids))
            .await
    }

    /// Returns enabled persisted glossary rules that match `text` (safe UTF-8, word-boundary aware).
    pub async fn match_translation_glossary_for_text(
        &self,
        text: String,
        max_items: usize,
    ) -> StoreResult<Vec<StoredTranslationGlossaryEntry>> {
        self.exec(move |conn| ops::match_translation_glossary_for_text(conn, &text, max_items))
            .await
    }
}
