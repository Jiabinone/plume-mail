import Foundation

/// Symmetric EN and ZH-Hans localization table for the Reader AI Bilingual Jargon,
/// Acronym & Domain Term Decoder Studio.
package enum BilingualJargonDecoderL10n {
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
        "jargon.trigger.help": "Bilingual Jargon & Acronym Decoder Studio",
        "jargon.trigger.detected_count": "Jargon & Acronym Decoder (%d domain terms detected)",

        "jargon.sheet.title": "Bilingual Jargon & Acronym Decoder",
        "jargon.sheet.subtitle": "Decode domain abbreviations, regulatory codes, and trade jargon in context — and lock terms into your Glossary.",
        "jargon.sheet.close": "Done",
        "jargon.lang.output": "Explain in",

        "jargon.action.run_ai": "Run Deep AI Decode",
        "jargon.action.refresh_ai": "Refresh AI Decode",
        "jargon.action.running_ai": "Decoding Terms…",
        "jargon.action.lock_all": "Lock All Unlocked",
        "jargon.action.copy_cheat_sheet": "Copy Cheat-Sheet",
        "jargon.action.lock_term": "Lock to Glossary",
        "jargon.action.locked_term": "Locked in Glossary",
        "jargon.action.select_clarify": "Ask to Clarify",
        "jargon.action.selected_clarify": "Selected to Clarify",
        "jargon.action.copy_note": "Copy Note",
        "jargon.action.draft_clarification": "Draft Clarification Reply",

        "jargon.badge.ai": "AI Decoded",
        "jargon.badge.local": "Local Pre-Scan",
        "jargon.badge.demo": "Demo Preview",
        "jargon.meta.source_lang": "Source: %@",
        "jargon.meta.glossary_locked": "%d locked",

        "jargon.kpi.total_terms": "Detected Terms",
        "jargon.kpi.ambiguous_alerts": "Ambiguity Alerts",
        "jargon.kpi.locked_glossary": "Locked in Glossary",
        "jargon.kpi.mode": "Decode Mode",

        "jargon.domain.all": "All",
        "jargon.domain.legal": "Legal & Privacy",
        "jargon.domain.finance": "Finance & SaaS",
        "jargon.domain.engineering": "Tech & Security",
        "jargon.domain.logistics": "Trade & Logistics",
        "jargon.domain.business": "Business Ops",
        "jargon.domain.regional": "Regional Jargon",

        "jargon.complexity.ambiguous": "Ambiguous",
        "jargon.complexity.specialist": "Specialist",
        "jargon.complexity.standard": "Standard",

        "jargon.search.placeholder": "Search terms, expansions, or explanations…",

        "jargon.card.occurrence_count": "%d× in email",
        "jargon.card.plain_explanation": "Plain-Language Meaning",
        "jargon.card.contextual_implication": "What It Means in This Email",
        "jargon.card.disambiguation": "Disambiguation Alert",
        "jargon.card.glossary_rule": "Glossary Target",
        "jargon.card.preserve_original": "Keep original term verbatim",
        "jargon.card.clarify_question": "Suggested Clarification Question",
        "jargon.card.ai_badge": "AI Context",
        "jargon.card.local_badge": "Local Match",

        "jargon.clarify.tray_title": "Clarification Reply Queue",
        "jargon.clarify.selected_count": "%d terms selected for sender clarification",
        "jargon.clarify.clear_selection": "Clear",
        "jargon.clarify.target_preview": "Sender Language Draft",
        "jargon.clarify.native_preview": "Native Reference",

        "jargon.demo.banner": "Demo Preview: Showing curated cross-border enterprise terms (SOC 2 Type II, DPA, PO, FOB Shenzhen, Net 45, SLA 99.95%) with live Glossary locking.",
        "jargon.ai_disabled.banner": "Live AI is disabled in Settings. Showing instant local dictionary scan — enable AI for full email-contextual disambiguation.",
        "jargon.ai_disabled.settings": "AI Settings",
        "jargon.error.ai_failed": "AI decode fell back to local scan: %@",
        "jargon.error.empty_email": "This email has too little text to scan for domain terms.",

        "jargon.loading.title": "Decoding Acronyms & Domain Jargon…",
        "jargon.loading.subtitle": "Resolving ambiguous abbreviations against this email's context and your Translation Glossary.",
        "jargon.empty.title": "No Domain Jargon Detected",
        "jargon.empty.subtitle": "This email uses plain language without specialized acronyms or trade codes. You can still run Deep AI Decode to double-check.",
        "jargon.empty_filter.title": "No Matching Terms",
        "jargon.empty_filter.subtitle": "Try switching the domain filter to All or clearing your search query.",

        "jargon.toast.locked_one": "Locked \"%@\" into Translation Glossary",
        "jargon.toast.locked_all": "Locked %d new terms into Translation Glossary",
        "jargon.toast.already_all_locked": "All detected terms are already locked in your Glossary",
        "jargon.toast.copied_note": "Copied term explanation to clipboard",
        "jargon.toast.copied_cheatsheet": "Copied bilingual Markdown cheat-sheet to clipboard",
        "jargon.toast.opened_compose": "Pre-filled polite clarification questions in Compose",

        "jargon.footer.glossary_active": "%d active rules in Translation Glossary",
        "jargon.footer.generated_at": "Updated %@",
    ]

    private static let zhHans: [String: String] = [
        "jargon.trigger.help": "专业术语、缩写与行业黑话双语解码工作室",
        "jargon.trigger.detected_count": "术语与缩写双语解码（检测到 %d 个专业词条）",

        "jargon.sheet.title": "专业术语与行业黑话双语解码工作室",
        "jargon.sheet.subtitle": "结合来信上下文精准消歧缩写与合规代号，并支持一键锁定至全局翻译词库或礼貌反问发件人。",
        "jargon.sheet.close": "完成",
        "jargon.lang.output": "解释语言",

        "jargon.action.run_ai": "AI 上下文深度解码",
        "jargon.action.refresh_ai": "重新 AI 解码",
        "jargon.action.running_ai": "正在解码术语…",
        "jargon.action.lock_all": "一键锁定全部未锁词条",
        "jargon.action.copy_cheat_sheet": "复制双语速查表",
        "jargon.action.lock_term": "锁定至词库",
        "jargon.action.locked_term": "已锁入词库",
        "jargon.action.select_clarify": "加入反问清单",
        "jargon.action.selected_clarify": "已选入反问",
        "jargon.action.copy_note": "复制释义",
        "jargon.action.draft_clarification": "一键生成澄清回复",

        "jargon.badge.ai": "AI 上下文精解",
        "jargon.badge.local": "本地秒扫预检",
        "jargon.badge.demo": "演示模式精解",
        "jargon.meta.source_lang": "来信语种：%@",
        "jargon.meta.glossary_locked": "已锁定 %d 条",

        "jargon.kpi.total_terms": "识别术语数",
        "jargon.kpi.ambiguous_alerts": "多义词消歧预警",
        "jargon.kpi.locked_glossary": "词库已锁定",
        "jargon.kpi.mode": "当前解码模式",

        "jargon.domain.all": "全部",
        "jargon.domain.legal": "法务合规",
        "jargon.domain.finance": "财务与 SaaS",
        "jargon.domain.engineering": "技术与安全",
        "jargon.domain.logistics": "外贸与物流",
        "jargon.domain.business": "商务运营",
        "jargon.domain.regional": "区域专有黑话",

        "jargon.complexity.ambiguous": "易混淆多义词",
        "jargon.complexity.specialist": "高门槛专词",
        "jargon.complexity.standard": "常见简写",

        "jargon.search.placeholder": "搜索术语缩写、全称或双语释义…",

        "jargon.card.occurrence_count": "正文出现 %d 次",
        "jargon.card.plain_explanation": "大白话释义",
        "jargon.card.contextual_implication": "在本邮件中的实际含义与影响",
        "jargon.card.disambiguation": "多义词消歧提醒",
        "jargon.card.glossary_rule": "建议词库译法",
        "jargon.card.preserve_original": "保留英文原词不强制翻译",
        "jargon.card.clarify_question": "建议向对方确认的话术",
        "jargon.card.ai_badge": "AI 精解",
        "jargon.card.local_badge": "本地匹配",

        "jargon.clarify.tray_title": "礼貌澄清反问队列",
        "jargon.clarify.selected_count": "已选 %d 条待向发件人确认的术语",
        "jargon.clarify.clear_selection": "清空",
        "jargon.clarify.target_preview": "对方语言礼貌反问草稿",
        "jargon.clarify.native_preview": "中文回译对照",

        "jargon.demo.banner": "演示模式：已加载典型跨境企业邮件术语精解（SOC 2 Type II、DPA、PO、FOB Shenzhen、Net 45、SLA 99.95%），支持词库快锁与澄清回复。",
        "jargon.ai_disabled.banner": "设置中尚未开启实时 AI，当前展示毫秒级本地词典预检；开启 AI 可结合来信上下文消歧并生成定制反问话术。",
        "jargon.ai_disabled.settings": "AI 设置",
        "jargon.error.ai_failed": "AI 深度解码失败，已降级为本地预检：%@",
        "jargon.error.empty_email": "当前邮件文本过短，暂未扫描到专业术语或缩写。",

        "jargon.loading.title": "正在结合来信语境解码术语与黑话…",
        "jargon.loading.subtitle": "正在识别缩写全称、排查多义词歧义、对齐您的翻译词库并生成澄清话术。",
        "jargon.empty.title": "暂未发现高门槛术语或缩写",
        "jargon.empty.subtitle": "这封邮件用词较为通俗；您仍可点击右上角运行 AI 深度解码复核隐性行业表达。",
        "jargon.empty_filter.title": "没有匹配的术语词条",
        "jargon.empty_filter.subtitle": "请尝试切换领域筛选为「全部」或清空搜索关键词。",

        "jargon.toast.locked_one": "已将「%@」锁定至翻译术语词库",
        "jargon.toast.locked_all": "已批量锁定 %d 条新术语至翻译词库",
        "jargon.toast.already_all_locked": "当前识别到的术语已全部锁定在词库中",
        "jargon.toast.copied_note": "已复制该术语的双语释义卡片",
        "jargon.toast.copied_cheatsheet": "已复制 Markdown 双语术语速查表",
        "jargon.toast.opened_compose": "已在写信窗口预填礼貌澄清反问草稿",

        "jargon.footer.glossary_active": "全局翻译词库当前已启用 %d 条规则",
        "jargon.footer.generated_at": "更新于 %@",
    ]
}
