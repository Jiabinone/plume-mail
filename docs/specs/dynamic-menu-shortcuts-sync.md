# Native macOS Menu Bar Dynamic Keyboard Shortcut Sync

## Problem Statement

Plume Mail ships a flagship **Custom Keyboard Shortcuts Studio** with four presets (**Plume Default**, **Gmail**, **Superhuman**, **Vim Minimal**) and live runtime dispatch in `MainSplitView+KeyboardShortcuts.swift`. However, `PlumeApp.swift` still declares **static hardcoded `.keyboardShortcut(...)`** modifiers on its native macOS `CommandGroup` and `CommandMenu` items (`⌘N`, `⌘P`, `⌘R`, `⇧⌘R`, `⇧⌘F`, `⌘U`, `⇧⌘L`, `⇧⌘M`, `⌘E`, `⇧⌘H`, `⌘⌫`, `⇧⌘T`, `⇧⌘S`, `⌥⌘R`, `⌥⌘↓`, `⌥⌘↑`, `⇧⌘N`, `⌃⌘L`, `⌘K`, `⌘/`, `⌘=`, `⌘-`, `⌘0`).

As flagged in `CLOSING_CLEANUP_QUEUE` `[172]`, switching to Gmail, Superhuman, Vim Minimal, or custom bindings causes two concrete bugs:
1. The native macOS menu bar continues displaying stale hardcoded `⌘` glyphs that contradict the active preset/overrides.
2. Pressing an old hardcoded `⌘` shortcut (e.g., `⌘E` or `⌘U`) still fires the menu item even after the user remapped that action to a single-key chord (`e`, `u`) or a different combo.

## Solution

Introduce a pure-Swift **`MenuShortcutResolver`** (`PlumeModels`) and a lightweight SwiftUI helper (`MenuShortcutCommandHelpers.swift`) so every `KeyboardActionId`-backed menu command in `PlumeApp.swift` derives both its live AppKit `.keyboardShortcut(...)` binding and its display title hint reactively from `KeyboardShortcutStore.shared`:

1. **Pure Resolution Rules (`MenuShortcutResolver.swift`)**:
   - Maps `KeyBindingCombo` → `MenuShortcutDescriptor` (`keyToken: MenuKeyToken`, `modifiers: KeyModifierMask`) covering single printable characters (`a`–`z`, `0`–`9`, `/`, `=`, `-`, etc.) and special keys (`return`, `delete`, `space`, `escape`, `tab`, `up`, `down`, `left`, `right`).
   - **Critical macOS Safety Rule**: Only exposes a native AppKit menu `.keyboardShortcut(...)` when `combo.modifiers.contains(.command)` AND the combo is NOT mapped to a conflicting/empty key. When an action is bound to a single-key or non-Command chord (e.g. `e`, `j`, `k`, `x`, `⌃P`, `⌥S` — handled by `MainSplitView+KeyboardShortcuts.swift`), `MenuShortcutResolver` returns `nativeShortcut = nil` so AppKit never intercepts text input or fires stale hardcoded `⌘` commands!
   - Provides `formattedMenuTitle(baseTitle:actionId:bindings:)` which keeps the title untouched when a native `⌘` shortcut is shown in the right-hand menu gutter, and appends a subtle live key glyph suffix (`"  (\(combo.displayString))"`) when the active binding is a non-Command/single-key shortcut so users can always discover their active Gmail/Superhuman/Vim key directly in the menu bar.
   - Deduplicates native menu shortcut conflicts defensively: if two actions somehow resolve to the exact same Command signature, only the higher-priority menu item keeps the native shortcut.
2. **SwiftUI View Helpers (`MenuShortcutCommandHelpers.swift`)**:
   - `extension View { func plumeDynamicShortcut(_ actionId: KeyboardActionId, bindings: [KeyboardActionId: KeyBindingCombo]) -> some View }` applying `.keyboardShortcut(KeyEquivalent, modifiers:)` conditionally via `MenuShortcutResolver`.
   - Helper `plumeMenuTitle(_ baseTitle: String, actionId: KeyboardActionId, bindings: [KeyboardActionId: KeyBindingCombo]) -> String` and `EventModifiers` / `KeyEquivalent` conversion.
3. **`PlumeApp.swift` Integration (currently 435 lines)**:
   - Reads `let activeBindings = KeyboardShortcutStore.shared.resolvedBindings` inside `.commands { ... }` (because `KeyboardShortcutStore` is `@Observable`, SwiftUI automatically updates the native menu bar the instant the user switches presets or edits any override!).
   - Replaces static `.keyboardShortcut(...)` on all `KeyboardActionId`-backed menu items (23 actions: `.compose`, `.print`, `.reply`, `.replyAll`, `.forward`, `.toggleRead`, `.toggleStar`, `.toggleMute`, `.archive`, `.snooze`, `.delete`, `.translate`, `.aiSummary`, `.aiDraft`, `.zoomIn`, `.zoomOut`, `.zoomReset`, `.nextMessage`, `.prevMessage`, `.syncAll`, `.lockApp`, `.commandPalette`, `.cheatSheet`) with `plumeDynamicShortcut` and `plumeMenuTitle`.
   - Leaves non-customizable static items (`menu.ai_todos` `⇧⌘D`, `deeplink.menu.copy_markdown_link` `⇧⌘C`, `⌘1–⌘5`, `⌃1–⌃4`) completely intact.
   - Calls `KeyboardShortcutStore.shared.configureDemoModeIfNeeded(isDemo: store.isDemoMode || store.launchDemoMode)` safely on launch.

## User Stories

1. As a power user switching from Plume Default to **Gmail**, **Superhuman**, or **Vim Minimal**, I want the macOS menu bar to immediately reflect my active preset (clearing stale `⌘E`/`⌘R`/`⌘U` shortcuts and showing subtle `(E)`/`(R)`/`(U)` hints for single-key bindings).
2. As a user who remapped **Snooze** from `⇧⌘H` to `B`, I want pressing `⇧⌘H` to stop accidentally opening Snooze via the menu bar.
3. As a user running custom Command-based overrides (e.g. remapping **Archive** to `⌥⌘A`), I want the native Mail menu to display `⌥⌘A` and trigger Archive reliably.
4. As a user typing inside Search or Compose, I want single-key or non-Command shortcuts never registered as native AppKit menu shortcuts so typing never triggers accidental mail commands.

## Implementation Decisions

- Keep `MenuShortcutResolver` 100% pure (Foundation only, zero AppKit/SwiftUI imports) so `MenuShortcutResolverTests` runs instantaneously in `PlumeModelsTests`.
- Strictly preserve `isEditingTextInput` guards inside `PlumeApp.swift` menu actions.
- Respect `.quickSend` (handled inside Compose) — excluded from main menu bar commands.
- Zero changes to `MainSplitView+KeyboardShortcuts.swift`, `KeyboardShortcutStore.swift`, or Rust crates.
- Zero new L10n keys needed: existing localized menu titles are reused verbatim, and keyboard glyph hints (`E`, `J`, `K`, `⌃P`, `⌥S`) are locale-invariant symbols.

## Testing Decisions

- **Unit Tests (`MenuShortcutResolverTests.swift`)**:
  - `plumeDefault` preset produces exact native Command shortcuts for all 23 menu-mapped `KeyboardActionId`s (matching legacy `PlumeApp.swift` bindings 1-to-1).
  - `gmail`, `superhuman`, and `vimMinimal` presets clear `nativeShortcut` for single-key / non-Command bindings (`e`, `j`, `k`, `x`, `r`, `u`, etc.) so stale `⌘` shortcuts cannot fire, and format `formattedMenuTitle` with `(E)` / `(J)` hints cleanly.
  - Custom override mapping `archive` to `⌥⌘A` produces `nativeShortcut` with `[.option, .command]` and key `"a"`, and omits the parenthetical suffix from the menu title.
  - Special keys (`delete`, `up`, `down`, `return`, `space`, `escape`, `tab`, `/`, `=`, `-`, `0`) convert accurately to `MenuKeyToken`.
  - Conflict deduplication: when two actions share the same Command signature, only one receives the native shortcut.
  - Empty/invalid key gracefully returns `nativeShortcut == nil`.
- **Visual QA**: Verify `--demo --view unified_inbox` and `--demo --open-settings general` in Light/Dark and EN/ZH-Hans without regressions.

## Out of Scope

- Changing `MainSplitView+KeyboardShortcuts.swift` dispatch logic or adding `ai_todos` / `go-to` chords into `KeyboardActionId`.
- Modifying `ShortcutsCatalog` or `KeyboardShortcutsStudioSheetView.swift`.
