import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Sent Reply Radar triage bar, status badges, and polite nudge drafts.
public enum SentReplyRadarL10n: Sendable {
    public static let enTable: [String: String] = [
        "sent.radar.filter.all": "All",
        "sent.radar.filter.awaiting": "Awaiting",
        "sent.radar.filter.tracking": "Tracked",
        "sent.radar.filter.replied": "Replied",
        "sent.radar.sort.oldest_unanswered": "Oldest Unanswered",
        "sent.radar.sort.newest_sent": "Newest",
        "sent.radar.sort.tooltip": "Switch sent mail sort order (↑/↓ to navigate)",
        "sent.radar.status.awaiting_days": "Awaiting · %lldd",
        "sent.radar.status.awaiting_hours": "Awaiting · %lldh",
        "sent.radar.status.awaiting_recent": "Awaiting · Just now",
        "sent.radar.status.tracked": "Tracked",
        "sent.radar.status.replied": "Replied",
        "sent.radar.action.track_3d": "Track +3d",
        "sent.radar.action.track_3d_help": "Remind me to follow up in 3 days if there is no reply",
        "sent.radar.action.tracked": "Tracked",
        "sent.radar.action.tracked_help": "Follow-up reminder is already scheduled",
        "sent.radar.action.nudge": "Nudge",
        "sent.radar.action.nudge_help": "Open a pre-filled polite follow-up email to the recipient",
        "sent.radar.select_hint": "Select or ↑/↓ to track +3d or nudge",
        "sent.radar.shortcut.nav_badge": "↑/↓",
        "sent.radar.shortcut.nav_help": "Use ↑/↓ arrow keys to move between sent emails",
        "sent.radar.filtered_empty.title": "No %@ sent emails",
        "sent.radar.filtered_empty.subtitle": "Switch back to All to review all sent emails.",
        "sent.radar.filtered_empty.show_all": "Show All",
        "sent.radar.subject.fallback": "(No Subject)",
    ]

    public static let zhHansTable: [String: String] = [
        "sent.radar.filter.all": "全部",
        "sent.radar.filter.awaiting": "等待回复",
        "sent.radar.filter.tracking": "已跟踪",
        "sent.radar.filter.replied": "已回复",
        "sent.radar.sort.oldest_unanswered": "久未回复优先",
        "sent.radar.sort.newest_sent": "按发送时间",
        "sent.radar.sort.tooltip": "切换已发送排序方式（↑/↓ 切换列表）",
        "sent.radar.status.awaiting_days": "等待回复 · %lld天",
        "sent.radar.status.awaiting_hours": "等待回复 · %lld小时",
        "sent.radar.status.awaiting_recent": "等待回复 · 刚刚",
        "sent.radar.status.tracked": "已跟踪",
        "sent.radar.status.replied": "已回复",
        "sent.radar.action.track_3d": "跟踪 +3天",
        "sent.radar.action.track_3d_help": "3 天后若仍未回复则提醒跟进",
        "sent.radar.action.tracked": "已设跟踪",
        "sent.radar.action.tracked_help": "已设置跟进提醒",
        "sent.radar.action.nudge": "礼貌催办",
        "sent.radar.action.nudge_help": "打开预填好的礼貌跟进邮件草稿",
        "sent.radar.select_hint": "点选或 ↑/↓ 切换邮件以跟踪或催办",
        "sent.radar.shortcut.nav_badge": "↑/↓",
        "sent.radar.shortcut.nav_help": "使用 ↑/↓ 方向键切换已发送邮件",
        "sent.radar.filtered_empty.title": "暂无「%@」已发送邮件",
        "sent.radar.filtered_empty.subtitle": "可切换回「全部」查看其余已发送邮件。",
        "sent.radar.filtered_empty.show_all": "查看全部",
        "sent.radar.subject.fallback": "（无主题）",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
