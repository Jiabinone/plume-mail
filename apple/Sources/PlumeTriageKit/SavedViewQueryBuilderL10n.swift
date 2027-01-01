import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// Saved View Visual Query Builder, Starter Presets, and Live Local Match Preview.
public enum SavedViewQueryBuilderL10n: Sendable {
    public static let enTable: [String: String] = [
        "builder.presets.title": "Starter Presets",
        "builder.preset.unread_vips": "Unread VIPs",
        "builder.preset.attachments": "Files & Attachments",
        "builder.preset.starred": "Starred Action Items",
        "builder.preset.updates": "Updates & Receipts",
        "builder.preset.recent_unread_7d": "Recent Unread (7d)",
        "builder.preset.pinned_focus": "Pinned Focus",
        "builder.filters.title": "Quick Filters",
        "builder.toggle.unread": "Unread",
        "builder.toggle.starred": "Starred",
        "builder.toggle.vip": "VIP",
        "builder.toggle.attachment": "Attachment",
        "builder.toggle.pinned": "Pinned",
        "builder.recency.title": "Time Window",
        "builder.recency.any": "Any time",
        "builder.recency.last_7d": "Last 7d",
        "builder.recency.last_30d": "Last 30d",
        "builder.append.title": "Add Sender or Label",
        "builder.append.scope.from": "Sender",
        "builder.append.scope.label": "Label",
        "builder.append.placeholder.from": "name or email (e.g. billing@acme.com)",
        "builder.append.placeholder.label": "label name (e.g. Finance)",
        "builder.append.add_help": "Add filter",
        "builder.chip.remove_help": "Remove filter",
        "builder.match.empty_query": "Add a filter or keyword to preview matching loaded messages.",
        "builder.match.count_zero": "Matches 0 loaded messages",
        "builder.match.count_one": "Matches 1 loaded message",
        "builder.match.count_many": "Matches %lld loaded messages",
        "builder.match.zero_hint": "Try clearing a filter or broadening the time window.",
        "builder.match.more_suffix": "+%lld more",
    ]

    public static let zhHansTable: [String: String] = [
        "builder.presets.title": "精选模板",
        "builder.preset.unread_vips": "未读 VIP",
        "builder.preset.attachments": "附件与文件",
        "builder.preset.starred": "星标待办",
        "builder.preset.updates": "通知与账单",
        "builder.preset.recent_unread_7d": "近 7 天未读",
        "builder.preset.pinned_focus": "置顶聚焦",
        "builder.filters.title": "快捷筛选",
        "builder.toggle.unread": "未读",
        "builder.toggle.starred": "已星标",
        "builder.toggle.vip": "VIP",
        "builder.toggle.attachment": "有附件",
        "builder.toggle.pinned": "已置顶",
        "builder.recency.title": "时间范围",
        "builder.recency.any": "不限时间",
        "builder.recency.last_7d": "近 7 天",
        "builder.recency.last_30d": "近 30 天",
        "builder.append.title": "添加发件人或标签",
        "builder.append.scope.from": "发件人",
        "builder.append.scope.label": "标签",
        "builder.append.placeholder.from": "姓名或邮箱（如 billing@acme.com）",
        "builder.append.placeholder.label": "标签名称（如 财务）",
        "builder.append.add_help": "添加筛选条件",
        "builder.chip.remove_help": "移除此条件",
        "builder.match.empty_query": "添加筛选条件或关键词，即可实时预览已加载邮件的命中结果。",
        "builder.match.count_zero": "当前已加载邮件中匹配 0 封",
        "builder.match.count_one": "当前已加载邮件中匹配 1 封",
        "builder.match.count_many": "当前已加载邮件中匹配 %lld 封",
        "builder.match.zero_hint": "可尝试移除部分条件或放宽时间范围。",
        "builder.match.more_suffix": "另有 %lld 封",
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

    public static func matchCountLabel(count: Int, localeCode: String) -> String {
        switch count {
        case ...0:
            return string("builder.match.count_zero", localeCode: localeCode)
        case 1:
            return string("builder.match.count_one", localeCode: localeCode)
        default:
            return format("builder.match.count_many", localeCode: localeCode, Int64(count))
        }
    }
}
