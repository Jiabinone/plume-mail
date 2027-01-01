import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Follow-Up Radar bar, urgency badges, nudge tone menu, and draft templates.
public enum FollowUpRadarL10n: Sendable {
    public static let enTable: [String: String] = [
        "followup.radar.filter.all": "All",
        "followup.radar.filter.overdue": "Overdue",
        "followup.radar.filter.due_today": "Due Today",
        "followup.radar.filter.upcoming": "Upcoming",
        "followup.radar.sort.most_urgent": "Most Urgent",
        "followup.radar.sort.newest": "Newest",
        "followup.radar.sort.tooltip": "Switch follow-up sort order (↑/↓ to navigate)",
        "followup.radar.action.nudge": "Nudge",
        "followup.radar.action.nudge_help": "Open a pre-filled polite follow-up draft (▾ for tones)",
        "followup.radar.tone.gentle": "Gentle",
        "followup.radar.tone.direct": "Direct",
        "followup.radar.tone.checkin": "Check-in",
        "followup.radar.action.extend_2d": "+2d",
        "followup.radar.action.extend_2d_full": "Extend follow-up +2 days (09:00)",
        "followup.radar.action.extend_1w": "+1w",
        "followup.radar.action.extend_1w_full": "Extend follow-up +1 week (09:00)",
        "followup.radar.action.done": "Done",
        "followup.radar.action.done_help": "Mark follow-up as resolved and clear reminder",
        "followup.radar.select_hint": "Select or ↑/↓ to nudge, extend, or resolve",
        "followup.radar.shortcut.nav_badge": "↑/↓",
        "followup.radar.shortcut.nav_help": "Use ↑/↓ arrow keys to move between follow-ups",
        "followup.radar.filtered_empty.title": "No %@ follow-ups",
        "followup.radar.filtered_empty.subtitle": "Switch back to All to review your remaining scheduled follow-ups.",
        "followup.radar.filtered_empty.show_all": "Show All",
        "followup.radar.label.overdue_days": "Overdue %lldd",
        "followup.radar.label.overdue_hours": "Overdue %lldh",
        "followup.radar.label.overdue_minutes": "Overdue %lldm",
        "followup.radar.label.due_now": "Due now",
        "followup.radar.label.due_in_hours": "Due in %lldh",
        "followup.radar.label.due_in_minutes": "Due in %lldm",
        "followup.radar.label.in_days": "In %lldd",
        "followup.radar.subject.fallback": "(No Subject)",
    ]

    public static let zhHansTable: [String: String] = [
        "followup.radar.filter.all": "全部",
        "followup.radar.filter.overdue": "已逾期",
        "followup.radar.filter.due_today": "今日到期",
        "followup.radar.filter.upcoming": "即将到期",
        "followup.radar.sort.most_urgent": "按紧迫度",
        "followup.radar.sort.newest": "按接收时间",
        "followup.radar.sort.tooltip": "切换跟进排序方式（↑/↓ 切换列表）",
        "followup.radar.action.nudge": "礼貌跟进",
        "followup.radar.action.nudge_help": "打开预填好的礼貌跟进草稿（点击 ▾ 切换语气）",
        "followup.radar.tone.gentle": "委婉提醒",
        "followup.radar.tone.direct": "简明直达",
        "followup.radar.tone.checkin": "近况询问",
        "followup.radar.action.extend_2d": "+2天",
        "followup.radar.action.extend_2d_full": "延后 2 天提醒（上午 09:00）",
        "followup.radar.action.extend_1w": "+1周",
        "followup.radar.action.extend_1w_full": "延后 1 周提醒（上午 09:00）",
        "followup.radar.action.done": "完成",
        "followup.radar.action.done_help": "标记该跟进已完成并清除提醒",
        "followup.radar.select_hint": "点选或 ↑/↓ 切换邮件以跟进、延后或完成",
        "followup.radar.shortcut.nav_badge": "↑/↓",
        "followup.radar.shortcut.nav_help": "使用 ↑/↓ 方向键切换跟进邮件",
        "followup.radar.filtered_empty.title": "暂无「%@」跟进项",
        "followup.radar.filtered_empty.subtitle": "可切换回「全部」查看其余已排期的跟进提醒。",
        "followup.radar.filtered_empty.show_all": "查看全部",
        "followup.radar.label.overdue_days": "已逾期 %lld 天",
        "followup.radar.label.overdue_hours": "已逾期 %lld 小时",
        "followup.radar.label.overdue_minutes": "已逾期 %lld 分钟",
        "followup.radar.label.due_now": "已到期",
        "followup.radar.label.due_in_hours": "%lld 小时后到期",
        "followup.radar.label.due_in_minutes": "%lld 分钟后到期",
        "followup.radar.label.in_days": "%lld 天后",
        "followup.radar.subject.fallback": "（无主题）",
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
