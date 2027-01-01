import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// Daily Briefing 2.0: Interactive Morning Catch-Up Action Deck & Markdown Export.
public enum DailyBriefingActionL10n: Sendable {
    public static let enTable: [String: String] = [
        "briefing.deck.progress_count": "%lld / %lld handled",
        "briefing.deck.progress_complete": "All caught up!",
        "briefing.deck.hide_handled": "Hide Handled",
        "briefing.deck.hide_handled_help": "Hide already triaged items from each section",
        "briefing.deck.copy_markdown": "Copy Markdown",
        "briefing.deck.copied_markdown": "Copied",
        "briefing.deck.copy_markdown_help": "Copy briefing as a Markdown checklist with Plume deep links",
        "briefing.deck.batch.mark_read": "Mark Section Read",
        "briefing.deck.batch.mark_read_help": "Mark all remaining items in this section as read",
        "briefing.deck.batch.archive": "Archive Section",
        "briefing.deck.batch.archive_help": "Archive remaining informational items in this section",
        "briefing.deck.section_cleared": "Cleared (%lld)",
        "briefing.deck.action.mark_read": "Mark Read",
        "briefing.deck.action.archive": "Archive",
        "briefing.deck.action.star": "Star",
        "briefing.deck.action.snooze_tomorrow": "Snooze Tomorrow 9:00",
        "briefing.deck.action.open": "Open",
        "briefing.deck.outcome.marked_read": "Read",
        "briefing.deck.outcome.archived": "Archived",
        "briefing.deck.outcome.starred": "Starred",
        "briefing.deck.outcome.snoozed": "Snoozed",
        "briefing.deck.md.title": "Daily Inbox Briefing",
        "briefing.deck.md.window": "Window: Last %lldh · Analyzed: %lld emails",
        "briefing.deck.md.progress": "Catch-up progress: %lld / %lld handled",
        "briefing.deck.md.urgency_high": "[Urgent]",
        "briefing.deck.md.no_subject": "(No Subject)",
        "briefing.deck.md.open_link": "Open in Plume",
        "briefing.deck.md.empty": "No briefing items in this timeframe.",
        "briefing.deck.a11y.progress": "Morning catch-up progress",
    ]

    public static let zhHansTable: [String: String] = [
        "briefing.deck.progress_count": "已处理 %lld / %lld",
        "briefing.deck.progress_complete": "今日简报已全部清零",
        "briefing.deck.hide_handled": "隐藏已处理",
        "briefing.deck.hide_handled_help": "在各分区中折叠已处理的条目",
        "briefing.deck.copy_markdown": "复制 Markdown",
        "briefing.deck.copied_markdown": "已复制",
        "briefing.deck.copy_markdown_help": "复制为含 Plume 原信深链接的 Markdown 清单",
        "briefing.deck.batch.mark_read": "本区标为已读",
        "briefing.deck.batch.mark_read_help": "将本分区剩余条目全部标为已读",
        "briefing.deck.batch.archive": "本区归档",
        "briefing.deck.batch.archive_help": "归档本分区剩余低干扰条目",
        "briefing.deck.section_cleared": "本区已清零（%lld）",
        "briefing.deck.action.mark_read": "标为已读",
        "briefing.deck.action.archive": "归档",
        "briefing.deck.action.star": "加星标",
        "briefing.deck.action.snooze_tomorrow": "延后至明早 9:00",
        "briefing.deck.action.open": "查看原信",
        "briefing.deck.outcome.marked_read": "已读",
        "briefing.deck.outcome.archived": "已归档",
        "briefing.deck.outcome.starred": "已加星",
        "briefing.deck.outcome.snoozed": "已延后",
        "briefing.deck.md.title": "每日收件箱简报",
        "briefing.deck.md.window": "时间范围：过去 %lld 小时 · 已分析 %lld 封邮件",
        "briefing.deck.md.progress": "清零进度：已处理 %lld / %lld",
        "briefing.deck.md.urgency_high": "[加急]",
        "briefing.deck.md.no_subject": "(无主题)",
        "briefing.deck.md.open_link": "在 Plume 中打开",
        "briefing.deck.md.empty": "当前时间范围内暂无简报条目。",
        "briefing.deck.a11y.progress": "晨间清零进度",
    ]

    public static let allKeys: [String] = Array(enTable.keys).sorted()

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }
}
