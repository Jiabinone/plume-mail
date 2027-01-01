import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Drafts Readiness & Stale Triage Bar, readiness badges, sort modes,
/// bulk stale cleanup action, and filtered empty state.
public enum DraftsTriageL10n: Sendable {
    public static let enTable: [String: String] = [
        "drafts.reader.to": "To",
        "drafts.reader.cc": "Cc",
        "drafts.reader.no_to": "None added",
        "drafts.reader.from": "From: %@",
        "drafts.triage.filter.all": "All",
        "drafts.triage.filter.ready": "Ready",
        "drafts.triage.filter.needs_attention": "Needs Info",
        "drafts.triage.filter.stale": "Stale",
        "drafts.triage.state.ready": "Ready to Send",
        "drafts.triage.state.needs_attention": "Needs Info",
        "drafts.triage.state.stale": "Stale (7+ days)",
        "drafts.triage.sort.newest_edited": "Recently Edited",
        "drafts.triage.sort.oldest_first": "Oldest First",
        "drafts.triage.sort.ready_first": "Ready First",
        "drafts.triage.sort.tooltip": "Sort drafts",
        "drafts.triage.action.clean_stale": "Review (%lld)",
        "drafts.triage.action.clean_stale_help": "Review old drafts before moving them to Trash (%lld)",
        "drafts.triage.action.cleaning_stale": "Cleaning…",
        "drafts.cleanup.title": "Review Old Drafts",
        "drafts.cleanup.scope.one": "%lld draft last edited at least 7 days ago",
        "drafts.cleanup.scope": "%lld drafts last edited at least 7 days ago",
        "drafts.cleanup.hidden": "Hidden by the current draft filter: %lld",
        "drafts.cleanup.recipients": "To: %@",
        "drafts.cleanup.modified": "Last edited: %@",
        "drafts.cleanup.changed": "Close and reopen this preview to check the current drafts.",
        "drafts.cleanup.confirm": "Move to Trash",
        "drafts.triage.status.all_fresh": "All drafts updated within 7 days",
        "drafts.triage.filtered_empty.title": "No %@ drafts",
        "drafts.triage.filtered_empty.subtitle": "Switch back to All to review your remaining drafts.",
        "drafts.triage.filtered_empty.show_all": "Show All Drafts",
    ]

    public static let zhHansTable: [String: String] = [
        "drafts.reader.to": "主送",
        "drafts.reader.cc": "抄送",
        "drafts.reader.no_to": "未填写",
        "drafts.reader.from": "发件人：%@",
        "drafts.triage.filter.all": "全部",
        "drafts.triage.filter.ready": "可发送",
        "drafts.triage.filter.needs_attention": "待完善",
        "drafts.triage.filter.stale": "陈旧",
        "drafts.triage.state.ready": "已就绪",
        "drafts.triage.state.needs_attention": "待完善",
        "drafts.triage.state.stale": "陈旧（满 7 天）",
        "drafts.triage.sort.newest_edited": "最近编辑",
        "drafts.triage.sort.oldest_first": "最早优先",
        "drafts.triage.sort.ready_first": "就绪优先",
        "drafts.triage.sort.tooltip": "草稿排序方式",
        "drafts.triage.action.clean_stale": "核对（%lld）",
        "drafts.triage.action.clean_stale_help": "核对将移入废纸篓的 %lld 封旧草稿",
        "drafts.triage.action.cleaning_stale": "清理中…",
        "drafts.cleanup.title": "核对旧草稿",
        "drafts.cleanup.scope.one": "%lld 封草稿已至少 7 天未编辑",
        "drafts.cleanup.scope": "%lld 封草稿已至少 7 天未编辑",
        "drafts.cleanup.hidden": "当前草稿分组隐藏了 %lld 封",
        "drafts.cleanup.recipients": "收件人：%@",
        "drafts.cleanup.modified": "上次编辑：%@",
        "drafts.cleanup.changed": "请关闭后重新打开预览，核对当前草稿。",
        "drafts.cleanup.confirm": "移入废纸篓",
        "drafts.triage.status.all_fresh": "全部草稿均为 7 天内编辑",
        "drafts.triage.filtered_empty.title": "暂无「%@」草稿",
        "drafts.triage.filtered_empty.subtitle": "可切换回「全部」查看其余草稿。",
        "drafts.triage.filtered_empty.show_all": "查看全部草稿",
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
