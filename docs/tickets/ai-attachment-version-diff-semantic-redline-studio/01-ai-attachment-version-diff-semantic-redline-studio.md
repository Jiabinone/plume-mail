# Ticket: Attachment Version Diff AI Semantic Redline & Bilingual Sign-Off Studio

- **ID**: `ai-attachment-version-diff-semantic-redline-studio-01`
- **Spec**: `docs/specs/ai-attachment-version-diff-semantic-redline-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Fast-Dev Zero-Compile Contract (MANDATORY)
- **DO NOT** write any unit tests or test files.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- **DO** ensure Swift 6 concurrency safety (`Sendable`, `@MainActor` where needed), strict module boundary imports (`PlumeAttachmentsKit` imports only `Foundation` & `PlumeModels`; `PlumeAttachmentsUI` imports only `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeAttachmentsKit`, `SwiftUI`, `AppKit`), exact symbol matching against existing code, EN/ZH L10n key parity, and **every owned file <= 800 lines** (check with `wc -l`).
- **NEVER** write any real API key into source code or comments.

## Owned Paths (Strict — Do Not Touch Other Files)
1. `apple/Sources/PlumeAttachmentsKit/AttachmentDiffAiModels.swift` (NEW)
2. `apple/Sources/PlumeAttachmentsKit/AttachmentDiffAiEngine.swift` (NEW)
3. `apple/Sources/PlumeAttachmentsKit/AttachmentDiffAiL10n.swift` (NEW)
4. `apple/Sources/PlumeAttachmentsUI/Views/AttachmentVersionDiffSheetView.swift` (MODIFY)
5. `apple/Sources/PlumeAttachmentsUI/Views/AttachmentVersionDiffSheetView+AiRedline.swift` (NEW)
6. `apple/Sources/PlumeAttachmentsUI/Views/AttachmentDiffAiRedlineDrawerView.swift` (NEW)
7. `apple/Sources/PlumeAttachmentsUI/Views/AttachmentDiffAiSignOffSheetView.swift` (NEW)

## Implementation Steps

### Step 1: Pure Swift Models & L10n in `PlumeAttachmentsKit`
Create `AttachmentDiffAiModels.swift` (`public`, `Codable`, `Sendable`, `Equatable`, `Hashable`):
- `AttachmentDiffRiskLevel`: `low`, `medium`, `high`, `critical` (with `sortRank`).
- `AttachmentDiffChangeCategory`: `pricing`, `liability`, `deadline`, `scope`, `compliance`, `editorial` (with `sfSymbolName`).
- `AttachmentDiffNumericDelta`: `id`, `label`, `beforeValue`, `afterValue`, `deltaSummary`, `riskLevel`.
- `AttachmentDiffSemanticChange`: `id`, `title`, `category`, `riskLevel`, `oldExcerpt`, `newExcerpt`, `bilingualExplanation`, `recommendedAction`, `targetLineIndex: Int?`, `targetCsvRowIndex: Int?`.
- `AttachmentDiffAiReport`: `olderId`, `newerId`, `targetLanguageCode`, `detectedSourceLanguage`, `overallRisk`, `executiveHeadline`, `executiveSummary`, `numericDeltas: [AttachmentDiffNumericDelta]`, `changes: [AttachmentDiffSemanticChange]`, `generatedAtTs: Int64`, `isHeuristicFallback: Bool`.
- `AttachmentDiffSignOffIntent`: `approveAsRevised`, `requestEdits`, `askClarification`, `internalEscalation` (`CaseIterable`, `Identifiable`).
- `AttachmentDiffSignOffTone`: `formal`, `collaborative`, `firm`, `concise` (`CaseIterable`, `Identifiable`).
- `AttachmentDiffFactualCheckItem`: `id`, `token`, `category` (`currency`/`number`/`date`/`percent`/`identifier`), `isPreserved: Bool`.
- `AttachmentDiffSignOffDraft`: `intent`, `tone`, `targetLanguage`, `subject`, `body`, `backTranslationSubject`, `backTranslationBody`, `factualChecks: [AttachmentDiffFactualCheckItem]`, `citedChangeIds: [String]`.

Create `AttachmentDiffAiL10n.swift`:
- `public enum AttachmentDiffAiL10n` with `string(_ key: String, localeCode: String) -> String` and `format(_ key: String, localeCode: String, _ args: CVarArg...) -> String`.
- Complete 1:1 symmetrical `en` and `zhHans` dictionaries covering all badges, categories, risk levels, drawer controls, sign-off sheet intents/tones, factual guard labels, cache/error/fallback messages, and markdown export headings.

### Step 2: Engine in `PlumeAttachmentsKit/AttachmentDiffAiEngine.swift`
Implement pure static helpers (`public enum AttachmentDiffAiEngine`):
- `cacheKey(olderId:newerId:targetLanguage:report:) -> String`: deterministic key `att_vdiff_ai:<olderId>:<newerId>:<lang>:<added>_<removed>_<modified>`.
- `buildCompactDiffDigest(older:newer:report:maxChars:) -> String`: extracts top changed hunks (with line indices) and CSV cell diffs (with row/column headers) into a compact, token-efficient prompt context (<= 6,500 chars) suitable for `Responses API`.
- `buildRedlinePrompt(older:newer:report:targetLanguage:) -> String`: strict JSON-only prompt asking for `overall_risk`, `detected_source_language`, `executive_headline`, `executive_summary`, `numeric_deltas`, and `changes` (with `target_line_index` / `target_csv_row_index`).
- `parseRedlineResponse(_ rawText: String, older:newer:report:targetLanguage:) -> AttachmentDiffAiReport?`: tolerant JSON extractor (strips markdown code fences, extracts outermost `{...}`, maps snake_case/camelCase gracefully, resolves hunk/line indices safely).
- `heuristicFallbackReport(older:newer:report:targetLanguage:localeCode:) -> AttachmentDiffAiReport`: extracts real currency/percentage/date/number changes from `report.lines` & `report.csvDiffs` so even AI-disabled or parse-fallback paths yield genuinely useful findings.
- `buildSignOffPrompt(older:newer:aiReport:selectedChanges:intent:tone:targetLanguage:nativeLanguage:) -> String` and `parseSignOffResponse(...)`: generates target-language email (`subject`, `body`) + native-language back-translation (`back_translation_subject`, `back_translation_body`) in one structured JSON call.
- `verifyFactualPreservation(sourceTexts: [String], draftText: String) -> [AttachmentDiffFactualCheckItem]`: extracts monetary amounts (`$12,000`, `¥50,000`, `EUR 4,500`), percentages (`23.3%`), dates (`2027-03-15`, `Net 60`), and version/clause IDs, comparing normalized digits/commas/spaces against `draftText`.
- `exportBilingualRedlineMarkdown(older:newer:aiReport:localeCode:) -> String`: clean shareable Markdown report.
- `demoReport(older:newer:report:targetLanguage:localeCode:)` and `demoSignOffDraft(...)`: rich, authentic bilingual `--demo` outputs for both `zh-Hans` and `en` (and localized fallbacks for other `TranslationTargetLanguage` values).

### Step 3: Slim & Wire `AttachmentVersionDiffSheetView.swift` + `+AiRedline.swift`
**CRITICAL LINE-COUNT RULE**: `AttachmentVersionDiffSheetView.swift` is currently 792 lines.
1. Move the styling helpers at the bottom of `AttachmentVersionDiffSheetView.swift` (`statBadge`, `csvStatusBadge`, `feedbackBanner`, `gutterSymbol`, `gutterColor`, `rowBackground`, `leftCellBackground`, `rightCellBackground` — ~55 lines) into `AttachmentVersionDiffSheetView+AiRedline.swift` (changing `private` to `internal` on shared state/helpers accessed across the extension, e.g., `palette`, `localeCode`, `isDemoActive`, `activeOlder`, `activeNewer`, `currentReport`, `activeHunkCursor`, `diffMode`, `feedbackMessage`, `feedbackIsError`, `l(_:)`, `lf(_:_:)`).
2. Add lightweight `@State` properties in `AttachmentVersionDiffSheetView.swift` (internal access):
   - `showAiRedlineDrawer: Bool = false`
   - `aiTargetLanguage: TranslationTargetLanguage` (initialized from `store.effectiveLocaleCode`)
   - `aiRedlineReport: AttachmentDiffAiReport? = nil`
   - `isRunningAiRedline: Bool = false`
   - `aiRedlineError: String? = nil`
   - `aiRedlineTask: Task<Void, Never>? = nil`
   - `showAiSignOffSheet: Bool = false`
3. Add a compact **AI Redline** toggle button in `headerBar` (disabled only when `currentReport == nil`), mount `AttachmentDiffAiRedlineDrawerView` smoothly above the diff viewport inside `comparisonColumn` when `showAiRedlineDrawer` is true, reset/cancel `aiRedlineTask` when the active pair changes or on `.onDisappear`, and attach `.sheet(isPresented: $showAiSignOffSheet)` presenting `AttachmentDiffAiSignOffSheetView`.
4. Verify `wc -l apple/Sources/PlumeAttachmentsUI/Views/AttachmentVersionDiffSheetView.swift` is **<= 770 lines**!

In `AttachmentVersionDiffSheetView+AiRedline.swift`:
- Implement `runAiRedlineAnalysis(forceRefresh: Bool)`:
  1. Checks `store.client.getTranslationCache(key:)` unless `forceRefresh`.
  2. In `--demo` mode, returns `AttachmentDiffAiEngine.demoReport(...)` cleanly (with a tiny snappy UI transition) and caches it.
  3. If `!store.settings.ai.enabled` (non-demo), populates `heuristicFallbackReport` so the user gets immediate local numeric/clause highlights alongside a Settings -> AI CTA.
  4. In Live AI mode, calls `store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: aiTargetLanguage.rawValue)` (falling back to `aiTranslateText` if no `anchorId` is available), parses JSON via `AttachmentDiffAiEngine.parseRedlineResponse`, falls back cleanly if malformed, and writes to `store.client.setTranslationCache(key:contentJson:)`.
- Implement `jumpToSemanticChange(_ change: AttachmentDiffSemanticChange)`: maps `targetLineIndex` to the nearest entry in `currentReport.stats.hunkIndices` (updating `activeHunkCursor`), or switches `diffMode = .table` when `targetCsvRowIndex != nil` and `isCsvAvailable`.
- Implement `copyBilingualRedlineMarkdown()`.

### Step 4: Drawer & Sign-Off Sheet Views in `PlumeAttachmentsUI`
- `AttachmentDiffAiRedlineDrawerView.swift`:
  - Compact, high-craft collapsible panel (max height ~250pt with internal `ScrollView`) displaying:
    - Top bar: Overall risk badge, language picker (`TranslationTargetLanguage.allCases`), Refresh button, Copy Bilingual Markdown button, **Draft Bilingual Sign-Off** primary CTA, and collapse `xmark` button.
    - Executive headline & plain-language summary + AI-disabled inline link (`store.selectedSettingsTab = .ai`) when `isHeuristicFallback && !isDemoActive`.
    - Horizontal wrap/scroll strip of **Commercial & Numeric Deltas** (`beforeValue → afterValue`, monospaced digits, risk tint).
    - Semantic change rows with category icon, severity pill, original vs. revised excerpt, bilingual explanation, recommended action, and a **Jump** button calling `onJumpToChange(change)`.
- `AttachmentDiffAiSignOffSheetView.swift`:
  - Dedicated 820×580 Atelier sheet:
    - Left column (270pt): Intent selector (`approveAsRevised`, `requestEdits`, `askClarification`, `internalEscalation`), Recipient Language picker (7 `TranslationTargetLanguage`), Tone picker (`formal`, `collaborative`, `firm`, `concise`), checkable list of semantic changes to include in the reply, and primary **Generate Bilingual Draft** button.
    - Right column: Side-by-side / stacked **Recipient-Language Draft** (editable subject + body) & **Native-Language Back-Translation Verification** card + **Factual Preservation Guard** pill bar (showing preserved green checks vs. warning badges for numbers/amounts/dates).
    - Footer actions: **Copy Email**, **Copy Bilingual Note**, and **Open in Compose** (prefills reply via `store.prepareReply` if `newer.messageId` can be fetched, else `store.prepareNewCompose()` with `ComposeSignatureHelper.applyInitialSignature` and `store.composeState.suggestedTranslateLanguage = draft.targetLanguage`, then dismisses).

## Verification Checklist (No Build / No Tests)
- Run `wc -l` on all 7 owned files and confirm every file is **<= 800 lines** (and `AttachmentVersionDiffSheetView.swift` <= 770 lines).
- Confirm 100% EN / ZH-Hans key parity in `AttachmentDiffAiL10n.swift`.
- Confirm zero references to `PlumeComposeKit` or unauthorized modules inside `PlumeAttachmentsKit`/`PlumeAttachmentsUI`.
- Confirm zero real API keys, zero stub/dead buttons, and full `--demo` coverage.
