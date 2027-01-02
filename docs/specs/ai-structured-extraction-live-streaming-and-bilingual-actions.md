# Reader Structured Extraction Live Responses API Streaming, Reasoning Trace & Bilingual Action Workbench

## Background & Problem
Plume Mail's Deep AI Structured Extraction Studio (`AiStructuredFactsController`, `AiStructuredFactsCardView`, `AiStructuredFactsSheetView`) extracts commitments, deadlines, costs/amounts, contract clauses, and tracking numbers from emails. However, inspecting `AiStructuredFactsController.swift` reveals major legacy limitations:
1. It still calls the blocking `store.client.aiDraftReply(...)` RPC, routing extraction through the wrong `AiScenario::Compose` instead of `AiScenario::Analysis`, with zero streaming, zero SQLite glossary injection, zero TTFT/throughput telemetry, and no mid-run cancellation.
2. Users wait behind a static spinner without seeing Responses API reasoning traces (`complete_text_reasoning`) or progressive category counts as commitments, deadlines, amounts, and legal clauses are discovered.
3. After extracting structured facts from a foreign-language email, users cannot generate a one-click bilingual fact-confirmation reply draft or batch-add all high-priority deadlines/commitments into Action Tasks.

## Goals
1. **Migrate to Live Responses API Streaming (`ai.complete_text_stream`)**: Replace blocking `aiDraftReply` inside `AiStructuredFactsController` with `AiCompleteStreamHub.shared.start(...)` using scenario `.analysis`, `responseFormat: "json"`, and `injectStoredGlossary: true`, complete with instant `ai.cancel_stream` cancellation.
2. **Collapsible Live Reasoning Trace & Progressive Counters**: Stream `complete_text_reasoning` into a collapsible disclosure banner (`AiStructuredFactsStreamBannerView`) shared between `AiStructuredFactsCardView` (inline Reader card) and `AiStructuredFactsSheetView` (780×580 Studio Sheet). While JSON streams in, `AiStructuredFactsStreamParser` incrementally counts detected commitments, deadlines, amounts, clauses, and tracking numbers plus a live executive-brief preview.
3. **One-Click Bilingual Fact-Confirmation Reply & Batch Task Creation**: Add an action strip inside `AiStructuredFactsSheetView` (`AiStructuredFactsSheetView+StreamingActions.swift`) offering:
   - **Reply Confirming Facts / 跨语种回信确认**: builds a crisp bilingual (or sender-language-matched) confirmation/clarification draft summarizing extracted commitments, deadlines, and amounts and opens Compose (`store.prepareNewCompose()` + populating `to`, `subject`, `body`, `inReplyTo` + `store.onRestoreComposeWindow?()`).
   - **Batch Add High-Priority Tasks / 批量转待办**: adds all urgent/high-risk commitments and deadlines to `onAddActionTask` in one click with deduplication feedback.
4. **SQLite Cache & Deterministic `--demo` Chunked Streaming**: Persist completed reports to `translation.cache_set` (keeping existing `AiStructuredFactsEngine` cache compatibility while caching reasoning trace metadata in-memory per message), and play realistic chunked reasoning + JSON streaming in `--demo` mode when AI is disabled.

## Architecture & Module Boundaries
- **`PlumeReaderKit`** (pure Swift, depends only on `PlumeModels`):
  - `AiStructuredFactsStreamModels.swift`: `AiStructuredFactsStreamProgress` (incremental counts per category + partial executive brief + raw token count), `AiStructuredFactsStreamTelemetry` (`ttftMs`, `elapsedMs`, `charsPerSecond`, `glossaryInjectedCount`, `isDemo`), `AiStructuredFactsLiveState` (active streaming state + persisted reasoning trace per message).
  - `AiStructuredFactsStreamParser.swift`:
    - `inspectPartialJson(_ raw: String) -> AiStructuredFactsStreamProgress`: lightweight, allocation-safe incremental scanner extracting live `executive_brief` prefix and partial array item counts (`commitments`, `deadlines`, `amounts`, `clauses`, `tracking_numbers`) while JSON is still streaming.
    - `buildConfirmationReplyDraft(detail:report:bilingual:localeCode:) -> (to: String, subject: String, body: String)`: generates a clean bilingual or localized confirmation email summarizing key commitments, deadlines, amounts, and open risks.
    - `buildDemoStreamPlan(detail:report:outputLanguage:localeCode:) -> (reasoningChunks: [String], jsonChunks: [String])`: produces realistic chunked reasoning + JSON stream deltas from `AiStructuredFactsEngine.demoReport(...)` so `--demo` shows the full live streaming UX.
  - `AiStructuredFactsStreamL10n.swift`: symmetric EN + ZH-Hans localization strings (`facts.stream.*`).
- **`PlumeReaderUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit`):
  - `AiStructuredFactsStreamBannerView.swift`: compact Atelier streaming banner showing live spinner/status, Stop button (`ai.cancel_stream`), TTFT/chars-per-s/glossary-injected pills, live progressive category count pills while streaming, and a collapsible **Reasoning Trace** disclosure preserved after completion.
  - `AiStructuredFactsController.swift`: upgrade `extract(...)` to drive `AiCompleteStreamHub.shared` (scenario `.analysis`, `responseFormat: "json"`, `injectStoredGlossary: true`), add `cancelExtraction(for:using:)`, maintain `liveStateByMessageId: [String: AiStructuredFactsLiveState]`, and implement deterministic `--demo` chunked streaming.
  - `AiStructuredFactsCardView.swift`: replace the static loading spinner with `AiStructuredFactsStreamBannerView` and render the collapsible reasoning summary when available.
  - `AiStructuredFactsSheetView+StreamingActions.swift`: adds streaming banner integration, **Batch Add High-Priority Tasks** button, and **Reply Confirming Facts** (bilingual / target-language menu) builder that hands off directly to Compose.
  - `AiStructuredFactsSheetView.swift`: wire `AiStructuredFactsStreamBannerView` and the new action bar cleanly while keeping file length ≤ 730 lines.

## Non-Goals & Redlines
- Do NOT touch `MessageDetailView+Cards.swift`, `MessageDetailView+Toolbar.swift`, `MessageDetailView+AI.swift`, `AppStore+Events.swift`, or any Rust crate files.
- Keep existing `AiStructuredFactsEngine.swift` (682 lines) and `AiStructuredFactsModels.swift` untouched; put all streaming types/helpers in the new sibling files.
- Zero third-party Swift dependencies; keep every file ≤ 800 lines; 100% EN/ZH L10n symmetry; never embed real API keys.
