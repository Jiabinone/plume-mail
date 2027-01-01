import Foundation
import PlumeModels

/// Platform-independent key event snapshot passed from AppKit/SwiftUI into `KeyboardShortcutMatcher`.
public struct KeyEventDescriptor: Equatable, Hashable, Sendable {
    public let key: String
    public let modifiers: KeyModifierMask
    public let keyCode: UInt16
    public let characters: String

    public init(
        key: String = "",
        modifiers: KeyModifierMask = [],
        keyCode: UInt16 = 0,
        characters: String = ""
    ) {
        self.key = key
        self.modifiers = modifiers
        self.keyCode = keyCode
        self.characters = characters
    }
}

/// Deterministic match outcome for a runtime key event against resolved bindings.
public enum KeyboardShortcutMatchResult: Equatable, Sendable {
    case matched(KeyboardActionId)
    case ambiguousDuplicate([KeyboardActionId], KeyBindingCombo)
    case none
}

/// Pure event matcher and focus/context helper for live custom keyboard shortcut dispatch.
public enum KeyboardShortcutMatcher: Sendable {
    /// Scoped actions handled directly by inline editors (`QuickReplyBarView`/`ComposeWindowView`)
    /// or native macOS menu commands (`⌘P` print) rather than the main-window keyDown monitor.
    public static let defaultMainWindowExcludedActions: Set<KeyboardActionId> = [
        .quickSend,
        .print,
    ]

    /// Global actions that remain active even when a non-list hub (`tempMail`, `subscriptions`,
    /// `attachments`, `scheduled`) is selected in the main window.
    public static let nonListHubAllowedActions: Set<KeyboardActionId> = [
        .commandPalette,
        .cheatSheet,
        .compose,
        .syncAll,
        .lockApp,
        .zoomIn,
        .zoomOut,
        .zoomReset,
    ]

    private static let modifierOnlyKeyCodes: Set<UInt16> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]

    private static let specialKeyCodes: Set<UInt16> = [
        36, 76, 48, 49, 51, 117, 53,
        123, 124, 125, 126,
        122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111,
    ]

    /// Strips any non-canonical modifier bits so comparisons match `KeyBindingCombo`.
    public static func canonicalModifiers(_ modifiers: KeyModifierMask) -> KeyModifierMask {
        let validBits = KeyModifierMask.control.rawValue
            | KeyModifierMask.option.rawValue
            | KeyModifierMask.shift.rawValue
            | KeyModifierMask.command.rawValue
        return KeyModifierMask(rawValue: modifiers.rawValue & validBits)
    }

    /// Returns `true` when the combo uses no primary command/control/option modifier (unmodified or shift-only),
    /// so text-input focus can strictly suppress single-key shortcuts.
    public static func isSingleKeyCombo(_ combo: KeyBindingCombo) -> Bool {
        let normalizedKey = KeyBindingCombo.normalizeKey(combo.key)
        guard !normalizedKey.isEmpty else { return false }
        return canonicalModifiers(combo.modifiers)
            .intersection([.command, .control, .option])
            .isEmpty
    }

    /// Returns `true` if `action` is a global shortcut permitted on non-list hub views.
    public static func isAllowedOnNonListHub(_ action: KeyboardActionId) -> Bool {
        nonListHubAllowedActions.contains(action)
    }

    /// Normalizes a `KeyEventDescriptor` into a canonical `KeyBindingCombo`, or `nil` for bare modifier presses.
    public static func normalizedCombo(for event: KeyEventDescriptor) -> KeyBindingCombo? {
        guard !modifierOnlyKeyCodes.contains(event.keyCode) else { return nil }

        let mods = canonicalModifiers(event.modifiers)

        // Treat '?' (including Shift + '/' on US layouts) consistently as bare '?'.
        if (event.characters == "?" || KeyBindingCombo.normalizeKey(event.key) == "?")
            && mods.subtracting([.shift]).isEmpty {
            return KeyBindingCombo(key: "?", modifiers: [])
        }

        if specialKeyCodes.contains(event.keyCode) {
            return KeyBindingCombo.from(
                keyCode: event.keyCode,
                charactersIgnoringModifiers: nil,
                modifiers: mods
            )
        }

        let normalizedFromKey = KeyBindingCombo.normalizeKey(event.key)
        if !normalizedFromKey.isEmpty {
            return KeyBindingCombo(key: normalizedFromKey, modifiers: mods)
        }

        let normalizedFromChars = KeyBindingCombo.normalizeKey(event.characters)
        if !normalizedFromChars.isEmpty {
            return KeyBindingCombo(key: normalizedFromChars, modifiers: mods)
        }

        guard event.keyCode != 0 else { return nil }
        return KeyBindingCombo.from(
            keyCode: event.keyCode,
            charactersIgnoringModifiers: nil,
            modifiers: mods
        )
    }

    /// Matches an incoming key event deterministically against `bindings`, skipping `excludedActions`
    /// and surfacing collisions via `.ambiguousDuplicate` instead of firing an arbitrary action.
    public static func match(
        event: KeyEventDescriptor,
        bindings: [KeyboardActionId: KeyBindingCombo],
        excludedActions: Set<KeyboardActionId> = defaultMainWindowExcludedActions
    ) -> KeyboardShortcutMatchResult {
        guard let combo = normalizedCombo(for: event), !combo.key.isEmpty else {
            return .none
        }
        let targetSignature = combo.normalizedSignature
        var matchedActions: [KeyboardActionId] = []

        for action in KeyboardActionId.allCases where !excludedActions.contains(action) {
            guard let bound = bindings[action], !bound.key.isEmpty else { continue }
            if bound.normalizedSignature == targetSignature {
                matchedActions.append(action)
            }
        }

        if matchedActions.isEmpty {
            return .none
        }
        if matchedActions.count == 1 {
            return .matched(matchedActions[0])
        }
        return .ambiguousDuplicate(matchedActions, combo)
    }
}
