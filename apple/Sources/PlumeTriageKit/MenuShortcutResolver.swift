import Foundation
import PlumeModels

/// Platform-independent key token mapped from `KeyBindingCombo.key` to SwiftUI `KeyEquivalent`.
public enum MenuKeyToken: Equatable, Hashable, Sendable {
    case character(String)
    case `return`
    case delete
    case space
    case escape
    case tab
    case up
    case down
    case left
    case right
}

/// Native macOS menu `.keyboardShortcut` descriptor when a Command-modified binding is eligible.
public struct MenuShortcutDescriptor: Equatable, Hashable, Sendable {
    public let keyToken: MenuKeyToken
    public let modifiers: KeyModifierMask

    public init(keyToken: MenuKeyToken, modifiers: KeyModifierMask) {
        self.keyToken = keyToken
        self.modifiers = KeyboardShortcutMatcher.canonicalModifiers(modifiers)
    }

    /// Canonical signature used for defensive native menu deduplication.
    public var signature: String {
        let keyPart: String
        switch keyToken {
        case .character(let char):
            keyPart = char
        case .return:
            keyPart = "return"
        case .delete:
            keyPart = "delete"
        case .space:
            keyPart = "space"
        case .escape:
            keyPart = "escape"
        case .tab:
            keyPart = "tab"
        case .up:
            keyPart = "up"
        case .down:
            keyPart = "down"
        case .left:
            keyPart = "left"
        case .right:
            keyPart = "right"
        }
        return (modifiers.signatureParts + [keyPart]).joined(separator: "+")
    }
}

/// Resolution result for a menu item backed by a `KeyboardActionId`.
public struct ResolvedMenuShortcut: Equatable, Sendable {
    public let nativeShortcut: MenuShortcutDescriptor?
    public let titleHint: String?

    public init(nativeShortcut: MenuShortcutDescriptor?, titleHint: String?) {
        self.nativeShortcut = nativeShortcut
        self.titleHint = titleHint
    }
}

/// Pure Foundation resolver that translates active `KeyboardShortcutStore` bindings into
/// native macOS menu shortcuts and live non-Command title hints.
public enum MenuShortcutResolver: Sendable {
    /// All 23 `KeyboardActionId` items wired in `PlumeApp.swift` menus, ordered by priority.
    /// Excludes `.quickSend` (scoped to Compose windows/inline reply).
    public static let menuActionPriorityOrder: [KeyboardActionId] = [
        .compose,
        .print,
        .reply,
        .replyAll,
        .forward,
        .toggleRead,
        .toggleStar,
        .toggleMute,
        .archive,
        .snooze,
        .delete,
        .translate,
        .aiSummary,
        .aiDraft,
        .zoomIn,
        .zoomOut,
        .zoomReset,
        .nextMessage,
        .prevMessage,
        .syncAll,
        .lockApp,
        .commandPalette,
        .cheatSheet,
    ]

    /// Maps a normalized key string into a `MenuKeyToken`, returning `nil` for empty or unsupported keys.
    public static func keyToken(for rawKey: String) -> MenuKeyToken? {
        let normalized = KeyBindingCombo.normalizeKey(rawKey)
        guard !normalized.isEmpty else { return nil }

        switch normalized {
        case "return":
            return .return
        case "delete":
            return .delete
        case "space":
            return .space
        case "escape":
            return .escape
        case "tab":
            return .tab
        case "up":
            return .up
        case "down":
            return .down
        case "left":
            return .left
        case "right":
            return .right
        default:
            guard normalized.count == 1 else { return nil }
            let isPrintable = normalized.unicodeScalars.allSatisfy { scalar in
                !CharacterSet.controlCharacters.contains(scalar)
                    && !CharacterSet.whitespacesAndNewlines.contains(scalar)
            }
            guard isPrintable else { return nil }
            return .character(normalized)
        }
    }

    /// Static menu shortcuts declared directly in `PlumeApp.swift` (`⌘⇧D`, `⌘⇧C`, `⌘1–⌘5`, `⌃1–⌃6`)
    /// that dynamic shortcuts must never collide with.
    public static let reservedStaticMenuSignatures: Set<String> = Set([
        MenuShortcutDescriptor(keyToken: .character("d"), modifiers: [.shift, .command]),
        MenuShortcutDescriptor(keyToken: .character("c"), modifiers: [.shift, .command]),
        MenuShortcutDescriptor(keyToken: .character("1"), modifiers: [.command]),
        MenuShortcutDescriptor(keyToken: .character("2"), modifiers: [.command]),
        MenuShortcutDescriptor(keyToken: .character("3"), modifiers: [.command]),
        MenuShortcutDescriptor(keyToken: .character("4"), modifiers: [.command]),
        MenuShortcutDescriptor(keyToken: .character("5"), modifiers: [.command]),
        MenuShortcutDescriptor(keyToken: .character("1"), modifiers: [.control]),
        MenuShortcutDescriptor(keyToken: .character("2"), modifiers: [.control]),
        MenuShortcutDescriptor(keyToken: .character("3"), modifiers: [.control]),
        MenuShortcutDescriptor(keyToken: .character("4"), modifiers: [.control]),
        MenuShortcutDescriptor(keyToken: .character("5"), modifiers: [.control]),
        MenuShortcutDescriptor(keyToken: .character("6"), modifiers: [.control]),
    ].map(\.signature))

    /// Returns `true` when `combo` matches a static menu shortcut in `PlumeApp.swift`.
    public static func isReservedStaticShortcut(_ combo: KeyBindingCombo) -> Bool {
        guard let token = keyToken(for: combo.key) else { return false }
        let descriptor = MenuShortcutDescriptor(keyToken: token, modifiers: combo.modifiers)
        return reservedStaticMenuSignatures.contains(descriptor.signature)
    }

    /// Resolves all 23 menu-wired actions with defensive native Command signature deduplication
    /// and static menu shortcut conflict reservation.
    public static func resolveAll(
        bindings: [KeyboardActionId: KeyBindingCombo]
    ) -> [KeyboardActionId: ResolvedMenuShortcut] {
        var result: [KeyboardActionId: ResolvedMenuShortcut] = [:]
        var seenCommandSignatures: Set<String> = reservedStaticMenuSignatures

        for actionId in menuActionPriorityOrder {
            guard let combo = bindings[actionId],
                  let token = keyToken(for: combo.key) else {
                result[actionId] = ResolvedMenuShortcut(nativeShortcut: nil, titleHint: nil)
                continue
            }

            let modifiers = KeyboardShortcutMatcher.canonicalModifiers(combo.modifiers)
            if modifiers.contains(.command) {
                let descriptor = MenuShortcutDescriptor(keyToken: token, modifiers: modifiers)
                if seenCommandSignatures.insert(descriptor.signature).inserted {
                    result[actionId] = ResolvedMenuShortcut(nativeShortcut: descriptor, titleHint: nil)
                } else {
                    result[actionId] = ResolvedMenuShortcut(nativeShortcut: nil, titleHint: nil)
                }
            } else {
                let display = combo.displayString
                result[actionId] = ResolvedMenuShortcut(
                    nativeShortcut: nil,
                    titleHint: display.isEmpty ? nil : display
                )
            }
        }

        return result
    }

    /// Resolves a single `KeyboardActionId` against `bindings`, applying priority deduplication.
    public static func resolve(
        actionId: KeyboardActionId,
        bindings: [KeyboardActionId: KeyBindingCombo]
    ) -> ResolvedMenuShortcut {
        resolveAll(bindings: bindings)[actionId]
            ?? ResolvedMenuShortcut(nativeShortcut: nil, titleHint: nil)
    }

    /// Formats a menu item's title, appending `"  (<hint>)"` only when a non-Command hint is active.
    public static func formattedMenuTitle(
        baseTitle: String,
        actionId: KeyboardActionId,
        bindings: [KeyboardActionId: KeyBindingCombo]
    ) -> String {
        let resolved = resolve(actionId: actionId, bindings: bindings)
        guard let hint = resolved.titleHint, !hint.isEmpty else {
            return baseTitle
        }
        return "\(baseTitle)  (\(hint))"
    }
}
