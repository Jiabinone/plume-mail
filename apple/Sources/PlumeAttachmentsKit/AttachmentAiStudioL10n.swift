import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// Attachment AI Brief, Key Facts & Bilingual Document Translation Studio.
public enum AttachmentAiStudioL10n: Sendable {
    public static let enTable: [String: String] = [
        "att_ai.hub.button": "AI Brief & Translate",
        "att_ai.hub.button_help": "Generate an AI brief, extract key facts, translate paragraph-by-paragraph, or ask questions about this attachment",

        "att_ai.card.title": "Attachment AI Brief & Translation",
        "att_ai.card.subtitle": "Summarize key facts, spot clause risks, translate side-by-side, or ask targeted questions from local extracted text.",
        "att_ai.card.open_studio": "Open Studio",
        "att_ai.card.generate_brief": "Generate AI Brief",
        "att_ai.card.translate": "Bilingual Translate",
        "att_ai.card.ask": "Ask Attachment",
        "att_ai.card.copy_brief": "Copy Brief",
        "att_ai.card.regenerate": "Regenerate",
        "att_ai.card.extracting": "Extracting local attachment text…",
        "att_ai.card.generating": "Analyzing attachment with AI…",
        "att_ai.card.more_facts": "+%lld more",

        "att_ai.badge.cached": "Cached",
        "att_ai.badge.live": "Live AI",
        "att_ai.badge.demo": "Demo AI",
        "att_ai.badge.not_extracted": "Text Not Extracted",
        "att_ai.badge.ai_off": "AI Disabled",
        "att_ai.badge.high_risk": "High-Risk Blocked",

        "att_ai.sheet.title": "Attachment AI Studio",
        "att_ai.sheet.safety_note": "AI analyzes locally extracted plain text only — embedded scripts and macros are never executed.",
        "att_ai.sheet.extract_now": "Extract Text Now",
        "att_ai.sheet.open_settings": "Configure AI in Settings",
        "att_ai.sheet.ai_disabled_title": "AI Assistant Is Turned Off",
        "att_ai.sheet.ai_disabled_body": "Enable an OpenAI-compatible endpoint or local CLI in Settings → AI to generate live attachment briefs, bilingual translations, and Q&A.",
        "att_ai.sheet.no_text_title": "No Extracted Text Available",
        "att_ai.sheet.no_text_body": "Extract text locally first using PDFKit, Vision OCR, or built-in document parsers to run AI analysis.",
        "att_ai.sheet.high_risk_body": "Automatic text extraction and AI processing are paused because safety checks flagged this file as high risk.",

        "att_ai.tab.brief": "Brief & Facts",
        "att_ai.tab.bilingual": "Bilingual Translation",
        "att_ai.tab.ask": "Ask Attachment",

        "att_ai.brief.language": "Output Language",
        "att_ai.brief.tldr": "Executive Summary (TL;DR)",
        "att_ai.brief.key_facts": "Key Facts & Figures",
        "att_ai.brief.risks": "Risks & Clause Watchouts",
        "att_ai.brief.actions": "Suggested Next Actions",
        "att_ai.brief.empty_title": "Ready to Analyze This Attachment",
        "att_ai.brief.empty_subtitle": "Extract structured amounts, dates, counterparties, clause risks, and recommended actions in one click.",
        "att_ai.brief.copy_markdown": "Copy Markdown",
        "att_ai.brief.loading": "Synthesizing brief and key facts…",

        "att_ai.fact_kind.amount": "Amount",
        "att_ai.fact_kind.date": "Date",
        "att_ai.fact_kind.party": "Party",
        "att_ai.fact_kind.clause": "Clause",
        "att_ai.fact_kind.risk": "Risk",
        "att_ai.fact_kind.metric": "Metric",
        "att_ai.fact_kind.reference": "Reference",
        "att_ai.fact_kind.other": "Detail",

        "att_ai.bilingual.target_lang": "Target Language",
        "att_ai.bilingual.mode.bilingual": "Bilingual",
        "att_ai.bilingual.mode.translated": "Translated",
        "att_ai.bilingual.mode.original": "Original",
        "att_ai.bilingual.translate_now": "Translate Document",
        "att_ai.bilingual.retranslate": "Retranslate",
        "att_ai.bilingual.copy_all": "Copy Translation",
        "att_ai.bilingual.copy_paragraph": "Copy paragraph",
        "att_ai.bilingual.original_col": "Original",
        "att_ai.bilingual.translated_col": "Translated",
        "att_ai.bilingual.paragraphs_count": "%lld paragraphs",
        "att_ai.bilingual.loading": "Translating %lld paragraphs…",
        "att_ai.bilingual.chunk_progress": "Translating chunk %lld/%lld · %lld/%lld paragraphs",
        "att_ai.bilingual.chunk_stopped": "Translation stopped — %lld/%lld paragraphs completed.",
        "att_ai.bilingual.truncated_note": "Long document capped at %lld paragraphs / %lld characters for safe progressive translation.",
        "att_ai.bilingual.empty_title": "Paragraph-Aligned Bilingual Translation",
        "att_ai.bilingual.empty_subtitle": "Split the extracted document into natural paragraphs and translate each segment while preserving side-by-side alignment.",

        "att_ai.ask.quick_prompts": "Suggested Questions",
        "att_ai.ask.placeholder": "Ask about clauses, totals, deadlines, or specific details…",
        "att_ai.ask.send": "Ask",
        "att_ai.ask.clear": "Clear",
        "att_ai.ask.evidence": "Source Excerpt",
        "att_ai.ask.thinking": "Checking document evidence…",
        "att_ai.ask.empty_title": "Ask This Attachment Anything",
        "att_ai.ask.empty_subtitle": "Answers are grounded in the attachment's extracted text with verbatim source quotes when available.",
        "att_ai.ask.copy_answer": "Copy answer",

        "att_ai.toast.brief_copied": "Copied attachment AI brief to clipboard.",
        "att_ai.toast.translation_copied": "Copied translated attachment text to clipboard.",
        "att_ai.toast.paragraph_copied": "Copied paragraph #%lld to clipboard.",
        "att_ai.toast.answer_copied": "Copied AI answer to clipboard.",

        "att_ai.error.generic": "AI request failed: %@",
        "att_ai.error.no_text": "No readable text could be extracted from this attachment.",
        "att_ai.action.retry": "Retry",
        "att_ai.action.stop": "Stop",
        "att_ai.action.close": "Close",
    ]

    public static let zhHansTable: [String: String] = [
        "att_ai.hub.button": "AI 解读与翻译",
        "att_ai.hub.button_help": "生成附件 AI 简报、提取关键事实、双语对照翻译或针对正文多轮追问",

        "att_ai.card.title": "附件 AI 解读与翻译",
        "att_ai.card.subtitle": "基于本地已提取正文，一键生成结构化简报、排查条款风险、双语对照阅读或定向追问。",
        "att_ai.card.open_studio": "打开工作室",
        "att_ai.card.generate_brief": "生成 AI 简报",
        "att_ai.card.translate": "双语翻译附件",
        "att_ai.card.ask": "向附件提问",
        "att_ai.card.copy_brief": "复制简报",
        "att_ai.card.regenerate": "重新生成",
        "att_ai.card.extracting": "正在本地提取附件正文…",
        "att_ai.card.generating": "正在使用 AI 分析附件内容…",
        "att_ai.card.more_facts": "另有 %lld 项",

        "att_ai.badge.cached": "已缓存",
        "att_ai.badge.live": "实时 AI",
        "att_ai.badge.demo": "演示 AI",
        "att_ai.badge.not_extracted": "未提取文本",
        "att_ai.badge.ai_off": "未启用 AI",
        "att_ai.badge.high_risk": "高风险已拦截",

        "att_ai.sheet.title": "附件 AI 深度工作室",
        "att_ai.sheet.safety_note": "AI 仅读取本地已提取的纯文本内容，绝不执行附件内嵌脚本或宏。",
        "att_ai.sheet.extract_now": "立即提取正文",
        "att_ai.sheet.open_settings": "前往设置配置 AI",
        "att_ai.sheet.ai_disabled_title": "AI 助手尚未启用",
        "att_ai.sheet.ai_disabled_body": "在「设置 → AI 助手」中启用 OpenAI 兼容接口或本地 CLI 后，即可实时生成附件简报、双语译文与追问解答。",
        "att_ai.sheet.no_text_title": "尚无已提取的附件正文",
        "att_ai.sheet.no_text_body": "请先通过本地 PDFKit、Apple Vision OCR 或内置解析器提取文本，再进行 AI 解读与翻译。",
        "att_ai.sheet.high_risk_body": "由于安全检测将该文件标记为高风险，已暂停自动文本提取与 AI 处理。",

        "att_ai.tab.brief": "AI 简报与事实",
        "att_ai.tab.bilingual": "双语对照翻译",
        "att_ai.tab.ask": "附件追问",

        "att_ai.brief.language": "输出语言",
        "att_ai.brief.tldr": "核心结论（TL;DR）",
        "att_ai.brief.key_facts": "关键事实与指标",
        "att_ai.brief.risks": "风险与重点条款提示",
        "att_ai.brief.actions": "建议后续行动",
        "att_ai.brief.empty_title": "随时为你提炼附件核心信息",
        "att_ai.brief.empty_subtitle": "一键提取关键金额、截止日期、合同主体、风险条款与待办建议。",
        "att_ai.brief.copy_markdown": "复制 Markdown",
        "att_ai.brief.loading": "正在提炼核心简报与关键事实…",

        "att_ai.fact_kind.amount": "金额",
        "att_ai.fact_kind.date": "日期",
        "att_ai.fact_kind.party": "主体",
        "att_ai.fact_kind.clause": "条款",
        "att_ai.fact_kind.risk": "风险",
        "att_ai.fact_kind.metric": "指标",
        "att_ai.fact_kind.reference": "编号",
        "att_ai.fact_kind.other": "信息",

        "att_ai.bilingual.target_lang": "目标语种",
        "att_ai.bilingual.mode.bilingual": "双语对照",
        "att_ai.bilingual.mode.translated": "仅译文",
        "att_ai.bilingual.mode.original": "原文",
        "att_ai.bilingual.translate_now": "开始双语翻译",
        "att_ai.bilingual.retranslate": "重新翻译",
        "att_ai.bilingual.copy_all": "复制全文译文",
        "att_ai.bilingual.copy_paragraph": "复制该段",
        "att_ai.bilingual.original_col": "原文",
        "att_ai.bilingual.translated_col": "译文",
        "att_ai.bilingual.paragraphs_count": "共 %lld 段",
        "att_ai.bilingual.loading": "正在逐段翻译共 %lld 个段落…",
        "att_ai.bilingual.chunk_progress": "正在分段翻译第 %lld/%lld 块 · 已完成 %lld/%lld 段",
        "att_ai.bilingual.chunk_stopped": "已停止翻译 — 已保留 %lld/%lld 段译文。",
        "att_ai.bilingual.truncated_note": "长文档已按 %lld 段 / %lld 字符安全上限截取以保证分段翻译稳定性。",
        "att_ai.bilingual.empty_title": "逐段对齐的双语对照翻译",
        "att_ai.bilingual.empty_subtitle": "将提取出的文档按自然段切分并逐段精准翻译，支持双语对照、仅译文与原文快速切换。",

        "att_ai.ask.quick_prompts": "推荐提问",
        "att_ai.ask.placeholder": "询问金额、付款期限、违约条款或任意文档细节…",
        "att_ai.ask.send": "提问",
        "att_ai.ask.clear": "清空记录",
        "att_ai.ask.evidence": "原文依据摘录",
        "att_ai.ask.thinking": "正在检索附件原文并生成回答…",
        "att_ai.ask.empty_title": "直接向这份附件提问",
        "att_ai.ask.empty_subtitle": "回答严格基于本地提取的附件正文，并在适用时附带原文佐证摘录。",
        "att_ai.ask.copy_answer": "复制回答",

        "att_ai.toast.brief_copied": "已复制附件 AI 简报到剪贴板。",
        "att_ai.toast.translation_copied": "已复制附件译文到剪贴板。",
        "att_ai.toast.paragraph_copied": "已复制第 %lld 段到剪贴板。",
        "att_ai.toast.answer_copied": "已复制 AI 回答到剪贴板。",

        "att_ai.error.generic": "AI 请求失败：%@",
        "att_ai.error.no_text": "未能从该附件中提取出可读文本。",
        "att_ai.action.retry": "重试",
        "att_ai.action.stop": "停止",
        "att_ai.action.close": "关闭",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        let normalized = localeCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if normalized == "zh"
            || normalized.hasPrefix("zh-hans")
            || normalized.hasPrefix("zh-cn")
            || normalized.hasPrefix("zh-sg")
        {
            return "zh-Hans"
        }
        return "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
