import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// Compose Propose Meeting Times (calendar availability & dual-timezone slot picker).
public enum ComposeMeetingTimesL10n: Sendable {
    public static let enTable: [String: String] = [
        "meeting.toolbar.button": "Times",
        "meeting.toolbar.help": "Propose meeting times from your calendar",

        "meeting.popover.title": "Propose Meeting Times",
        "meeting.popover.auto_pick": "Auto-Pick 3",
        "meeting.popover.auto_pick_help": "Automatically pick 3 well-spaced slots across upcoming days",
        "meeting.popover.clear": "Clear",
        "meeting.popover.refresh_help": "Refresh calendar availability",

        "meeting.controls.duration": "Duration",
        "meeting.controls.duration_min_fmt": "%lldm",
        "meeting.controls.buffer": "Buffer",
        "meeting.controls.buffer_none": "0m",
        "meeting.controls.buffer_min_fmt": "+%lldm",
        "meeting.controls.skip_weekends": "Weekdays only",
        "meeting.controls.secondary_tz": "Also show",
        "meeting.controls.tz_none": "Local only",

        "meeting.tz.america_los_angeles": "San Francisco / LA",
        "meeting.tz.america_new_york": "New York",
        "meeting.tz.europe_london": "London",
        "meeting.tz.asia_tokyo": "Tokyo",
        "meeting.tz.asia_shanghai": "Beijing / Shanghai",
        "meeting.tz.utc": "UTC",

        "meeting.calendar.demo_badge": "Demo calendar · %lld busy blocks",
        "meeting.calendar.synced_fmt": "Calendar synced · %lld busy blocks",
        "meeting.calendar.not_determined": "Calendar access not granted",
        "meeting.calendar.denied": "Calendar denied — showing working hours",
        "meeting.calendar.unavailable": "Calendar unavailable — showing working hours",
        "meeting.calendar.request_access": "Allow Access",
        "meeting.calendar.open_settings": "Settings",

        "meeting.slots.empty_title": "No open slots found",
        "meeting.slots.empty_hint": "Try a shorter duration or turn off Weekdays only.",
        "meeting.slots.selected_count_fmt": "%lld / %lld selected",
        "meeting.slots.limit_hint_fmt": "Pick up to %lld slots",

        "meeting.preview.title": "Email Preview",
        "meeting.preview.mode_markdown": "Markdown",
        "meeting.preview.mode_plain": "Plain text",
        "meeting.preview.empty": "Select one or more time slots above to preview.",

        "meeting.action.insert": "Insert Slots",
        "meeting.action.insert_count_fmt": "Insert %lld Slots",
        "meeting.action.copy": "Copy",
        "meeting.action.copied": "Copied",

        "meeting.proposal.intro_single": "Here are a few times I'm available (%@):",
        "meeting.proposal.intro_dual": "Here are a few times I'm available (%@ / %@):",
    ]

    public static let zhHansTable: [String: String] = [
        "meeting.toolbar.button": "时段",
        "meeting.toolbar.help": "从日历中提议空闲会议时段",

        "meeting.popover.title": "提议会议时段",
        "meeting.popover.auto_pick": "智能选 3 个",
        "meeting.popover.auto_pick_help": "在未来几天中自动挑选 3 个错峰空闲时段",
        "meeting.popover.clear": "清空",
        "meeting.popover.refresh_help": "刷新日历日程",

        "meeting.controls.duration": "时长",
        "meeting.controls.duration_min_fmt": "%lld分",
        "meeting.controls.buffer": "缓冲",
        "meeting.controls.buffer_none": "无",
        "meeting.controls.buffer_min_fmt": "+%lld分",
        "meeting.controls.skip_weekends": "仅工作日",
        "meeting.controls.secondary_tz": "附带时区",
        "meeting.controls.tz_none": "仅本地时区",

        "meeting.tz.america_los_angeles": "旧金山 / 洛杉矶",
        "meeting.tz.america_new_york": "纽约",
        "meeting.tz.europe_london": "伦敦",
        "meeting.tz.asia_tokyo": "东京",
        "meeting.tz.asia_shanghai": "北京 / 上海",
        "meeting.tz.utc": "UTC 协调世界时",

        "meeting.calendar.demo_badge": "演示日历 · %lld 个忙碌日程",
        "meeting.calendar.synced_fmt": "已同步日历 · %lld 个忙碌日程",
        "meeting.calendar.not_determined": "尚未授权访问日历",
        "meeting.calendar.denied": "日历权限未开启 — 仅按工作时间推荐",
        "meeting.calendar.unavailable": "日历不可用 — 仅按工作时间推荐",
        "meeting.calendar.request_access": "授权访问",
        "meeting.calendar.open_settings": "系统设置",

        "meeting.slots.empty_title": "暂无可用空闲时段",
        "meeting.slots.empty_hint": "可尝试缩短会议时长或关闭“仅工作日”限制。",
        "meeting.slots.selected_count_fmt": "已选 %lld / %lld 个",
        "meeting.slots.limit_hint_fmt": "最多可选 %lld 个时段",

        "meeting.preview.title": "插入内容预览",
        "meeting.preview.mode_markdown": "Markdown",
        "meeting.preview.mode_plain": "纯文本",
        "meeting.preview.empty": "请在上方选择一个或多个空闲时段进行预览。",

        "meeting.action.insert": "插入时段",
        "meeting.action.insert_count_fmt": "插入 %lld 个时段",
        "meeting.action.copy": "复制",
        "meeting.action.copied": "已复制",

        "meeting.proposal.intro_single": "以下是我方便安排会议的时间（%@）：",
        "meeting.proposal.intro_dual": "以下是我方便安排会议的时间（%@ / %@）：",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }
}
