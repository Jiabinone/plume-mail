# Ticket: custom-keyboard-shortcuts-routing-01

**Spec**: [custom-keyboard-shortcuts-routing.md](../../specs/custom-keyboard-shortcuts-routing.md)
**Complexity**: `standard`
**Touches UI**: `true` (`--view unified_inbox`)

## Owned Paths
- `apple/Sources/PlumeModels/KeyboardShortcutMatcher.swift` (new)
- `apple/Sources/PlumeApp/Views/MainSplitView.swift` (edit — extract keyboard monitor, shrink from 739 → ~600 lines)
- `apple/Sources/PlumeApp/Views/MainSplitView+KeyboardShortcuts.swift` (new)
- `apple/Tests/PlumeModelsTests/KeyboardShortcutMatcherTests.swift` (new)

## Acceptance Criteria
1. Create `KeyboardShortcutMatcher.swift` with `KeyEventDescriptor`, `KeyboardShortcutMatchResult`, `isSingleKeyCombo(_:)`, and deterministic `match(event:bindings:excludedActions:)`.
2. Handle all 4 presets cleanly with zero internal conflicts; return `.ambiguousDuplicate` when two non-excluded actions collide on the same combo.
3. Extract `executeGoToChordTarget`, `installKeyboardMonitorIfNeeded`, and `removeKeyboardMonitor` from `MainSplitView.swift` into `MainSplitView+KeyboardShortcuts.swift`.
4. Read `KeyboardShortcutStore.shared.resolvedBindings` dynamically inside the local `NSEvent` keyDown monitor and call `configureDemoModeIfNeeded(isDemo:)` on appear.
5. Wire all 22 main-window actions (`commandPalette`, `nextMessage`, `prevMessage`, `cheatSheet`, `compose`, `reply`, `replyAll`, `forward`, `archive`, `delete`, `toggleRead`, `toggleStar`, `toggleMute`, `snooze`, `zoomIn`, `zoomOut`, `zoomReset`, `translate`, `aiSummary`, `aiDraft`, `syncAll`, `lockApp`) to real existing `AppStore` / SwiftUI window actions. Exclude `quickSend` and `print` so scoped editors/native menus keep working cleanly.
6. Preserve `GoToChordController` (`g` chord), `⌘Z` triage undo, `⌘⇧I` Triage Sprint, `Escape` dismissal, text-input focus guard, and modal/sheet suppression guards.
7. Global actions remain active on non-list hubs (`tempMail`, `subscriptions`, `attachments`, `scheduled`), while message-level triage actions are safely gated.
8. Add comprehensive unit tests in `KeyboardShortcutMatcherTests.swift`.
9. Verify `bash scripts/check-file-lines.sh`, `swift test --package-path apple --disable-xctest --filter KeyboardShortcutMatcherTests`, and `swift build --package-path apple --disable-index-store`.
