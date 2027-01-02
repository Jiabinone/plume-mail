import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for the
/// Nested `.eml` AI Bilingual Forensic Decoder & Cross-Language Escalation Studio.
public enum NestedEmlAiL10n: Sendable {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let table = isZh ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        String(
            format: string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    public static let enTable: [String: String] = [
        // Header Toggle & Drawer Chrome
        "nested_eml_ai.header.toggle": "AI Decoder",
        "nested_eml_ai.header.toggle_help": "Open AI Bilingual Forensic Decoder & Escalation Studio",
        "nested_eml_ai.drawer.title": "AI Bilingual Decoder",
        "nested_eml_ai.drawer.language_label": "Reading language",
        "nested_eml_ai.drawer.refresh_help": "Re-run AI analysis or translation",
        "nested_eml_ai.drawer.close_help": "Close AI Decoder drawer",
        "nested_eml_ai.drawer.retry": "Retry",

        // Drawer Tabs
        "nested_eml_ai.tab.brief": "Forensic Brief",
        "nested_eml_ai.tab.bilingual": "Bilingual Reader",

        // Status Badges & AI-Disabled Banner
        "nested_eml_ai.badge.cached": "Cached",
        "nested_eml_ai.badge.demo": "Demo AI",
        "nested_eml_ai.badge.local": "Local Scan",
        "nested_eml_ai.badge.live": "Live AI",
        "nested_eml_ai.badge.source_lang": "Detected: %@",
        "nested_eml_ai.ai_disabled.banner": "AI is disabled — showing local header & text forensics. Enable AI for full bilingual decoding.",
        "nested_eml_ai.ai_disabled.open_settings": "Open AI Settings…",

        // Risk Levels
        "nested_eml_ai.risk.safe": "Verified Safe",
        "nested_eml_ai.risk.caution": "Review Needed",
        "nested_eml_ai.risk.highRisk": "High Risk",
        "nested_eml_ai.risk.critical": "Critical Alert",

        // Fact Categories
        "nested_eml_ai.fact_cat.amount": "Amount",
        "nested_eml_ai.fact_cat.deadline": "Date / Deadline",
        "nested_eml_ai.fact_cat.commitment": "Commitment",
        "nested_eml_ai.fact_cat.identity": "Identity",
        "nested_eml_ai.fact_cat.security": "Security",
        "nested_eml_ai.fact_cat.attachment": "Attachment",

        // Forensic Brief View
        "nested_eml_ai.brief.loading": "Decoding headers, authenticity signals, and key claims…",
        "nested_eml_ai.brief.empty": "Run AI Decoder to inspect authenticity signals and key claims.",
        "nested_eml_ai.brief.run_now": "Run Forensic Decode",
        "nested_eml_ai.brief.security_heading": "Authenticity & Security Verdict",
        "nested_eml_ai.brief.summary_heading": "Executive Summary",
        "nested_eml_ai.brief.facts_heading": "Extracted Evidence (%1$lld selected / %2$lld)",
        "nested_eml_ai.brief.facts_hint": "Check facts to cite in your reply or escalation draft",
        "nested_eml_ai.brief.no_facts": "No structured claims or security anomalies extracted.",
        "nested_eml_ai.brief.actions_heading": "Recommended Next Steps",
        "nested_eml_ai.brief.copy_md": "Copy Bilingual MD",
        "nested_eml_ai.brief.draft_cta": "Draft Bilingual Reply / Escalation",

        // Bilingual Reader View
        "nested_eml_ai.bilingual.mode.interleaved": "Interleaved",
        "nested_eml_ai.bilingual.mode.translationOnly": "Translation Only",
        "nested_eml_ai.bilingual.loading": "Translating nested email paragraphs with glossary…",
        "nested_eml_ai.bilingual.empty": "Generate a paragraph-level bilingual view with glossary enforcement.",
        "nested_eml_ai.bilingual.run_now": "Translate Paragraphs",
        "nested_eml_ai.bilingual.glossary_badge": "%lld glossary terms active",
        "nested_eml_ai.bilingual.subject_label": "Translated Subject",
        "nested_eml_ai.bilingual.original_label": "Original",
        "nested_eml_ai.bilingual.translated_label": "Translation",
        "nested_eml_ai.bilingual.truncated_notice": "Long body truncated to the first 24 paragraphs (10,000 chars) for fast translation.",
        "nested_eml_ai.bilingual.chunk_progress": "Translating chunk %1$lld of %2$lld…",
        "nested_eml_ai.bilingual.ai_disabled_empty": "Enable AI in Settings to run live paragraph-by-paragraph bilingual translation.",
        "nested_eml_ai.bilingual.copy_md": "Copy Bilingual Markdown",

        // Escalation Studio Sheet
        "nested_eml_ai.escalation.title": "Cross-Language Reply & Escalation Studio",
        "nested_eml_ai.escalation.subtitle": "Draft an evidence-backed response with native back-translation and fact verification.",
        "nested_eml_ai.escalation.close": "Close",
        "nested_eml_ai.escalation.intent_heading": "Response Goal",
        "nested_eml_ai.escalation.tone_heading": "Tone",
        "nested_eml_ai.escalation.language_heading": "Draft Language",
        "nested_eml_ai.escalation.detected_hint": "Source: %@",
        "nested_eml_ai.escalation.facts_heading": "Evidence to Cite (%1$lld / %2$lld)",
        "nested_eml_ai.escalation.select_all": "All",
        "nested_eml_ai.escalation.clear_all": "None",
        "nested_eml_ai.escalation.no_facts": "No extracted facts available; draft will cite the nested email metadata.",
        "nested_eml_ai.escalation.generate": "Generate Draft",
        "nested_eml_ai.escalation.regenerate": "Regenerate Draft",
        "nested_eml_ai.escalation.generating": "Drafting cross-language response & back-translation…",
        "nested_eml_ai.escalation.draft_heading": "Target Draft (%@)",
        "nested_eml_ai.escalation.recipient_label": "To",
        "nested_eml_ai.escalation.recipient_placeholder": "Enter recipient email address…",
        "nested_eml_ai.escalation.reply_to_warning": "Reply-To domain mismatch detected; defaulting to verified From address.",
        "nested_eml_ai.escalation.subject_label": "Subject",
        "nested_eml_ai.escalation.body_label": "Message Body",
        "nested_eml_ai.escalation.back_heading": "Native Back-Translation (%@)",
        "nested_eml_ai.escalation.back_hint": "Verify nuance before sending",
        "nested_eml_ai.escalation.guard_heading": "Evidence Fact Guard",
        "nested_eml_ai.escalation.guard_summary": "%1$lld / %2$lld preserved",
        "nested_eml_ai.escalation.guard_empty": "No verbatim evidence tokens selected for verification.",
        "nested_eml_ai.escalation.guard_preserved": "OK",
        "nested_eml_ai.escalation.guard_missing": "Missing",
        "nested_eml_ai.escalation.copy_draft": "Copy Draft",
        "nested_eml_ai.escalation.open_compose": "Open in Compose",
        "nested_eml_ai.escalation.copied": "Draft copied to clipboard.",
        "nested_eml_ai.escalation.toast_compose": "Escalation draft loaded into Compose.",

        // Intents
        "nested_eml_ai.intent.replyOriginal": "Reply to Original Sender",
        "nested_eml_ai.intent.replyOriginal.desc": "Respond directly to the original author in their language.",
        "nested_eml_ai.intent.internalEscalation": "Internal Escalation",
        "nested_eml_ai.intent.internalEscalation.desc": "Brief finance, legal, or leadership with quoted proof.",
        "nested_eml_ai.intent.securityReport": "Compliance / Security Report",
        "nested_eml_ai.intent.securityReport.desc": "Report spoofing, Reply-To mismatch, or auth anomalies.",
        "nested_eml_ai.intent.requestClarification": "Request Clarification / Proof",
        "nested_eml_ai.intent.requestClarification.desc": "Ask for out-of-band confirmation before acting.",

        // Tones
        "nested_eml_ai.tone.executive": "Executive",
        "nested_eml_ai.tone.diplomatic": "Diplomatic",
        "nested_eml_ai.tone.firm": "Firm",
        "nested_eml_ai.tone.legalFormal": "Legal Formal",

        // Feedback & Errors & Markdown Export
        "nested_eml_ai.feedback.copied_md": "Copied bilingual forensic brief & translation Markdown.",
        "nested_eml_ai.error.generic": "AI Decoder error: %@",
        "nested_eml_ai.error.empty_body": "No readable text found in this nested email.",
        "nested_eml_ai.md.title": "Nested Email AI Bilingual Forensic Brief",
        "nested_eml_ai.md.file": "Attachment",
        "nested_eml_ai.md.risk": "Risk Verdict",
        "nested_eml_ai.md.security": "Authenticity & Security",
        "nested_eml_ai.md.facts": "Key Extracted Evidence",
        "nested_eml_ai.md.actions": "Recommended Actions",
        "nested_eml_ai.md.bilingual_body": "Bilingual Paragraph Translation",
    ]

    public static let zhHansTable: [String: String] = [
        // Header Toggle & Drawer Chrome
        "nested_eml_ai.header.toggle": "AI 双语解码",
        "nested_eml_ai.header.toggle_help": "打开 AI 双语取证解码与跨语言升级回复工作台",
        "nested_eml_ai.drawer.title": "AI 双语取证解码",
        "nested_eml_ai.drawer.language_label": "阅读语言",
        "nested_eml_ai.drawer.refresh_help": "重新执行 AI 取证分析或双语翻译",
        "nested_eml_ai.drawer.close_help": "收起 AI 解码侧栏",
        "nested_eml_ai.drawer.retry": "重试",

        // Drawer Tabs
        "nested_eml_ai.tab.brief": "取证简报",
        "nested_eml_ai.tab.bilingual": "双语对照",

        // Status Badges & AI-Disabled Banner
        "nested_eml_ai.badge.cached": "已缓存",
        "nested_eml_ai.badge.demo": "演示 AI",
        "nested_eml_ai.badge.local": "本地取证",
        "nested_eml_ai.badge.live": "实时 AI",
        "nested_eml_ai.badge.source_lang": "源语言：%@",
        "nested_eml_ai.ai_disabled.banner": "AI 当前未启用，已展示本地邮件头与正文取证结果。开启 AI 可获得完整双语解码。",
        "nested_eml_ai.ai_disabled.open_settings": "打开 AI 设置…",

        // Risk Levels
        "nested_eml_ai.risk.safe": "校验安全",
        "nested_eml_ai.risk.caution": "建议复核",
        "nested_eml_ai.risk.highRisk": "高风险",
        "nested_eml_ai.risk.critical": "严重告警",

        // Fact Categories
        "nested_eml_ai.fact_cat.amount": "金额",
        "nested_eml_ai.fact_cat.deadline": "日期/截止",
        "nested_eml_ai.fact_cat.commitment": "承诺条款",
        "nested_eml_ai.fact_cat.identity": "身份/发件人",
        "nested_eml_ai.fact_cat.security": "安全信号",
        "nested_eml_ai.fact_cat.attachment": "嵌套附件",

        // Forensic Brief View
        "nested_eml_ai.brief.loading": "正在解析邮件头鉴权信号、转发链与关键声明…",
        "nested_eml_ai.brief.empty": "点击下方按钮运行 AI 双语取证与安全解读。",
        "nested_eml_ai.brief.run_now": "运行 AI 取证解码",
        "nested_eml_ai.brief.security_heading": "真实性与安全结论",
        "nested_eml_ai.brief.summary_heading": "执行摘要",
        "nested_eml_ai.brief.facts_heading": "关键取证条目（已选 %1$lld / 共 %2$lld）",
        "nested_eml_ai.brief.facts_hint": "勾选条目后可在起草回复或升级邮件时自动引用并校验",
        "nested_eml_ai.brief.no_facts": "未提取到明确金额、日期或安全异常条目。",
        "nested_eml_ai.brief.actions_heading": "建议下一步行动",
        "nested_eml_ai.brief.copy_md": "复制双语 Markdown",
        "nested_eml_ai.brief.draft_cta": "起草跨语言回复 / 升级邮件",

        // Bilingual Reader View
        "nested_eml_ai.bilingual.mode.interleaved": "双语对照",
        "nested_eml_ai.bilingual.mode.translationOnly": "仅看译文",
        "nested_eml_ai.bilingual.loading": "正在按段落生成双语对照并应用术语表…",
        "nested_eml_ai.bilingual.empty": "生成逐段双语对照视图，自动保留术语表关键专有名词。",
        "nested_eml_ai.bilingual.run_now": "开始逐段翻译",
        "nested_eml_ai.bilingual.glossary_badge": "已生效 %lld 条术语",
        "nested_eml_ai.bilingual.subject_label": "主题译文",
        "nested_eml_ai.bilingual.original_label": "原文",
        "nested_eml_ai.bilingual.translated_label": "译文",
        "nested_eml_ai.bilingual.truncated_notice": "正文较长，已安全截断至前 24 段（10,000 字符）以保证快速翻译。",
        "nested_eml_ai.bilingual.chunk_progress": "正在分片翻译第 %1$lld / %2$lld 块…",
        "nested_eml_ai.bilingual.ai_disabled_empty": "请在设置中启用 AI 以运行逐段实时双语翻译。",
        "nested_eml_ai.bilingual.copy_md": "复制双语 Markdown",

        // Escalation Studio Sheet
        "nested_eml_ai.escalation.title": "跨语言取证回复与升级工作台",
        "nested_eml_ai.escalation.subtitle": "基于嵌套邮件取证事实生成目标语言草稿，附带母语回译核对与事实保真校验。",
        "nested_eml_ai.escalation.close": "关闭",
        "nested_eml_ai.escalation.intent_heading": "处理意图",
        "nested_eml_ai.escalation.tone_heading": "沟通语气",
        "nested_eml_ai.escalation.language_heading": "草稿目标语言",
        "nested_eml_ai.escalation.detected_hint": "原邮件：%@",
        "nested_eml_ai.escalation.facts_heading": "引用证据条目（%1$lld / %2$lld）",
        "nested_eml_ai.escalation.select_all": "全选",
        "nested_eml_ai.escalation.clear_all": "清空",
        "nested_eml_ai.escalation.no_facts": "暂无可勾选条目，草稿将自动引用当前嵌套邮件的基础元数据。",
        "nested_eml_ai.escalation.generate": "生成草稿",
        "nested_eml_ai.escalation.regenerate": "重新生成",
        "nested_eml_ai.escalation.generating": "正在生成目标语言草稿与母语回译核对…",
        "nested_eml_ai.escalation.draft_heading": "目标语言草稿（%@）",
        "nested_eml_ai.escalation.recipient_label": "收件人",
        "nested_eml_ai.escalation.recipient_placeholder": "输入收件人邮箱地址…",
        "nested_eml_ai.escalation.reply_to_warning": "检测到 Reply-To 域名异常，已自动忽略并默认填入经过核验的 From 发件人地址。",
        "nested_eml_ai.escalation.subject_label": "邮件主题",
        "nested_eml_ai.escalation.body_label": "邮件正文",
        "nested_eml_ai.escalation.back_heading": "母语回译核对（%@）",
        "nested_eml_ai.escalation.back_hint": "发送前核对语义与分寸",
        "nested_eml_ai.escalation.guard_heading": "关键事实保真守卫",
        "nested_eml_ai.escalation.guard_summary": "已保留 %1$lld / %2$lld",
        "nested_eml_ai.escalation.guard_empty": "当前未选中需要校验的原文关键证据标识。",
        "nested_eml_ai.escalation.guard_preserved": "已保留",
        "nested_eml_ai.escalation.guard_missing": "缺失",
        "nested_eml_ai.escalation.copy_draft": "复制草稿",
        "nested_eml_ai.escalation.open_compose": "导入写信窗口",
        "nested_eml_ai.escalation.copied": "草稿已复制到剪贴板。",
        "nested_eml_ai.escalation.toast_compose": "已将跨语言草稿载入写信窗口。",

        // Intents
        "nested_eml_ai.intent.replyOriginal": "回复原始发件人",
        "nested_eml_ai.intent.replyOriginal.desc": "使用对方母语直接回复原始发件人并引用关键条款。",
        "nested_eml_ai.intent.internalEscalation": "内部升级汇报",
        "nested_eml_ai.intent.internalEscalation.desc": "向财务、法务或管理层摘要汇报并附原始证据。",
        "nested_eml_ai.intent.securityReport": "合规与安全上报",
        "nested_eml_ai.intent.securityReport.desc": "上报发件伪造、Reply-To 域名不匹配或鉴权异常。",
        "nested_eml_ai.intent.requestClarification": "请求澄清与核验",
        "nested_eml_ai.intent.requestClarification.desc": "要求对方在付款或审批前提供带外核验凭证。",

        // Tones
        "nested_eml_ai.tone.executive": "高管精炼",
        "nested_eml_ai.tone.diplomatic": "委婉外交",
        "nested_eml_ai.tone.firm": "坚定明确",
        "nested_eml_ai.tone.legalFormal": "法务正式",

        // Feedback & Errors & Markdown Export
        "nested_eml_ai.feedback.copied_md": "已复制双语取证简报与对照译文（Markdown）。",
        "nested_eml_ai.error.generic": "AI 解码出错：%@",
        "nested_eml_ai.error.empty_body": "该嵌套邮件中未提取到可翻译的正文内容。",
        "nested_eml_ai.md.title": "嵌套邮件 AI 双语取证简报",
        "nested_eml_ai.md.file": "附件文件",
        "nested_eml_ai.md.risk": "风险结论",
        "nested_eml_ai.md.security": "真实性与安全解读",
        "nested_eml_ai.md.facts": "提取的关键证据",
        "nested_eml_ai.md.actions": "建议后续步骤",
        "nested_eml_ai.md.bilingual_body": "正文双语逐段对照",
    ]
}
