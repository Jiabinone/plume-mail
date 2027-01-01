import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// Recurring Scheduled Emails & Cadence Studio.
public enum RecurringEmailL10n: Sendable {
    public static let enTable: [String: String] = [
        "rec.sidebar.title": "Recurring Sends",
        "rec.sidebar.help": "Manage automated daily, weekly, biweekly, monthly, and month-end email schedules.",

        "rec.sheet.title": "Recurring Emails Studio",
        "rec.sheet.subtitle": "Automate repeating emails locally through Plume's idempotent Outbox scheduler.",
        "rec.sheet.done": "Done",
        "rec.sheet.new": "New Schedule",
        "rec.sheet.list_header": "Schedules",
        "rec.sheet.empty_list": "No recurring schedules yet. Click “New Schedule” to create one.",
        "rec.sheet.no_accounts": "Add an email account in Settings → Accounts before creating recurring emails.",

        "rec.status.active": "Active",
        "rec.status.paused": "Paused",
        "rec.status.completed": "Completed",

        "rec.cadence.daily": "Daily",
        "rec.cadence.weekdays": "Weekdays",
        "rec.cadence.weekly": "Weekly",
        "rec.cadence.biweekly": "Biweekly",
        "rec.cadence.monthly": "Monthly",
        "rec.cadence.last_day_of_month": "Last Day of Month",

        "rec.weekday.1": "Mon",
        "rec.weekday.2": "Tue",
        "rec.weekday.3": "Wed",
        "rec.weekday.4": "Thu",
        "rec.weekday.5": "Fri",
        "rec.weekday.6": "Sat",
        "rec.weekday.7": "Sun",

        "rec.countdown.none": "Not scheduled",
        "rec.countdown.due_now": "Due now",
        "rec.countdown.minutes": "In %lldm",
        "rec.countdown.hours": "In %lldh %lldm",
        "rec.countdown.days": "In %lldd %lldh",

        "rec.run_status.enqueued": "Enqueued",
        "rec.run_status.manual": "Manual",
        "rec.run_status.skipped": "Skipped",

        "rec.section.compose": "Message & Recipients",
        "rec.section.cadence": "Cadence & Time",
        "rec.section.limits": "Stop Conditions",
        "rec.section.preview": "Next 5 Scheduled Sends",
        "rec.section.history": "Delivery History",

        "rec.field.account": "Account",
        "rec.field.title": "Schedule Name",
        "rec.field.title_placeholder": "e.g. Monday Engineering Standup",
        "rec.field.to": "To",
        "rec.field.to_placeholder": "team@example.com, lead@example.com",
        "rec.field.cc": "Cc",
        "rec.field.cc_placeholder": "Optional comma-separated addresses",
        "rec.field.bcc": "Bcc",
        "rec.field.bcc_placeholder": "Optional comma-separated addresses",
        "rec.field.subject": "Subject",
        "rec.field.subject_placeholder": "Email subject line",
        "rec.field.body": "Body",
        "rec.field.cadence": "Repeat",
        "rec.field.weekday": "Day of Week",
        "rec.field.day_of_month": "Day of Month",
        "rec.field.day_of_month_hint": "Days 29–31 clamp automatically to the month's final day.",
        "rec.field.hour": "Hour",
        "rec.field.minute": "Minute",
        "rec.field.timezone": "Timezone Offset",
        "rec.field.enabled": "Enable automatic scheduling",
        "rec.field.enable_end_date": "Stop after date",
        "rec.field.end_date": "End Date",
        "rec.field.enable_max_runs": "Limit total sends",
        "rec.field.max_runs": "Max Sends",
        "rec.field.run_count": "Sent %lld times",
        "rec.field.run_count_max": "Sent %lld / %lld times",

        "rec.preview.loading": "Calculating upcoming runs…",
        "rec.preview.empty": "No upcoming sends (paused, ended, or max sends reached).",
        "rec.history.loading": "Loading delivery history…",
        "rec.history.empty": "No delivery attempts recorded yet.",
        "rec.history.scheduled_for": "Scheduled for %@",
        "rec.history.outbox_id": "Outbox: %@",

        "rec.action.save": "Save Schedule",
        "rec.action.saving": "Saving…",
        "rec.action.pause": "Pause",
        "rec.action.resume": "Resume",
        "rec.action.run_now": "Send Now",
        "rec.action.running": "Sending…",
        "rec.action.delete": "Delete",

        "rec.toast.saved": "Recurring schedule saved",
        "rec.toast.paused": "Schedule paused",
        "rec.toast.resumed": "Schedule resumed",
        "rec.toast.run_now": "Enqueued one manual send into Outbox",
        "rec.toast.deleted": "Recurring schedule deleted",

        "rec.validation.account": "Please select a sending account.",
        "rec.validation.title_empty": "Please enter a schedule name.",
        "rec.validation.title_long": "Schedule name must be 120 characters or fewer.",
        "rec.validation.to_empty": "Please provide at least one valid recipient email.",
        "rec.validation.to_invalid": "Invalid recipient email address: %@",
        "rec.validation.subject_empty": "Please enter an email subject.",
        "rec.validation.subject_long": "Subject must be 240 characters or fewer.",
        "rec.validation.time_range": "Hour must be 0–23 and minute must be 0–59.",
        "rec.validation.tz_range": "Timezone offset must be between UTC-12:00 and UTC+14:00.",
        "rec.validation.max_runs": "Maximum sends must be at least 1.",

        "rec.error.load_failed": "Failed to load schedules: %@",
        "rec.error.save_failed": "Failed to save schedule: %@",
        "rec.error.action_failed": "Action failed: %@",
        "rec.demo_notice": "Demo mode pauses automatic background triggers. Use “Send Now” to test Outbox delivery.",
    ]

    public static let zhHansTable: [String: String] = [
        "rec.sidebar.title": "周期定时发信",
        "rec.sidebar.help": "管理每日、工作日、每周、双周、每月及月末自动定时发送的邮件排程。",

        "rec.sheet.title": "周期性发信工坊",
        "rec.sheet.subtitle": "基于本地常驻守护进程与两阶段幂等 Outbox 引擎，零云端依赖自动定时发信。",
        "rec.sheet.done": "完成",
        "rec.sheet.new": "新建排程",
        "rec.sheet.list_header": "排程列表",
        "rec.sheet.empty_list": "暂无周期性发信排程，点击「新建排程」开始创建。",
        "rec.sheet.no_accounts": "请先在「设置 → 账号」中添加邮箱账号，再创建周期性定时发信。",

        "rec.status.active": "运行中",
        "rec.status.paused": "已暂停",
        "rec.status.completed": "已完成",

        "rec.cadence.daily": "每天",
        "rec.cadence.weekdays": "工作日",
        "rec.cadence.weekly": "每周",
        "rec.cadence.biweekly": "双周",
        "rec.cadence.monthly": "每月",
        "rec.cadence.last_day_of_month": "每月末",

        "rec.weekday.1": "周一",
        "rec.weekday.2": "周二",
        "rec.weekday.3": "周三",
        "rec.weekday.4": "周四",
        "rec.weekday.5": "周五",
        "rec.weekday.6": "周六",
        "rec.weekday.7": "周日",

        "rec.countdown.none": "未排程",
        "rec.countdown.due_now": "即将触发",
        "rec.countdown.minutes": "%lld 分钟后",
        "rec.countdown.hours": "%lld 小时 %lld 分钟后",
        "rec.countdown.days": "%lld 天 %lld 小时后",

        "rec.run_status.enqueued": "已入队",
        "rec.run_status.manual": "手动发送",
        "rec.run_status.skipped": "已跳过",

        "rec.section.compose": "邮件内容与收件人",
        "rec.section.cadence": "发送周期与时间",
        "rec.section.limits": "停止条件",
        "rec.section.preview": "未来 5 次发送预览",
        "rec.section.history": "历史投递日志",

        "rec.field.account": "发信账号",
        "rec.field.title": "排程名称",
        "rec.field.title_placeholder": "例如：每周工程站会同步",
        "rec.field.to": "收件人",
        "rec.field.to_placeholder": "team@example.com, lead@example.com",
        "rec.field.cc": "抄送",
        "rec.field.cc_placeholder": "可选，多个邮箱用逗号分隔",
        "rec.field.bcc": "密送",
        "rec.field.bcc_placeholder": "可选，多个邮箱用逗号分隔",
        "rec.field.subject": "主题",
        "rec.field.subject_placeholder": "请输入邮件主题",
        "rec.field.body": "正文",
        "rec.field.cadence": "重复周期",
        "rec.field.weekday": "星期几",
        "rec.field.day_of_month": "每月几号",
        "rec.field.day_of_month_hint": "29–31 日在短月与非闰年二月会自动钳位至当月最后一天。",
        "rec.field.hour": "时",
        "rec.field.minute": "分",
        "rec.field.timezone": "时区偏移",
        "rec.field.enabled": "启用自动周期调度",
        "rec.field.enable_end_date": "到达指定日期后停止",
        "rec.field.end_date": "结束日期",
        "rec.field.enable_max_runs": "限制最大发送次数",
        "rec.field.max_runs": "最大次数",
        "rec.field.run_count": "已发送 %lld 次",
        "rec.field.run_count_max": "已发送 %lld / %lld 次",

        "rec.preview.loading": "正在计算未来发送时间…",
        "rec.preview.empty": "暂无后续发送计划（可能已暂停、过期或达到最大次数）。",
        "rec.history.loading": "正在加载投递日志…",
        "rec.history.empty": "暂无投递执行记录。",
        "rec.history.scheduled_for": "计划于 %@",
        "rec.history.outbox_id": "Outbox：%@",

        "rec.action.save": "保存排程",
        "rec.action.saving": "正在保存…",
        "rec.action.pause": "暂停",
        "rec.action.resume": "恢复启用",
        "rec.action.run_now": "立即发送一次",
        "rec.action.running": "发送中…",
        "rec.action.delete": "删除",

        "rec.toast.saved": "周期排程已保存",
        "rec.toast.paused": "排程已暂停",
        "rec.toast.resumed": "排程已恢复启用",
        "rec.toast.run_now": "已手动入队 1 封邮件至 Outbox",
        "rec.toast.deleted": "周期排程已删除",

        "rec.validation.account": "请选择发信账号。",
        "rec.validation.title_empty": "请填写排程名称。",
        "rec.validation.title_long": "排程名称不能超过 120 个字符。",
        "rec.validation.to_empty": "请至少填写一个有效的收件人邮箱。",
        "rec.validation.to_invalid": "收件人邮箱格式无效：%@",
        "rec.validation.subject_empty": "请填写邮件主题。",
        "rec.validation.subject_long": "邮件主题不能超过 240 个字符。",
        "rec.validation.time_range": "小时需在 0–23，分钟需在 0–59。",
        "rec.validation.tz_range": "时区偏移需在 UTC-12:00 与 UTC+14:00 之间。",
        "rec.validation.max_runs": "最大发送次数至少为 1 次。",

        "rec.error.load_failed": "加载周期排程失败：%@",
        "rec.error.save_failed": "保存周期排程失败：%@",
        "rec.error.action_failed": "操作失败：%@",
        "rec.demo_notice": "演示模式下已暂停后台自动触发，可点击「立即发送一次」体验 Outbox 入队与日志。",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let table = isZh ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
