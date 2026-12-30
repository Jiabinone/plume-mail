# Keyboard-First Batch Selection (`x`, `⇧J`/`⇧K`, `Esc`), Smart Select Menu & Bulk Snooze/Mute Bar

## Problem Statement

Plume Mail has a floating multi-select bulk action bar (`bulkActionBar`) when multiple rows are selected with mouse clicks (`⌘`-click / `⇧`-click), and has a `⌘Z` triage undo stack. However, keyboard-driven power users cannot toggle selection on the focused message (`x`), extend a contiguous selection range (`⇧J` / `⇧K`), quickly select a semantic subset (e.g., *All Unread*, *All Starred*, *From This Sender*, *Invert Selection*), clear multi-selection with `Esc`, or perform **Bulk Snooze** and **Bulk Mute** directly from the floating bulk action bar.

## Solution

Upgrade Plume Mail's message list into a complete **Keyboard-First Batch Triage** workflow:

1. **Pure Deterministic Selection Engine (`BatchSelectionModels.swift`)**:
   - `BatchSelectionReducer` supporting:
     - `toggle(id:in:currentSelection:anchorId:)` (`x` key)
     - `extendRange(direction: .down | .up, in:currentSelection:focusedId:anchorId:)` (`⇧J` / `⇧K`)
     - `selectPreset(_ preset: SmartSelectionPreset, in: messages, focusedMessage:)` (`all`, `unread`, `starred`, `sameSender`, `invert`, `none`)
   - Preserves clean anchor tracking and deterministic bounds when list contents change.
2. **Smart Select Menu & Bulk Snooze Popover (`BatchSelectionPopoverView.swift`)**:
   - Compact Plume Atelier Smart Select menu button in the message list header (shows quick count badges for Unread, Starred, Same Sender, All, Invert, Clear).
   - Bulk Snooze preset popover (1h, 4h, Tomorrow 9 AM, Next Week) attached to the floating `bulkActionBar`.
3. **Bulk Snooze & Bulk Mute Store Actions (`AppStore+BatchSelection.swift`)**:
   - `batchSnoozeMessages(_ messages:, until:)` and `batchMuteThreads(_ messages:, muted:)` operating safely across selected messages, updating UI state atomically, emitting a concise action toast, and clearing multi-select cleanly after completion.
4. **Keyboard & Visual Integration (`MessageListView.swift`)**:
   - Bind `x` (toggle selection of active row), `⇧J` / `⇧K` (extend range down/up), and `Esc` (collapse multi-select back to single focused row) safely when not editing text inputs.
   - Add **Bulk Snooze** (`clock`) and **Bulk Mute** (`bell.slash`) buttons to `bulkActionBar`, keeping the capsule compact, single-line, and `accessibilityReduceMotion`-compliant.
   - Ship 100% EN/ZH localization parity in `BatchTriageL10n.swift`.

## User Stories

1. As a keyboard-first power user, I want to press `x` while navigating with `j`/`k` to check/uncheck messages into a batch selection without touching the mouse.
2. As a power user triaging a cluster of notifications, I want to press `⇧J` or `⇧K` to extend my selection range downward or upward from the anchor message.
3. As a user clearing a noisy inbox, I want a one-click Smart Select menu in the list header to select *All Unread*, *All Starred*, *All from This Sender*, or *Invert Selection*.
4. As a user with multiple messages selected, I want to press `Esc` to exit multi-select mode immediately.
5. As a user triaging multiple threads at once, I want **Bulk Snooze** (with 1h / 4h / Tomorrow 9 AM / Next Week presets) and **Bulk Mute** directly in the floating bulk action bar.
6. As a user with Reduce Motion enabled, I want the bulk bar and smart-select popover transitions to respect `accessibilityReduceMotion`.

## Implementation Decisions

- **Pure Reducer & Models (`BatchSelectionModels.swift`, `BatchTriageL10n.swift`)**:
  - `enum SmartSelectionPreset: String, CaseIterable, Identifiable, Sendable` (`all`, `unread`, `starred`, `sameSender`, `invert`, `clear`).
  - `struct BatchSelectionState: Equatable, Sendable` (`selectedIds: Set<String>`, `focusedId: String?`, `anchorId: String?`).
  - `enum BatchSelectionReducer` with pure static functions `toggleFocused`, `extendRange`, `applyPreset`, `clearMultiSelect`, and `presetMatchCount` — 100% unit-testable without SwiftUI or AppKit.
  - `enum BulkSnoozePreset: String, CaseIterable, Identifiable, Sendable` (`oneHour`, `fourHours`, `tomorrowNineAm`, `nextWeek`) with deterministic target timestamp computation given a reference `Date` and `Calendar`.
  - `BatchTriageL10n` providing 100% EN/ZH key and format-specifier parity.
- **Store Extension (`AppStore+BatchSelection.swift`)**:
  - `batchSnoozeMessages(_ targets: [MessageSummary], preset: BulkSnoozePreset)` and `batchMuteThreads(_ targets: [MessageSummary], muted: Bool)` delegating to existing `AppStore` snooze/mute operations with graceful partial-failure handling and localized summary toast.
- **UI & Keyboard Integration (`BatchSelectionPopoverView.swift`, `MessageListView.swift`)**:
  - Add a subtle `checklist` icon button in the list header bar (next to existing sort/filter controls, hidden in `.scheduled` view) opening the Smart Select popover.
  - Wire `x`, `⇧J`, `⇧K`, and `Esc` key handlers in `MessageListView` guarded against active text fields, sheets, and command palette.
  - Extend `bulkActionBar` with Bulk Snooze (popover) and Bulk Mute toggle buttons while preserving compact capsule spacing and zero label wrapping/clipping.

## Testing Decisions

- **Swift Unit Tests (`BatchSelectionAndTriageTests.swift`)**:
  - `BatchSelectionReducer`: toggling `x` on/off, `⇧J`/`⇧K` contiguous range expansion and contraction around anchor, boundary clamping at start/end of list, empty list safety, `sameSender` case-insensitive matching, `unread`/`starred`/`invert`/`clear` presets, and `Esc` collapse behavior.
  - `BulkSnoozePreset`: deterministic timestamp calculations across timezones and midnight boundaries.
  - `BatchTriageL10n`: 100% EN/ZH key and format-specifier parity.
- **Visual UI QA**:
  - Verify the Smart Select header control, multi-select state, and updated floating `bulkActionBar` (with Bulk Snooze + Bulk Mute) in Light/Dark and EN/ZH via Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`) in `--demo` mode.

## Out of Scope

- Changing `TriageUndoStack` internals or Rust backend RPCs.
- Drag-box marquee selection or cross-folder virtual selection.
