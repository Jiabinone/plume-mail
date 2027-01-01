import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// customizable trackpad swipe triage actions and settings.
public enum SwipeTriageL10n {
    public static let en: [String: String] = [
        "swipe.settings.section": "Trackpad Swipe Gestures",
        "swipe.settings.subtitle": "Customize two-finger swipe triage actions on message rows.",
        "swipe.settings.footer": "Swipe right (leading) or left (trailing) on any message row with two fingers. Disable Full Swipe to prevent accidental archive or delete.",
        "swipe.settings.reset": "Reset to Default",
        "swipe.preview.label": "Gesture Preview",
        "swipe.preview.row_title": "Message Row",
        "swipe.preview.swipe_right_hint": "Swipe Right",
        "swipe.preview.swipe_left_hint": "Swipe Left",
        "swipe.preview.disabled": "Disabled",
        "swipe.leading.primary": "Swipe Right — Primary",
        "swipe.leading.secondary": "Swipe Right — Secondary",
        "swipe.trailing.primary": "Swipe Left — Primary",
        "swipe.trailing.secondary": "Swipe Left — Secondary",
        "swipe.full_swipe.toggle": "Full Swipe Triggers Primary Action",
        "swipe.full_swipe.hint": "Dragging all the way across a row executes the primary action automatically; turn off to require an explicit tap.",
        "swipe.action.archive": "Archive",
        "swipe.action.delete": "Delete",
        "swipe.action.toggle_read": "Mark Read / Unread",
        "swipe.action.toggle_star": "Star / Unstar",
        "swipe.action.toggle_pin": "Pin / Unpin",
        "swipe.action.snooze": "Snooze",
        "swipe.action.toggle_needs_reply": "Needs Reply",
        "swipe.action.mute_thread": "Mute Thread",
        "swipe.action.none": "None",
    ]

    public static let zhHans: [String: String] = [
        "swipe.settings.section": "触控板滑动手势",
        "swipe.settings.subtitle": "自定义邮件列表行上的触控板双指滑动分拣手势。",
        "swipe.settings.footer": "在任意邮件行上双指右滑或左滑即可快速分拣。关闭「全滑触发主动作」可防止滑动过头误操作。",
        "swipe.settings.reset": "恢复默认",
        "swipe.preview.label": "手势实时预览",
        "swipe.preview.row_title": "邮件列表行",
        "swipe.preview.swipe_right_hint": "向右滑",
        "swipe.preview.swipe_left_hint": "向左滑",
        "swipe.preview.disabled": "未启用",
        "swipe.leading.primary": "向右滑 — 主动作",
        "swipe.leading.secondary": "向右滑 — 次动作",
        "swipe.trailing.primary": "向左滑 — 主动作",
        "swipe.trailing.secondary": "向左滑 — 次动作",
        "swipe.full_swipe.toggle": "全滑触发主动作",
        "swipe.full_swipe.hint": "滑动到底时自动执行该侧主动作；关闭后需点击显露的按钮，有效防止误删或误归档。",
        "swipe.action.archive": "归档",
        "swipe.action.delete": "删除",
        "swipe.action.toggle_read": "标为已读 / 未读",
        "swipe.action.toggle_star": "加星 / 取消星标",
        "swipe.action.toggle_pin": "置顶 / 取消置顶",
        "swipe.action.snooze": "稍后提醒",
        "swipe.action.toggle_needs_reply": "标记待回复",
        "swipe.action.mute_thread": "静音会话",
        "swipe.action.none": "无动作",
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
}
