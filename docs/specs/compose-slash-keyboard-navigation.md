# Compose Slash Snippets — Keyboard Navigation Spec

## 1. Background & Problem
`compose-slash-snippets-and-variables-01` introduced the inline `/` slash-command suggestion panel (`ComposeSlashSnippetBarView`) in the macOS Compose window. Currently, users must take their hands off the keyboard and click a suggestion row with the mouse to insert a template, which breaks keyboard-first email drafting flow.

This cleanup spec completes the keyboard navigation follow-up tracked in `CLOSING_CLEANUP_QUEUE` (`[15]`): `↑` / `↓` selection movement, `Return` / `Tab` insertion of the highlighted template, and `Esc` dismissal, while strictly preserving CJK IME composition safety (`hasMarkedText()`).

## 2. Goals & Non-Goals
### Goals
1. **Pure-Swift selection navigation helpers (`ComposeSnippetEngine`)**:
   - Add deterministic, wrap-around index navigation utilities (`moveSelectionIndex(current:count:delta:)`, `clampedSelectionIndex(_:count:)`, `selectedTemplate(in:index:)`) with full unit test coverage.
2. **Scoped macOS key-event handling (`ComposeSlashSnippetBarView`)**:
   - Install a local `NSEvent.addLocalMonitorForEvents(matching: .keyDown)` while the slash suggestion bar is mounted (and tear it down cleanly on `onDisappear`).
   - Intercept only when ALL guards pass:
     - `activeSlashQuery != nil`;
     - `NSApp.keyWindow` is a compose window (`identifier == "compose"` or prefix `"compose-"`);
     - No modifier keys (`command`, `option`, `control`) are held;
     - The active first responder is **not** composing IME marked text (`(keyWindow.firstResponder as? NSTextInputClient)?.hasMarkedText() != true`).
   - Supported keys when `slashMatches` is non-empty:
     - `↓` (keyCode `125`): move selection down (wrap around to `0`); consume event (`return nil`).
     - `↑` (keyCode `126`): move selection up (wrap around to `count - 1`); consume event (`return nil`).
     - `Return` (keyCode `36`), Keypad `Enter` (keyCode `76`), or `Tab` (keyCode `48`): insert currently selected template via `insertSlashTemplate(_:query:)`; consume event (`return nil`).
   - Supported key whenever `activeSlashQuery != nil` (even if `slashMatches` is empty):
     - `Esc` (keyCode `53`): dismiss the suggestion panel (`dismissedSlashBody = bodyText`); consume event (`return nil`).
3. **Visual polish & EN/ZH localization (`ComposeSlashSnippetBarView` + `ComposeSnippetL10n`)**:
   - Highlight the active row (`selectedIndex`) with `palette.accentPrimarySoft` background, a subtle `1pt` `palette.accentPrimary.opacity(...)` border, and a compact `↵` keycap indicator on the active row.
   - Sync mouse hover with `selectedIndex` so pointer and keyboard feel unified without conflicting highlights.
   - Reset `selectedIndex = 0` whenever the active slash query token changes, the match list changes, or `sessionId` changes.
   - Show a compact localized keyboard hint caption in the slash suggestions header (`↑↓ Navigate · ↵ Insert · Esc Dismiss` / `↑↓ 导航 · ↵ 插入 · Esc 收起`).

### Non-Goals
- Do not modify `ComposeWindowView+Toolbar.swift`, `ReplyTemplatesPopover`, or any files outside `owned_paths`.
- Do not introduce any third-party Swift dependencies.

## 3. Architecture & File Budget
- `apple/Sources/PlumeModels/ComposeSnippetEngine.swift` (~371 -> ~410 lines, <= 800)
- `apple/Sources/PlumeModels/ComposeSnippetL10n.swift` (~62 -> ~70 lines, <= 800)
- `apple/Sources/PlumeApp/Views/ComposeSlashSnippetBarView.swift` (~452 -> ~570 lines, <= 800)
- `apple/Tests/PlumeModelsTests/ComposeSnippetEngineTests.swift` (~211 -> ~290 lines, <= 1,000)

## 4. Verification Plan
1. Unit tests (`swift test --package-path apple --disable-xctest --filter ComposeSnippetEngineTests` and localization parity check):
   - Wrap-around `moveSelectionIndex` for `delta = +1`, `delta = -1`, empty list (`count == 0`), single item (`count == 1`), and out-of-bounds `current`.
   - `clampedSelectionIndex` and `selectedTemplate(in:index:)` edge cases.
   - EN/ZH key parity in `ComposeSnippetL10n`.
2. Build verification: `swift build --package-path apple`.
3. Visual verification (post-merge / demo mode): `--demo --open-compose` with `PLUME_DEMO_SLASH_SNIPPETS=slash` across Light/Dark × EN/ZH-Hans confirming the active row highlight, `↵` keycap badge, and compact header hint have zero truncation or clipping.
