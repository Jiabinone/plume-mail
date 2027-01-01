import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// the Subscription Digest Issue Studio.
public enum SubscriptionDigestL10n: Sendable {
    public static let enTable: [String: String] = [
        "subs_digest.hub.button": "Digest",
        "subs_digest.hub.button_help": "Open Subscription Digest Issue Studio",
        "subs_digest.window.day": "24h",
        "subs_digest.window.week": "7d",
        "subs_digest.window.month": "30d",
        "subs_digest.issue_title.day": "Daily Subscription Digest",
        "subs_digest.issue_title.week": "Weekly Subscription Digest",
        "subs_digest.issue_title.month": "Monthly Subscription Digest",
        "subs_digest.groupby.sender": "By Source",
        "subs_digest.groupby.topic": "By Topic",
        "subs_digest.topic.tech_engineering": "Tech & Engineering",
        "subs_digest.topic.product_design": "Product & Design",
        "subs_digest.topic.business_venture": "Business & Venture",
        "subs_digest.topic.finance_macro": "Finance & Macro",
        "subs_digest.topic.general_brief": "General Dispatch",
        "subs_digest.sheet.demo_badge": "DEMO ISSUE",
        "subs_digest.sheet.close": "Done",
        "subs_digest.sheet.refresh": "Refresh Issue",
        "subs_digest.stats.articles": "%lld articles",
        "subs_digest.stats.unread": "%lld unread",
        "subs_digest.stats.minutes": "%lld min read",
        "subs_digest.controls.unread_only": "Unread Only",
        "subs_digest.controls.toc_show": "Show Contents",
        "subs_digest.controls.toc_hide": "Hide Contents",
        "subs_digest.toc.title": "Table of Contents",
        "subs_digest.toc.section_meta": "%lld · %lldm",
        "subs_digest.section.subtitle_topic": "%lld dispatches · ~%lld min",
        "subs_digest.article.reading_minutes": "%lld min",
        "subs_digest.article.unread_badge": "Unread",
        "subs_digest.article.takeaways_label": "Key Highlights",
        "subs_digest.article.open_original": "Open Original",
        "subs_digest.empty.title": "No Dispatches in This Window",
        "subs_digest.empty.subtitle": "Try expanding the time range to 30 days or turning off Unread Only to revisit read issues.",
        "subs_digest.empty.expand_month": "Switch to 30d",
        "subs_digest.empty.show_all": "Show Read & Unread",
        "subs_digest.action.copy_markdown": "Copy Markdown",
        "subs_digest.action.copied_markdown": "Copied",
        "subs_digest.action.export_html": "Export HTML…",
        "subs_digest.action.archive_issue": "Mark All Read & Archive",
        "subs_digest.action.archiving": "Archiving…",
        "subs_digest.confirm.title": "Mark %lld unread as read and archive %lld articles?",
        "subs_digest.confirm.message": "All articles in this digest issue will be marked as read and moved to Archive.",
        "subs_digest.confirm.confirm_btn": "Mark Read & Archive",
        "subs_digest.confirm.cancel_btn": "Cancel",
        "subs_digest.export.panel_title": "Export Tracking-Free HTML Issue",
        "subs_digest.export.default_filename": "plume-subscription-digest.html",
        "subs_digest.toast.copied_markdown": "Copied Markdown digest (%lld articles)",
        "subs_digest.toast.exported_html": "Exported HTML issue to %@",
        "subs_digest.toast.export_failed": "Failed to export HTML: %@",
        "subs_digest.toast.archived_issue": "Marked read & archived %lld articles",
        "subs_digest.toast.archived_demo": "Demo issue marked read & archived (%lld articles)",
        "subs_digest.toast.archive_partial_failed": "Some archive updates failed; please retry",
        "subs_digest.doc.generated_at": "Generated %@",
        "subs_digest.doc.toc_heading": "Table of Contents",
        "subs_digest.doc.open_in_plume": "Open in Plume",
        "subs_digest.doc.tracking_free_footer": "Tracking-free offline edition compiled locally by Plume Mail",
        "subs_digest.a11y.close": "Close Subscription Digest Studio",
        "subs_digest.a11y.window_picker": "Digest time window",
        "subs_digest.a11y.groupby_picker": "Digest grouping mode",
        "subs_digest.a11y.toc_item": "Jump to section %@",
    ]

    public static let zhHansTable: [String: String] = [
        "subs_digest.hub.button": "合刊",
        "subs_digest.hub.button_help": "打开订阅合刊日报工坊",
        "subs_digest.window.day": "24 小时",
        "subs_digest.window.week": "7 天",
        "subs_digest.window.month": "30 天",
        "subs_digest.issue_title.day": "今日订阅合刊",
        "subs_digest.issue_title.week": "本周订阅合刊",
        "subs_digest.issue_title.month": "本月订阅合刊",
        "subs_digest.groupby.sender": "按来源",
        "subs_digest.groupby.topic": "按主题",
        "subs_digest.topic.tech_engineering": "技术与工程",
        "subs_digest.topic.product_design": "产品与设计",
        "subs_digest.topic.business_venture": "商业与创投",
        "subs_digest.topic.finance_macro": "金融与宏观",
        "subs_digest.topic.general_brief": "综合资讯",
        "subs_digest.sheet.demo_badge": "演示合刊",
        "subs_digest.sheet.close": "完成",
        "subs_digest.sheet.refresh": "刷新合刊",
        "subs_digest.stats.articles": "共 %lld 篇",
        "subs_digest.stats.unread": "%lld 篇未读",
        "subs_digest.stats.minutes": "约 %lld 分钟",
        "subs_digest.controls.unread_only": "仅看未读",
        "subs_digest.controls.toc_show": "显示目录",
        "subs_digest.controls.toc_hide": "收起目录",
        "subs_digest.toc.title": "本期目录",
        "subs_digest.toc.section_meta": "%lld 篇 · %lld 分钟",
        "subs_digest.section.subtitle_topic": "共 %lld 篇 · 约 %lld 分钟",
        "subs_digest.article.reading_minutes": "%lld 分钟",
        "subs_digest.article.unread_badge": "未读",
        "subs_digest.article.takeaways_label": "关键要点",
        "subs_digest.article.open_original": "打开原邮件",
        "subs_digest.empty.title": "当前时间窗暂无订阅合刊内容",
        "subs_digest.empty.subtitle": "可尝试切换至 30 天时间窗，或关闭「仅看未读」查看已读或往期订阅。",
        "subs_digest.empty.expand_month": "切换至 30 天",
        "subs_digest.empty.show_all": "显示全部文章",
        "subs_digest.action.copy_markdown": "复制 Markdown",
        "subs_digest.action.copied_markdown": "已复制",
        "subs_digest.action.export_html": "导出 HTML…",
        "subs_digest.action.archive_issue": "全部标为已读并归档",
        "subs_digest.action.archiving": "归档中…",
        "subs_digest.confirm.title": "确认将 %lld 篇未读标为已读并归档 %lld 篇文章？",
        "subs_digest.confirm.message": "本期合刊中的文章将被标记为已读并移入归档文件夹。",
        "subs_digest.confirm.confirm_btn": "确认已读并归档",
        "subs_digest.confirm.cancel_btn": "取消",
        "subs_digest.export.panel_title": "导出无追踪浅色纸面 HTML 合刊",
        "subs_digest.export.default_filename": "plume-订阅合刊.html",
        "subs_digest.toast.copied_markdown": "已复制 Markdown 合刊（共 %lld 篇）",
        "subs_digest.toast.exported_html": "已导出无追踪 HTML 合刊：%@",
        "subs_digest.toast.export_failed": "导出 HTML 失败：%@",
        "subs_digest.toast.archived_issue": "已将本期 %lld 篇文章标为已读并归档",
        "subs_digest.toast.archived_demo": "演示合刊已标为已读并归档（%lld 篇）",
        "subs_digest.toast.archive_partial_failed": "部分归档操作未完成，请重试",
        "subs_digest.doc.generated_at": "生成于 %@",
        "subs_digest.doc.toc_heading": "目录",
        "subs_digest.doc.open_in_plume": "在 Plume 中打开",
        "subs_digest.doc.tracking_free_footer": "由 Plume Mail 本地无追踪编译生成 · 零外链零追踪像素",
        "subs_digest.a11y.close": "关闭订阅合刊日报工坊",
        "subs_digest.a11y.window_picker": "合刊时间窗",
        "subs_digest.a11y.groupby_picker": "合刊分组方式",
        "subs_digest.a11y.toc_item": "跳转至分节 %@",
    ]

    public static var allKeys: [String] {
        Array(enTable.keys).sorted()
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func formatted(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, arguments: args)
    }
}
