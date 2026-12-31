# Ticket 01: Compose Slash Snippets Keyboard Navigation

- **ID**: `compose-slash-keyboard-navigation-01`
- **Spec**: [compose-slash-keyboard-navigation.md](../../specs/compose-slash-keyboard-navigation.md)
- **Type**: Cleanup / Interaction Polish (`is_cleanup: true`)
- **Complexity**: `standard`
- **Touches UI**: `true` (`--open-compose`)

## Owned Paths
- `apple/Sources/PlumeModels/ComposeSnippetEngine.swift`
- `apple/Sources/PlumeModels/ComposeSnippetL10n.swift`
- `apple/Sources/PlumeApp/Views/ComposeSlashSnippetBarView.swift`
- `apple/Tests/PlumeModelsTests/ComposeSnippetEngineTests.swift`
- `docs/specs/compose-slash-keyboard-navigation.md`
- `docs/tickets/compose-slash-keyboard-navigation/01-compose-slash-keyboard-navigation.md`

## Implementation Checklist
1. **`ComposeSnippetEngine.swift`**:
   - Add pure static helpers:
     - `clampedSelectionIndex(_ index: Int, count: Int) -> Int`
     - `moveSelectionIndex(current: Int, count: Int, delta: Int) -> Int` (wrap-around modular arithmetic; returns `0` when `count <= 0`)
     - `selectedTemplate(in templates: [ReplyTemplate], index: Int) -> ReplyTemplate?`
2. **`ComposeSnippetL10n.swift`**:
   - Add EN + ZH-Hans keys for the keyboard shortcut hint in the slash header (e.g., `compose.slash.kbd_hint`: `"↑↓ Navigate · ↵ Insert · Esc Dismiss"` / `"↑↓ 导航 · ↵ 插入 · Esc 收起"`).
   - Ensure `enTable` and `zhHansTable` maintain exact key parity.
3. **`ComposeSlashSnippetBarView.swift`**:
   - Add `@State private var selectedIndex: Int = 0` and `@State private var keyMonitor: Any? = nil`.
   - Clamp/reset `selectedIndex` when `activeSlashQuery?.token`, `slashMatches.map(\.id)`, or `sessionId` changes.
   - Install/remove a scoped local `NSEvent.addLocalMonitorForEvents(matching: .keyDown)` in `.onAppear` / `.onDisappear`.
   - Guard monitor on:
     - `activeSlashQuery != nil`
     - Compose key window (`rawId == "compose" || rawId.hasPrefix("compose-")`)
     - No `.command`, `.option`, `.control` modifiers
     - Not composing IME text: `(keyWindow.firstResponder as? NSTextInputClient)?.hasMarkedText() != true`
   - Handle `↓` (125), `↑` (126), `Return` (36) / Keypad `Enter` (76) / `Tab` (48) when `!slashMatches.isEmpty`, and `Esc` (53) whenever `activeSlashQuery != nil`.
   - Highlight the active row (`index == clampedIndex`) with `palette.accentPrimarySoft`, subtle accent stroke, and a `↵` keycap pill; update `selectedIndex` on hover so mouse & keyboard stay synchronized.
   - Render the localized `compose.slash.kbd_hint` in the slash header with `.lineLimit(1)` and graceful layout so it never crowds or truncates on 660px default compose width.
4. **`ComposeSnippetEngineTests.swift`**:
   - Add unit tests covering `moveSelectionIndex`, `clampedSelectionIndex`, `selectedTemplate`, and `ComposeSnippetL10n` key parity for the new key(s).

## Acceptance Criteria
- `swift test --package-path apple --disable-xctest --filter ComposeSnippetEngineTests` passes.
- `swift build --package-path apple` compiles with zero warnings/errors.
- `bash scripts/check-file-lines.sh` passes (all modified files strictly <= 800 / 1,000 lines).
- Zero modifications outside `owned_paths`.
