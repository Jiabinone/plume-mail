# Ticket 01: Mail Merge Skipped-Row Popovers & Rendered HTML Preview Toggle

- **ID**: `mail-merge-diagnostics-and-html-preview-01`
- **Spec**: `docs/specs/mail-merge-diagnostics-and-html-preview.md`
- **Complexity**: `standard`
- **Cleanup Targets**: `[1]`, `[2]` from `compose-mail-merge-studio-01`
- **Touches UI**: `true`
- **UI QA Views**: `--view drafts` (open Compose -> Markdown -> Mail Merge Studio)

## Owned Paths
- `apple/Sources/PlumeModels/MailMergeEngine.swift`
- `apple/Sources/PlumeModels/MailMergeL10n.swift`
- `apple/Sources/PlumeApp/Views/ComposeMailMergeDiagnosticsView.swift`
- `apple/Sources/PlumeApp/Views/ComposeMailMergeSheetView.swift`
- `apple/Tests/PlumeModelsTests/MailMergeTests.swift`

## Acceptance Criteria
1. `MailMergeDuplicateRow` (`rowNumber`, `email`, `firstSeenRowNumber`) is added and exposed via `MailMergeParseResult.duplicateRows` (defaulting to `[]` for source compatibility); `duplicateCount` stays exact and equals `duplicateRows.count` for `parseTable(...)`.
2. Duplicate and invalid count badges in `ComposeMailMergeSheetView` are clickable Atelier pill buttons that open scrollable popovers (`maxHeight: 240`, up to 100 rows shown with overflow count notice) listing exact skipped row numbers, values, and reasons.
3. When `isMarkdown == true`, `previewHeaderBar` shows a compact `Source` / `Rendered` segmented toggle defaulting to `Source` (`false` — zero extra `WKWebView` cost on sheet open). Switching to `Rendered` displays `ComposeMarkdownPreviewView(markdown:localeCode:)` cleanly framed inside the preview card.
4. All new EN and ZH-Hans strings live in `MailMergeL10n.swift` with 100% key parity.
5. All new SwiftUI subviews live in `ComposeMailMergeDiagnosticsView.swift`, keeping `ComposeMailMergeSheetView.swift` <= 800 lines.
6. Unit tests verify `duplicateRows` tracking (including case-insensitive & triple duplicates), backward-compatible `init`, and `MailMergeL10n` EN/ZH key parity.
7. `swift build --package-path apple`, `MailMergeTests`, and `bash scripts/check-file-lines.sh` all pass.

## Constraints
- Reuse existing `ComposeMarkdownPreviewView` (do not create a new WebView wrapper).
- No third-party Swift dependencies.
- Keep `ComposeMailMergeSheetView.swift` strictly <= 800 lines.
- Do not touch occupied files (`ComposeWindowView+Header.swift`, `CommandPaletteView*`, etc.).

## Verification Commands
```bash
swift build --package-path apple
swift test --package-path apple --disable-xctest --filter MailMerge
bash scripts/check-file-lines.sh
```
