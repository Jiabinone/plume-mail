import Foundation

/// Self-contained English and Simplified Chinese localization dictionary for
/// Newsletter Feed AI Bilingual Reader & Cross-Issue Digest Studio.
public enum NewsletterAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "nl_ai.action.ai_brief": "AI Brief",
        "nl_ai.action.bilingual_read": "Bilingual Read",
        "nl_ai.action.cross_digest": "AI Digest Studio",
        "nl_ai.action.copy_markdown": "Copy Markdown",
        "nl_ai.action.copied": "Copied",
        "nl_ai.action.regenerate": "Regenerate",
        "nl_ai.action.recompile": "Recompile",
        "nl_ai.action.collapse": "Collapse",
        "nl_ai.action.close": "Close",
        "nl_ai.action.open_ai_settings": "Configure AI Settings",
        "nl_ai.action.retry": "Retry",
        "nl_ai.action.open_reader": "Open in Reader",
        "nl_ai.action.mark_read": "Mark Read",
        "nl_ai.action.marked_read": "Read",

        "nl_ai.mode.bilingual": "Bilingual",
        "nl_ai.mode.translation_only": "Translation",
        "nl_ai.mode.original_only": "Original",

        "nl_ai.brief.title": "AI Issue Brief",
        "nl_ai.brief.tldr_label": "TL;DR",
        "nl_ai.brief.takeaways_label": "Key Takeaways",
        "nl_ai.brief.saved_minutes": "~%lld min saved",

        "nl_ai.bilingual.title": "Bilingual Deep Read",
        "nl_ai.bilingual.target_lang": "Target: %@",
        "nl_ai.bilingual.glossary_badge": "%lld glossary terms",
        "nl_ai.bilingual.truncated_note": "Long newsletter trimmed to first %lld paragraphs for crisp reading.",
        "nl_ai.bilingual.empty": "No readable body paragraphs found in this newsletter.",

        "nl_ai.badge.cached": "Cached",
        "nl_ai.badge.live": "Live AI",
        "nl_ai.badge.demo": "Demo",
        "nl_ai.badge.latency_ms": "%lld ms",
        "nl_ai.badge.source_lang": "Source: %@",

        "nl_ai.loading.brief": "Distilling key takeaways…",
        "nl_ai.loading.bilingual": "Translating paragraphs…",
        "nl_ai.loading.digest": "Compiling cross-issue bilingual digest…",

        "nl_ai.setup.title": "Enable AI for live bilingual reading",
        "nl_ai.setup.subtitle": "Configure your Responses / OpenAI-compatible API key in AI Settings, or launch with --demo to preview.",
        "nl_ai.error.generic": "Could not complete AI request: %@",

        "nl_ai.digest.sheet.title": "AI Cross-Issue Digest Studio",
        "nl_ai.digest.sheet.subtitle": "Synthesize visible newsletters into a themed bilingual magazine briefing",
        "nl_ai.digest.stats.issues": "%lld issues analyzed",
        "nl_ai.digest.stats.themes": "%lld themes",
        "nl_ai.digest.must_read": "Must-Read Highlights",
        "nl_ai.digest.badge.cached": "Cached",
        "nl_ai.digest.empty.title": "No newsletters available to compile",
        "nl_ai.digest.empty.subtitle": "Adjust your feed filters or refresh to load issues.",

        "nl_ai.toast.copied_brief": "Copied AI brief Markdown",
        "nl_ai.toast.copied_digest": "Copied cross-issue digest Markdown",

        "nl_ai.md.brief_header": "AI Issue Brief",
        "nl_ai.md.source": "Source",
        "nl_ai.md.saved_time": "Estimated time saved",
        "nl_ai.md.digest_title": "Cross-Issue Bilingual Digest",
        "nl_ai.md.digest_meta": "Analyzed %lld issues · Target: %@",
        "nl_ai.md.why_it_matters": "Why it matters",
    ]

    public static let zhHansTable: [String: String] = [
        "nl_ai.action.ai_brief": "AI 要点",
        "nl_ai.action.bilingual_read": "双语精读",
        "nl_ai.action.cross_digest": "AI 双语编译",
        "nl_ai.action.copy_markdown": "复制 Markdown",
        "nl_ai.action.copied": "已复制",
        "nl_ai.action.regenerate": "重新生成",
        "nl_ai.action.recompile": "重新编译",
        "nl_ai.action.collapse": "收起",
        "nl_ai.action.close": "关闭",
        "nl_ai.action.open_ai_settings": "前往配置 AI",
        "nl_ai.action.retry": "重试",
        "nl_ai.action.open_reader": "在阅读器打开",
        "nl_ai.action.mark_read": "标为已读",
        "nl_ai.action.marked_read": "已读",

        "nl_ai.mode.bilingual": "双语对照",
        "nl_ai.mode.translation_only": "仅译文",
        "nl_ai.mode.original_only": "仅原文",

        "nl_ai.brief.title": "AI 单期要点",
        "nl_ai.brief.tldr_label": "核心摘要",
        "nl_ai.brief.takeaways_label": "关键洞见",
        "nl_ai.brief.saved_minutes": "省时约 %lld 分钟",

        "nl_ai.bilingual.title": "段落双语精读",
        "nl_ai.bilingual.target_lang": "目标语言：%@",
        "nl_ai.bilingual.glossary_badge": "术语库命中 %lld 条",
        "nl_ai.bilingual.truncated_note": "长文已智能截取前 %lld 段以保持清晰阅读体验。",
        "nl_ai.bilingual.empty": "当前通讯暂无可切分的正文段落。",

        "nl_ai.badge.cached": "缓存命中",
        "nl_ai.badge.live": "实时 AI",
        "nl_ai.badge.demo": "演示",
        "nl_ai.badge.latency_ms": "%lld ms",
        "nl_ai.badge.source_lang": "原文：%@",

        "nl_ai.loading.brief": "正在提炼核心要点…",
        "nl_ai.loading.bilingual": "正在逐段双语精译…",
        "nl_ai.loading.digest": "正在跨刊编译双语杂志简报…",

        "nl_ai.setup.title": "开启 AI 服务即可使用实时双语精读",
        "nl_ai.setup.subtitle": "请在「设置 → AI」配置模型与 API Key，或使用 --demo 演示模式体验。",
        "nl_ai.error.generic": "AI 请求未完成：%@",

        "nl_ai.digest.sheet.title": "AI 跨刊双语杂志编译工作室",
        "nl_ai.digest.sheet.subtitle": "将当前可见订阅通讯按主题编译为双语精选简报",
        "nl_ai.digest.stats.issues": "已分析 %lld 期通讯",
        "nl_ai.digest.stats.themes": "%lld 个主题",
        "nl_ai.digest.must_read": "必读亮点",
        "nl_ai.digest.badge.cached": "缓存命中",
        "nl_ai.digest.empty.title": "暂无可供编译的订阅通讯",
        "nl_ai.digest.empty.subtitle": "请调整阅读流筛选条件或刷新列表后重试。",

        "nl_ai.toast.copied_brief": "已复制 AI 要点 Markdown",
        "nl_ai.toast.copied_digest": "已复制跨刊简报 Markdown",

        "nl_ai.md.brief_header": "AI 通讯精读要点",
        "nl_ai.md.source": "来源",
        "nl_ai.md.saved_time": "预计节省阅读时间",
        "nl_ai.md.digest_title": "AI 跨刊双语杂志简报",
        "nl_ai.md.digest_meta": "共编译 %lld 期通讯 · 目标语言：%@",
        "nl_ai.md.why_it_matters": "推荐理由",
    ]

    public static var allKeys: [String] {
        Array(enTable.keys).sorted()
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
}
