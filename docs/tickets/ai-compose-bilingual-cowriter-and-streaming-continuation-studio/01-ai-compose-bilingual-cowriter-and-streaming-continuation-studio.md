# Ticket: ai-compose-bilingual-cowriter-and-streaming-continuation-studio-01

## Objective
Implement the **Compose AI Streaming Bilingual Co-Writer & Thread-Grounded Continuation Studio**, allowing writers to stream idiomatic next-paragraph continuations in any target language with Responses API reasoning trace, native back-translation gloss, glossary/fact badges, and signature-safe 1-click insertion & undo.

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeComposeKit/ComposeBilingualCowriterModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeBilingualCowriterL10n.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeBilingualCowriterEngine.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeBilingualCowriterButtonView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeBilingualCowriterCardsView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeBilingualCowriterStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift` (mount `ComposeBilingualCowriterButtonView` inside `secondaryActionButtons`)

## Implementation Plan

### 1. Domain Models, L10n & Engine (`PlumeComposeKit`)
- `ComposeBilingualCowriterModels.swift`:
  - `CowriterContinuationGoal`: `.continueThought`, `.nextStepBridge`, `.answerOpenQuestion`, `.culturalClosing` (with SF symbols & localized titles).
  - `CowriterOptionStyle`: `.direct`, `.actionBridge`, `.warmClosing`.
  - `CowriterContinuationOption`: `id`, `style`, `title`, `targetText`, `nativeBackGloss`, `rationale`, `preservedTerms: [String]`, `preservedNumbers: [String]`.
  - `CowriterStreamParseResult`: `options: [CowriterContinuationOption]`, `detectedDraftLanguage: String`, `contextNotes: [String]`, `isPartial: Bool`.
  - `CowriterInsertSnapshot`: `beforeBody: String`, `afterBody: String`, `appliedOptionTitle: String`.
- `ComposeBilingualCowriterL10n.swift`:
  - Complete symmetric EN & ZH-Hans dictionary covering toolbar button, sheet header, intent hint placeholder, 4 goal chips, streaming status, reasoning trace disclosure, 3 card badges, Append / Replace Last Paragraph / Copy / Undo buttons, and empty/error states.
- `ComposeBilingualCowriterEngine.swift`:
  - `buildPrompt(...) -> (system: String, prompt: String)`: combines editable draft body (trimmed tail + full context up to 2400 chars), subject, optional replied-to thread excerpt, recipient address/name, chosen `TranslationTargetLanguage`, `CowriterContinuationGoal`, optional native-language intent hint, and strict JSON/structured block output format so partial streaming can preview smoothly and settle into 3 typed `CowriterContinuationOption` cards.
  - `parseResponse(_ raw: String, draftContext: String, glossarySources: [String]) -> CowriterStreamParseResult`: resilient JSON extraction (handles code fences, partial trailing JSON, or fallback section markers) + automatic deterministic fact/number & glossary preservation detection.
  - `applyContinuation(_ text: String, mode: InsertMode, currentFullBody: String, activeSignature: String?) -> String`: splits via `ComposeSignatureHelper.splitBodyAndSignature`, cleanly appends as a new paragraph (or replaces the trailing unfinished paragraph), and rejoins the trailing signature block intact.
  - `demoResult(targetLanguage:goal:intentHint:localeCode:)` & `demoReasoningSteps(targetLanguage:goal:localeCode:)`: realistic multilingual demo continuations (EN/JA/DE/FR/ZH) for `--demo` progressive streaming simulation.

### 2. Streaming Studio UI (`PlumeComposeUI`)
- `ComposeBilingualCowriterButtonView.swift`:
  - Compact atelier toolbar pill/icon button matching sibling compose studio buttons (`ComposeConsistencyAuditButtonView`, `ComposeLiveMirrorButtonView`), opening `ComposeBilingualCowriterStudioSheetView` in a `.sheet`.
- `ComposeBilingualCowriterCardsView.swift`:
  - Renders:
    * Collapsible **Responses API Reasoning Trace** card (`DisclosureGroup` / custom animated toggle showing live thinking steps + TTFT/elapsed/glossary badge)
    * Live streaming preview box while tokens are still arriving before JSON settles
    * 3 structured continuation cards showing target-language text, collapsible/inline native-language back-translation gloss, preserved glossary/fact pills, and **Append / Replace Last Paragraph / Copy** actions.
- `ComposeBilingualCowriterStudioSheetView.swift`:
  - Header with target language picker, continuation goal chips, and optional native-language intent input field ("What do you want to say next? / 接下来想表达什么（可填中文意图）").
  - Primary **Stream Continuations / 流式生成续写** button + inline **Stop / 停止** button while streaming.
  - Uses `AiCompleteStreamHub.shared.start(..., scenario: .compose, outputLanguage: target.aiLanguageCode, responseFormat: "json", injectStoredGlossary: true)` while guarding updates with a sheet-local `ownedStreamId` so unrelated streams never interfere, and cancels cleanly on `.onDisappear`.
  - In `--demo` mode when `!store.settings.ai.enabled`, streams realistic demo reasoning & continuation cards progressively via a cancellable `Task`.
  - Includes persistent **Undo Last Insert / 撤销上次插入** pill whenever a continuation has been applied.

### 3. Compose Toolbar Wiring (`PlumeApp`)
- In `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift`:
  - Add `ComposeBilingualCowriterButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: { draftSaved = false; scheduleDraftAutosave() })` inside `secondaryActionButtons(tier:)`. Keep diff minimal (~6 lines).

## Quality & Delivery Requirements (Fast Dev Mode)
- **严禁编写单元测试、严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**（统一在每 3 轮验收轮集中验证）。
- 请人工逐行核对 Swift 6 并发与 `@MainActor` / `package` 可见性、显式 `import PlumeComposeKit` / `import PlumeComposeUI`、单文件严格 ≤ 800 行、EN/ZH 双语键 100% 对称、签名保留无损及 `--demo` 流畅流式演示效果。
