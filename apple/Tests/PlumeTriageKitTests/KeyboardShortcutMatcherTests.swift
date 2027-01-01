import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

@Suite("Keyboard Shortcut Matcher Tests")
struct KeyboardShortcutMatcherTests {
    // MARK: - Preset Matching Across All 4 Presets

    @Test("Matches navigation, triage, reading, zoom, AI, and global actions across all 4 presets")
    func matchesAcrossAllFourPresets() {
        let plume = KeyboardShortcutEngine.presetBindings(for: .plumeDefault)
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "j", modifiers: [], keyCode: 38, characters: "j"),
                bindings: plume
            ) == .matched(.nextMessage)
        )
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "k", modifiers: [.command], keyCode: 40, characters: "k"),
                bindings: plume
            ) == .matched(.commandPalette)
        )
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "e", modifiers: [.command], keyCode: 14, characters: "e"),
                bindings: plume
            ) == .matched(.archive)
        )
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "h", modifiers: [], keyCode: 4, characters: "h"),
                bindings: plume
            ) == .matched(.snooze)
        )
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "r", modifiers: [.option, .command], keyCode: 15, characters: ""),
                bindings: plume
            ) == .matched(.aiDraft)
        )
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "l", modifiers: [.control, .command], keyCode: 37, characters: ""),
                bindings: plume
            ) == .matched(.lockApp)
        )

        let gmail = KeyboardShortcutEngine.presetBindings(for: .gmailClassic)
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "c", modifiers: [], keyCode: 8, characters: "c"),
                bindings: gmail
            ) == .matched(.compose)
        )
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "e", modifiers: [], keyCode: 14, characters: "e"),
                bindings: gmail
            ) == .matched(.archive)
        )
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "u", modifiers: [.shift], keyCode: 32, characters: "U"),
                bindings: gmail
            ) == .matched(.toggleRead)
        )
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "s", modifiers: [.option], keyCode: 1, characters: "ß"),
                bindings: gmail
            ) == .matched(.aiSummary)
        )
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "b", modifiers: [], keyCode: 11, characters: "b"),
                bindings: gmail
            ) == .matched(.snooze)
        )

        let superhuman = KeyboardShortcutEngine.presetBindings(for: .superhumanFlow)
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "j", modifiers: [.command], keyCode: 38, characters: "j"),
                bindings: superhuman
            ) == .matched(.aiDraft)
        )
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "s", modifiers: [.shift], keyCode: 1, characters: "S"),
                bindings: superhuman
            ) == .matched(.aiSummary)
        )
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "m", modifiers: [.shift], keyCode: 46, characters: "M"),
                bindings: superhuman
            ) == .matched(.toggleMute)
        )

        let vim = KeyboardShortcutEngine.presetBindings(for: .vimMinimal)
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "p", modifiers: [.control], keyCode: 35, characters: ""),
                bindings: vim
            ) == .matched(.commandPalette)
        )
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "x", modifiers: [], keyCode: 7, characters: "x"),
                bindings: vim
            ) == .matched(.delete)
        )
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "z", modifiers: [], keyCode: 6, characters: "z"),
                bindings: vim
            ) == .matched(.snooze)
        )
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "l", modifiers: [.control], keyCode: 37, characters: ""),
                bindings: vim
            ) == .matched(.syncAll)
        )
    }

    // MARK: - Normalization & Special Keys

    @Test("Normalizes uppercase shifted characters, question mark, special keys, and modifier bitmasks")
    func normalizesDescriptorsConsistently() {
        let bindings = KeyboardShortcutEngine.presetBindings(for: .plumeDefault)

        // Shifted '?' typed via '/' + Shift
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "/", modifiers: [.shift], keyCode: 44, characters: "?"),
                bindings: bindings
            ) == .matched(.cheatSheet)
        )

        // Uppercase letter with empty modifiers (e.g. Caps Lock stripped)
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "J", modifiers: [], keyCode: 38, characters: "J"),
                bindings: bindings
            ) == .matched(.nextMessage)
        )

        // Stray high bits in KeyModifierMask rawValue (simulating non-canonical flags) are masked out
        let nonCanonicalMods = KeyModifierMask(rawValue: KeyModifierMask.command.rawValue | (1 << 16))
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "", modifiers: nonCanonicalMods, keyCode: 51, characters: ""),
                bindings: bindings
            ) == .matched(.delete)
        )

        // Special key names normalized without hardware keyCode
        let special = KeyboardShortcutMatcher.normalizedCombo(
            for: KeyEventDescriptor(key: "RETURN", modifiers: [.command], keyCode: 0, characters: "\r")
        )
        #expect(special == KeyBindingCombo(key: "return", modifiers: [.command]))

        let spaceCombo = KeyboardShortcutMatcher.normalizedCombo(
            for: KeyEventDescriptor(key: " ", modifiers: [], keyCode: 49, characters: " ")
        )
        #expect(spaceCombo == KeyBindingCombo(key: "space", modifiers: []))

        let escapeCombo = KeyboardShortcutMatcher.normalizedCombo(
            for: KeyEventDescriptor(key: "\u{1b}", modifiers: [], keyCode: 53, characters: "\u{1b}")
        )
        #expect(escapeCombo == KeyBindingCombo(key: "escape", modifiers: []))

        // ANSI keyCode 0 ('a') is preserved when key is 'a'
        let cmdA = KeyboardShortcutMatcher.normalizedCombo(
            for: KeyEventDescriptor(key: "a", modifiers: [.command], keyCode: 0, characters: "a")
        )
        #expect(cmdA == KeyBindingCombo(key: "a", modifiers: [.command]))

        // Modifier-only press returns nil, empty descriptor returns nil
        #expect(
            KeyboardShortcutMatcher.normalizedCombo(
                for: KeyEventDescriptor(key: "", modifiers: [.shift], keyCode: 56, characters: "")
            ) == nil
        )
        #expect(
            KeyboardShortcutMatcher.normalizedCombo(for: KeyEventDescriptor()) == nil
        )
    }

    // MARK: - Conflict Handling & Exclusions

    @Test("Returns ambiguousDuplicate when two enabled actions collide and does not pick an arbitrary winner")
    func detectsAmbiguousDuplicate() {
        var bindings = KeyboardShortcutEngine.presetBindings(for: .plumeDefault)
        let shared = KeyBindingCombo(key: "b")
        bindings[.snooze] = shared
        bindings[.translate] = shared

        let result = KeyboardShortcutMatcher.match(
            event: KeyEventDescriptor(key: "b", modifiers: [], keyCode: 11, characters: "b"),
            bindings: bindings
        )
        #expect(result == .ambiguousDuplicate([.snooze, .translate], shared))
    }

    @Test("Excluded actions (quickSend, print) are ignored without duplicate dispatch")
    func ignoresExcludedActions() {
        let bindings = KeyboardShortcutEngine.presetBindings(for: .plumeDefault)

        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "\r", modifiers: [.command], keyCode: 36, characters: "\r"),
                bindings: bindings
            ) == .none
        )
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "p", modifiers: [.command], keyCode: 35, characters: "p"),
                bindings: bindings
            ) == .none
        )

        // When explicitly un-excluded, they match cleanly
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "return", modifiers: [.command], keyCode: 36, characters: "\r"),
                bindings: bindings,
                excludedActions: []
            ) == .matched(.quickSend)
        )
    }

    // MARK: - Single-Key Guard, Custom Overrides & Non-List Hub Gating

    @Test("isSingleKeyCombo distinguishes unmodified and shift-only combos from modifier chords")
    func distinguishesSingleKeyCombos() {
        #expect(KeyboardShortcutMatcher.isSingleKeyCombo(KeyBindingCombo(key: "j")))
        #expect(KeyboardShortcutMatcher.isSingleKeyCombo(KeyBindingCombo(key: "?")))
        #expect(KeyboardShortcutMatcher.isSingleKeyCombo(KeyBindingCombo(key: "u", modifiers: [.shift])))
        #expect(KeyboardShortcutMatcher.isSingleKeyCombo(KeyBindingCombo(key: "delete")))

        #expect(!KeyboardShortcutMatcher.isSingleKeyCombo(KeyBindingCombo(key: "k", modifiers: [.command])))
        #expect(!KeyboardShortcutMatcher.isSingleKeyCombo(KeyBindingCombo(key: "p", modifiers: [.control])))
        #expect(!KeyboardShortcutMatcher.isSingleKeyCombo(KeyBindingCombo(key: "s", modifiers: [.option])))
        #expect(!KeyboardShortcutMatcher.isSingleKeyCombo(KeyBindingCombo(key: "r", modifiers: [.shift, .command])))
        #expect(!KeyboardShortcutMatcher.isSingleKeyCombo(KeyBindingCombo(key: "")))
    }

    @Test("Custom override takes precedence over preset default")
    func customOverrideWinsOverPresetDefault() {
        let resolved = KeyboardShortcutEngine.resolveBindings(
            preset: .plumeDefault,
            overrides: [.snooze: KeyBindingCombo(key: "b")]
        )

        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "b", modifiers: [], keyCode: 11, characters: "b"),
                bindings: resolved
            ) == .matched(.snooze)
        )
        #expect(
            KeyboardShortcutMatcher.match(
                event: KeyEventDescriptor(key: "h", modifiers: [], keyCode: 4, characters: "h"),
                bindings: resolved
            ) == .none
        )
    }

    @Test("Non-list hub gating permits global actions and suppresses message triage actions")
    func nonListHubGating() {
        let allowed: [KeyboardActionId] = [
            .commandPalette, .cheatSheet, .compose, .syncAll, .lockApp, .zoomIn, .zoomOut, .zoomReset,
        ]
        for action in allowed {
            #expect(KeyboardShortcutMatcher.isAllowedOnNonListHub(action))
        }

        let gated: [KeyboardActionId] = [
            .nextMessage, .prevMessage, .reply, .replyAll, .forward,
            .archive, .delete, .toggleRead, .toggleStar, .toggleMute, .snooze,
            .translate, .aiSummary, .aiDraft,
        ]
        for action in gated {
            #expect(!KeyboardShortcutMatcher.isAllowedOnNonListHub(action))
        }
    }
}
