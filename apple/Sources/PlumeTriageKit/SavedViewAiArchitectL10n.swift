import Foundation

/// Self-contained English and Simplified Chinese localization table for the
/// AI Natural-Language Smart View Architect & Bilingual Query Explainer Studio.
public enum SavedViewAiArchitectL10n: Sendable {
    public static let enTable: [String: String] = [
        // Header & card chrome
        "saved_view_ai.header.toggle": "AI Architect",
        "saved_view_ai.header.toggle_help": "Describe a smart view in plain language and compile Search 2.0 rules",
        "saved_view_ai.header.undo": "Undo AI",
        "saved_view_ai.header.undo_help": "Restore the view fields from before AI was applied",
        "saved_view_ai.card.title": "AI Smart View Architect",
        "saved_view_ai.card.subtitle": "Describe what to track in English or Chinese — compiles Search 2.0 operators and multilingual synonyms.",
        "saved_view_ai.card.badge_live": "Live AI",
        "saved_view_ai.card.badge_demo": "Demo Mode",
        "saved_view_ai.card.badge_local": "Local Smart",
        "saved_view_ai.card.badge_cached": "Cached",

        // Prompt input & controls
        "saved_view_ai.prompt.placeholder": "e.g. Unread VIP contracts with attachments from the last 30 days",
        "saved_view_ai.prompt.generate": "Compile View",
        "saved_view_ai.prompt.generating": "Compiling...",
        "saved_view_ai.prompt.xlang_toggle": "Include Cross-Language Synonyms (a|b|c)",
        "saved_view_ai.prompt.xlang_hint": "Auto-expands keywords across EN / ZH / JA with OR groups.",
        "saved_view_ai.reextract.button": "Re-extract Synonyms",
        "saved_view_ai.reextract.help": "Extract cross-language synonyms for the current query keyword and update OR-group terms",
        "saved_view_ai.reextract.detected_keyword": "Query keyword: “%@”",
        "saved_view_ai.reextract.summary": "Extracted cross-language synonyms for “%@”.",
        "saved_view_ai.reextract.no_synonyms": "No cross-language synonyms found for “%@”.",
        "saved_view_ai.starters.title": "Try a Cross-Language Idea",

        // Starter ideas
        "saved_view_ai.starter.invoices.title": "Cross-Border Invoices",
        "saved_view_ai.starter.invoices.prompt": "Invoices and receipts with attachments from the last 30 days",
        "saved_view_ai.starter.contracts.title": "Unread VIP Contracts",
        "saved_view_ai.starter.contracts.prompt": "Unread VIP contract agreements with attachments in the last 30 days",
        "saved_view_ai.starter.travel.title": "Travel & Shipments",
        "saved_view_ai.starter.travel.prompt": "Flight itineraries and delivery tracking updates from the last 14 days",
        "saved_view_ai.starter.security.title": "Security & Alerts",
        "saved_view_ai.starter.security.prompt": "Unread security alerts and verification notices from the last 7 days",

        // Proposal preview
        "saved_view_ai.proposal.title": "Suggested Smart View",
        "saved_view_ai.proposal.synonyms_title": "Cross-Language Synonyms (click to include/exclude)",
        "saved_view_ai.proposal.query_label": "Compiled Query",
        "saved_view_ai.proposal.apply": "Apply to View",
        "saved_view_ai.proposal.applied": "Applied",

        // AI-disabled / error notices
        "saved_view_ai.ai_disabled.hint": "Cloud AI parsing is off — using instant local rules + 24-cluster lexicon.",
        "saved_view_ai.ai_disabled.open_settings": "Enable AI",
        "saved_view_ai.error.empty_prompt": "Describe the emails you want this smart view to collect first.",
        "saved_view_ai.error.fallback_notice": "Live AI unavailable — compiled locally with bilingual rules.",

        // Heuristic explanation summaries
        "saved_view_ai.compile.summary_live": "Compiled via AI Search Parser with multilingual keyword recall.",
        "saved_view_ai.compile.summary_local": "Compiled locally from natural language with cross-language synonyms.",
        "saved_view_ai.default_name.generic": "Smart Lens",
        "saved_view_ai.default_name.unread_prefix": "Unread %@",
        "saved_view_ai.default_name.vip_prefix": "VIP %@",
        "saved_view_ai.default_name.attachments": "Files & Attachments",
        "saved_view_ai.default_name.updates": "Updates & Receipts",
        "saved_view_ai.default_name.newsletters": "Digests & Newsletters",

        // Plain-language query explainer
        "saved_view_ai.explainer.title": "Plain-Language Query Explainer",
        "saved_view_ai.explainer.summary_all_match": "Shows messages matching all %lld active rules below:",
        "saved_view_ai.explainer.summary_single": "Shows messages matching this rule:",
        "saved_view_ai.explainer.bullet.from": "Sender matches \"%@\"",
        "saved_view_ai.explainer.bullet.to": "Recipient matches \"%@\"",
        "saved_view_ai.explainer.bullet.has_attachment": "Must include at least one attachment",
        "saved_view_ai.explainer.bullet.unread": "Only unread messages",
        "saved_view_ai.explainer.bullet.read": "Only already-read messages",
        "saved_view_ai.explainer.bullet.starred": "Must be starred",
        "saved_view_ai.explainer.bullet.vip": "From VIP senders only",
        "saved_view_ai.explainer.bullet.pinned": "Pinned messages only",
        "saved_view_ai.explainer.bullet.muted": "Muted threads only",
        "saved_view_ai.explainer.bullet.category": "In category: %@",
        "saved_view_ai.explainer.bullet.label": "Tagged with label \"%@\"",
        "saved_view_ai.explainer.bullet.after": "Received on or after %@",
        "saved_view_ai.explainer.bullet.before": "Received on or before %@",
        "saved_view_ai.explainer.bullet.account": "Scoped to account \"%@\"",
        "saved_view_ai.explainer.bullet.or_group": "Matches any multilingual synonym: %@",
        "saved_view_ai.explainer.bullet.keyword": "Contains keyword \"%@\"",

        // Zero-match diagnostic & broaden CTA
        "saved_view_ai.broaden.remove_after": "No local matches — try removing the date cutoff (after:%@) to search older mail.",
        "saved_view_ai.broaden.remove_unread": "No local matches — try including already-read messages as well.",
        "saved_view_ai.broaden.remove_vip": "No local matches — try including non-VIP senders too.",
        "saved_view_ai.broaden.remove_category": "No local matches — try searching across all inbox categories.",
        "saved_view_ai.broaden.remove_attachment": "No local matches — try removing the attachment requirement.",
        "saved_view_ai.broaden.trim_keywords": "No local matches — try keeping only the primary keyword.",
        "saved_view_ai.broaden.cta": "Broaden Filter",
    ]

    public static let zhHansTable: [String: String] = [
        // Header & card chrome
        "saved_view_ai.header.toggle": "AI 架构师",
        "saved_view_ai.header.toggle_help": "用自然语言描述目标邮件，自动编译 Search 2.0 规则与跨语言同义词",
        "saved_view_ai.header.undo": "撤销 AI",
        "saved_view_ai.header.undo_help": "恢复应用 AI 建议前的视图名称、规则与图标",
        "saved_view_ai.card.title": "AI 智能视图架构师",
        "saved_view_ai.card.subtitle": "支持中英文描述需求，自动生成 Search 2.0 结构化规则并扩展跨语言等价词。",
        "saved_view_ai.card.badge_live": "实时 AI",
        "saved_view_ai.card.badge_demo": "演示模式",
        "saved_view_ai.card.badge_local": "本地智能",
        "saved_view_ai.card.badge_cached": "已缓存",

        // Prompt input & controls
        "saved_view_ai.prompt.placeholder": "例如：过去30天来自VIP客户的未读合同和发票附件",
        "saved_view_ai.prompt.generate": "生成视图",
        "saved_view_ai.prompt.generating": "解析中...",
        "saved_view_ai.prompt.xlang_toggle": "包含跨语言同义词（a|b|c）",
        "saved_view_ai.prompt.xlang_hint": "自动按 OR 组扩展中 / 英 / 日等价检索词。",
        "saved_view_ai.reextract.button": "重新提取跨语言词",
        "saved_view_ai.reextract.help": "基于当前查询式中的关键词重新提取跨语言等价词并更新 OR 词组",
        "saved_view_ai.reextract.detected_keyword": "当前关键词：“%@”",
        "saved_view_ai.reextract.summary": "已为关键词“%@”提取跨语言等价词。",
        "saved_view_ai.reextract.no_synonyms": "暂未找到关键词“%@”的跨语言等价词。",
        "saved_view_ai.starters.title": "试试跨语言灵感",

        // Starter ideas
        "saved_view_ai.starter.invoices.title": "跨境发票与收据",
        "saved_view_ai.starter.invoices.prompt": "过去30天包含发票或收据附件的邮件",
        "saved_view_ai.starter.contracts.title": "未读 VIP 合同",
        "saved_view_ai.starter.contracts.prompt": "最近30天来自VIP发件人的未读合同与协议附件",
        "saved_view_ai.starter.travel.title": "行程与物流动态",
        "saved_view_ai.starter.travel.prompt": "最近14天的机票行程单和快递物流更新",
        "saved_view_ai.starter.security.title": "安全与告警通知",
        "saved_view_ai.starter.security.prompt": "最近7天的未读安全告警和验证码通知",

        // Proposal preview
        "saved_view_ai.proposal.title": "AI 建议视图方案",
        "saved_view_ai.proposal.synonyms_title": "跨语言等价词（点击可自由增删）",
        "saved_view_ai.proposal.query_label": "编译后查询式",
        "saved_view_ai.proposal.apply": "一键应用到视图",
        "saved_view_ai.proposal.applied": "已应用",

        // AI-disabled / error notices
        "saved_view_ai.ai_disabled.hint": "云端 AI 未开启 — 已自动切换为本地语义规则与 24 组词库解析。",
        "saved_view_ai.ai_disabled.open_settings": "开启 AI",
        "saved_view_ai.error.empty_prompt": "请先输入你想筛选的邮件特征描述。",
        "saved_view_ai.error.fallback_notice": "云端 AI 暂不可用 — 已回退为本地双语规则编译。",

        // Heuristic explanation summaries
        "saved_view_ai.compile.summary_live": "已通过 AI 语义解析并自动补充跨语言关键词召回。",
        "saved_view_ai.compile.summary_local": "已通过本地双语规则引擎编译，并扩展跨语言同义词。",
        "saved_view_ai.default_name.generic": "智能视图",
        "saved_view_ai.default_name.unread_prefix": "未读 %@",
        "saved_view_ai.default_name.vip_prefix": "VIP %@",
        "saved_view_ai.default_name.attachments": "附件与文档",
        "saved_view_ai.default_name.updates": "通知与账单",
        "saved_view_ai.default_name.newsletters": "订阅与简报",

        // Plain-language query explainer
        "saved_view_ai.explainer.title": "双语白话规则解释器",
        "saved_view_ai.explainer.summary_all_match": "同时满足以下 %lld 项条件时命中该视图：",
        "saved_view_ai.explainer.summary_single": "满足以下条件时命中该视图：",
        "saved_view_ai.explainer.bullet.from": "发件人包含“%@”",
        "saved_view_ai.explainer.bullet.to": "收件人包含“%@”",
        "saved_view_ai.explainer.bullet.has_attachment": "必须包含至少 1 个附件",
        "saved_view_ai.explainer.bullet.unread": "仅限未读邮件",
        "saved_view_ai.explainer.bullet.read": "仅限已读邮件",
        "saved_view_ai.explainer.bullet.starred": "仅限已加星标邮件",
        "saved_view_ai.explainer.bullet.vip": "仅限 VIP 重要联系人",
        "saved_view_ai.explainer.bullet.pinned": "仅限置顶邮件",
        "saved_view_ai.explainer.bullet.muted": "仅限已静音会话",
        "saved_view_ai.explainer.bullet.category": "所属分类：%@",
        "saved_view_ai.explainer.bullet.label": "带有标签“%@”",
        "saved_view_ai.explainer.bullet.after": "收件时间不早于 %@",
        "saved_view_ai.explainer.bullet.before": "收件时间不晚于 %@",
        "saved_view_ai.explainer.bullet.account": "限定账号“%@”",
        "saved_view_ai.explainer.bullet.or_group": "匹配任一跨语言等价词：%@",
        "saved_view_ai.explainer.bullet.keyword": "正文或主题包含关键词“%@”",

        // Zero-match diagnostic & broaden CTA
        "saved_view_ai.broaden.remove_after": "当前本地无命中 — 建议移除日期下限（after:%@）以检索更早邮件。",
        "saved_view_ai.broaden.remove_unread": "当前本地无命中 — 建议放宽「仅未读」限制，同时包含已读邮件。",
        "saved_view_ai.broaden.remove_vip": "当前本地无命中 — 建议放宽「仅 VIP」限制以覆盖普通发件人。",
        "saved_view_ai.broaden.remove_category": "当前本地无命中 — 建议移除分类过滤以检索全部分类。",
        "saved_view_ai.broaden.remove_attachment": "当前本地无命中 — 建议移除「必须有附件」限制。",
        "saved_view_ai.broaden.trim_keywords": "当前本地无命中 — 建议仅保留核心关键词以扩大匹配范围。",
        "saved_view_ai.broaden.cta": "一键放宽条件",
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
