# Ticket: ai-reader-bilingual-executive-forward-studio-01

## Objective
Implement the **Reader AI Bilingual Executive Forward & Stakeholder Handoff Studio** end-to-end across `PlumeReaderKit`, `PlumeReaderUI`, and `MessageDetailView+Toolbar.swift`.

## Strict Fast-Dev Constraints (MANDATORY)
- **DO NOT write unit tests.**
- **DO NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.**
- **DO NOT embed any API keys or secrets.**
- **DO NOT touch any file outside `owned_paths`.**
- Ensure every Swift file is clean, Swift 6 `Sendable`-safe, uses explicit `import`s (never `@_exported import`), uses zero third-party packages, and stays well under **800 lines**.

## Owned Paths
- `apple/Sources/PlumeReaderKit/ReaderBilingualForwardModels.swift` (NEW)
- `apple/Sources/PlumeReaderKit/ReaderBilingualForwardL10n.swift` (NEW)
- `apple/Sources/PlumeReaderKit/ReaderBilingualForwardEngine.swift` (NEW)
- `apple/Sources/PlumeReaderUI/Views/ReaderBilingualForwardButtonView.swift` (NEW)
- `apple/Sources/PlumeReaderUI/Views/ReaderBilingualForwardCardsView.swift` (NEW)
- `apple/Sources/PlumeReaderUI/Views/ReaderBilingualForwardStudioSheetView.swift` (NEW)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift` (EDIT: ~8 lines in `detailActionSharing`)

## Implementation Requirements
1. **`PlumeReaderKit` Domain Layer**:
   - Define `ForwardAudienceRole` (`executive`, `financeLegal`, `engineeringOps`, `externalPartner`), `ForwardHandoffIntent` (`blufDigest`, `decisionRequest`, `actionAssignment`, `fyiContext`), `ForwardRiskSeverity` (`high`, `medium`, `info`), `ForwardBilingualExcerpt`, `ForwardGlossaryFootnote`, `ForwardFactGuardItem`, `ForwardFactGuardReport`, `ForwardAssemblyOptions`, and `ReaderBilingualForwardReport` (`public`, `Sendable`, `Equatable`, `Codable` where appropriate).
   - Implement `@MainActor public final class ReaderBilingualForwardCache` with `shared`, lookup/store by `(messageId, audience, intent, targetLanguage)`, and `hasAnyReport(forMessageId:)`.
   - Implement `ReaderBilingualForwardEngine`:
     - `recommendedTargetLanguage(for detail: MessageDetail, appLocaleCode: String) -> TranslationTargetLanguage` (if source email is predominantly Chinese, recommend English; otherwise recommend `zh-Hans` when app locale is Chinese or `en` when English).
     - `buildPrompt(detail:audience:intent:targetLanguage:customNote:glossaryTerms:) -> (system: String, prompt: String)` instructing strict JSON output preserving every number, currency, date, and glossary term verbatim.
     - `parseResponse(_ raw: String, detail: MessageDetail, audience: ForwardAudienceRole, intent: ForwardHandoffIntent, targetLanguage: TranslationTargetLanguage, usedAi: Bool, modelName: String?, latencyMs: Int?, tokens: Int?) -> ReaderBilingualForwardReport?` with tolerant JSON extraction (markdown code fences / first `{` to last `}`) and deterministic `verifyFactGuard(sourceText:generatedText:)` checking extracted amounts, dates, percentages, and IDs.
     - `buildDeterministicFallback(detail:audience:intent:targetLanguage:customNote:glossaryTerms:) -> ReaderBilingualForwardReport` producing rich, domain-aware bilingual executive handoff content (not placeholder text) for `--demo` / offline use.
     - `assembleForwardBody(report:detail:options:localeCode:) -> String` and `assembleMarkdown(report:detail:options:localeCode:) -> String` supporting toggles for bilingual excerpts, glossary footnotes, and original email divider.
   - Implement `ReaderBilingualForwardL10n` with complete EN and ZH-Hans dictionaries (every key present in both languages, zero missing keys).

2. **`PlumeReaderUI` Views (`package` visibility matching sibling views in `PlumeReaderUI`)**:
   - `ReaderBilingualForwardButtonView`: Follow the exact pattern of `ReaderDecisionMatrixButtonView.swift` (`PlumeIconButton` with SF Symbol `"arrowshape.turn.up.right.circle"`, cached indicator dot, `.accessibilityIdentifier("reader.toolbar.bilingualForward")`, sheet host).
   - `ReaderBilingualForwardCardsView`: Clean Atelier cards using `PlumeGlassCard`, `PlumePalette`, `PlumeMetrics`, `PlumeTypography` for:
     - Executive BLUF & Decision/Ask hero card (showing suggested subject, headline, takeaways, owner/deadline pill),
     - Fact & Number Guard verification bar (preserved count / warning items),
     - Bilingual Excerpt cards (original quote + translated counterpart + why-it-matters tag),
     - Risk Callouts & Glossary Footnotes card,
     - Live Assembled Forward Preview card with toggle switches (`includeBilingualExcerpts`, `includeGlossaryFootnotes`, `appendOriginalMessage`).
   - `ReaderBilingualForwardStudioSheetView`:
     - Header with source email badge, AI source pill (`AI · <model> · <ms>` or `Demo / Offline`), and close button,
     - Control strip: Audience Role chips, Handoff Intent menu/chips, Target Language menu (`TranslationTargetLanguage.allCases`), and compact custom forwarder note `TextField` + **Generate / Regenerate** button,
     - Respect `store.settings.privacy.localOnly` when AI endpoint is non-local (show clear notice + fall back to deterministic local builder without sending cloud requests),
     - Load active glossary entries via `TranslationGlossaryStore` (matching sibling Reader AI studios) and pass `[TranslationGlossaryParam]` into `store.api.aiCompleteText(...)`,
     - Primary action **Open in Forward Compose**: calls `store.prepareForward(detail: detail)`, sets `store.composeState.subject = report.suggestedSubject` and `store.composeState.body = assembledBody`, dismisses sheet, and calls `onOpenCompose()`,
     - Secondary actions: **Copy Markdown** and **Copy Plain Text** with temporary copied confirmation state,
     - Cancel active `Task` on `.onDisappear` and parameter changes.

3. **`PlumeApp` Integration**:
   - In `apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift`, inside `detailActionSharing(_ detail: MessageDetail)`, add `if !isDraftDetail(detail)` mounting `ReaderBilingualForwardButtonView(store: store, detail: detail, onOpenCompose: { openWindow(id: "compose") })`.

## Acceptance Checklist (Code Review Only — No Build/Test Commands)
- All 7 owned files are clean, Swift 6 concurrency-safe, and ≤ 800 lines each.
- `ReaderBilingualForwardL10n` has identical key sets for `en` and `zh-Hans`.
- Real `store.api.aiCompleteText` integration + `localOnly` guard + rich `--demo` fallback + live Compose handoff are all wired with zero stubs or fake buttons.
