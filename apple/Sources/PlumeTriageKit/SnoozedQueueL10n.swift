import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Snoozed Queue Wake-Up Timeline bar, bucket filters, countdown badges,
/// and quick reschedule / wake actions.
public enum SnoozedQueueL10n: Sendable {
    public static let enTable: [String: String] = [
        "snoozed.queue.filter.all": "All",
        "snoozed.queue.filter.waking_today": "Today",
        "snoozed.queue.filter.tomorrow": "Tomorrow",
        "snoozed.queue.filter.this_week": "This Week",
        "snoozed.queue.filter.later": "Later",
        "snoozed.queue.sort.soonest_wake": "Soonest Wake",
        "snoozed.queue.sort.newest": "Newest",
        "snoozed.queue.sort.tooltip": "Switch snoozed sort order",
        "snoozed.queue.action.wake_now": "Wake Now",
        "snoozed.queue.action.wake_now_help": "Wake up now and return to Inbox",
        "snoozed.queue.action.push_1d": "+1d",
        "snoozed.queue.action.push_1d_full": "Push +1 Day",
        "snoozed.queue.action.push_1w": "+1w",
        "snoozed.queue.action.push_1w_full": "Push +1 Week",
        "snoozed.queue.action.reschedule": "Reschedule…",
        "snoozed.queue.action.reschedule_help": "Pick a new wake-up time",
        "snoozed.queue.select_hint": "Select a message to wake now, push, or reschedule",
        "snoozed.queue.filtered_empty.title": "No %@ snoozed emails",
        "snoozed.queue.filtered_empty.subtitle": "Switch back to All to review your remaining snoozed queue.",
        "snoozed.queue.filtered_empty.show_all": "Show All",
        "snoozed.queue.label.waking_now": "Waking now",
        "snoozed.queue.label.wakes_in_hours": "Wakes in %lldh",
        "snoozed.queue.label.wakes_in_minutes": "Wakes in %lldm",
        "snoozed.queue.label.tomorrow_time": "Tomorrow %@",
        "snoozed.queue.label.wakes_in_days": "Wakes in %lldd",
    ]

    public static let zhHansTable: [String: String] = [
        "snoozed.queue.filter.all": "全部",
        "snoozed.queue.filter.waking_today": "今天",
        "snoozed.queue.filter.tomorrow": "明天",
        "snoozed.queue.filter.this_week": "本周",
        "snoozed.queue.filter.later": "更晚",
        "snoozed.queue.sort.soonest_wake": "即将唤醒",
        "snoozed.queue.sort.newest": "最新接收",
        "snoozed.queue.sort.tooltip": "切换稍后提醒排序方式",
        "snoozed.queue.action.wake_now": "立即唤醒",
        "snoozed.queue.action.wake_now_help": "立即唤醒并移回收件箱",
        "snoozed.queue.action.push_1d": "+1天",
        "snoozed.queue.action.push_1d_full": "顺延 1 天",
        "snoozed.queue.action.push_1w": "+1周",
        "snoozed.queue.action.push_1w_full": "顺延 1 周",
        "snoozed.queue.action.reschedule": "改期…",
        "snoozed.queue.action.reschedule_help": "重新选择唤醒时间",
        "snoozed.queue.select_hint": "选择一封邮件以立即唤醒、顺延或改期",
        "snoozed.queue.filtered_empty.title": "暂无「%@」唤醒邮件",
        "snoozed.queue.filtered_empty.subtitle": "可切换回「全部」查看其余稍后提醒邮件。",
        "snoozed.queue.filtered_empty.show_all": "查看全部",
        "snoozed.queue.label.waking_now": "即将唤醒",
        "snoozed.queue.label.wakes_in_hours": "%lld小时后唤醒",
        "snoozed.queue.label.wakes_in_minutes": "%lld分钟后唤醒",
        "snoozed.queue.label.tomorrow_time": "明天 %@",
        "snoozed.queue.label.wakes_in_days": "%lld天后唤醒",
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
