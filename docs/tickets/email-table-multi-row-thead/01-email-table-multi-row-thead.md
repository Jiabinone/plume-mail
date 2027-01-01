# Ticket 01: Multi-Row `<thead>` Super-Header Merging

- **ID**: `email-table-multi-row-thead-01`
- **Spec**: `docs/specs/email-table-multi-row-thead.md`
- **Complexity**: `standard`
- **Cleanup Target**: `[31]` from `reader-table-extractor-csv-01`
- **Touches UI**: `false`

## Owned Paths
- `apple/Sources/PlumeModels/EmailTableExtractor.swift`
- `apple/Tests/PlumeModelsTests/EmailTableExtractorTests.swift`

## Acceptance Criteria
1. `ParsedHtmlRow` records `inThead: Bool` on both explicit `<tr>` creation and implicit `<td>`/`<th>` row creation inside `<thead>`.
2. `buildHtmlTableCandidate(from:)` tracks `rowIsThead` aligned with non-empty row filtering and computes contiguous `leadingTheadCount`.
3. When `leadingTheadCount >= 2` and `leadingTheadCount < normalizedRows.count`, column headers merge non-empty vertical segments with `" / "` while deduplicating consecutive identical labels (from `rowspan`), and `dataRows` starts at `leadingTheadCount`.
4. Tables with 0/1 `<thead>` rows, headerless tables, and all-`<thead>` tables preserve existing fallback behavior without returning `nil`.
5. New unit tests in `EmailTableExtractorTests.swift` cover 2-row `colspan`+`rowspan`, 3-row headers, blank upper header cells, all-`<thead>` fallback, and malformed `rowspan` safety.
6. All existing `EmailTableExtractorTests` pass unchanged.
7. `bash scripts/check-file-lines.sh` passes (`EmailTableExtractor.swift` <= 800 lines, `EmailTableExtractorTests.swift` <= 1,000 lines).

## Constraints
- No third-party Swift dependencies.
- Pure model change; do not touch UI views or unrelated files.
- Keep diffs tightly scoped to `owned_paths`.

## Verification Commands
```bash
swift test --package-path apple --disable-xctest --filter EmailTableExtractorTests
bash scripts/check-file-lines.sh
```
