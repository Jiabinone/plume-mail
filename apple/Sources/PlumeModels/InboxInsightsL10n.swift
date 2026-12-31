import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// the Local Inbox Insights Dashboard.
public enum InboxInsightsL10n: Sendable {
    public static let enTable: [String: String] = [
        "insights.toolbar.help": "Inbox Insights Dashboard",
        "insights.sheet.title": "Inbox Insights",
        "insights.sheet.subtitle": "100% local SQLite analytics · Zero cloud telemetry",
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
        "insights.kpi.avg_window": "Last %lld days",
        "insights.kpi.needs_reply": "Needs Reply",
        "insights.kpi.peak_hour": "Peak %@ local",
        "insights.kpi.peak_none": "No peak yet",
        "insights.section.daily_volume": "Daily Volume",
        "insights.section.daily_hover": "%@ · %lld received · %lld unread",
        "insights.section.daily_hint": "Hover a bar to inspect daily counts",
        "insights.section.categories": "Category Mix",
        "insights.section.hourly": "24-Hour Arrival Activity",
        "insights.section.hourly_hover": "%02d:00 · %lld messages",
        "insights.section.hourly_hint": "Local time · Peak interruption hours",
        "insights.section.hourly_less": "Quiet",
        "insights.section.hourly_more": "Busy",
        "insights.section.top_senders": "Top Senders",
        "insights.section.top_senders_hint": "Click a sender to filter messages",
        "insights.sender.total": "%lld msgs",
        "insights.sender.unread": "%lld unread",
        "insights.sender.read_rate": "%@ read",
        "insights.category.primary": "Primary",
        "insights.category.updates": "Updates",
        "insights.category.newsletters": "Newsletters",
        "insights.category.promotions": "Promotions",
        "insights.loading": "Computing local inbox metrics…",
        "insights.error.title": "Could not load insights",
        "insights.error.retry": "Retry",
        "insights.empty.title": "No messages in this window",
        "insights.empty.subtitle": "Try switching to a wider 30d or 90d window once emails arrive.",
    ]

    public static let zhHansTable: [String: String] = [
        "insights.toolbar.help": "收件箱效能洞察",
        "insights.sheet.title": "收件箱效能洞察",
        "insights.sheet.subtitle": "100% 本地 SQLite 实时统计 · 零云端上报",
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
        "insights.kpi.avg_window": "近 %lld 天",
        "insights.kpi.needs_reply": "待回复",
        "insights.kpi.peak_hour": "高峰 %@ 本地",
        "insights.kpi.peak_none": "暂无高峰时段",
        "insights.section.daily_volume": "每日收件趋势",
        "insights.section.daily_hover": "%@ · 收到 %lld 封 · 未读 %lld 封",
        "insights.section.daily_hint": "悬停柱状图查看单日明细",
        "insights.section.categories": "邮件分类占比",
        "insights.section.hourly": "24 小时来信热力带",
        "insights.section.hourly_hover": "%02d:00 · %lld 封邮件",
        "insights.section.hourly_hint": "本地时间 · 识别高频打扰时段",
        "insights.section.hourly_less": "安静",
        "insights.section.hourly_more": "高频",
        "insights.section.top_senders": "高频发件人排行",
        "insights.section.top_senders_hint": "点击任意发件人一键筛选处理",
        "insights.sender.total": "%lld 封",
        "insights.sender.unread": "%lld 未读",
        "insights.sender.read_rate": "已读 %@",
        "insights.category.primary": "重要",
        "insights.category.updates": "通知更新",
        "insights.category.newsletters": "订阅通讯",
        "insights.category.promotions": "推广促销",
        "insights.loading": "正在计算本地收件箱洞察…",
        "insights.error.title": "无法加载收件箱洞察",
        "insights.error.retry": "重试",
        "insights.empty.title": "该时间窗口内暂无邮件",
        "insights.empty.subtitle": "可尝试切换至 30 天或 90 天窗口查看更多统计。",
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
