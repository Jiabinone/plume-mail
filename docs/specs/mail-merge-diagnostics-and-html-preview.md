# Mail Merge Skipped-Row Diagnostics & Rendered HTML Preview Toggle

## Context & Problem
Two polish gaps remain from `compose-mail-merge-studio-01`:
1. **Cleanup `[1]`**: When composing in Markdown mode (`isMarkdown == true`), `ComposeMailMergeSheetView` shows a `Markdown → HTML` badge and sends compiled HTML via `MarkdownEmailRenderer.renderEmailHTML(markdown:)`, but the live recipient preview card only renders raw `current.textBody`. Users cannot inspect how their formatted headings, links, tables, or emphasis will actually look before queueing a batch.
2. **Cleanup `[2]`**: Duplicate emails and invalid CSV/TSV rows currently display only aggregate counts (`N duplicate skipped`, `N invalid skipped`). Users importing a spreadsheet cannot see *which* row numbers or email values were skipped without leaving the sheet and auditing their file manually.

Meanwhile, `ComposeMailMergeSheetView.swift` is already at 771 lines (just 29 lines below the 800-line ceiling). All new UI components must live in a new sibling view file (`ComposeMailMergeDiagnosticsView.swift`) so `ComposeMailMergeSheetView.swift` stays comfortably below 800 lines.

## Goals
1. Record exact skipped duplicate row metadata (`rowNumber`, normalized `email`, `firstSeenRowNumber`) in `MailMergeParseResult.duplicateRows` while preserving `duplicateCount` and backward-compatible initializer defaults.
2. Turn both the duplicate and invalid summary badges in `ComposeMailMergeSheetView` into clickable Atelier pill buttons that open a breakdown popover listing exact skipped row numbers, values, and reasons (capped in a scrollable container with clear visual hierarchy).
3. Add an optional `Source` / `Rendered` segmented preview toggle inside `previewHeaderBar` when `isMarkdown == true`, defaulting to `Source` (`false`) so opening Mail Merge incurs zero extra `WKWebView` startup cost until toggled. When set to `Rendered`, reuse the existing zero-dependency `ComposeMarkdownPreviewView(markdown:localeCode:)`.
4. Add complete EN / ZH-Hans localization keys in `MailMergeL10n.swift` with 100% key parity.
5. Keep all files within `AGENTS.md` line limits (`ComposeMailMergeSheetView.swift` <= 800 lines).

## Non-Goals
- Do not change CSV/TSV parsing rules, email validation logic, or outbox dispatch/staggering semantics.
- Do not introduce any third-party Swift dependencies or create a duplicate WebView renderer (reuse `ComposeMarkdownPreviewView`).
- Do not modify `ComposeWindowView` or any occupied files.

## Design

### 1. Model (`apple/Sources/PlumeModels/MailMergeEngine.swift`)
- Add:
  ```swift
  public struct MailMergeDuplicateRow: Codable, Sendable, Equatable, Hashable, Identifiable {
      public var id: Int { rowNumber }
      public let rowNumber: Int
      public let email: String
      public let firstSeenRowNumber: Int

      public init(rowNumber: Int, email: String, firstSeenRowNumber: Int) {
          self.rowNumber = rowNumber
          self.email = email
          self.firstSeenRowNumber = firstSeenRowNumber
      }
  }
  ```
- Extend `MailMergeParseResult` with `public let duplicateRows: [MailMergeDuplicateRow]`, defaulting to `[]` in `init(...)` so existing call sites remain source-compatible.
- In `parseTable(...)`, replace `var seenEmails = Set<String>()` with `var seenEmailFirstRow: [String: Int] = [:]`. On duplicate collision:
  - `duplicateCount += 1`
  - `duplicateRows.append(MailMergeDuplicateRow(rowNumber: sourceRowNumber, email: normalizedEmail, firstSeenRowNumber: firstRow))`
- Invariant: for every parse result produced by `parseTable`, `duplicateRows.count == duplicateCount` and rows are ordered ascending by `rowNumber`.

### 2. Localization (`apple/Sources/PlumeModels/MailMergeL10n.swift`)
Add matching EN and ZH-Hans keys (and verify parity in tests):
- `merge.preview.mode_source` — `"Source"` / `"源码"`
- `merge.preview.mode_rendered` — `"Rendered"` / `"渲染预览"`
- `merge.preview.mode_toggle_help` — `"Switch between template text and rendered HTML preview"` / `"切换模板原文与渲染后的 HTML 预览"`
- `merge.skipped.click_hint` — `"Click to inspect skipped rows"` / `"点击查看被跳过行明细"`
- `merge.skipped.duplicates_title_fmt` — `"Skipped Duplicates (%lld)"` / `"已跳过重复行（%lld）"`
- `merge.skipped.invalid_title_fmt` — `"Skipped Invalid Rows (%lld)"` / `"已跳过无效行（%lld）"`
- `merge.skipped.row_fmt` — `"Row #%lld"` / `"第 %lld 行"`
- `merge.skipped.first_seen_fmt` — `"matches row #%lld"` / `"与第 %lld 行重复"`
- `merge.skipped.reason_empty` — `"Empty email"` / `"邮箱为空"`
- `merge.skipped.reason_invalid` — `"Invalid format"` / `"格式无效"`
- `merge.skipped.empty_value` — `"(empty)"` / `"（空）"`
- `merge.skipped.more_fmt` — `"+%lld more not shown"` / `"其余 %lld 条已折叠"`

### 3. New Sibling View (`apple/Sources/PlumeApp/Views/ComposeMailMergeDiagnosticsView.swift`)
Keep all new UI code here so `ComposeMailMergeSheetView.swift` stays lean:
- `ComposeMailMergeDuplicatesBadgeButton`: styled capsule matching `palette.accentWarning` / `palette.accentWarningSoft` with a subtle disclosure chevron; toggles `@State private var showPopover` presenting a `340pt`-wide scrollable popover (`maxHeight: 240`) listing up to the first 100 `duplicateRows` (`Row #N`, monospaced email, `matches row #M`, plus overflow footer via `merge.skipped.more_fmt` when > 100).
- `ComposeMailMergeInvalidBadgeButton`: styled capsule matching `palette.accentDanger` / `palette.accentDangerSoft` with a subtle disclosure chevron; toggles `@State private var showPopover` presenting a `340pt`-wide scrollable popover (`maxHeight: 240`) listing up to the first 100 `invalidRows` (`Row #N`, raw value or `(empty)`, localized reason pill, plus overflow footer when > 100).
- `ComposeMailMergePreviewModePicker`: compact segmented `Picker` (`Source` / `Rendered`, `.controlSize(.mini)`) shown when `isMarkdown == true`, bound to `Binding<Bool>` (`showRenderedHTML`).
- `ComposeMailMergePreviewBodyView`: when `isMarkdown && showRenderedHTML` and body is non-empty, renders `ComposeMarkdownPreviewView(markdown: current.textBody, localeCode: localeCode)` clipped cleanly to the card with sensible height (`minHeight: 160, maxHeight: dispatchVisible ? 200 : .infinity`); otherwise renders the existing selectable plain `Text(current.textBody)` inside a `ScrollView`.

### 4. Minimal Wiring (`apple/Sources/PlumeApp/Views/ComposeMailMergeSheetView.swift`)
- Add `@State private var previewRenderedHTML: Bool = false`.
- Replace the static `duplicateCount` and `invalidRows` `statusBadge(...)` calls in `summaryAndVariablesBar` with `ComposeMailMergeDuplicatesBadgeButton` and `ComposeMailMergeInvalidBadgeButton`.
- Show `ComposeMailMergePreviewModePicker(showRenderedHTML: $previewRenderedHTML, localeCode: store.effectiveLocaleCode)` in `previewHeaderBar` when `isMarkdown`.
- Delegate the body section of `previewCard(current:)` to `ComposeMailMergePreviewBodyView`.
- Ensure net line count of `ComposeMailMergeSheetView.swift` remains `<= 800` (extracting the body scroll block keeps it around ~770 lines).

### 5. Unit Tests (`apple/Tests/PlumeModelsTests/MailMergeTests.swift`)
- Assert `result.duplicateRows` captures exact `rowNumber`, normalized `email`, and `firstSeenRowNumber` for case-insensitive duplicates and 3x repeated emails.
- Assert `result.duplicateRows.count == result.duplicateCount` and `invalidRows` row numbers remain accurate in a mixed CSV containing empty, invalid, duplicate, and capped rows.
- Assert backward-compatible `MailMergeParseResult(...)` initializer omitting `duplicateRows` defaults to `[]`.
- Assert `MailMergeL10n.enTable.keys == MailMergeL10n.zhHansTable.keys` and no empty values for all new keys.

## Verification Plan
- `swift build --package-path apple` (compile check).
- `swift test --package-path apple --disable-xctest --filter MailMerge` (unit tests + L10n parity).
- `bash scripts/check-file-lines.sh` (verify `ComposeMailMergeSheetView.swift` <= 800 and all modified/new files pass).
- Post-merge UI QA (Zero-Hijack Peekaboo in Light/Dark & EN/ZH-Hans under `--demo`): open a draft, switch on Markdown, open Mail Merge Studio, load Demo Sample, append a duplicate/invalid CSV row to verify clickable popovers, and toggle `Source` / `Rendered` preview.
