import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Sidebar Quick Filter Bar and Multi-Account Unread Rollup Strip.
public enum SidebarFilterL10n: Sendable {
    public static let enTable: [String: String] = [
        "sidebar_filter.placeholder": "Filter folders, labels, views…",
        "sidebar_filter.match_badge": "%lld",
        "sidebar_filter.match_accessibility": "%lld matching items",
        "sidebar_filter.clear_help": "Clear sidebar filter (Esc)",
        "sidebar_filter.empty.title": "No matching folders or views",
        "sidebar_filter.empty.subtitle": "Try another keyword or clear the filter.",
        "sidebar_filter.empty.clear_action": "Clear Filter",
        "sidebar_filter.rollup.tooltip": "%@ (%@) — Open Inbox",
        "sidebar_filter.rollup.tooltip_unread": "%@ (%@) · %lld unread — Open Inbox",
        "sidebar_filter.rollup.more_label": "Other accounts (%lld)",
        "sidebar_filter.a11y.input": "Filter sidebar folders, labels, and views",
        "sidebar_filter.a11y.rollup_strip": "Account unread summary",
    ]

    public static let zhHansTable: [String: String] = [
        "sidebar_filter.placeholder": "筛选文件夹、标签、视图…",
        "sidebar_filter.match_badge": "%lld",
        "sidebar_filter.match_accessibility": "%lld 个匹配项",
        "sidebar_filter.clear_help": "清空侧边栏筛选 (Esc)",
        "sidebar_filter.empty.title": "没有匹配的文件夹或视图",
        "sidebar_filter.empty.subtitle": "换个关键词试试，或清空当前筛选。",
        "sidebar_filter.empty.clear_action": "清空筛选",
        "sidebar_filter.rollup.tooltip": "%@（%@）— 打开收件箱",
        "sidebar_filter.rollup.tooltip_unread": "%@（%@）· %lld 封未读 — 打开收件箱",
        "sidebar_filter.rollup.more_label": "其他账户（%lld）",
        "sidebar_filter.a11y.input": "筛选侧边栏文件夹、标签与视图",
        "sidebar_filter.a11y.rollup_strip": "多账户未读概览",
    ]

    public static let allKeys: [String] = Array(enTable.keys).sorted()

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
