# Ticket: compose-quote-disclaimer-cleaner-01

## Goal
Add a boundary-safe **Quote Trimmer & Disclaimer Cleaner** (`ComposeQuoteCleanerButton` + popover) to `ComposeWindowView+Toolbar.swift`, matching the modular pattern of `ComposeMeetingTimesButton` and `ComposeMailMergeButton`.

## Owned Files
- `apple/Sources/PlumeModels/ComposeQuoteCleanerModels.swift` (new)
- `apple/Sources/PlumeModels/ComposeQuoteCleanerEngine.swift` (new)
- `apple/Sources/PlumeModels/ComposeQuoteCleanerL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeQuoteCleanerPopoverView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift` (minimal ~14-line wiring)
- `apple/Tests/PlumeModelsTests/ComposeQuoteCleanerTests.swift` (new)

## Implementation Requirements
1. **Models (`ComposeQuoteCleanerModels.swift`)**:
   - `QuoteCleanupOptions`: `trimDeepQuotes: Bool = true`, `maxQuoteDepth: Int = 1` (clamped `1...3`), `stripLegalDisclaimers: Bool = true`, `stripMobileFooters: Bool = true`, `collapseExcessBlankLines: Bool = true`, `insertOmissionMarker: Bool = true`.
   - `QuoteCleanupFindingKind`: `deepQuote`, `legalDisclaimer`, `mobileFooter`, `excessBlankLines`.
   - `QuoteCleanupFinding`: `id`, `kind`, `startLine`, `endLine`, `removedLineCount`, `preview`.
   - `QuoteCleanupResult`: `originalText`, `cleanedText`, `hasQuoteBoundary`, `removedLineCount`, `removedCharCount`, `findings: [QuoteCleanupFinding]`, `hasChanges`.
2. **Engine (`ComposeQuoteCleanerEngine.swift`)**:
   - `findQuoteBoundaryIndex(in lines: [String]) -> Int?`: matches `On ... wrote:`, `在 ... 写道：`, `-----Original Message-----`, `----- 原始邮件 -----`, horizontal underscore separator (`>= 10` `_`), or first `>` quote line.
   - Guarantees lines `0..<boundary` are returned verbatim without any modification.
   - Computes quote depth by counting leading `>` tokens (ignoring optional whitespace between `>`).
   - High-confidence EN & ZH legal disclaimer paragraph detector (only inside `boundary..<lines.count`).
   - Mobile footer detector (`Sent from my iPhone`, `Sent from my iPad`, `Sent from Outlook for iOS/Android`, `Get Outlook for iOS`, `发自我的 iPhone`, `发自网易邮箱大师`, `发自QQ邮箱` etc.).
   - Blank-line collapser inside quoted tail (`3+` consecutive blank lines → `1`).
   - `demoSampleThreadReply(localeCode:)` providing realistic noisy reply text with deep quotes, disclaimer, mobile footer, and blank lines for `--demo` verification.
3. **L10n (`ComposeQuoteCleanerL10n.swift`)**:
   - Complete EN and ZH-Hans tables covering button label/help, popover header, option toggles, depth picker, empty/clean state, finding kind titles, preview summary, omission marker text, Apply/Undo/Demo buttons.
4. **UI (`ComposeQuoteCleanerPopoverView.swift`)**:
   - `ComposeQuoteCleanerButton`: compact toolbar pill styled identically to sibling Compose footer pills (`PlumeMetrics.roundedShape`, `PlumePressButtonStyle`, single-line `.fixedSize()`), displaying subtle warning/primary badge count when clutter is detected.
   - 380pt popover with: option toggles + max depth segmented picker (`1` / `2` / `3`), savings KPI strip (`X lines · Y chars`), scrollable compact list of removable findings with kind badges + line range + truncated preview, **Apply Cleanup**, **Undo Last Cleanup** (only enabled while `snapshot.after == store.composeState.body`), and `--demo` **Load Sample Thread** link when no quote clutter is present.
5. **Wiring (`ComposeWindowView+Toolbar.swift`)**:
   - Mount `ComposeQuoteCleanerButton(store: store, onMutated: { draftSaved = false; scheduleDraftAutosave() })` inside `footerToolbarRow(tier:)` right next to `ComposeMailMergeButton` (respecting compact tier so 660px footer never overflows or wraps).

## Acceptance Criteria & Tests
- `ComposeQuoteCleanerTests.swift`:
  - User's freshly typed text above quote boundary is preserved byte-for-byte even if it contains disclaimer-like words or blank lines.
  - Deep quote trimming accurately handles `maxQuoteDepth = 1`, `2`, and `3`, with and without omission marker.
  - Strips EN and ZH confidentiality disclaimers inside quoted tail only.
  - Strips EN and ZH mobile footers inside quoted tail only.
  - Collapses `>= 3` blank lines in quoted tail to `1`.
  - No-op cleanly when there is no quote boundary (`hasQuoteBoundary == false`, `hasChanges == false`).
  - `demoSampleThreadReply` produces non-empty findings across multiple kinds.
  - `ComposeQuoteCleanerL10n` 100% EN/ZH-Hans key and placeholder parity.
- File size redlines pass (`bash scripts/check-file-lines.sh`).
- Build passes (`swift build --package-path apple --build-tests --disable-index-store`) and targeted `ComposeQuoteCleanerTests` pass.
