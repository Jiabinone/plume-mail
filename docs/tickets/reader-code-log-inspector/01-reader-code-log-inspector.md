# [reader-code-log-inspector-01] Reader Code, JSON, Diff & Stack-Trace Inspector

- **Spec**: [reader-code-log-inspector.md](../../specs/reader-code-log-inspector.md)
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view unified_inbox`)
- **Blocking / Dependencies**: None (fully disjoint from in-flight and queued tickets)

## Owned Paths
- `apple/Sources/PlumeModels/CodeInspectorModels.swift` (new)
- `apple/Sources/PlumeModels/CodeInspectorEngine.swift` (new)
- `apple/Sources/PlumeModels/CodeInspectorL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/CodeInspectorSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+CodeInspector.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift` (minimal ≤ 12-line wiring)
- `apple/Tests/PlumeModelsTests/CodeInspectorTests.swift` (new)

## Acceptance Criteria
1. Pure-Swift `CodeInspectorEngine` extracts fenced code blocks, HTML `<pre><code>`, JSON objects/arrays, unified diffs, SQL/YAML/shell snippets, and stack traces with deduplication, 24-block cap, and 256 KiB per-block safety cap.
2. JSON blocks support one-click Pretty-Print and Minify toggling; invalid JSON degrades safely with zero crashes or force unwraps.
3. `CodeInspectorSheetView` renders line numbers, semantic diff/error/JSON coloring in both Light and Dark modes, live search/filter highlighting, Copy Clean with feedback toast, and `NSSavePanel` export with sanitized filenames.
4. `MessageDetailView.swift` stays well under 800 lines (currently 666 lines, ≤ 12 lines added) and displays the pill only when blocks are found (or `--demo` sample active).
5. `CodeInspectorL10n` provides 100% EN/ZH-Hans key and placeholder parity, verified in `CodeInspectorTests.swift`.
6. Zero third-party Swift dependencies; passes `bash scripts/check-file-lines.sh`, `swift build`, and targeted `swift test --filter CodeInspectorTests`.
