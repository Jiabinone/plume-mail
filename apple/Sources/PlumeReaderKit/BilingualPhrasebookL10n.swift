import Foundation

/// Symmetric EN and ZH-Hans localization dictionary for the Reader AI Bilingual Phrasebook & Idiom Coach Studio.
package enum BilingualPhrasebookL10n {
    package static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    package static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private static let en: [String: String] = [
        "phrasebook.trigger.help": "AI Bilingual Phrasebook & Expression Vault",

        "phrasebook.sheet.title": "AI Bilingual Phrasebook & Idiom Coach",
        "phrasebook.sheet.subtitle": "Mine authentic idioms, decode cultural subtext, and reuse slot templates across replies.",
        "phrasebook.sheet.close": "Done",
        "phrasebook.tab.mine": "Extract from Current Email",
        "phrasebook.tab.vault": "My Expression Vault",
        "phrasebook.lang.explain": "Coach in",

        "phrasebook.action.mine": "Mine Expressions with AI",
        "phrasebook.action.reanalyze": "Re-Analyze",
        "phrasebook.action.mining": "Mining Expressions…",

        "phrasebook.demo.banner": "Demo Mode: Showing curated contextual idiom coaching & isolated sample Expression Vault.",
        "phrasebook.ai_disabled.banner": "Live AI is disabled in Settings. Enable AI to mine custom idioms from any incoming email.",
        "phrasebook.ai_disabled.settings": "AI Settings",
        "phrasebook.error.failed": "Could not extract expressions: %@",
        "phrasebook.error.empty_email": "This email does not contain enough text to mine expressions.",
        "phrasebook.error.ai_disabled": "Enable AI in Settings to analyze live email expressions.",

        "phrasebook.badge.demo": "Demo Coach",
        "phrasebook.badge.ai": "AI Mined",

        "phrasebook.register.all": "All",
        "phrasebook.register.executive": "Executive",
        "phrasebook.register.diplomatic": "Diplomatic",
        "phrasebook.register.negotiation": "Negotiation",
        "phrasebook.register.technical": "Technical",
        "phrasebook.register.warm_follow_up": "Warm Follow-Up",
        "phrasebook.register.legal_caution": "Legal Caution",

        "phrasebook.mine.tone_summary": "Pragmatic Tone Readout",
        "phrasebook.mine.detected_lang": "Source: %@",
        "phrasebook.mine.loading": "Analyzing idiomatic phrasing, diplomatic hedging, and reusable templates…",
        "phrasebook.mine.empty_title": "Ready to Mine Idioms & Subtext",
        "phrasebook.mine.empty_subtitle": "Click \"Mine Expressions with AI\" to extract reusable phrasing, cultural cautions, and fill-in-the-blank templates.",

        "phrasebook.card.translation": "Natural Equivalent",
        "phrasebook.card.nuance_use": "Nuance & When to Use",
        "phrasebook.card.avoid_when": "Caution / Avoid When",
        "phrasebook.card.template": "Reusable Slot Template",
        "phrasebook.card.example": "In-Context Example",
        "phrasebook.card.save": "Save to Vault",
        "phrasebook.card.saved": "Saved",
        "phrasebook.card.copy_expression": "Copy Phrase",
        "phrasebook.card.copy_template": "Copy Template",
        "phrasebook.card.insert_reply": "Insert in Reply",
        "phrasebook.card.use_compose": "Use in Compose",
        "phrasebook.card.remove": "Remove from Vault",
        "phrasebook.card.favorite_add": "Mark as Favorite",
        "phrasebook.card.favorite_remove": "Remove Favorite",

        "phrasebook.vault.search_placeholder": "Search phrases, translations, templates, or nuance…",
        "phrasebook.vault.favorites_only": "Favorites",
        "phrasebook.vault.empty_title": "Your Expression Vault is Empty",
        "phrasebook.vault.empty_subtitle": "Save high-value expressions from any email to build your personal cross-cultural reply phrasebook.",
        "phrasebook.vault.no_match_title": "No Matching Expressions",
        "phrasebook.vault.no_match_subtitle": "Adjust your search query, register filter, or favorites toggle.",
        "phrasebook.vault.clear_filters": "Clear Filters",
        "phrasebook.vault.source_prefix": "From: %@ · %@",

        "phrasebook.export.menu": "Export",
        "phrasebook.export.copy_markdown": "Copy Markdown Study Sheet",
        "phrasebook.export.anki_tsv": "Export Anki TSV…",
        "phrasebook.export.md_title": "Plume Mail Bilingual Expression Study Sheet",
        "phrasebook.export.md_generated": "Exported %d curated expressions",
        "phrasebook.export.md_translation": "Natural Translation",
        "phrasebook.export.md_register": "Register",
        "phrasebook.export.md_nuance": "Cultural Nuance",
        "phrasebook.export.md_usage": "When to Use",
        "phrasebook.export.md_avoid": "Avoid When",
        "phrasebook.export.md_template": "Reusable Template",
        "phrasebook.export.md_example": "Example",
        "phrasebook.export.md_source": "Source Email",

        "phrasebook.toast.saved": "Saved \"%@\" to Expression Vault",
        "phrasebook.toast.copied_expression": "Copied expression to clipboard",
        "phrasebook.toast.copied_template": "Copied reusable template to clipboard",
        "phrasebook.toast.copied_markdown": "Copied Markdown study sheet to clipboard",
        "phrasebook.toast.exported_anki": "Exported Anki TSV deck to %@",
        "phrasebook.toast.export_failed": "Export failed: %@",
        "phrasebook.toast.inserted_reply": "Inserted template into Reply draft",
        "phrasebook.toast.inserted_compose": "Inserted template into new Compose draft",
        "phrasebook.toast.removed": "Removed \"%@\" from Vault",
        "phrasebook.footer.vault_stats": "%d saved · %d starred",
    ]

    private static let zhHans: [String: String] = [
        "phrasebook.trigger.help": "AI 双语地道表达手册与语料收藏室",

        "phrasebook.sheet.title": "AI 双语地道表达手册与跨文化教练",
        "phrasebook.sheet.subtitle": "提炼商务惯用语、解析潜台词与使用禁忌，并一键套用可复用回复模板。",
        "phrasebook.sheet.close": "完成",
        "phrasebook.tab.mine": "从当前邮件提炼",
        "phrasebook.tab.vault": "我的语料收藏库",
        "phrasebook.lang.explain": "解析语言",

        "phrasebook.action.mine": "AI 提炼地道表达",
        "phrasebook.action.reanalyze": "重新提炼",
        "phrasebook.action.mining": "正在提炼地道表达…",

        "phrasebook.demo.banner": "演示模式：已加载情境化双语表达解析与隔离的示例语料库（不改动真实用户数据）。",
        "phrasebook.ai_disabled.banner": "设置中尚未开启实时 AI。开启后可从任意外语邮件自动提炼商务惯用语与潜台词。",
        "phrasebook.ai_disabled.settings": "AI 设置",
        "phrasebook.error.failed": "表达提炼失败：%@",
        "phrasebook.error.empty_email": "当前邮件正文过短，暂无法提炼商务表达。",
        "phrasebook.error.ai_disabled": "请先在设置中开启 AI，以提炼实时邮件表达。",

        "phrasebook.badge.demo": "演示教练",
        "phrasebook.badge.ai": "AI 提炼",

        "phrasebook.register.all": "全部",
        "phrasebook.register.executive": "高管汇报",
        "phrasebook.register.diplomatic": "委婉得体",
        "phrasebook.register.negotiation": "商务谈判",
        "phrasebook.register.technical": "技术协作",
        "phrasebook.register.warm_follow_up": "温和跟进",
        "phrasebook.register.legal_caution": "法务谨慎",

        "phrasebook.mine.tone_summary": "语用与语气诊断",
        "phrasebook.mine.detected_lang": "源语种：%@",
        "phrasebook.mine.loading": "正在分析惯用表达、外交式缓冲语及可复用回复句式…",
        "phrasebook.mine.empty_title": "准备提炼商务地道表达",
        "phrasebook.mine.empty_subtitle": "点击「AI 提炼地道表达」，即可抽取高频句型、文化潜台词与填空模板。",

        "phrasebook.card.translation": "地道对应译法",
        "phrasebook.card.nuance_use": "潜台词与适用场景",
        "phrasebook.card.avoid_when": "禁忌与慎用提醒",
        "phrasebook.card.template": "可复用填空模板",
        "phrasebook.card.example": "上下文例句",
        "phrasebook.card.save": "存入语料库",
        "phrasebook.card.saved": "已收藏",
        "phrasebook.card.copy_expression": "复制原句",
        "phrasebook.card.copy_template": "复制模板",
        "phrasebook.card.insert_reply": "插入回复",
        "phrasebook.card.use_compose": "用于写信",
        "phrasebook.card.remove": "移出语料库",
        "phrasebook.card.favorite_add": "设为星标",
        "phrasebook.card.favorite_remove": "取消星标",

        "phrasebook.vault.search_placeholder": "搜索表达、译法、填空模板或潜台词…",
        "phrasebook.vault.favorites_only": "仅看星标",
        "phrasebook.vault.empty_title": "语料收藏库暂为空",
        "phrasebook.vault.empty_subtitle": "将邮件中提炼出的高价值商务表达收藏至此，随时检索并插入回复。",
        "phrasebook.vault.no_match_title": "暂无匹配的收藏语料",
        "phrasebook.vault.no_match_subtitle": "请调整搜索关键词、语域筛选或星标开关。",
        "phrasebook.vault.clear_filters": "清除筛选",
        "phrasebook.vault.source_prefix": "来源：%@ · %@",

        "phrasebook.export.menu": "导出语料",
        "phrasebook.export.copy_markdown": "复制 Markdown 学习笔记",
        "phrasebook.export.anki_tsv": "导出 Anki TSV 闪卡…",
        "phrasebook.export.md_title": "Plume Mail 双语商务表达学习手册",
        "phrasebook.export.md_generated": "共导出 %d 条精选商务表达",
        "phrasebook.export.md_translation": "地道译法",
        "phrasebook.export.md_register": "适用语域",
        "phrasebook.export.md_nuance": "跨文化潜台词",
        "phrasebook.export.md_usage": "何时使用",
        "phrasebook.export.md_avoid": "慎用提醒",
        "phrasebook.export.md_template": "可复用模板",
        "phrasebook.export.md_example": "例句对照",
        "phrasebook.export.md_source": "来源邮件",

        "phrasebook.toast.saved": "已将「%@」收入语料库",
        "phrasebook.toast.copied_expression": "已复制原表达至剪贴板",
        "phrasebook.toast.copied_template": "已复制填空模板至剪贴板",
        "phrasebook.toast.copied_markdown": "已复制 Markdown 学习笔记至剪贴板",
        "phrasebook.toast.exported_anki": "已导出 Anki TSV 闪卡至 %@",
        "phrasebook.toast.export_failed": "导出失败：%@",
        "phrasebook.toast.inserted_reply": "已将模板插入回复草稿",
        "phrasebook.toast.inserted_compose": "已将模板写入新邮件草稿",
        "phrasebook.toast.removed": "已将「%@」移出语料库",
        "phrasebook.footer.vault_stats": "已藏 %d 条 · 星标 %d 条",
    ]
}
