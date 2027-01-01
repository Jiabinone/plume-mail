import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// Saved Views Editor and Recent Search History UI.
public enum SearchHistoryL10n: Sendable {
    public static let enTable: [String: String] = [
        "saved_views.action.edit": "Edit View…",
        "saved_views.action.duplicate": "Duplicate View",
        "saved_views.copy_suffix": "%@ Copy",
        "saved_views.editor.title_edit": "Edit Smart View",
        "saved_views.editor.title_new": "New Smart View",
        "saved_views.editor.name_label": "View Name",
        "saved_views.editor.name_placeholder": "e.g. Unread VIPs",
        "saved_views.editor.query_label": "Search Query",
        "saved_views.editor.query_placeholder": "e.g. is:vip has:attachment",
        "saved_views.editor.preview_label": "Parsed Filters",
        "saved_views.editor.preview_empty": "Enter Search 2.0 operators (is:vip, has:attachment) or keywords",
        "saved_views.editor.preview_keywords": "Keywords: %@",
        "saved_views.editor.icon_label": "Icon",
        "saved_views.editor.color_label": "Color",
        "saved_views.editor.cancel": "Cancel",
        "saved_views.editor.save": "Save Changes",
        "saved_views.editor.validation_empty": "View name and search query cannot be empty.",
        "saved_views.toast.updated": "Updated view \"%@\"",
        "saved_views.toast.duplicated": "Duplicated view \"%@\"",
        "search_history.button.help": "Recent searches & quick operators",
        "search_history.operators.title": "Quick Operators",
        "search_history.operators.unread": "Unread",
        "search_history.operators.vip": "VIP",
        "search_history.operators.attachment": "Attachment",
        "search_history.operators.starred": "Starred",
        "search_history.operators.pinned": "Pinned",
        "search_history.operators.muted": "Muted",
        "search_history.operators.last_7_days": "Last 7 Days",
        "search_history.recent.title": "Recent Searches",
        "search_history.recent.clear": "Clear",
        "search_history.recent.clear_help": "Clear all recent searches",
        "search_history.recent.remove_help": "Remove from history",
        "search_history.recent.empty": "No recent searches yet. Press Return in the search bar to save a query.",
        "search_history.recent.count_badge": "%lld×",
    ]

    public static let zhHansTable: [String: String] = [
        "saved_views.action.edit": "编辑视图…",
        "saved_views.action.duplicate": "复制视图",
        "saved_views.copy_suffix": "%@ 副本",
        "saved_views.editor.title_edit": "编辑智能视图",
        "saved_views.editor.title_new": "新建智能视图",
        "saved_views.editor.name_label": "视图名称",
        "saved_views.editor.name_placeholder": "例如：VIP 未读",
        "saved_views.editor.query_label": "查询条件",
        "saved_views.editor.query_placeholder": "例如：is:vip has:attachment",
        "saved_views.editor.preview_label": "实时解析条件",
        "saved_views.editor.preview_empty": "可输入 is:vip、has:attachment 等搜索运算符或关键词",
        "saved_views.editor.preview_keywords": "关键词：%@",
        "saved_views.editor.icon_label": "图标",
        "saved_views.editor.color_label": "标签色",
        "saved_views.editor.cancel": "取消",
        "saved_views.editor.save": "保存修改",
        "saved_views.editor.validation_empty": "视图名称和查询条件均不能为空。",
        "saved_views.toast.updated": "已更新视图“%@”",
        "saved_views.toast.duplicated": "已复制视图“%@”",
        "search_history.button.help": "搜索历史与快捷筛选",
        "search_history.operators.title": "快捷筛选运算符",
        "search_history.operators.unread": "未读",
        "search_history.operators.vip": "VIP",
        "search_history.operators.attachment": "有附件",
        "search_history.operators.starred": "已星标",
        "search_history.operators.pinned": "已置顶",
        "search_history.operators.muted": "已静音",
        "search_history.operators.last_7_days": "近 7 天",
        "search_history.recent.title": "最近搜索",
        "search_history.recent.clear": "清空",
        "search_history.recent.clear_help": "清空全部最近搜索",
        "search_history.recent.remove_help": "删除此条历史",
        "search_history.recent.empty": "暂无最近搜索记录，在搜索框按回车即可记录。",
        "search_history.recent.count_badge": "%lld次",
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
