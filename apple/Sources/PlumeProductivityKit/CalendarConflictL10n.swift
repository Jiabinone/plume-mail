import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// Calendar Invite Conflict Radar, mini day-timeline, and reschedule reply drafting.
public enum CalendarConflictL10n: Sendable {
    public static let enTable: [String: String] = [
        "calendar.conflict.status.free": "Free",
        "calendar.conflict.status.free_detail": "No conflicts on your calendar",
        "calendar.conflict.status.conflict": "Conflict",
        "calendar.conflict.status.conflict_single": "Overlaps with \"%@\"",
        "calendar.conflict.status.conflict_multi": "Overlaps with \"%@\" (+%lld)",
        "calendar.conflict.status.tight_buffer": "Back-to-back",
        "calendar.conflict.status.tight_buffer_detail": "%lldm buffer near \"%@\"",
        "calendar.conflict.status.tight_buffer_zero": "Back-to-back with \"%@\"",
        "calendar.conflict.status.all_day": "All-day",
        "calendar.conflict.status.all_day_detail": "%lld timed event(s) on this day",
        "calendar.conflict.status.all_day_clear": "No timed events on this day",
        "calendar.conflict.status.cancelled": "Cancelled",
        "calendar.conflict.status.cancelled_detail": "This invitation was cancelled",
        "calendar.conflict.timeline_title": "Day Schedule",
        "calendar.conflict.demo_badge": "Demo Calendar",
        "calendar.conflict.invite_label": "This invite",
        "calendar.conflict.free_slots_label": "Open slots:",
        "calendar.conflict.suggest_alt_time": "Suggest Alt Time",
        "calendar.conflict.propose_slot_hint": "Draft reschedule reply proposing %@",
        "calendar.conflict.permission_prompt": "Check Apple Calendar for scheduling conflicts",
        "calendar.conflict.check_button": "Check Apple Calendar",
        "calendar.conflict.permission_denied": "Calendar access is turned off in System Settings",
        "calendar.conflict.unavailable": "Apple Calendar is unavailable",
    ]

    public static let zhHansTable: [String: String] = [
        "calendar.conflict.status.free": "空闲可参加",
        "calendar.conflict.status.free_detail": "当日日程无时间冲突",
        "calendar.conflict.status.conflict": "日程冲突",
        "calendar.conflict.status.conflict_single": "与「%@」时间冲突",
        "calendar.conflict.status.conflict_multi": "与「%@」等 %lld 项日程冲突",
        "calendar.conflict.status.tight_buffer": "前后紧邻",
        "calendar.conflict.status.tight_buffer_detail": "距「%@」仅 %lld 分钟间隔",
        "calendar.conflict.status.tight_buffer_zero": "与「%@」无缝衔接",
        "calendar.conflict.status.all_day": "全天日程",
        "calendar.conflict.status.all_day_clear": "当日暂无其他时段日程",
        "calendar.conflict.status.all_day_detail": "当日有 %lld 项时段日程",
        "calendar.conflict.status.cancelled": "会议已取消",
        "calendar.conflict.status.cancelled_detail": "此日程邀请已被取消",
        "calendar.conflict.timeline_title": "当日时间轴",
        "calendar.conflict.demo_badge": "演示日程",
        "calendar.conflict.invite_label": "当前邀请",
        "calendar.conflict.free_slots_label": "推荐空档：",
        "calendar.conflict.suggest_alt_time": "说明冲突并改期",
        "calendar.conflict.propose_slot_hint": "使用 %@ 生成改期回复草稿",
        "calendar.conflict.permission_prompt": "连接 Apple 日历以自动检测时间冲突",
        "calendar.conflict.check_button": "检查 Apple 日历",
        "calendar.conflict.permission_denied": "未开启日历访问权限，可在系统设置中授权",
        "calendar.conflict.unavailable": "当前无法读取 Apple 日历",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
