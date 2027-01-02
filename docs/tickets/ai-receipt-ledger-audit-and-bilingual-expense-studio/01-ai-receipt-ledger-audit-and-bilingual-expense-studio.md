# Ticket: Receipt & Expense Ledger AI Multi-Currency Auditor & Bilingual Reimbursement Studio

- **ID**: `ai-receipt-ledger-audit-and-bilingual-expense-studio-01`
- **Spec**: `docs/specs/ai-receipt-ledger-audit-and-bilingual-expense-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Fast-Dev Zero-Compile Contract (MANDATORY)
- **DO NOT** write any unit tests or test files.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- **DO** ensure Swift 6 concurrency safety (`Sendable`), strict module boundary imports (`PlumeReaderKit` imports only `Foundation` & `PlumeModels`; `PlumeReaderUI` imports only `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit`, `SwiftUI`, `AppKit`), exact symbol usage, EN/ZH L10n parity, and **every owned file <= 800 lines** (verify via `wc -l`).
- **NEVER** touch `RenewalRadarSheetView.swift` or any `RenewalAiStudio*` files.
- **NEVER** write any real API key anywhere.

## Owned Paths (Strict — Do Not Touch Other Files)
1. `apple/Sources/PlumeReaderKit/ReceiptLedgerAiModels.swift` (NEW)
2. `apple/Sources/PlumeReaderKit/ReceiptLedgerAiEngine.swift` (NEW)
3. `apple/Sources/PlumeReaderKit/ReceiptLedgerAiL10n.swift` (NEW)
4. `apple/Sources/PlumeReaderUI/Views/ReceiptExpenseLedgerSheetView.swift` (MODIFY)
5. `apple/Sources/PlumeReaderUI/Views/ReceiptExpenseLedgerSheetView+AiAudit.swift` (NEW)
6. `apple/Sources/PlumeReaderUI/Views/ReceiptLedgerAiAuditDrawerView.swift` (NEW)
7. `apple/Sources/PlumeReaderUI/Views/ReceiptLedgerAiReimbursementSheetView.swift` (NEW)

## Implementation Steps

### Step 1: Pure Swift Models & L10n in `PlumeReaderKit`
Create `ReceiptLedgerAiModels.swift` (`public`, `Codable`, `Sendable`, `Equatable`, `Hashable`):
- `ReceiptAiAnomalySeverity`: `warning`, `attention`, `info`.
- `ReceiptAiAnomalyKind`: `possibleDuplicate`, `missingAmount`, `currencyMismatch`, `taxDocCheck`, `policyNote`.
- `ReceiptAiAnomaly`: `id`, `entryId: String?`, `kind`, `severity`, `title`, `detail`, `recommendedAction`.
- `ReceiptAiCategorySuggestion`: `id` (`entryId`), `entryId`, `vendor`, `currentCategory: ExpenseCategory`, `suggestedCategory: ExpenseCategory`, `reason`.
- `ReceiptAiTranslatedItem`: `id` (`entryId`), `entryId`, `vendor`, `originalSubject`, `localizedDescription`, `formattedAmount`, `category: ExpenseCategory`.
- `ReceiptLedgerAiAuditReport`: `targetLanguageCode`, `readinessScore: Int` (0...100), `executiveSummary`, `taxReadinessNote`, `anomalies: [ReceiptAiAnomaly]`, `categorySuggestions: [ReceiptAiCategorySuggestion]`, `translatedItems: [ReceiptAiTranslatedItem]`, `generatedAtTs: Int64`, `isHeuristicFallback: Bool`.
- `ReceiptReimbursementPurpose`: `financeReimbursement`, `clientPassThrough`, `accountantTaxPack` (`CaseIterable`, `Identifiable`).
- `ReceiptReimbursementTone`: `formal`, `concise`, `friendly` (`CaseIterable`, `Identifiable`).
- `ReceiptNumericGuardItem`: `id`, `label`, `expectedValue`, `isPreserved: Bool`.
- `ReceiptReimbursementDraft`: `purpose`, `tone`, `targetLanguage`, `recipientEmail`, `projectCode`, `subject`, `body`, `backTranslationSubject`, `backTranslationBody`, `numericChecks: [ReceiptNumericGuardItem]`.

Create `ReceiptLedgerAiL10n.swift`:
- `public enum ReceiptLedgerAiL10n` with `string(_ key: String, localeCode: String) -> String` and `format(_ key: String, localeCode: String, _ args: CVarArg...) -> String`.
- Symmetrical EN and ZH-Hans dictionaries covering every UI string, anomaly kind, purpose, tone, numeric guard status, button label, and exported Markdown heading.

### Step 2: Engine in `PlumeReaderKit/ReceiptLedgerAiEngine.swift`
Implement pure static helpers (`public enum ReceiptLedgerAiEngine`):
- `cacheKey(period:category:targetLanguage:entries:) -> String`: deterministic key `receipt_ledger_ai:<period>:<cat>:<lang>:<fingerprint>` incorporating entry IDs, amounts, currencies, categories, and inclusion flags.
- `buildCompactLedgerDigest(entries:summary:maxItems:) -> String`: serializes up to 40 included entries (`entryId`, `dateString`, `vendor`, `subject`, `filename`, `effectiveCurrency`, `amount`, `category.rawValue`) plus multi-currency totals for compact LLM consumption.
- `buildAuditPrompt(entries:summary:targetLanguage:) -> String` and `parseAuditResponse(_ rawText: String, entries: [ReceiptLedgerEntry], targetLanguage: TranslationTargetLanguage) -> ReceiptLedgerAiAuditReport?`: tolerant JSON parser stripping fences, validating `ExpenseCategory` raw values, filtering out no-op category suggestions (`suggestedCategory == currentCategory`).
- `heuristicAuditReport(entries:summary:targetLanguage:localeCode:) -> ReceiptLedgerAiAuditReport`: deterministic local duplicate detector (same normalized vendor + matching amount within 3 days), missing-amount detector (`amount == nil`), and basic keyword-based category improvement suggestions so AI-disabled and parse-fallback states remain immediately actionable.
- `buildReimbursementPrompt(entries:summary:auditReport:purpose:tone:targetLanguage:nativeLanguage:recipientName:projectCode:) -> String` and `parseReimbursementResponse(...)`: single structured JSON response yielding `subject`, `body`, `back_translation_subject`, `back_translation_body`.
- `verifyNumericFidelity(summary: ReceiptLedgerSummary, entries: [ReceiptLedgerEntry], draftText: String) -> [ReceiptNumericGuardItem]`: verifies every `CurrencyTotal` amount (both formatted and comma-stripped numeric value) and included receipt count appear accurately in `draftText`.
- `exportBilingualExpenseMemoMarkdown(entries:summary:auditReport:localeCode:) -> String`: generates a clean accounting-ready bilingual Markdown memo.
- `demoAuditReport(entries:summary:targetLanguage:localeCode:)` and `demoReimbursementDraft(...)`: rich offline `--demo` outputs reflecting the real filtered entries in `ReceiptExpenseLedgerSheetView`.

### Step 3: Wire `ReceiptExpenseLedgerSheetView.swift` + `+AiAudit.swift`
**CRITICAL LINE-COUNT RULE**: `ReceiptExpenseLedgerSheetView.swift` is 730 lines; keep all modifications compact (~35–45 lines net, strictly **<= 785 lines**).
1. Change only the few needed properties/helpers in `ReceiptExpenseLedgerSheetView.swift` from `private` to `internal` (`localeCode`, `isDemoActive`, `overrideStore`, `overrides`, `filteredEntries`, `includedFilteredEntries`, `summary`, `selectedPeriod`, `selectedCategory`, `feedbackMessage`, `feedbackIsError`, `isExportingBundle`).
2. Add lightweight `@State` properties in `ReceiptExpenseLedgerSheetView.swift`:
   - `showAiAuditDrawer: Bool = false`
   - `aiTargetLanguage: TranslationTargetLanguage` (initialized from `store.effectiveLocaleCode`)
   - `aiAuditReport: ReceiptLedgerAiAuditReport? = nil`
   - `isRunningAiAudit: Bool = false`
   - `aiAuditError: String? = nil`
   - `aiAuditTask: Task<Void, Never>? = nil`
   - `showAiReimbursementSheet: Bool = false`
3. Add a compact **AI Audit** button in `headerBar` (next to Renewal Radar button, disabled while `filteredEntries.isEmpty || isExportingBundle`), mount `ReceiptLedgerAiAuditDrawerView` between `controlsAndSummaryBar` and `ledgerContent` when `showAiAuditDrawer` is true, cancel `aiAuditTask` in `.onDisappear`, and attach `.sheet(isPresented: $showAiReimbursementSheet)` presenting `ReceiptLedgerAiReimbursementSheetView`.
4. Implement all AI logic in `ReceiptExpenseLedgerSheetView+AiAudit.swift`:
   - `runAiLedgerAudit(forceRefresh: Bool)`: checks `translation.cache_get`, handles `--demo` and AI-disabled heuristic fallback cleanly, calls `store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: aiTargetLanguage.rawValue)` (falling back to `aiTranslateText` when no message anchor exists), parses JSON, caches via `translation.cache_set`.
   - `applyAiCategorySuggestion(_ suggestion: ReceiptAiCategorySuggestion)` and `applyAllAiCategorySuggestions()`: updates `overrides[entryId].category = suggestion.suggestedCategory`, persists via `overrideStore.save(overrides)`, removes the applied suggestion from `aiAuditReport.categorySuggestions`, and sets `feedbackMessage`.
   - `copyBilingualExpenseMemo()`.

### Step 4: Drawer & Reimbursement Studio Views in `PlumeReaderUI`
- `ReceiptLedgerAiAuditDrawerView.swift`:
  - Compact collapsible Atelier drawer (max height ~260pt with internal `ScrollView`) displaying:
    - Top bar: Audit Readiness score pill, 7-language reporting picker (`TranslationTargetLanguage`), Refresh button, Copy Bilingual Memo button, **Draft Reimbursement** primary CTA, and close button.
    - Executive summary + Tax readiness note + AI-disabled CTA (`store.selectedSettingsTab = .ai`) when `isHeuristicFallback && !isDemoActive`.
    - **Anomalies & Policy Flags** cards with severity icon/tint.
    - **AI Category Suggestions** rows with `current → suggested` pill + one-click **Apply** button (plus **Apply All** button when >1 suggestion exists).
    - **Bilingual Normalized Line Items** compact list showing vendor, localized description, and monospaced amount.
- `ReceiptLedgerAiReimbursementSheetView.swift`:
  - Dedicated 820×580 Atelier sheet:
    - Left column (265pt): Purpose picker (`financeReimbursement`, `clientPassThrough`, `accountantTaxPack`), Recipient Language picker (`TranslationTargetLanguage.allCases`), Tone picker (`formal`, `concise`, `friendly`), optional Recipient Email and Project/Cost-Center fields, included multi-currency totals recap, and **Generate Bilingual Claim** primary button.
    - Right column: Editable **Target-Language Email** (subject + body), side-by-side/stacked **Native Back-Translation Verification** card, and **Multi-Currency Numeric Fidelity Guard** badge strip.
    - Footer: **Copy Email**, **Copy Bilingual Memo**, and **Open in Compose** (calls `store.prepareNewCompose()`, sets `store.composeState.to`, `subject`, `body` via `ComposeSignatureHelper.applyInitialSignature`, sets `store.composeState.suggestedTranslateLanguage = draft.targetLanguage`, and dismisses).

## Verification Checklist (No Build / No Tests)
- Run `wc -l` on all 7 owned files and confirm every file is **<= 800 lines** (`ReceiptExpenseLedgerSheetView.swift` <= 785 lines).
- Confirm 100% EN / ZH-Hans key parity in `ReceiptLedgerAiL10n.swift`.
- Confirm zero overlap with `RenewalRadarSheetView.swift` or `RenewalAiStudio*` files.
- Confirm zero real API keys, zero stub buttons, and full `--demo` coverage.
