# Ticket: Ask My Inbox Live Responses API Streaming & Collapsible Reasoning Trace (`ai-ask-inbox-live-streaming-and-reasoning-trace-01`)

## Spec Reference
- [docs/specs/ai-ask-inbox-live-streaming-and-reasoning-trace.md](../../specs/ai-ask-inbox-live-streaming-and-reasoning-trace.md)

## Owned Paths (Strict)
- `crates/plume-ai/src/lib.rs`
- `crates/plume-ai/src/streaming.rs`
- `crates/plume-ai/src/streaming_reasoning.rs` (NEW)
- `crates/plume-ai/src/briefing_stream.rs` (NEW)
- `crates/plume-protocol/src/params.rs`
- `crates/plume-protocol/src/lib.rs`
- `crates/plume-daemon/src/rpc/mod.rs`
- `crates/plume-daemon/src/rpc/ai_ask_stream.rs` (NEW)
- `apple/Sources/PlumeModels/Models.swift`
- `apple/Sources/PlumeClient/PlumeClient+AskInboxStream.swift` (NEW)
- `apple/Sources/PlumeProductivityKit/AskInboxConversationModels.swift`
- `apple/Sources/PlumeAppCore/State/AskInboxStreamHub.swift` (NEW)
- `apple/Sources/PlumeAppCore/State/AppStore+Events.swift`
- `apple/Sources/PlumeAppCore/State/AskInboxConversationController.swift`
- `apple/Sources/PlumeProductivityUI/Views/AskInboxReasoningDisclosureView.swift` (NEW)
- `apple/Sources/PlumeProductivityUI/Views/AskInboxChatThreadView.swift`
- `apple/Sources/PlumeApp/Views/InboxBriefingSheet+AskInbox.swift`

## Implementation Checklist
1. **Rust Reasoning-Aware Streaming (`crates/plume-ai/src/streaming_reasoning.rs`)**:
   - Implement `StreamedReasoningOutput` and `AiClient::complete_with_reasoning_stream` supporting Responses API (`response.reasoning_summary_text.delta`, `response.reasoning_text.delta`, `response.output_text.delta`, `response.completed`) and Chat Completions (`delta.reasoning_content`, `delta.reasoning`, `delta.content`), plus `OpenAiProtocol::Auto` fallback and CLI fallback.
   - Keep `crates/plume-ai/src/streaming.rs` minimal (`pub(crate)` visibility tweaks only) and maintain `#![forbid(unsafe_code)]`.
2. **Rust Streaming Ask-Inbox Synthesis (`crates/plume-ai/src/briefing_stream.rs`)**:
   - Implement `AiClient::ask_inbox_conversational_stream` emitting live answer deltas (holding back the trailing `<<<PLUME_META>>>` block so raw JSON never flickers) and live reasoning deltas, then parsing final `AiAskInboxResult` (sanitized via `sanitize_ask_citations`), `suggested_follow_ups`, and `reasoning_summary`.
   - Export modules from `crates/plume-ai/src/lib.rs`.
3. **Protocol & Daemon RPC (`crates/plume-protocol`, `crates/plume-daemon`)**:
   - Add `AiAskInboxStreamParams` and `AiAskInboxStreamResult` in `crates/plume-protocol/src/params.rs` and re-export in `crates/plume-protocol/src/lib.rs`.
   - Create `crates/plume-daemon/src/rpc/ai_ask_stream.rs` and register `"ai.ask_inbox_stream"` in `crates/plume-daemon/src/rpc/mod.rs`.
   - Reuse `ai_briefing_rag` retrieval + `state.active_ai_streams` cancel registry; emit `AiStreamDelta` (`kind: "ask_inbox_reasoning"` and `"ask_inbox"`), `AiStreamCompleted` (`kind: "ask_inbox"`), and `AiStreamError` (`kind: "ask_inbox"`).
   - Provide realistic bilingual (`zh-Hans` / `en`) chunked reasoning + answer + citations streaming in `--demo` mode when AI is not configured.
4. **Swift Models, Client & Stream Hub**:
   - Add `.aiAskStreamCompleted(streamId:messageId:result:suggestedFollowUps:reasoningSummary:)` in `apple/Sources/PlumeModels/Models.swift` (decode when `type == "ai_stream_completed"` and `kind == "ask_inbox"`).
   - Create `apple/Sources/PlumeClient/PlumeClient+AskInboxStream.swift` (`AiAskInboxStreamResult` + `aiAskInboxStream`).
   - Extend `AskInboxChatTurn` in `AskInboxConversationModels.swift` with `reasoningSummary`, `isStreaming`, `isThinking`, `streamId` (all with defaults).
   - Create `AskInboxStreamHub.swift` and forward `ask_inbox` / `ask_inbox_reasoning` events in `AppStore+Events.swift`.
5. **Controller & UI**:
   - Upgrade `AskInboxConversationController.swift` to run `aiAskInboxStream`, stream reasoning + answer into the active turn, support `stopActiveStream(store:)`, and fall back to `aiAskInboxConversational` if streaming RPC is unavailable.
   - Build `AskInboxReasoningDisclosureView.swift` (collapsible thinking trace with pulsing live indicator, auto-collapse on completion, copy button, symmetric EN/ZH-Hans copy).
   - Update `AskInboxChatThreadView.swift` and `InboxBriefingSheet+AskInbox.swift` to display live reasoning trace, streaming answer text, and Stop button.

## Fast Zero-Compile Dev Mode Constraints
- **Do NOT write unit tests** in this round.
- **Do NOT run** `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this non-QA round; focus on clean, compilable production code with every single file strictly ≤ 800 lines, explicit imports (no `@_exported import`), symmetric EN/ZH-Hans strings, and realistic `--demo` behavior.
- Never write real API keys anywhere in code, docs, or fixtures.
