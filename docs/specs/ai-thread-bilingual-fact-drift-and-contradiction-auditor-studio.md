# Thread AI Bilingual Fact-Drift, Contradiction & Scope-Creep Auditor Studio

## Background & User Pain
In multi-turn, cross-language email threads (procurement, vendor negotiations, project milestones, legal sign-offs, logistics), critical facts routinely drift silently across replies without anyone flagging the discrepancy:
- An earlier message quotes `$18,500, delivery March 15, Net-30`, while a later Japanese/English reply quietly writes `$19,800 (+VAT), end of March, Net-15`.
- A deliverable or SLA commitment promised in message #1 disappears or is narrowed in message #5.
- Even within a single long email, the subject line, summary bullets, and body/table occasionally contradict each other (e.g., mismatched dates, totals, or attendee scope).

Existing Reader studios cover free-form Q&A (`ThreadCopilot`), chronological story arcs (`ThreadTimelineAiArc`), single-message unit/currency conversion (`BilingualMetricsNormalizer`), and single-document version diffs (`EmailRevisionDiff`), but none perform **cross-message factual consistency auditing** with side-by-side earlier-vs-later evidence quotes, bilingual impact explanations, and one-click clarification reply drafting.

## Goals
1. **Zero-Latency Local Pre-Scan**: Deterministically inspect the active `MessageDetail` and `store.threadMessages` to detect candidate cross-message numeric, currency, percentage, and date shifts so the Reader toolbar button displays a live indicator dot before any AI call.
2. **Live Responses API Consistency Audit**: Call `store.client.aiCompleteText(system:prompt:scenario:"analysis", outputLanguage:..., responseFormat:"json")` with structured chronological message snapshots (`[M1]`, `[M2]`, ...) to identify genuine contradictions, silent term/price/date shifts, scope creep, and ownership conflicts.
3. **Side-by-Side Bilingual Evidence Cards**: Present every finding with:
   - Category (`priceTerms`, `dateDeadline`, `scopeDeliverable`, `ownershipDecision`, `quantitySpec`, `policyCondition`)
   - Severity (`critical`, `warning`, `watch`)
   - Consistency Score (`0...100`) & unresolved count summary
   - **Earlier Statement** (sender, timestamp label, original quote + bilingual translation) vs **Later Contradictory / Shifted Statement** (sender, timestamp label, original quote + bilingual translation)
   - Plain bilingual impact summary & concrete clarification question
   - Per-finding selection checkbox (`includeInClarification`)
4. **Actionable Output Loop**:
   - **Draft Clarification Reply / Reply All**: Synthesizes a polite, structured clarification email in the selected target language (with native back-translation preview) citing the selected discrepancies, then hands off cleanly via `store.prepareReply(detail: detail, replyAll: replyAll)` + `ReplyTemplateRenderer.insertRendered(...)` + `onOpenCompose()`.
   - **Copy Bilingual Audit Ledger**: Copies a clean Markdown reconciliation table to clipboard via `store.copyWithToast(...)`.
5. **Privacy Guard, Caching & `--demo` Support**:
   - Honors `store.settings.ai.enabled` and local-only / cloud endpoint transparency (`store.settings.ai.isLocalEndpoint`, `store.settings.ai.endpointDisplayHost`).
   - In-memory `@MainActor` cache (`ThreadFactDriftAuditorCache.shared`) keyed by `(messageId, threadCount, scope, outputLocaleCode)` with manual re-audit trigger.
   - Rich, realistic EN/ZH `--demo` fixture when `store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")` is active, plus seamless live AI audit when configured.

## Architecture & Module Boundaries
- **`PlumeReaderKit`** (`public`, zero SwiftUI imports, Swift 6 `Sendable`):
  - `ThreadFactDriftAuditorModels.swift`: Domain enums (`FactDriftCategory`, `FactDriftSeverity`, `FactDriftAuditScope`, `FactDriftVerdict`), structs (`FactDriftEvidenceQuote`, `FactDriftFinding`, `ThreadFactDriftReport`, `FactDriftLocalCandidateSummary`), and `@MainActor final class ThreadFactDriftAuditorCache`.
  - `ThreadFactDriftAuditorL10n.swift`: Complete symmetric EN & `zh-Hans` localization dictionary with `string(_:localeCode:)` and `format(_:localeCode:_:)`.
  - `ThreadFactDriftAuditorEngine.swift`:
    - `localPreScan(detail:threadMessages:) -> FactDriftLocalCandidateSummary` (extracts currency/number/date tokens per message and counts cross-message shifts + subject-vs-body date/amount mismatches).
    - `buildAuditPrompts(detail:threadMessages:scope:outputLocaleCode:replyTargetLanguage:) -> (system: String, prompt: String)` (bounds prompt budget cleanly while preserving sender, date, subject, and body excerpts for up to 12 messages in chronological order).
    - `parseAiResponse(_ rawText: String, fallbackScope: FactDriftAuditScope, outputLocaleCode: String, replyTargetLanguage: String, messageCount: Int) -> ThreadFactDriftReport?` (resilient JSON extraction stripping markdown fences, clamping score `0...100`, defaulting missing optional fields).
    - `composeClarificationReply(from report: ThreadFactDriftReport, selectedIds: Set<String>, detail: MessageDetail, targetLanguage: TranslationTargetLanguage, uiLocaleCode: String) -> (targetDraft: String, backTranslation: String)`
    - `formatMarkdownLedger(from report: ThreadFactDriftReport, detail: MessageDetail, localeCode: String) -> String`
    - `demoReport(for detail: MessageDetail, threadMessages: [MessageSummary], scope: FactDriftAuditScope, outputLocaleCode: String, replyTargetLanguage: TranslationTargetLanguage) -> ThreadFactDriftReport`
- **`PlumeReaderUI`** (`package`, SwiftUI + Plume Atelier tokens):
  - `ThreadFactDriftAuditorButtonView.swift`: Compact `PlumeIconButton` (`systemImage: "arrow.triangle.branch"` or `"exclamationmark.arrow.trianglehead.2.clockwise.rotate.90"`) with amber/AI dot overlay when local drift candidates or cached audit exist; presents `ThreadFactDriftAuditorStudioSheetView`.
  - `ThreadFactDriftAuditorCardsView.swift`: Consistency scorecard header card, category filter strip (`PlumeFlowLayout` / horizontal scroll), side-by-side Earlier vs Later quote comparison cards, clarification draft preview card with bilingual back-translation toggle.
  - `ThreadFactDriftAuditorStudioSheetView.swift`: `820×620` modal Plume Atelier sheet hosting scope selector (`Full Thread` vs `This Message`), output language & clarification reply target language pickers, live AI audit trigger (`store.client.aiCompleteText`), privacy notice banner, finding list with checkboxes, and footer actions (`Copy Audit Ledger`, `Draft Reply`, `Draft Reply All`).
- **`PlumeApp`**:
  - `MessageDetailView+Toolbar.swift`: Insert `ThreadFactDriftAuditorButtonView(store: store, detail: detail, onOpenCompose: { openWindow(id: "compose") })` inside `detailActionSharing(_:)` alongside existing Reader intelligence buttons.

## UX & Design Guardrails
- Follow Plume Atelier visual hierarchy (`palette.canvasDetail`, `palette.surfaceCard`, `palette.borderSubtle`, `palette.accentAi`, `palette.accentDanger`, `palette.accentWarning`, `palette.accentSuccess`, `PlumeTypography`, `PlumeMetrics`, `PlumeMotion`).
- Every new file strictly ≤ 800 lines (aim 220–560 lines per file); `MessageDetailView+Toolbar.swift` grows by ≤ 8 lines (stays ~449 lines).
- Zero third-party dependencies; 100% EN/ZH parity; keyboard `Esc` (`onExitCommand`) closes sheet and cancels any in-flight `Task`.
