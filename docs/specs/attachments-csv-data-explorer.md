# Attachments Hub CSV / TSV Safe Data Explorer & Formula Shield

## Problem Statement

Business, finance, ops, and engineering users receive `.csv` and `.tsv` email attachments every day (vendor ledgers, billing exports, user lists, reports, logs). While Plume Mail already provides native zero-dependency safe inspectors for PDF metadata (`PdfPrivacyInspectorSheetView`), ZIP archives (`ZipArchiveInspectorSheetView`), and Image EXIF (`ImageMetadataInspectorSheetView`), as well as HTML body table extraction, users have no safe way to inspect `.csv`/`.tsv` attachments inside the app. Opening untrusted CSV files directly in Excel or Numbers also exposes users to silent **spreadsheet formula injection** (`=CMD|...`, `=HYPERLINK(...)`, `+`, `-`, `@` payloads).

## Solution

Add a pure-Swift, zero-dependency **CSV / TSV Safe Data Explorer & Formula Shield** mounted in `AttachmentsHubView+Detail.swift` alongside the existing PDF/ZIP/Image inspector pills:

1. **RFC 4180 Parser & Delimiter Auto-Detection (`CsvDataExplorerEngine.swift`)**:
   - Handles UTF-8 (with optional UTF-8 BOM stripping), fallback Latin-1/Windows-1252 decoding flag, quoted fields with escaped `""`, and embedded newlines inside quotes.
   - Auto-detects delimiter across `,` (comma), `\t` (tab), and `;` (semicolon), with manual override in the UI.
   - Enforces safe guardrails: 16 MiB max input size and 5,000 parsed data-row preview cap (`isTruncated: Bool`) so huge exports never freeze the UI.
2. **OWASP Spreadsheet Formula-Injection Shield**:
   - Scans every cell for dangerous leading triggers (`=`, `+`, `-`, `@`, `\t`, `\r`, or trimmed leading formula chars), explicitly allowing legitimate numeric literals (e.g. `-42.50`, `+12`) while flagging payloads like `-1+1`, `=CMD|' /C calc'!A0`, or `@SUM(1+1)`.
   - Assigns each finding exact coordinates (`rowIndex`, `columnIndex`, `columnHeader`, A1-style `cellRef` like `C4`), severity (`warning` / `highRisk`), reason, and redacted/preview snippet, rolling up to an overall verdict (`safe` / `caution` / `highRisk`).
3. **Column Schema & Statistics Profiler**:
   - Infers each column's dominant type (`number`, `currency`, `date`, `email`, `url`, `boolean`, `text`), empty/null count, unique count, and for numeric/currency columns computes `min`, `max`, `sum`, and `avg`.
4. **Native macOS Explorer Sheet (`CsvDataExplorerSheetView.swift`, 840×580)**:
   - Mirrors `ZipArchiveInspectorSheetView`'s Plume Atelier layout and loading flow (`store.client.downloadAttachment(messageId:partId:)` with safe `--demo` fallback via `CsvDataExplorerEngine.makeDemoCsv()` + `isDemoSample` banner).
   - KPI & security verdict strip (rows, columns, delimiter, encoding, formula findings count).
   - Segmented tabs: **Data Grid** (instant search, clickable numeric/locale sort, column visibility menu), **Column Profile** (schema cards & numeric summary), and **Formula Audit** (flagged cell table with jump/copy).
   - Export bar: **Export Safe CSV** (OWASP single-quote neutralization for formula-trigger cells via `NSSavePanel`), **Export TSV**, **Export JSON**, and **Copy Markdown Table** (`NSPasteboard`).
5. **100% EN/ZH Localization Parity**: Self-contained `CsvDataExplorerL10n.swift` with unit-tested key and placeholder parity.

## User Stories

1. As a finance or ops user, I want to click **Inspect CSV** on any `.csv`/`.tsv` attachment in Attachments Hub to preview, search, and sort rows instantly without opening Excel or Numbers.
2. As a security-conscious user, I want Plume Mail to scan incoming CSV/TSV attachments for spreadsheet formula injection before I open them externally and let me export a neutralized safe CSV with one click.
3. As an analyst, I want a Column Profile tab showing inferred data types, empty rates, unique counts, and min/max/sum/avg for numeric and currency columns.
4. As a developer or PM, I want to copy a filtered table as Markdown or export clean JSON/TSV directly from the explorer.
5. As a reviewer running `--demo`, I want a realistic sample CSV dataset (with legitimate negative refunds plus suspicious formula-injection cells) ready to inspect immediately.

## Implementation Decisions

- **Pure Models (`CsvDataExplorerModels.swift`)**: `CsvDelimiter`, `CsvColumnType`, `CsvRiskSeverity`, `CsvFormulaFinding`, `CsvColumnProfile`, `CsvExplorationReport`, `CsvExplorerTab`, `CsvExportFormat`.
- **Pure Engine (`CsvDataExplorerEngine.swift`)**:
  - `isCsvAttachment(filename:contentType:) -> Bool` (matches `.csv`, `.tsv`, `text/csv`, `text/tab-separated-values`, `application/csv`).
  - `detectDelimiter(in:) -> CsvDelimiter`.
  - `inspect(data:filename:delimiterOverride:isDemoSample:) -> CsvExplorationReport?` (handles BOM, RFC 4180 state machine, 16 MiB guard, 5,000-row cap).
  - `isPotentialFormulaInjection(_ value: String) -> CsvRiskSeverity?` (safe allowlist for pure signed numeric literals like `-42.5`, `+3.14`, `-$10.00`).
  - `neutralizeCell(_ value: String) -> String` (prefixes dangerous formula cells with `'`).
  - Exporters: `exportSafeCsv(report:rows:)`, `exportTsv(report:rows:)`, `exportJson(report:rows:)`, `exportMarkdownTable(report:rows:maxRows:)`.
  - `makeDemoCsv() -> Data` (deterministic SaaS vendor ledger with negative refund row and 2 formula-injection test cells).
- **Minimal Host Integration (`AttachmentsHubView+Detail.swift`, currently 699 lines)**:
  - Add `@State private var csvExplorerTarget: IndexedAttachmentItem?`, `.sheet(item: $csvExplorerTarget)`, and the `tablecells` pill button right after the Image Metadata pill (keeping the file around ~720 lines, strictly ≤ 800).
- **No Rust / RPC / Dependency Changes**: Reuses existing `store.client.downloadAttachment(messageId:partId:)`.

## Testing Decisions

- **Unit Tests (`CsvDataExplorerTests.swift`)**:
  - RFC 4180 parsing: UTF-8 BOM, quoted commas, escaped `""`, embedded multiline fields, ragged rows normalized cleanly.
  - Delimiter auto-detection for comma, tab, and semicolon.
  - Formula-injection shield: flags `=CMD|...`, `=HYPERLINK(...)`, `@SUM(1+1)`, `+1+1`, `-2+3`, while NOT flagging legitimate `-42.5`, `+100`, or `-$19.99`.
  - Neutralization escapes dangerous cells with leading `'` and properly quotes RFC 4180 output.
  - Column profiler type inference (`number`, `currency`, `date`, `email`, `url`, `boolean`, `text`), empty/unique counts, and numeric `min`/`max`/`sum`/`avg`.
  - Markdown/JSON/TSV export correctness and row truncation flag.
  - `CsvDataExplorerL10n` 100% EN/ZH key and format-placeholder parity.
- **Visual QA**: Verify in `--demo --view unified_inbox` (Light/Dark, EN/ZH-Hans) opening Attachments Hub and inspecting a `.csv`/`.tsv` attachment sheet.

## Out of Scope

- Binary `.xlsx` / `.numbers` workbook parsing (focused strictly on plain-text RFC 4180 `.csv` / `.tsv` attachments).
- Modifying Rust backend crates or adding third-party Swift dependencies.
- Editing and re-uploading modified CSVs back to the IMAP/Gmail server.
