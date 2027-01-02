# Ticket: ai-thread-copilot-live-streaming-and-reasoning-trace-01

## Objective
Implement end-to-end live Responses API streaming with collapsible reasoning/thinking trace and Stop/Cancel support for Thread Copilot across Rust (`plume-ai`, `plume-protocol`, `plume-daemon`) and Swift (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit`, `PlumeReaderUI`).

## Zero-Compile Fast-Dev Rules (STRICT)
- **DO NOT** write unit tests and **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- You MAY inspect line counts via `wc -l` and verify EN/ZH-Hans localization key symmetry statically before committing.
- Never include any real API key in code, comments, or fixtures.
- Rust must uphold `#![forbid(unsafe_code)]`; Swift must use zero third-party dependencies, strict Swift 6 concurrency (`Sendable`, `@MainActor`), explicit `import`s, and keep every file ≤ 800 lines.

## Owned Paths (Modify / Create ONLY these files)
- `crates/plume-ai/src/copilot_stream.rs` (new)
- `crates/plume-ai/src/lib.rs`
- `crates/plume-protocol/src/params.rs`
- `crates/plume-protocol/src/results.rs`
- `crates/plume-daemon/src/rpc/ai_copilot_stream.rs` (new)
- `crates/plume-daemon/src/rpc/mod.rs`
- `apple/Sources/PlumeModels/Models.swift`
- `apple/Sources/PlumeClient/PlumeClient+AI.swift`
- `apple/Sources/PlumeAppCore/State/ThreadCopilotAiStreamHub.swift` (new)
- `apple/Sources/PlumeAppCore/State/AppStore+Events.swift`
- `apple/Sources/PlumeReaderKit/ThreadCopilotModels.swift`
- `apple/Sources/PlumeReaderKit/ThreadCopilotL10n.swift`
- `apple/Sources/PlumeReaderUI/Views/ThreadCopilotSheetView.swift`
- `apple/Sources/PlumeReaderUI/Views/ThreadCopilotSheetView+LiveStreaming.swift` (new)

## Implementation Plan

### 1. Rust Dual-Channel Streaming (`crates/plume-ai`)
1. Create `crates/plume-ai/src/copilot_stream.rs`:
   - Define `#[derive(Debug, Clone, PartialEq, Eq)] pub enum AiStreamChunk { Text(String), Reasoning(String) }`.
   - Implement `AiClient::stream_thread_copilot(&self, system_prompt: &str, user_prompt: &str, on_chunk: &mut (dyn FnMut(AiStreamChunk) + Send)) -> Result<(String, String)>` returning `(full_text, full_reasoning)`.
   - For `AiBackend::Cli`, call existing `self.complete_with_meta(system_prompt, user_prompt)` (or `complete_cli`) and emit `AiStreamChunk::Text(text)`.
   - For `AiBackend::Api`, support `OpenAiProtocol::Responses`, `ChatCompletions`, and `Auto` (fallback when nothing emitted and `is_protocol_fallback_error` is true):
     - **Responses SSE**: Reuse `ResponsesRequest` from `crate::providers` (do NOT add unknown JSON fields that break proxy endpoints; use existing `model`, `instructions`, `input`, `temperature`, `reasoning`, `stream: Some(true)`). Parse SSE events:
       - `response.reasoning_summary_text.delta` and `response.reasoning_text.delta`: extract `val.get("delta").and_then(Value::as_str)` -> append to `full_reasoning`, increment `reasoning_chunks`, emit `AiStreamChunk::Reasoning(delta)`.
       - `response.output_text.delta`: extract `delta` -> append to `full_text`, emit `AiStreamChunk::Text(delta)`.
       - Fallback on `response.output_text.done`, `response.content_part.done` (ignoring reasoning part kinds), `response.completed`, and non-SSE `application/json`.
       - Record telemetry via `self.record_provider_telemetry("responses_copilot_stream", ...)`.
     - **Chat Completions SSE**: Reuse `ChatRequest` from `crate::providers`. Extract `choices[0].delta.reasoning_content` or `choices[0].delta.reasoning` -> emit `AiStreamChunk::Reasoning(delta)`; extract `choices[0].delta.content` -> emit `AiStreamChunk::Text(delta)`. Record telemetry via `self.record_provider_telemetry("chat_copilot_stream", ...)`.
2. Export `mod copilot_stream;` and `pub use copilot_stream::AiStreamChunk;` in `crates/plume-ai/src/lib.rs`.

### 2. Protocol & Daemon RPC (`plume-protocol`, `plume-daemon`)
1. Add `AiThreadCopilotStreamParams` in `crates/plume-protocol/src/params.rs` and `AiThreadCopilotStreamResult` in `crates/plume-protocol/src/results.rs`.
2. Create `crates/plume-daemon/src/rpc/ai_copilot_stream.rs`:
   - Implement `pub(super) async fn handle_ai_thread_copilot_stream(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse`.
   - Validate non-empty `user_prompt` (trim & bound `system_prompt` / `user_prompt` safely by char count to prevent runaway payloads).
   - Resolve `stream_id`, register `ActiveAiStream` (`canceled: Arc<AtomicBool>`, `handle`) in `state.active_ai_streams` before spawning, and clean up on completion/cancellation (mirror `ai_stream.rs` locking pattern carefully).
   - **Live AI path (`settings.ai.enabled`)**: build `AiClient::for_scenario(&settings.ai, api_key, AiScenario::Analysis)` and run `stream_thread_copilot` sending `DaemonEvent::AiStreamDelta` with `kind: "thread_copilot_reasoning"` for `AiStreamChunk::Reasoning` and `kind: "thread_copilot"` for `AiStreamChunk::Text` (respecting `canceled.load(Ordering::Relaxed)`). On completion emit `DaemonEvent::AiStreamCompleted` with `kind: "thread_copilot"` and `result: serde_json::to_value(AiDraftReplyResult { subject: String::new(), body: final_text })`. On error/cancel emit `DaemonEvent::AiStreamError { kind: "thread_copilot", ... }`.
   - **Demo / AI-disabled path**: stream 3–4 realistic localized reasoning step chunks (in Chinese if `output_language` starts with `"zh"` or `user_prompt` contains CJK, else English) via `kind: "thread_copilot_reasoning"` with `DEMO_AI_STREAM_CHUNK_DELAY_MS`, followed by chunked bilingual answer tokens via `kind: "thread_copilot"` referencing `[#1]`/`[#2]` so `--demo` shows the full live reasoning + streaming experience offline.
3. Wire `mod ai_copilot_stream;` and `"ai.thread_copilot_stream" => ai_copilot_stream::handle_ai_thread_copilot_stream(state, &req.id, req.params).await,` in `crates/plume-daemon/src/rpc/mod.rs`.

### 3. Swift Protocol, Client & Stream Hub
1. `apple/Sources/PlumeModels/Models.swift`:
   - Add `public struct AiThreadCopilotStreamResult: Codable, Sendable, Equatable { public let streamId: String ... }` (coding key `stream_id`).
   - In `DaemonEvent` decoding for `"ai_stream_completed"`, extend `else if meta.kind == "draft_reply" || meta.kind == "polish_text" || meta.kind == "thread_copilot"` so `thread_copilot` decodes `AiDraftReplyResult` without changing `DaemonEvent` enum arity.
2. `apple/Sources/PlumeClient/PlumeClient+AI.swift`:
   - Add `public func aiThreadCopilotStream(messageId: String, systemPrompt: String, userPrompt: String, outputLanguage: String? = nil, streamId: String? = nil) async throws -> AiThreadCopilotStreamResult`.
3. Create `apple/Sources/PlumeAppCore/State/ThreadCopilotAiStreamHub.swift`:
   - `@MainActor package final class ThreadCopilotAiStreamHub` with `shared` singleton, `register(streamId:onReasoningDelta:onTextDelta:onCompleted:onError:)`, `unregister(streamId:)`, `handleReasoningDelta`, `handleTextDelta`, `handleCompleted`, `handleError`.
4. `apple/Sources/PlumeAppCore/State/AppStore+Events.swift`:
   - Route `kind == "thread_copilot_reasoning"` and `kind == "thread_copilot"` in `.aiStreamDelta`, `.aiStreamCompleted`, and `.aiStreamError` to `ThreadCopilotAiStreamHub.shared`.

### 4. Thread Copilot Models, L10n & Live Streaming UI
1. `apple/Sources/PlumeReaderKit/ThreadCopilotModels.swift`:
   - Add optional properties to `ThreadCopilotTurn`: `public let reasoningTrace: String?`, `public let reasoningDurationMs: Int?`, `public let wasCanceled: Bool?` with default `nil` parameters in `init` so all existing callers and persisted JSON remain 100% compatible.
2. `apple/Sources/PlumeReaderKit/ThreadCopilotL10n.swift`:
   - Add symmetric EN and `zh-Hans` keys for: streaming header status (`Streaming answer…`), live reasoning title (`Thinking…`), completed reasoning title (`Thinking Process` / `Thought for %.1fs`), expand/collapse help, `Stop`, `Stopped early`, empty-cancel hint.
3. `apple/Sources/PlumeReaderUI/Views/ThreadCopilotSheetView+LiveStreaming.swift` (new) + surgical update to `ThreadCopilotSheetView.swift`:
   - Add `@State` properties in `ThreadCopilotSheetView.swift` for `activeStreamId`, `streamingText`, `streamingReasoning`, `streamingStartedAt`, `reasoningEndedAt`, `isLiveReasoningExpanded`, `expandedReasoningTurnIds: Set<String>`.
   - Implement `startStreamingQuestion(_:quickAction:)` in `+LiveStreaming.swift` using `store.client.aiThreadCopilotStream(...)` when `isAiEnabled` (and in `--demo` mode either streaming via daemon or local realistic timed reasoning + token chunk streamer so `--demo` never fails even if daemon is offline/mocked — prefer calling daemon stream when `store.isConnected` or falling back seamlessly to timed demo streaming).
   - Auto-expand reasoning preview while reasoning tokens stream in; when the first answer token arrives, record `reasoningDurationMs` and smoothly collapse the reasoning trace (unless the user manually toggled it).
   - Render live streaming card (reasoning accordion + live answer text + live parsed `[#N]` citations) and completed turn reasoning accordion above the answer body when `turn.reasoningTrace` is non-empty.
   - Replace send button with a crisp **Stop** button (`stop.fill`) while streaming, invoking `store.client.aiCancelStream(streamId:)` and cleanly unregistering from `ThreadCopilotAiStreamHub.shared` on Stop, Complete, Error, Thread switch, and `onDisappear`.

## Verification Checklist (Static Only — Zero-Compile Mode)
- [ ] All modified/created files are ≤ 800 lines (`wc -l`).
- [ ] Zero `unsafe` code in Rust; zero third-party Swift dependencies; zero real API keys.
- [ ] All new keys in `ThreadCopilotL10n.swift` exist in both `en` and `zh-Hans`.
- [ ] `DaemonEvent` enum cases and existing `aiStreamCompleted` 5-tuple signature are untouched.
- [ ] `onDisappear` and `clearConversation` cancel active stream and unregister from `ThreadCopilotAiStreamHub`.
