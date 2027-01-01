# Ticket 01: Reader Table Extractor & CSV Export Studio (`reader-table-extractor-csv-01`)

## Goal
Ship an end-to-end, zero-dependency email table extractor and export studio allowing users to inspect, search, sort, summarize, and export HTML and Markdown tables embedded in emails directly from `MessageDetailView`.

## Owned Paths
- `apple/Sources/PlumeModels/EmailTableExtractor.swift`
- `apple/Sources/PlumeModels/EmailTableExport.swift`
- `apple/Sources/PlumeModels/EmailTableExtractorL10n.swift`
- `apple/Sources/PlumeApp/Views/EmailTableExtractorSheetView.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView+TableExtractor.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift`
- `apple/Tests/PlumeModelsTests/EmailTableExtractorTests.swift`

## Requirements
1. **Strict constraints**: zero third-party Swift deps, production files ≤ 800 lines, test file ≤ 1,000 lines, no changes outside `owned_paths`.
2. **Parser & Stats (`EmailTableExtractor.swift`)**:
   - Extract HTML `<table>` grids (`thead`/`tbody`/`tfoot`, `th`/`td`, strip nested tags/scripts/styles, decode entities, expand `colspan`/`rowspan` with safe bounds: max 64 cols × 500 rows).
   - Skip presentation/layout/spacer tables (`role="presentation"`, nested-only wrappers, `< 2` rows or `< 2` columns).
   - Extract Markdown pipe tables from plain-text bodies.
   - Infer column types (`text`, `number`, `currency`, `percent`, `date`), parse numeric values safely (ignoring grouping commas & currency/percent symbols), compute `count`, `sum`, `average`, `min`, `max`, and support filtering + numeric-aware sorting.
3. **Export & Demo Fixtures (`EmailTableExport.swift`)**:
   - Serialize to RFC 4180 CSV (with toggleable formula-injection neutralization prefixing `'`), TSV, Markdown pipe table, and JSON array of objects (with disambiguated keys).
   - Provide `EmailTableDemoData.demoHtmlBody(for:localeCode:)` matching existing demo message IDs (e.g., vendor/invoice/cloud usage demo emails) so `--demo` displays the `Tables` pill immediately.
4. **Localization (`EmailTableExtractorL10n.swift`)**:
   - 100% EN/ZH-Hans key and placeholder parity covering pill, sheet title, tabs/selectors, search placeholder, sort tooltips, numeric stat labels, export buttons, copied toast, formula-safety toggle, and empty states.
5. **UI Wiring (`MessageDetailView+TableExtractor.swift`, `MessageDetailView.swift`, `EmailTableExtractorSheetView.swift`)**:
   - Render a subtle pill capsule (`Tables (N)`) right beneath `readerOutlineStrip` when `tables` is non-empty and message is not a draft.
   - Keep `MessageDetailView.swift` edits minimal (~6 lines: state flag + `emailTablesStrip` call + `.sheet` modifier) so it remains well below 800 lines.
   - Use Plume Atelier tokens (`PlumeMetrics`, `PlumeTypography`, `plumePalette`) and `accessibilityReduceMotion` throughout the 780×560 sheet.
6. **Tests (`EmailTableExtractorTests.swift`)**:
   - Cover HTML parsing, `colspan`/`rowspan`, spacer rejection, Markdown pipe tables, numeric stats, filtering/sorting, CSV escaping & formula-injection guard, TSV/Markdown/JSON output, demo fixture extraction, and 100% EN/ZH key/placeholder parity.

## Verification
- `swift test --package-path apple --disable-xctest --filter EmailTableExtractorTests`
- `swift build --package-path apple`
- `bash scripts/check-file-lines.sh`
