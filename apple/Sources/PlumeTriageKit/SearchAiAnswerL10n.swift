import Foundation

/// Symmetric English and Simplified Chinese localization dictionary for the
/// Search Results Live Streaming AI Answer, Reasoning Trace & Bilingual Citation Strip.
public enum SearchAiAnswerL10n: Sendable {
    public static let enTable: [String: String] = [
        "search_ai.title": "AI Search Answer",
        "search_ai.idle_hint": "Synthesize a bilingual answer with [N] citations across these search hits.",
        "search_ai.idle_zero_hint": "No direct hits — ask AI for cross-language recovery queries.",
        "search_ai.hits_count": "%lld hits",
        "search_ai.one_hit": "1 hit",
        "search_ai.zero_hits": "0 hits",
        "search_ai.action.stream": "Stream AI Answer",
        "search_ai.action.stop": "Stop",
        "search_ai.action.regenerate": "Regenerate",
        "search_ai.action.expand_help": "Expand AI Search Answer",
        "search_ai.action.collapse_help": "Collapse AI Search Answer",
        "search_ai.action.jump_email": "Open",
        "search_ai.action.jump_email_help": "Jump to cited email #%lld: %@",
        "search_ai.action.copy_markdown": "Copy Markdown",
        "search_ai.action.copied": "Copied",
        "search_ai.action.continue_ask": "Continue in Ask Inbox",
        "search_ai.action.open_ai_settings": "AI Settings",
        "search_ai.lang.auto": "Auto",
        "search_ai.lang.zh_hans": "中文",
        "search_ai.lang.en": "English",
        "search_ai.lang.ja": "日本語",
        "search_ai.lang.menu_help": "Choose answer output language",
        "search_ai.badge.live": "Live",
        "search_ai.badge.demo": "Demo",
        "search_ai.badge.streaming": "Streaming",
        "search_ai.badge.thinking": "Thinking",
        "search_ai.badge.stopped": "Stopped",
        "search_ai.badge.ttft": "TTFT %lldms",
        "search_ai.badge.elapsed": "%.1fs",
        "search_ai.badge.cps": "%lld c/s",
        "search_ai.badge.glossary": "Glossary %lld",
        "search_ai.reasoning.title": "Reasoning Trace",
        "search_ai.reasoning.active": "Thinking…",
        "search_ai.reasoning.done": "%lld chars",
        "search_ai.reasoning.waiting": "Analyzing search hits across languages…",
        "search_ai.stream.waiting": "Connecting to streaming model…",
        "search_ai.evidence.header": "Cited Sources (%lld)",
        "search_ai.evidence.expand_help": "Show bilingual source evidence cards",
        "search_ai.evidence.collapse_help": "Hide bilingual source evidence cards",
        "search_ai.citations.label": "Citations:",
        "search_ai.zero_hit.banner": "0 emails matched — try these cross-language queries:",
        "search_ai.zero_hit.apply_help": "Search with \"%@\"",
        "search_ai.ai_disabled": "Enable AI in Settings → AI to stream live answers for your searches.",
        "search_ai.toast.copied_markdown": "Copied AI search answer as Markdown",
    ]

    public static let zhHansTable: [String: String] = [
        "search_ai.title": "AI 搜索直答",
        "search_ai.idle_hint": "跨语种综合当前搜索命中的邮件，实时流式生成带 [N] 溯源引用的直答。",
        "search_ai.idle_zero_hint": "当前无直接命中，可用 AI 推荐跨语种找回检索词。",
        "search_ai.hits_count": "命中 %lld 封",
        "search_ai.one_hit": "命中 1 封",
        "search_ai.zero_hits": "0 命中",
        "search_ai.action.stream": "AI 流式直答",
        "search_ai.action.stop": "停止",
        "search_ai.action.regenerate": "重新生成",
        "search_ai.action.expand_help": "展开 AI 搜索直答",
        "search_ai.action.collapse_help": "收起 AI 搜索直答",
        "search_ai.action.jump_email": "定位",
        "search_ai.action.jump_email_help": "跳转到引用邮件 #%lld：%@",
        "search_ai.action.copy_markdown": "复制 Markdown",
        "search_ai.action.copied": "已复制",
        "search_ai.action.continue_ask": "在 Ask Inbox 中继续追问",
        "search_ai.action.open_ai_settings": "AI 设置",
        "search_ai.lang.auto": "跟随界面",
        "search_ai.lang.zh_hans": "中文",
        "search_ai.lang.en": "English",
        "search_ai.lang.ja": "日本語",
        "search_ai.lang.menu_help": "选择直答输出语言",
        "search_ai.badge.live": "实时",
        "search_ai.badge.demo": "演示",
        "search_ai.badge.streaming": "流式输出中",
        "search_ai.badge.thinking": "思考中",
        "search_ai.badge.stopped": "已停止",
        "search_ai.badge.ttft": "首字 %lldms",
        "search_ai.badge.elapsed": "%.1fs",
        "search_ai.badge.cps": "%lld 字/s",
        "search_ai.badge.glossary": "术语表 %lld",
        "search_ai.reasoning.title": "思考轨迹",
        "search_ai.reasoning.active": "推理中…",
        "search_ai.reasoning.done": "%lld 字符",
        "search_ai.reasoning.waiting": "正在跨语种比对命中邮件的时间、金额与结论…",
        "search_ai.stream.waiting": "正在连接流式推理引擎…",
        "search_ai.evidence.header": "溯源证据（%lld 封）",
        "search_ai.evidence.expand_help": "展开双语溯源证据卡片",
        "search_ai.evidence.collapse_help": "收起双语溯源证据卡片",
        "search_ai.citations.label": "引用：",
        "search_ai.zero_hit.banner": "未命中邮件 — 点击下方跨语种检索建议一键找回：",
        "search_ai.zero_hit.apply_help": "使用「%@」重新搜索",
        "search_ai.ai_disabled": "请在「设置 → AI 助手」中启用 AI 以实时流式总结搜索结果。",
        "search_ai.toast.copied_markdown": "已复制 AI 搜索直答 Markdown",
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
