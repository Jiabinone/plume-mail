# Ticket 01: Attachments Hub Receipt & Invoice Expense Ledger + Reimbursement Exporter

- **ID**: `attachments-receipt-expense-ledger-01`
- **Spec**: `docs/specs/attachments-receipt-expense-ledger.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Goal

Add a deterministic, privacy-preserving **Receipt & Invoice Expense Ledger** sheet to `AttachmentsHubView` that extracts vendor, date, currency, amount, and category from indexed receipts, lets users verify/edit amounts inline, and exports RFC 4180 CSV, Markdown tables, or a complete reimbursement folder (`expense-ledger.csv` + `YYYY-MM-DD_Vendor_AmountCUR.pdf`).

## Owned Paths (Strictly Scoped)

- `apple/Sources/PlumeModels/ReceiptExpenseLedgerEngine.swift` (new)
- `apple/Sources/PlumeModels/ReceiptExpenseLedgerL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/ReceiptExpenseLedgerSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/AttachmentsHubView.swift` (edit — keep ≤ 560 lines)
- `apple/Tests/PlumeModelsTests/ReceiptExpenseLedgerTests.swift` (new)
- `docs/specs/attachments-receipt-expense-ledger.md`
- `docs/tickets/attachments-receipt-expense-ledger/01-attachments-receipt-expense-ledger.md`

## Implementation Checklist

1. **Pure Engine (`ReceiptExpenseLedgerEngine.swift`)**:
   - Define `ExpenseCategory`, `ExpenseLedgerPeriod`, `ReceiptLedgerOverride`, `ReceiptLedgerEntry`, `CurrencyTotal`, and `ReceiptLedgerSummary`.
   - Implement candidate filtering, vendor/date/currency/amount/category extraction, period & category filtering, and multi-currency summary calculation.
   - Implement `renderCSV` (RFC 4180 + formula-injection neutralization + UTF-8 BOM), `renderMarkdown`, and `standardizedExportFilename` (path-traversal safe + APFS case-insensitive deduplication).
   - Implement `ReceiptLedgerOverrideStore` with injectable `UserDefaults` and `--demo` in-memory isolation.
2. **Localization (`ReceiptExpenseLedgerL10n.swift`)**:
   - Self-contained EN/ZH localization helper with 100% key and format-placeholder parity.
3. **Ledger Sheet & Attachments Hub Trigger (`ReceiptExpenseLedgerSheetView.swift`, `AttachmentsHubView.swift`)**:
   - Add a compact **Expense Ledger** pill button in `AttachmentsHubView.swift`'s `hubHeader` that presents `ReceiptExpenseLedgerSheetView`.
   - Build `ReceiptExpenseLedgerSheetView` with period filter pills, multi-currency totals strip, editable rows (include checkbox, vendor/date, category menu, currency + amount inline editing), **Copy Markdown**, **Export CSV…**, and **Export Bundle…** (downloads uncached files via `store.client.downloadAttachment`, writes CSV + standardized PDFs, supports cancellation, and offers **Reveal in Finder**).
4. **Unit Tests (`ReceiptExpenseLedgerTests.swift`)**:
   - Test candidate detection, multi-currency amount parsing, category heuristics, period filtering, multi-currency totals, CSV quoting & formula-injection defense, Markdown output, safe filename deduplication, override persistence, and EN/ZH L10n parity.

## Verification

- `swift test --package-path apple --disable-xctest --filter ReceiptExpenseLedgerTests`
- `bash scripts/check-file-lines.sh`
- `bash scripts/build-macos-app.sh --fast --install`
- Zero-Hijack Peekaboo visual QA on `--view attachments` in `--demo` across Light/Dark × EN/ZH + `decision-gate` (`ui-qa`).
