# Spec: Compose Table Studio & Spreadsheet Paste-to-Table

## Problem
Plume Mail already extracts tables from received emails (`reader-table-extractor-csv-01`), yet users writing business emails have no native way to create or paste structured tables into Compose. Copying a range from Excel, Numbers, Google Sheets, CSV, or pipe-Markdown requires manually crafting `| col |` syntax, which is error-prone and breaks alignment.

## Goals
1. Provide a zero-dependency **Compose Table Studio** sheet reachable directly from `ComposeMarkdownToolbarView` (leaving `ComposeWindowView+Toolbar.swift` untouched to stay orthogonal to in-flight compose work).
2. Parse pasted **TSV** (Excel/Numbers/Google Sheets clipboard), **RFC 4180 CSV**, and **GFM pipe-Markdown** deterministically into an editable structured grid with auto-delimiter detection.
3. Offer 4 starter templates (Project Status, Budget/Pricing, Meeting Agenda, Schedule), add/remove rows & columns, header-row toggle, per-column alignment (`left`/`center`/`right`), auto-alignment for numeric columns, column sort (numeric-aware), and optional numeric totals footer row (preserving uniform currency symbol).
4. Render live previews of **GFM Markdown** and **email-safe inline-styled HTML** (escaped against XSS, light/dark preview toggle), with one-click **Copy Markdown**, **Copy HTML**, and **Insert into Compose** (auto-switching plain → markdown mode with clean blank-line spacing).
5. Support `--demo` mode with a realistic sample table loader and full EN / ZH-Hans localization parity.

## Non-Goals
- No Rust daemon changes or new SQLite tables.
- No rich cell merging (`colspan`/`rowspan`) or formula evaluation engine (beyond simple numeric column sum).
- Do not modify `ComposeWindowView+Toolbar.swift` or `MarkdownEmailRenderer.swift`.

## Architecture & Owned Files
- `apple/Sources/PlumeModels/ComposeTableStudioModels.swift`: `ComposeTableAlignment`, `ComposeTableTemplate`, `ComposeTableDocument`, `ComposeTableInputFormat` (`auto`, `tsv`, `csv`, `markdown`), `ComposeTablePreviewMode` (`rendered`, `markdown`, `html`), `ComposeTableTotalsSummary`.
- `apple/Sources/PlumeModels/ComposeTableStudioEngine.swift`:
  - `detectFormat(_ raw: String) -> ComposeTableInputFormat`
  - `parse(_ raw: String, format: ComposeTableInputFormat = .auto) -> ComposeTableDocument`
  - RFC 4180 CSV parser handling quoted fields, escaped `""`, embedded commas, and CRLF/LF newlines
  - TSV parser and GFM pipe-Markdown parser (preserving `:---`, `:---:`, `---:` alignment markers)
  - `autoAlignNumericColumns(_ doc: ComposeTableDocument) -> ComposeTableDocument`
  - `sortRows(_ doc: ComposeTableDocument, byColumn col: Int, ascending: Bool) -> ComposeTableDocument` (numeric-aware, handles currency/comma/percent prefixes/suffixes)
  - `computeColumnTotals(_ doc: ComposeTableDocument) -> [String?]`
  - `renderMarkdown(_ doc: ComposeTableDocument) -> String` (escapes `|` inside cell values)
  - `renderInlineHtml(_ doc: ComposeTableDocument, isDarkPreview: Bool = false) -> String` (strict HTML entity escaping for `& < > " '`, email-safe inline styles)
  - `template(_ kind: ComposeTableTemplate, localeCode: String) -> ComposeTableDocument`
- `apple/Sources/PlumeModels/ComposeTableStudioL10n.swift`: Complete EN & ZH-Hans string dictionary with parity helper matching repo L10n conventions.
- `apple/Sources/PlumeApp/Views/ComposeTableStudioSheetView.swift`: Compact Atelier modal sheet (≈780×560):
  - Top bar: title, template menu, Demo Sample pill (visible in demo mode), Paste/Reset actions
  - Collapsible Paste Box (accepts TSV/CSV/Markdown clipboard paste with detected-format badge & Apply button)
  - Editable grid with column header controls (alignment cycle left/center/right, sort ascending/descending, delete column), row add/delete controls, inline cell editing (`TextField`), optional Totals footer row
  - Live preview panel switching between Rendered Preview (SwiftUI table mirroring email styles + light/dark toggle), Markdown source, and HTML source
  - Footer: `Copy Markdown`, `Copy HTML`, `Cancel`, and primary `Insert into Compose`
- `apple/Sources/PlumeApp/Views/ComposeMarkdownToolbarView.swift` (405 lines): Add compact `tablecells` icon button (`onOpenTableStudio: (() -> Void)? = nil`, defaulting to `nil` for source compatibility) alongside the Markdown formatting strip (and visible in Plain mode as a subtle compact button so users discover it immediately).
- `apple/Sources/PlumeApp/Views/ComposeWindowView.swift` (669 lines): Add `@State var showTableStudio: Bool = false`, wire `onOpenTableStudio` and `.sheet(isPresented: $showTableStudio)`, and implement `insertTableMarkdown(_ markdown: String)` (sets `formatMode = .markdown` if plain, inserts with blank-line separation, marks `draftSaved = false` and calls `scheduleDraftAutosave()`).
- `apple/Tests/PlumeModelsTests/ComposeTableStudioTests.swift`: Unit tests covering TSV/CSV/GFM parsing, RFC 4180 quotes & newlines, alignment markers, numeric auto-alignment, sorting, totals with currency symbols, pipe/HTML XSS escaping, templates, demo sample, and EN/ZH-Hans L10n key parity.

## Acceptance Criteria
1. All modified files remain ≤ 800 lines (tests ≤ 1,000 lines); zero new third-party dependencies.
2. Pasting Excel/Sheets TSV or quoted CSV produces the exact expected row/column grid and aligned GFM Markdown output.
3. Clicking **Insert into Compose** switches Plain mode to Markdown mode when needed and cleanly appends the generated table with blank-line spacing.
4. Generated HTML strictly escapes `<`, `>`, `&`, `"`, `'`, preventing markup injection from untrusted spreadsheet cells.
5. `swift test --package-path apple --disable-xctest --filter ComposeTableStudioTests` and `swift build --package-path apple --build-tests --disable-index-store` succeed cleanly.
