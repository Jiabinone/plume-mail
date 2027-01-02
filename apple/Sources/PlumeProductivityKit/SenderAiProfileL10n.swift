import Foundation

/// Bilingual localization dictionary for Sender AI Relationship Brief
/// and Per-Sender Language/Tone Profile Studio (EN / ZH-Hans 100% key parity).
public enum SenderAiProfileL10n: Sendable {
    public static func resolvedLocaleCode(from raw: String) -> String {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower.hasPrefix("zh") {
            return "zh-Hans"
        }
        return "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        if resolved == "zh-Hans", let value = zhHans[key] {
            return value
        }
        return en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: resolvedLocaleCode(from: localeCode)), arguments: args)
    }

    private static let en: [String: String] = [
        // Tone preferences
        "tone.inherit": "Follow Global",
        "tone.inherit.desc": "Use workspace default translation tone",
        "tone.natural": "Natural & Idiomatic",
        "tone.natural.desc": "Warm, fluent phrasing in target language",
        "tone.business_formal": "Business Formal",
        "tone.business_formal.desc": "Polished honorifics & executive client register",
        "tone.concise_executive": "Concise Executive",
        "tone.concise_executive.desc": "Crisp decision-focused & high-signal brevity",
        "tone.technical_literal": "Technical & Literal",
        "tone.technical_literal.desc": "Preserve API terms, specs & exact wording",

        // Output language picker options
        "output_lang.auto": "Auto",
        "output_lang.zh_hans": "简体中文",
        "output_lang.en": "English",
        "output_lang.ja": "日本語",

        // Language picker common options
        "lang.follow_global": "Follow Global",
        "lang.auto_match": "Auto Match Sender",

        // AI Brief Card
        "brief.card.title": "AI Relationship Brief",
        "brief.card.subtitle": "Distill collaboration topics, open commitments, communication cadence, and reply strategy from recent history.",
        "brief.card.history_count": "%d recent messages indexed",
        "brief.card.history_empty": "No local email history cached yet",
        "brief.card.generate": "Generate AI Brief",
        "brief.card.generating": "Analyzing sender history…",
        "brief.card.refresh": "Refresh",
        "brief.card.ai_disabled": "Enable AI in Settings to synthesize live relationship briefs across threads.",
        "brief.card.open_ai_settings": "AI Settings",
        "brief.card.badge.demo": "Demo",
        "brief.card.badge.cached": "Cached",
        "brief.card.badge.live": "Live AI",
        "brief.card.latency_ms": "%d ms",
        "brief.card.messages_analyzed": "%d msgs",

        // Brief Sections
        "brief.section.topics": "Active Topics",
        "brief.section.commitments": "Open Commitments",
        "brief.section.etiquette": "Style & Cultural Etiquette",
        "brief.section.next_step": "Recommended Next Step",
        "brief.commitment.them": "Their Commit",
        "brief.commitment.me": "My Action",
        "brief.meta.detected_lang": "Detected: %@",
        "brief.meta.suggested_reply": "Reply in %@",

        // Brief Actions
        "brief.action.adopt": "Adopt Language Strategy",
        "brief.action.adopted": "Strategy Adopted",
        "brief.action.reply": "Reply with Strategy",
        "brief.action.copy": "Copy Brief",
        "brief.action.copied": "Copied",
        "brief.action.retry": "Retry",

        // Brief Errors & Toasts
        "brief.error.no_anchor": "No email from this sender is loaded yet to anchor AI analysis.",
        "brief.error.generic": "Brief generation failed: %@",
        "brief.toast.adopted": "Saved sender language & etiquette profile",
        "brief.toast.copied": "Copied AI relationship brief",
        "brief.toast.reply_ready": "Prepared reply with sender strategy",
        "brief.toast.reply_unavailable": "Open or load a message from this sender first",

        // Strategy Card
        "strategy.card.title": "Language & Tone Strategy",
        "strategy.badge.customized": "Customized",
        "strategy.badge.global": "Global Default",
        "strategy.summary.global": "Using workspace defaults · Click to customize",
        "strategy.field.translate_target": "Reading Translation Target",
        "strategy.field.tone": "Translation & Reply Tone",
        "strategy.field.reply_lang": "Default Reply Language",
        "strategy.field.auto_translate": "Auto-translate foreign emails from sender",
        "strategy.field.etiquette_note": "Cultural Etiquette & Style Memo",
        "strategy.field.etiquette_placeholder": "e.g. Start with appreciation; avoid blunt refusals…",
        "strategy.action.apply_translate": "Translate Current Email",
        "strategy.action.apply_translate_help": "Apply this tone and target language to the currently open message from this sender",
        "strategy.action.reset": "Reset Default",
        "strategy.toast.applied_translate": "Applied sender strategy to translation",
        "strategy.toast.reset": "Reset sender language profile to global default",
        "strategy.hint.select_sender_email": "Open an email from this sender in the reader to translate with this profile.",

        // Markdown Export Headings
        "export.heading": "AI Relationship Brief",
        "export.role": "Role",
        "export.summary": "Executive Summary",
        "export.topics": "Active Topics",
        "export.commitments": "Open Commitments",
        "export.style": "Communication Style",
        "export.etiquette": "Cultural Etiquette",
        "export.next_step": "Recommended Next Step",
        "export.suggested_strategy": "Suggested Strategy",
    ]

    private static let zhHans: [String: String] = [
        // Tone preferences
        "tone.inherit": "跟随全局",
        "tone.inherit.desc": "沿用工作区默认翻译语气",
        "tone.natural": "自然流畅",
        "tone.natural.desc": "地道自然的母语级沟通表达",
        "tone.business_formal": "商务正式",
        "tone.business_formal.desc": "得体敬语与正式客户沟通口径",
        "tone.concise_executive": "高管精炼",
        "tone.concise_executive.desc": "结论前置、高密度决策导向表达",
        "tone.technical_literal": "技术直译",
        "tone.technical_literal.desc": "精准保留接口术语与技术原意",

        // Output language picker options
        "output_lang.auto": "自动",
        "output_lang.zh_hans": "简体中文",
        "output_lang.en": "English",
        "output_lang.ja": "日本語",

        // Language picker common options
        "lang.follow_global": "跟随全局设置",
        "lang.auto_match": "自动匹配对方语种",

        // AI Brief Card
        "brief.card.title": "AI 关系与承诺简报",
        "brief.card.subtitle": "基于近期往来提炼合作议题、双方未决承诺、沟通习惯与得体回复策略。",
        "brief.card.history_count": "已聚合 %d 封近期往来",
        "brief.card.history_empty": "暂未发现本地往来邮件缓存",
        "brief.card.generate": "生成 AI 简报",
        "brief.card.generating": "正在分析历史往来…",
        "brief.card.refresh": "刷新",
        "brief.card.ai_disabled": "请在设置中启用 AI 以生成跨线程关系洞察简报。",
        "brief.card.open_ai_settings": "AI 设置",
        "brief.card.badge.demo": "演示",
        "brief.card.badge.cached": "已缓存",
        "brief.card.badge.live": "实时 AI",
        "brief.card.latency_ms": "%d ms",
        "brief.card.messages_analyzed": "分析 %d 封",

        // Brief Sections
        "brief.section.topics": "核心合作议题",
        "brief.section.commitments": "双方未决承诺",
        "brief.section.etiquette": "沟通风格与文化礼仪",
        "brief.section.next_step": "建议下一步",
        "brief.commitment.them": "对方承诺",
        "brief.commitment.me": "我方待办",
        "brief.meta.detected_lang": "识别语种：%@",
        "brief.meta.suggested_reply": "建议回复：%@",

        // Brief Actions
        "brief.action.adopt": "采纳语言与礼仪策略",
        "brief.action.adopted": "已采纳策略",
        "brief.action.reply": "按策略回复",
        "brief.action.copy": "复制简报",
        "brief.action.copied": "已复制",
        "brief.action.retry": "重试",

        // Brief Errors & Toasts
        "brief.error.no_anchor": "暂无该发件人的已加载邮件，无法发起 AI 关系分析。",
        "brief.error.generic": "生成简报失败：%@",
        "brief.toast.adopted": "已写入该发件人的跨语言与礼仪策略",
        "brief.toast.copied": "已复制 AI 关系简报",
        "brief.toast.reply_ready": "已按发件人策略准备回复草稿",
        "brief.toast.reply_unavailable": "请先加载或选中该发件人的邮件",

        // Strategy Card
        "strategy.card.title": "专属跨语言与语气策略",
        "strategy.badge.customized": "已定制",
        "strategy.badge.global": "跟随全局",
        "strategy.summary.global": "当前跟随全局设置 · 点击展开专属配置",
        "strategy.field.translate_target": "阅读翻译目标语",
        "strategy.field.tone": "翻译与回复语气",
        "strategy.field.reply_lang": "默认回复语言",
        "strategy.field.auto_translate": "自动翻译该发件人外文邮件",
        "strategy.field.etiquette_note": "文化礼仪与沟通备忘",
        "strategy.field.etiquette_placeholder": "例如：日系客户，先致谢再陈述方案，避免生硬否决…",
        "strategy.action.apply_translate": "按此策略翻译当前邮件",
        "strategy.action.apply_translate_help": "将当前配置的语气与目标语应用到正在阅读的该发件人邮件",
        "strategy.action.reset": "重置默认",
        "strategy.toast.applied_translate": "已按发件人专属策略触发翻译",
        "strategy.toast.reset": "已重置为全局默认跨语言策略",
        "strategy.hint.select_sender_email": "在阅读区选中该发件人的邮件即可一键按策略翻译。",

        // Markdown Export Headings
        "export.heading": "AI 关系洞察简报",
        "export.role": "关系角色",
        "export.summary": "核心摘要",
        "export.topics": "活跃议题",
        "export.commitments": "双方未决承诺",
        "export.style": "沟通风格",
        "export.etiquette": "文化礼仪建议",
        "export.next_step": "建议下一步",
        "export.suggested_strategy": "推荐策略",
    ]
}
