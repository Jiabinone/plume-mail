# 01: Triage Action Undo Stack (⌘Z), Inbox Zero Flow & ⌘K Contextual Power Commands

**What to build:** End-to-end keyboard efficiency loop in Plume Mail: a bounded Triage Action Undo Stack (`⌘Z` + floating Undo toast) that accurately restores single and mixed-state batch mutations (archive, delete, read/unread, star, mute, move), a calm Plume Atelier Inbox Zero state with persistent daily triaged counter and quick-jump pills, and contextual selection commands + MRU ranking in the `⌘K` Command Palette, with 100% EN/ZH localization parity.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

## Owned Paths (Strict Boundary)
Only create or modify files within these paths:
- `apple/Sources/PlumeModels/TriageUndoModels.swift`
- `apple/Sources/PlumeModels/TriageFlowL10n.swift`
- `apple/Sources/PlumeApp/State/AppStore.swift`
- `apple/Sources/PlumeApp/Views/TriageUndoToastView.swift`
- `apple/Sources/PlumeApp/Views/InboxZeroStateView.swift`
- `apple/Sources/PlumeApp/Views/MessageListView.swift`
- `apple/Sources/PlumeApp/Views/CommandPaletteView.swift`
- `apple/Tests/PlumeModelsTests/TriageUndoModelsTests.swift`

## Acceptance Criteria

- [ ] **Pure-Swift Undo, Progress & Recents Engine (`TriageUndoModels.swift`)**: Bounded `TriageUndoStack` (max 25 entries, LIFO) capturing exact per-message prior folder/flags; `InboxZeroProgressStore` tracking daily triaged count with calendar-day rollover; `CommandPaletteRecentsStore` tracking bounded MRU command IDs — all covered by unit tests.
- [ ] **AppStore Triage Undo Wiring (`AppStore.swift`)**: Single and batch archive, delete, mark read/unread, star/unstar, mute/unmute, and move push reversible entries onto `triageUndoStack` and update `todayTriagedCount`; `performTriageUndo()` restores exact per-message prior state via RPC and refreshes UI cleanly; auto-dismiss toast timer is properly cancelled on superseding actions.
- [ ] **Floating Undo Toast & Inbox Zero View (`MessageListView` + subviews)**: `TriageUndoToastView` renders cleanly at bottom of message list (coexisting with `bulkActionBar`, honoring `accessibilityReduceMotion`) with `Undo ⌘Z` and dismiss controls; `InboxZeroStateView` renders when Unified Inbox or active Split Inbox tab is empty (without active search), showing today's triaged count and quick-jump pills to remaining Needs Reply / Follow-up / Snoozed views.
- [ ] **⌘K Contextual Power Commands (`CommandPaletteView.swift`)**: Adds a contextual Selected Mail action group (Archive, Toggle Read/Unread, Star/Unstar, Mute Thread, Snooze Later Today/Tomorrow, Undo Last Action `⌘Z` when available), Settings tab shortcuts, and MRU recency boosting.
- [ ] **EN/ZH Parity & Quality Gates**: `TriageFlowL10n` has 100% EN/ZH key & placeholder parity tested in `TriageUndoModelsTests.swift`; `swift test --package-path apple`, `bash scripts/build-macos-app.sh --fast --install`, and Zero-Hijack UI QA (`decision-gate` `ui-qa`) pass across Light/Dark & EN/ZH.
