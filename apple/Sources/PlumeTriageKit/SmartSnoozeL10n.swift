import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// the Smart Snooze Palette, customizable schedule presets, and parser feedback.
public enum SmartSnoozeL10n {
    public static let en: [String: String] = [
        "snooze.palette.title": "Smart Snooze",
        "snooze.palette.batch_title": "Snooze %lld Messages",
        "snooze.palette.placeholder": "tomorrow 9am, fri 2pm, in 2h, 明天9点…",
        "snooze.palette.parsed_badge": "Wake",
        "snooze.palette.apply_hint": "Press ↩ to snooze",
        "snooze.palette.invalid_hint": "Try \"in 2h\", \"tomorrow 9am\", \"fri 2pm\", or \"18:30\"",
        "snooze.palette.unrecognized": "Unrecognized or past time",
        "snooze.palette.presets_header": "QUICK PRESETS",
        "snooze.palette.footer_hint": "↑↓ Select · ↩ Apply · ⌘1–⌘6 Quick · Esc Close",
        "snooze.palette.preset_hours": "Preset Hours",
        "snooze.palette.reset_hours": "Reset",
        "snooze.palette.clear_input": "Clear",
        "snooze.palette.unsnooze": "Unsnooze now",
        "snooze.preset.later_today": "Later Today",
        "snooze.preset.tonight": "Tonight",
        "snooze.preset.tomorrow_morning": "Tomorrow Morning",
        "snooze.preset.this_weekend": "This Weekend",
        "snooze.preset.next_week": "Next Week",
        "snooze.preset.next_month": "Next Month",
        "snooze.prefs.later_offset": "Later Today",
        "snooze.prefs.later_offset_value": "+%lldh",
        "snooze.prefs.morning": "Morning",
        "snooze.prefs.afternoon": "Afternoon",
        "snooze.prefs.evening": "Evening",
        "snooze.prefs.weekend": "Weekend (Sat)",
        "snooze.prefs.next_week": "Next Week (Mon)",
        "snooze.kind.relative": "Relative",
        "snooze.kind.period": "Period",
        "snooze.kind.weekday": "Weekday",
        "snooze.kind.time": "Time",
        "snooze.kind.datetime": "Date & Time",
        "snooze.toast.batch": "Snoozed %lld messages",
    ]

    public static let zhHans: [String: String] = [
        "snooze.palette.title": "智能稍后提醒",
        "snooze.palette.batch_title": "稍后提醒 %lld 封邮件",
        "snooze.palette.placeholder": "明天上午9点、周五3点、2小时后、in 2h…",
        "snooze.palette.parsed_badge": "唤醒",
        "snooze.palette.apply_hint": "按 ↩ 确认推迟",
        "snooze.palette.invalid_hint": "可输入“2小时后”、“明天上午9点”、“周五下午3点”或“18:30”",
        "snooze.palette.unrecognized": "未能识别或时间已过",
        "snooze.palette.presets_header": "快捷预设",
        "snooze.palette.footer_hint": "↑↓ 选择 · ↩ 确认 · ⌘1–⌘6 快捷 · Esc 关闭",
        "snooze.palette.preset_hours": "预设时段",
        "snooze.palette.reset_hours": "恢复默认",
        "snooze.palette.clear_input": "清除",
        "snooze.palette.unsnooze": "立即唤醒至收件箱",
        "snooze.preset.later_today": "今天稍后",
        "snooze.preset.tonight": "今晚",
        "snooze.preset.tomorrow_morning": "明早",
        "snooze.preset.this_weekend": "本周末",
        "snooze.preset.next_week": "下周",
        "snooze.preset.next_month": "下个月",
        "snooze.prefs.later_offset": "今天稍后",
        "snooze.prefs.later_offset_value": "+%lld 小时",
        "snooze.prefs.morning": "早上",
        "snooze.prefs.afternoon": "下午",
        "snooze.prefs.evening": "晚上",
        "snooze.prefs.weekend": "周末（周六）",
        "snooze.prefs.next_week": "下周（周一）",
        "snooze.kind.relative": "相对时间",
        "snooze.kind.period": "自然时段",
        "snooze.kind.weekday": "星期",
        "snooze.kind.time": "指定时间",
        "snooze.kind.datetime": "日期时间",
        "snooze.toast.batch": "已推迟 %lld 封邮件",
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
