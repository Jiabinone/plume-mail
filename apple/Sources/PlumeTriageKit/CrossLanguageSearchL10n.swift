import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// Cross-Language AI Search Expansion UI.
public enum CrossLanguageSearchL10n: Sendable {
    public static let enTable: [String: String] = [
        "xlang_search.label": "Cross-Language",
        "xlang_search.active_count": "%lld active",
        "xlang_search.apply_all": "Combine All",
        "xlang_search.apply_all_help": "Search across all suggested cross-language equivalents at once",
        "xlang_search.clear_expanded": "Reset",
        "xlang_search.clear_expanded_help": "Remove expanded cross-language terms and search only the original keyword",
        "xlang_search.ai_expand": "AI Expand",
        "xlang_search.ai_expanding": "Expanding…",
        "xlang_search.ai_expand_help": "Ask AI for more cross-language email search equivalents",
        "xlang_search.badge.ai": "AI",
        "xlang_search.badge.cached": "Cached",
        "xlang_search.badge.demo": "Demo",
        "xlang_search.chip_add_help": "Include \"%@\" (%@) in cross-language search",
        "xlang_search.chip_remove_help": "Remove \"%@\" (%@) from cross-language search",
        "xlang_search.empty_hint": "0 matches for \"%@\" — try cross-language recall:",
        "xlang_search.empty_hint_ai": "0 matches for \"%@\" — click AI Expand to match foreign emails",
        "xlang_search.ai_not_enabled": "Enable AI in Settings → AI to expand custom search terms",
        "xlang_search.open_ai_settings": "AI Settings",
        "xlang_search.no_new_terms": "No extra cross-language equivalents found",
    ]

    public static let zhHansTable: [String: String] = [
        "xlang_search.label": "跨语言检索",
        "xlang_search.active_count": "已联合 %lld 词",
        "xlang_search.apply_all": "全部联合",
        "xlang_search.apply_all_help": "一键联合检索全部推荐的跨语种等价词",
        "xlang_search.clear_expanded": "仅搜原词",
        "xlang_search.clear_expanded_help": "清除跨语言扩展词，仅按原始关键词搜索",
        "xlang_search.ai_expand": "AI 扩展",
        "xlang_search.ai_expanding": "扩展中…",
        "xlang_search.ai_expand_help": "调用 AI 深度挖掘更多跨语种邮件检索等价词",
        "xlang_search.badge.ai": "AI",
        "xlang_search.badge.cached": "缓存",
        "xlang_search.badge.demo": "演示",
        "xlang_search.chip_add_help": "将「%@」（%@）加入跨语言联合搜索",
        "xlang_search.chip_remove_help": "从跨语言联合搜索中移除「%@」（%@）",
        "xlang_search.empty_hint": "「%@」暂无结果，试试跨语言联合召回：",
        "xlang_search.empty_hint_ai": "「%@」暂无结果，点击 AI 扩展召回外文邮件",
        "xlang_search.ai_not_enabled": "请在「设置 → AI 助手」中启用 AI 以扩展任意长尾词",
        "xlang_search.open_ai_settings": "AI 设置",
        "xlang_search.no_new_terms": "未发现更多跨语种等价词",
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
