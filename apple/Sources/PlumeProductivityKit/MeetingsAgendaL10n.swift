import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// the Cross-Inbox Meetings & Invites Agenda Hub (`MeetingsAgendaHub`).
public enum MeetingsAgendaL10n: Sendable {
    public static let enTable: [String: String] = [
        "meetings.sidebar.title": "Meetings",
        "meetings.sidebar.help": "Cross-Inbox Meetings & Invites Agenda Hub",

        "meetings.sheet.title": "Meetings & Invites",
        "meetings.sheet.subtitle": "RSVPs · Schedule conflicts · Verified one-click join",
        "meetings.sheet.refresh": "Refresh",
        "meetings.sheet.close": "Close",
        "meetings.sheet.demo_badge": "Demo Showcase",

        "meetings.bucket.all": "All",
        "meetings.bucket.needs_rsvp": "Awaiting RSVP",
        "meetings.bucket.today": "Today",
        "meetings.bucket.upcoming": "Upcoming",
        "meetings.bucket.past": "Past",

        "meetings.kpi.needs_rsvp": "Awaiting RSVP",
        "meetings.kpi.needs_rsvp_sub": "%lld active",
        "meetings.kpi.today": "Today",
        "meetings.kpi.today_sub": "Remaining today",
        "meetings.kpi.conflicts": "Conflicts",
        "meetings.kpi.conflicts_sub": "Overlapping slots",
        "meetings.kpi.conflicts_clear_sub": "No overlaps",
        "meetings.kpi.upcoming": "Upcoming",
        "meetings.kpi.upcoming_sub": "%lld hidden",

        "meetings.search.placeholder": "Search title, organizer, platform, meeting ID, account…",
        "meetings.search.clear": "Clear search",
        "meetings.toggle.show_hidden": "Show Hidden (%lld)",
        "meetings.toggle.show_hidden_none": "Show Hidden",
        "meetings.filter.conflicts_only": "Conflicts Only",

        "meetings.rsvp.pending": "Pending RSVP",
        "meetings.rsvp.accepted": "Accepted",
        "meetings.rsvp.tentative": "Tentative",
        "meetings.rsvp.declined": "Declined",
        "meetings.rsvp.cancelled": "Cancelled",

        "meetings.platform.zoom": "Zoom",
        "meetings.platform.google_meet": "Google Meet",
        "meetings.platform.teams": "Microsoft Teams",
        "meetings.platform.webex": "Webex",
        "meetings.platform.tencent": "Tencent Meeting",
        "meetings.platform.feishu": "Feishu / Lark",
        "meetings.platform.dingtalk": "DingTalk",
        "meetings.platform.other": "Meeting",

        "meetings.badge.ics": "ICS",
        "meetings.badge.hidden": "Hidden",
        "meetings.badge.sample": "Sample",
        "meetings.badge.conflict": "Conflict: %@",
        "meetings.badge.conflict_count": "%lld conflicts",
        "meetings.badge.conflict_multi": "Conflicts (%lld): %@",

        "meetings.meta.organizer": "Organizer: %@",
        "meetings.meta.meeting_id": "ID: %@",
        "meetings.meta.passcode": "Passcode: %@",
        "meetings.meta.time_tbd": "Time TBD",
        "meetings.meta.all_day": "All day",

        "meetings.action.join": "Join",
        "meetings.action.copy_credentials": "Copy ID",
        "meetings.action.copy_id_passcode": "Copy ID & Passcode",
        "meetings.action.copied": "Copied",
        "meetings.action.rsvp": "RSVP",
        "meetings.action.rsvp.accept": "Accept",
        "meetings.action.rsvp.tentative": "Tentative",
        "meetings.action.rsvp.decline": "Decline",
        "meetings.action.export_ics": "Export .ics",
        "meetings.action.open_email": "Open Email",
        "meetings.action.hide": "Hide",
        "meetings.action.restore": "Restore",

        "meetings.toast.copied": "Copied %@",
        "meetings.toast.rsvp_updated": "RSVP marked as %@",
        "meetings.toast.exported": "Exported %@",
        "meetings.toast.export_failed": "Unable to export .ics file",
        "meetings.toast.hidden": "Hidden from Meetings Hub",
        "meetings.toast.restored": "Restored to Meetings Hub",
        "meetings.toast.sample_unavailable": "Sample showcase item has no local source email",
        "meetings.toast.unverified_link": "Blocked unverified or non-HTTPS meeting link",

        "meetings.loading": "Scanning inboxes for meetings & invites…",
        "meetings.empty.title": "No Meetings or Calendar Invites",
        "meetings.empty.subtitle": "RFC 5545 .ics invites and meeting links from your inboxes will appear here automatically.",
        "meetings.empty.filtered.title": "No Matching Meetings",
        "meetings.empty.filtered.subtitle": "Try clearing your search query, switching tabs, or showing hidden items.",
        "meetings.empty.filtered.reset": "Reset Filters",

        "meetings.a11y.bucket_picker": "Meeting Bucket Filter",
        "meetings.a11y.close": "Close Meetings & Invites Hub",
    ]

    public static let zhHansTable: [String: String] = [
        "meetings.sidebar.title": "会议日程",
        "meetings.sidebar.help": "跨收件箱会议与日程邀请聚合中心",

        "meetings.sheet.title": "会议与日程",
        "meetings.sheet.subtitle": "跨收件箱邀请 · 冲突检测 · 一键安全入会",
        "meetings.sheet.refresh": "刷新",
        "meetings.sheet.close": "关闭",
        "meetings.sheet.demo_badge": "演示数据",

        "meetings.bucket.all": "全部",
        "meetings.bucket.needs_rsvp": "待回复",
        "meetings.bucket.today": "今天",
        "meetings.bucket.upcoming": "即将到来",
        "meetings.bucket.past": "已结束",

        "meetings.kpi.needs_rsvp": "待回复邀请",
        "meetings.kpi.needs_rsvp_sub": "共 %lld 场活跃",
        "meetings.kpi.today": "今日会议",
        "meetings.kpi.today_sub": "今日待参会",
        "meetings.kpi.conflicts": "日程冲突",
        "meetings.kpi.conflicts_sub": "存在时间重叠",
        "meetings.kpi.conflicts_clear_sub": "日程无冲突",
        "meetings.kpi.upcoming": "即将到来",
        "meetings.kpi.upcoming_sub": "已隐藏 %lld 场",

        "meetings.search.placeholder": "搜索主题、组织者、平台、会议号或账号…",
        "meetings.search.clear": "清除搜索",
        "meetings.toggle.show_hidden": "显示已隐藏 (%lld)",
        "meetings.toggle.show_hidden_none": "显示已隐藏",
        "meetings.filter.conflicts_only": "仅看冲突",

        "meetings.rsvp.pending": "待回复",
        "meetings.rsvp.accepted": "已接受",
        "meetings.rsvp.tentative": "暂定",
        "meetings.rsvp.declined": "已谢绝",
        "meetings.rsvp.cancelled": "已取消",

        "meetings.platform.zoom": "Zoom",
        "meetings.platform.google_meet": "Google Meet",
        "meetings.platform.teams": "Microsoft Teams",
        "meetings.platform.webex": "Webex",
        "meetings.platform.tencent": "腾讯会议",
        "meetings.platform.feishu": "飞书会议",
        "meetings.platform.dingtalk": "钉钉会议",
        "meetings.platform.other": "线上会议",

        "meetings.badge.ics": "ICS",
        "meetings.badge.hidden": "已隐藏",
        "meetings.badge.sample": "示例",
        "meetings.badge.conflict": "冲突：%@",
        "meetings.badge.conflict_count": "%lld 个时间冲突",
        "meetings.badge.conflict_multi": "与 %lld 项冲突：%@",

        "meetings.meta.organizer": "组织者：%@",
        "meetings.meta.meeting_id": "会议号：%@",
        "meetings.meta.passcode": "密码：%@",
        "meetings.meta.time_tbd": "时间待定",
        "meetings.meta.all_day": "全天",

        "meetings.action.join": "一键入会",
        "meetings.action.copy_credentials": "复制会议号",
        "meetings.action.copy_id_passcode": "复制会议号与密码",
        "meetings.action.copied": "已复制",
        "meetings.action.rsvp": "回复邀请",
        "meetings.action.rsvp.accept": "接受",
        "meetings.action.rsvp.tentative": "暂定",
        "meetings.action.rsvp.decline": "谢绝",
        "meetings.action.export_ics": "导出 .ics",
        "meetings.action.open_email": "查看原邮件",
        "meetings.action.hide": "隐藏",
        "meetings.action.restore": "恢复",

        "meetings.toast.copied": "已复制 %@",
        "meetings.toast.rsvp_updated": "已标记邀请状态为：%@",
        "meetings.toast.exported": "已导出 %@",
        "meetings.toast.export_failed": "无法导出 .ics 文件",
        "meetings.toast.hidden": "已从会议日程中心隐藏",
        "meetings.toast.restored": "已恢复显示",
        "meetings.toast.sample_unavailable": "该示例会议暂无对应本地原邮件",
        "meetings.toast.unverified_link": "已拦截未验证或非 HTTPS 的会议链接",

        "meetings.loading": "正在跨收件箱扫描会议与日程邀请…",
        "meetings.empty.title": "暂无会议或日程邀请",
        "meetings.empty.subtitle": "来自各邮箱的 .ics 日历邀请与线上会议信息会自动聚合在此处。",
        "meetings.empty.filtered.title": "没有匹配的会议日程",
        "meetings.empty.filtered.subtitle": "可尝试清空搜索词、切换筛选标签，或开启「显示已隐藏」。",
        "meetings.empty.filtered.reset": "重置筛选",

        "meetings.a11y.bucket_picker": "会议时间分组筛选",
        "meetings.a11y.close": "关闭会议与日程中心",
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
