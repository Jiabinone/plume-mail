# Ticket 01: Compose Table Studio & Spreadsheet Paste-to-Table

- **ID**: `compose-table-studio-01`
- **Spec**: `docs/specs/compose-table-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Scope
Implement an end-to-end pure-Swift **Compose Table Studio** sheet invoked from `ComposeMarkdownToolbarView` inside `ComposeWindowView`, enabling users to paste spreadsheet data (TSV/CSV/Markdown) or choose a starter template, edit cells/alignments/totals, preview Markdown & safe inline HTML, and insert directly into the compose body.

## Owned Paths
- `apple/Sources/PlumeModels/ComposeTableStudioModels.swift`
- `apple/Sources/PlumeModels/ComposeTableStudioEngine.swift`
- `apple/Sources/PlumeModels/ComposeTableStudioL10n.swift`
- `apple/Sources/PlumeApp/Views/ComposeTableStudioSheetView.swift`
- `apple/Sources/PlumeApp/Views/ComposeMarkdownToolbarView.swift`
- `apple/Sources/PlumeApp/Views/ComposeWindowView.swift`
- `apple/Tests/PlumeModelsTests/ComposeTableStudioTests.swift`

## Hard Constraints
- Do NOT touch `ComposeWindowView+Toolbar.swift` (occupied by an in-flight ticket).
- Zero third-party Swift dependencies.
- Keep every production file ≤ 800 lines and test file ≤ 1,000 lines (`ComposeWindowView.swift` is currently 669 lines; keep wiring minimal).
- Provide full EN + ZH-Hans key parity in `ComposeTableStudioL10n.swift`.

## Implementation Steps
1. Create `ComposeTableStudioModels.swift` with value types for document, alignment, input format, preview mode, and templates.
2. Create `ComposeTableStudioEngine.swift` with pure deterministic parsers (TSV, RFC 4180 CSV, pipe-Markdown), format detector, numeric auto-align, numeric-aware sorter, totals calculator, Markdown renderer, XSS-safe inline HTML renderer, and 4 localized templates.
3. Create `ComposeTableStudioL10n.swift` with complete EN and ZH-Hans strings.
4. Build `ComposeTableStudioSheetView.swift` following Plume Atelier styling (`plumePalette`, `PlumeMetrics`, `PlumeTypography`, `PlumePressButtonStyle`, `accessibilityReduceMotion`).
5. Add optional `onOpenTableStudio: (() -> Void)? = nil` button in `ComposeMarkdownToolbarView.swift` (`tablecells` SF Symbol, compact, accessible, tooltipped).
6. Wire `@State var showTableStudio`, `.sheet(isPresented: $showTableStudio)`, and `insertTableMarkdown(_:)` in `ComposeWindowView.swift` (auto-switch plain → markdown when inserting, trigger `scheduleDraftAutosave()`).
7. Write comprehensive tests in `ComposeTableStudioTests.swift` including EN/ZH L10n parity and XSS escaping checks.

## Verification
- `bash scripts/check-file-lines.sh`
- `swift build --package-path apple --build-tests --disable-index-store`
- `swift test --package-path apple --disable-xctest --filter ComposeTableStudioTests`
