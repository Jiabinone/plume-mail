# Ticket: quick-reply-streaming-and-batch-compare-hardening-01

## Goal
Resolve cleanup items `[18]`, `[20]`, and `[21]` by:
1. Streaming Quick-Reply cross-language AI drafts token-by-token via `ai.draft_reply_stream` (Responses API SSE) with a mid-stream **Stop** button and smooth `--demo` streaming simulation.
2. Passing optional `ui_locale` to `ai.batch_analyze` so `--demo` Auto mode matches the user's EN/ZH interface language.
3. Adding an expandable on-demand full-body comparison drawer to each row in `MultiSelectAiBatchCardView` so users can compare original email text against AI translated summaries inline without losing multi-selection.

## Spec Reference
- `docs/specs/quick-reply-streaming-and-batch-compare-hardening.md`

## Owned Paths (Strictly Stay Within These Paths)
- `apple/Sources/PlumeAppCore/State/QuickReplyAiStreamHub.swift` *(new)*
- `apple/Sources/PlumeAppCore/State/AppStore+Events.swift`
- `apple/Sources/PlumeComposeKit/QuickReplyCrossLangModels.swift`
- `apple/Sources/PlumeComposeKit/QuickReplyCrossLangL10n.swift`
- `apple/Sources/PlumeComposeUI/Views/QuickReplyAiAssistantBarView.swift`
- `apple/Sources/PlumeApp/Views/QuickReplyBarView+AiCrossLang.swift`
- `crates/plume-protocol/src/batch_ai.rs`
- `crates/plume-daemon/src/rpc/ai_batch.rs`
- `apple/Sources/PlumeClient/PlumeClient+AiBatch.swift`
- `apple/Sources/PlumeTriageKit/MultiSelectAiBatchL10n.swift`
- `apple/Sources/PlumeTriageUI/Views/MultiSelectAiBatchCardView+ComparisonDrawer.swift` *(new)*
- `apple/Sources/PlumeTriageUI/Views/MultiSelectAiBatchCardView.swift`

## Implementation Checklist

### 1. Quick-Reply Live AI Streaming Preview (`[18]`)
1. Create `apple/Sources/PlumeAppCore/State/QuickReplyAiStreamHub.swift`:
   - Implement `@MainActor package final class QuickReplyAiStreamHub` (`package static let shared = QuickReplyAiStreamHub()`) with `register`, `unregister`, `handleDelta`, `handleCompleted`, and `handleError` keyed by `streamId`.
2. Update `apple/Sources/PlumeAppCore/State/AppStore+Events.swift`:
   - In `.aiStreamDelta`, `.aiStreamCompleted`, and `.aiStreamError` under `kind == "draft_reply"`, dispatch to `QuickReplyAiStreamHub.shared` first and `break` if handled, preserving 100% of existing full-Compose streaming behavior.
3. Update `apple/Sources/PlumeComposeKit/QuickReplyCrossLangModels.swift` & `QuickReplyCrossLangL10n.swift`:
   - Add `public var isStreaming: Bool = false` and `public var activeStreamId: String? = nil` to `QuickReplyCrossLangState` (defaulted in `init` and cleared in `reset(forDetectedSenderLanguage:)`).
   - Add symmetric EN / ZH-Hans keys for streaming status (`quick_reply.ai.cta.streaming`) and Stop button (`quick_reply.ai.cta.stop`).
4. Update `apple/Sources/PlumeComposeUI/Views/QuickReplyAiAssistantBarView.swift`:
   - Add `package let onCancelGeneration: (() -> Void)? = nil` to `init` (default `nil`).
   - Show the streaming status text on `primaryDraftButton` when `state.isStreaming`, and render a compact **Stop** pill (`stop.fill`) while `state.isGenerating` wired to `onCancelGeneration?()`.
5. Update `apple/Sources/PlumeApp/Views/QuickReplyBarView+AiCrossLang.swift`:
   - Wire `onCancelGeneration: { cancelQuickReplyAiGeneration() }` into `QuickReplyAiAssistantBarView`.
   - Implement `cancelQuickReplyAiGeneration()` to cancel `crossLangTask`, unregister from `QuickReplyAiStreamHub.shared`, invoke `try? await store.client.aiCancelStream(streamId:)` when `activeStreamId != nil`, and reset `isGenerating`/`isStreaming`/`activeStreamId`.
   - Ensure `syncCrossLangForCurrentMessage`, `resetCrossLangAfterSend`, and `restoreOriginalQuickReplyNote` also unregister/cancel any active stream cleanly.
   - Update `runQuickReplyAiDraft`:
     - Live AI non-`translateOnly`: stream via `store.client.aiDraftReplyStream(messageId:instruction:outputLanguage:streamId:)` with `QuickReplyAiStreamHub.shared`, progressively updating `draftBinding.wrappedValue` as deltas arrive, then sanitizing, running `verifyFactualIntegrity`, updating `lastResult`, and invoking `performBackTranslation` on completion.
     - `--demo` non-AI mode: stream `demoResult.generatedBody` progressively in ~8–10 chunks (~35ms intervals, cancellable) with `isStreaming = true` before finalizing `lastResult`.

### 2. Multi-Select AI Batch `ui_locale` Alignment & Expandable Full-Body Comparison Drawer (`[20]`, `[21]`)
1. Update `crates/plume-protocol/src/batch_ai.rs`:
   - Add `#[serde(default)] pub ui_locale: Option<String>` to `AiBatchAnalyzeParams`.
2. Update `crates/plume-daemon/src/rpc/ai_batch.rs`:
   - Cascade `output_lang.as_deref().or(p.output_language.as_deref()).or(p.ui_locale.as_deref())` into `build_demo_batch_result` (keeping `ai_batch.rs` <= 765 lines).
3. Update `apple/Sources/PlumeClient/PlumeClient+AiBatch.swift`:
   - Add `uiLocale: String? = nil` parameter to `aiBatchAnalyze(...)` and encode trimmed non-empty `ui_locale` in the RPC payload.
4. Update `apple/Sources/PlumeTriageKit/MultiSelectAiBatchL10n.swift`:
   - Add symmetric EN / ZH-Hans keys for expanding/collapsing comparison rows, original body header, AI summary header, loading state, empty body fallback, Copy Original, and Open Email.
5. Create `apple/Sources/PlumeTriageUI/Views/MultiSelectAiBatchCardView+ComparisonDrawer.swift` and update `MultiSelectAiBatchCardView.swift`:
   - Pass `uiLocale: localeCode` in `triggerAnalysis`.
   - Add `@State var expandedComparisonIds: Set<String> = []`, `@State var loadedBodyByMessageId: [String: String] = [:]`, `@State var loadingBodyIds: Set<String> = []` (reset on `selectionFingerprint` change), and make needed helper accessors internal for the extension file.
   - Add an inline expand/collapse chevron button on each `comparisonRowView` that toggles `expandedComparisonIds`, lazily loads local full body via `store.client.readMessage(id: row.messageId, allowRemote: false)` (fallback to summary snippet), and renders the inline Original vs. AI Translated Summary comparison drawer from `+ComparisonDrawer.swift` with Copy Original and Open Email buttons.

## Fast Zero-Compile Verification Rules (MANDATORY)
- **DO NOT write unit tests** (`#[test]` / `XCTest` / Swift Testing) and **DO NOT run** `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` on this non-verification turn.
- Before committing, carefully self-review every modified/created file for:
  1. Valid Rust & Swift 6 syntax, imports, `Sendable`/`@MainActor`/`package`/`public` visibility, and `#![forbid(unsafe_code)]`.
  2. Strict file-size compliance: every touched/new `.rs` and `.swift` file MUST be `<= 800` lines.
  3. 100% EN / ZH-Hans localization key parity in `QuickReplyCrossLangL10n.swift` and `MultiSelectAiBatchL10n.swift`.
  4. Smooth, deterministic `--demo` experience in `--view unified_inbox` (both Quick Reply streaming + Stop and Multi-Select Batch `ui_locale` alignment + inline row body comparison drawer).
