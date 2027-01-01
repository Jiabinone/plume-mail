import Foundation
import PlumeModels

/// Pure, deterministic engine for keymap presets, conflict detection, binding swaps,
/// override diff counting, and JSON keymap portability.
public enum KeyboardShortcutEngine: Sendable {
    /// macOS reserved shortcuts mapped by `normalizedSignature` -> localization reason key.
    public static let systemReservedSignatures: [String: String] = [
        "cmd+q": "shortcuts.reserved.quit",
        "cmd+w": "shortcuts.reserved.close",
        "cmd+h": "shortcuts.reserved.hide",
        "cmd+m": "shortcuts.reserved.minimize",
        "cmd+c": "shortcuts.reserved.copy",
        "cmd+v": "shortcuts.reserved.paste",
        "cmd+x": "shortcuts.reserved.cut",
        "cmd+a": "shortcuts.reserved.select_all",
        "cmd+,": "shortcuts.reserved.settings",
        "cmd+z": "shortcuts.reserved.undo",
        "shift+cmd+z": "shortcuts.reserved.redo",
        "cmd+space": "shortcuts.reserved.spotlight",
    ]

    /// Returns a complete, internally conflict-free binding dictionary for the requested preset.
    public static func presetBindings(for preset: KeymapPreset) -> [KeyboardActionId: KeyBindingCombo] {
        switch preset {
        case .plumeDefault:
            return [
                .commandPalette: KeyBindingCombo(key: "k", modifiers: [.command]),
                .nextMessage: KeyBindingCombo(key: "j"),
                .prevMessage: KeyBindingCombo(key: "k"),
                .cheatSheet: KeyBindingCombo(key: "?"),
                .compose: KeyBindingCombo(key: "n", modifiers: [.command]),
                .reply: KeyBindingCombo(key: "r", modifiers: [.command]),
                .replyAll: KeyBindingCombo(key: "r", modifiers: [.shift, .command]),
                .forward: KeyBindingCombo(key: "f", modifiers: [.shift, .command]),
                .quickSend: KeyBindingCombo(key: "return", modifiers: [.command]),
                .archive: KeyBindingCombo(key: "e", modifiers: [.command]),
                .delete: KeyBindingCombo(key: "delete", modifiers: [.command]),
                .toggleRead: KeyBindingCombo(key: "u", modifiers: [.command]),
                .toggleStar: KeyBindingCombo(key: "l", modifiers: [.shift, .command]),
                .toggleMute: KeyBindingCombo(key: "m", modifiers: [.shift, .command]),
                .snooze: KeyBindingCombo(key: "h"),
                .zoomIn: KeyBindingCombo(key: "=", modifiers: [.command]),
                .zoomOut: KeyBindingCombo(key: "-", modifiers: [.command]),
                .zoomReset: KeyBindingCombo(key: "0", modifiers: [.command]),
                .print: KeyBindingCombo(key: "p", modifiers: [.command]),
                .translate: KeyBindingCombo(key: "t"),
                .aiSummary: KeyBindingCombo(key: "s"),
                .aiDraft: KeyBindingCombo(key: "r", modifiers: [.option, .command]),
                .syncAll: KeyBindingCombo(key: "n", modifiers: [.shift, .command]),
                .lockApp: KeyBindingCombo(key: "l", modifiers: [.control, .command]),
            ]

        case .gmailClassic:
            return [
                .commandPalette: KeyBindingCombo(key: "k", modifiers: [.command]),
                .nextMessage: KeyBindingCombo(key: "j"),
                .prevMessage: KeyBindingCombo(key: "k"),
                .cheatSheet: KeyBindingCombo(key: "?"),
                .compose: KeyBindingCombo(key: "c"),
                .reply: KeyBindingCombo(key: "r"),
                .replyAll: KeyBindingCombo(key: "a"),
                .forward: KeyBindingCombo(key: "f"),
                .quickSend: KeyBindingCombo(key: "return", modifiers: [.command]),
                .archive: KeyBindingCombo(key: "e"),
                .delete: KeyBindingCombo(key: "delete"),
                .toggleRead: KeyBindingCombo(key: "u", modifiers: [.shift]),
                .toggleStar: KeyBindingCombo(key: "s"),
                .toggleMute: KeyBindingCombo(key: "m"),
                .snooze: KeyBindingCombo(key: "b"),
                .zoomIn: KeyBindingCombo(key: "=", modifiers: [.command]),
                .zoomOut: KeyBindingCombo(key: "-", modifiers: [.command]),
                .zoomReset: KeyBindingCombo(key: "0", modifiers: [.command]),
                .print: KeyBindingCombo(key: "p", modifiers: [.command]),
                .translate: KeyBindingCombo(key: "t"),
                .aiSummary: KeyBindingCombo(key: "s", modifiers: [.option]),
                .aiDraft: KeyBindingCombo(key: "r", modifiers: [.option, .command]),
                .syncAll: KeyBindingCombo(key: "n", modifiers: [.shift, .command]),
                .lockApp: KeyBindingCombo(key: "l", modifiers: [.control, .command]),
            ]

        case .superhumanFlow:
            return [
                .commandPalette: KeyBindingCombo(key: "k", modifiers: [.command]),
                .nextMessage: KeyBindingCombo(key: "j"),
                .prevMessage: KeyBindingCombo(key: "k"),
                .cheatSheet: KeyBindingCombo(key: "?"),
                .compose: KeyBindingCombo(key: "c"),
                .reply: KeyBindingCombo(key: "r"),
                .replyAll: KeyBindingCombo(key: "a"),
                .forward: KeyBindingCombo(key: "f"),
                .quickSend: KeyBindingCombo(key: "return", modifiers: [.command]),
                .archive: KeyBindingCombo(key: "e"),
                .delete: KeyBindingCombo(key: "delete", modifiers: [.command]),
                .toggleRead: KeyBindingCombo(key: "u"),
                .toggleStar: KeyBindingCombo(key: "s"),
                .toggleMute: KeyBindingCombo(key: "m", modifiers: [.shift]),
                .snooze: KeyBindingCombo(key: "h"),
                .zoomIn: KeyBindingCombo(key: "=", modifiers: [.command]),
                .zoomOut: KeyBindingCombo(key: "-", modifiers: [.command]),
                .zoomReset: KeyBindingCombo(key: "0", modifiers: [.command]),
                .print: KeyBindingCombo(key: "p", modifiers: [.command]),
                .translate: KeyBindingCombo(key: "t"),
                .aiSummary: KeyBindingCombo(key: "s", modifiers: [.shift]),
                .aiDraft: KeyBindingCombo(key: "j", modifiers: [.command]),
                .syncAll: KeyBindingCombo(key: "n", modifiers: [.shift, .command]),
                .lockApp: KeyBindingCombo(key: "l", modifiers: [.control, .command]),
            ]

        case .vimMinimal:
            return [
                .commandPalette: KeyBindingCombo(key: "p", modifiers: [.control]),
                .nextMessage: KeyBindingCombo(key: "j"),
                .prevMessage: KeyBindingCombo(key: "k"),
                .cheatSheet: KeyBindingCombo(key: "?"),
                .compose: KeyBindingCombo(key: "c"),
                .reply: KeyBindingCombo(key: "r"),
                .replyAll: KeyBindingCombo(key: "r", modifiers: [.shift]),
                .forward: KeyBindingCombo(key: "f"),
                .quickSend: KeyBindingCombo(key: "return", modifiers: [.command]),
                .archive: KeyBindingCombo(key: "e"),
                .delete: KeyBindingCombo(key: "x"),
                .toggleRead: KeyBindingCombo(key: "u"),
                .toggleStar: KeyBindingCombo(key: "s"),
                .toggleMute: KeyBindingCombo(key: "m", modifiers: [.control]),
                .snooze: KeyBindingCombo(key: "z"),
                .zoomIn: KeyBindingCombo(key: "=", modifiers: [.command]),
                .zoomOut: KeyBindingCombo(key: "-", modifiers: [.command]),
                .zoomReset: KeyBindingCombo(key: "0", modifiers: [.command]),
                .print: KeyBindingCombo(key: "p", modifiers: [.command]),
                .translate: KeyBindingCombo(key: "t", modifiers: [.control]),
                .aiSummary: KeyBindingCombo(key: "s", modifiers: [.control]),
                .aiDraft: KeyBindingCombo(key: "r", modifiers: [.control]),
                .syncAll: KeyBindingCombo(key: "l", modifiers: [.control]),
                .lockApp: KeyBindingCombo(key: "l", modifiers: [.control, .command]),
            ]
        }
    }

    /// Detects duplicate bindings and macOS system-reserved bindings in deterministic action order.
    public static func detectConflicts(bindings: [KeyboardActionId: KeyBindingCombo]) -> [ShortcutConflict] {
        var bySignature: [String: (combo: KeyBindingCombo, actions: [KeyboardActionId])] = [:]
        var signatureOrder: [String] = []
        var reservedConflicts: [ShortcutConflict] = []

        for action in KeyboardActionId.allCases {
            guard let combo = bindings[action], !combo.key.isEmpty else { continue }
            let sig = combo.normalizedSignature

            if bySignature[sig] == nil {
                signatureOrder.append(sig)
                bySignature[sig] = (combo: combo, actions: [action])
            } else {
                bySignature[sig]?.actions.append(action)
            }

            if let reasonKey = systemReservedSignatures[sig] {
                reservedConflicts.append(.systemReserved(actionId: action, combo: combo, reasonKey: reasonKey))
            }
        }

        var conflicts: [ShortcutConflict] = []
        for sig in signatureOrder {
            if let entry = bySignature[sig], entry.actions.count >= 2 {
                conflicts.append(.duplicate(actionIds: entry.actions, combo: entry.combo))
            }
        }
        conflicts.append(contentsOf: reservedConflicts)
        return conflicts
    }

    /// Counts how many actions in `current` differ from `preset`'s default binding.
    public static func customizedCount(
        current: [KeyboardActionId: KeyBindingCombo],
        preset: KeymapPreset
    ) -> Int {
        let defaults = presetBindings(for: preset)
        var count = 0
        for action in KeyboardActionId.allCases {
            if let currentCombo = current[action], let defaultCombo = defaults[action],
               currentCombo.normalizedSignature != defaultCombo.normalizedSignature {
                count += 1
            }
        }
        return count
    }

    /// Swaps the key bindings assigned to `actionA` and `actionB` in `bindings`.
    public static func swapBindings(
        actionA: KeyboardActionId,
        actionB: KeyboardActionId,
        in bindings: inout [KeyboardActionId: KeyBindingCombo]
    ) {
        guard actionA != actionB else { return }
        guard let comboA = bindings[actionA], let comboB = bindings[actionB] else { return }
        bindings[actionA] = comboB
        bindings[actionB] = comboA
    }

    /// Merges overrides onto a preset's base map, stripping redundant overrides equal to preset defaults.
    public static func resolveBindings(
        preset: KeymapPreset,
        overrides: [KeyboardActionId: KeyBindingCombo]
    ) -> [KeyboardActionId: KeyBindingCombo] {
        var resolved = presetBindings(for: preset)
        for (action, combo) in overrides where !combo.key.isEmpty && combo.key != "escape" {
            resolved[action] = combo
        }
        return resolved
    }

    /// Encodes a portable JSON document containing schemaVersion, preset, and non-redundant overrides.
    public static func exportJSON(
        preset: KeymapPreset,
        overrides: [KeyboardActionId: KeyBindingCombo]
    ) throws -> Data {
        let defaults = presetBindings(for: preset)
        let minimalOverrides = overrides.filter { action, combo in
            !combo.key.isEmpty && defaults[action]?.normalizedSignature != combo.normalizedSignature
        }
        let payload = KeymapExportDocument(
            schemaVersion: KeymapExportDocument.currentSchemaVersion,
            preset: preset,
            overrides: minimalOverrides
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(payload)
    }

    /// Decodes and validates an exported JSON keymap document.
    public static func importJSON(
        data: Data
    ) throws -> (preset: KeymapPreset, overrides: [KeyboardActionId: KeyBindingCombo]) {
        struct VersionProbe: Decodable {
            let schemaVersion: Int
        }
        guard let probe = try? JSONDecoder().decode(VersionProbe.self, from: data) else {
            throw KeymapImportError.invalidJSON
        }
        guard probe.schemaVersion == KeymapExportDocument.currentSchemaVersion else {
            throw KeymapImportError.unsupportedSchemaVersion(probe.schemaVersion)
        }
        guard let doc = try? JSONDecoder().decode(KeymapExportDocument.self, from: data) else {
            throw KeymapImportError.invalidJSON
        }

        let defaults = presetBindings(for: doc.preset)
        var cleaned: [KeyboardActionId: KeyBindingCombo] = [:]
        for (action, rawCombo) in doc.overrides {
            let normalized = KeyBindingCombo(key: rawCombo.key, modifiers: rawCombo.modifiers)
            guard !normalized.key.isEmpty, normalized.key != "escape" else {
                throw KeymapImportError.invalidCombo(action)
            }
            if defaults[action]?.normalizedSignature != normalized.normalizedSignature {
                cleaned[action] = normalized
            }
        }
        return (preset: doc.preset, overrides: cleaned)
    }
}
