import Foundation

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

public enum ShortcutsCatalog {
    public static func groups(localeCode: String, otpShortcutDisplay: String) -> [ShortcutGroup] {
        let resolvedOtpShortcut = otpShortcutDisplay.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "⌥⌃V"
            : otpShortcutDisplay

        func entry(_ key: String, keys: [String]) -> ShortcutEntry {
            ShortcutEntry(
                id: key,
                title: L10n.string(key, localeCode: localeCode),
                keys: keys
            )
        }

        return [
            ShortcutGroup(
                id: "navigation",
                title: L10n.string("shortcuts.group.navigation", localeCode: localeCode),
                icon: "compass.drawing",
                entries: [
                    entry("shortcuts.item.command_palette", keys: ["⌘K"]),
                    entry("shortcuts.item.next_prev", keys: ["J", "K"]),
                    ShortcutEntry(
                        id: "shortcuts.item.goto_chords",
                        title: GoToChordL10n.string("shortcuts.item.goto_chords", localeCode: localeCode),
                        keys: ["G", "…"]
                    ),
                    entry("shortcuts.item.smart_folders", keys: ["⌘1…5"]),
                    entry("shortcuts.item.split_tabs", keys: ["⌃1…6"]),
                    entry("shortcuts.item.cheatsheet", keys: ["?", "⌘/"]),
                ]
            ),
            ShortcutGroup(
                id: "actions",
                title: L10n.string("shortcuts.group.actions", localeCode: localeCode),
                icon: "tray.full",
                entries: [
                    entry("shortcuts.item.compose", keys: ["⌘N"]),
                    entry("shortcuts.item.reply_all_fwd", keys: ["⌘R", "⇧⌘R", "⇧⌘F"]),
                    entry("shortcuts.item.quick_send", keys: ["⌘↩"]),
                    entry("shortcuts.item.archive_delete", keys: ["⌘E", "⌘⌫"]),
                    entry("shortcuts.item.read_star_mute", keys: ["⌘U", "⇧⌘L", "⇧⌘M"]),
                    entry("shortcuts.item.snooze", keys: ["H", "⇧⌘H"]),
                ]
            ),
            ShortcutGroup(
                id: "reading",
                title: L10n.string("shortcuts.group.reading", localeCode: localeCode),
                icon: "doc.text.magnifyingglass",
                entries: [
                    entry("shortcuts.item.zoom", keys: ["⌘=", "⌘-", "⌘0"]),
                    entry("shortcuts.item.print", keys: ["⌘P"]),
                    entry("shortcuts.item.translate", keys: ["T", "⇧⌘T"]),
                ]
            ),
            ShortcutGroup(
                id: "ai_global",
                title: L10n.string("shortcuts.group.ai_global", localeCode: localeCode),
                icon: "sparkles",
                entries: [
                    entry("shortcuts.item.ai_summary_todos", keys: ["S", "⇧⌘D"]),
                    entry("shortcuts.item.ai_draft", keys: ["⌥⌘R"]),
                    entry("shortcuts.item.otp_paste", keys: [resolvedOtpShortcut]),
                    entry("shortcuts.item.sync_all", keys: ["⇧⌘N"]),
                ]
            ),
        ]
    }
}
