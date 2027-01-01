import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// Menu Bar quick triage and interactive macOS Notification Center actions.
public enum MenuBarNotificationL10n {
    public static let en: [String: String] = [
        "menubar.tab.unread": "Unread",
        "menubar.tab.vip": "VIP",
        "menubar.tab.needs_reply": "Needs Reply",
        "menubar.action.mark_read": "Mark as Read",
        "menubar.action.mark_unread": "Mark as Unread",
        "menubar.action.archive": "Archive",
        "menubar.action.star": "Star",
        "menubar.action.unstar": "Remove Star",
        "menubar.action.mark_all_read": "Mark All Read",
        "menubar.action.mark_all_read_help": "Mark visible unread messages as read",
        "menubar.feedback.marked_read": "Marked as read",
        "menubar.feedback.marked_unread": "Marked as unread",
        "menubar.feedback.archived": "Archived",
        "menubar.feedback.starred": "Starred",
        "menubar.feedback.unstarred": "Unstarred",
        "menubar.feedback.marked_all_read": "Marked %lld as read",
        "menubar.empty.unread.title": "All caught up",
        "menubar.empty.unread.subtitle": "No unread mail waiting in your inbox.",
        "menubar.empty.vip.title": "No VIP updates",
        "menubar.empty.vip.subtitle": "Unread or recent mail from VIP senders appears here.",
        "menubar.empty.needs_reply.title": "Nothing awaiting reply",
        "menubar.empty.needs_reply.subtitle": "Messages marked Needs Reply appear here.",
        "notification.action.mark_read": "Mark as Read",
        "notification.action.archive": "Archive",
        "notification.action.star": "Star",
        "notification.action.snooze_1h": "Snooze 1h",
        "notification.action.open": "Open",
    ]

    public static let zhHans: [String: String] = [
        "menubar.tab.unread": "未读",
        "menubar.tab.vip": "VIP",
        "menubar.tab.needs_reply": "待回复",
        "menubar.action.mark_read": "标为已读",
        "menubar.action.mark_unread": "标为未读",
        "menubar.action.archive": "归档",
        "menubar.action.star": "加星标",
        "menubar.action.unstar": "取消星标",
        "menubar.action.mark_all_read": "全部已读",
        "menubar.action.mark_all_read_help": "将当前可见未读邮件全部标为已读",
        "menubar.feedback.marked_read": "已标为已读",
        "menubar.feedback.marked_unread": "已标为未读",
        "menubar.feedback.archived": "已归档",
        "menubar.feedback.starred": "已加星标",
        "menubar.feedback.unstarred": "已取消星标",
        "menubar.feedback.marked_all_read": "已将 %lld 封标为已读",
        "menubar.empty.unread.title": "暂无未读邮件",
        "menubar.empty.unread.subtitle": "收件箱暂无未读邮件。",
        "menubar.empty.vip.title": "暂无 VIP 新邮件",
        "menubar.empty.vip.subtitle": "来自 VIP 发件人的未读或近期邮件会显示在这里。",
        "menubar.empty.needs_reply.title": "暂无待回复邮件",
        "menubar.empty.needs_reply.subtitle": "标记为待回复的邮件会显示在这里。",
        "notification.action.mark_read": "标为已读",
        "notification.action.archive": "归档",
        "notification.action.star": "加星标",
        "notification.action.snooze_1h": "1 小时后提醒",
        "notification.action.open": "打开",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        let normalized = localeCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if normalized == "zh"
            || normalized.hasPrefix("zh-hans")
            || normalized.hasPrefix("zh-cn")
            || normalized.hasPrefix("zh-sg")
        {
            return "zh-Hans"
        }
        return "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHans : en
        return table[key] ?? en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }
}
