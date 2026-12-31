# Ticket 01: Inbox Zero Speed-Triage Deck (`inbox-triage-sprint-deck-01`)

## Goal
Implement an end-to-end, keyboard-first **Inbox Zero Speed-Triage Deck** (`TriageSprintEngine` + `TriageSprintL10n` + `TriageSprintSheetView`) wired into `MainSplitView`, `SidebarView`, and `CommandPaletteView+Items`, with full unit tests and `--demo` readiness.

## Owned Paths
- `apple/Sources/PlumeModels/TriageSprintEngine.swift` (new)
- `apple/Sources/PlumeModels/TriageSprintL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/TriageSprintSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MainSplitView.swift` (modify — minimal sheet + `⇧⌘T` + notification wiring)
- `apple/Sources/PlumeApp/Views/CommandPaletteView+Items.swift` (modify — add Start Sprint command item)
- `apple/Sources/PlumeApp/Views/SidebarView.swift` (modify — add compact Sprint launch button in Focus section header)
- `apple/Tests/PlumeModelsTests/TriageSprintEngineTests.swift` (new)
- `docs/specs/inbox-triage-sprint-deck.md`
- `docs/tickets/inbox-triage-sprint-deck/01-inbox-triage-sprint-deck.md`

## Implementation Checklist
1. **Pure-Swift Engine (`TriageSprintEngine.swift`)**:
   - Define `TriageSprintScope` (`unread`, `needsReply`, `recent`), `TriageSprintAction` (`archive`, `delete`, `markRead`, `snooze`, `skip`), `TriageSprintUndoEntry`, `TriageSprintMetrics`, and `TriageSprintSession`.
   - Implement `TriageSprintEngine.buildQueue(messages:scope:vipAddresses:)` prioritizing VIP & unread items deterministically by descending timestamp.
   - Implement `apply(action:now:)`, `toggleStarOnCurrent()`, `undo()`, `remainingCount`, `progressFraction`, and `summary(now:)` with average seconds-per-email calculation.
2. **Bilingual L10n (`TriageSprintL10n.swift`)**:
   - Complete EN and ZH-Hans tables covering header, scope tabs, action labels, snooze presets, keyboard hint bar, empty state, and completion summary.
3. **SwiftUI View (`TriageSprintSheetView.swift`)**:
   - Render top bar (scope segmented picker, progress counter `X / Y`, elapsed pace pill, Close button).
   - Render centered single email card (sender monogram/name, email, relative date, VIP/OTP/Attachment badges, subject, preview text, quick snooze popover for 1h / Tomorrow 9am / Next Week).
   - Render bottom single-key action bar (`E` Archive, `U` Read, `H` Snooze, `S` Star, `R` Reply, `D` Delete, `Space` Skip, `Z` Undo) with keyboard shortcuts and real `AppStore` mutation calls.
   - Render completion summary state when deck is cleared.
   - Respect `accessibilityReduceMotion` and Atelier palette tokens (Light/Dark).
4. **Minimal Integration Wiring**:
   - Define `Notification.Name.plumeOpenTriageSprint` and present `TriageSprintSheetView` via `.sheet` in `MainSplitView.swift` (also bind `⇧⌘T`).
   - Add a compact Sprint icon/pill trigger in `SidebarView.swift` Focus section header.
   - Add "Start Inbox Zero Sprint" command in `CommandPaletteView+Items.swift`.
5. **Tests & Gates**:
   - Write `TriageSprintEngineTests.swift` covering queue building, VIP ordering, all actions, multi-step undo, pace math, and 100% EN/ZH L10n parity.
   - Verify `bash scripts/check-file-lines.sh` passes (all production files ≤ 800 lines, tests ≤ 1,000 lines).
   - Run `swift test --package-path apple --disable-xctest --filter TriageSprintEngineTests` and `swift build --package-path apple`.
