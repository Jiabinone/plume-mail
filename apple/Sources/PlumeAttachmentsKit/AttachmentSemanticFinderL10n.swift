import Foundation

/// Symmetric EN / ZH-Hans localization dictionary for the Attachments Hub
/// AI Bilingual Semantic Finder & Grounded Multi-File Q&A Studio.
package enum AttachmentSemanticFinderL10n: Sendable {
    package static func resolvedLocaleCode(from localeCode: String) -> String {
        localeCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
    }

    package static func string(_ key: String, localeCode: String) -> String {
        let isZh = resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let table = isZh ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    package static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        String(
            format: string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    package static let enTable: [String: String] = [
        // Hub Entry & Sheet Header
        "semfinder.hub.open_button": "AI Semantic Find",
        "semfinder.hub.open_help": "Search attachments across languages (CN/EN/JP/DE) and ask grounded Q&A with translated evidence",
        "semfinder.studio.title": "AI Bilingual Semantic Finder & Q&A Studio",
        "semfinder.studio.subtitle": "Query attachments in your language, uncover foreign-language files, and verify translated evidence.",
        "semfinder.studio.close": "Close",
        "semfinder.studio.coverage_pill": "%1$lld / %2$lld Indexed",
        "semfinder.studio.glossary_pill": "%lld Glossary Locks",
        "semfinder.studio.glossary_none": "No Glossary Locks",
        "semfinder.studio.live_badge": "Live AI",
        "semfinder.studio.demo_badge": "Demo AI",
        "semfinder.studio.local_badge": "Local Recall",
        "semfinder.studio.ai_off_notice": "Live AI is disabled — showing instant cross-language local recall. Enable AI in Settings for full Responses API synthesis.",
        "semfinder.studio.demo_notice": "Demo mode active — cross-language semantic finder runs with realistic multilingual invoices, contracts, and specs.",
        "semfinder.studio.open_settings": "AI Settings…",

        // Search Bar, Filters & Starters
        "semfinder.search.placeholder": "Ask across languages (e.g. Japanese vendor warranty, SOC 2 cap in euros, Net-45 quote)…",
        "semfinder.search.clear": "Clear query",
        "semfinder.search.submit": "Semantic Find",
        "semfinder.search.searching": "Analyzing…",
        "semfinder.search.category_all": "All Types",
        "semfinder.search.recent_heading": "Recent Queries",
        "semfinder.starters.heading": "Cross-Language Starter Queries",

        // Empty & No-Match States
        "semfinder.empty.title": "Ask any question across your attachments",
        "semfinder.empty.subtitle": "Search in Chinese, English, Japanese, or German to surface matching foreign-language PDFs, quotes, contracts, and specs with cited translations.",
        "semfinder.no_results.title": "No matching attachments found",
        "semfinder.no_results.subtitle": "Try broader terms, switch category back to All Types, or pick a starter query above.",
        "semfinder.no_results.reset": "Reset Filter & Show Starters",
        "semfinder.catalog_empty.title": "No attachments in the current view",
        "semfinder.catalog_empty.subtitle": "Clear Attachments Hub filters or load multilingual demo fixtures to test cross-language semantic search.",
        "semfinder.catalog_empty.load_demo": "Load Multilingual Demo Catalog",

        // Direct Bilingual Answer Card
        "semfinder.answer.heading": "Grounded Bilingual Answer",
        "semfinder.answer.detected_lang": "Query: %@",
        "semfinder.answer.expanded_terms": "Cross-Language Expansion",
        "semfinder.answer.scanned_kpi": "Scanned %lld",
        "semfinder.answer.indexed_kpi": "Indexed %lld",
        "semfinder.answer.matches_kpi": "%lld Cited Files",
        "semfinder.answer.copy_brief": "Copy Bilingual Brief",
        "semfinder.answer.upgrading": "Upgrading local hits with AI…",

        // Match Evidence Cards
        "semfinder.match.relevance": "Relevance %lld%%",
        "semfinder.match.reason": "Why it matches",
        "semfinder.match.original_excerpt": "Original Excerpt",
        "semfinder.match.translated_evidence": "Translated Evidence",
        "semfinder.match.facts_heading": "Extracted Facts",
        "semfinder.match.select_in_hub": "Select in Hub",
        "semfinder.match.copy_excerpt": "Copy Evidence",
        "semfinder.match.ai_badge": "AI Grounded",
        "semfinder.match.local_badge": "Local Match",

        // Errors, Toasts & Markdown Export
        "semfinder.error.prefix": "Semantic AI error: %@",
        "semfinder.toast.brief_copied": "Copied bilingual semantic Q&A evidence brief.",
        "semfinder.toast.excerpt_copied": "Copied cited original & translated evidence.",
        "semfinder.toast.selected_in_hub": "Selected matched attachment in Attachments Hub.",
        "semfinder.md.title": "# Attachments Hub Bilingual Semantic Finder Brief",
        "semfinder.md.query": "Query",
        "semfinder.md.expanded": "Cross-Language Terms",
        "semfinder.md.answer": "## Grounded Bilingual Answer",
        "semfinder.md.evidence": "## Cited Attachment Evidence",
        "semfinder.md.reason": "Match Reason",
        "semfinder.md.original": "Original Excerpt",
        "semfinder.md.translated": "Translated Evidence",
        "semfinder.md.facts": "Key Facts",
    ]

    package static let zhHansTable: [String: String] = [
        // Hub Entry & Sheet Header
        "semfinder.hub.open_button": "AI 语义检索",
        "semfinder.hub.open_help": "用中文或任意语种跨语种语义检索附件，并生成带原文/译文溯源证据的多文件问答",
        "semfinder.studio.title": "附件中心 · 跨语种 AI 语义检索与溯源问答",
        "semfinder.studio.subtitle": "支持中文问外文文件，自动跨语种扩展同义词、提炼直接答案并附带原文与译文对照证据。",
        "semfinder.studio.close": "关闭",
        "semfinder.studio.coverage_pill": "已索引正文 %1$lld / %2$lld",
        "semfinder.studio.glossary_pill": "已启用 %lld 条术语锁",
        "semfinder.studio.glossary_none": "未启用术语锁",
        "semfinder.studio.live_badge": "实时 AI",
        "semfinder.studio.demo_badge": "演示 AI",
        "semfinder.studio.local_badge": "本地跨语种召回",
        "semfinder.studio.ai_off_notice": "实时 AI 未开启 —— 当前展示毫秒级本地跨语种概念召回结果；前往 AI 设置开启即可使用完整深度语义问答。",
        "semfinder.studio.demo_notice": "当前处于演示模式 —— 已载入多语种发票、日文报价单、英文主协议与德文合规附录供跨语种检索体验。",
        "semfinder.studio.open_settings": "前往 AI 设置…",

        // Search Bar, Filters & Starters
        "semfinder.search.placeholder": "输入跨语种自然语言问题（如：日本供应商违约金与报价、欧元区 SOC 2 续约上限、Net-45 条款）…",
        "semfinder.search.clear": "清空检索词",
        "semfinder.search.submit": "AI 语义检索",
        "semfinder.search.searching": "语义推理中…",
        "semfinder.search.category_all": "全部类型",
        "semfinder.search.recent_heading": "最近检索",
        "semfinder.starters.heading": "高频跨语种检索示例",

        // Empty & No-Match States
        "semfinder.empty.title": "用自然语言跨语种检索全部附件",
        "semfinder.empty.subtitle": "直接用中文提问即可命中英文、日文、德文等外文 PDF 报价单、合同与技术规格，并同步输出原文摘录与中文译文证据。",
        "semfinder.no_results.title": "未找到匹配的附件证据",
        "semfinder.no_results.subtitle": "建议换用更宽泛的描述、将分类切回「全部类型」，或点击上方示例问题快速检索。",
        "semfinder.no_results.reset": "重置筛选并查看示例",
        "semfinder.catalog_empty.title": "当前附件视图为空",
        "semfinder.catalog_empty.subtitle": "可先清除附件中心筛选条件，或载入多语种演示样本体验跨语种语义检索。",
        "semfinder.catalog_empty.load_demo": "载入多语种演示目录",

        // Direct Bilingual Answer Card
        "semfinder.answer.heading": "多文件溯源综合回答",
        "semfinder.answer.detected_lang": "提问语种：%@",
        "semfinder.answer.expanded_terms": "跨语种概念扩展",
        "semfinder.answer.scanned_kpi": "已扫描 %lld 份",
        "semfinder.answer.indexed_kpi": "已提取正文 %lld 份",
        "semfinder.answer.matches_kpi": "命中 %lld 份证据",
        "semfinder.answer.copy_brief": "复制双语证据简报",
        "semfinder.answer.upgrading": "正在调用 AI 深化跨语种语义精排…",

        // Match Evidence Cards
        "semfinder.match.relevance": "相关度 %lld%%",
        "semfinder.match.reason": "命中依据",
        "semfinder.match.original_excerpt": "原始语言摘录",
        "semfinder.match.translated_evidence": "中文对照证据",
        "semfinder.match.facts_heading": "关键事实标签",
        "semfinder.match.select_in_hub": "在附件中心定位",
        "semfinder.match.copy_excerpt": "复制双语证据",
        "semfinder.match.ai_badge": "AI 精排溯源",
        "semfinder.match.local_badge": "本地概念匹配",

        // Errors, Toasts & Markdown Export
        "semfinder.error.prefix": "语义检索 AI 异常：%@",
        "semfinder.toast.brief_copied": "已复制跨语种语义问答与双语溯源简报。",
        "semfinder.toast.excerpt_copied": "已复制该附件的原文与译文对照证据。",
        "semfinder.toast.selected_in_hub": "已在附件中心定位并选中目标附件。",
        "semfinder.md.title": "# 附件中心 · 跨语种 AI 语义检索简报",
        "semfinder.md.query": "检索问题",
        "semfinder.md.expanded": "跨语种扩展词",
        "semfinder.md.answer": "## 溯源综合回答",
        "semfinder.md.evidence": "## 引用附件与双语证据",
        "semfinder.md.reason": "命中依据",
        "semfinder.md.original": "原始摘录",
        "semfinder.md.translated": "中文对照证据",
        "semfinder.md.facts": "关键事实",
    ]
}
