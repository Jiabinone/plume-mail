# Attachments Hub: Receipt & Invoice Expense Ledger + Reimbursement Exporter

## Problem Statement

Heavy email users (founders, freelancers, engineers, and finance/ops leads) collect dozens of SaaS invoices, flight receipts, and cloud bills in `AttachmentsHubView` every month. While Plume Mail already indexes PDF receipts and supports raw batch file saving, preparing monthly expense reports still requires manually typing each vendor, date, currency, and amount into a spreadsheet and renaming generic `receipt.pdf` / `invoice.pdf` files into accounting-ready filenames (`YYYY-MM-DD_Vendor_Amount.pdf`).

## Solution

Add a deterministic, 100% local **Receipt & Invoice Expense Ledger** launched directly from `AttachmentsHubView`:
- **Deterministic Receipt Ledger Engine (`PlumeModels/ReceiptExpenseLedgerEngine.swift`)**:
  - Filters receipt/invoice candidates from `[IndexedAttachmentItem]` (matching `.pdfReceipt` or EN/ZH invoice/receipt/bill/statement keywords such as `invoice`, `receipt`, `bill`, `statement`, `发票`, `账单`, `收据`, `报销`).
  - Extracts structured ledger entries locally in <1ms: **Vendor** (normalized sender display name or domain brand), **Date** (`YYYY-MM-DD`), **Currency & Amount** (parses `$`, `USD`, `¥`/`￥`, `CNY`/`RMB`, `€`/`EUR`, `£`/`GBP`, `HK$`/`HKD`, `JPY` from subject/filename with comma-decimal support, or marks `nil` for quick inline user entry), and **Expense Category** (`Cloud & SaaS`, `Travel & Transport`, `Dining & Office`, `Utilities & Telecom`, `Other`).
  - Persists per-attachment user overrides (edited amount, currency, category, included-in-export flag) in `UserDefaults` (isolated in `--demo` mode so real preferences stay untouched).
  - Computes **Period Filtering** (`All`, `This Month`, `Last Month`, `This Quarter`, `This Year`) and **Multi-Currency Totals** (grouped deterministically by currency code, e.g., `$188.00 · ¥1,280.00`).
  - Generates:
    1. **RFC 4180 CSV** (with proper quoting, formula-injection neutralization for leading `=`, `+`, `-`, `@` in text cells, and UTF-8 BOM for Excel/Numbers).
    2. **Clean Markdown Expense Table** (1-click Copy to Clipboard for Notion, Slack, or email).
    3. **Standardized Safe Filenames** (`YYYY-MM-DD_Vendor_AmountCurrency.ext`, sanitized against path traversal and deduplicated case-insensitively for APFS) for exporting a complete **Reimbursement Bundle** (`expense-ledger.csv` + standardized renamed PDFs in a chosen folder).
- **Expense Ledger Sheet UI (`PlumeApp/Views/ReceiptExpenseLedgerSheetView.swift`)**:
  - Opened from a compact **Expense Ledger (票据台账)** button in `AttachmentsHubView.swift`'s header.
  - Shows period filter pills, multi-currency total KPI chips, selectable ledger table with inline editable amount/currency/category controls, **Copy Markdown**, **Export CSV…**, and **Export Bundle (CSV + Renamed PDFs)…** with live progress, cancellation, and **Reveal in Finder**.

## User Stories

1. As a founder or freelancer preparing monthly expenses, I want to open **Expense Ledger** inside Attachments Hub and immediately see all detected receipts/invoices with vendor, date, category, and extracted amounts grouped by currency.
2. As a user whose receipt subject didn't include the dollar amount, I want to click the amount/currency/category inline to fill or correct it and have my edits remembered across sessions.
3. As a user reporting expenses in Notion or Slack, I want to click **Copy Markdown** to copy a clean formatted expense table with totals.
4. As a user submitting reimbursements to finance, I want to click **Export Bundle…** to pick a folder and export both `expense-ledger.csv` and cleanly renamed PDFs (`2026-12-15_Stripe_29.00USD.pdf`) in one operation, with **Reveal in Finder** when done.
5. As a security-conscious user, I want CSV text fields protected against spreadsheet formula injection and exported filenames strictly sanitized against path traversal.

## Implementation Decisions

- **Pure Engine (`apple/Sources/PlumeModels/ReceiptExpenseLedgerEngine.swift`)**:
  - Define `ExpenseCategory` (`cloudSaas`, `travelTransport`, `diningOffice`, `utilitiesTelecom`, `other`), `ExpenseLedgerPeriod` (`all`, `thisMonth`, `lastMonth`, `thisQuarter`, `thisYear`), `ReceiptLedgerOverride`, `ReceiptLedgerEntry`, `CurrencyTotal`, and `ReceiptLedgerSummary`.
  - Implement pure `buildEntries(from items: [IndexedAttachmentItem], overrides: [String: ReceiptLedgerOverride], calendar: Calendar) -> [ReceiptLedgerEntry]`.
  - Implement pure `filterEntries(_ entries: [ReceiptLedgerEntry], period: ExpenseLedgerPeriod, category: ExpenseCategory?, referenceDate: Date, calendar: Calendar) -> [ReceiptLedgerEntry]`.
  - Implement pure `summarize(_ entries: [ReceiptLedgerEntry]) -> ReceiptLedgerSummary` (included count, total count, parsed count, currency totals sorted by code).
  - Implement pure `renderCSV(_ entries: [ReceiptLedgerEntry], includeUTF8BOM: Bool = true) -> String` (RFC 4180 + CSV formula-injection neutralization).
  - Implement pure `renderMarkdown(_ entries: [ReceiptLedgerEntry], localeCode: String) -> String`.
  - Implement pure `standardizedExportFilename(for entry: ReceiptLedgerEntry, existingLowercased: inout Set<String>) -> String` (sanitized `YYYY-MM-DD_Vendor_AmountCUR.ext` with APFS case-insensitive deduplication).
  - Implement `ReceiptLedgerOverrideStore` backed by injectable `UserDefaults` (never writing `.standard` in `--demo`).
- **Self-Contained L10n (`apple/Sources/PlumeModels/ReceiptExpenseLedgerL10n.swift`)**:
  - 100% EN/ZH key and format-placeholder parity without modifying `Localizable.strings`.
- **UI & Export Flow (`ReceiptExpenseLedgerSheetView.swift`, `AttachmentsHubView.swift`)**:
  - Add a compact **Expense Ledger** button in `AttachmentsHubView.swift`'s `hubHeader` opening `ReceiptExpenseLedgerSheetView` as a `.sheet`.
  - Support exporting CSV via `NSSavePanel`, copying Markdown to `NSPasteboard`, and exporting a Reimbursement Bundle (CSV + downloaded/renamed attachments via `store.client.downloadAttachment`) into a user-selected `NSOpenPanel` folder with cancellable `Task`, progress indicator, and `NSWorkspace.shared.activateFileViewerSelecting(...)`.

## Testing Decisions

- **Swift Unit Tests (`apple/Tests/PlumeModelsTests/ReceiptExpenseLedgerTests.swift`)**:
  - Receipt candidate detection (`.pdfReceipt` and EN/ZH keywords vs. non-receipt slides/photos).
  - Currency & amount extraction across `$`, `USD`, `¥`, `CNY`, `€`, `£`, `HK$`, comma-separated thousands, and unparsed fallback.
  - Vendor extraction & expense category classification.
  - Period filtering (`thisMonth`, `lastMonth`, `thisQuarter`, `thisYear`) and multi-currency summary aggregation.
  - CSV RFC 4180 quoting, formula-injection neutralization (`=CMD`, `+1`, `-2`, `@SUM`), and Markdown table rendering.
  - Standardized filename sanitization against path traversal (`../../evil.pdf`, `/`, `:`) and case-insensitive collision resolution.
  - Override store persistence with ephemeral `UserDefaults` + `--demo` isolation, and 100% EN/ZH `ReceiptExpenseLedgerL10n` key & placeholder parity.
- **Visual QA**: Zero-Hijack Peekaboo capture of `--view attachments` (header + Expense Ledger sheet) in `--demo` across Light/Dark × EN/ZH scored with `decision-gate` (`ui-qa`).

## Out of Scope

- Cloud OCR or PDF binary text parsing (all extraction is deterministic from indexed attachment metadata + instant inline user verification).
- Modifying Rust backend RPCs or `AttachmentsHubView+Detail.swift`.
