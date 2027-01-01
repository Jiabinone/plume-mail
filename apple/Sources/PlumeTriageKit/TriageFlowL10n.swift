import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// Triage Action Undo (`⌘Z`), Inbox Zero empty state, and `⌘K` contextual commands.
public enum TriageFlowL10n: Sendable {
    public static let enTable: [String: String] = [
        // Undo Toast & Feedback
        "undo.action.archived_one": "Archived 1 message",
        "undo.action.archived_many": "Archived %lld messages",
        "undo.action.deleted_one": "Moved 1 message to Trash",
        "undo.action.deleted_many": "Moved %lld messages to Trash",
        "undo.action.marked_read_one": "Marked 1 message as read",
        "undo.action.marked_read_many": "Marked %lld messages as read",
        "undo.action.marked_unread_one": "Marked 1 message as unread",
        "undo.action.marked_unread_many": "Marked %lld messages as unread",
        "undo.action.starred_one": "Starred 1 message",
        "undo.action.starred_many": "Starred %lld messages",
        "undo.action.unstarred_one": "Removed star from 1 message",
        "undo.action.unstarred_many": "Removed star from %lld messages",
        "undo.action.muted": "Muted thread",
        "undo.action.unmuted": "Unmuted thread",
        "undo.action.moved_one": "Moved 1 message to %@",
        "undo.action.moved_many": "Moved %lld messages to %@",
        "undo.button": "Undo",
        "undo.dismiss_help": "Dismiss",
        "undo.toast.restored_one": "Restored 1 message",
        "undo.toast.restored_many": "Restored %lld messages",
        "undo.toast.nothing": "Nothing to undo",
        "undo.toast.partial_failed": "Some changes could not be undone: %@",

        // Inbox Zero State
        "inbox_zero.unified.title": "Inbox Zero",
        "inbox_zero.unified.subtitle": "Everything in your unified inbox is triaged. Enjoy the calm.",
        "inbox_zero.tab.title": "%@ is clear",
        "inbox_zero.tab.subtitle": "No remaining messages in this inbox tab.",
        "inbox_zero.triaged_today_one": "Triaged 1 email today",
        "inbox_zero.triaged_today_many": "Triaged %lld emails today",
        "inbox_zero.next_heading": "Up next",
        "inbox_zero.jump.needs_reply": "Needs Reply (%lld)",
        "inbox_zero.jump.follow_up": "Follow-ups (%lld)",
        "inbox_zero.jump.snoozed": "Snoozed (%lld)",
        "inbox_zero.action.show_all": "Show All Inbox",
        "inbox_zero.action.sync_now": "Check for New Mail",

        // Command Palette Contextual Selection & Settings Shortcuts
        "palette.section.selection": "Selected Mail",
        "palette.section.selection_batch": "Selected %lld Messages",
        "palette.section.recent": "Recent",
        "palette.action.undo_triage": "Undo Last Triage",
        "palette.action.archive": "Archive",
        "palette.action.move_to_inbox": "Move to Inbox",
        "palette.action.delete": "Delete",
        "palette.action.mark_read": "Mark as Read",
        "palette.action.mark_unread": "Mark as Unread",
        "palette.action.star": "Star",
        "palette.action.unstar": "Remove Star",
        "palette.action.snooze_later_today": "Snooze Later Today (4h)",
        "palette.action.snooze_tomorrow": "Snooze Until Tomorrow (9:00 AM)",
        "palette.action.settings_accounts": "Accounts Settings",
        "palette.action.settings_accounts_sub": "Manage IMAP, SMTP, OAuth & signatures",
        "palette.action.settings_ai": "AI Settings",
        "palette.action.settings_ai_sub": "Configure models, summaries & drafts",
        "palette.action.settings_connection": "Connection & Sync Settings",
        "palette.action.settings_connection_sub": "Local daemon, remote URL & sync health",
        "palette.action.settings_privacy": "Privacy & Security Settings",
        "palette.action.settings_privacy_sub": "Remote images, trusted senders & OTP",
    ]

    public static let zhHansTable: [String: String] = [
        // Undo Toast & Feedback
        "undo.action.archived_one": "已归档 1 封邮件",
        "undo.action.archived_many": "已归档 %lld 封邮件",
        "undo.action.deleted_one": "已将 1 封邮件移至废纸篓",
        "undo.action.deleted_many": "已将 %lld 封邮件移至废纸篓",
        "undo.action.marked_read_one": "已将 1 封邮件标为已读",
        "undo.action.marked_read_many": "已将 %lld 封邮件标为已读",
        "undo.action.marked_unread_one": "已将 1 封邮件标为未读",
        "undo.action.marked_unread_many": "已将 %lld 封邮件标为未读",
        "undo.action.starred_one": "已为 1 封邮件加星标",
        "undo.action.starred_many": "已为 %lld 封邮件加星标",
        "undo.action.unstarred_one": "已取消 1 封邮件的星标",
        "undo.action.unstarred_many": "已取消 %lld 封邮件的星标",
        "undo.action.muted": "已静音会话",
        "undo.action.unmuted": "已取消会话静音",
        "undo.action.moved_one": "已将 1 封邮件移至 %@",
        "undo.action.moved_many": "已将 %lld 封邮件移至 %@",
        "undo.button": "撤销",
        "undo.dismiss_help": "关闭",
        "undo.toast.restored_one": "已撤销并恢复 1 封邮件",
        "undo.toast.restored_many": "已撤销并恢复 %lld 封邮件",
        "undo.toast.nothing": "暂无可撤销操作",
        "undo.toast.partial_failed": "部分操作未能撤销：%@",

        // Inbox Zero State
        "inbox_zero.unified.title": "收件箱已清零",
        "inbox_zero.unified.subtitle": "统一收件箱中的邮件均已整理完毕，片刻清净。",
        "inbox_zero.tab.title": "「%@」已全部清空",
        "inbox_zero.tab.subtitle": "当前收件箱分栏暂无待处理邮件。",
        "inbox_zero.triaged_today_one": "今日已处理 1 封邮件",
        "inbox_zero.triaged_today_many": "今日已处理 %lld 封邮件",
        "inbox_zero.next_heading": "接下来可处理",
        "inbox_zero.jump.needs_reply": "待回复 (%lld)",
        "inbox_zero.jump.follow_up": "跟进提醒 (%lld)",
        "inbox_zero.jump.snoozed": "稍后提醒 (%lld)",
        "inbox_zero.action.show_all": "查看全部收件箱",
        "inbox_zero.action.sync_now": "立即检查新邮件",

        // Command Palette Contextual Selection & Settings Shortcuts
        "palette.section.selection": "当前选中邮件",
        "palette.section.selection_batch": "已选中 %lld 封邮件",
        "palette.section.recent": "最近使用",
        "palette.action.undo_triage": "撤销上次整理",
        "palette.action.archive": "归档",
        "palette.action.move_to_inbox": "移回收件箱",
        "palette.action.delete": "删除",
        "palette.action.mark_read": "标为已读",
        "palette.action.mark_unread": "标为未读",
        "palette.action.star": "加星标",
        "palette.action.unstar": "取消星标",
        "palette.action.snooze_later_today": "今天稍后提醒（4 小时后）",
        "palette.action.snooze_tomorrow": "明天上午 9:00 提醒",
        "palette.action.settings_accounts": "账户设置",
        "palette.action.settings_accounts_sub": "管理 IMAP、SMTP、OAuth 与签名",
        "palette.action.settings_ai": "AI 助手设置",
        "palette.action.settings_ai_sub": "配置模型、摘要与回复草稿",
        "palette.action.settings_connection": "连接与同步设置",
        "palette.action.settings_connection_sub": "本地服务、远程地址与同步健康",
        "palette.action.settings_privacy": "隐私与安全设置",
        "palette.action.settings_privacy_sub": "远程图片、受信任发件人与验证码",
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
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }
}
