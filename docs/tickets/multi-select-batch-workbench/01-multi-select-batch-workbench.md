# Ticket: Multi-Selection Batch Intelligence & Action Workbench (`multi-select-batch-workbench-01`)

## Objective
Replace the sparse multi-selection placeholder in `MessageDetailView+States.swift` with a rich, pure-SwiftUI **Multi-Selection Batch Workbench** (`MultiSelectBatchWorkbenchView`) backed by `MultiSelectBatchEngine` and `MultiSelectBatchL10n`.

## Owned Paths
- `apple/Sources/PlumeModels/MultiSelectBatchEngine.swift` (new)
- `apple/Sources/PlumeModels/MultiSelectBatchL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/MultiSelectBatchWorkbenchView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+States.swift` (modify `multiSelectionDetailView(_:)` to delegate to `MultiSelectBatchWorkbenchView`)
- `apple/Tests/PlumeModelsTests/MultiSelectBatchEngineTests.swift` (new)
- `docs/specs/multi-select-batch-workbench.md`
- `docs/tickets/multi-select-batch-workbench/01-multi-select-batch-workbench.md`

## Acceptance Criteria
1. **`MultiSelectBatchEngine` (`PlumeModels`)**:
   - Pure Swift, zero external dependencies, `Sendable` models (`MultiSelectBatchSummary`, `MultiSelectSenderGroup`, `MultiSelectSnoozePreset`).
   - Aggregates total, unread, starred, attachment-bearing count, earliest/latest `dateTs`, distinct account count, and top senders grouped by lowercased `from.address`.
   - Refinement helpers: `filteringBySender`, `excludingSender`, `filteringUnread`, `filteringStarred`.
   - `snoozeDate(for:now:calendar:)` for `.laterToday` (+3h, rounded to top of hour), `.tomorrowMorning` (next day 09:00), `.nextMonday` (upcoming Monday 09:00).
   - `buildMarkdownDigest(messages:localeCode:now:)` producing clean Markdown with heading, sender, subject, snippet, and `plume://message/<id>` deep link.
2. **`MultiSelectBatchL10n` (`PlumeModels`)**:
   - Complete EN and ZH-Hans dictionaries with 100% key and format-placeholder parity.
3. **`MultiSelectBatchWorkbenchView` (`PlumeApp`)**:
   - Renders cleanly in both Light and Dark mode with `PlumeGlassCard` and `PlumePalette` tokens; respects `accessibilityReduceMotion`.
   - Displays KPI summary pills, interactive Top Senders chips (keep only / exclude sender), batch actions (Mark Read/Unread, Star/Unstar, Archive/Move to Inbox, Batch Snooze menu, Copy Markdown Digest with transient confirmation, Delete), and compact removable message rows.
   - Wired cleanly from `MessageDetailView+States.swift` (`multiSelectionDetailView(_:)`).
4. **File Size & Quality**:
   - All modified/new production files ≤ 800 lines, test files ≤ 1,000 lines.
   - `swift test --package-path apple --disable-xctest --filter MultiSelectBatchEngineTests` passes and `swift build --package-path apple` succeeds cleanly.
