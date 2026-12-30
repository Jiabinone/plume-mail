# Triage Action Undo Stack (⌘Z), Inbox Zero Flow & ⌘K Contextual Power Commands

## Problem Statement

High-velocity email users rely on rapid keyboard triage (`⌘E` archive, `⌘⌫` delete, `⌘U` toggle read, `⇧⌘L` star, `⇧⌘M` mute, and bulk multi-select actions) and `⌘K` command execution. Today, Plume Mail has Undo Send for outgoing messages, but lacks:
1. A **Triage Action Undo Stack (`⌘Z`)** for reversing accidental single or batch archive, delete, read/unread, star, mute, or move mutations.
2. A rewarding, actionable **Inbox Zero Flow** when the user clears their Unified Inbox or active Split Inbox tab (instead of a bare generic empty state).
3. **Contextual message/batch actions and recency ranking** in the `⌘K` Command Palette so power users can execute triage, snooze, undo, and settings jumps without lifting their hands from the keyboard.

## Solution

Deliver a cohesive keyboard-first efficiency upgrade across `PlumeModels`, `AppStore`, `MessageListView`, and `CommandPaletteView`:
- Build a bounded, deterministic **Triage Undo Stack** (`TriageUndoStack`) that captures exact prior per-message states (original folder, prior read/starred/muted flags) for single and bulk mutations and reverses them accurately via existing RPCs on `⌘Z` or toast click.
- Display a sleek floating **Triage Undo Toast** (`TriageUndoToastView`) at the bottom of the message list with action summary, `Undo ⌘Z` button, and auto-dismiss timer (cleanly coordinated with the bulk selection bar and respecting `accessibilityReduceMotion`).
- Track daily triaged message count in a persistent local **Inbox Zero Progress Store** (`InboxZeroProgressStore`, keyed by local calendar day) and render a calm, Plume Atelier **Inbox Zero State** (`InboxZeroStateView`) whenever the active inbox view/tab is cleared, complete with today's triaged count and one-click jump pills to remaining Needs Reply / Follow-up / Snoozed views.
- Upgrade the **`⌘K` Command Palette** (`CommandPaletteView`) with a **Current Selection** contextual action group (Archive, Toggle Read/Unread, Star/Unstar, Mute Thread, Snooze Later Today / Tomorrow, Undo Last Action `⌘Z`), Settings tab shortcuts, and persistent MRU recent-command boosting.

## User Stories

1. As a fast keyboard user, I want to press `⌘Z` (or click Undo on a brief floating toast) after accidentally archiving, deleting, marking read/unread, starring, or muting a message, so that it is immediately restored to its exact previous state.
2. As a user performing bulk triage on 10 selected messages with mixed read/unread states, I want undoing the bulk mark-read action to restore each individual message's original read/unread state rather than blindly flipping all 10.
3. As a user who just cleared my Unified Inbox (or current Split Inbox tab), I want to see a calm, refined Inbox Zero view showing how many emails I triaged today and offering quick jumps to Needs Reply, Follow-up, or Snoozed items, so that clearing my inbox feels clear and actionable.
4. As a power user living in `⌘K`, I want to run contextual actions on the currently selected message or multi-selection (Archive, Toggle Read, Star, Mute, Snooze, Undo Last Action) directly from the Command Palette, so that I don't have to memorize every shortcut.
5. As a repeat `⌘K` user, I want my most recently used commands to rank higher when the query is empty or ties occur, so that frequent workflows take fewer keystrokes.
6. As a user typing inside the search bar or another text field, I want `⌘Z` to perform normal text undo rather than hijacking into triage undo.
7. As a user testing Plume in `--demo` mode, I want archiving/toggling messages to push onto the Undo stack, show the floating Undo toast, reverse cleanly on Undo, and transition smoothly into the Inbox Zero view when all inbox items are cleared.
8. As a bilingual user, I want all Undo toast labels, Inbox Zero copy, and new `⌘K` contextual commands in both English and Simplified Chinese with 100% parity.

## Implementation Decisions

- **Pure Swift Triage Undo & Progress Models (`PlumeModels`)**:
  - `TriageUndoActionKind`: `.archive`, `.delete`, `.setRead(Bool)`, `.setStarred(Bool)`, `.setMuted(Bool)`, `.move(toFolder: String)`.
  - `TriageUndoItemSnapshot`: captures `messageId`, `accountId`, `previousFolder`, `wasRead`, `wasStarred`, `wasMuted`.
  - `TriageUndoEntry`: `id`, `kind`, `items: [TriageUndoItemSnapshot]`, `createdAt: Date`.
  - `TriageUndoStack`: value-type bounded stack (`maxCapacity = 25`), supporting `push`, `pop`, `peek`, `clear`, `isEmpty`, `count`.
  - `InboxZeroProgressStore`: `UserDefaults`-backed daily counter (`yyyy-MM-dd` local day key) with `recordTriaged(count:)`, `revertTriaged(count:)`, and `todayCount(for: Date)` (injectable `UserDefaults` for deterministic unit tests).
  - `CommandPaletteRecentsStore`: `UserDefaults`-backed bounded MRU list (`maxCapacity = 10`) with `recordUse(commandId:)` and `recencyRank(for:)` for deterministic tie-breaking/boosting in `⌘K`.
  - Self-contained `TriageFlowL10n` enum with 100% EN/ZH key and format-specifier parity.
- **AppStore Wiring (`AppStore.swift`)**:
  - Add `triageUndoStack`, `activeTriageUndoEntry`, `isPerformingTriageUndo`, and `todayTriagedCount` observable state.
  - Capture snapshots before executing single & bulk triage operations (archive, delete, mark read/unread, star/unstar, mute/unmute, move) and push onto `triageUndoStack` only after the operation succeeds (or is queued offline).
  - Manage a cancellable 8-second auto-dismiss `Task` for `activeTriageUndoEntry` (cancelling any prior timer on new push or view teardown).
  - Implement `performTriageUndo()` which pops the top entry, restores each message's exact prior folder/flags via existing RPCs, updates `todayTriagedCount`, refreshes list & counts, and handles partial/error states gracefully without swallowing errors.
- **UI Components (`MessageListView`, `CommandPaletteView`, new subviews)**:
  - `TriageUndoToastView`: floating Plume Atelier pill at the bottom of `MessageListView` showing localized action summary (singular/plural), `Undo` button with `⌘Z` keycap badge, and close button; stacks cleanly above `bulkActionBar` when multi-selecting and respects `accessibilityReduceMotion`.
  - `InboxZeroStateView`: shown in `MessageListView` when viewing Unified Inbox (or any Split Inbox tab) with empty results and no active search filter; displays calm icon badge, localized Inbox Zero title/subtitle, today's triaged pill (when > 0), and quick-jump buttons for non-zero Needs Reply / Follow-up / Snoozed counts.
  - `CommandPaletteView`: adds a **Selected Mail** section when a message or multi-selection is active (Archive, Toggle Read/Unread, Star/Unstar, Mute Thread, Snooze Later Today, Snooze Tomorrow, Undo Last Triage when stack is non-empty), plus MRU recording on every executed command and recency boost in filtering.

## Testing Decisions

- **Pure Swift Unit Tests (`TriageUndoModelsTests`)**:
  - `TriageUndoStack` LIFO order, max-capacity eviction (25), empty pop safety, mixed-state snapshot preservation.
  - `InboxZeroProgressStore` increment, decrement (clamped at 0), and day-rollover reset across calendar dates.
  - `CommandPaletteRecentsStore` MRU deduplication, move-to-front, and max-capacity truncation.
  - 100% EN/ZH key and format-placeholder parity for `TriageFlowL10n`.
- **Visual UI QA**:
  - Zero-Hijack Peekaboo capture of main window (`MessageListView` with Undo Toast / Inbox Zero state and `⌘K` Command Palette) in Light/Dark and EN/ZH scored with `decision-gate` (`ui-qa`).

## Out of Scope

- Persisting the Triage Undo Stack across full app restarts (undo stack is intentionally session-scoped).
- Undoing permanent "Empty Trash" destructive purges (already guarded by confirmation alert).
- Rewriting 10k-row list pagination or virtualized section caching (explicitly excluded).

## Further Notes

- Ensure `⌘Z` triage undo never intercepts `NSTextView` / `TextField` text editing undo when a text input has focus.
