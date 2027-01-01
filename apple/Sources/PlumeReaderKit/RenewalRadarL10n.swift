import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// the SaaS Renewal & Trial Radar.
public enum RenewalRadarL10n: Sendable {
    public static let enTable: [String: String] = [
        "radar.entry_button": "Renewals",
        "radar.entry_help": "Open SaaS Renewal & Trial Countdown Radar",

        "radar.sheet.title": "SaaS Renewal & Trial Radar",
        "radar.sheet.subtitle": "Track auto-renewals, expiring free trials, duplicate seats, and multi-currency burn rate.",
        "radar.sheet.done": "Done",
        "radar.sheet.demo_badge": "Demo Mode (Isolated)",

        "radar.kpi.urgent_trials": "Urgent & Trials",
        "radar.kpi.upcoming_14d": "Next 14 Days",
        "radar.kpi.duplicates": "Duplicate Risk",
        "radar.kpi.burn_rate": "Estimated Burn Rate",
        "radar.kpi.no_burn_rate": "No priced active subscriptions",
        "radar.kpi.per_month": "/mo",
        "radar.kpi.per_year": "/yr",
        "radar.kpi.active_subs": "%lld active",

        "radar.filter.all": "All",
        "radar.filter.urgent_and_trials": "Urgent & Trials",
        "radar.filter.upcoming": "Upcoming (4–14d)",
        "radar.filter.active": "Active",
        "radar.filter.duplicates": "Duplicates",
        "radar.filter.handled": "Handled",

        "radar.cadence.all": "All Cadences",
        "radar.cadence.monthly": "Monthly",
        "radar.cadence.quarterly": "Quarterly",
        "radar.cadence.annual": "Annual",
        "radar.cadence.trial_ending": "Trial Ending",
        "radar.cadence.domain_renewal": "Domain",

        "radar.urgency.urgent": "Urgent",
        "radar.urgency.upcoming": "Upcoming",
        "radar.urgency.active": "Active",
        "radar.urgency.reviewed": "Reviewed",
        "radar.urgency.cancelled": "Cancelled",

        "radar.search.placeholder": "Search vendor, plan, currency, or subject…",

        "radar.countdown.overdue": "%lldd overdue",
        "radar.countdown.today": "Renews today",
        "radar.countdown.tomorrow": "Tomorrow",
        "radar.countdown.in_days": "In %lldd",

        "radar.badge.duplicate": "Duplicate Risk",
        "radar.badge.demo": "Demo",
        "radar.amount.unknown": "Amount unknown",

        "radar.action.open_email": "Open Email",
        "radar.action.copy_cancel_draft": "Cancel Draft",
        "radar.action.mark_reviewed": "Mark Reviewed",
        "radar.action.unmark_reviewed": "Reopen",
        "radar.action.mark_cancelled": "Mark Cancelled",
        "radar.action.restore_active": "Restore",
        "radar.action.dismiss": "Hide",
        "radar.action.reset_overrides": "Reset Status",
        "radar.action.reset_overrides.help": "Clear manual reviewed, cancelled, and hidden statuses",
        "radar.action.copy_markdown": "Copy Markdown",
        "radar.action.export_csv": "Export CSV…",
        "radar.action.reveal_finder": "Reveal in Finder",

        "radar.feedback.copied_draft": "Copied cancellation email draft for %@ to clipboard.",
        "radar.feedback.demo_email_hint": "Demo sample — copied cancellation draft for %@ instead.",
        "radar.feedback.copied_markdown": "Copied renewal radar report (%lld items) to clipboard.",
        "radar.feedback.exported_csv": "Exported CSV (%1$lld items) to %2$@.",
        "radar.feedback.export_failed": "Export failed: %@",
        "radar.feedback.empty_export": "No visible subscriptions to export.",
        "radar.feedback.reset_done": "Cleared all manual status overrides.",

        "radar.export.csv_panel_title": "Export SaaS Renewal Radar CSV",
        "radar.export.csv_default_name": "saas-renewal-radar.csv",

        "radar.markdown.title": "# SaaS Renewal & Trial Radar Report",
        "radar.markdown.no_items": "No renewal items matched.",
        "radar.markdown.burn_rate_header": "## Burn Rate by Currency",
        "radar.markdown.col.vendor": "Vendor",
        "radar.markdown.col.plan": "Plan",
        "radar.markdown.col.cadence": "Cadence",
        "radar.markdown.col.renewal_date": "Renewal Date",
        "radar.markdown.col.countdown": "Countdown",
        "radar.markdown.col.amount": "Amount",
        "radar.markdown.col.status": "Status",

        "radar.empty.all.title": "No recurring SaaS renewals or trials detected",
        "radar.empty.all.subtitle": "Subscription invoices, auto-renewal alerts, domain expirations, and trial reminders in your mailbox appear here automatically.",
        "radar.empty.filtered.title": "No renewals match current filters",
        "radar.empty.filtered.subtitle": "Try switching the status pill, cadence filter, or search query.",
    ]

    public static let zhHansTable: [String: String] = [
        "radar.entry_button": "续费雷达",
        "radar.entry_help": "打开 SaaS 订阅续费与免费试用倒计时雷达",

        "radar.sheet.title": "SaaS 续费与试用倒计时雷达",
        "radar.sheet.subtitle": "追踪自动续费、免费试用到期、疑似重复订阅与多币种 Burn Rate。",
        "radar.sheet.done": "完成",
        "radar.sheet.demo_badge": "演示模式（隔离存储）",

        "radar.kpi.urgent_trials": "紧急 / 试用预警",
        "radar.kpi.upcoming_14d": "14 天内续费",
        "radar.kpi.duplicates": "疑似重复订阅",
        "radar.kpi.burn_rate": "预估经常性支出",
        "radar.kpi.no_burn_rate": "暂无已标价活跃订阅",
        "radar.kpi.per_month": "/月",
        "radar.kpi.per_year": "/年",
        "radar.kpi.active_subs": "%lld 项活跃",

        "radar.filter.all": "全部",
        "radar.filter.urgent_and_trials": "紧急与试用",
        "radar.filter.upcoming": "即将续费 (4–14天)",
        "radar.filter.active": "周期活跃",
        "radar.filter.duplicates": "重复风险",
        "radar.filter.handled": "已处理",

        "radar.cadence.all": "全部周期",
        "radar.cadence.monthly": "月付",
        "radar.cadence.quarterly": "季付",
        "radar.cadence.annual": "年付",
        "radar.cadence.trial_ending": "试用到期",
        "radar.cadence.domain_renewal": "域名续期",

        "radar.urgency.urgent": "紧急",
        "radar.urgency.upcoming": "即将到期",
        "radar.urgency.active": "正常周期",
        "radar.urgency.reviewed": "已处理",
        "radar.urgency.cancelled": "已取消",

        "radar.search.placeholder": "搜索服务商、方案、币种或邮件主题…",

        "radar.countdown.overdue": "已超期 %lld 天",
        "radar.countdown.today": "今日到期",
        "radar.countdown.tomorrow": "明天",
        "radar.countdown.in_days": "%lld 天后",

        "radar.badge.duplicate": "疑似重复扣费",
        "radar.badge.demo": "演示",
        "radar.amount.unknown": "金额待识别",

        "radar.action.open_email": "查看原邮件",
        "radar.action.copy_cancel_draft": "取消草稿",
        "radar.action.mark_reviewed": "标记已处理",
        "radar.action.unmark_reviewed": "重新打开",
        "radar.action.mark_cancelled": "标记已取消",
        "radar.action.restore_active": "恢复活跃",
        "radar.action.dismiss": "隐藏",
        "radar.action.reset_overrides": "重置状态",
        "radar.action.reset_overrides.help": "清除手动标记的已处理、已取消与隐藏状态",
        "radar.action.copy_markdown": "复制 Markdown",
        "radar.action.export_csv": "导出 CSV…",
        "radar.action.reveal_finder": "在访达中显示",

        "radar.feedback.copied_draft": "已复制 %@ 的取消续费邮件草稿到剪贴板。",
        "radar.feedback.demo_email_hint": "演示样例无对应收件箱原邮件，已为您复制 %@ 的取消草稿。",
        "radar.feedback.copied_markdown": "已复制续费雷达清单报告（共 %lld 项）到剪贴板。",
        "radar.feedback.exported_csv": "已导出 CSV（共 %1$lld 项）至 %2$@。",
        "radar.feedback.export_failed": "导出失败：%@",
        "radar.feedback.empty_export": "当前没有可导出的可见订阅条目。",
        "radar.feedback.reset_done": "已重置全部人工状态标记。",

        "radar.export.csv_panel_title": "导出 SaaS 续费雷达 CSV",
        "radar.export.csv_default_name": "saas-renewal-radar.csv",

        "radar.markdown.title": "# SaaS 续费与试用倒计时雷达报告",
        "radar.markdown.no_items": "暂无匹配的续费或试用条目。",
        "radar.markdown.burn_rate_header": "## 分币种预估支出（Burn Rate）",
        "radar.markdown.col.vendor": "服务商",
        "radar.markdown.col.plan": "方案",
        "radar.markdown.col.cadence": "周期",
        "radar.markdown.col.renewal_date": "续费日期",
        "radar.markdown.col.countdown": "倒计时",
        "radar.markdown.col.amount": "金额",
        "radar.markdown.col.status": "状态",

        "radar.empty.all.title": "暂未检测到 SaaS 续费或试用到期提醒",
        "radar.empty.all.subtitle": "收件箱中的订阅扣费账单、自动续费通知、域名续期与免费试用提醒会自动汇总到这里。",
        "radar.empty.filtered.title": "当前筛选条件下无匹配订阅",
        "radar.empty.filtered.subtitle": "请尝试切换状态筛选胶囊、周期菜单或搜索关键词。",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        ReceiptExpenseLedgerL10n.resolvedLocaleCode(from: localeCode)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
