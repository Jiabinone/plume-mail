import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// the Cross-Inbox Unified Schedule & Commitment Calendar Hub (`UnifiedScheduleCalendar`).
public enum UnifiedScheduleCalendarL10n: Sendable {
    public static let enTable: [String: String] = [
        "sched_hub.sidebar.title": "Schedule Hub",
        "sched_hub.sidebar.help": "Unified Schedule & Commitment Calendar Hub",

        "sched_hub.sheet.title": "Schedule & Commitments",
        "sched_hub.sheet.subtitle": "Meetings · Scheduled Sends · Recurring · Snoozed · Follow-Ups",
        "sched_hub.sheet.demo_badge": "Demo Showcase",
        "sched_hub.sheet.refresh": "Refresh",
        "sched_hub.sheet.close": "Close",
        "sched_hub.sheet.export_md": "Export Markdown",
        "sched_hub.sheet.exported_md": "Copied",

        "sched_hub.nav.prev": "Previous",
        "sched_hub.nav.today": "Today",
        "sched_hub.nav.next": "Next",

        "sched_hub.stats.today": "Today %lld",
        "sched_hub.stats.overdue": "Overdue %lld",
        "sched_hub.stats.conflict": "Conflicts %lld",
        "sched_hub.stats.total": "%lld items",

        "sched_hub.mode.week": "Week",
        "sched_hub.mode.month": "Month",
        "sched_hub.mode.agenda": "Agenda",

        "sched_hub.kind.all": "All",
        "sched_hub.kind.meeting": "Meetings",
        "sched_hub.kind.scheduled_send": "Scheduled",
        "sched_hub.kind.recurring_send": "Recurring",
        "sched_hub.kind.snooze_wake": "Snoozed",
        "sched_hub.kind.follow_up_due": "Follow-Up",

        "sched_hub.filter.attention_only": "Overdue & Conflicts",
        "sched_hub.search.placeholder": "Search title, sender, recipient, account…",
        "sched_hub.search.clear": "Clear search",
        "sched_hub.filter.reset": "Reset Filters",

        "sched_hub.density.free": "Free",
        "sched_hub.density.light": "Light",
        "sched_hub.density.busy": "Busy",
        "sched_hub.density.heavy": "Heavy",

        "sched_hub.agenda.overdue": "Overdue",
        "sched_hub.agenda.today": "Today",
        "sched_hub.agenda.tomorrow": "Tomorrow",
        "sched_hub.agenda.this_week": "This Week",
        "sched_hub.agenda.later": "Later",

        "sched_hub.badge.overdue": "Overdue",
        "sched_hub.badge.conflict": "Conflict",
        "sched_hub.badge.sample": "Sample",

        "sched_hub.action.join_meeting": "Join Meeting",
        "sched_hub.action.open_email": "Open Email",
        "sched_hub.action.view_scheduled": "View Scheduled",
        "sched_hub.action.view_recurring": "Recurring Task",

        "sched_hub.day.count": "%lld items",
        "sched_hub.day.empty": "No commitments scheduled for this day.",

        "sched_hub.loading": "Aggregating schedules across inboxes…",
        "sched_hub.empty.title": "No Scheduled Commitments",
        "sched_hub.empty.subtitle": "Meetings, scheduled sends, recurring emails, snooze wakeups, and follow-ups will appear here.",
        "sched_hub.empty.filtered.title": "No Matching Commitments",
        "sched_hub.empty.filtered.subtitle": "Try clearing your search query or enabling more event types.",

        "sched_hub.toast.exported_md": "Copied Markdown schedule report",
        "sched_hub.toast.unverified_link": "Blocked unsafe meeting link",
        "sched_hub.toast.sample_unavailable": "Demo item has no local source email",
        "sched_hub.toast.scheduled_hint": "Scheduled send: %@",
        "sched_hub.toast.recurring_hint": "Recurring task: %@",

        "sched_hub.markdown.heading": "# Unified Schedule & Commitment Report",
        "sched_hub.markdown.summary": "Total: %lld items",
        "sched_hub.markdown.open_in_plume": "Open in Plume",
        "sched_hub.fallback.untitled": "(No Subject)",

        "sched_hub.a11y.mode_picker": "Calendar View Mode",
        "sched_hub.a11y.close": "Close Schedule Hub",
        "sched_hub.a11y.filter_attention_hint": "Toggle Overdue & Conflicts filter",
    ]

    public static let zhHansTable: [String: String] = [
        "sched_hub.sidebar.title": "日程驾驶舱",
        "sched_hub.sidebar.help": "跨收件箱统一日程与承诺日历驾驶舱",

        "sched_hub.sheet.title": "日程与承诺日历",
        "sched_hub.sheet.subtitle": "会议 · 定时发信 · 周期任务 · 稍后唤醒 · 跟进到期",
        "sched_hub.sheet.demo_badge": "演示数据",
        "sched_hub.sheet.refresh": "刷新",
        "sched_hub.sheet.close": "关闭",
        "sched_hub.sheet.export_md": "导出 Markdown",
        "sched_hub.sheet.exported_md": "已复制",

        "sched_hub.nav.prev": "上一周期",
        "sched_hub.nav.today": "今天",
        "sched_hub.nav.next": "下一周期",

        "sched_hub.stats.today": "今日 %lld",
        "sched_hub.stats.overdue": "逾期 %lld",
        "sched_hub.stats.conflict": "冲突 %lld",
        "sched_hub.stats.total": "共 %lld 项",

        "sched_hub.mode.week": "周视图",
        "sched_hub.mode.month": "月视图",
        "sched_hub.mode.agenda": "议程流",

        "sched_hub.kind.all": "全部",
        "sched_hub.kind.meeting": "会议",
        "sched_hub.kind.scheduled_send": "定时发信",
        "sched_hub.kind.recurring_send": "周期发信",
        "sched_hub.kind.snooze_wake": "稍后唤醒",
        "sched_hub.kind.follow_up_due": "跟进到期",

        "sched_hub.filter.attention_only": "仅逾期/冲突",
        "sched_hub.search.placeholder": "搜索主题、发件人、收件人或账号…",
        "sched_hub.search.clear": "清除搜索",
        "sched_hub.filter.reset": "重置筛选",

        "sched_hub.density.free": "空闲",
        "sched_hub.density.light": "轻度",
        "sched_hub.density.busy": "忙碌",
        "sched_hub.density.heavy": "拥堵",

        "sched_hub.agenda.overdue": "已逾期",
        "sched_hub.agenda.today": "今天",
        "sched_hub.agenda.tomorrow": "明天",
        "sched_hub.agenda.this_week": "本周",
        "sched_hub.agenda.later": "更晚",

        "sched_hub.badge.overdue": "已逾期",
        "sched_hub.badge.conflict": "时间冲突",
        "sched_hub.badge.sample": "示例",

        "sched_hub.action.join_meeting": "加入会议",
        "sched_hub.action.open_email": "打开原邮件",
        "sched_hub.action.view_scheduled": "前往定时发件",
        "sched_hub.action.view_recurring": "周期发信任务",

        "sched_hub.day.count": "%lld 项日程",
        "sched_hub.day.empty": "这一天暂无日程或待办承诺。",

        "sched_hub.loading": "正在跨收件箱聚合日程与承诺…",
        "sched_hub.empty.title": "暂无日程与承诺",
        "sched_hub.empty.subtitle": "来自各邮箱的会议邀请、定时发信、周期任务、稍后唤醒与跟进到期都会自动汇集于此。",
        "sched_hub.empty.filtered.title": "没有匹配的日程",
        "sched_hub.empty.filtered.subtitle": "可尝试清空搜索关键词或开启更多日程类型筛选。",

        "sched_hub.toast.exported_md": "已复制 Markdown 日程报告",
        "sched_hub.toast.unverified_link": "已拦截不安全的会议链接",
        "sched_hub.toast.sample_unavailable": "该示例日程暂无对应本地原邮件",
        "sched_hub.toast.scheduled_hint": "定时发件任务：%@",
        "sched_hub.toast.recurring_hint": "周期发信任务：%@",

        "sched_hub.markdown.heading": "# 统一日程与承诺周程报告",
        "sched_hub.markdown.summary": "共 %lld 项日程",
        "sched_hub.markdown.open_in_plume": "在 Plume 中打开",
        "sched_hub.fallback.untitled": "（无主题）",

        "sched_hub.a11y.mode_picker": "日历视图模式",
        "sched_hub.a11y.close": "关闭日程驾驶舱",
        "sched_hub.a11y.filter_attention_hint": "切换仅显示逾期与冲突日程",
    ]

    public static var allKeys: [String] {
        Array(enTable.keys).sorted()
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
