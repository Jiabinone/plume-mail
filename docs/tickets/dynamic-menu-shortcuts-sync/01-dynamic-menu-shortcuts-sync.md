# Ticket: dynamic-menu-shortcuts-sync-01

## Goal
Implement **Native macOS Menu Bar Dynamic Keyboard Shortcut Sync** per [dynamic-menu-shortcuts-sync.md](../../specs/dynamic-menu-shortcuts-sync.md), resolving `CLOSING_CLEANUP_QUEUE` `[172]` so `PlumeApp.swift`'s native menus dynamically reflect and enforce `KeyboardShortcutStore.shared` presets and custom overrides.

## Owned Paths (Strictly Disjoint)
- `apple/Sources/PlumeModels/MenuShortcutResolver.swift` (new)
- `apple/Sources/PlumeApp/Views/MenuShortcutCommandHelpers.swift` (new)
- `apple/Sources/PlumeApp/PlumeApp.swift` (edit: keep <= 800 lines)
- `apple/Tests/PlumeModelsTests/MenuShortcutResolverTests.swift` (new)

## Acceptance Criteria
1. `MenuShortcutResolver` (pure Foundation in `PlumeModels`) resolves every `KeyboardActionId` in `menuActionPriorityOrder` (all 23 actions wired in `PlumeApp.swift`, excluding `.quickSend`) into `ResolvedMenuShortcut(nativeShortcut: MenuShortcutDescriptor?, titleHint: String?)`.
2. Only bindings containing `.command` (and non-empty valid keys) emit `nativeShortcut`; single-key or non-Command chords (`e`, `j`, `k`, `⌃P`, `⌥S`) emit `nativeShortcut == nil` and supply `titleHint` so `formattedMenuTitle` appends `"  (\(hint))"` cleanly without needing extra L10n keys.
3. Defensive deduplication ensures no two menu items ever emit identical native Command signatures.
4. `MenuShortcutCommandHelpers.swift` maps `MenuKeyToken` & `KeyModifierMask` to SwiftUI `KeyEquivalent` & `EventModifiers` and exposes `.plumeDynamicShortcut(_:bindings:)` and `plumeMenuTitle(_:actionId:bindings:)`.
5. `PlumeApp.swift` reads `KeyboardShortcutStore.shared.resolvedBindings` inside `.commands { ... }` (updating reactively when presets/overrides change), replaces static `.keyboardShortcut(...)` on all 23 `KeyboardActionId`-backed menu items, leaves `menu.ai_todos` (`⇧⌘D`), `deeplink.menu.copy_markdown_link` (`⇧⌘C`), `⌘1–⌘5`, and `⌃1–⌃4` intact, and stays strictly <= 800 lines.
6. `MenuShortcutResolverTests.swift` verifies `plumeDefault` 1-to-1 parity, `gmail`/`superhuman`/`vimMinimal` non-Command suppression + hints, custom Command overrides, special keys, conflict deduplication, and empty/invalid key safety.
7. Zero third-party dependencies; `swift build` and `swift test --filter MenuShortcutResolverTests` pass cleanly.
