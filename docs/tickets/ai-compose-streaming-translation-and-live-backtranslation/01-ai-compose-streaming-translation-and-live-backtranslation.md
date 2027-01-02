# Ticket: Compose Live Streaming Translation, Reasoning Trace, Glossary Audit & Streaming Back-Translation (`ai-compose-streaming-translation-and-live-backtranslation-01`)

## Objective
Upgrade Compose AI translation and blind back-translation verification from blocking `aiTranslateText` calls to live Responses API streaming via `AiCompleteStreamHub.shared` (`ai.complete_text_stream`, scenario `.translation`, `injectStoredGlossary: true`), adding collapsible cultural reasoning traces, TTFT/throughput/glossary telemetry, live SQLite glossary compliance pills with one-click re-enforcement & quick-save, and deterministic `--demo` streaming — without touching `ComposeWindowView.swift`.

## Strict Constraints (Fast Zero-Compile Dev Mode)
- **DO NOT write unit tests** and **DO NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`** in this non-QA round.
- Write clean, compiling Swift 6 production code with `package` access where shared across `PlumeComposeKit`, `PlumeComposeUI`, and `PlumeApp`.
- Keep every file strictly **≤ 800 lines** (and shrink `ComposeWindowView+Translation.swift` from 758 lines to < 700 lines by moving AI streaming orchestration into `ComposeWindowView+StreamingTranslation.swift`).
- Only touch files listed in `owned_paths`. Never modify `ComposeWindowView.swift`.
- Never embed any real API keys.

## Owned Paths
- `apple/Sources/PlumeComposeKit/ComposeStreamingTranslationModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeStreamingTranslationEngine.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeStreamingTranslationL10n.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeStreamingTranslationController.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeStreamingTranslationTelemetryBarView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeCrossLangVerifyCardView.swift` (modify — keep ≤ 760 lines)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+StreamingTranslation.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Translation.swift` (modify — shrink < 700 lines)

## Implementation Plan
1. **`PlumeComposeKit` Models, Engine & L10n**:
   - Create `ComposeStreamingTranslationModels.swift`:
     - `ComposeStreamingPhase`: `.idle`, `.streamingForward`, `.streamingBackTranslation`.
     - `ComposeStreamingTelemetry`: `ttftMs: Int?`, `elapsedMs: Int`, `charsPerSecond: Double`, `glossaryInjectedCount: Int`, `isDemo: Bool`.
     - `ComposeGlossaryComplianceStatus`: `.honored`, `.drifted`, `.lockedUntranslated`.
     - `ComposeGlossaryComplianceItem`: `id: String`, `sourceTerm: String`, `expectedTarget: String`, `status: ComposeGlossaryComplianceStatus`.
     - `ComposeBackTranslationVerdict`: `.exact`, `.minorNuance`, `.riskyDrift`.
     - `ComposeStreamingSessionSnapshot`: holds `phase`, `liveTranslatedSubject`, `liveTranslatedBody`, `forwardReasoning`, `liveBackTranslatedSubject`, `liveBackTranslatedBody`, `backReasoning`, `telemetry`, `glossaryCompliance: [ComposeGlossaryComplianceItem]`, `backVerdict: ComposeBackTranslationVerdict?`, `isReasoningActive: Bool`, `wasCanceled: Bool`, `glossarySaveFeedback: String?`.
   - Create `ComposeStreamingTranslationEngine.swift`:
     - `buildForwardPrompts(subject:body:includeSubject:target:register:glossary:enforceGlossary:localeCode:) -> (system: String, prompt: String)`: uses a crisp streaming-friendly wire format (`SUBJECT: ...` on first line when `includeSubject` is true, followed by a blank line and the translated body) so live tokens display naturally as they arrive without raw JSON braces.
     - `buildBackTranslationPrompts(translatedSubject:translatedBody:backTarget:localeCode:) -> (system: String, prompt: String)`: strict blind back-translation using the same clean streaming format.
     - `parseStreamedDraft(raw: String, expectsSubject: Bool) -> (subject: String?, body: String)`: incremental parser safe for partial streaming prefixes as well as completed output.
     - `auditGlossaryCompliance(originalText: String, translatedText: String, entries: [TranslationGlossaryParam]) -> [ComposeGlossaryComplianceItem]`: detects glossary terms present in source text and checks whether the expected target (or original source term when do-not-translate) appears in `translatedText`.
     - `evaluateBackTranslationVerdict(originalBody: String, backTranslatedBody: String, factWarnings: [ComposeFactCheckWarning], compliance: [ComposeGlossaryComplianceItem]) -> ComposeBackTranslationVerdict`.
     - `buildDemoForwardChunks(subject:body:includeSubject:target:register:localeCode:)` and `buildDemoBackChunks(...)` producing realistic chunked reasoning deltas + streamed text deltas grounded in `ComposeCrossLangEngine.demoTranslate` / `demoBackTranslate`.
   - Create `ComposeStreamingTranslationL10n.swift`:
     - Complete symmetric EN + ZH-Hans keys (`compose.stream_tr.*`) for live status, Stop button, reasoning disclosure, TTFT/speed/glossary badges, glossary honored/drifted pills, Re-enforce Glossary, Save to Glossary form/feedback, and back-translation fidelity verdicts.

2. **`PlumeComposeUI` Controller, Telemetry Bar & Verify Card**:
   - Create `ComposeStreamingTranslationController.swift`:
     - `@MainActor @Observable package final class ComposeStreamingTranslationController` (`package static let shared = ComposeStreamingTranslationController()`).
     - Stores `snapshotsBySession: [UUID: ComposeStreamingSessionSnapshot]`.
     - `startForwardStream(sessionId:subject:body:includeSubject:target:register:enforceGlossary:store:onCompleted:onError:)`:
       - Fetches active glossary params from `TranslationGlossaryStore.shared.entries` (falling back to `store.client.listTranslationGlossary(...)` if needed).
       - In real AI mode (`store.settings.ai.enabled`): starts `AiCompleteStreamHub.shared.start(client: store.client, prompt: ..., system: ..., scenario: .translation, outputLanguage: target.rawValue, responseFormat: nil, glossary: activeGlossaryParams, injectStoredGlossary: true)` and streams deltas into `snapshotsBySession[sessionId]` live; on finish, runs glossary compliance audit and invokes `onCompleted(parsedSubject, parsedBody, telemetry)`.
       - In demo mode (`store.isDemoMode || store.launchDemoMode` with AI disabled): streams realistic reasoning + translated text chunks smoothly and invokes `onCompleted`.
     - `startBackTranslationStream(sessionId:preview:backTarget:store:onCompleted:onError:)`: mirrors live streaming for blind back-translation, evaluates `ComposeBackTranslationVerdict`, and invokes `onCompleted`.
     - `cancel(sessionId:using client: PlumeAPIClient)` cancels demo task or `AiCompleteStreamHub.shared.cancel(using: client)`.
     - `saveTermToGlossary(sessionId:sourceTerm:targetTerm:targetLanguage:store:)`: calls `store.client.upsertTranslationGlossary(...)` and refreshes `TranslationGlossaryStore.shared`, showing inline confirmation feedback.
   - Create `ComposeStreamingTranslationTelemetryBarView.swift`:
     - Compact Atelier streaming telemetry strip (`TTFT`, `elapsed`, `chars/s`, `Glossary N`, live Stop pill), collapsible Responses API reasoning disclosure (`forwardReasoning` / `backReasoning`), glossary compliance badge strip with **Re-enforce Glossary** button and a compact inline **+ Save Term** popover, and back-translation fidelity verdict pill.
   - Update `ComposeCrossLangVerifyCardView.swift`:
     - Add optional `streamSnapshot: ComposeStreamingSessionSnapshot = .empty`, `onStopStream: () -> Void = {}`, `onReenforceGlossary: () -> Void = {}`, `onSaveGlossaryTerm: (String, String) -> Void = { _, _ in }` parameters (with defaults so any other call sites remain source-compatible).
     - While `streamSnapshot.phase == .streamingForward`, render live streamed subject + body + telemetry/reasoning bar + Stop button instead of a blank spinner.
     - While `streamSnapshot.phase == .streamingBackTranslation`, render live streamed back-translation + reasoning + Stop button.
     - When completed, keep telemetry summary, collapsible reasoning trace, glossary compliance pills (with Re-enforce & Quick-Save), and fidelity verdict visible cleanly inside the card.

3. **`PlumeApp` Streaming Extension & Cleanup**:
   - Create `ComposeWindowView+StreamingTranslation.swift`:
     - Implements `runStreamingAiTranslation(target:register:enforceGlossary:)`, `runStreamingBackTranslationVerification(for:)`, `stopActiveTranslationStream()`, and `saveTranslationGlossaryTerm(source:target:)` delegating to `ComposeStreamingTranslationController.shared` keyed by `store.composeState.sessionId`, updating `previewResult`, `backTranslation`, `isTranslating`, `isBackTranslating`, and handling `pendingAutoVerifyAfterTranslation`.
   - Update `ComposeWindowView+Translation.swift`:
     - Replace the old blocking `aiTranslateText` forward & back-translation blocks with concise delegations to `runStreamingAiTranslation(...)` and `runStreamingBackTranslationVerification(for:)`.
     - Ensure `cancelInFlightTranslation()` and `dismissTranslationPreview()` also call `stopActiveTranslationStream()`.
     - Pass `ComposeStreamingTranslationController.shared.snapshot(for: store.composeState.sessionId)` and the new callbacks into `ComposeCrossLangVerifyCardView`.
     - Verify `ComposeWindowView+Translation.swift` is well under 700 lines.

## Definition of Done (Code Review Checklist — No Build/Test Commands)
- Compose AI translation & blind back-translation stream live via `AiCompleteStreamHub.shared` (`ai.complete_text_stream`, scenario `.translation`, `injectStoredGlossary: true`) and cancel cleanly via `ai.cancel_stream`.
- Cultural reasoning trace is collapsible during and after streaming; glossary compliance pills and Save-to-Glossary work end-to-end.
- `--demo` mode delivers realistic chunked streaming for both forward translation and back-translation.
- `ComposeWindowView.swift` is untouched; all modified/new files are ≤ 800 lines; EN/ZH keys are 100% symmetric.
