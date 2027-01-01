import Foundation
import PlumeModels

public struct ShortcutEntry: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let keys: [String]

    public init(id: String, title: String, keys: [String]) {
        self.id = id
        self.title = title
        self.keys = keys
    }
}

public struct ShortcutGroup: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let icon: String
    public let entries: [ShortcutEntry]

    public init(id: String, title: String, icon: String, entries: [ShortcutEntry]) {
        self.id = id
        self.title = title
        self.icon = icon
        self.entries = entries
    }
}

package struct ShortcutChordGuideContent: Sendable {
    package struct Destination: Identifiable, Sendable {
        package let id: String
        package let keycap: String
        package let title: String
        package let icon: String
    }

    package let destinations: [Destination]
    package let blockingActions: [KeyboardActionId]

    package var example: Destination? {
        guard blockingActions.isEmpty else { return nil }
        return destinations.first { $0.id == "i" }
    }
}

public enum ShortcutsCatalog {
    package static func goToChordGuide(
        localeCode: String,
        resolvedBindings: [KeyboardActionId: KeyBindingCombo]
    ) -> ShortcutChordGuideContent {
        // 主窗口先匹配单键命令。重复绑定也会拦截 G，只有无匹配时才启动双键跳转。
        let match = KeyboardShortcutMatcher.match(
            event: KeyEventDescriptor(key: "g", characters: "g"),
            bindings: resolvedBindings,
            excludedActions: KeyboardShortcutMatcher.defaultMainWindowExcludedActions
        )
        let blockingActions: [KeyboardActionId]
        switch match {
        case .matched(let action): blockingActions = [action]
        case .ambiguousDuplicate(let actions, _): blockingActions = actions
        case .none: blockingActions = []
        }

        let destinations = GoToChordCatalog.allBindings.map { binding in
            ShortcutChordGuideContent.Destination(
                id: binding.id, keycap: binding.keycap,
                title: GoToChordL10n.string(binding.l10nKey, localeCode: localeCode),
                icon: binding.sfSymbol
            )
        }
        return ShortcutChordGuideContent(destinations: destinations, blockingActions: blockingActions)
    }

    public static func groups(localeCode: String, otpShortcutDisplay: String) -> [ShortcutGroup] {
        groups(
            localeCode: localeCode,
            otpShortcutDisplay: otpShortcutDisplay,
            customBindings: KeyboardShortcutEngine.presetBindings(for: .plumeDefault)
        )
    }

    public static func groups(
        localeCode: String,
        otpShortcutDisplay: String,
        customBindings: [KeyboardActionId: KeyBindingCombo]
    ) -> [ShortcutGroup] {
        let resolvedOtpShortcut = otpShortcutDisplay.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "⌥⌃V"
            : otpShortcutDisplay

        let defaultBindings = KeyboardShortcutEngine.presetBindings(for: .plumeDefault)
        let effective = defaultBindings.merging(customBindings) { _, custom in custom }

        func key(_ actionId: KeyboardActionId) -> String {
            effective[actionId]?.displayString ?? defaultBindings[actionId]?.displayString ?? "?"
        }

        func entry(_ keyId: String, keys: [String]) -> ShortcutEntry {
            ShortcutEntry(
                id: keyId,
                title: L10n.string(keyId, localeCode: localeCode),
                keys: keys
            )
        }

        let cheatSheetKeys: [String] = {
            let primary = key(.cheatSheet)
            return primary == "?" ? ["?", "⌘/"] : [primary, "⌘/"]
        }()

        return [
            ShortcutGroup(
                id: "navigation",
                title: L10n.string("shortcuts.group.navigation", localeCode: localeCode),
                icon: "compass.drawing",
                entries: [
                    entry("shortcuts.item.command_palette", keys: [key(.commandPalette)]),
                    entry("shortcuts.item.next_prev", keys: [key(.nextMessage), key(.prevMessage)]),
                    ShortcutEntry(
                        id: "shortcuts.item.goto_chords",
                        title: GoToChordL10n.string("shortcuts.item.goto_chords", localeCode: localeCode),
                        keys: ["G", "…"]
                    ),
                    entry("shortcuts.item.smart_folders", keys: ["⌘1…5"]),
                    entry("shortcuts.item.split_tabs", keys: ["⌃1…6"]),
                    entry("shortcuts.item.cheatsheet", keys: cheatSheetKeys),
                ]
            ),
            ShortcutGroup(
                id: "actions",
                title: L10n.string("shortcuts.group.actions", localeCode: localeCode),
                icon: "tray.full",
                entries: [
                    entry("shortcuts.item.compose", keys: [key(.compose)]),
                    entry("shortcuts.item.reply_all_fwd", keys: [key(.reply), key(.replyAll), key(.forward)]),
                    entry("shortcuts.item.quick_send", keys: [key(.quickSend)]),
                    entry("shortcuts.item.archive_delete", keys: [key(.archive), key(.delete)]),
                    entry(
                        "shortcuts.item.read_star_mute",
                        keys: [key(.toggleRead), key(.toggleStar), key(.toggleMute)]
                    ),
                    entry("shortcuts.item.snooze", keys: [key(.snooze), "⇧⌘H"]),
                ]
            ),
            ShortcutGroup(
                id: "reading",
                title: L10n.string("shortcuts.group.reading", localeCode: localeCode),
                icon: "doc.text.magnifyingglass",
                entries: [
                    entry("shortcuts.item.zoom", keys: [key(.zoomIn), key(.zoomOut), key(.zoomReset)]),
                    entry("shortcuts.item.print", keys: [key(.print)]),
                    entry("shortcuts.item.translate", keys: [key(.translate), "⇧⌘T"]),
                ]
            ),
            ShortcutGroup(
                id: "ai_global",
                title: L10n.string("shortcuts.group.ai_global", localeCode: localeCode),
                icon: "sparkles",
                entries: [
                    entry("shortcuts.item.ai_summary_todos", keys: [key(.aiSummary), "⇧⌘D"]),
                    entry("shortcuts.item.ai_draft", keys: [key(.aiDraft)]),
                    entry("shortcuts.item.otp_paste", keys: [resolvedOtpShortcut]),
                    entry("shortcuts.item.sync_all", keys: [key(.syncAll)]),
                    ShortcutEntry(
                        id: "shortcuts.item.lock_app",
                        title: AppLockL10n.string("app_lock.menu.lock_now", localeCode: localeCode),
                        keys: [key(.lockApp)]
                    ),
                ]
            ),
        ]
    }
}
