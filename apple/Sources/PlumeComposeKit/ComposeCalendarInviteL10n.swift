import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// Compose RFC 5545 Calendar Invite Builder Studio.
public enum ComposeCalendarInviteL10n: Sendable {
    public static let enTable: [String: String] = [
        "cal_invite.toolbar.help": "Create and attach a calendar invite (.ics)",

        "cal_invite.sheet.title": "Calendar Invite Studio",
        "cal_invite.sheet.subtitle": "Build an RFC 5545 .ics invitation and attach it directly to your email",
        "cal_invite.sheet.demo_badge": "Demo Draft",
        "cal_invite.action.load_demo": "Sample",
        "cal_invite.action.reset": "Reset",

        "cal_invite.form.title": "Event Title",
        "cal_invite.form.title_placeholder": "e.g. Q2 Product Roadmap Sync",
        "cal_invite.form.all_day": "All-day event",
        "cal_invite.form.starts": "Starts",
        "cal_invite.form.duration": "Duration",
        "cal_invite.form.duration_min_fmt": "%lldm",
        "cal_invite.form.timezone": "Timezone",
        "cal_invite.form.tz_local_fmt": "Local (%@)",
        "cal_invite.form.tz_utc": "UTC",
        "cal_invite.form.recurrence": "Repeat",
        "cal_invite.recurrence.none": "Does not repeat",
        "cal_invite.recurrence.daily": "Daily",
        "cal_invite.recurrence.weekly": "Weekly",
        "cal_invite.recurrence.biweekly": "Every 2 weeks",
        "cal_invite.recurrence.monthly": "Monthly",
        "cal_invite.form.reminder": "Reminder",
        "cal_invite.reminder.none": "None",
        "cal_invite.reminder.min10": "10 min before",
        "cal_invite.reminder.min15": "15 min before",
        "cal_invite.reminder.min30": "30 min before",
        "cal_invite.reminder.hour1": "1 hour before",
        "cal_invite.form.location": "Location",
        "cal_invite.form.location_placeholder": "Room, address, or video call",
        "cal_invite.form.meeting_url": "Meeting URL",
        "cal_invite.form.meeting_url_placeholder": "https://meet.example.com/...",
        "cal_invite.form.url_warning": "Only https:// or http:// links are included in .ics; unsafe schemes are omitted.",
        "cal_invite.form.organizer": "Organizer",
        "cal_invite.form.attendees": "Attendees",
        "cal_invite.form.attendees_empty": "No attendees yet — add an email below or fill To/Cc in Compose.",
        "cal_invite.form.add_attendee_placeholder": "Add attendee email (e.g. alex@acme.com)",
        "cal_invite.form.add_attendee_btn": "Add",
        "cal_invite.form.attendee_invalid": "Enter a valid email address.",
        "cal_invite.form.notes": "Agenda / Notes",
        "cal_invite.form.notes_placeholder": "Optional agenda, dial-in details, or prep notes...",

        "cal_invite.preview.title": "Live Preview",
        "cal_invite.preview.mode_summary": "Summary",
        "cal_invite.preview.mode_ics": "Raw .ics",
        "cal_invite.preview.copy_ics": "Copy .ics",
        "cal_invite.preview.copied": "Copied",
        "cal_invite.preview.filename_fmt": "Attachment: %@",
        "cal_invite.preview.empty_title_hint": "Enter an event title to generate a valid .ics invite.",
        "cal_invite.preview.append_summary": "Also append meeting summary to email body",

        "cal_invite.action.save_ics": "Save .ics…",
        "cal_invite.action.open_calendar": "Add to Apple Calendar",
        "cal_invite.action.insert_summary": "Insert Summary Only",
        "cal_invite.action.attach_ics": "Attach .ics Invite",
        "cal_invite.action.cancel": "Cancel",
        "cal_invite.feedback.opened_calendar": "Opened in Apple Calendar",
        "cal_invite.feedback.saved_ics": "Saved .ics file",
        "cal_invite.error.empty_title": "Event title cannot be empty.",

        "cal_invite.summary.heading": "Calendar Invitation",
        "cal_invite.summary.when": "When",
        "cal_invite.summary.all_day_fmt": "%@ (All day)",
        "cal_invite.summary.repeat": "Repeat",
        "cal_invite.summary.location": "Location",
        "cal_invite.summary.link": "Meeting Link",
        "cal_invite.summary.attendees": "Attendees",
        "cal_invite.summary.notes": "Agenda",
        "cal_invite.summary.ics_hint": "A .ics calendar invite is attached.",
    ]

    public static let zhHansTable: [String: String] = [
        "cal_invite.toolbar.help": "创建并添加日历邀请 (.ics)",

        "cal_invite.sheet.title": "日历邀请工坊",
        "cal_invite.sheet.subtitle": "生成符合 RFC 5545 标准的 .ics 日历邀请并直接随邮件发送",
        "cal_invite.sheet.demo_badge": "演示草稿",
        "cal_invite.action.load_demo": "填入示例",
        "cal_invite.action.reset": "重置",

        "cal_invite.form.title": "会议主题",
        "cal_invite.form.title_placeholder": "例如：Q2 产品路线图对齐会",
        "cal_invite.form.all_day": "全天日程",
        "cal_invite.form.starts": "开始时间",
        "cal_invite.form.duration": "时长",
        "cal_invite.form.duration_min_fmt": "%lld分",
        "cal_invite.form.timezone": "时区",
        "cal_invite.form.tz_local_fmt": "本地 (%@)",
        "cal_invite.form.tz_utc": "UTC 协调世界时",
        "cal_invite.form.recurrence": "重复",
        "cal_invite.recurrence.none": "不重复",
        "cal_invite.recurrence.daily": "每天",
        "cal_invite.recurrence.weekly": "每周",
        "cal_invite.recurrence.biweekly": "每两周",
        "cal_invite.recurrence.monthly": "每月",
        "cal_invite.form.reminder": "提醒",
        "cal_invite.reminder.none": "无提醒",
        "cal_invite.reminder.min10": "提前 10 分钟",
        "cal_invite.reminder.min15": "提前 15 分钟",
        "cal_invite.reminder.min30": "提前 30 分钟",
        "cal_invite.reminder.hour1": "提前 1 小时",
        "cal_invite.form.location": "地点",
        "cal_invite.form.location_placeholder": "会议室、地址或线上会议",
        "cal_invite.form.meeting_url": "会议链接",
        "cal_invite.form.meeting_url_placeholder": "https://meet.example.com/...",
        "cal_invite.form.url_warning": "仅支持 https:// 或 http:// 链接写入 .ics；不安全协议将被自动忽略。",
        "cal_invite.form.organizer": "组织者",
        "cal_invite.form.attendees": "参会人",
        "cal_invite.form.attendees_empty": "暂无有效参会人 — 可在下方添加或在收件人栏填写。",
        "cal_invite.form.add_attendee_placeholder": "添加参会人邮箱（如 alex@acme.com）",
        "cal_invite.form.add_attendee_btn": "添加",
        "cal_invite.form.attendee_invalid": "请输入有效的邮箱地址。",
        "cal_invite.form.notes": "议程 / 备注",
        "cal_invite.form.notes_placeholder": "可选填写会议议程、拨号信息或会前准备...",

        "cal_invite.preview.title": "实时预览",
        "cal_invite.preview.mode_summary": "邮件摘要",
        "cal_invite.preview.mode_ics": "原始 .ics",
        "cal_invite.preview.copy_ics": "复制 .ics",
        "cal_invite.preview.copied": "已复制",
        "cal_invite.preview.filename_fmt": "附件名：%@",
        "cal_invite.preview.empty_title_hint": "请输入会议主题以生成有效的 .ics 邀请。",
        "cal_invite.preview.append_summary": "同时将会议摘要插入邮件正文",

        "cal_invite.action.save_ics": "保存 .ics…",
        "cal_invite.action.open_calendar": "添加到 Apple 日历",
        "cal_invite.action.insert_summary": "仅插入摘要",
        "cal_invite.action.attach_ics": "添加 .ics 邀请附件",
        "cal_invite.action.cancel": "取消",
        "cal_invite.feedback.opened_calendar": "已在 Apple 日历中打开",
        "cal_invite.feedback.saved_ics": "已保存 .ics 文件",
        "cal_invite.error.empty_title": "会议主题不能为空。",

        "cal_invite.summary.heading": "日程邀请",
        "cal_invite.summary.when": "时间",
        "cal_invite.summary.all_day_fmt": "%@（全天）",
        "cal_invite.summary.repeat": "重复",
        "cal_invite.summary.location": "地点",
        "cal_invite.summary.link": "会议链接",
        "cal_invite.summary.attendees": "参会人",
        "cal_invite.summary.notes": "议程",
        "cal_invite.summary.ics_hint": "随信附带 .ics 日历邀请文件。",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        let localeId = AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en"
        return String(format: template, locale: Locale(identifier: localeId), arguments: args)
    }
}
