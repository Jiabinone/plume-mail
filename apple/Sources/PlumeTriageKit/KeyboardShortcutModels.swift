import Foundation
import PlumeModels

/// Logical groups displayed in Keyboard Shortcuts Studio and the `?` cheat sheet.
public enum KeyboardShortcutCategory: String, Codable, Sendable, CaseIterable, Identifiable {
    case navigation
    case actions
    case reading
    case aiGlobal = "ai_global"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .navigation: "compass.drawing"
        case .actions: "tray.full"
        case .reading: "doc.text.magnifyingglass"
        case .aiGlobal: "sparkles"
        }
    }

    public var titleKey: String {
        "shortcuts.category.\(rawValue)"
    }

    public func localizedTitle(localeCode: String) -> String {
        KeyboardShortcutL10n.string(titleKey, localeCode: localeCode)
    }
}

/// All customizable high-frequency actions in Plume Mail.
public enum KeyboardActionId: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    // Navigation
    case commandPalette = "command_palette"
    case nextMessage = "next_message"
    case prevMessage = "prev_message"
    case cheatSheet = "cheat_sheet"

    // Actions
    case compose
    case reply
    case replyAll = "reply_all"
    case forward
    case quickSend = "quick_send"
    case archive
    case delete
    case toggleRead = "toggle_read"
    case toggleStar = "toggle_star"
    case toggleMute = "toggle_mute"
    case snooze

    // Reading
    case zoomIn = "zoom_in"
    case zoomOut = "zoom_out"
    case zoomReset = "zoom_reset"
    case print
    case translate

    // AI & Global
    case aiSummary = "ai_summary"
    case aiDraft = "ai_draft"
    case syncAll = "sync_all"
    case lockApp = "lock_app"

    public var id: String { rawValue }

    public var category: KeyboardShortcutCategory {
        switch self {
        case .commandPalette, .nextMessage, .prevMessage, .cheatSheet:
            return .navigation
        case .compose, .reply, .replyAll, .forward, .quickSend,
             .archive, .delete, .toggleRead, .toggleStar, .toggleMute, .snooze:
            return .actions
        case .zoomIn, .zoomOut, .zoomReset, .print, .translate:
            return .reading
        case .aiSummary, .aiDraft, .syncAll, .lockApp:
            return .aiGlobal
        }
    }

    public var titleKey: String {
        "shortcuts.action.\(rawValue)"
    }

    public func localizedTitle(localeCode: String) -> String {
        KeyboardShortcutL10n.string(titleKey, localeCode: localeCode)
    }
}

/// Modifier key mask ordered in macOS canonical display order (`⌃`, `⌥`, `⇧`, `⌘`).
public struct KeyModifierMask: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let control = KeyModifierMask(rawValue: 1 << 0)
    public static let option = KeyModifierMask(rawValue: 1 << 1)
    public static let shift = KeyModifierMask(rawValue: 1 << 2)
    public static let command = KeyModifierMask(rawValue: 1 << 3)

    public var symbolTokens: [String] {
        var tokens: [String] = []
        if contains(.control) { tokens.append("⌃") }
        if contains(.option) { tokens.append("⌥") }
        if contains(.shift) { tokens.append("⇧") }
        if contains(.command) { tokens.append("⌘") }
        return tokens
    }

    public var signatureParts: [String] {
        var parts: [String] = []
        if contains(.control) { parts.append("ctrl") }
        if contains(.option) { parts.append("opt") }
        if contains(.shift) { parts.append("shift") }
        if contains(.command) { parts.append("cmd") }
        return parts
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let raw = try? container.decode(Int.self) {
            self.init(rawValue: raw)
            return
        }
        struct RawBox: Decodable { let rawValue: Int }
        let box = try container.decode(RawBox.self)
        self.init(rawValue: box.rawValue)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Normalized keyboard shortcut combination with canonical display tokens and macOS keyCode mapping.
public struct KeyBindingCombo: Codable, Hashable, Sendable {
    public let key: String
    public let modifiers: KeyModifierMask

    public init(key: String, modifiers: KeyModifierMask = []) {
        self.key = Self.normalizeKey(key)
        self.modifiers = modifiers
    }

    public static func normalizeKey(_ raw: String) -> String {
        if raw == " " {
            return "space"
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let lower = trimmed.lowercased()
        switch lower {
        case "\r", "\n", "↩", "⏎", "enter", "return":
            return "return"
        case "\u{7f}", "\u{08}", "⌫", "backspace", "delete":
            return "delete"
        case " ", "space":
            return "space"
        case "\u{1b}", "⎋", "esc", "escape":
            return "escape"
        case "\t", "⇥", "tab":
            return "tab"
        case "↑", "up":
            return "up"
        case "↓", "down":
            return "down"
        case "←", "left":
            return "left"
        case "→", "right":
            return "right"
        default:
            return lower
        }
    }

    public var keyDisplayToken: String {
        switch key {
        case "return": "↩"
        case "delete": "⌫"
        case "space": "Space"
        case "escape": "Esc"
        case "tab": "⇥"
        case "up": "↑"
        case "down": "↓"
        case "left": "←"
        case "right": "→"
        default: key.uppercased()
        }
    }

    public var displayTokens: [String] {
        guard !key.isEmpty else { return [] }
        return modifiers.symbolTokens + [keyDisplayToken]
    }

    public var displayString: String {
        displayTokens.joined()
    }

    public var normalizedSignature: String {
        (modifiers.signatureParts + [key]).joined(separator: "+")
    }

    /// Pure virtual keyCode + character mapping (matches Carbon/AppKit hardware keyCodes without importing AppKit).
    public static func from(
        keyCode: UInt16,
        charactersIgnoringModifiers: String?,
        modifiers: KeyModifierMask
    ) -> KeyBindingCombo? {
        // Reject bare modifier key presses (Command, Shift, CapsLock, Option, Control, Function).
        let modifierOnlyKeyCodes: Set<UInt16> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]
        guard !modifierOnlyKeyCodes.contains(keyCode) else { return nil }

        let resolvedKey: String?
        switch keyCode {
        case 36, 76: resolvedKey = "return"
        case 48: resolvedKey = "tab"
        case 49: resolvedKey = "space"
        case 51, 117: resolvedKey = "delete"
        case 53: resolvedKey = "escape"
        case 123: resolvedKey = "left"
        case 124: resolvedKey = "right"
        case 125: resolvedKey = "down"
        case 126: resolvedKey = "up"
        case 122: resolvedKey = "f1"
        case 120: resolvedKey = "f2"
        case 99: resolvedKey = "f3"
        case 118: resolvedKey = "f4"
        case 96: resolvedKey = "f5"
        case 97: resolvedKey = "f6"
        case 98: resolvedKey = "f7"
        case 100: resolvedKey = "f8"
        case 101: resolvedKey = "f9"
        case 109: resolvedKey = "f10"
        case 103: resolvedKey = "f11"
        case 111: resolvedKey = "f12"
        default:
            if let chars = charactersIgnoringModifiers, !chars.isEmpty {
                let firstScalar = String(chars.prefix(1))
                let normalized = normalizeKey(firstScalar)
                resolvedKey = normalized.isEmpty ? nil : normalized
            } else {
                resolvedKey = ansiKeyName(for: keyCode)
            }
        }

        guard let finalKey = resolvedKey, !finalKey.isEmpty else { return nil }
        // Keep '?' clean without redundant Shift modifier token when typed directly.
        let cleanedModifiers: KeyModifierMask = (finalKey == "?" && modifiers == [.shift]) ? [] : modifiers
        return KeyBindingCombo(key: finalKey, modifiers: cleanedModifiers)
    }

    private static func ansiKeyName(for keyCode: UInt16) -> String? {
        switch keyCode {
        case 0: "a"; case 1: "s"; case 2: "d"; case 3: "f"; case 4: "h"
        case 5: "g"; case 6: "z"; case 7: "x"; case 8: "c"; case 9: "v"
        case 11: "b"; case 12: "q"; case 13: "w"; case 14: "e"; case 15: "r"
        case 16: "y"; case 17: "t"; case 18: "1"; case 19: "2"; case 20: "3"
        case 21: "4"; case 22: "6"; case 23: "5"; case 24: "="; case 25: "9"
        case 26: "7"; case 27: "-"; case 28: "8"; case 29: "0"; case 30: "]"
        case 31: "o"; case 32: "u"; case 33: "["; case 34: "i"; case 35: "p"
        case 37: "l"; case 38: "j"; case 39: "'"; case 40: "k"; case 41: ";"
        case 42: "\\"; case 43: ","; case 44: "/"; case 45: "n"; case 46: "m"
        case 47: "."; case 50: "`"
        default: nil
        }
    }
}

/// Built-in conflict-free keymap presets.
public enum KeymapPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case plumeDefault = "plume_default"
    case gmailClassic = "gmail_classic"
    case superhumanFlow = "superhuman_flow"
    case vimMinimal = "vim_minimal"

    public var id: String { rawValue }

    public var badgeIcon: String {
        switch self {
        case .plumeDefault: "feather"
        case .gmailClassic: "envelope.badge"
        case .superhumanFlow: "bolt.fill"
        case .vimMinimal: "terminal"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        KeyboardShortcutL10n.string("shortcuts.preset.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        KeyboardShortcutL10n.string("shortcuts.preset.\(rawValue).desc", localeCode: localeCode)
    }
}

/// Detected conflict in a keymap configuration.
public enum ShortcutConflict: Identifiable, Equatable, Sendable {
    case duplicate(actionIds: [KeyboardActionId], combo: KeyBindingCombo)
    case systemReserved(actionId: KeyboardActionId, combo: KeyBindingCombo, reasonKey: String)

    public var id: String {
        switch self {
        case let .duplicate(actionIds, combo):
            return "dup:\(combo.normalizedSignature):\(actionIds.map(\.rawValue).joined(separator: ","))"
        case let .systemReserved(actionId, combo, _):
            return "sys:\(actionId.rawValue):\(combo.normalizedSignature)"
        }
    }
}

/// Versioned portable JSON document for exporting and importing custom keymaps.
public struct KeymapExportDocument: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public let preset: KeymapPreset
    public let overrides: [KeyboardActionId: KeyBindingCombo]

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case preset
        case overrides
    }

    public init(
        schemaVersion: Int = Self.currentSchemaVersion,
        preset: KeymapPreset,
        overrides: [KeyboardActionId: KeyBindingCombo]
    ) {
        self.schemaVersion = schemaVersion
        self.preset = preset
        self.overrides = overrides
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        preset = try container.decode(KeymapPreset.self, forKey: .preset)
        let rawOverrides = try container.decode([String: KeyBindingCombo].self, forKey: .overrides)
        var mapped: [KeyboardActionId: KeyBindingCombo] = [:]
        for (rawKey, combo) in rawOverrides {
            guard let actionId = KeyboardActionId(rawValue: rawKey) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .overrides,
                    in: container,
                    debugDescription: "Unknown action id: \(rawKey)"
                )
            }
            mapped[actionId] = combo
        }
        overrides = mapped
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(preset, forKey: .preset)
        let rawOverrides = Dictionary(uniqueKeysWithValues: overrides.map { ($0.key.rawValue, $0.value) })
        try container.encode(rawOverrides, forKey: .overrides)
    }
}

/// Typed errors raised when importing keymap JSON fails validation.
public enum KeymapImportError: Error, Equatable, Sendable {
    case invalidJSON
    case unsupportedSchemaVersion(Int)
    case invalidCombo(KeyboardActionId)

    public func localizedMessage(localeCode: String) -> String {
        switch self {
        case .invalidJSON:
            KeyboardShortcutL10n.string("shortcuts.import_error.invalid_json", localeCode: localeCode)
        case .unsupportedSchemaVersion:
            KeyboardShortcutL10n.string("shortcuts.import_error.unsupported_version", localeCode: localeCode)
        case .invalidCombo:
            KeyboardShortcutL10n.string("shortcuts.import_error.invalid_combo", localeCode: localeCode)
        }
    }
}
