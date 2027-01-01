# Email Table Multi-Row `<thead>` Header Merging

## Context & Problem
In `EmailTableExtractor.swift`, the HTML table parser tracks `ActiveHtmlTable.inThead` during tag traversal, but `ParsedHtmlRow` does not preserve whether each finalized row originated inside `<thead>`. As a result, `buildHtmlTableCandidate(from:)` always assumes `headers = normalizedRows[0]` and treats row 1+ as `dataRows`.

When financial reports, SaaS billing summaries, or analytics digests contain a multi-row `<thead>` (e.g. row 0: `Metric | Revenue (colspan=2) | Cost (colspan=2)` and row 1: `Q1 | Q2 | Q1 | Q2`), two defects occur:
1. The super-header row alone becomes the column names (`["Metric", "Revenue", "Revenue", "Cost", "Cost"]`), losing sub-header distinction.
2. The sub-header row (`Q1`, `Q2`, ...) leaks into `dataRows`, polluting row counts, sorting, CSV/JSON exports, and numeric type inference/statistics.

This ticket resolves cleanup queue item `[31]` from `reader-table-extractor-csv-01`.

## Goals
1. Preserve explicit `<thead>` membership on each parsed HTML row (`ParsedHtmlRow.inThead`).
2. When a table has **2 or more** non-empty leading `<thead>` rows **and** at least 1 non-empty data row after them, merge each column's vertical header stack into a single readable label separated by `" / "` (deduplicating consecutive identical non-empty labels produced by `rowspan`).
3. Keep all single-row `<thead>` tables, headerless tables, Markdown pipe tables, and tables where every row is inside `<thead>` strictly backward-compatible.
4. Keep `EmailTableExtractor.swift` well under the 800-line production file ceiling (currently 674 lines) and `EmailTableExtractorTests.swift` under 1,000 lines (currently 318 lines).

## Non-Goals
- Do not infer multi-row headers heuristically when no explicit `<thead>` tag is present (avoids breaking layout-less tables such as `htmlColspanAndRowspanExpansion`).
- Do not modify UI views, export serializers, or localization keys (merged headers automatically flow through existing table cards, sorting, and CSV/TSV/Markdown/JSON exports).

## Design

### 1. Row-level `<thead>` tracking (`EmailTableExtractor.swift`)
- Add `var inThead: Bool = false` to `ParsedHtmlRow`.
- When opening `<tr>` (`case (false, "tr")`), initialize `ParsedHtmlRow(inThead: stack[top].inThead)`.
- When implicitly creating `currentRow` inside `case (false, "td"), (false, "th")`, initialize `ParsedHtmlRow(inThead: stack[top].inThead)`.

### 2. Span-safe `thead` count in `buildHtmlTableCandidate(from:)`
- Maintain a parallel `rowIsThead: [Bool]` array sized to `grid.count` alongside `grid`:
  - Mark `rowIsThead[rowIndex] = true` when `parsedRow.inThead` is true.
  - When a cell inside a `thead` row has `rowspan > 1`, propagate `rowIsThead[r] = true` only if row `r` is already inside `thead` or has no non-`thead` row before it? Simpler and safer: mark `rowIsThead[rowIndex] = parsedRow.inThead`, and only treat contiguous leading surviving non-empty rows with `rowIsThead == true` as header rows. (This naturally prevents a malformed `rowspan="99"` inside `<thead>` from swallowing body rows as headers.)
- Filter `grid` and `rowIsThead` in lockstep when dropping blank rows so indices stay aligned.
- Compute `leadingTheadCount = rowIsThead.prefix(while: { $0 }).count`.

### 3. Vertical header label merging
- If `leadingTheadCount >= 2` and `leadingTheadCount < normalizedRows.count`:
  - For each column `c` in `0..<effectiveColCount`:
    - Iterate `r` in `0..<leadingTheadCount`.
    - Trim whitespace via `collapseWhitespace` (already applied per cell) and skip empty strings.
    - Deduplicate consecutive identical segments (case-sensitive trimmed equality, so `rowspan="2"` cells like `"Region"` above `"Region"` yield `"Region"` rather than `"Region / Region"`).
    - Join remaining segments with `" / "`.
  - Use `headers = mergedHeaders` and `dataRows = Array(normalizedRows.dropFirst(leadingTheadCount).prefix(maxRows))`.
- Otherwise (0 or 1 leading `<thead>` rows, or all rows inside `<thead>`):
  - Keep existing logic: `headers = normalizedRows[0]`, `dataRows = Array(normalizedRows.dropFirst().prefix(maxRows))`.

### 4. Unit Test Coverage (`EmailTableExtractorTests.swift`)
Add focused Swift Testing cases:
1. 2-row `<thead>` with `rowspan="2"` category + `colspan="2"` super-headers merges to `["Metric", "Revenue / Q1", "Revenue / Q2", "Cost / Q1", "Cost / Q2"]`, excludes `Q1/Q2` from `dataRows`, and preserves currency/number type inference on data columns.
2. 3-row `<thead>` produces `"Region / North America / Actual"` and deduplicates consecutive identical segments from `rowspan`.
3. Empty cell in upper `<thead>` row produces clean sub-header without leading `" / "`.
4. Table where all rows are wrapped in `<thead>` safely falls back to row 0 as header + remaining rows as data (does not drop the table).
5. Malformed large `rowspan` on a `<thead>` cell does not swallow `<tbody>` rows into `headers`.

## Verification Plan
- `swift build --package-path apple` (compile check).
- `swift test --package-path apple --disable-xctest --filter EmailTableExtractorTests` (verify existing + new multi-row `<thead>` tests pass).
- `bash scripts/check-file-lines.sh` (verify both files stay within 800 / 1,000 line limits).
