# Spec: Rust Streaming Batch List Translation Engine & Full-Pipeline Glossary/Fallback Closure

## Problem & Motivation
1. **Inbox List Translation N+1 RPC & Blocking Latency**: Today `InboxListTranslationController` executes up to 24 separate `translation.cache_get` RPCs, then blocks sequentially on non-streaming 6-message `ai.translate_text` chunks before any row in a batch appears, cannot cancel cleanly mid-stream, and fires up to 24 separate `translation.cache_set` RPCs back to the daemon.
2. **Reader Streaming Translation Glossary & Failover Gap**: While `ai.translate_text` automatically merges SQLite-persisted glossary terms (`merge_stored_glossary_for_text`) and attaches `fallback_key` (`resolve_fallback_api_key`), `crates/plume-daemon/src/rpc/ai_translate_stream.rs` currently skips both — causing Reader streaming translations to miss persisted SQLite glossary constraints and multi-provider fallback resilience.

## Goals
1. **Single-RPC SQLite Batch Cache Coalescing**: Add `Store::get_ai_cache_batch` (single parameterized `IN (...)` query) and `Store::set_ai_cache_batch` (single transaction) in `plume-store`.
2. **Streaming Batch List Translation RPC (`ai.translate_batch_stream`)**:
   - Accept up to 24 visible rows (`message_id`, `subject`, `snippet`, `source_language_code`), `target_language`, optional `tone`, `force_refresh`, optional `stream_id`, and optional caller `glossary`.
   - Immediately resolve all cached rows (`tr:list_row|<message_id>|<target>`) in one SQLite batch query and return them synchronously in `AiTranslateBatchStreamResult.cached_items` along with `pending_count`.
   - For uncached rows, merge SQLite glossary terms via `merge_stored_glossary_for_text`, build `AiClient::for_scenario(..., AiScenario::Translation).with_fallback_key(fallback_key)`, and stream responses in real time using `complete_stream` (Responses API SSE `/responses` with Chat Completions & CLI fallback).
   - Incrementally detect completed `[SEG N]` blocks *as SSE deltas arrive*: as soon as each row segment finishes, immediately parse its subject & snippet, persist `ListRowTranslation`-compatible JSON into SQLite `ai_cache` (`tr:list_row|<message_id>|<target>`), and emit `DaemonEvent::AiStreamDelta` with `kind = "translate_batch_item"` carrying the serialized `BatchTranslatedRowItem` JSON.
   - Emit `DaemonEvent::AiStreamCompleted` (`kind = "translate_batch"`) when finished or `DaemonEvent::AiStreamError` (`kind = "translate_batch"`) on failure/cancel, registering the active stream in `state.active_ai_streams` so `ai.cancel_stream` aborts cleanly.
   - In `--demo` mode (when `settings.ai.enabled == false`), progressively stream realistic localized row translations item-by-item with short pacing so the UI reveals rows smoothly and supports mid-stream cancel.
3. **Reader `ai.translate_stream` Glossary & Failover Parity**:
   - Update `crates/plume-daemon/src/rpc/ai_translate_stream.rs` to call `merge_stored_glossary_for_text` on `subject + body`, incorporate the merged glossary into `build_translate_stream_cache_key`, attach `with_fallback_key(resolve_fallback_api_key(state, &settings.ai))`, and pass merged glossary terms to both live AI and demo reasoning/translation paths.
4. **Swift Streaming Controller & Cancel UX**:
   - Introduce `AiTranslateBatchModels.swift`, `PlumeClient+TranslateBatch.swift`, and `InboxBatchTranslateStreamHub.swift` (bridged from `AppStore+Events.swift`).
   - Upgrade `InboxListTranslationController.syncVisibleMessages` to invoke `ai.translate_batch_stream` in a single round-trip, apply `cached_items` immediately, reveal streamed items row-by-row as `translate_batch_item` events arrive, and expose `cancelActiveBatchTranslation(store:)` via `ai.cancel_stream`.
   - Upgrade `ListTranslationControlView` to surface an inline Stop/Cancel action when batch streaming is active (both in the menu and in the compact status strip when streaming), without breaking the `ViewThatFits` responsive toolbar layout.

## Non-Goals & Constraints
- Preserve full backward compatibility with `translation.cache_get` / `translation.cache_set` and existing `ListRowTranslation` JSON schema (`messageId`, `targetLanguage`, `sourceLanguageCode`, `translatedSubject`, `translatedSnippet`).
- Do NOT modify `crates/plume-protocol/src/events.rs` or `apple/Sources/PlumeModels/Models.swift`; reuse `DaemonEvent::AiStreamDelta` (`kind: "translate_batch_item"`), `AiStreamCompleted` (`kind: "translate_batch"`), and `AiStreamError` (`kind: "translate_batch"`).
- Strict `#![forbid(unsafe_code)]`, zero third-party Swift dependencies, all production files ≤ 800 lines, and full EN/ZH localization parity.
