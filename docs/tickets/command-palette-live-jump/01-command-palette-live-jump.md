# Ticket: command-palette-live-jump-01 — Universal Command Palette Live Jump (`⌘K`)

## Objective
Upgrade `CommandPaletteView` (`⌘K`) into a universal keyboard-first launcher supporting live message jumping (0ms local + debounced FTS5 search), custom color label & saved smart view jumping, `>` / `#` / `@` prefix scope filters, and MRU recent commands, with full EN/ZH parity and unit tests.

## Owned Paths (Strict)
- `apple/Sources/PlumeModels/CommandPaletteJumpModels.swift` (new)
- `apple/Sources/PlumeModels/CommandPaletteJumpL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/CommandPaletteView.swift`
- `apple/Sources/PlumeApp/Views/CommandPaletteView+Items.swift`
- `apple/Sources/PlumeApp/Views/CommandPaletteView+LiveJump.swift` (new)
- `apple/Tests/PlumeModelsTests/CommandPaletteJumpTests.swift` (new)

## Implementation Plan
1. Create `CommandPaletteJumpModels.swift` (`CommandPaletteScope`, `CommandPaletteParsedQuery`, `CommandPaletteMruStore`, `CommandPaletteMessageMatcher`) and `CommandPaletteJumpL10n.swift` (EN/ZH parity).
2. Create `CommandPaletteView+LiveJump.swift` to construct dynamic Label, Saved Smart View, MRU Recent, and Live Message `PaletteItem`s, plus cancellation-safe 160ms debounced FTS5 `store.client.searchMessages` lookup and direct message navigation.
3. Update `CommandPaletteView.swift` and `CommandPaletteView+Items.swift` to wire the new `PaletteGroup` sections, scope prefix chips in the footer, MRU recording on command execution, and task cleanup on disappear (keeping both files well under 800 lines).
4. Add `CommandPaletteJumpTests.swift` verifying query parsing, MRU ring behavior, local/remote deduplication, and EN/ZH localization parity.
5. Verify compilation, Swift tests, file-size redlines, and Zero-Hijack UI visual QA.

## Verification
- `bash scripts/build-macos-app.sh --fast --install`
- `swift test --package-path apple --disable-xctest --filter CommandPaletteJumpTests`
- `bash scripts/check-file-lines.sh`
- Zero-Hijack UI verification (`--view unified_inbox`) + `decision-gate`
