import Foundation

/// Bilingual localization table for Reader Cross-Language AI Semantic Find & Bilingual Passage Decoder Studio.
/// Maintains 100% key parity between English (`en`) and Simplified Chinese (`zh-Hans`).
public enum ReaderSemanticFindL10n {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private static let en: [String: String] = [
        // Reader strip pill
        "pill.label": "AI Find",
        "pill.label_hits": "AI Find · %d",
        "pill.help": "Search this email across languages, decode passages bilingually, and jump to exact quotes",
        "pill.accessibility": "Cross-language AI semantic find",

        // Match kinds
        "match_kind.exact": "Exact",
        "match_kind.cross_language": "Cross-Lang",
        "match_kind.semantic": "Semantic",
        "match_kind.implied": "Implied",

        // Fact kinds
        "fact_kind.date": "Date",
        "fact_kind.amount": "Amount",
        "fact_kind.entity": "Entity",
        "fact_kind.term": "Term",

        // Sources
        "source.ai": "AI Semantic",
        "source.local_fallback": "Local Pre-Scan",
        "source.demo": "Demo Studio",

        // Quick topic presets
        "preset.costs_and_fees.chip": "Costs & Fees",
        "preset.costs_and_fees.query": "pricing, fees, invoices, penalties, or refund amounts",
        "preset.deadlines_and_dates.chip": "Deadlines",
        "preset.deadlines_and_dates.query": "deadlines, due dates, milestones, or notice periods",
        "preset.action_requests.chip": "Actions",
        "preset.action_requests.query": "actions required, approvals, confirmations, or replies needed",
        "preset.risks_and_exceptions.chip": "Risks",
        "preset.risks_and_exceptions.query": "risks, exceptions, penalties, liabilities, or cancellation clauses",
        "preset.deliverables.chip": "Deliverables",
        "preset.deliverables.query": "deliverables, scope, milestones, or attachments promised",

        // Popover UI
        "popover.title": "Cross-Language Semantic Find",
        "popover.subtitle": "Query in any language · Jump & decode exact passages",
        "popover.search.placeholder": "Ask or search in any language (e.g. penalty, 退款周期)…",
        "popover.search.submit": "Find",
        "popover.search.clear": "Clear search",
        "popover.presets.label": "Quick topics",
        "popover.open_studio": "Full Studio",
        "popover.open_studio.help": "Open full Bilingual Passage Decoder Studio",
        "popover.loading": "Locating cross-language passages & checking figures…",
        "popover.direct_answer.title": "Bilingual Takeaway",
        "popover.hits.header": "%d Matched Passages",
        "popover.hits.header_single": "1 Matched Passage",
        "popover.empty.title": "Search across languages",
        "popover.empty.subtitle": "Type a concept in Chinese, English, or any language—or pick a quick topic above to locate and decode matching passages.",
        "popover.empty.no_hits_title": "No Matching Passages Found",
        "popover.empty.no_hits_subtitle": "Try broader wording, switch to a quick topic, or open Full Studio to refine your query.",
        "popover.ai_disabled.banner": "AI is currently off — showing fast local pre-scan. Enable AI in Settings for cross-language semantic recall.",
        "popover.ai_disabled.open_settings": "AI Settings",
        "popover.error.fallback": "AI lookup unavailable (%@). Showing deterministic local pre-scan.",

        // Hit card & shared actions
        "hit.paragraph_badge": "P%d",
        "hit.relevance_badge": "%d%%",
        "hit.original_label": "Original Quote",
        "hit.translated_label": "Bilingual Excerpt (%@)",
        "hit.why_label": "Why It Matches",
        "hit.action.jump": "Jump & Highlight",
        "hit.action.jump_plaintext_help": "Inline WebView highlight is available for HTML emails",
        "hit.action.copy_bilingual": "Copy Bilingual",
        "hit.action.copied": "Copied",
        "hit.action.decode_studio": "Decode",

        // Fact-Guard notices
        "fact_guard.all_preserved": "Fact-Guard: %d/%d verified",
        "fact_guard.check_needed": "Fact-Guard: %1$d/%2$d preserved · Verify %3$@",
        "fact_guard.no_facts": "No numeric/date anchors in matched quotes",
        "fact_guard.badge.verified": "Verified",
        "fact_guard.badge.check": "Check Value",
        "fact_guard.column.kind": "Type",
        "fact_guard.column.original": "Original Anchor",
        "fact_guard.column.meaning": "Localized Meaning",
        "fact_guard.column.status": "Guard",

        // Studio Sheet UI
        "studio.title": "Bilingual Passage Decoder Studio",
        "studio.subtitle": "Cross-language semantic locator, Fact-Guard verification, and glossary locking",
        "studio.close": "Close",
        "studio.target_language": "Output Language",
        "studio.sidebar.history": "Recent Searches",
        "studio.sidebar.hits": "Matched Passages (%d)",
        "studio.sidebar.passages_count": "%d passages indexed",
        "studio.meta.detected_lang": "Email: %@",
        "studio.meta.latency": "%d ms",
        "studio.detail.original_card": "Original Passage · P%d",
        "studio.detail.translated_card": "Faithful Translation · %@",
        "studio.detail.why_card": "Why This Passage Matches",
        "studio.detail.facts_card": "Deterministic Fact-Guard Anchors",
        "studio.detail.facts_empty": "No explicit dates, currency figures, or formal entities were detected in this excerpt.",
        "studio.detail.terms_card": "Key Terminology · Lock to Glossary",
        "studio.detail.terms_hint": "Lock terms so future Plume AI translations preserve or map them consistently.",
        "studio.detail.lock_term": "Lock to Glossary",
        "studio.detail.term_locked": "Locked",
        "studio.detail.empty_selection": "Select a matched passage on the left to inspect its bilingual decoding and Fact-Guard table.",
        "studio.footer.jump": "Jump in Email",
        "studio.footer.copy_citation": "Copy Bilingual Citation",
        "studio.footer.quote_reply": "Quote & Reply in Sender's Language",
        "studio.feedback.copied": "Copied bilingual citation to clipboard",
        "studio.feedback.jumped": "Highlighted passage P%d in email body",
        "studio.feedback.term_locked": "Locked “%@” into Translation Glossary",
        "studio.feedback.reply_opened": "Opened Compose with quoted passage",

        // Engine fallback & formatting copy
        "engine.fallback.direct_answer_hits": "Local pre-scan found %1$d passage(s) related to “%2$@”. Enable or retry AI for deeper cross-language translation and reasoning.",
        "engine.fallback.direct_answer_empty": "No direct keyword match found locally for “%@”. Try AI semantic search or a broader concept.",
        "engine.fallback.why_exact": "Contains an exact keyword match from your query.",
        "engine.fallback.why_cross_lang": "Matched via cross-language semantic concept bridge (%@).",
        "engine.fallback.why_semantic": "Shares overlapping terms (%@) with your search.",
        "engine.fallback.untranslated_prefix": "[Original excerpt — enable AI for live %@ translation] ",
        "engine.citation.header": "Bilingual Citation · %@",
        "engine.citation.passage": "Passage P%d (%@)",
        "engine.citation.original": "Original",
        "engine.citation.translation": "Translation",
        "engine.citation.note": "Relevance",
        "engine.reply.context_line": "Regarding the passage below from your message:",
        "engine.reply.prompt_line": "Could you please clarify or confirm the details here?",

        // Language names
        "lang.zh-Hans": "Simplified Chinese",
        "lang.zh-Hant": "Traditional Chinese",
        "lang.en": "English",
        "lang.ja": "Japanese",
        "lang.ko": "Korean",
        "lang.fr": "French",
        "lang.de": "German",
        "lang.es": "Spanish",
        "lang.unknown": "Auto",
    ]

    private static let zhHans: [String: String] = [
        // Reader strip pill
        "pill.label": "AI 语义查找",
        "pill.label_hits": "AI 查找 · %d 处",
        "pill.help": "跨语种 AI 语义检索本邮件、双语精读段落并一键高亮跳转原文",
        "pill.accessibility": "跨语种 AI 语义查找",

        // Match kinds
        "match_kind.exact": "字面命中",
        "match_kind.cross_language": "跨语种命中",
        "match_kind.semantic": "语义相关",
        "match_kind.implied": "隐含关联",

        // Fact kinds
        "fact_kind.date": "日期",
        "fact_kind.amount": "金额",
        "fact_kind.entity": "实体",
        "fact_kind.term": "术语",

        // Sources
        "source.ai": "AI 语义",
        "source.local_fallback": "本地预扫",
        "source.demo": "演示模式",

        // Quick topic presets
        "preset.costs_and_fees.chip": "费用与报价",
        "preset.costs_and_fees.query": "费用、报价、账单、违约金或退款金额",
        "preset.deadlines_and_dates.chip": "截止日期",
        "preset.deadlines_and_dates.query": "截止时间、交付日期、里程碑或通知期限",
        "preset.action_requests.chip": "待办确认",
        "preset.action_requests.query": "需要我方确认、审批、签署或回复的事项",
        "preset.risks_and_exceptions.chip": "风险与例外",
        "preset.risks_and_exceptions.query": "违约责任、风险条款、例外情况或取消政策",
        "preset.deliverables.chip": "交付物",
        "preset.deliverables.query": "交付物、范围说明、版本计划或承诺附件",

        // Popover UI
        "popover.title": "跨语种 AI 语义查找",
        "popover.subtitle": "任意语种提问 · 精确定位并双语解读原文段落",
        "popover.search.placeholder": "输入任意语种关键词或问题（如 违约金、退款周期）…",
        "popover.search.submit": "查找",
        "popover.search.clear": "清空搜索",
        "popover.presets.label": "快捷主题",
        "popover.open_studio": "完整工作室",
        "popover.open_studio.help": "打开双语段落精读工作室",
        "popover.loading": "正在跨语种语义定位段落并校验关键数字日期…",
        "popover.direct_answer.title": "双语核心结论",
        "popover.hits.header": "命中 %d 处原文段落",
        "popover.hits.header_single": "命中 1 处原文段落",
        "popover.empty.title": "跨语种语义搜索正文",
        "popover.empty.subtitle": "用中文、英文或其他语言输入概念，或点击上方快捷主题，即可在长邮件中精准定位并双语解读对应条款。",
        "popover.empty.no_hits_title": "未找到匹配的原文段落",
        "popover.empty.no_hits_subtitle": "可尝试更宽泛的表述、点击快捷主题，或打开完整工作室进一步检索。",
        "popover.ai_disabled.banner": "AI 当前未开启，已展示本地快速预扫结果。开启 AI 可获得跨语种深度语义召回与忠实译文。",
        "popover.ai_disabled.open_settings": "AI 设置",
        "popover.error.fallback": "AI 语义检索暂不可用（%@），已自动回退至本地确定性预扫。",

        // Hit card & shared actions
        "hit.paragraph_badge": "第 %d 段",
        "hit.relevance_badge": "%d%%",
        "hit.original_label": "原文引用",
        "hit.translated_label": "忠实译文（%@）",
        "hit.why_label": "命中依据",
        "hit.action.jump": "高亮跳转",
        "hit.action.jump_plaintext_help": "正文高亮跳转适用于 HTML 渲染邮件",
        "hit.action.copy_bilingual": "复制双语",
        "hit.action.copied": "已复制",
        "hit.action.decode_studio": "精读",

        // Fact-Guard notices
        "fact_guard.all_preserved": "事实护栏：%d/%d 项一致",
        "fact_guard.check_needed": "事实护栏：%1$d/%2$d 项一致 · 请复核 %3$@",
        "fact_guard.no_facts": "命中段落无显式数字/日期锚点",
        "fact_guard.badge.verified": "已保真",
        "fact_guard.badge.check": "需复核",
        "fact_guard.column.kind": "类型",
        "fact_guard.column.original": "原文锚点",
        "fact_guard.column.meaning": "双语释义",
        "fact_guard.column.status": "校验",

        // Studio Sheet UI
        "studio.title": "双语段落精读工作室",
        "studio.subtitle": "跨语种语义定位、确定性事实护栏与专业术语一键锁定",
        "studio.close": "关闭",
        "studio.target_language": "目标译文语种",
        "studio.sidebar.history": "本次检索历史",
        "studio.sidebar.hits": "命中段落（%d）",
        "studio.sidebar.passages_count": "已索引 %d 个段落",
        "studio.meta.detected_lang": "原文语种：%@",
        "studio.meta.latency": "%d ms",
        "studio.detail.original_card": "邮件原文 · 第 %d 段",
        "studio.detail.translated_card": "忠实译文 · %@",
        "studio.detail.why_card": "语义命中解读",
        "studio.detail.facts_card": "确定性事实护栏（数字 / 日期 / 实体）",
        "studio.detail.facts_empty": "该段落中未检测到显式日期、金额数字或专有实体锚点。",
        "studio.detail.terms_card": "核心术语 · 一键锁定至词库",
        "studio.detail.terms_hint": "锁定后，后续 Plume AI 翻译与双语精读将自动沿用该术语译法。",
        "studio.detail.lock_term": "锁定至术语库",
        "studio.detail.term_locked": "已锁定",
        "studio.detail.empty_selection": "请在左侧选择一处命中段落，以查看对照原文、双语解读与事实护栏。",
        "studio.footer.jump": "在邮件中定位高亮",
        "studio.footer.copy_citation": "复制双语引文",
        "studio.footer.quote_reply": "引用并用发件人语种回复",
        "studio.feedback.copied": "已复制双语引文到剪贴板",
        "studio.feedback.jumped": "已在邮件正文高亮定位第 %d 段",
        "studio.feedback.term_locked": "已将「%@」锁定至翻译术语库",
        "studio.feedback.reply_opened": "已带入引用段落并打开写信窗口",

        // Engine fallback & formatting copy
        "engine.fallback.direct_answer_hits": "本地预扫共定位到 %1$d 处与「%2$@」相关的原文段落；开启或重试 AI 可生成跨语种忠实译文与精读说明。",
        "engine.fallback.direct_answer_empty": "本地字面预扫未找到与「%@」直接匹配的段落，建议使用 AI 语义查找或换用更宽泛的关键词。",
        "engine.fallback.why_exact": "原文中直接包含您检索的关键词。",
        "engine.fallback.why_cross_lang": "通过跨语种语义概念桥接命中（%@）。",
        "engine.fallback.why_semantic": "与您的查询共享核心语义词项（%@）。",
        "engine.fallback.untranslated_prefix": "【原文摘录 · 开启 AI 以生成%@忠实译文】",
        "engine.citation.header": "双语引文 · %@",
        "engine.citation.passage": "第 %d 段（%@）",
        "engine.citation.original": "原文",
        "engine.citation.translation": "译文",
        "engine.citation.note": "命中说明",
        "engine.reply.context_line": "针对您邮件中的以下段落：",
        "engine.reply.prompt_line": "烦请进一步确认或补充说明上述细节。",

        // Language names
        "lang.zh-Hans": "简体中文",
        "lang.zh-Hant": "繁体中文",
        "lang.en": "英语",
        "lang.ja": "日语",
        "lang.ko": "韩语",
        "lang.fr": "法语",
        "lang.de": "德语",
        "lang.es": "西班牙语",
        "lang.unknown": "自动识别",
    ]
}
