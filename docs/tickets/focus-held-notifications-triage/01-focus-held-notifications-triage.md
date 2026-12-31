# Ticket 01: Focus Mode 2.0 — Held Notifications Catch-Up & Batch Triage

## Goal
Turn the passive held-notifications list inside `FocusModePopoverView` into an actionable **Focus Catch-Up & Batch Triage** surface with Priority vs. Regular tiering, inline per-row triage (Mark Read / Archive / Snooze 1h / Open), one-click batch catch-up (Mark All Read / Archive Regular / Clear), EN/ZH localization parity, `--demo` in-memory seed support, and unit tests.

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeModels/FocusCatchUpEngine.swift` (new)
- `apple/Sources/PlumeModels/FocusCatchUpL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/FocusHeldTriageSectionView.swift` (new)
- `apple/Sources/PlumeApp/Views/FocusModePopoverView.swift` (modify — delegate held section to `FocusHeldTriageSectionView`)
- `apple/Sources/PlumeApp/State/FocusModeController.swift` (modify — add `removeHeldNotifications(ids:)` and in-memory `seedDemoHeldIfNeeded(messages:isDemoMode:)`)
- `apple/Tests/PlumeModelsTests/FocusCatchUpEngineTests.swift` (new)
- `docs/specs/focus-held-notifications-triage.md`
- `docs/tickets/focus-held-notifications-triage/01-focus-held-notifications-triage.md`

## Implementation Plan (TDD)
1. **Red — Unit Tests (`FocusCatchUpEngineTests.swift`)**:
   - Write unit tests for `FocusCatchUpEngine.classify`, `filter`, `summarize`, `markAllReadTargets`, `archiveRegularTargets`, `demoHeldNotifications`, and `FocusCatchUpL10n` EN/ZH key + placeholder parity.
2. **Green — Pure-Swift Engine & L10n (`PlumeModels`)**:
   - Implement `FocusCatchUpEngine.swift` and `FocusCatchUpL10n.swift` (zero third-party deps, strict Sendable/Equatable models).
3. **Controller Support (`FocusModeController.swift`)**:
   - Add `removeHeldNotifications(ids: Set<String>)` and in-memory `seedDemoHeldIfNeeded(messages: [MessageSummary], isDemoMode: Bool)` (never persists demo items to `UserDefaults`; tracks a `hasSeededDemoHeld` flag so once cleared by the user in demo mode it doesn't unexpectedly respawn).
4. **SwiftUI Catch-Up Section (`FocusHeldTriageSectionView.swift` & `FocusModePopoverView.swift`)**:
   - Build `FocusHeldTriageSectionView` with:
     - Header count + Tier filter pills (`All`, `Priority`, `Regular`) with live counts.
     - Compact batch action row (`Mark All Read`, `Archive Regular`, `Clear`) with disabled states when target count is 0 and transient feedback pill.
     - Per-row Priority indicator badge + hover/focus inline action buttons (`Mark Read`, `Archive`, `Snooze 1h`, `Open`) wired to `AppStore` (`setMessagesRead`, `archiveMessages`, `snoozeMessage`, and `onOpenMessage`).
   - Wire `FocusHeldTriageSectionView` into `FocusModePopoverView.swift` (replacing the old inline `heldSection` and `HeldNotificationRowButton`, keeping `FocusModePopoverView.swift` compact and under 600 lines).
   - Call `controller.seedDemoHeldIfNeeded(messages: store.messages, isDemoMode: store.isDemoMode || store.launchDemoMode)` on `.task` in `FocusHeldTriageSectionView`.
5. **Verification**:
   - Run `bash scripts/check-file-lines.sh` (all modified/new files ≤ 800/1000 lines).
   - Run `swift test --package-path apple --disable-xctest --filter FocusCatchUpEngineTests` and `swift build --package-path apple`.

## Acceptance Criteria
- [ ] Priority vs. Regular tiering accurately elevates VIP, `needsReply`, and starred messages.
- [ ] Inline row buttons (Mark Read, Archive, Snooze 1h, Open) mutate mailbox state via `AppStore` and remove the triaged row from the held queue.
- [ ] Batch **Archive Regular** only archives `.regular` items and preserves `.priority` items.
- [ ] `--demo` mode displays realistic held notifications bound to real demo messages without touching `UserDefaults`.
- [ ] 100% EN / ZH-Hans localization parity verified by unit test.
- [ ] Zero file-size redline violations and clean `swift build` + `FocusCatchUpEngineTests`.
