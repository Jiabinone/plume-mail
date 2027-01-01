import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Inbox Zero Speed-Triage Deck (`TriageSprintSheetView`).
public enum TriageSprintL10n: Sendable {
    public static let enTable: [String: String] = [
        // Header & Entry Points
        "sprint.title": "Inbox Zero Sprint",
        "sprint.subtitle": "One message at a time",
        "sprint.close": "Exit Sprint",
        "sprint.finish": "Finish",
        "sprint.sidebar_button": "Sprint",
        "sprint.sidebar_button_help": "Start Inbox Zero Speed-Triage Sprint (⇧⌘I)",
        "sprint.command.title": "Start Inbox Zero Sprint",
        "sprint.command.subtitle": "Fly through unread & priority emails one card at a time",

        // Scope Tabs
        "sprint.scope.unread": "Unread",
        "sprint.scope.needs_reply": "Needs Reply",
        "sprint.scope.recent": "Recent Inbox",

        // Progress & Pace
        "sprint.progress": "%lld / %lld",
        "sprint.remaining_one": "1 left",
        "sprint.remaining_many": "%lld left",
        "sprint.pace_pill": "%@ / email",
        "sprint.pace_empty": "--",
        "sprint.up_next": "Up next: %@",

        // Card Badges & Metadata
        "sprint.badge.vip": "VIP",
        "sprint.badge.needs_reply": "Needs Reply",
        "sprint.badge.unread": "Unread",
        "sprint.badge.attachment": "Attachment",
        "sprint.badge.starred": "Starred",
        "sprint.badge.otp": "Code %@",
        "sprint.no_subject": "(No Subject)",
        "sprint.no_preview": "No preview text available for this message.",
        "sprint.to_prefix": "To %@",

        // Single-Key Actions & Hint Bar
        "sprint.action.archive": "Archive",
        "sprint.action.delete": "Delete",
        "sprint.action.mark_read": "Read",
        "sprint.action.snooze": "Snooze",
        "sprint.action.star": "Star",
        "sprint.action.unstar": "Unstar",
        "sprint.action.reply": "Reply",
        "sprint.action.skip": "Skip",
        "sprint.action.undo": "Undo",
        "sprint.action.deck_group_label": "Deck controls",
        "sprint.hint.esc_exit": "Exit sprint",
        "sprint.hint.bar": "E Archive · U Read · H Snooze · S Star · R Reply · D Delete · Space Skip · Z Undo · Esc Exit",

        // Snooze Presets
        "sprint.snooze.title": "Snooze until",
        "sprint.snooze.one_hour": "In 1 hour",
        "sprint.snooze.tomorrow_9am": "Tomorrow 9:00 AM",
        "sprint.snooze.next_monday_9am": "Next Monday 9:00 AM",

        // Empty States
        "sprint.empty.unread.title": "Zero Unread Mail",
        "sprint.empty.unread.subtitle": "No unread messages are waiting right now. Switch to Recent Inbox to review recent mail.",
        "sprint.empty.needs_reply.title": "No Replies Pending",
        "sprint.empty.needs_reply.subtitle": "All messages flagged for reply are handled.",
        "sprint.empty.recent.title": "Inbox Is Empty",
        "sprint.empty.recent.subtitle": "There are no messages available in this sprint scope.",
        "sprint.empty.switch_recent": "Switch to Recent Inbox",

        // Completion Summary Scorecard
        "sprint.summary.title_cleared": "Inbox Zero Achieved",
        "sprint.summary.title_finished": "Sprint Complete",
        "sprint.summary.subtitle_cleared": "Every message in this sprint deck has been triaged.",
        "sprint.summary.subtitle_finished": "Here is your speed-triage scorecard for this session.",
        "sprint.summary.stat.processed": "Processed",
        "sprint.summary.stat.duration": "Duration",
        "sprint.summary.stat.pace": "Avg Pace",
        "sprint.summary.stat.archived": "Archived",
        "sprint.summary.stat.marked_read": "Marked Read",
        "sprint.summary.stat.snoozed": "Snoozed",
        "sprint.summary.stat.deleted": "Deleted",
        "sprint.summary.stat.starred": "Starred",
        "sprint.summary.stat.skipped": "Skipped",
        "sprint.summary.restart": "Restart Sprint",
        "sprint.summary.done": "Done",

        // Inline Feedback
        "sprint.feedback.starred": "Starred",
        "sprint.feedback.unstarred": "Removed star",
        "sprint.feedback.undone": "Restored previous card",
    ]

    public static let zhHansTable: [String: String] = [
        // Header & Entry Points
        "sprint.title": "收件箱清零冲刺",
        "sprint.subtitle": "一次专注处理一封邮件",
        "sprint.close": "退出冲刺",
        "sprint.finish": "结束",
        "sprint.sidebar_button": "冲刺",
        "sprint.sidebar_button_help": "开启收件箱极速清零冲刺 (⇧⌘I)",
        "sprint.command.title": "开启收件箱清零冲刺",
        "sprint.command.subtitle": "逐张卡片极速处理未读与重要邮件",

        // Scope Tabs
        "sprint.scope.unread": "未读",
        "sprint.scope.needs_reply": "待回复",
        "sprint.scope.recent": "最近收件箱",

        // Progress & Pace
        "sprint.progress": "%lld / %lld",
        "sprint.remaining_one": "剩余 1 封",
        "sprint.remaining_many": "剩余 %lld 封",
        "sprint.pace_pill": "%@ / 封",
        "sprint.pace_empty": "--",
        "sprint.up_next": "下一封：%@",

        // Card Badges & Metadata
        "sprint.badge.vip": "VIP",
        "sprint.badge.needs_reply": "待回复",
        "sprint.badge.unread": "未读",
        "sprint.badge.attachment": "有附件",
        "sprint.badge.starred": "已星标",
        "sprint.badge.otp": "验证码 %@",
        "sprint.no_subject": "（无主题）",
        "sprint.no_preview": "此邮件暂无正文预览。",
        "sprint.to_prefix": "收件人 %@",

        // Single-Key Actions & Hint Bar
        "sprint.action.archive": "归档",
        "sprint.action.delete": "删除",
        "sprint.action.mark_read": "标为已读",
        "sprint.action.snooze": "稍后提醒",
        "sprint.action.star": "星标",
        "sprint.action.unstar": "取消星标",
        "sprint.action.reply": "回复",
        "sprint.action.skip": "跳过",
        "sprint.action.undo": "撤销",
        "sprint.action.deck_group_label": "卡片控制",
        "sprint.hint.esc_exit": "退出冲刺",
        "sprint.hint.bar": "E 归档 · U 已读 · H 稍后 · S 星标 · R 回复 · D 删除 · 空格 跳过 · Z 撤销 · Esc 退出",

        // Snooze Presets
        "sprint.snooze.title": "稍后提醒时间",
        "sprint.snooze.one_hour": "1 小时后",
        "sprint.snooze.tomorrow_9am": "明天上午 9:00",
        "sprint.snooze.next_monday_9am": "下周一上午 9:00",

        // Empty States
        "sprint.empty.unread.title": "未读邮件已清零",
        "sprint.empty.unread.subtitle": "当前没有待处理的未读邮件，可切换到「最近收件箱」继续整理。",
        "sprint.empty.needs_reply.title": "暂无待回复邮件",
        "sprint.empty.needs_reply.subtitle": "所有标记为待回复的邮件均已处理完毕。",
        "sprint.empty.recent.title": "收件箱暂无邮件",
        "sprint.empty.recent.subtitle": "当前冲刺范围内暂无可处理的邮件。",
        "sprint.empty.switch_recent": "切换到最近收件箱",

        // Completion Summary Scorecard
        "sprint.summary.title_cleared": "收件箱已清零",
        "sprint.summary.title_finished": "冲刺结束",
        "sprint.summary.subtitle_cleared": "本轮冲刺队列中的邮件已全部处理完毕。",
        "sprint.summary.subtitle_finished": "以下是本次极速整理冲刺的效率战报。",
        "sprint.summary.stat.processed": "已处理",
        "sprint.summary.stat.duration": "总耗时",
        "sprint.summary.stat.pace": "平均速度",
        "sprint.summary.stat.archived": "已归档",
        "sprint.summary.stat.marked_read": "标为已读",
        "sprint.summary.stat.snoozed": "稍后提醒",
        "sprint.summary.stat.deleted": "已删除",
        "sprint.summary.stat.starred": "加星标",
        "sprint.summary.stat.skipped": "已跳过",
        "sprint.summary.restart": "重新开始",
        "sprint.summary.done": "完成",

        // Inline Feedback
        "sprint.feedback.starred": "已加星标",
        "sprint.feedback.unstarred": "已取消星标",
        "sprint.feedback.undone": "已撤销并恢复上一张卡片",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        TriageFlowL10n.resolvedLocaleCode(from: localeCode)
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
