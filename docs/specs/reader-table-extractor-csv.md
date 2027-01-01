# Reader Table Extractor & CSV Export Studio

## Problem Statement

Power users frequently receive financial summaries, SaaS billing breakdowns, cloud usage reports, order confirmations, and KPI digests whose structured data is trapped inside messy email HTML `<table>` elements (or Markdown pipe tables). Copy-pasting these tables into Excel, Numbers, Google Sheets, or Notion routinely corrupts column alignment, merges headers, or pulls in invisible tracking/layout markup. Plume Mail currently has no built-in way to detect, inspect, sort, summarize, or cleanly export tabular data from an email.

## Solution

Add a zero-dependency, pure-Swift **Email Table Extractor & Export Studio** integrated into the message detail reader:

1. **Deterministic Table Detection (`PlumeModels/EmailTableExtractor.swift`)**:
   - Parse HTML `<table>` elements from `effectiveHtml` (`<thead>`, `<tbody>`, `<tfoot>`, `<th>`, `<td>`, nested inline tags stripped, `<script>`/`<style>` ignored, HTML entity decoding for named & numeric entities).
   - Expand `colspan` and `rowspan` attributes (bounded to safe caps, e.g., max 64 columns × 500 rows) into rectangular grids.
   - Reject non-data layout/spacer tables (e.g., `role="presentation"`, single-column or 1×1 wrapper tables, tables that only contain nested tables with no direct leaf text, or fewer than 2 rows / 2 columns of actual data).
   - Also detect Markdown pipe tables in plain-text bodies when no HTML tables are present (or in addition to distinct HTML tables).
   - Infer per-column types (`text`, `number`, `currency`, `percent`, `date`) and compute numeric column summary statistics (`count`, `sum`, `average`, `min`, `max`) while safely handling commas, `$`/`¥`/`€`/`£` prefixes, and `%` suffixes.
2. **Safe Serializers & Demo Data (`PlumeModels/EmailTableExport.swift`)**:
   - RFC 4180 CSV export with optional **Excel/Sheets formula-injection neutralization** (prefix cells starting with `=`, `+`, `-`, `@`, tab, or CR with `'` when enabled, defaulting to ON).
   - TSV export (ready for direct paste into spreadsheets).
   - Clean GitHub-Flavored Markdown pipe table export (with escaped `|` and column alignment markers for numeric columns).
   - JSON array-of-objects export (using header keys, disambiguating duplicate or blank headers cleanly).
   - `EmailTableDemoData` providing realistic bilingual SaaS billing / cloud usage HTML table fixtures for `--demo` messages so the feature is immediately visible and interactive without live accounts (following the same pattern as `ReaderOutlineDemoData`).
3. **EN/ZH Localization (`PlumeModels/EmailTableExtractorL10n.swift`)**:
   - Complete 100% key and format-placeholder parity across English (`en`) and Simplified Chinese (`zh-Hans`).
4. **Atelier Reader Strip & Interactive Sheet (`PlumeApp/Views/`)**:
   - `MessageDetailView+TableExtractor.swift`: compact pill capsule (`Tables (N)`) rendered cleanly right below `readerOutlineStrip` inside `MessageDetailView.swift` (minimal ~6-line hook keeping `MessageDetailView.swift` ~626 lines, well under 800).
   - `EmailTableExtractorSheetView.swift`: 780×560 native Atelier sheet with:
     - Table selector segmented/chip bar when an email contains multiple tables (showing row × col count).
     - Live row search filter and clickable sortable column headers (ascending / descending / original order; numeric-aware sort).
     - Horizontal + vertical scrollable data grid styled with `PlumeMetrics`, `PlumeTypography`, and `plumePalette` (Light & Dark modes, `accessibilityReduceMotion` respected).
     - Numeric summary footer strip showing Sum / Avg / Min / Max for numeric columns in the filtered view.
     - Formula-injection safety toggle for CSV exports.
     - One-click **Copy CSV**, **Copy TSV**, **Copy Markdown**, **Copy JSON** with copied confirmation feedback, and **Save `.csv`** via `NSSavePanel`.

## Non-Goals

- No third-party Swift packages or JavaScript DOM evaluation (`allowsContentJavaScript` stays `false`).
- No Rust backend or SQLite schema changes required.
- No Excel `.xlsx` binary writer in this ticket (CSV/TSV/Markdown/JSON cover spreadsheet workflows cleanly).

## Verification Plan

- Unit tests in `EmailTableExtractorTests.swift`: HTML table parsing, `colspan`/`rowspan` expansion, HTML entity decoding, layout/spacer table rejection, Markdown pipe table detection, numeric type inference & `sum`/`avg`/`min`/`max` stats, numeric vs lexicographic sorting, CSV escaping & formula-injection guard, TSV/Markdown/JSON export, demo fixture validity, and 100% EN/ZH localization parity.
- File-size redline check via `bash scripts/check-file-lines.sh`.
- Swift build + targeted `EmailTableExtractorTests`.
- Post-merge UI QA in `--demo --view unified_inbox` across Light/Dark & EN/ZH-Hans opening the Tables pill and sheet.
