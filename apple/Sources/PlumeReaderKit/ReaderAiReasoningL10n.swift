import Foundation

/// Symmetric EN / Simplified Chinese localization table for Reader AI Reasoning Trace
/// and Parallel Bilingual Summary Bar.
public enum ReaderAiReasoningL10n: Sendable {
    public static let enTable: [String: String] = [
        "reasoning.title.summary": "Summary Thinking",
        "reasoning.title.draft": "Draft Reply Thinking",
        "reasoning.live.summary": "Thinking through summary…",
        "reasoning.live.draft": "Thinking through reply…",
        "reasoning.tab.summary": "Summary",
        "reasoning.tab.draft": "Draft Reply",
        "reasoning.badge.chars": "%lld chars",
        "reasoning.badge.steps_chars": "%lld steps · %lld chars",
        "reasoning.badge.ms": "%lldms",
        "reasoning.badge.sec": "%.1fs",
        "reasoning.action.expand": "Show",
        "reasoning.action.collapse": "Hide",
        "reasoning.action.copy": "Copy Trace",
        "reasoning.action.copied": "Copied",
        "reasoning.action.copy_help": "Copy reasoning trace to clipboard",
        "reasoning.action.auto_expand_on": "Auto-expand while thinking: On",
        "reasoning.action.auto_expand_off": "Auto-expand while thinking: Off",
        "reasoning.waiting": "Receiving reasoning tokens from model…",

        "bilingual.action.translate": "Bilingual Summary",
        "bilingual.action.hide": "Hide Bilingual",
        "bilingual.action.translating": "Translating…",
        "bilingual.action.refresh_help": "Regenerate bilingual summary",
        "bilingual.action.copy": "Copy Bilingual",
        "bilingual.action.copied": "Copied",
        "bilingual.action.copy_help": "Copy side-by-side bilingual summary as Markdown",
        "bilingual.toast.copied": "Copied Bilingual Summary",
        "bilingual.menu.title": "Secondary Language",
        "bilingual.badge.demo": "Demo",
        "bilingual.badge.live": "AI",
        "bilingual.badge.glossary": "Glossary · %lld",
        "bilingual.badge.glossary_help": "Preserved glossary terms: %@",
        "bilingual.error.ai_disabled": "Enable an AI provider in Settings → AI to translate summaries live.",
        "bilingual.error.generic": "Bilingual translation failed: %@",
        "bilingual.action.retry": "Retry",
        "bilingual.export.heading": "Bilingual Email Summary",
        "bilingual.export.subject": "Subject",
        "bilingual.export.original": "Original Summary",
        "bilingual.export.translated": "Translated Summary (%@)",
        "bilingual.export.glossary": "Preserved Glossary",
        "bilingual.lang.en": "English",
        "bilingual.lang.zh-Hans": "Chinese (简体中文)",
        "bilingual.lang.ja": "Japanese (日本語)",
        "bilingual.lang.de": "German (Deutsch)",
        "bilingual.lang.fr": "French (Français)",
        "bilingual.lang.ko": "Korean (한국어)",
        "bilingual.lang.es": "Spanish (Español)",
    ]

    public static let zhHansTable: [String: String] = [
        "reasoning.title.summary": "摘要思考过程",
        "reasoning.title.draft": "起草回复思考过程",
        "reasoning.live.summary": "正在思考邮件摘要…",
        "reasoning.live.draft": "正在构思回复内容…",
        "reasoning.tab.summary": "摘要",
        "reasoning.tab.draft": "起草回复",
        "reasoning.badge.chars": "%lld 字",
        "reasoning.badge.steps_chars": "%lld 步 · %lld 字",
        "reasoning.badge.ms": "%lldms",
        "reasoning.badge.sec": "%.1fs",
        "reasoning.action.expand": "展开",
        "reasoning.action.collapse": "收起",
        "reasoning.action.copy": "复制轨迹",
        "reasoning.action.copied": "已复制",
        "reasoning.action.copy_help": "将思考轨迹复制到剪贴板",
        "reasoning.action.auto_expand_on": "思考时自动展开：已开启",
        "reasoning.action.auto_expand_off": "思考时自动展开：已关闭",
        "reasoning.waiting": "正在接收模型思考流…",

        "bilingual.action.translate": "双语对照摘要",
        "bilingual.action.hide": "收起双语",
        "bilingual.action.translating": "翻译中…",
        "bilingual.action.refresh_help": "重新生成双语摘要",
        "bilingual.action.copy": "复制双语摘要",
        "bilingual.action.copied": "已复制",
        "bilingual.action.copy_help": "复制双语对照 Markdown 摘要",
        "bilingual.toast.copied": "已复制双语摘要",
        "bilingual.menu.title": "对照语言",
        "bilingual.badge.demo": "演示",
        "bilingual.badge.live": "AI",
        "bilingual.badge.glossary": "术语表 · %lld",
        "bilingual.badge.glossary_help": "已保留术语：%@",
        "bilingual.error.ai_disabled": "请在「设置 → AI 助手」启用模型接口以实时翻译摘要。",
        "bilingual.error.generic": "双语摘要翻译失败：%@",
        "bilingual.action.retry": "重试",
        "bilingual.export.heading": "邮件双语摘要",
        "bilingual.export.subject": "主题",
        "bilingual.export.original": "原文摘要",
        "bilingual.export.translated": "对照译文（%@）",
        "bilingual.export.glossary": "保留术语",
        "bilingual.lang.en": "英语 (English)",
        "bilingual.lang.zh-Hans": "简体中文",
        "bilingual.lang.ja": "日语 (日本語)",
        "bilingual.lang.de": "德语 (Deutsch)",
        "bilingual.lang.fr": "法语 (Français)",
        "bilingual.lang.ko": "韩语 (한국어)",
        "bilingual.lang.es": "西班牙语 (Español)",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        localeCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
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

    public static func formatElapsed(ms: Int, localeCode: String) -> String {
        let clamped = max(0, ms)
        if clamped < 1000 {
            return formatted("reasoning.badge.ms", localeCode: localeCode, Int64(clamped))
        }
        return formatted("reasoning.badge.sec", localeCode: localeCode, Double(clamped) / 1000.0)
    }
}
