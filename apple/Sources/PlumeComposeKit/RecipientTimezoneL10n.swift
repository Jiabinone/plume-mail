import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// Compose Recipient Timezone & Polite Send Radar.
public enum RecipientTimezoneL10n: Sendable {
    public static let enTable: [String: String] = [
        "tz.strip.prefix": "Recipient Time",
        "tz.strip.more_fmt": "+%lld",
        "tz.strip.count_fmt": "%lld",
        "tz.strip.estimated_badge": "Est.",
        "tz.strip.schedule_cta_fmt": "Schedule %@",
        "tz.strip.schedule_help": "Schedule send for recipients' working hours",
        "tz.strip.pill_help": "Inspect recipient local clocks and adjust timezones",
        "tz.strip.demo_pill": "Timezone Radar Demo",
        "tz.strip.demo_pill_help": "Load cross-timezone demo recipients (Tokyo, London, San Francisco)",

        "tz.status.working_hours": "Working Hours",
        "tz.status.early_evening": "Early Evening",
        "tz.status.quiet_hours": "Quiet Hours",
        "tz.status.weekend": "Weekend",

        "tz.confidence.confirmed": "Confirmed",
        "tz.confidence.estimated": "Estimated (TLD)",

        "tz.day.yesterday": "Yesterday",
        "tz.day.today": "Today",
        "tz.day.tomorrow": "Tomorrow",

        "tz.offset.same": "Same TZ",

        "tz.suggest.reason.all_working": "All recipients are in 09:00–18:00 workday hours.",
        "tz.suggest.reason.earliest_morning": "Earliest workday 09:00 opening for quiet-hours recipients.",

        "tz.popover.title": "Recipient Timezone Radar",
        "tz.popover.subtitle": "100% local · Zero network lookup",
        "tz.popover.legend_work": "Work 09–18",
        "tz.popover.legend_now": "Now",
        "tz.popover.empty_title": "No cross-timezone recipients detected",
        "tz.popover.empty_hint": "Add recipients with country domains (e.g. .jp, .co.uk) or set a contact/domain timezone.",
        "tz.popover.load_demo": "Load Demo Recipients",
        "tz.popover.scope_label": "Apply to",
        "tz.popover.scope_email": "This contact",
        "tz.popover.scope_domain": "Entire @%@",
        "tz.popover.tz_label": "Timezone",
        "tz.popover.tz_auto": "Auto (Default)",
        "tz.popover.reset_override": "Reset",
        "tz.popover.reset_help": "Remove manual timezone override and revert to automatic detection",
        "tz.popover.schedule_primary_fmt": "Schedule Polite Send · %@",
        "tz.popover.impacted_fmt": "%lld quiet/weekend · %@",
        "tz.popover.all_good": "All recognized recipients are awake right now.",

        "tz.a11y.pill_fmt": "%@, %@, %@",
        "tz.a11y.schedule_fmt": "Schedule polite send at %@",

        "tz.preset.utc": "UTC",
        "tz.preset.london": "London",
        "tz.preset.paris": "Paris",
        "tz.preset.berlin": "Berlin",
        "tz.preset.zurich": "Zurich",
        "tz.preset.amsterdam": "Amsterdam",
        "tz.preset.dubai": "Dubai",
        "tz.preset.singapore": "Singapore",
        "tz.preset.shanghai": "Beijing / Shanghai",
        "tz.preset.hong_kong": "Hong Kong",
        "tz.preset.taipei": "Taipei",
        "tz.preset.seoul": "Seoul",
        "tz.preset.tokyo": "Tokyo",
        "tz.preset.sydney": "Sydney",
        "tz.preset.new_york": "New York",
        "tz.preset.toronto": "Toronto",
        "tz.preset.chicago": "Chicago",
        "tz.preset.denver": "Denver",
        "tz.preset.los_angeles": "San Francisco",
    ]

    public static let zhHansTable: [String: String] = [
        "tz.strip.prefix": "对方时间",
        "tz.strip.more_fmt": "+%lld",
        "tz.strip.count_fmt": "%lld人",
        "tz.strip.estimated_badge": "约",
        "tz.strip.schedule_cta_fmt": "定时 %@",
        "tz.strip.schedule_help": "一键按收件人工作时段定时发送",
        "tz.strip.pill_help": "查看收件人当地时间并自定义联系人或域名时区",
        "tz.strip.demo_pill": "跨时区雷达演示",
        "tz.strip.demo_pill_help": "加载跨时区示例收件人（东京、伦敦、旧金山）",

        "tz.status.working_hours": "工作时段",
        "tz.status.early_evening": "傍晚时段",
        "tz.status.quiet_hours": "静默深夜",
        "tz.status.weekend": "周末休息",

        "tz.confidence.confirmed": "已指定",
        "tz.confidence.estimated": "域名推断",

        "tz.day.yesterday": "昨日",
        "tz.day.today": "今日",
        "tz.day.tomorrow": "明日",

        "tz.offset.same": "同时区",

        "tz.suggest.reason.all_working": "所有收件人均处于 09:00–18:00 工作时段。",
        "tz.suggest.reason.earliest_morning": "受静默影响收件人最早进入工作日 09:00 的时刻。",

        "tz.popover.title": "收件人时区与礼貌发送雷达",
        "tz.popover.subtitle": "100% 本地计算 · 零网络请求",
        "tz.popover.legend_work": "工作 09–18",
        "tz.popover.legend_now": "当前",
        "tz.popover.empty_title": "暂未识别到跨时区收件人",
        "tz.popover.empty_hint": "输入国家/地区域名邮箱（如 .jp、.co.uk），或手动为联系人/域名指定时区。",
        "tz.popover.load_demo": "加载跨时区示例",
        "tz.popover.scope_label": "生效范围",
        "tz.popover.scope_email": "仅此联系人",
        "tz.popover.scope_domain": "整个 @%@",
        "tz.popover.tz_label": "时区",
        "tz.popover.tz_auto": "自动推断（默认）",
        "tz.popover.reset_override": "重置",
        "tz.popover.reset_help": "清除手动时区记忆并恢复自动推断",
        "tz.popover.schedule_primary_fmt": "按工作时段定时发送 · %@",
        "tz.popover.impacted_fmt": "%lld 位处于静默/周末 · %@",
        "tz.popover.all_good": "当前已识别的收件人均处于适宜阅读时段。",

        "tz.a11y.pill_fmt": "%@，%@，%@",
        "tz.a11y.schedule_fmt": "按 %@ 礼貌定时发送",

        "tz.preset.utc": "UTC 协调世界时",
        "tz.preset.london": "伦敦",
        "tz.preset.paris": "巴黎",
        "tz.preset.berlin": "柏林",
        "tz.preset.zurich": "苏黎世",
        "tz.preset.amsterdam": "阿姆斯特丹",
        "tz.preset.dubai": "迪拜",
        "tz.preset.singapore": "新加坡",
        "tz.preset.shanghai": "北京 / 上海",
        "tz.preset.hong_kong": "香港",
        "tz.preset.taipei": "台北",
        "tz.preset.seoul": "首尔",
        "tz.preset.tokyo": "东京",
        "tz.preset.sydney": "悉尼",
        "tz.preset.new_york": "纽约",
        "tz.preset.toronto": "多伦多",
        "tz.preset.chicago": "芝加哥",
        "tz.preset.denver": "丹佛",
        "tz.preset.los_angeles": "旧金山",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    public static func statusLabel(_ status: RecipientCourtesyStatus, localeCode: String) -> String {
        switch status {
        case .workingHours:
            return string("tz.status.working_hours", localeCode: localeCode)
        case .earlyEvening:
            return string("tz.status.early_evening", localeCode: localeCode)
        case .quietHours:
            return string("tz.status.quiet_hours", localeCode: localeCode)
        case .weekend:
            return string("tz.status.weekend", localeCode: localeCode)
        }
    }

    public static func dayOffsetLabel(_ offset: RecipientDayOffset, localeCode: String) -> String {
        switch offset {
        case .yesterday:
            return string("tz.day.yesterday", localeCode: localeCode)
        case .today:
            return string("tz.day.today", localeCode: localeCode)
        case .tomorrow:
            return string("tz.day.tomorrow", localeCode: localeCode)
        }
    }

    public static func confidenceLabel(_ confidence: RecipientTimezoneConfidence, localeCode: String) -> String {
        switch confidence {
        case .confirmed:
            return string("tz.confidence.confirmed", localeCode: localeCode)
        case .estimated:
            return string("tz.confidence.estimated", localeCode: localeCode)
        }
    }

    public static func formatSuggestedDate(_ date: Date, localeCode: String, timeZone: TimeZone = .current) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en_US_POSIX")
        let pattern = isZh ? "M/d EEE HH:mm" : "EEE HH:mm"
        return PlumeDateFormatterPool.shared.string(
            from: date,
            dateFormat: pattern,
            locale: locale,
            timeZone: timeZone
        )
    }
}
