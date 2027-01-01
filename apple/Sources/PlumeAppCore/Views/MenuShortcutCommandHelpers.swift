import PlumeModels
import PlumeTriageKit
import SwiftUI

package extension MenuKeyToken {
    /// Converts a platform-independent `MenuKeyToken` into a SwiftUI `KeyEquivalent`.
    var swiftUIKeyEquivalent: KeyEquivalent? {
        switch self {
        case .character(let value):
            guard value.count == 1, let character = value.first else { return nil }
            return KeyEquivalent(character)
        case .return:
            return .return
        case .delete:
            return .delete
        case .space:
            return .space
        case .escape:
            return .escape
        case .tab:
            return .tab
        case .up:
            return .upArrow
        case .down:
            return .downArrow
        case .left:
            return .leftArrow
        case .right:
            return .rightArrow
        }
    }
}

package extension KeyModifierMask {
    /// Converts canonical `KeyModifierMask` flags into SwiftUI `EventModifiers`.
    var swiftUIEventModifiers: EventModifiers {
        var result: EventModifiers = []
        if contains(.control) { result.insert(.control) }
        if contains(.option) { result.insert(.option) }
        if contains(.shift) { result.insert(.shift) }
        if contains(.command) { result.insert(.command) }
        return result
    }
}

/// Formats a menu item's display title with an inline shortcut hint when the active binding is non-Command.
package func plumeMenuTitle(
    _ baseTitle: String,
    actionId: KeyboardActionId,
    bindings: [KeyboardActionId: KeyBindingCombo]
) -> String {
    MenuShortcutResolver.formattedMenuTitle(
        baseTitle: baseTitle,
        actionId: actionId,
        bindings: bindings
    )
}

package extension View {
    /// Applies a native AppKit `.keyboardShortcut` only when the active binding for `actionId`
    /// resolves to an eligible Command-modified shortcut.
    @ViewBuilder
    func plumeDynamicShortcut(
        _ actionId: KeyboardActionId,
        bindings: [KeyboardActionId: KeyBindingCombo]
    ) -> some View {
        if let descriptor = MenuShortcutResolver.resolve(actionId: actionId, bindings: bindings).nativeShortcut,
           let keyEquivalent = descriptor.keyToken.swiftUIKeyEquivalent {
            keyboardShortcut(keyEquivalent, modifiers: descriptor.modifiers.swiftUIEventModifiers)
        } else {
            self
        }
    }
}
