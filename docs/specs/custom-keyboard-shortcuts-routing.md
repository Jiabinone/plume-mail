# Spec: Custom Keyboard Shortcuts Live Runtime Dispatch (`custom-keyboard-shortcuts-routing`)

## 1. Problem Statement
`custom-keyboard-shortcuts-studio-01` shipped 4 keymap presets (`Plume Default`, `Gmail Classic`, `Superhuman Flow`, `Vim Minimal`), conflict detection, live key recording, JSON import/export, and dynamic `?` cheat sheet projection. However, `MainSplitView.swift` (currently 739 lines) still hardcodes `j`, `k`, `h`, `t`, `s`, `?`, and `⌘⇧I` inside `installKeyboardMonitorIfNeeded()`, ignoring `KeyboardShortcutStore.shared.resolvedBindings`. Switching presets or recording custom shortcuts therefore changes the cheat sheet without changing live keyboard triage behavior (closing cleanup queue item `[163]`).

## 2. Solution
1. **Pure Event Matcher (`apple/Sources/PlumeModels/KeyboardShortcutMatcher.swift`)**:
   - Define `KeyEventDescriptor` (`key: String`, `modifiers: KeyModifierMask`, `keyCode: UInt16`, `characters: String`) and `KeyboardShortcutMatchResult` (`.matched(KeyboardActionId)`, `.ambiguousDuplicate([KeyboardActionId], KeyBindingCombo)`, `.none`).
   - Normalize incoming key descriptors consistently with `KeyBindingCombo` (lowercase letter/symbol keys, special keys `return`/`delete`/`space`/`escape`, canonical `KeyModifierMask` ignoring `.capsLock`/`.numericPad`/`.function`).
   - Match against `bindings: [KeyboardActionId: KeyBindingCombo]`, explicitly skipping `excludedActions: Set<KeyboardActionId>` (so `quickSend` and `print` keep their scoped editor/menu handlers cleanly without duplicate dispatch).
   - Detect duplicate conflicts gracefully: if two enabled actions share the exact same combo, return `.ambiguousDuplicate` instead of firing an arbitrary wrong action.
   - Provide `isSingleKeyCombo(_:)` helper so unmodified/shift-only single-key shortcuts are strictly suppressed whenever a text input (`NSText`, `NSTextView`, `NSTextField`) has focus.
2. **Extract & Wire Runtime Monitor (`apple/Sources/PlumeApp/Views/MainSplitView+KeyboardShortcuts.swift`)**:
   - Move `installKeyboardMonitorIfNeeded()`, `removeKeyboardMonitor()`, `executeGoToChordTarget(_:)`, and new `dispatchShortcutAction(_:openWindow:openSettings:)` out of `MainSplitView.swift` into a clean extension file, reducing `MainSplitView.swift` from 739 lines down to ~600 lines (comfortably below the 800-line redline).
   - Call `KeyboardShortcutStore.shared.configureDemoModeIfNeeded(isDemo: store.isDemoMode || store.launchDemoMode)` on appear so `--demo` stays strictly isolated from real `UserDefaults`.
   - Preserve every existing safety guard: skip when `showCommandPalette`, `showEmptyTrashConfirm`, `showBriefingSheet`, `SmartSnoozeController.shared.isPresented` (except Escape dismiss), attached sheets, non-main windows, or text-input focus (for non-command shortcuts).
   - Preserve `g` Go-To chord navigation (`GoToChordController`), `⌘Z` triage undo, `⌘⇧I` Triage Sprint, and `Escape` dismissal.
   - Wire every main-window action in `KeyboardActionId` to its **real existing** `AppStore` / window handler (zero fake stubs):
     - Navigation: `commandPalette`, `nextMessage`, `prevMessage`, `cheatSheet`
     - Actions: `compose`, `reply`, `replyAll`, `forward`, `archive`, `delete`, `toggleRead`, `toggleStar`, `toggleMute`, `snooze`
     - Reading: `zoomIn` (`zoomInReader()`), `zoomOut` (`zoomOutReader()`), `zoomReset` (`resetReaderZoom()`), `translate` (`handleTranslateCycleShortcut()`)
     - AI & Global: `aiSummary` (`triggerAiSummarizeShortcut()`), `aiDraft` (`triggerAiDraftReplyShortcut()`), `syncAll` (`syncAllAccounts()`), `lockApp` (`enterLockPreview()` in demo / `lockAppNow()` otherwise)
   - Intentionally keep `quickSend` (handled directly inside `QuickReplyBarView` / `ComposeWindowView`) and `print` (native menu command) excluded from the main-window list monitor so existing scoped behavior never regresses or double-fires.
   - When `store.selection` is a non-list hub (`tempMail`, `subscriptions`, `attachments`, `scheduled`), allow global actions (`commandPalette`, `cheatSheet`, `compose`, `syncAll`, `lockApp`, `zoomIn`, `zoomOut`, `zoomReset`) while suppressing message-level triage actions (`archive`, `delete`, `toggleRead`, `toggleStar`, `toggleMute`, `snooze`, `reply`, `replyAll`, `forward`, `nextMessage`, `prevMessage`).
   - Show a compact existing toast (`store.presentToast`) if an ambiguous duplicate shortcut is pressed so users immediately know why it was suppressed.

## 3. Non-Goals
- No edits to `KeyboardShortcutModels.swift`, `KeyboardShortcutEngine.swift`, `KeyboardShortcutStore.swift`, `QuickReplyBarView.swift`, or Rust crates.
- No third-party Swift packages.
- Do not intercept native `⌘Q`, `⌘W`, `⌘C`, `⌘V`, `⌘X`, `⌘A`, `⌘,` editing/system commands.

## 4. Verification
- `apple/Tests/PlumeModelsTests/KeyboardShortcutMatcherTests.swift` covering:
  - Exact matching across all 4 presets (`plumeDefault`, `gmailClassic`, `superhumanFlow`, `vimMinimal`) for navigation, triage, reading, zoom, AI, and global actions.
  - Normalized modifier handling (e.g., uppercase shifted chars, special keys `return`/`space`/`escape`).
  - Ambiguous duplicate combo returns `.ambiguousDuplicate` and does not fire an arbitrary winner.
  - `excludedActions` (`quickSend`, `print`) are ignored safely.
  - `isSingleKeyCombo` correctly distinguishes unmodified / shift-only vs `⌘`/`⌃`/`⌥` chords.
  - Custom override takes precedence over preset default (e.g. snooze remapped from `h` to `b`).
- `bash scripts/check-file-lines.sh` passes (with `MainSplitView.swift` shrunk well below 800 lines).
- `swift test --package-path apple --disable-xctest --filter KeyboardShortcutMatcherTests` and `swift build --package-path apple --disable-index-store` succeed.
