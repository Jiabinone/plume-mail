# Ticket: ai-reader-summary-draft-live-reasoning-stream-01

## Objective
Upgrade Plume Mail's core Reader **AI Summarize (`ai.summarize_stream`)** and **AI Draft Reply (`ai.draft_reply_stream`)** pipelines to stream live Responses API reasoning traces end-to-end from Rust (`plume-ai` + `plume-daemon`) into SwiftUI (`PlumeAppCore` + `PlumeReaderKit` + `PlumeReaderUI` + `MessageDetailView+AI.swift`), paired with an inline one-click parallel bilingual summary translator inside the Reader AI Result Card.

## Fast-Dev Zero-Compile Mode Rules (STRICT)
- **DO NOT** write unit tests.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this non-verification round.
- Focus on producing clean, warning-free, strictly compiling production Rust & Swift 6 code, keeping every file ≤ 800 lines, symmetric EN/ZH localization keys, and complete `--demo` support.

## Owned Paths (Do NOT touch files outside this list)
- `crates/plume-ai/src/lib.rs`
- `crates/plume-ai/src/streaming_tasks_reasoning.rs` (new)
- `crates/plume-daemon/src/rpc/ai_stream.rs`
- `apple/Sources/PlumeAppCore/State/ReaderAiStreamReasoningHub.swift` (new)
- `apple/Sources/PlumeAppCore/State/AppStore+Events.swift`
- `apple/Sources/PlumeAppCore/State/AppStore+AIAndTranslation.swift`
- `apple/Sources/PlumeReaderKit/ReaderAiReasoningModels.swift` (new)
- `apple/Sources/PlumeReaderKit/ReaderAiReasoningL10n.swift` (new)
- `apple/Sources/PlumeReaderKit/ReaderAiSummaryBilingualEngine.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ReaderAiReasoningTraceView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ReaderAiSummaryBilingualBarView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+AI.swift`

## Implementation Checklist
1. **Read Reference Files First**:
   - Inspect `crates/plume-ai/src/streaming_reasoning.rs`, `crates/plume-ai/src/tasks.rs` (`summarize_stream`, `draft_reply_stream`, `describe_language`), `crates/plume-daemon/src/rpc/ai_stream.rs`, `crates/plume-daemon/src/rpc/ai_ask_stream.rs` (for the exact reasoning event emission pattern), `apple/Sources/PlumeAppCore/State/AskInboxStreamHub.swift`, and `apple/Sources/PlumeClient/PlumeClient+AI.swift` (`aiCompleteText` exact signature).
2. **Rust `plume-ai` (`crates/plume-ai/src/streaming_tasks_reasoning.rs` + `lib.rs`)**:
   - Add `#![forbid(unsafe_code)]`.
   - Declare `mod streaming_tasks_reasoning;` in `crates/plume-ai/src/lib.rs`.
   - Implement `AiClient::summarize_stream_with_reasoning` and `AiClient::draft_reply_stream_with_reasoning` delegating to `self.complete_with_reasoning_stream(...)`.
   - Note: check visibility of `describe_language` in `crates/plume-ai/src/tasks.rs` (`pub(crate) fn describe_language` — reuse it directly without editing `tasks.rs`).
3. **Rust `plume-daemon` (`crates/plume-daemon/src/rpc/ai_stream.rs`)**:
   - Update `handle_ai_summarize_stream` live path to call `summarize_stream_with_reasoning` and send `DaemonEvent::AiStreamDelta` with `kind: "summarize_reasoning"` for reasoning deltas (respecting `canceled` flag).
   - Update `handle_ai_draft_reply_stream` live path to call `draft_reply_stream_with_reasoning` and send `DaemonEvent::AiStreamDelta` with `kind: "draft_reply_reasoning"` for reasoning deltas.
   - Update both `--demo` branches in `ai_stream.rs` to stream concise, locale-aware (ZH/EN based on `is_cjk_output`) reasoning chunks (`summarize_reasoning` / `draft_reply_reasoning`) before streaming the answer text. Keep `ai_stream.rs` well under 760 lines.
4. **Swift `PlumeAppCore` (`ReaderAiStreamReasoningHub.swift`, `AppStore+Events.swift`, `AppStore+AIAndTranslation.swift`)**:
   - Create `package final class ReaderAiStreamReasoningHub` (`@Observable @MainActor`, `package static let shared = ReaderAiStreamReasoningHub()`):
     - Tracks per-`messageId` `summaryStreamId`, `summaryReasoning`, `isSummaryReasoningActive`, `summaryElapsedMs`, plus `draftStreamId`, `draftReasoning`, `isDraftReasoningActive`, `draftElapsedMs`.
     - Provides `beginSummaryStream(streamId:messageId:)`, `appendSummaryReasoning(streamId:messageId:delta:)`, `finishSummaryStream(streamId:messageId:)`, `cancelSummaryStream(streamId:)`, and parallel methods for draft reply.
   - Wire `"summarize_reasoning"` and `"draft_reply_reasoning"` in `AppStore+Events.swift` (and mark finished on `.aiStreamCompleted` / `.aiStreamError` for `"summarize"` and `"draft_reply"`).
   - Wire `beginSummaryStream` / `cancelSummaryStream` / `beginDraftStream` / `cancelDraftStream` in `AppStore+AIAndTranslation.swift`.
5. **Swift `PlumeReaderKit` (`ReaderAiReasoningModels.swift`, `ReaderAiReasoningL10n.swift`, `ReaderAiSummaryBilingualEngine.swift`)**:
   - Define `ReaderSummaryBilingualResult` (target language, translated `tldr`, translated `bulletPoints`, `usedLiveAi`, `glossaryHits`, `elapsedMs`) and `ReaderSummaryBilingualLanguage` (`en`, `zhHans`, `ja`, `de`, `fr`, `ko`, `es`).
   - Implement `ReaderAiSummaryBilingualEngine` with `translateSummary(summary:detail:targetLanguage:glossaryTerms:localeCode:store:) async -> ReaderSummaryBilingualResult` using `store.client.aiCompleteText(...)` with structured JSON parsing and clean deterministic `--demo` / offline fallback, plus `formatBilingualMarkdown(original:translated:targetLanguage:localeCode:) -> String`.
   - Implement full symmetric EN & ZH keys in `ReaderAiReasoningL10n.swift`.
6. **Swift `PlumeReaderUI` & `MessageDetailView+AI.swift`**:
   - Build `ReaderAiReasoningTraceView`: Atelier collapsible disclosure card (default collapsed after completion, optional auto-expand toggle while live thinking streams), animated thinking dot (respecting `accessibilityReduceMotion`), elapsed timer, character count badge, scrollable reasoning body, and 1-click Copy Trace button. Supports switching pill between Summary trace and Draft Reply trace when both exist for the message.
   - Build `ReaderAiSummaryBilingualBarView`: compact inline bar below `aiSummarySection` with language picker menu (`EN`, `中文`, `日本語`, `Deutsch`, `Français`, `한국어`, `Español`), 1-click "Translate Summary" / "Hide Bilingual" toggle, parallel bilingual `tldr` + `bulletPoints` card with source/target badges, glossary-preserved badge, and 1-click "Copy Bilingual" button.
   - Integrate both views into `MessageDetailView+AI.swift` with ≤ 20 added lines so `MessageDetailView+AI.swift` remains strictly ≤ 785 lines.
   - Remember Swift 6 `package` access modifiers for all cross-target APIs (`PlumeAppCore`, `PlumeReaderKit`, `PlumeReaderUI`).

## Definition of Done
- Live Responses API reasoning deltas (`summarize_reasoning` and `draft_reply_reasoning`) flow cleanly from `plume-ai` -> `plume-daemon` -> `AppStore+Events` -> `ReaderAiStreamReasoningHub` -> `ReaderAiReasoningTraceView`.
- `--demo` mode displays realistic streaming reasoning trace and deterministic bilingual summary translation in both EN and ZH UI locales.
- All files ≤ 800 lines, zero third-party Swift packages, `#![forbid(unsafe_code)]`, and zero touches outside `owned_paths`.
