# AI Batch Analyze Live Streaming & Reasoning Workbench (`ai.batch_analyze_stream`)

## 1. Problem & Product Goal
Plume Mail's single-message AI capabilities (`ai.summarize_stream`, `ai.draft_reply_stream`, `ai.polish_text_stream`, `ai.ask_inbox_stream`, `ai.translate_stream`, `ai.translate_batch_stream`, `ai.complete_text_stream`) all deliver smooth real-time streaming via the OpenAI Responses API (`/responses`) with collapsible reasoning traces and mid-flight cancellation. However, multi-select batch intelligence (`ai.batch_analyze` in `MultiSelectAiBatchCardView`) still uses a blocking non-streaming JSON-RPC request, forcing users analyzing 3–20 multilingual emails to stare at a spinner for 10–25 seconds with no progress, no reasoning transparency, and no cancel control.

This feature adds a first-class streaming batch analysis pipeline (`ai.batch_analyze_stream`) across `plume-ai`, `plume-protocol`, `plume-daemon`, `PlumeClient`, `PlumeAppCore`, and `PlumeTriageUI`, streaming real-time bilingual executive findings and collapsible Responses API reasoning deltas before seamlessly hydrating the structured comparison matrix and priority triage cards.

## 2. Architecture & Protocol Contract

### 2.1 Protocol (`crates/plume-protocol/src/ai_batch_stream.rs`)
- `AiBatchAnalyzeStreamParams`:
  - `message_ids: Vec<String>` (deduped, capped to `MAX_BATCH_ANALYZE_MESSAGES = 20`)
  - `mode: String` (`"briefing"` | `"compare"` | `"triage"`, normalized via `normalize_batch_mode`)
  - `output_language: Option<String>`
  - `ui_locale: Option<String>`
  - `force_refresh: bool` (default `false`)
  - `inject_stored_glossary: bool` (default `true`)
- `AiBatchAnalyzeStreamStartResult`:
  - `stream_id: String`
  - `cached: bool`
  - `glossary_injected_count: usize`
  - `analyzed_count: usize`
  - `result: Option<AiBatchAnalyzeResult>` (populated immediately when cache hits and `force_refresh == false`)
- Reuse existing `DaemonEvent::{AiStreamDelta, AiStreamCompleted, AiStreamError}` without expanding the enum:
  - `kind: "batch_analyze_reasoning"` — Responses API reasoning/thinking text deltas
  - `kind: "batch_analyze"` — live prose/headline & findings text deltas (stripped before `<<<PLUME_META>>>`)
  - `AiStreamCompleted` (`kind: "batch_analyze"`) — `result` serialized as `AiBatchAnalyzeResult`
  - `AiStreamError` (`kind: "batch_analyze"`) — error message + `canceled: bool`

### 2.2 Rust AI Engine (`crates/plume-ai/src/batch_analyze_stream.rs`)
- `#![forbid(unsafe_code)]`, file ≤ 450 lines.
- `AiClient::analyze_message_batch_stream(...)`:
  - Reuses `BatchEmailInput`, `AiBatchAnalyzeOutput`, `normalize_batch_mode`, and `build_glossary_prompt_section`.
  - Prompt format instructs the model to:
    1. First stream a concise executive headline and 3–5 bullet key findings in the requested `output_language` (human-readable Markdown, streamed directly to `on_text` as tokens arrive);
    2. Then emit the sentinel delimiter `<<<PLUME_META>>>` followed by strict JSON containing `headline`, `key_findings`, `comparison_rows`, and `triage_items`.
  - Buffers trailing characters safely around `<<<PLUME_META>>>` (same sliding-window sentinel guard as `briefing_stream.rs`) so raw JSON metadata never leaks into the visible prose stream.
  - Streams via `self.complete_with_reasoning_stream(...)` so Responses API `/responses` reasoning summaries, Chat Completions fallback, CLI fallback, scenario routing (`AiScenario::Analysis`), and resilience retries work uniformly.
  - Resilient parser: extracts JSON after `<<<PLUME_META>>>` (or falls back to synthesizing `headline` + `key_findings` from the streamed prose if a model omits the delimiter).

### 2.3 Rust Daemon RPC (`crates/plume-daemon/src/rpc/ai_batch_stream.rs`)
- Register `"ai.batch_analyze_stream"` in `crates/plume-daemon/src/rpc/mod.rs`.
- Reuse `build_batch_input`, `build_batch_cache_key`, `map_ai_output`, `build_demo_batch_result` from `ai_batch.rs` (changing only their visibility to `pub(super)` without adding lines to `ai_batch.rs`).
- Load enabled SQLite glossary entries when `inject_stored_glossary == true` (up to 40 terms) and include glossary fingerprint in cache key.
- Cache hit path (`!force_refresh`): return `cached: true` with `result: Some(cached_result)` immediately.
- Demo mode path: spawn async cancellable task emitting 3 realistic `batch_analyze_reasoning` chunks + chunked `batch_analyze` bilingual executive overview deltas + final `AiStreamCompleted` carrying `build_demo_batch_result(...)`.
- Live AI path: register `CancellationToken` in `state.ai_streams` so `ai.cancel_stream` aborts immediately, run `AiClient::analyze_message_batch_stream`, cache successful result in `ai_cache`, record SQLite AI telemetry, and emit `AiStreamCompleted` / `AiStreamError`.

### 2.4 Swift Models, Client & Stream Hub
- `PlumeModels/AiBatchStreamModels.swift`: `AiBatchAnalyzeStreamParams`, `AiBatchAnalyzeStreamStartResult`.
- `PlumeClient/PlumeClient+AiBatchStream.swift`: `aiBatchAnalyzeStream(...)`.
- `PlumeAppCore/State/BatchAnalyzeStreamHub.swift`: `@MainActor @Observable public final class BatchAnalyzeStreamHub`:
  - Tracks `activeStreamId`, `selectionFingerprint`, `activeLensMode`, `isStreaming`, `isReasoningActive`, `streamedText`, `reasoningText`, `ttftMs`, `elapsedMs`, `glossaryInjectedCount`, `completedResult: AiBatchAnalyzeResult?`, `errorMessage`, `wasCanceled`.
  - Methods: `start(...)`, `cancel(client:)`, `reset()`, `handleDelta(streamId:kind:delta:)`, `handleCompleted(streamId:result:)`, `handleError(streamId:error:canceled:)`.
- `AppStore+Events.swift`: route `kind == "batch_analyze"` and `kind == "batch_analyze_reasoning"` to `BatchAnalyzeStreamHub.shared`.

### 2.5 SwiftUI Multi-Select Live Streaming Workbench (`PlumeTriageUI`)
- `MultiSelectBatchStreamL10n.swift`: full EN/ZH parity strings.
- `MultiSelectBatchStreamBannerView.swift`:
  - Plume Atelier surface showing live streaming indicator, active lens badge, TTFT ms / elapsed clock, injected glossary term pill, and instant **Stop** button calling `ai.cancel_stream`.
  - Collapsible **Model Reasoning / 模型思考过程** disclosure box with monospaced/editorial scroll area while reasoning tokens arrive.
  - Live streamed bilingual executive prose preview that smoothly transitions into the structured `MultiSelectAiBatchReport` cards upon `AiStreamCompleted`.
- `MultiSelectAiBatchCardView+Streaming.swift` + minimal hook in `MultiSelectAiBatchCardView.swift`:
  - Drives `triggerStreamingAnalysis(forceRefresh:)` through `BatchAnalyzeStreamHub.shared`, with automatic fallback to `client.aiBatchAnalyze` if an older daemon returns method-not-found.
  - Keeps `MultiSelectAiBatchCardView.swift` ≤ 750 lines by delegating stream orchestration and mapping to the new extension file.

## 3. Non-Goals & Guardrails
- Do not modify `InboxBriefingSheet*`, `MessageDetailView+Toolbar.swift`, or `ComposeWindowView+Toolbar.swift`.
- Keep Rust `#![forbid(unsafe_code)]`, zero third-party Swift deps, and all production files ≤ 800 lines.
- No fake stubs; real `/responses` streaming and realistic `--demo` streaming must both work end-to-end.
