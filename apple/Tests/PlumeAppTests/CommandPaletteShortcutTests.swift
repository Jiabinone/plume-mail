import Testing
@testable import PlumeApp
import PlumeTriageKit

@Suite("Command Palette Shortcut Tests")
@MainActor
struct CommandPaletteShortcutTests {
    @Test func configuredCommandsFollowEachPreset() {
        let plumeBindings = KeyboardShortcutEngine.resolveBindings(preset: .plumeDefault, overrides: [:])
        let gmailBindings = KeyboardShortcutEngine.resolveBindings(preset: .gmailClassic, overrides: [:])

        #expect(CommandPaletteShortcutPresentation.shortcut(actionId: .compose, bindings: plumeBindings) == "⌘N")
        #expect(CommandPaletteShortcutPresentation.shortcut(actionId: .syncAll, bindings: plumeBindings) == "⇧⌘N")
        #expect(CommandPaletteShortcutPresentation.shortcut(actionId: .archive, bindings: plumeBindings) == "⌘E")
        #expect(CommandPaletteShortcutPresentation.shortcut(actionId: .toggleRead, bindings: plumeBindings) == "⌘U")
        #expect(CommandPaletteShortcutPresentation.shortcut(actionId: .toggleStar, bindings: plumeBindings) == "⇧⌘L")

        #expect(CommandPaletteShortcutPresentation.shortcut(actionId: .compose, bindings: gmailBindings) == "C")
        #expect(CommandPaletteShortcutPresentation.shortcut(actionId: .syncAll, bindings: gmailBindings) == "⇧⌘N")
        #expect(CommandPaletteShortcutPresentation.shortcut(actionId: .archive, bindings: gmailBindings) == "E")
        #expect(CommandPaletteShortcutPresentation.shortcut(actionId: .toggleRead, bindings: gmailBindings) == "⇧U")
        #expect(CommandPaletteShortcutPresentation.shortcut(actionId: .toggleStar, bindings: gmailBindings) == "S")
    }

    @Test func overridesAndMissingBindingsReplaceStaleHints() {
        let bindings = KeyboardShortcutEngine.resolveBindings(
            preset: .gmailClassic,
            overrides: [.archive: KeyBindingCombo(key: "q", modifiers: [.option])]
        )

        #expect(CommandPaletteShortcutPresentation.shortcut(actionId: .archive, bindings: bindings) == "⌥Q")
        #expect(CommandPaletteShortcutPresentation.shortcut(actionId: .compose, bindings: [:]) == nil)
        #expect(CommandPaletteShortcutPresentation.shortcut(actionId: .archive, bindings: [.archive: KeyBindingCombo(key: "")]) == nil)
    }

    @Test func customPrintAndRestoreRespectTheCurrentBindings() {
        let bindings = KeyboardShortcutEngine.resolveBindings(
            preset: .gmailClassic, overrides: [.print: KeyBindingCombo(key: "p", modifiers: [.option, .command])]
        )

        #expect(CommandPaletteShortcutPresentation.shortcut(actionId: .print, bindings: bindings) == "⌥⌘P")
        #expect(CommandPaletteShortcutPresentation.shortcut(actionId: nil, bindings: bindings) == nil)
    }
}
