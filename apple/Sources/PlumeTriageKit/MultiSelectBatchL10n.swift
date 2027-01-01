import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// Multi-Selection Batch Intelligence & Action Workbench.
public enum MultiSelectBatchL10n: Sendable {
    public static let enTable: [String: String] = [
        "batch.workbench.title": "%lld messages selected",
        "batch.workbench.subtitle": "Refine selection by sender or run batch triage and export.",
        "batch.workbench.kpi.unread": "%lld unread",
        "batch.workbench.kpi.all_read": "All read",
        "batch.workbench.kpi.starred": "%lld starred",
        "batch.workbench.kpi.attachments": "%lld with attachments",
        "batch.workbench.kpi.accounts": "%lld accounts",
        "batch.workbench.kpi.date_span": "%@ – %@",
        "batch.workbench.quick.only_unread": "Only Unread",
        "batch.workbench.quick.only_starred": "Only Starred",
        "batch.workbench.quick.clear": "Clear Selection",
        "batch.workbench.senders.title": "Top Senders in Selection",
        "batch.workbench.senders.subtitle": "Click a sender to keep only their emails, or × to exclude.",
        "batch.workbench.senders.keep_help": "Keep only messages from %@",
        "batch.workbench.senders.exclude_help": "Exclude messages from %@",
        "batch.workbench.senders.chip_count": "%@ · %lld",
        "batch.workbench.actions.title": "Batch Actions",
        "batch.workbench.action.mark_read": "Mark Read",
        "batch.workbench.action.mark_unread": "Mark Unread",
        "batch.workbench.action.star": "Star",
        "batch.workbench.action.unstar": "Unstar",
        "batch.workbench.action.archive": "Archive",
        "batch.workbench.action.move_to_inbox": "Move to Inbox",
        "batch.workbench.action.snooze": "Snooze",
        "batch.workbench.action.labels": "Labels",
        "batch.workbench.action.copy_md": "Copy Markdown",
        "batch.workbench.action.copied_md": "Copied",
        "batch.workbench.action.delete": "Delete",
        "batch.workbench.action.delete_permanently": "Delete Permanently",
        "batch.workbench.snooze.later_today": "Later Today",
        "batch.workbench.snooze.tomorrow_morning": "Tomorrow 9:00 AM",
        "batch.workbench.snooze.next_monday": "Next Monday 9:00 AM",
        "batch.workbench.toast.snoozed": "Snoozed %lld messages",
        "batch.workbench.preview.title": "Selected Messages (%lld)",
        "batch.workbench.preview.remove_help": "Remove from selection",
        "batch.workbench.preview.no_subject": "(No Subject)",
        "batch.workbench.preview.unread_badge": "Unread",
        "batch.workbench.md.heading": "# Email Selection Digest (%lld)",
        "batch.workbench.md.exported_at": "Exported: %@",
        "batch.workbench.md.summary_line": "Unread: %lld · Starred: %lld · Attachments: %lld",
        "batch.workbench.md.open_link": "Open in Plume",
        "batch.workbench.md.empty": "No messages selected.",
    ]

    public static let zhHansTable: [String: String] = [
        "batch.workbench.title": "已选择 %lld 封邮件",
        "batch.workbench.subtitle": "按发件人细分选区，或一键执行批量处理与摘要导出。",
        "batch.workbench.kpi.unread": "%lld 封未读",
        "batch.workbench.kpi.all_read": "全部已读",
        "batch.workbench.kpi.starred": "%lld 封星标",
        "batch.workbench.kpi.attachments": "%lld 封含附件",
        "batch.workbench.kpi.accounts": "%lld 个账户",
        "batch.workbench.kpi.date_span": "%@ – %@",
        "batch.workbench.quick.only_unread": "仅保留未读",
        "batch.workbench.quick.only_starred": "仅保留星标",
        "batch.workbench.quick.clear": "取消选择",
        "batch.workbench.senders.title": "选区主要发件人",
        "batch.workbench.senders.subtitle": "点击发件人仅保留其邮件，点击 × 将其从选区排除。",
        "batch.workbench.senders.keep_help": "仅保留来自 %@ 的邮件",
        "batch.workbench.senders.exclude_help": "从选区排除来自 %@ 的邮件",
        "batch.workbench.senders.chip_count": "%@ · %lld",
        "batch.workbench.actions.title": "批量操作",
        "batch.workbench.action.mark_read": "标为已读",
        "batch.workbench.action.mark_unread": "标为未读",
        "batch.workbench.action.star": "加星标",
        "batch.workbench.action.unstar": "取消星标",
        "batch.workbench.action.archive": "归档",
        "batch.workbench.action.move_to_inbox": "移至收件箱",
        "batch.workbench.action.snooze": "稍后提醒",
        "batch.workbench.action.labels": "标签",
        "batch.workbench.action.copy_md": "复制 Markdown 摘要",
        "batch.workbench.action.copied_md": "已复制",
        "batch.workbench.action.delete": "删除",
        "batch.workbench.action.delete_permanently": "永久删除",
        "batch.workbench.snooze.later_today": "今天晚些时候",
        "batch.workbench.snooze.tomorrow_morning": "明天上午 9:00",
        "batch.workbench.snooze.next_monday": "下周一上午 9:00",
        "batch.workbench.toast.snoozed": "已推迟 %lld 封邮件",
        "batch.workbench.preview.title": "已选邮件清单 (%lld)",
        "batch.workbench.preview.remove_help": "从选区移除",
        "batch.workbench.preview.no_subject": "（无主题）",
        "batch.workbench.preview.unread_badge": "未读",
        "batch.workbench.md.heading": "# 邮件选区摘要（共 %lld 封）",
        "batch.workbench.md.exported_at": "导出时间：%@",
        "batch.workbench.md.summary_line": "未读：%lld · 星标：%lld · 含附件：%lld",
        "batch.workbench.md.open_link": "在 Plume 中打开",
        "batch.workbench.md.empty": "当前未选择邮件。",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
