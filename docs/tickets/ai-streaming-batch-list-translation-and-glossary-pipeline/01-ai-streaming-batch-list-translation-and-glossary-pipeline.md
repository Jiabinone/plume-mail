# Ticket: ai-streaming-batch-list-translation-and-glossary-pipeline-01

## Objective
Build the end-to-end Rust streaming batch list translation pipeline (`ai.translate_batch_stream`) with single-query SQLite batch caching, incremental per-row SSE streaming and persistence, clean cancellation, and Swift `InboxListTranslationController` integration — while simultaneously closing the SQLite glossary auto-injection and fallback-key gap in `ai.translate_stream`.

## Owned Paths (Strictly Scoped)
- `crates/plume-store/src/ops/ai_cache_batch.rs` (new)
- `crates/plume-store/src/ops/mod.rs` (export `ai_cache_batch`)
- `crates/plume-store/src/store_ai_cache_batch.rs` (new)
- `crates/plume-store/src/lib.rs` (declare `mod store_ai_cache_batch;`, keep ≤ 800 lines)
- `crates/plume-protocol/src/ai_translate_batch.rs` (new)
- `crates/plume-protocol/src/lib.rs` (declare & re-export `ai_translate_batch`)
- `crates/plume-daemon/src/rpc/ai_translate_batch.rs` (new)
- `crates/plume-daemon/src/rpc/ai_translate_stream.rs` (auto-inject stored SQLite glossary + attach `fallback_key`)
- `crates/plume-daemon/src/rpc/mod.rs` (register `ai.translate_batch_stream`)
- `apple/Sources/PlumeModels/AiTranslateBatchModels.swift` (new)
- `apple/Sources/PlumeClient/PlumeClient+TranslateBatch.swift` (new)
- `apple/Sources/PlumeAppCore/State/InboxBatchTranslateStreamHub.swift` (new)
- `apple/Sources/PlumeAppCore/State/AppStore+Events.swift` (route `translate_batch_item` / `translate_batch` events)
- `apple/Sources/PlumeTriageUI/Views/InboxListTranslationController.swift` (upgrade to streaming single-RPC batch pipeline + cancel)
- `apple/Sources/PlumeTriageUI/Views/ListTranslationControlView.swift` (add Stop/Cancel control while streaming + EN/ZH copy)

## Implementation Plan

### 1. Rust Store Batch AI Cache (`plume-store`)
- Create `crates/plume-store/src/ops/ai_cache_batch.rs` (`#![forbid(unsafe_code)]`):
  - `get_ai_cache_batch(conn: &Connection, keys: &[String]) -> StoreResult<HashMap<String, String>>`: deduplicates non-empty keys, queries `SELECT cache_key, content_json FROM ai_cache WHERE cache_key IN (?1, ...)` in safe chunks (e.g., 100 keys/chunk), returns found entries.
  - `set_ai_cache_batch(conn: &Connection, entries: &[(String, String, String)]) -> StoreResult<()>`: writes `(cache_key, kind, content_json)` using `INSERT INTO ai_cache (cache_key, kind, content_json, updated_at_ts) VALUES (?1, ?2, ?3, ?4) ON CONFLICT(cache_key) DO UPDATE SET kind = excluded.kind, content_json = excluded.content_json, updated_at_ts = excluded.updated_at_ts` inside a single unchecked transaction or prepared statement batch.
- Wire async `Store::get_ai_cache_batch` and `Store::set_ai_cache_batch` in `crates/plume-store/src/store_ai_cache_batch.rs`, declaring `mod store_ai_cache_batch;` in `crates/plume-store/src/lib.rs` and `mod ai_cache_batch; pub use ai_cache_batch::*;` in `crates/plume-store/src/ops/mod.rs`.

### 2. Rust Protocol (`plume-protocol`)
- Create `crates/plume-protocol/src/ai_translate_batch.rs`:
  - `BatchTranslateRowInput { message_id: String, subject: String, snippet: String, source_language_code: Option<String> }`
  - `AiTranslateBatchStreamParams { stream_id: Option<String>, target_language: Option<String>, tone: Option<String>, force_refresh: bool, items: Vec<BatchTranslateRowInput>, glossary: Vec<TranslationGlossaryParam> }`
  - `BatchTranslatedRowItem { message_id: String, target_language: String, source_language_code: Option<String>, translated_subject: String, translated_snippet: String, from_cache: bool, completed_count: u32, total_count: u32 }`
  - `AiTranslateBatchStreamResult { stream_id: String, target_language: String, cached_items: Vec<BatchTranslatedRowItem>, pending_count: u32, total_count: u32, is_demo: bool }`
- Re-export from `crates/plume-protocol/src/lib.rs`.

### 3. Rust Daemon RPC (`plume-daemon`)
- Create `crates/plume-daemon/src/rpc/ai_translate_batch.rs`:
  - Validate & cap items to 24 non-empty rows.
  - Normalize `target_language` (default `settings.ai.target_language`), compute cache key `tr:list_row|{message_id}|{target_language}` matching Swift's `ListRowTranslation.cacheKey`.
  - When `!p.force_refresh`, call `state.store.get_ai_cache_batch(...)` once; parse cached JSON (`translatedSubject` / `translatedSnippet`, handling camelCase `ListRowTranslation` fields) into `cached_items`.
  - For uncached items, if none remain, return immediately with `pending_count: 0`.
  - If `settings.ai.enabled`:
    - Call `super::ai_glossary::merge_stored_glossary_for_text(state, &combined_text, p.glossary).await`.
    - Construct `AiClient::for_scenario(&settings.ai, api_key, AiScenario::Translation)?.with_fallback_key(resolve_fallback_api_key(state, &settings.ai))`.
    - Register stream in `state.active_ai_streams` with `kind = "translate_batch"` so `ai.cancel_stream` aborts immediately.
    - Process uncached items in batches of up to 6 using a structured `[SEG i]\nSUBJECT: ...\nSNIPPET: ...` prompt with glossary rules injected, calling `client.complete_stream(system, user, on_delta)`.
    - Inside an incremental parser buffer, whenever `[SEG k]` is followed by `[SEG k+1]` (or stream finishes), immediately extract that row's translated subject & snippet, persist compatible `ListRowTranslation` JSON (`{"messageId":...,"targetLanguage":...,"sourceLanguageCode":...,"translatedSubject":...,"translatedSnippet":...}`) to `ai_cache`, and emit `DaemonEvent::AiStreamDelta { stream_id, message_id: MessageId("translate_batch".into()), kind: "translate_batch_item".into(), delta: serde_json::to_string(&item) }`.
    - After all chunks finish, flush any remaining unemitted rows with graceful fallback and emit `DaemonEvent::AiStreamCompleted { stream_id, message_id, kind: "translate_batch", result: json!({ "completed_count": ..., "total_count": ... }) }`.
  - If `!settings.ai.enabled && state.config.demo_mode`:
    - Register active stream and progressively emit realistic localized demo translations (respecting merged SQLite glossary rules and `target_language`) item-by-item with ~45ms delay, checking `canceled` flag between items, then emit `AiStreamCompleted`.
- Update `crates/plume-daemon/src/rpc/ai_translate_stream.rs`:
  - Call `super::ai_glossary::merge_stored_glossary_for_text(state, &format!("{}\n{}", p.subject, p.body), p.glossary).await` before computing the cache key fingerprint (so toggling/editing SQLite glossary entries naturally busts stale stream caches) and pass the merged glossary to both live AI (`translate_stream_with_reasoning`) and demo streaming paths.
  - Attach `.with_fallback_key(super::ai_resilience::resolve_fallback_api_key(state, &settings.ai))` to `AiClient::for_scenario(...)`.
- Wire `"ai.translate_batch_stream"` in `crates/plume-daemon/src/rpc/mod.rs`.

### 4. Swift Models, Client, Stream Hub & Triage UI
- Create `apple/Sources/PlumeModels/AiTranslateBatchModels.swift` with `Codable` `Sendable` structs matching Rust snake_case JSON (`BatchTranslateRowInput`, `AiTranslateBatchStreamParams`, `BatchTranslatedRowItem`, `AiTranslateBatchStreamResult`).
- Create `apple/Sources/PlumeClient/PlumeClient+TranslateBatch.swift` adding `aiTranslateBatchStream(...)`.
- Create `apple/Sources/PlumeAppCore/State/InboxBatchTranslateStreamHub.swift` (`@MainActor @Observable`):
  - Bridges `translate_batch_item`, `translate_batch` completed, and `translate_batch` error events to registered callbacks keyed by `streamId`.
- Update `apple/Sources/PlumeAppCore/State/AppStore+Events.swift`:
  - Route `kind == "translate_batch_item"` in `.aiStreamDelta`, and `kind == "translate_batch"` in `.aiStreamCompleted` / `.aiStreamError` to `InboxBatchTranslateStreamHub.shared`.
- Update `apple/Sources/PlumeTriageUI/Views/InboxListTranslationController.swift`:
  - Track `activeStreamId: String?`. Cancel previous batch stream cleanly on new sync, toggle-off, or explicit cancel.
  - Replace the N+1 `getTranslationCache` + chunked `aiTranslateText` + `setTranslationCache` loop in `syncVisibleMessages` with a single `store.client.aiTranslateBatchStream(...)` call: apply `ack.cachedItems` synchronously, subscribe to `InboxBatchTranslateStreamHub.shared` for live row-by-row updates as `translate_batch_item` arrives, and cleanly settle on completed/error/cancel.
  - Keep graceful demo fallback if daemon is unreachable in `--demo` preview contexts.
  - Add `cancelActiveBatchTranslation(store: AppStore) async`.
- Update `apple/Sources/PlumeTriageUI/Views/ListTranslationControlView.swift`:
  - When `controller.isTranslating` is true, add a clean Stop/Cancel menu item (EN: "Stop Translating", ZH: "停止翻译") and an inline compact streaming progress + stop pill inside `ListTranslationStatusBannerView` so users can watch live row-by-row streaming progress and stop at any time.

## Quality & Delivery Requirements (Fast Dev Mode)
- **严禁编写单元测试、严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**（统一在每 3 轮验收轮集中验证）。
- 请人工逐行核对 Rust/Swift 语法、字段命名与 serde `CodingKeys` 严格对齐、Swift 6 `Sendable` / `@MainActor` / `package` 访问级别、显式模块 `import`（严禁 `@_exported import`）、单文件严格 ≤ 800 行、EN/ZH 文案对称与 `--demo` 流畅渐进体验，确保一次可编译通过。
