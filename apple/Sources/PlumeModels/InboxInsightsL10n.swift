import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// the Local Inbox Insights Dashboard.
public enum InboxInsightsL10n: Sendable {
    public static let enTable: [String: String] = [
        "insights.toolbar.help": "Inbox Insights Dashboard",
        "insights.sheet.title": "Inbox Insights",
        "insights.context.all_accounts": "All accounts",
        "insights.context.unknown_account": "Unknown account",
        "insights.context.window": "Last %lld days",
        "insights.context.updated": "Updated %@",
        "insights.context.unknown_update": "Update time unknown",
        "insights.sheet.close": "Close",
        "insights.sheet.refresh": "Refresh",
        "insights.window.7d": "7d",
        "insights.window.30d": "30d",
        "insights.window.90d": "90d",
        "insights.kpi.received": "Total Received",
        "insights.kpi.received_unread": "%lld unread",
        "insights.kpi.read_rate": "Read Rate",
        "insights.kpi.read_rate_starred": "%lld starred",
        "insights.kpi.avg_per_day": "Avg / Day",
        "insights.kpi.needs_reply": "Needs Reply",
        "insights.kpi.peak_hour": "Peak %@ local",
        "insights.kpi.peak_none": "No peak yet",
        "insights.section.daily_volume": "Mail by Day",
        "insights.section.daily_hover": "%@ · %lld received · %lld unread",
        "insights.section.daily_hint": "Hover for daily counts",
        "insights.section.categories": "Category Mix",
        "insights.section.hourly": "Mail by Hour",
        "insights.section.hourly_hover": "%02d:00 · %lld messages",
        "insights.section.hourly_hint": "Local time",
        "insights.section.hourly_less": "Quiet",
        "insights.section.hourly_more": "Busy",
        "insights.section.top_senders": "Top Senders",
        "insights.section.top_senders_hint": "Select a sender to filter mail",
        "insights.sender.total": "%lld msgs",
        "insights.sender.unread": "%lld unread",
        "insights.sender.read_rate": "%@ read",
        "insights.category.primary": "Primary",
        "insights.category.updates": "Updates",
        "insights.category.newsletters": "Newsletters",
        "insights.category.promotions": "Promotions",
        "insights.loading": "Loading insights…",
        "insights.error.title": "Could not load insights",
        "insights.error.subtitle": "Try loading the report again.",
        "insights.error.retry": "Retry",
        "insights.empty.title": "No mail in this period",
        "insights.empty.subtitle": "Try a longer date range.",
    ]

    public static let zhHansTable: [String: String] = [
        "insights.toolbar.help": "收件箱洞察",
        "insights.sheet.title": "收件箱洞察",
        "insights.context.all_accounts": "所有账号",
        "insights.context.unknown_account": "未知账号",
        "insights.context.window": "近 %lld 天",
        "insights.context.updated": "更新于 %@",
        "insights.context.unknown_update": "更新时间未知",
        "insights.sheet.close": "关闭",
        "insights.sheet.refresh": "刷新",
        "insights.window.7d": "7天",
        "insights.window.30d": "30天",
        "insights.window.90d": "90天",
        "insights.kpi.received": "总收件量",
        "insights.kpi.received_unread": "%lld 封未读",
        "insights.kpi.read_rate": "已读率",
        "insights.kpi.read_rate_starred": "%lld 封星标",
        "insights.kpi.avg_per_day": "日均来信",
        "insights.kpi.needs_reply": "待回复",
        "insights.kpi.peak_hour": "高峰 %@ 本地",
        "insights.kpi.peak_none": "暂无高峰时段",
        "insights.section.daily_volume": "每日来信",
        "insights.section.daily_hover": "%@ · 收到 %lld 封 · 未读 %lld 封",
        "insights.section.daily_hint": "悬停查看每日详情",
        "insights.section.categories": "邮件分类占比",
        "insights.section.hourly": "各时段来信",
        "insights.section.hourly_hover": "%02d:00 · %lld 封邮件",
        "insights.section.hourly_hint": "本地时间",
        "insights.section.hourly_less": "安静",
        "insights.section.hourly_more": "高频",
        "insights.section.top_senders": "常见发件人",
        "insights.section.top_senders_hint": "选择发件人筛选邮件",
        "insights.sender.total": "%lld 封",
        "insights.sender.unread": "%lld 未读",
        "insights.sender.read_rate": "已读 %@",
        "insights.category.primary": "重要",
        "insights.category.updates": "通知更新",
        "insights.category.newsletters": "订阅通讯",
        "insights.category.promotions": "推广促销",
        "insights.loading": "正在加载洞察…",
        "insights.error.title": "无法加载收件箱洞察",
        "insights.error.subtitle": "请重试。",
        "insights.error.retry": "重试",
        "insights.empty.title": "这段时间内没有邮件",
        "insights.empty.subtitle": "可以查看更长的时间范围。",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, arguments: args)
    }
}
