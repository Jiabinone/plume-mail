import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// Email Action Checklist & Apple Reminders Bridge UI.
public enum EmailActionTaskL10n: Sendable {
    public static let enTable: [String: String] = [
        "action_tasks.card.title": "Action Checklist",
        "action_tasks.progress.badge": "%lld/%lld",
        "action_tasks.progress.done_summary": "%lld of %lld completed",
        "action_tasks.action.export_reminders": "Add to Reminders",
        "action_tasks.action.exporting": "Adding...",
        "action_tasks.action.copy_markdown": "Copy Markdown Checklist",
        "action_tasks.action.restore_suggestions": "Restore extracted tasks",
        "action_tasks.action.collapse": "Collapse action checklist",
        "action_tasks.action.expand": "Expand action checklist",
        "action_tasks.action.add_submit": "Add",
        "action_tasks.action.delete_task": "Remove task",
        "action_tasks.action.toggle_task": "Toggle task completion",
        "action_tasks.add.placeholder": "Add an action item...",
        "action_tasks.badge.in_reminders": "In Reminders",
        "action_tasks.toast.copied_markdown": "Copied Markdown checklist",
        "action_tasks.reminders.exported": "Added %lld task(s) to Reminders",
        "action_tasks.reminders.demo_simulated": "Demo mode: simulated adding %lld task(s) to Reminders",
        "action_tasks.reminders.none_pending": "All pending tasks are already completed or in Reminders",
        "action_tasks.reminders.permission_denied": "Reminders permission denied. Copy as Markdown checklist instead.",
        "action_tasks.reminders.unavailable": "Apple Reminders unavailable here. Copy as Markdown checklist instead.",
        "action_tasks.reminders.fallback_copy": "Copy Markdown",
    ]

    public static let zhHansTable: [String: String] = [
        "action_tasks.card.title": "行动清单",
        "action_tasks.progress.badge": "%lld/%lld",
        "action_tasks.progress.done_summary": "已完成 %lld/%lld 项",
        "action_tasks.action.export_reminders": "添加到提醒事项",
        "action_tasks.action.exporting": "正在添加…",
        "action_tasks.action.copy_markdown": "复制 Markdown 清单",
        "action_tasks.action.restore_suggestions": "恢复识别的待办项",
        "action_tasks.action.collapse": "收起行动清单",
        "action_tasks.action.expand": "展开行动清单",
        "action_tasks.action.add_submit": "添加",
        "action_tasks.action.delete_task": "删除待办",
        "action_tasks.action.toggle_task": "切换完成状态",
        "action_tasks.add.placeholder": "添加待办事项…",
        "action_tasks.badge.in_reminders": "已同步提醒",
        "action_tasks.toast.copied_markdown": "已复制 Markdown 待办清单",
        "action_tasks.reminders.exported": "已将 %lld 项待办添加到提醒事项",
        "action_tasks.reminders.demo_simulated": "演示模式：已模拟将 %lld 项待办添加到提醒事项",
        "action_tasks.reminders.none_pending": "所有未完成待办均已同步至提醒事项",
        "action_tasks.reminders.permission_denied": "未授予提醒事项权限，可一键复制为 Markdown 清单。",
        "action_tasks.reminders.unavailable": "当前环境暂不支持写入提醒事项，可复制为 Markdown 清单。",
        "action_tasks.reminders.fallback_copy": "复制 Markdown",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }
}
