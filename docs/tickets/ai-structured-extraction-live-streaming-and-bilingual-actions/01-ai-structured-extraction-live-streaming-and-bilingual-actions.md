# Ticket: Reader Structured Extraction Live Responses API Streaming, Reasoning Trace & Bilingual Action Workbench (`ai-structured-extraction-live-streaming-and-bilingual-actions-01`)

## Objective
Upgrade `AiStructuredFactsController`, `AiStructuredFactsCardView`, and `AiStructuredFactsSheetView` from legacy blocking `aiDraftReply` to live Responses API streaming via `AiCompleteStreamHub.shared` (`ai.complete_text_stream`, scenario `.analysis`, `responseFormat: "json"`, `injectStoredGlossary: true`), adding live progressive fact counters, collapsible reasoning traces, instant cancellation, batch high-priority task creation, and one-click bilingual fact-confirmation reply drafting.

## Strict Constraints (Fast Zero-Compile Dev Mode)
- **DO NOT write unit tests** and **DO NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`** in this non-QA round.
- Write clean, compiling Swift 6 production code using `package` access modifiers consistently across `PlumeReaderKit` and `PlumeReaderUI`.
- Keep every new or edited file strictly **≤ 800 lines** (keep `AiStructuredFactsSheetView.swift` ≤ 730 lines by putting new UI helpers in `AiStructuredFactsSheetView+StreamingActions.swift`).
- Only touch files listed in `owned_paths`. Never modify `MessageDetailView+Cards.swift`, `MessageDetailView+Toolbar.swift`, `AiStructuredFactsEngine.swift`, or `AppStore+Events.swift`.
- Never embed any real API keys.

## Owned Paths
- `apple/Sources/PlumeReaderKit/AiStructuredFactsStreamModels.swift` (new)
- `apple/Sources/PlumeReaderKit/AiStructuredFactsStreamParser.swift` (new)
- `apple/Sources/PlumeReaderKit/AiStructuredFactsStreamL10n.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/AiStructuredFactsStreamBannerView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/AiStructuredFactsController.swift` (modify)
- `apple/Sources/PlumeReaderUI/Views/AiStructuredFactsCardView.swift` (modify)
- `apple/Sources/PlumeReaderUI/Views/AiStructuredFactsSheetView+StreamingActions.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/AiStructuredFactsSheetView.swift` (modify)

## Implementation Plan
1. **`PlumeReaderKit` Streaming Models, Incremental Parser & L10n**:
   - Create `AiStructuredFactsStreamModels.swift`:
     - `AiStructuredFactsStreamProgress`: `commitmentsCount: Int`, `deadlinesCount: Int`, `amountsCount: Int`, `clausesCount: Int`, `trackingCount: Int`, `partialExecutiveBrief: String`, `receivedChars: Int`, plus `totalDetectedCount` computed property.
     - `AiStructuredFactsStreamTelemetry`: `ttftMs: Int?`, `elapsedMs: Int`, `charsPerSecond: Double`, `glossaryInjectedCount: Int`, `isDemo: Bool`.
     - `AiStructuredFactsLiveState`: `isStreaming: Bool`, `isReasoningActive: Bool`, `reasoningText: String`, `progress: AiStructuredFactsStreamProgress`, `telemetry: AiStructuredFactsStreamTelemetry`, `wasCanceled: Bool`.
     - `AiStructuredFactsReplyDraft`: `to: String`, `subject: String`, `body: String`.
   - Create `AiStructuredFactsStreamParser.swift`:
     - `inspectPartialJson(_ raw: String) -> AiStructuredFactsStreamProgress`: scans streamed JSON text without throwing on incomplete brackets, extracting the partial `"executive_brief"` string if present and counting completed object boundaries inside `"commitments"`, `"deadlines"`, `"amounts"`, `"clauses"`, and `"tracking_numbers"` arrays so users see live counters increment as facts arrive.
     - `buildConfirmationReplyDraft(detail: MessageDetail, report: AiStructuredFactsReport, bilingual: Bool, localeCode: String) -> AiStructuredFactsReplyDraft`: builds a structured, ready-to-send confirmation/clarification email listing commitments, deadlines, costs/amounts, and high-risk clauses (either concise single-language or bilingual parallel confirmation) addressed to `detail.summary.senderAddr` with `Re: <subject>`.
     - `buildDemoStreamPlan(detail: MessageDetail, report: AiStructuredFactsReport, outputLanguage: String, localeCode: String) -> (reasoningChunks: [String], jsonChunks: [String])`: serializes `report` to JSON chunks and pairs with localized reasoning chunks explaining how dates, currencies, commitments, and clauses were extracted.
   - Create `AiStructuredFactsStreamL10n.swift`:
     - Complete symmetric EN + ZH-Hans keys (`facts.stream.*`) for streaming status, Stop button, reasoning disclosure (`Thinking…` / `Reasoning Trace`), telemetry badges (`TTFT`, `Glossary`), progressive counter strip, Batch Add High-Priority Tasks, Reply Confirming Facts (Bilingual / Native), and completion feedback.

2. **`PlumeReaderUI` Streaming Controller, Banner & Sheet Action Upgrades**:
   - Create `AiStructuredFactsStreamBannerView.swift`:
     - Compact Atelier banner used in both the inline card and the Studio sheet.
     - While streaming: shows live activity indicator, phase label (`Thinking…` vs `Extracting structured facts…`), live telemetry pills (`TTFT`, `elapsed`, `chars/s`, `Glossary N`), live progressive category count badges + partial `executive_brief` preview, collapsible live reasoning text, and an instant **Stop** button.
     - After completion: collapses cleanly into a compact telemetry + collapsible **Reasoning Trace** disclosure when reasoning text or telemetry is present.
   - Update `AiStructuredFactsController.swift`:
     - Add `liveStateByMessageId: [String: AiStructuredFactsLiveState] = [:]` and `@ObservationIgnored private var streamTasksByMessageId: [String: Task<Void, Never>] = [:]`.
     - Add `liveState(for messageId: String) -> AiStructuredFactsLiveState?` and `cancelExtraction(for messageId: String, using client: PlumeAPIClient)`.
     - Upgrade `extract(detail:store:outputLanguageOverride:forceRefresh:)`:
       - When `store.settings.ai.enabled` is true: build the prompt via `AiStructuredFactsEngine.buildExtractionPrompt(...)` + a concise system prompt enforcing JSON-only output in `outLang`, then call `AiCompleteStreamHub.shared.start(client: store.client, prompt: prompt, system: systemPrompt, scenario: .analysis, outputLanguage: outLang, responseFormat: "json", glossary: nil, injectStoredGlossary: true)`.
       - Observe `AiCompleteStreamHub.shared` cleanly while `activeStreamId` matches, updating `liveStateByMessageId[messageId]` with `reasoningText`, `isReasoningActive`, `AiStructuredFactsStreamParser.inspectPartialJson(hub.streamedText)`, and `telemetry`.
       - On stream completion (and not canceled): parse via `AiStructuredFactsEngine.parseReport(rawResponse:messageId:outputLanguage:)`, store in `reportsByMessageId[messageId]`, persist via `store.client.setTranslationCache(...)`, and mark `isStreaming = false` while retaining `reasoningText` & `telemetry`.
       - When `isDemoActive` (and AI disabled): run deterministic chunked demo streaming using `AiStructuredFactsStreamParser.buildDemoStreamPlan(...)` so Demo mode visually demonstrates live reasoning, progressive counters, and instant completion!
   - Update `AiStructuredFactsCardView.swift`:
     - Replace the plain `loadingRow` with `AiStructuredFactsStreamBannerView` (with Stop callback) during streaming, and render the compact post-stream reasoning/telemetry banner above the summary when `controller.liveState(for: messageId)` has reasoning or telemetry.
   - Create `AiStructuredFactsSheetView+StreamingActions.swift`:
     - Implements `streamingActionToolbar(report:)` (rendered cleanly below the filter bar or inside the header/footer area) with:
       - **Batch Add High-Priority Tasks** button: iterates high-risk / urgent commitments & deadlines not yet in `addedTaskItemIds`, invokes `onAddActionTask(...)`, marks them added, and shows a brief confirmation count pill.
       - **Reply Confirming Facts** menu (`Bilingual Confirmation` / `Localized Confirmation`): generates `AiStructuredFactsStreamParser.buildConfirmationReplyDraft(...)`, populates `store.prepareNewCompose()` (`composeState.to`, `composeState.subject`, `composeState.body`, `composeState.inReplyTo = detail.summary.id`), dismisses the sheet, and triggers `store.onRestoreComposeWindow?()`.
   - Update `AiStructuredFactsSheetView.swift`:
     - Show `AiStructuredFactsStreamBannerView` during streaming (replacing the blank `loadingState` spinner so users watch reasoning + progressive fact counts live!) and in the completed view when reasoning trace is present.
     - Mount `streamingActionToolbar(report:)` from `AiStructuredFactsSheetView+StreamingActions.swift`.
     - Ensure `AiStructuredFactsSheetView.swift` stays ≤ 730 lines.

## Definition of Done (Code Review Checklist — No Build/Test Commands)
- `AiStructuredFactsController.swift` no longer calls `aiDraftReply`; real AI extraction runs via `AiCompleteStreamHub.shared` (`ai.complete_text_stream`, scenario `.analysis`, `responseFormat: "json"`, `injectStoredGlossary: true`) with working `ai.cancel_stream` cancellation.
- Live reasoning trace + incremental fact counters render smoothly in both `AiStructuredFactsCardView` and `AiStructuredFactsSheetView`.
- Batch high-priority task creation and one-click bilingual fact-confirmation reply handoff work cleanly.
- `--demo` mode streams realistic reasoning + structured JSON chunks; all files stay ≤ 800 lines; EN/ZH keys are 100% symmetric.
