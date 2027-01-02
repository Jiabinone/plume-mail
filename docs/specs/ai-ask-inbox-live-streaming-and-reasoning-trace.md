# Ask My Inbox Live Responses API Streaming & Collapsible Reasoning Trace

## Problem Statement
`Ask My Inbox` (`ai.ask_inbox`) is Plume Mail's flagship cross-mailbox bilingual RAG workspace, yet it currently runs as a blocking synchronous JSON-RPC call. Users stare at a spinner for 5–15 seconds while the model searches and synthesizes across multilingual emails, cannot cancel an in-flight question, and cannot inspect the Responses API thinking/reasoning trace (`response.reasoning_summary_text.delta` / `reasoning_content`) even though `crates/plume-ai/src/streaming.rs` already receives those SSE events (currently discarding their text and only incrementing `reasoning_chunks`).

## Goals
1. **Capture & stream reasoning trace in Rust (`plume-ai`)**: Add a `#![forbid(unsafe_code)]` reasoning-aware streaming client path (`crates/plume-ai/src/streaming_reasoning.rs`) supporting both OpenAI Responses API (`response.reasoning_summary_text.delta`, `response.reasoning_text.delta`, `response.output_text.delta`) and Chat Completions (`delta.reasoning_content`, `delta.reasoning`, `delta.content`), plus CLI fallback.
2. **Streamed RAG answer synthesis (`ai.ask_inbox_stream`)**: Add a new `crates/plume-ai/src/briefing_stream.rs` streaming prompt & incremental parser and a new daemon RPC `ai.ask_inbox_stream` (`crates/plume-daemon/src/rpc/ai_ask_stream.rs`) that reuses `ai_briefing_rag` (pinned citation recall + cross-language expansion) and `active_ai_streams` so `ai.cancel_stream` cancels live Ask My Inbox turns immediately.
3. **Real-time SwiftUI streaming & collapsible thinking card**: Route `kind == "ask_inbox"` and `kind == "ask_inbox_reasoning"` deltas plus structured completion (`DaemonEvent.aiAskStreamCompleted`) through `AskInboxStreamHub` -> `AskInboxConversationController` -> `AskInboxChatThreadView`, rendering a sleek collapsible **Thinking / Reasoning Trace** disclosure card (`AskInboxReasoningDisclosureView`) that pulses while thinking, auto-collapses once the final answer completes, and exposes a live **Stop** button.
4. **Seamless `--demo` & backward compatibility**: Provide realistic bilingual (`zh-Hans` / `en`) chunked reasoning + answer streaming in `--demo` mode when live AI is disabled, and gracefully fall back to synchronous `aiAskInboxConversational` if an older daemon does not recognize `ai.ask_inbox_stream`.

## Architecture & Design

### 1. Rust AI Engine (`crates/plume-ai`)
- **`crates/plume-ai/src/streaming_reasoning.rs` (NEW)**:
  - Define `pub struct StreamedReasoningOutput { pub text: String, pub reasoning: String }`.
  - Implement `AiClient::complete_with_reasoning_stream(&self, system: &str, user: &str, on_text: &mut (dyn FnMut(String) + Send), on_reasoning: &mut (dyn FnMut(String) + Send)) -> Result<StreamedReasoningOutput>`.
  - For Responses API (`/responses`): parse `response.reasoning_summary_text.delta` and `response.reasoning_text.delta` (invoking `on_reasoning` and appending to `reasoning`), and `response.output_text.delta` (invoking `on_text` and appending to `text`). Handle `response.completed` usage telemetry and protocol `Auto` fallback cleanly (reusing existing `providers.rs` helpers).
  - For Chat Completions (`/chat/completions`): extract `choices[0].delta.reasoning_content` or `delta.reasoning` for `on_reasoning`, and `delta.content` for `on_text`.
  - For CLI backend: fall back to `complete_text` and emit the completed text via `on_text`.
- **`crates/plume-ai/src/briefing_stream.rs` (NEW)**:
  - Implement `AiClient::ask_inbox_conversational_stream(...)` using a streaming-friendly structured marker format so human-readable answer prose streams directly from token 1 without JSON wrapper noise:
    - Model outputs the bilingual answer directly in plain prose/bullets citing `[msg_id]` inline, followed at the very end by an optional delimiter block:
      ```text
      <<<PLUME_META>>>
      {"citations":[{"message_id":"...","excerpt":"..."}],"suggested_follow_ups":["...","..."]}
      ```
    - A small incremental guard strips/holds back the `<<<PLUME_META>>>` tail during live `on_answer_delta` emission so raw JSON never flickers in the chat bubble.
    - On completion, parse `<<<PLUME_META>>>` JSON (with resilient fallback to inline `[id]` extraction + `sanitize_ask_citations` against the retrieved `RagEmailCandidate` slice) and return `(AiAskInboxResult, Vec<String>, String)` (`result`, `suggested_follow_ups`, `reasoning_summary`).
- **`crates/plume-ai/src/lib.rs` & `crates/plume-ai/src/streaming.rs`**:
  - Register `mod streaming_reasoning;` and `mod briefing_stream;`. Keep `streaming.rs` minimal (`pub(crate)` visibility on shared helpers if needed, strictly ≤ 760 lines).

### 2. Protocol & Daemon RPC (`crates/plume-protocol`, `crates/plume-daemon`)
- **`crates/plume-protocol/src/params.rs` & `crates/plume-protocol/src/lib.rs`**:
  - Add `AiAskInboxStreamParams` (same fields as `AiAskInboxParams` plus `#[serde(default)] pub stream_id: Option<String>`).
  - Add `AiAskInboxStreamResult { pub stream_id: String, pub retrieved_count: usize }`.
- **`crates/plume-daemon/src/rpc/ai_ask_stream.rs` (NEW)** & **`crates/plume-daemon/src/rpc/mod.rs`**:
  - Route `"ai.ask_inbox_stream"` to `ai_ask_stream::handle_ai_ask_inbox_stream`.
  - Reuse `ai_briefing_rag::{collect_pinned_cited_ids, expand_cross_language_rag_query, is_follow_up_like_question, merge_pinned_rag_candidates}` and `state.store.retrieve_inbox_rag_context_filtered(...)` identically to `ai.ask_inbox`.
  - Register the spawned task in `state.active_ai_streams` keyed by `stream_id` with `AtomicBool` cancel flag so existing `ai.cancel_stream` cancels cleanly.
  - Emit events on `state.events_tx`:
    - `DaemonEvent::AiStreamDelta { stream_id, message_id: MessageId("ask_inbox:stream"), kind: "ask_inbox_reasoning", delta }`
    - `DaemonEvent::AiStreamDelta { stream_id, message_id: MessageId("ask_inbox:stream"), kind: "ask_inbox", delta }`
    - `DaemonEvent::AiStreamCompleted { stream_id, message_id: MessageId("ask_inbox:stream"), kind: "ask_inbox", result: serde_json::json!({ "answer": ..., "citations": ..., "retrieved_count": ..., "suggested_follow_ups": ..., "reasoning_summary": ... }) }`
    - `DaemonEvent::AiStreamError { stream_id, message_id: MessageId("ask_inbox:stream"), kind: "ask_inbox", error, canceled }`
  - In `--demo` mode (when AI is not configured), emit realistic bilingual (`zh-Hans` / `en`) chunked reasoning steps (e.g., inspecting retrieved bilingual subjects, cross-checking dates/amounts/senders) followed by chunked answer text and final structured citations + suggested follow-ups!

### 3. Swift Models, Client, State & UI
- **`apple/Sources/PlumeModels/Models.swift`**:
  - Add `case aiAskStreamCompleted(streamId: String, messageId: String, result: AiAskInboxResult?, suggestedFollowUps: [String], reasoningSummary: String?)` to `DaemonEvent` and decode when `type == "ai_stream_completed"` and `kind == "ask_inbox"`.
- **`apple/Sources/PlumeClient/PlumeClient+AskInboxStream.swift` (NEW)**:
  - Add `public struct AiAskInboxStreamResult: Decodable, Sendable { public let streamId: String; public let retrievedCount: Int }` and `aiAskInboxStream(...)` calling `"ai.ask_inbox_stream"`.
- **`apple/Sources/PlumeProductivityKit/AskInboxConversationModels.swift`**:
  - Extend `AskInboxChatTurn` with default-valued properties: `reasoningSummary: String = ""`, `isStreaming: Bool = false`, `isThinking: Bool = false`, `streamId: String? = nil`.
- **`apple/Sources/PlumeAppCore/State/AskInboxStreamHub.swift` (NEW)** & **`AppStore+Events.swift`**:
  - `@MainActor` singleton router bridging `aiStreamDelta` (`kind == "ask_inbox"` / `"ask_inbox_reasoning"`), `aiAskStreamCompleted`, and `aiStreamError` (`kind == "ask_inbox"`) to the active `AskInboxConversationController` callback.
- **`apple/Sources/PlumeAppCore/State/AskInboxConversationController.swift`**:
  - Upgrade `submitQuestion` to generate a `streamId`, start `aiAskInboxStream`, stream reasoning tokens (`isThinking = true`) and answer tokens (`isStreaming = true, isThinking = false`), finalize citations/follow-ups/reasoning on completion, and expose `stopActiveStream(store:)` calling `store.client.aiCancelStream(streamId:)`.
  - If `aiAskInboxStream` fails with method-not-found / unsupported RPC, transparently fall back to `aiAskInboxConversational`.
- **`apple/Sources/PlumeProductivityUI/Views/AskInboxReasoningDisclosureView.swift` (NEW)**:
  - Atelier collapsible disclosure card showing live thinking pulse + char count while `isThinking`, auto-collapsing when `isStreaming` finishes, smooth expand/collapse chevron, monospaced/clean prose body with `.textSelection(.enabled)`, and 1-click Copy Reasoning button. Symmetric EN/ZH-Hans copy.
- **`apple/Sources/PlumeProductivityUI/Views/AskInboxChatThreadView.swift`** & **`InboxBriefingSheet+AskInbox.swift`**:
  - Render `AskInboxReasoningDisclosureView` above the assistant answer whenever `!turn.reasoningSummary.isEmpty || turn.isThinking`.
  - Render live streaming answer text progressively inside the assistant bubble (instead of hiding it behind a static spinner) with a subtle live indicator pill and a Stop button wired to `controller.stopActiveStream(store:)`.

## Non-Goals
- Do not modify `crates/plume-daemon/src/rpc/ai_briefing.rs` (keep synchronous `ai.ask_inbox` intact for CLI/MCP and legacy callers).
- Do not add third-party Swift dependencies or `unsafe` Rust code.
- Do not touch any files outside `owned_paths`.

## Acceptance Criteria
1. Asking a question in **Ask My Inbox** streams live tokens via `ai.ask_inbox_stream` over Responses API (and Chat Completions), displaying progressive reasoning trace in `AskInboxReasoningDisclosureView` and live answer text without waiting for full completion.
2. Clicking **Stop** invokes `ai.cancel_stream`, aborts the backend stream immediately, preserves any partial streamed text cleanly (or marks canceled cleanly without error spam), and unlocks the input bar.
3. On completion, the reasoning card auto-collapses (remaining expandable), bilingual citations remain translatable/clickable, and suggested follow-up chips render cleanly.
4. `--demo` mode streams realistic bilingual (`zh-Hans` / `en`) reasoning + answer + citations smoothly with zero network dependency.
5. Every modified and newly created file stays strictly ≤ 800 lines, `#![forbid(unsafe_code)]` is upheld, and EN/ZH-Hans copy is 100% symmetric.
