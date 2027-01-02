import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// Attachment AI Live Streaming Bilingual Q&A, Reasoning Trace & Term Miner Studio.
public enum AttachmentStreamingQaL10n: Sendable {
    public static let enTable: [String: String] = [
        "att_stream_qa.mode.label": "Output Mode",
        "att_stream_qa.mode.bilingual_cited": "Bilingual + Quotes",
        "att_stream_qa.mode.target_only": "Target Only",
        "att_stream_qa.lang.label": "Answer Language",

        "att_stream_qa.action.mine_terms": "Mine Terms",
        "att_stream_qa.action.mining_terms": "Mining…",
        "att_stream_qa.action.clear": "Clear",
        "att_stream_qa.action.stop": "Stop",
        "att_stream_qa.action.send": "Ask",
        "att_stream_qa.action.retry": "Retry",
        "att_stream_qa.action.copy_md": "Copy Bilingual MD",
        "att_stream_qa.action.quote_compose": "Reply with Quotes",

        "att_stream_qa.quick_prompts.title": "Smart Follow-ups",
        "att_stream_qa.input.placeholder": "Ask about clauses, amounts, deadlines, risks, or domain terms…",
        "att_stream_qa.empty.title": "Live Streaming Bilingual Document Q&A",
        "att_stream_qa.empty.subtitle": "Stream Responses API answers with collapsible reasoning trace, verbatim bilingual source quotes, numeric fact checks, and one-click SQLite glossary mining.",

        "att_stream_qa.badge.live": "Responses Live",
        "att_stream_qa.badge.demo": "Demo Stream",
        "att_stream_qa.badge.canceled": "Stopped",
        "att_stream_qa.telemetry.ttft": "TTFT %lld ms",
        "att_stream_qa.telemetry.speed": "%.0f ch/s",
        "att_stream_qa.telemetry.glossary_hits": "%lld SQLite terms",

        "att_stream_qa.reasoning.live": "Thinking through document evidence…",
        "att_stream_qa.reasoning.title": "Reasoning Trace",
        "att_stream_qa.reasoning.chars": "%lld chars",
        "att_stream_qa.reasoning.toggle_expand": "Show",
        "att_stream_qa.reasoning.toggle_collapse": "Hide",
        "att_stream_qa.streaming.waiting": "Streaming grounded answer…",

        "att_stream_qa.evidence.title": "Bilingual Source Evidence",
        "att_stream_qa.evidence.original": "Verbatim Excerpt",
        "att_stream_qa.evidence.translated": "Translation",
        "att_stream_qa.evidence.section": "Section: %@",

        "att_stream_qa.fact.verified": "Fact Guard: %lld numbers/dates verified",
        "att_stream_qa.fact.unverified": "Fact Guard: verify %@",
        "att_stream_qa.fact.no_numeric": "Fact Guard: qualitative answer",

        "att_stream_qa.miner.title": "Mined Glossary Terms (%lld)",
        "att_stream_qa.miner.subtitle": "Lock domain terms into SQLite glossary for consistent email & attachment translation.",
        "att_stream_qa.miner.lock": "Lock to Glossary",
        "att_stream_qa.miner.locked": "Locked in SQLite",
        "att_stream_qa.miner.preserve_tag": "Keep Original",
        "att_stream_qa.miner.empty": "Click \"Mine Terms\" or ask a question to extract proper nouns and domain terms.",

        "att_stream_qa.toast.md_copied": "Copied bilingual Q&A and evidence as Markdown.",
        "att_stream_qa.toast.compose_ready": "Prepared reply draft with bilingual attachment quotes.",
        "att_stream_qa.toast.term_locked": "Locked \"%@\" into SQLite translation glossary.",
        "att_stream_qa.toast.terms_mined": "Extracted %lld glossary term candidates from attachment.",

        "att_stream_qa.error.prefix": "Streaming Q&A failed: %@",
        "att_stream_qa.error.ai_disabled": "Enable AI Assistant in Settings → AI or launch with --demo.",
    ]

    public static let zhHansTable: [String: String] = [
        "att_stream_qa.mode.label": "输出模式",
        "att_stream_qa.mode.bilingual_cited": "目标语精解 + 双语引文",
        "att_stream_qa.mode.target_only": "仅目标语结论",
        "att_stream_qa.lang.label": "回答语言",

        "att_stream_qa.action.mine_terms": "从附件挖掘术语",
        "att_stream_qa.action.mining_terms": "挖掘中…",
        "att_stream_qa.action.clear": "清空记录",
        "att_stream_qa.action.stop": "停止生成",
        "att_stream_qa.action.send": "流式提问",
        "att_stream_qa.action.retry": "重试",
        "att_stream_qa.action.copy_md": "复制双语 Markdown",
        "att_stream_qa.action.quote_compose": "带引文填入草稿",

        "att_stream_qa.quick_prompts.title": "智能追问快捷芯片",
        "att_stream_qa.input.placeholder": "询问付款条件、金额、截止日期、风险点或专业术语…",
        "att_stream_qa.empty.title": "实时流式双语文档深读问答",
        "att_stream_qa.empty.subtitle": "基于 Responses API 实时流式生成回答，支持思考过程折叠、原文/译文双语证据对照、数值事实防幻觉核验及术语一键锁入词库。",

        "att_stream_qa.badge.live": "Responses 实时流",
        "att_stream_qa.badge.demo": "演示流回放",
        "att_stream_qa.badge.canceled": "已停止",
        "att_stream_qa.telemetry.ttft": "首字 %lld ms",
        "att_stream_qa.telemetry.speed": "%.0f 字/秒",
        "att_stream_qa.telemetry.glossary_hits": "命中 %lld 条词库",

        "att_stream_qa.reasoning.live": "正在深度推演文档证据…",
        "att_stream_qa.reasoning.title": "思考过程轨迹",
        "att_stream_qa.reasoning.chars": "%lld 字",
        "att_stream_qa.reasoning.toggle_expand": "展开",
        "att_stream_qa.reasoning.toggle_collapse": "收起",
        "att_stream_qa.streaming.waiting": "正在实时生成双语结论…",

        "att_stream_qa.evidence.title": "原文 / 译文双语证据对照",
        "att_stream_qa.evidence.original": "附件原文摘录",
        "att_stream_qa.evidence.translated": "精准译文",
        "att_stream_qa.evidence.section": "定位线索：%@",

        "att_stream_qa.fact.verified": "事实守卫：已核验 %lld 处数值/日期",
        "att_stream_qa.fact.unverified": "事实提示：请复核 %@",
        "att_stream_qa.fact.no_numeric": "事实守卫：无数值声明",

        "att_stream_qa.miner.title": "挖掘术语候选（%lld）",
        "att_stream_qa.miner.subtitle": "一键锁入本地 SQLite 术语词库，后续整封邮件与附件翻译自动复用。",
        "att_stream_qa.miner.lock": "锁入全局词库",
        "att_stream_qa.miner.locked": "已入库",
        "att_stream_qa.miner.preserve_tag": "保留原文",
        "att_stream_qa.miner.empty": "点击上方「从附件挖掘术语」或发起提问，即可自动提取专有名词候选。",

        "att_stream_qa.toast.md_copied": "已复制双语问答与证据到剪贴板。",
        "att_stream_qa.toast.compose_ready": "已将双语问答与引文填入写信草稿。",
        "att_stream_qa.toast.term_locked": "已将术语「%@」锁入 SQLite 词库。",
        "att_stream_qa.toast.terms_mined": "已从附件挖掘出 %lld 条专有名词候选。",

        "att_stream_qa.error.prefix": "流式问答失败：%@",
        "att_stream_qa.error.ai_disabled": "请在「设置 → AI 助手」中启用模型，或使用 --demo 模式体验。",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = AttachmentAiStudioL10n.resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
