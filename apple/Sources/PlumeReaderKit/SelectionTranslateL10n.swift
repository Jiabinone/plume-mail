import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// Reader Selection Instant Translate & Contextual AI Explain Studio.
public enum SelectionTranslateL10n: Sendable {
    public static let enTable: [String: String] = [
        "selection_assist.bar.translate": "Translate",
        "selection_assist.bar.explain": "AI Explain",
        "selection_assist.bar.copy": "Copy",
        "selection_assist.bar.close": "Dismiss",
        "selection_assist.bar.accessibility": "Selection translation actions",

        "selection_assist.mode.translate": "Instant Translate",
        "selection_assist.mode.explain": "AI Explain",
        "selection_assist.target_lang.menu_title": "Target Language",
        "selection_assist.target_lang.help": "Switch target language",
        "selection_assist.badge.cached": "Cached",
        "selection_assist.badge.demo": "Demo",
        "selection_assist.shortcut.help": "Translate or explain selection (⌥⌘L)",

        "selection_assist.source.header": "Selected Excerpt",
        "selection_assist.source.expand": "Show more",
        "selection_assist.source.collapse": "Show less",
        "selection_assist.source.chars": "%lld chars",

        "selection_assist.loading.translate": "Translating selection…",
        "selection_assist.loading.explain": "Analyzing in email context…",

        "selection_assist.section.translation": "Idiomatic Translation",
        "selection_assist.section.context": "Contextual Meaning",
        "selection_assist.section.key_terms": "Key Terms",
        "selection_assist.section.tone_risk": "Tone & Risk Note",
        "selection_assist.section.reply_angle": "Suggested Reply Angle",

        "selection_assist.action.copy_translation": "Copy",
        "selection_assist.action.copied": "Copied",
        "selection_assist.action.copy_bilingual": "Bilingual",
        "selection_assist.action.quote_reply": "Quote & Reply",
        "selection_assist.action.regenerate": "Regenerate",
        "selection_assist.action.retry": "Retry",
        "selection_assist.action.open_ai_settings": "Open AI Settings",

        "selection_assist.not_configured.title": "AI Assistant Not Configured",
        "selection_assist.not_configured.body": "Enable an OpenAI-compatible model in Settings → AI Assistant to unlock instant selection translation and contextual explanation.",
        "selection_assist.error.title": "Unable to Analyze Selection",

        "selection_assist.toast.copied_source": "Copied selected text",
        "selection_assist.toast.copied_translation": "Copied translation",
        "selection_assist.toast.copied_bilingual": "Copied bilingual comparison",
        "selection_assist.toast.no_text": "No text available to translate in this email",

        "selection_assist.copy.original_label": "Original",
        "selection_assist.copy.translation_label": "Translation",
        "selection_assist.reply.quote_prefix": "Regarding:",
        "selection_assist.reply.translation_note": "Translation note:",
    ]

    public static let zhHansTable: [String: String] = [
        "selection_assist.bar.translate": "翻译",
        "selection_assist.bar.explain": "AI 释义",
        "selection_assist.bar.copy": "复制",
        "selection_assist.bar.close": "关闭",
        "selection_assist.bar.accessibility": "划词翻译与释义操作条",

        "selection_assist.mode.translate": "即时翻译",
        "selection_assist.mode.explain": "AI 语境释义",
        "selection_assist.target_lang.menu_title": "目标语言",
        "selection_assist.target_lang.help": "切换目标语言",
        "selection_assist.badge.cached": "缓存",
        "selection_assist.badge.demo": "演示",
        "selection_assist.shortcut.help": "划词翻译或 AI 释义 (⌥⌘L)",

        "selection_assist.source.header": "选中原文",
        "selection_assist.source.expand": "展开",
        "selection_assist.source.collapse": "收起",
        "selection_assist.source.chars": "%lld 字",

        "selection_assist.loading.translate": "正在翻译选中片段…",
        "selection_assist.loading.explain": "正在结合整封邮件语境解析…",

        "selection_assist.section.translation": "地道译文",
        "selection_assist.section.context": "结合邮件语境解读",
        "selection_assist.section.key_terms": "关键术语拆解",
        "selection_assist.section.tone_risk": "语气、承诺与风险提示",
        "selection_assist.section.reply_angle": "回复建议角度",

        "selection_assist.action.copy_translation": "复制译文",
        "selection_assist.action.copied": "已复制",
        "selection_assist.action.copy_bilingual": "复制双语",
        "selection_assist.action.quote_reply": "引用并回复",
        "selection_assist.action.regenerate": "重新生成",
        "selection_assist.action.retry": "重试",
        "selection_assist.action.open_ai_settings": "前往 AI 设置",

        "selection_assist.not_configured.title": "尚未启用 AI 助手",
        "selection_assist.not_configured.body": "在「设置 → AI 助手」配置 OpenAI 兼容接口后，即可使用秒级划词翻译与结合整封邮件的深度语境释义。",
        "selection_assist.error.title": "划词解析失败",

        "selection_assist.toast.copied_source": "已复制选中原文",
        "selection_assist.toast.copied_translation": "已复制译文",
        "selection_assist.toast.copied_bilingual": "已复制双语对照",
        "selection_assist.toast.no_text": "当前邮件没有可解析的正文片段",

        "selection_assist.copy.original_label": "原文",
        "selection_assist.copy.translation_label": "译文",
        "selection_assist.reply.quote_prefix": "关于您提到的这段内容：",
        "selection_assist.reply.translation_note": "参考译文：",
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

    public static func modeTitle(_ mode: SelectionAssistMode, localeCode: String) -> String {
        switch mode {
        case .translate:
            return string("selection_assist.mode.translate", localeCode: localeCode)
        case .explain:
            return string("selection_assist.mode.explain", localeCode: localeCode)
        }
    }
}
