# Ticket: attachments-csv-data-explorer-01

## Goal
Implement the **Attachments Hub CSV / TSV Safe Data Explorer & Formula Shield** per [attachments-csv-data-explorer.md](../../specs/attachments-csv-data-explorer.md), giving users native safe inspection, column profiling, OWASP formula-injection auditing, and sanitized export for `.csv` / `.tsv` attachments.

## Owned Paths (Strictly Disjoint)
- `apple/Sources/PlumeModels/CsvDataExplorerModels.swift` (new)
- `apple/Sources/PlumeModels/CsvDataExplorerEngine.swift` (new)
- `apple/Sources/PlumeModels/CsvDataExplorerL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/CsvDataExplorerSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/AttachmentsHubView+Detail.swift` (edit: ~22 lines only, keep <= 800 lines)
- `apple/Tests/PlumeModelsTests/CsvDataExplorerTests.swift` (new)

## Acceptance Criteria
1. `CsvDataExplorerEngine.isCsvAttachment` detects `.csv`, `.tsv`, `text/csv`, `text/tab-separated-values`, `application/csv`.
2. Pure-Swift RFC 4180 parser strips UTF-8 BOM, auto-detects `,` / `\t` / `;` (with manual override), handles quoted commas/escaped `""`/embedded newlines, guards inputs > 16 MiB, and caps preview at 5,000 rows (`isTruncated`).
3. Formula-injection scanner flags `=`, `+`, `-`, `@`, `\t`, `\r` formula triggers with exact A1 cell reference and severity while allowing legitimate signed numeric/currency literals (`-42.5`, `+12`, `-$19.99`).
4. Column profiler infers `number`/`currency`/`date`/`email`/`url`/`boolean`/`text`, empty/unique counts, and numeric `min`/`max`/`sum`/`avg`.
5. `CsvDataExplorerSheetView` (840x580, Plume Atelier Light/Dark) fetches attachment bytes via `store.client.downloadAttachment(messageId:partId:)` with `makeDemoCsv()` fallback in `--demo` mode (displaying a demo banner), provides Data Grid (search, sort, column visibility), Column Profile, and Formula Audit tabs, plus Export Safe CSV / TSV / JSON (`NSSavePanel`) and Copy Markdown Table (`NSPasteboard`).
6. `AttachmentsHubView+Detail.swift` mounts the `tablecells` pill button and sheet cleanly without exceeding 800 lines.
7. `CsvDataExplorerL10n.swift` has 100% EN/ZH-Hans key and placeholder parity, verified by `CsvDataExplorerTests.swift`.
8. Zero third-party dependencies, all new files <= 800 lines (test <= 1,000 lines), `swift build` and `swift test --filter CsvDataExplorerTests` pass cleanly.
