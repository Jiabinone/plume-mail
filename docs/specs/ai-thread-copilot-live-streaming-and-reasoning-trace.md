# Spec: Thread Copilot Live Responses API Streaming & Collapsible Reasoning Trace

## 1. Problem & Opportunity
`ThreadCopilotSheetView` currently submits multi-turn thread questions via the blocking `ai.draft_reply` RPC and shows a static "Thinking…" spinner for 3–8 seconds until the full completion returns. Meanwhile, Plume Mail's Responses API SSE parser (`crates/plume-ai/src/streaming.rs`) counts `response.reasoning_summary_text.delta` / `response.reasoning_text.delta` chunks for telemetry but discards the actual reasoning text, and users cannot watch live token generation, inspect the model's reasoning steps, or cancel a slow multi-turn turn mid-flight.

## 2. Goals & Non-Goals
### Goals
1. **Dual-Channel Rust Streaming (`plume-ai`)**: Introduce `crates/plume-ai/src/copilot_stream.rs` exposing `AiStreamChunk { Text(String), Reasoning(String) }` and `AiClient::stream_thread_copilot(...)` routed through `AiScenario::Analysis`. Support OpenAI Responses API (`/responses`), Chat Completions (`/chat/completions`), Auto fallback, and local CLI fallback:
   - Responses API SSE emits `AiStreamChunk::Reasoning(delta)` on `response.reasoning_summary_text.delta` / `response.reasoning_text.delta` and `AiStreamChunk::Text(delta)` on `response.output_text.delta` (with non-SSE JSON & `response.completed` fallbacks).
   - Chat Completions SSE emits `AiStreamChunk::Reasoning(delta)` on `choices[0].delta.reasoning_content` / `delta.reasoning` and `AiStreamChunk::Text(delta)` on `choices[0].delta.content`.
   - Record full provider telemetry (`latency_ms`, `reasoning_chunks`, `usage`) via `record_provider_telemetry`.
2. **Dedicated Daemon RPC (`ai.thread_copilot_stream`)**: Add `AiThreadCopilotStreamParams` / `AiThreadCopilotStreamResult` in `plume-protocol` and implement `crates/plume-daemon/src/rpc/ai_copilot_stream.rs`:
   - Accepts `message_id: MessageId`, `system_prompt: String`, `user_prompt: String`, `output_language: Option<String>`, `stream_id: Option<String>`.
   - Registers cancellation handle in `state.active_ai_streams` so existing `ai.cancel_stream` aborts the active task cleanly.
   - Broadcasts backward-compatible `DaemonEvent::AiStreamDelta` events using `kind: "thread_copilot_reasoning"` for reasoning deltas and `kind: "thread_copilot"` for answer deltas, ending with `DaemonEvent::AiStreamCompleted { kind: "thread_copilot", result: AiDraftReplyResult { subject: String::new(), body: final_answer } }` or `DaemonEvent::AiStreamError`.
   - In `--demo` / AI-disabled fallback mode, streams realistic localized reasoning steps (analyzing `[#1]..[#N]`, extracting commitments/timeline) followed by chunked bilingual answer tokens so `--demo` demonstrates the full UX offline.
3. **Zero-Breaking-Change Swift Stream Routing**:
   - Decode `meta.kind == "thread_copilot"` alongside `"draft_reply"` / `"polish_text"` in `apple/Sources/PlumeModels/Models.swift` (no new `DaemonEvent` enum case required, keeping 100% source compatibility with existing switches).
   - Add `PlumeAPIClient.aiThreadCopilotStream(...)` in `PlumeClient+AI.swift`.
   - Add `@MainActor` `ThreadCopilotAiStreamHub` in `PlumeAppCore/State/ThreadCopilotAiStreamHub.swift` and wire `AppStore+Events.swift` for `thread_copilot_reasoning` and `thread_copilot`.
4. **Silky Live Streaming & Collapsible Thinking Process UI**:
   - Extend `ThreadCopilotTurn` with optional backward-compatible `reasoningTrace: String?`, `reasoningDurationMs: Int?`, and `wasCanceled: Bool?` (all default `nil` in `Codable` decoding).
   - Upgrade `ThreadCopilotSheetView` via `ThreadCopilotSheetView+LiveStreaming.swift` to render:
     - Live streaming assistant card with an inline **Collapsible Thinking Process Accordion** (expanded or subtle live preview while reasoning tokens arrive, auto-collapsing smoothly once answer tokens begin, and toggleable on completed turns with elapsed thinking duration badge e.g. `Thought for 1.8s` / `思考耗时 1.8s`).
     - Live token-by-token answer rendering with incremental `[#N]` citation pills and blinking/subtle Atelier streaming indicator.
     - **Stop Generating** button in the composer bar invoking `ai.cancel_stream` and preserving any partial streamed answer cleanly (`wasCanceled: true`).

### Non-Goals
- Do not modify `crates/plume-ai/src/streaming.rs` or `crates/plume-daemon/src/rpc/ai_stream.rs` (keep existing summarize/draft/polish streams untouched).
- Do not add third-party Swift packages or `unsafe` Rust code (`#![forbid(unsafe_code)]`).
- Do not write unit tests or run compilation/test commands during this zero-compile fast-dev round.

## 3. Architecture & Data Contracts
- **Rust `AiStreamChunk`**:
  ```rust
  #[derive(Debug, Clone, PartialEq, Eq)]
  pub enum AiStreamChunk {
      Text(String),
      Reasoning(String),
  }
  ```
- **Protocol `AiThreadCopilotStreamParams`**:
  - `message_id: MessageId`
  - `system_prompt: String` (clamped/validated non-empty, max 24,000 chars)
  - `user_prompt: String` (validated non-empty, max 36,000 chars)
  - `output_language: Option<String>`
  - `stream_id: Option<String>`
- **Protocol `AiThreadCopilotStreamResult`**:
  - `stream_id: String`
- **DaemonEvent Wire Kinds**:
  - `ai_stream_delta` with `kind: "thread_copilot_reasoning"` -> `ThreadCopilotAiStreamHub.shared.handleReasoningDelta(streamId:delta:)`
  - `ai_stream_delta` with `kind: "thread_copilot"` -> `ThreadCopilotAiStreamHub.shared.handleTextDelta(streamId:delta:)`
  - `ai_stream_completed` with `kind: "thread_copilot"` -> `ThreadCopilotAiStreamHub.shared.handleCompleted(streamId:finalBody:)`
  - `ai_stream_error` with `kind: "thread_copilot"` -> `ThreadCopilotAiStreamHub.shared.handleError(streamId:error:canceled:)`

## 4. Visual & Interaction Design
- Follow Plume Atelier tokens (`PlumePalette`, `PlumeTypography`, `PlumeMetrics`, `PlumeMotion.adaptive`).
- Collapsible Thinking Process card sits at the top of the streaming and completed assistant turn card: subtle `surfaceSubtle` fill, `borderSubtle` hairline, `brain.head.profile` / `sparkles` micro-icon, live status label (`Thinking…` / `正在推理…`) or final label (`Thinking Process · 1.6s` / `推理过程 · 1.6s`), and smooth disclosure chevron with scrollable capped max-height (160pt) monospace/caption trace body.
- When the user clicks Stop (`stop.fill`), immediately cancel stream via `store.client.aiCancelStream(streamId:)`, finalize partial streamed text (if non-empty) with a subtle `Stopped early` / `已提前停止` pill, and re-enable the composer input.
- Ensure complete EN and `zh-Hans` L10n parity in `ThreadCopilotL10n.swift`.

## 5. Line-Count & Hygiene Guardrails
- Keep every modified and new file strictly ≤ 800 lines.
- Keep `ThreadCopilotSheetView.swift` ≤ 740 lines by placing all streaming orchestration, hub registration, live streaming bubble, and collapsible reasoning accordion inside `ThreadCopilotSheetView+LiveStreaming.swift`.
