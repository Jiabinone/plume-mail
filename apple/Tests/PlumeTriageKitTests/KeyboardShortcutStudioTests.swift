import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

@Suite("Keyboard Shortcuts Studio Tests")
struct KeyboardShortcutStudioTests {
    // MARK: - Slice 1: KeyBindingCombo & Actions

    @Test("KeyBindingCombo normalizes keys, orders modifiers canonically, and formats display tokens")
    func comboNormalizationAndDisplayTokens() {
        let combo1 = KeyBindingCombo(key: "  L ", modifiers: [.command, .control])
        #expect(combo1.key == "l")
        #expect(combo1.displayTokens == ["⌃", "⌘", "L"])
        #expect(combo1.displayString == "⌃⌘L")
        #expect(combo1.normalizedSignature == "ctrl+cmd+l")

        let combo2 = KeyBindingCombo(key: "RETURN", modifiers: [.command])
        #expect(combo2.key == "return")
        #expect(combo2.displayTokens == ["⌘", "↩"])
        #expect(combo2.displayString == "⌘↩")

        let combo3 = KeyBindingCombo(key: "\u{7f}", modifiers: [.command])
        #expect(combo3.key == "delete")
        #expect(combo3.displayTokens == ["⌘", "⌫"])
        #expect(combo3.displayString == "⌘⌫")

        let combo4 = KeyBindingCombo(key: " ", modifiers: [.shift])
        #expect(combo4.key == "space")
        #expect(combo4.displayTokens == ["⇧", "Space"])
        #expect(combo4.displayString == "⇧Space")

        let combo5 = KeyBindingCombo(key: "j", modifiers: [])
        #expect(combo5.displayTokens == ["J"])
        #expect(combo5.displayString == "J")
        #expect(combo5.normalizedSignature == "j")
    }

    @Test("KeyBindingCombo converts macOS virtual keyCodes and modifiers deterministically")
    func comboFromKeyCode() {
        let cmdK = KeyBindingCombo.from(keyCode: 40, charactersIgnoringModifiers: "k", modifiers: [.command])
        #expect(cmdK == KeyBindingCombo(key: "k", modifiers: [.command]))

        let cmdDelete = KeyBindingCombo.from(keyCode: 51, charactersIgnoringModifiers: nil, modifiers: [.command])
        #expect(cmdDelete == KeyBindingCombo(key: "delete", modifiers: [.command]))

        let bareShift = KeyBindingCombo.from(keyCode: 56, charactersIgnoringModifiers: nil, modifiers: [.shift])
        #expect(bareShift == nil)

        let question = KeyBindingCombo.from(keyCode: 44, charactersIgnoringModifiers: "?", modifiers: [])
        #expect(question == KeyBindingCombo(key: "?", modifiers: []))
    }

    // MARK: - Slice 2: Four Conflict-Free Presets & Conflict Detection

    @Test("All 4 presets cover every KeyboardActionId with zero internal or system-reserved conflicts")
    func allPresetsAreCompleteAndConflictFree() {
        for preset in KeymapPreset.allCases {
            let bindings = KeyboardShortcutEngine.presetBindings(for: preset)
            #expect(bindings.count == KeyboardActionId.allCases.count)
            for action in KeyboardActionId.allCases {
                let combo = bindings[action]
                #expect(combo != nil)
                #expect(!(combo?.displayTokens.isEmpty ?? true))
            }
            let conflicts = KeyboardShortcutEngine.detectConflicts(bindings: bindings)
            #expect(conflicts.isEmpty, "Preset \(preset.rawValue) unexpectedly has conflicts: \(conflicts)")
        }
    }

    @Test("Detects duplicate bindings deterministically")
    func detectsDuplicateConflicts() {
        var bindings = KeyboardShortcutEngine.presetBindings(for: .plumeDefault)
        let shared = KeyBindingCombo(key: "k", modifiers: [.command])
        bindings[.compose] = shared

        let conflicts = KeyboardShortcutEngine.detectConflicts(bindings: bindings)
        #expect(conflicts.contains { conflict in
            if case let .duplicate(actionIds, combo) = conflict {
                return combo == shared && Set(actionIds) == Set([.commandPalette, .compose])
            }
            return false
        })
    }

    @Test("Detects macOS system-reserved shortcut bindings")
    func detectsSystemReservedConflicts() {
        var bindings = KeyboardShortcutEngine.presetBindings(for: .plumeDefault)
        bindings[.archive] = KeyBindingCombo(key: "q", modifiers: [.command])
        bindings[.delete] = KeyBindingCombo(key: ",", modifiers: [.command])

        let conflicts = KeyboardShortcutEngine.detectConflicts(bindings: bindings)
        #expect(conflicts.contains { conflict in
            if case let .systemReserved(actionId, combo, reasonKey) = conflict {
                return actionId == .archive && combo.displayString == "⌘Q" && !reasonKey.isEmpty
            }
            return false
        })
        #expect(conflicts.contains { conflict in
            if case let .systemReserved(actionId, combo, reasonKey) = conflict {
                return actionId == .delete && combo.displayString == "⌘," && !reasonKey.isEmpty
            }
            return false
        })
    }

    // MARK: - Slice 3: Customized Count, Swap & JSON Portability

    @Test("Calculates customizedCount, swaps bindings cleanly, and round-trips JSON export/import")
    func mutationsAndJsonPortability() throws {
        var bindings = KeyboardShortcutEngine.presetBindings(for: .plumeDefault)
        #expect(KeyboardShortcutEngine.customizedCount(current: bindings, preset: .plumeDefault) == 0)

        bindings[.snooze] = KeyBindingCombo(key: "z")
        bindings[.translate] = KeyBindingCombo(key: "t", modifiers: [.option])
        #expect(KeyboardShortcutEngine.customizedCount(current: bindings, preset: .plumeDefault) == 2)

        KeyboardShortcutEngine.swapBindings(actionA: .snooze, actionB: .translate, in: &bindings)
        #expect(bindings[.snooze] == KeyBindingCombo(key: "t", modifiers: [.option]))
        #expect(bindings[.translate] == KeyBindingCombo(key: "z"))

        let overrides: [KeyboardActionId: KeyBindingCombo] = [
            .snooze: KeyBindingCombo(key: "z"),
            .archive: KeyBindingCombo(key: "e"),
            // Redundant override equal to preset default should be stripped on export
            .compose: KeyBindingCombo(key: "n", modifiers: [.command]),
        ]
        let exported = try KeyboardShortcutEngine.exportJSON(preset: .plumeDefault, overrides: overrides)
        let imported = try KeyboardShortcutEngine.importJSON(data: exported)
        #expect(imported.preset == .plumeDefault)
        #expect(imported.overrides.count == 2)
        #expect(imported.overrides[.snooze] == KeyBindingCombo(key: "z"))
        #expect(imported.overrides[.archive] == KeyBindingCombo(key: "e"))
    }

    @Test("Rejects corrupted JSON, unsupported schemaVersion, and invalid key bindings")
    func rejectsMalformedImports() throws {
        let corrupted = Data("not json at all".utf8)
        #expect(throws: KeymapImportError.invalidJSON) {
            _ = try KeyboardShortcutEngine.importJSON(data: corrupted)
        }

        let futureVersionJSON = Data("""
        {
          "schemaVersion": 99,
          "preset": "plume_default",
          "overrides": {}
        }
        """.utf8)
        #expect(throws: KeymapImportError.unsupportedSchemaVersion(99)) {
            _ = try KeyboardShortcutEngine.importJSON(data: futureVersionJSON)
        }

        let emptyKeyJSON = Data("""
        {
          "schemaVersion": 1,
          "preset": "gmail_classic",
          "overrides": {
            "archive": { "key": "   ", "modifiers": 0 }
          }
        }
        """.utf8)
        #expect(throws: KeymapImportError.invalidCombo(.archive)) {
            _ = try KeyboardShortcutEngine.importJSON(data: emptyKeyJSON)
        }

        let escapeKeyJSON = Data("""
        {
          "schemaVersion": 1,
          "preset": "gmail_classic",
          "overrides": {
            "snooze": { "key": "escape", "modifiers": 0 }
          }
        }
        """.utf8)
        #expect(throws: KeymapImportError.invalidCombo(.snooze)) {
            _ = try KeyboardShortcutEngine.importJSON(data: escapeKeyJSON)
        }
    }

    // MARK: - Slice 4: KeyboardShortcutStore & --demo Isolation

    @Test("KeyboardShortcutStore persists in UserDefaults and keeps --demo strictly memory-isolated")
    @MainActor
    func storePersistenceAndDemoIsolation() throws {
        let suiteName = "plume.tests.keyboardShortcuts.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = KeyboardShortcutStore(userDefaults: defaults, isDemoMode: false)
        #expect(store.activePreset == .plumeDefault)
        #expect(store.customizedCount == 0)

        store.applyPreset(.gmailClassic)
        store.setBinding(KeyBindingCombo(key: "z"), for: .snooze)
        #expect(store.activePreset == .gmailClassic)
        #expect(store.customizedCount == 1)
        #expect(store.effectiveCombo(for: .snooze) == KeyBindingCombo(key: "z"))

        // Reload from same UserDefaults
        let reloaded = KeyboardShortcutStore(userDefaults: defaults, isDemoMode: false)
        #expect(reloaded.activePreset == .gmailClassic)
        #expect(reloaded.effectiveCombo(for: .snooze) == KeyBindingCombo(key: "z"))
        #expect(reloaded.customizedCount == 1)

        // Swap conflict & reset
        reloaded.setBinding(KeyBindingCombo(key: "e"), for: .snooze) // duplicates Gmail archive ("e")
        #expect(!reloaded.conflicts.isEmpty)
        reloaded.swapConflict(.snooze, with: .archive)
        #expect(reloaded.effectiveCombo(for: .snooze) == KeyBindingCombo(key: "e"))
        #expect(reloaded.effectiveCombo(for: .archive) == KeyBindingCombo(key: "e"))

        // Swap distinct bindings cleanly
        reloaded.setBinding(KeyBindingCombo(key: "y"), for: .snooze)
        reloaded.swapConflict(.snooze, with: .archive)
        #expect(reloaded.effectiveCombo(for: .snooze) == KeyBindingCombo(key: "e"))
        #expect(reloaded.effectiveCombo(for: .archive) == KeyBindingCombo(key: "y"))

        reloaded.resetAction(.archive)
        #expect(reloaded.effectiveCombo(for: .archive) == KeyBindingCombo(key: "e"))
        reloaded.resetAll()
        #expect(reloaded.customizedCount == 0)

        // Demo store must never read or mutate UserDefaults
        let demoStore = KeyboardShortcutStore(userDefaults: defaults, isDemoMode: true)
        #expect(demoStore.activePreset == .plumeDefault)
        demoStore.seedDemoShowcaseIfNeeded()
        #expect(demoStore.customizedCount == 2)
        #expect(demoStore.conflicts.isEmpty)
        demoStore.applyPreset(.superhumanFlow)
        demoStore.setBinding(KeyBindingCombo(key: "q", modifiers: [.command]), for: .archive)
        #expect(demoStore.conflicts.count == 1)

        let liveAfterDemo = KeyboardShortcutStore(userDefaults: defaults, isDemoMode: false)
        #expect(liveAfterDemo.activePreset == .gmailClassic)
        #expect(liveAfterDemo.customizedCount == 0)
    }

    // MARK: - Slice 5: ShortcutsCatalog Dynamic Projection & L10n Parity

    @Test("ShortcutsCatalog preserves backward compatibility and projects custom bindings dynamically")
    func shortcutsCatalogDynamicProjection() throws {
        let legacyGroups = ShortcutsCatalog.groups(localeCode: "en", otpShortcutDisplay: "⌥⌃V")
        #expect(legacyGroups.count == 4)

        var custom = KeyboardShortcutEngine.presetBindings(for: .vimMinimal)
        custom[.commandPalette] = KeyBindingCombo(key: "k", modifiers: [.option, .command])
        custom[.lockApp] = KeyBindingCombo(key: "l", modifiers: [.shift, .control])

        let projected = ShortcutsCatalog.groups(
            localeCode: "zh-Hans",
            otpShortcutDisplay: "⌃⌥P",
            customBindings: custom
        )

        let nav = try #require(projected.first { $0.id == "navigation" })
        let cmdPalette = try #require(nav.entries.first { $0.id == "shortcuts.item.command_palette" })
        #expect(cmdPalette.keys == ["⌥⌘K"])

        let actions = try #require(projected.first { $0.id == "actions" })
        let archiveDelete = try #require(actions.entries.first { $0.id == "shortcuts.item.archive_delete" })
        #expect(archiveDelete.keys == ["E", "X"])

        let aiGlobal = try #require(projected.first { $0.id == "ai_global" })
        let lockEntry = try #require(aiGlobal.entries.first { $0.id == "shortcuts.item.lock_app" })
        #expect(lockEntry.keys == ["⌃⇧L"])
        let otpEntry = try #require(aiGlobal.entries.first { $0.id == "shortcuts.item.otp_paste" })
        #expect(otpEntry.keys == ["⌃⌥P"])
    }

    @Test("KeyboardShortcutL10n maintains 100% EN and ZH-Hans key parity")
    func localizationParity() {
        let enKeys = Set(KeyboardShortcutL10n.enTable.keys)
        let zhKeys = Set(KeyboardShortcutL10n.zhHansTable.keys)
        #expect(!enKeys.isEmpty)
        #expect(enKeys == zhKeys)

        for key in enKeys {
            let en = KeyboardShortcutL10n.enTable[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let zh = KeyboardShortcutL10n.zhHansTable[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            #expect(!en.isEmpty, "Empty EN value for \(key)")
            #expect(!zh.isEmpty, "Empty ZH-Hans value for \(key)")
            #expect(KeyboardShortcutL10n.string(key, localeCode: "en") == KeyboardShortcutL10n.enTable[key])
            #expect(KeyboardShortcutL10n.string(key, localeCode: "zh-Hans") == KeyboardShortcutL10n.zhHansTable[key])
        }

        for preset in KeymapPreset.allCases {
            #expect(enKeys.contains("shortcuts.preset.\(preset.rawValue)"))
            #expect(enKeys.contains("shortcuts.preset.\(preset.rawValue).desc"))
        }
        for action in KeyboardActionId.allCases {
            #expect(enKeys.contains(action.titleKey))
        }
        for category in KeyboardShortcutCategory.allCases {
            #expect(enKeys.contains(category.titleKey))
        }
    }
}
