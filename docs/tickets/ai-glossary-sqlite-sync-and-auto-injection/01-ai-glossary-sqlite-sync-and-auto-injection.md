# Ticket 01: SQLite Translation Glossary Persistence, Daemon Auto-Injection & Bidirectional Sync Studio

- **ID**: `ai-glossary-sqlite-sync-and-auto-injection-01`
- **Spec**: `docs/specs/ai-glossary-sqlite-sync-and-auto-injection.md`
- **Complexity**: `complex`
- **Touches UI**: `true`

## Scope & Owned Paths
- `crates/plume-store/src/schema.rs` (minimal ≤ 26-line table + schema_version 16)
- `crates/plume-store/src/ops/translation_glossary.rs` (new)
- `crates/plume-store/src/ops/mod.rs` (add `mod translation_glossary; pub use translation_glossary::*;`)
- `crates/plume-store/src/store_translation_glossary.rs` (new)
- `crates/plume-store/src/lib.rs` (minimal ≤ 6-line `mod` + `pub use`)
- `crates/plume-protocol/src/translation_glossary.rs` (new)
- `crates/plume-protocol/src/lib.rs` (add `mod translation_glossary; pub use translation_glossary::*;`)
- `crates/plume-daemon/src/rpc/ai_glossary.rs` (new)
- `crates/plume-daemon/src/rpc/mod.rs` (register `mod ai_glossary;` + dispatch `ai.glossary_*`)
- `crates/plume-daemon/src/rpc/ai_polish_translate.rs` (minimal ≤ 25-line auto-merge hook in `handle_ai_translate_text`)
- `apple/Sources/PlumeClient/PlumeClient+TranslationGlossary.swift` (new)
- `apple/Sources/PlumeReaderKit/TranslationGlossarySyncModels.swift` (new)
- `apple/Sources/PlumeReaderKit/TranslationGlossarySyncL10n.swift` (new)
- `apple/Sources/PlumeReaderKit/TranslationGlossarySyncEngine.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/TranslationGlossarySyncBarView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/TranslationGlossarySheetView.swift` (minimal ≤ 18-line sync bar embed)

## Implementation Requirements
1. **Rust `plume-store` (`#![forbid(unsafe_code)]`)**:
   - `schema.rs`: add `CREATE TABLE IF NOT EXISTS translation_glossary (...)` with `id`, `source_term`, `source_norm UNIQUE`, `target_term`, `preserve_original`, `note`, `domain`, `is_enabled`, `created_at_ts`, `updated_at_ts`, plus `idx_translation_glossary_enabled` and `INSERT OR IGNORE INTO schema_version(version) VALUES (16)`.
   - `ops/translation_glossary.rs`: define `StoredTranslationGlossaryEntry` and `UpsertTranslationGlossaryInput`, and implement `list_translation_glossary`, `upsert_translation_glossary_batch`, `replace_translation_glossary`, `delete_translation_glossary`, and `match_translation_glossary_for_text` (normalized lowercase containment with safe UTF-8 handling, capped at `max_items`).
   - `store_translation_glossary.rs`: expose async `impl Store` wrappers via `self.exec(...)`, matching `store_translation_memory.rs` conventions.
   - `lib.rs`: add `mod store_translation_glossary;` and re-export `StoredTranslationGlossaryEntry`, `UpsertTranslationGlossaryInput` in the existing `pub use ops::{...};` block (keep total file ≤ 780 lines).
2. **Rust `plume-protocol` (`#![forbid(unsafe_code)]`)**:
   - `translation_glossary.rs`: define serde structs `TranslationGlossaryRecord`, `TranslationGlossaryUpsertItem`, `TranslationGlossaryListParams`, `TranslationGlossaryListResult`, `TranslationGlossaryUpsertParams`, `TranslationGlossaryUpsertResult`, `TranslationGlossarySyncParams`, `TranslationGlossarySyncResult`, `TranslationGlossaryDeleteParams`, `TranslationGlossaryDeleteResult`, `TranslationGlossaryMatchPreviewParams`, `TranslationGlossaryMatchPreviewResult`.
   - Re-export from `crates/plume-protocol/src/lib.rs`.
3. **Rust `plume-daemon` (`#![forbid(unsafe_code)]`)**:
   - `rpc/ai_glossary.rs`:
     - Handle `ai.glossary_list`, `ai.glossary_upsert`, `ai.glossary_delete`, `ai.glossary_sync_replace`, `ai.glossary_match_preview`.
     - In `demo_mode`, when SQLite has 0 entries, return rich bilingual demo glossary records (`Plume Mail`, `Responses API`, `NDA`, `SLA`, `Invoice`) and mark `is_demo_seeded: true`.
     - Provide `pub(super) async fn merge_stored_glossary_for_text(state: &Arc<DaemonState>, text: &str, request_items: Vec<TranslationGlossaryParam>) -> Vec<plume_ai::TranslationGlossaryItem>` that loads matched enabled SQLite entries and merges them with `request_items` (dedup by lowercased trimmed source term; caller items override stored items; max 60 items).
   - `rpc/mod.rs`: register `mod ai_glossary;` and route `"ai.glossary_list" | "ai.glossary_upsert" | "ai.glossary_delete" | "ai.glossary_sync_replace" | "ai.glossary_match_preview"`.
   - `rpc/ai_polish_translate.rs`: in `handle_ai_translate_text`, call `super::ai_glossary::merge_stored_glossary_for_text(state, &combined_text, p.glossary).await` instead of only mapping `p.glossary`, ensuring automatic SQLite glossary enforcement across all `ai.translate_text` callers.
4. **Swift Client (`PlumeClient+TranslationGlossary.swift`)**:
   - Define `Codable, Sendable` DTOs matching Rust protocol snake_case fields (`DaemonTranslationGlossaryRecord`, `DaemonTranslationGlossaryListResult`, `DaemonTranslationGlossarySyncResult`, `DaemonTranslationGlossaryMatchPreviewResult`) and async `PlumeClient` RPC wrappers (`listTranslationGlossary`, `upsertTranslationGlossary`, `deleteTranslationGlossary`, `syncReplaceTranslationGlossary`, `previewTranslationGlossaryMatches`).
5. **Pure Sync Engine & L10n (`PlumeReaderKit`, depends only on `PlumeModels`)**:
   - `TranslationGlossarySyncModels.swift`: `GlossarySyncRecordSnapshot`, `GlossarySyncState`, `GlossaryMergeOutcome`, `GlossaryCsvImportResult`, `GlossaryMatchPreviewSnapshot`.
   - `TranslationGlossarySyncL10n.swift`: symmetric EN + ZH-Hans keys.
   - `TranslationGlossarySyncEngine.swift`:
     - `merge(local:daemon:)` deterministic merge by normalized source term returning merged `[TranslationGlossaryEntry]` + counts (`addedFromDaemon`, `pushedFromLocal`, `updated`).
     - `exportCsv(entries:)` & `parseCsvOrTsv(_ raw: String)` supporting standard CSV/TSV with header detection and quoted fields.
     - `localMatchPreview(text:entries:)` fallback helper for offline/demo preview.
6. **Atelier Sync Bar UI (`PlumeReaderUI`)**:
   - `TranslationGlossarySyncBarView.swift` (keep ≤ 620 lines):
     - Compact Atelier strip displaying SQLite sync badge (synced count + "Daemon Auto-Inject ON" pill), **Sync & Push** button, **Import CSV/TSV** & **Export CSV** actions (via `NSOpenPanel` / `NSSavePanel`), and **Live Match Probe** popover calling `store.client.previewTranslationGlossaryMatches(...)` against `activeMessageContext` (or custom test phrase).
     - Auto-syncs cleanly with daemon on initial appear (merging SQLite ↔ local store without wiping user entries) and offers instant push whenever local entries change.
   - `TranslationGlossarySheetView.swift`: embed `TranslationGlossarySyncBarView(store: store, glossaryStore: glossaryStore, activeMessageContext: activeMessageContext, localeCode: localeCode, isDemoMode: effectiveDemoMode)` right below `headerBar` (≤ 18 lines added; total stays ≤ 715 lines).

## Redlines & Zero-Compile Fast Dev Rules
- Every `.rs` and `.swift` file MUST stay ≤ 800 lines; strictly `#![forbid(unsafe_code)]`; zero third-party Swift dependencies; explicit Swift module imports (`PlumeReaderKit` must NOT import `PlumeClient`).
- Do NOT touch any in-flight files (`crates/plume-ai/src/translation.rs`, `crates/plume-daemon/src/rpc/ai_translate_stream.rs`, `MessageDetailView*.swift`, `SettingsView+AI.swift`, `AppStore+Events.swift`).
- **Fast dev mode**: Do NOT write unit tests, and do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`. Deliver clean, compiling production code with EN/ZH parity and `--demo` support, then finish.
