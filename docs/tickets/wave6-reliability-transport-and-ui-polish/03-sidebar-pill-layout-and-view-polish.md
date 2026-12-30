# 03: Sidebar Offline Queue Pill Layout Fix, Cancellable Focus Tasks & Subview Motion/Formatter Polish

**What to build:** Fix the default-width sidebar truncation on the mixed offline queue indicator in both EN and ZH, replace per-render `RelativeDateTimeFormatter` allocations in Connection diagnostics cards with a shared locale-aware cached formatter, unify remaining subview animations with `@Environment(\.accessibilityReduceMotion)`, and replace uncancelled `DispatchQueue.main.asyncAfter` focus timers in Command Palette and Daily Briefing with lifecycle-cancelled SwiftUI tasks.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

## Acceptance Criteria

- [ ] **Zero-truncation sidebar offline queue pill (`apple/Sources/PlumeApp/Views/SyncProgressViews.swift`)**:
  - Redesign `offlineQueueIndicator(for:)` so that at default sidebar width (~216pt), all three states (pending-only, failed-only, and mixed pending + failed as shown in `--demo`) display cleanly with **zero ellipsis truncation** in both English and Simplified Chinese, while keeping the Inspect action easily clickable and providing a descriptive `.help(...)` tooltip and accessibility label.
  - No new sidebar items or surface entrypoints are added.
- [ ] **Cached locale-aware relative time formatting (`StorageAndSyncHealthView.swift`, `OfflineQueueSectionView.swift`)**:
  - Replace per-render `RelativeDateTimeFormatter()` allocations in `StorageAndSyncHealthView` and `OfflineQueueSectionView` with a lightweight shared locale-keyed cached formatter helper (safe on `@MainActor`, adapting immediately when `store.effectiveLocaleCode` changes).
- [ ] **Reduce-Motion compliance in subviews (`StorageAndSyncHealthView.swift`, `ThreadTimelineView.swift`, `SenderDossierPopover.swift`, `ReplyTemplatesPopover.swift`)**:
  - Ensure all hover, scroll, and feedback banner animations in these four views respect `@Environment(\.accessibilityReduceMotion)` via `PlumeMotion.adaptive` or `PlumeMotion.perform` (including `StorageAndSyncHealthView` feedback banner, `ThreadTimelineView` header/row hover & scroll-to-current, `SenderDossierPopover` recent-row hover, and `ReplyTemplatesPopover` row hover).
- [ ] **Lifecycle-cancelled focus restoration (`InboxBriefingSheet.swift`, `CommandPaletteView.swift`)**:
  - Replace raw `DispatchQueue.main.asyncAfter` focus closures with structured SwiftUI `.task` / cancellable `Task` blocks that check `Task.isCancelled` before setting `@FocusState`, preventing stale focus mutations after rapid dismissal.
- [ ] **Automated & Visual UI-QA verification**:
  - Add `apple/Tests/PlumeAppTests/ViewPolishRegressionTests.swift` verifying the cached relative-time formatter across EN and ZH locales (past and future timestamps, locale switching) and offline queue sidebar status formatting invariants.
  - Zero third-party Swift dependencies; `swift test --package-path apple` passes.
  - Verify via Zero-Hijack Peekaboo (`--demo`) + `decision-gate` (`ui-qa`) across Light/Dark × EN/ZH that the sidebar offline queue pill renders with zero truncation and Settings → Connection passes visual craft checks cleanly.
