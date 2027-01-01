import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

@Suite("Menu Shortcut Resolver Tests")
struct MenuShortcutResolverTests {
    @Test("Menu action priority order covers all 23 menu-wired actions and excludes quickSend")
    func menuActionPriorityOrderCovers23Actions() {
        #expect(MenuShortcutResolver.menuActionPriorityOrder.count == 23)
        #expect(Set(MenuShortcutResolver.menuActionPriorityOrder).count == 23)
        #expect(!MenuShortcutResolver.menuActionPriorityOrder.contains(.quickSend))
    }

    @Test("plumeDefault preset emits exact native Command shortcuts and non-Command title hints")
    func plumeDefaultPresetResolution() {
        let bindings = KeyboardShortcutEngine.presetBindings(for: .plumeDefault)
        let resolved = MenuShortcutResolver.resolveAll(bindings: bindings)

        #expect(resolved.count == 23)

        let expectedCommandShortcuts: [(KeyboardActionId, MenuKeyToken, KeyModifierMask)] = [
            (.compose, .character("n"), [.command]),
            (.print, .character("p"), [.command]),
            (.reply, .character("r"), [.command]),
            (.replyAll, .character("r"), [.shift, .command]),
            (.forward, .character("f"), [.shift, .command]),
            (.toggleRead, .character("u"), [.command]),
            (.toggleStar, .character("l"), [.shift, .command]),
            (.toggleMute, .character("m"), [.shift, .command]),
            (.archive, .character("e"), [.command]),
            (.delete, .delete, [.command]),
            (.aiDraft, .character("r"), [.option, .command]),
            (.zoomIn, .character("="), [.command]),
            (.zoomOut, .character("-"), [.command]),
            (.zoomReset, .character("0"), [.command]),
            (.syncAll, .character("n"), [.shift, .command]),
            (.lockApp, .character("l"), [.control, .command]),
            (.commandPalette, .character("k"), [.command]),
        ]

        for (action, token, modifiers) in expectedCommandShortcuts {
            let entry = resolved[action]
            #expect(entry?.nativeShortcut == MenuShortcutDescriptor(keyToken: token, modifiers: modifiers))
            #expect(entry?.titleHint == nil)
            #expect(
                MenuShortcutResolver.formattedMenuTitle(
                    baseTitle: "Action",
                    actionId: action,
                    bindings: bindings
                ) == "Action"
            )
        }

        let expectedNonCommandHints: [(KeyboardActionId, String)] = [
            (.snooze, "H"),
            (.translate, "T"),
            (.aiSummary, "S"),
            (.nextMessage, "J"),
            (.prevMessage, "K"),
            (.cheatSheet, "?"),
        ]

        for (action, hint) in expectedNonCommandHints {
            let entry = resolved[action]
            #expect(entry?.nativeShortcut == nil)
            #expect(entry?.titleHint == hint)
            #expect(
                MenuShortcutResolver.formattedMenuTitle(
                    baseTitle: "Action",
                    actionId: action,
                    bindings: bindings
                ) == "Action  (\(hint))"
            )
        }
    }

    @Test("gmailClassic, superhumanFlow, and vimMinimal suppress native shortcuts for single-key and non-Command chords")
    func alternatePresetsSuppressNonCommandShortcutsAndFormatHints() {
        let gmail = KeyboardShortcutEngine.presetBindings(for: .gmailClassic)
        #expect(MenuShortcutResolver.resolve(actionId: .compose, bindings: gmail) == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: "C"))
        #expect(MenuShortcutResolver.resolve(actionId: .archive, bindings: gmail) == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: "E"))
        #expect(MenuShortcutResolver.resolve(actionId: .delete, bindings: gmail) == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: "⌫"))
        #expect(MenuShortcutResolver.resolve(actionId: .toggleRead, bindings: gmail) == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: "⇧U"))
        #expect(MenuShortcutResolver.resolve(actionId: .aiSummary, bindings: gmail) == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: "⌥S"))
        #expect(MenuShortcutResolver.formattedMenuTitle(baseTitle: "Archive", actionId: .archive, bindings: gmail) == "Archive  (E)")
        #expect(MenuShortcutResolver.resolve(actionId: .commandPalette, bindings: gmail).nativeShortcut == MenuShortcutDescriptor(keyToken: .character("k"), modifiers: [.command]))

        let superhuman = KeyboardShortcutEngine.presetBindings(for: .superhumanFlow)
        #expect(MenuShortcutResolver.resolve(actionId: .reply, bindings: superhuman) == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: "R"))
        #expect(MenuShortcutResolver.resolve(actionId: .toggleMute, bindings: superhuman) == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: "⇧M"))
        #expect(MenuShortcutResolver.resolve(actionId: .aiSummary, bindings: superhuman) == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: "⇧S"))
        #expect(MenuShortcutResolver.resolve(actionId: .aiDraft, bindings: superhuman).nativeShortcut == MenuShortcutDescriptor(keyToken: .character("j"), modifiers: [.command]))
        #expect(MenuShortcutResolver.resolve(actionId: .delete, bindings: superhuman).nativeShortcut == MenuShortcutDescriptor(keyToken: .delete, modifiers: [.command]))

        let vim = KeyboardShortcutEngine.presetBindings(for: .vimMinimal)
        #expect(MenuShortcutResolver.resolve(actionId: .commandPalette, bindings: vim) == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: "⌃P"))
        #expect(MenuShortcutResolver.resolve(actionId: .delete, bindings: vim) == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: "X"))
        #expect(MenuShortcutResolver.resolve(actionId: .snooze, bindings: vim) == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: "Z"))
        #expect(MenuShortcutResolver.resolve(actionId: .syncAll, bindings: vim) == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: "⌃L"))
        #expect(MenuShortcutResolver.formattedMenuTitle(baseTitle: "Command Palette", actionId: .commandPalette, bindings: vim) == "Command Palette  (⌃P)")
        #expect(MenuShortcutResolver.resolve(actionId: .print, bindings: vim).nativeShortcut == MenuShortcutDescriptor(keyToken: .character("p"), modifiers: [.command]))
    }

    @Test("Custom Command override updates native shortcut and omits parenthetical title suffix")
    func customCommandOverrideUpdatesNativeShortcut() {
        var bindings = KeyboardShortcutEngine.presetBindings(for: .gmailClassic)
        bindings[.archive] = KeyBindingCombo(key: "a", modifiers: [.option, .command])

        let resolved = MenuShortcutResolver.resolve(actionId: .archive, bindings: bindings)
        #expect(
            resolved == ResolvedMenuShortcut(
                nativeShortcut: MenuShortcutDescriptor(keyToken: .character("a"), modifiers: [.option, .command]),
                titleHint: nil
            )
        )
        #expect(
            MenuShortcutResolver.formattedMenuTitle(
                baseTitle: "Archive",
                actionId: .archive,
                bindings: bindings
            ) == "Archive"
        )
    }

    @Test("Special keys and punctuation map accurately to MenuKeyToken")
    func specialKeysAndPunctuationConversion() {
        let cases: [(String, MenuKeyToken)] = [
            ("delete", .delete),
            ("up", .up),
            ("down", .down),
            ("return", .return),
            ("space", .space),
            ("escape", .escape),
            ("tab", .tab),
            ("left", .left),
            ("right", .right),
            ("/", .character("/")),
            ("=", .character("=")),
            ("-", .character("-")),
            ("0", .character("0")),
        ]

        for (rawKey, expectedToken) in cases {
            #expect(MenuShortcutResolver.keyToken(for: rawKey) == expectedToken)
        }
    }

    @Test("Conflict deduplication keeps native shortcut only for higher-priority action")
    func conflictDeduplicationKeepsHigherPriorityActionOnly() {
        var bindings = KeyboardShortcutEngine.presetBindings(for: .plumeDefault)
        let shared = KeyBindingCombo(key: "k", modifiers: [.command])
        bindings[.compose] = shared
        bindings[.commandPalette] = shared

        let resolved = MenuShortcutResolver.resolveAll(bindings: bindings)
        #expect(
            resolved[.compose] == ResolvedMenuShortcut(
                nativeShortcut: MenuShortcutDescriptor(keyToken: .character("k"), modifiers: [.command]),
                titleHint: nil
            )
        )
        #expect(
            resolved[.commandPalette] == ResolvedMenuShortcut(
                nativeShortcut: nil,
                titleHint: nil
            )
        )
    }

    @Test("Empty, control, or unsupported multi-character keys safely emit nil nativeShortcut")
    func emptyAndInvalidKeysAreHandledSafely() {
        var bindings = KeyboardShortcutEngine.presetBindings(for: .plumeDefault)
        bindings[.compose] = KeyBindingCombo(key: "", modifiers: [.command])
        bindings[.reply] = KeyBindingCombo(key: "   ", modifiers: [.command])
        bindings[.forward] = KeyBindingCombo(key: "\u{01}", modifiers: [.command])
        bindings[.archive] = KeyBindingCombo(key: "f12", modifiers: [.command])

        let resolved = MenuShortcutResolver.resolveAll(bindings: bindings)
        #expect(resolved[.compose] == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: nil))
        #expect(resolved[.reply] == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: nil))
        #expect(resolved[.forward] == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: nil))
        #expect(resolved[.archive] == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: nil))
        #expect(
            MenuShortcutResolver.resolve(actionId: .quickSend, bindings: bindings)
                == ResolvedMenuShortcut(nativeShortcut: nil, titleHint: nil)
        )
    }

    @Test("Static PlumeApp menu shortcuts are reserved from dynamic nativeCommand collisions")
    func staticMenuShortcutsAreReserved() {
        var bindings = KeyboardShortcutEngine.presetBindings(for: .plumeDefault)
        let reservedCommands: [KeyBindingCombo] = [
            KeyBindingCombo(key: "d", modifiers: [.command, .shift]),
            KeyBindingCombo(key: "c", modifiers: [.command, .shift]),
            KeyBindingCombo(key: "1", modifiers: [.command]),
            KeyBindingCombo(key: "5", modifiers: [.command]),
        ]
        for combo in reservedCommands {
            #expect(MenuShortcutResolver.isReservedStaticShortcut(combo))
            bindings[.compose] = combo
            let resolved = MenuShortcutResolver.resolve(actionId: .compose, bindings: bindings)
            #expect(resolved.nativeShortcut == nil, "Expected \(combo.displayString) to be reserved")
        }
        #expect(MenuShortcutResolver.isReservedStaticShortcut(KeyBindingCombo(key: "1", modifiers: [.control])))
        #expect(MenuShortcutResolver.isReservedStaticShortcut(KeyBindingCombo(key: "6", modifiers: [.control])))
    }
}
