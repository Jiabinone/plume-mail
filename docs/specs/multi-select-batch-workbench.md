# Multi-Selection Batch Intelligence & Action Workbench

## Problem Statement

When a user selects 2 or more messages in `MessageListView`, the entire right-hand reading pane (`MessageDetailView+States.swift`'s `multiSelectionDetailView`) currently renders a sparse placeholder with only three buttons (Mark Read, Archive, Delete) and a Clear Selection link. For heavy email users triaging 5–50 messages at once, over 60% of the window is wasted: there is no breakdown of who is in the selection, no way to narrow or exclude a sender without starting over, no batch Snooze / Star / Label controls in the detail pane, and no way to export a structured Markdown digest of selected emails for project notes or Slack/Linear handoffs.

## Solution

Upgrade `multiSelectionDetailView(_:)` into a dedicated, zero-dependency **Multi-Selection Batch Workbench** (`MultiSelectBatchWorkbenchView`) powered by a pure-Swift `MultiSelectBatchEngine`:

1. **Selection Intelligence Summary (`MultiSelectBatchEngine`)**:
   - Computes `MultiSelectBatchSummary`: total count, unread count, starred count, attachment-bearing message count, earliest/latest timestamp span, distinct account count, and top senders (`MultiSelectSenderGroup`, grouped by normalized lowercase address, sorted by descending count then name).
   - Provides deterministic selection refinement helpers: `filteringBySender(_:in:)`, `excludingSender(_:in:)`, `filteringUnread(in:)`, and `filteringStarred(in:)`.
   - Provides snooze preset date computation (`laterToday`, `tomorrowMorning`, `nextMonday`) relative to an injectable `now` + `Calendar`.
   - Provides `buildMarkdownDigest(messages:localeCode:)` generating a clean, copy-ready Markdown bullet list with date, sender, subject, snippet, and `plume://message/<id>` deep link for each selected message.
2. **Atelier Batch Workbench UI (`MultiSelectBatchWorkbenchView`)**:
   - **Header & KPI Strip**: Shows selected count, unread/starred/attachment pills, date span, and quick "Only Unread" / "Clear Selection" controls.
   - **Top Senders Refinement Strip**: Interactive sender chips (`Name · N`) with one-click **Keep Only** and **Exclude (`×`)** actions that update `store.selectedMessageIds` in place (falling back to single selection cleanly if 1 item remains).
   - **Batch Action Grid**:
     - Mark Read / Mark Unread (`store.setMessagesRead`)
     - Star / Unstar (`store.toggleStar`)
     - Archive / Move to Inbox (`store.archiveMessages` / `store.moveMessagesToInbox`)
     - Batch Snooze menu (Later Today, Tomorrow 9:00 AM, Next Monday 9:00 AM — invoking `store.snoozeMessage` across targets)
     - Batch Label popover (reusing `LabelPickerPopover` or direct label toggle via `store.labels`)
     - Copy Markdown Digest (copies to `NSPasteboard.general` with inline `"Copied"` confirmation badge)
     - Delete / Delete Permanently (`store.deleteMessages`)
   - **Selected Messages Compact Preview**: Scrollable list of selected messages (capped cleanly in a glass card) showing unread dot, sender, subject, relative date, and a per-row `×` button to remove that message from the selection.
3. **Localization & Accessibility**:
   - `MultiSelectBatchL10n.swift` with 100% EN / ZH-Hans key and format-placeholder parity (no edits to `Localizable.strings`).
   - Respects `accessibilityReduceMotion` and Plume Atelier Light/Dark palettes.

## Testing Decisions

- Unit tests in `apple/Tests/PlumeModelsTests/MultiSelectBatchEngineTests.swift`:
  - Summary counts (unread, starred, attachments, date span, account count) and sender grouping/sorting.
  - Selection refinement (`filteringBySender`, `excludingSender`, `filteringUnread`, `filteringStarred`).
  - Snooze preset date calculation with fixed reference dates.
  - Markdown digest output containing `plume://message/` links, sender, and subject in both EN and ZH-Hans.
  - 100% EN/ZH key and format-placeholder parity in `MultiSelectBatchL10n`.

## Out of Scope

- New Rust daemon RPCs (reuses existing `AppStore` batch triage/label/snooze methods).
- Third-party Swift packages.
