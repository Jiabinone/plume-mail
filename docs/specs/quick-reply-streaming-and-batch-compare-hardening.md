# Spec: Quick-Reply Live AI Streaming Preview & Multi-Select Batch Locale/Comparison Hardening

## Background & Goals
Three high-leverage AI & cross-language UX items in `CLOSING_CLEANUP_QUEUE` directly elevate everyday responsiveness and bilingual clarity in Plume Mail's **Quick Reply Cross-Language AI Assistant** and **Multi-Select AI Batch Intelligence** workbench:

1. **Quick-Reply Token-by-Token Streaming Preview (`[18]`)**: `QuickReplyBarView+AiCrossLang.swift` currently invokes non-streaming `ai.draft_reply`, making users wait for the entire reply before seeing a single word. Wiring it into the existing `ai.draft_reply_stream` SSE channel (backed by Responses API `/responses` streaming) delivers immediate token-by-token drafting with mid-stream **Stop** support and matching smooth streaming in `--demo` mode.
2. **Multi-Select Batch `--demo` UI Locale Alignment (`[20]`)**: When `--demo` runs with output language set to `Auto` and no explicit AI output language in Settings, `ai.batch_analyze` currently guesses output language by majority source language of the selected emails rather than respecting the active UI locale (`zh-Hans` vs `en`). Adding an optional `ui_locale` parameter makes demo synthesis match the user's interface language cleanly.
3. **On-Demand Full-Body Comparison Drawer per Batch Row (`[21]`)**: In `MultiSelectAiBatchCardView`, comparison matrix rows currently only show a 2-line translated summary and clicking immediately navigates away to open the email. Adding an inline expandable comparison drawer per row lets users inspect the full original email body alongside the AI translated summary & extracted key value right inside the multi-select workbench without losing their selection.

## Functional Design

### 1. Live Token-by-Token Streaming in Quick Reply Cross-Language AI Assistant
- **`apple/Sources/PlumeAppCore/State/QuickReplyAiStreamHub.swift`** *(new file)*:
  - Define `@MainActor package final class QuickReplyAiStreamHub` (`package static let shared = QuickReplyAiStreamHub()`).
  - Stores active quick-reply stream listeners keyed by `streamId: String`:
    - `onDelta: @MainActor (String) -> Void`
    - `onCompleted: @MainActor (String?) -> Void`
    - `onError: @MainActor (String, Bool) -> Void`
  - Provides `register(streamId:onDelta:onCompleted:onError:)`, `unregister(streamId:)`, `handleDelta(streamId:delta:) -> Bool`, `handleCompleted(streamId:finalBody:) -> Bool`, and `handleError(streamId:error:canceled:) -> Bool` (automatically unregistering on completion or error).
- **`apple/Sources/PlumeAppCore/State/AppStore+Events.swift`**:
  - In `.aiStreamDelta`, `.aiStreamCompleted`, and `.aiStreamError` for `kind == "draft_reply"`, check `QuickReplyAiStreamHub.shared.handle...` FIRST before falling through to full-composer `activeDraftStreamId` handling (3 lines per event case, zero impact on full Compose streaming and zero new stored properties on `AppStore.swift`).
- **`apple/Sources/PlumeComposeKit/QuickReplyCrossLangModels.swift`** & **`QuickReplyCrossLangL10n.swift`**:
  - Add `public var isStreaming: Bool = false` and `public var activeStreamId: String? = nil` to `QuickReplyCrossLangState` (with default values in `init` and reset in `reset(forDetectedSenderLanguage:)`).
  - Add symmetric EN / ZH-Hans keys in `QuickReplyCrossLangL10n.swift` for streaming status (`quick_reply.ai.cta.streaming`), Stop button (`quick_reply.ai.cta.stop`), and canceled feedback if needed.
- **`apple/Sources/PlumeComposeUI/Views/QuickReplyAiAssistantBarView.swift`**:
  - Add optional `package let onCancelGeneration: (() -> Void)? = nil` parameter to `init` (backward compatible default).
  - When `state.isGenerating`, render a crisp compact **Stop** pill button (`stop.fill`) next to `primaryDraftButton` that triggers `onCancelGeneration?()`, and show the streaming label when `state.isStreaming` is true.
- **`apple/Sources/PlumeApp/Views/QuickReplyBarView+AiCrossLang.swift`**:
  - Add `cancelQuickReplyAiGeneration()`: cancels `crossLangTask`, unregisters & calls `store.client.aiCancelStream(streamId:)` if `activeStreamId != nil`, resets `isGenerating = false`, `isStreaming = false`, `activeStreamId = nil`, while preserving any partial text already streamed into the editor (or letting the user tap Undo Note to revert to `originalNoteSnapshot`).
  - Also ensure `syncCrossLangForCurrentMessage()`, `resetCrossLangAfterSend()`, and `restoreOriginalQuickReplyNote()` cancel/unregister any active stream cleanly.
  - Upgrade `runQuickReplyAiDraft`:
    - **Live AI non-`translateOnly` path**: generate `streamId = "qr-\(UUID().uuidString)"`, set `crossLangState.isStreaming = true` and `crossLangState.activeStreamId = streamId`, clear `draftBinding.wrappedValue = ""` (after saving `originalNoteSnapshot`), register callbacks on `QuickReplyAiStreamHub.shared`, and invoke `store.client.aiDraftReplyStream(messageId:instruction:outputLanguage:streamId:)`.
      - On each `onDelta`: append delta to an accumulated buffer and live-update `draftBinding.wrappedValue` (expanding the quick-reply composer if collapsed so the user immediately watches the reply stream).
      - On `onCompleted(finalBody)`: finalize cleaned body (preferring non-empty `finalBody`, falling back to accumulated stream text), run `QuickReplyCrossLangEngine.verifyFactualIntegrity`, populate `crossLangState.lastResult`, clear `isGenerating`/`isStreaming`/`activeStreamId`, and trigger `performBackTranslation` when `targetLang != nativeLang`.
      - On `onError(error, canceled)`: clear generating/streaming state and show localized error when `!canceled`.
    - **`--demo` path** (`!isCrossLangAiEnabled && isCrossLangDemoMode`): compute deterministic `demoResult` as before, then stream `demoResult.generatedBody` into `draftBinding.wrappedValue` in ~8–10 smooth chunks (~35ms each, checking `Task.isCancelled` and `activeRequestToken`) so `--demo` exercises live streaming and Stop identically to live Responses API streaming.
    - Keep `translateOnly == true` on `store.client.aiTranslateText` (single-shot translation of user's explicit note), still cancelable via `crossLangTask`.

### 2. Multi-Select AI Batch `ui_locale` Alignment & On-Demand Full-Body Comparison Drawer
- **`crates/plume-protocol/src/batch_ai.rs`**:
  - Add `#[serde(default)] pub ui_locale: Option<String>` to `AiBatchAnalyzeParams` (100% wire-compatible with older callers).
- **`crates/plume-daemon/src/rpc/ai_batch.rs`**:
  - In `handle_ai_batch_analyze`, when resolving `resolved_demo_lang` for the `--demo` offline fallback, cascade `output_lang.as_deref().or(p.output_language.as_deref()).or(p.ui_locale.as_deref())` (trimmed & non-empty) into `build_demo_batch_result`. Live AI behavior remains untouched.
- **`apple/Sources/PlumeClient/PlumeClient+AiBatch.swift`**:
  - Add `uiLocale: String? = nil` parameter to `aiBatchAnalyze(...)` (default `nil` preserves full source compatibility) and include `ui_locale` in the JSON-RPC params payload.
- **`apple/Sources/PlumeTriageKit/MultiSelectAiBatchL10n.swift`**:
  - Add symmetric EN / ZH-Hans localization keys for the row comparison drawer (`Expand Original`, `Collapse`, `Original Message`, `AI Translated Summary`, `Loading local body…`, `No plain-text body available`, `Open Email`, `Copy Original`).
- **`apple/Sources/PlumeTriageUI/Views/MultiSelectAiBatchCardView+ComparisonDrawer.swift`** *(new file)* & **`MultiSelectAiBatchCardView.swift`**:
  - Pass `uiLocale: localeCode` in `triggerAnalysis(...)`.
  - Add state in `MultiSelectAiBatchCardView.swift` (making needed helpers internal so `+ComparisonDrawer.swift` accesses them cleanly while keeping `MultiSelectAiBatchCardView.swift <= 750` lines):
    - `@State var expandedComparisonIds: Set<String> = []`
    - `@State var loadedBodyByMessageId: [String: String] = [:]`
    - `@State var loadingBodyIds: Set<String> = []`
    - Clear expansion state when `selectionFingerprint` changes.
  - Enhance each `comparisonRowView(_ row:)` in `MultiSelectAiBatchCardView.swift` with a dedicated chevron toggle button (to expand/collapse the inline comparison drawer) alongside the row open action:
    - Expanding a row checks `loadedBodyByMessageId[row.messageId]`; if absent, fetches local full body via `try? await store.client.readMessage(id: row.messageId, allowRemote: false)` (falling back to `messageById[row.messageId]?.snippet`) with zero remote network calls.
    - Renders `comparisonBodyDrawer(for: row)` from `MultiSelectAiBatchCardView+ComparisonDrawer.swift`: a crisp two-pane (or stacked when narrow) card showing **Original Body** (scrollable bounded preview up to ~160pt height, capped cleanly) side-by-side with **AI Translated Summary & Key Value**, plus compact **Copy Original** and **Open Email** buttons.

## Non-Goals & Redlines
- Strictly preserve Rust `#![forbid(unsafe_code)]` and zero third-party Swift dependencies.
- Do not modify `AppStore.swift` or `QuickReplyBarView.swift` (keep all hooks in `QuickReplyAiStreamHub.swift`, `AppStore+Events.swift`, and `QuickReplyBarView+AiCrossLang.swift`).
- Keep every modified and new `.rs` and `.swift` file strictly `<= 800` lines.
- Maintain 100% EN / ZH-Hans L10n key parity in `QuickReplyCrossLangL10n.swift` and `MultiSelectAiBatchL10n.swift`.
- Fast zero-compile development mode: do NOT write unit tests and do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
