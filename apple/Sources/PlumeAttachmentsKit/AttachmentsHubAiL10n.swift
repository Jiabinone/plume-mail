import Foundation
import PlumeModels

/// Symmetric EN / ZH-Hans localization dictionary for the Attachments Hub
/// Multi-Document AI Cross-Language Synthesizer & Comparison Matrix Studio.
public enum AttachmentsHubAiL10n: Sendable {
    public static func resolvedLocaleCode(from localeCode: String) -> String {
        localeCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let table = isZh ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        String(format: string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    public static let enTable: [String: String] = [
        // Hub Entry & Header
        "hub_ai.hub.open_button": "AI Cross-Doc Brief",
        "hub_ai.hub.open_help": "Synthesize 2–8 attachments across languages, compare terms, and draft bilingual follow-ups",
        "hub_ai.studio.title": "AI Cross-Doc Synthesizer & Matrix Studio",
        "hub_ai.studio.subtitle": "Compare 2–8 multi-language documents, flag commercial discrepancies, and draft verified bilingual follow-ups.",
        "hub_ai.studio.close": "Close",
        "hub_ai.studio.selected_count": "%lld / 8 selected",
        "hub_ai.studio.target_lang": "Parallel Language",
        "hub_ai.studio.glossary_pill": "%lld Glossary Locks",
        "hub_ai.studio.glossary_none": "No Glossary Locks",
        "hub_ai.studio.refresh": "Recompile",
        "hub_ai.studio.refresh_help": "Bypass 6h cache and run fresh cross-document AI analysis",

        // Badges
        "hub_ai.badge.live": "Live AI",
        "hub_ai.badge.demo": "Demo AI",
        "hub_ai.badge.cached": "Cached · 6h",
        "hub_ai.badge.local": "Local Heuristic",
        "hub_ai.badge.indexed": "Indexed",
        "hub_ai.badge.metadata_only": "Metadata Only",

        // Sidebar & Quick Grouping
        "hub_ai.sidebar.heading": "Document Package (2–8)",
        "hub_ai.sidebar.group_thread": "Same Thread",
        "hub_ai.sidebar.group_top5": "Top 5",
        "hub_ai.sidebar.group_docs": "PDF / Docs",
        "hub_ai.sidebar.group_demo": "Demo Bundle",
        "hub_ai.sidebar.group_clear": "Clear",
        "hub_ai.sidebar.index_btn": "Index",
        "hub_ai.sidebar.indexing": "Indexing…",
        "hub_ai.sidebar.empty": "No attachments match the current view. Load the Demo Bundle or adjust filters in Attachments Hub.",
        "hub_ai.sidebar.limit_hint": "Up to 8 documents per synthesis run.",
        "hub_ai.sidebar.compile_btn": "Compile Cross-Doc Matrix",
        "hub_ai.sidebar.recompile_btn": "Recompile Matrix",
        "hub_ai.sidebar.compiling": "Synthesizing across documents…",
        "hub_ai.sidebar.select_min_hint": "Select at least 2 documents to run cross-document synthesis.",

        // Tabs
        "hub_ai.tab.matrix": "Comparison & Brief",
        "hub_ai.tab.outreach": "Bilingual Outreach Draft",

        // Risk & Severity
        "hub_ai.risk.low": "Low Risk",
        "hub_ai.risk.medium": "Medium Risk",
        "hub_ai.risk.high": "High Risk",
        "hub_ai.severity.high": "High",
        "hub_ai.severity.medium": "Medium",
        "hub_ai.severity.low": "Low",

        // Drawer / Matrix View
        "hub_ai.matrix.empty_title": "Select 2–8 attachments on the left",
        "hub_ai.matrix.empty_subtitle": "Combine contracts, quotes, and schedules across languages to surface conflicts and draft verified bilingual follow-ups.",
        "hub_ai.matrix.summary_heading": "Executive Bilingual Synthesis",
        "hub_ai.matrix.display.bilingual": "Bilingual",
        "hub_ai.matrix.display.native": "Briefing",
        "hub_ai.matrix.display.parallel": "Parallel",
        "hub_ai.matrix.copy_md": "Copy Bilingual MD",
        "hub_ai.matrix.ai_disabled_notice": "Live AI is off — showing deterministic cross-document scan. Enable AI in Settings for full Responses API synthesis.",
        "hub_ai.matrix.open_settings": "AI Settings…",
        "hub_ai.matrix.discrepancies_heading": "Cross-Doc Discrepancy Radar (%lld)",
        "hub_ai.matrix.no_discrepancies": "No cross-document commercial or schedule conflicts flagged.",
        "hub_ai.matrix.resolution_label": "Action:",
        "hub_ai.matrix.missing_heading": "Missing Deliverables & Sign-Off Gaps",
        "hub_ai.matrix.table_heading": "Cross-Language Comparison Matrix (%lld)",
        "hub_ai.matrix.col_scope": "Scope",
        "hub_ai.matrix.col_commercial": "Commercial Terms",
        "hub_ai.matrix.col_dates": "Key Dates",
        "hub_ai.matrix.col_takeaway": "Translated Takeaway",

        // Fact Guard
        "hub_ai.factguard.passed": "Fact Guard · %1$lld/%2$lld facts preserved",
        "hub_ai.factguard.warning": "Fact Guard · %1$lld/%2$lld preserved (%3$lld missing)",
        "hub_ai.factguard.empty": "Fact Guard · No numeric/date tokens",
        "hub_ai.factguard.missing_prefix": "Verify missing source tokens:",

        // Outreach Tab
        "hub_ai.outreach.mode.executivePackageBrief": "Executive Package Brief",
        "hub_ai.outreach.mode.executivePackageBrief.desc": "Internal bilingual summary across all selected documents for leadership approval.",
        "hub_ai.outreach.mode.vendorDiscrepancyClarification": "Vendor Discrepancy Clarification",
        "hub_ai.outreach.mode.vendorDiscrepancyClarification.desc": "Ask counterparty to reconcile currency, Net terms, and missing attachments.",
        "hub_ai.outreach.mode.signOffChecklist": "Legal / Procurement Sign-Off Checklist",
        "hub_ai.outreach.mode.signOffChecklist.desc": "Structured pre-signature verification checklist citing document gaps and risks.",
        "hub_ai.outreach.generate": "Generate Bilingual Draft",
        "hub_ai.outreach.regenerate": "Regenerate Draft",
        "hub_ai.outreach.generating": "Drafting outreach & back-translation…",
        "hub_ai.outreach.need_synthesis": "Compile the comparison matrix first to generate a grounded bilingual outreach draft.",
        "hub_ai.outreach.draft_card": "Target-Language Email (%@)",
        "hub_ai.outreach.subject_label": "Subject",
        "hub_ai.outreach.body_label": "Body",
        "hub_ai.outreach.back_card": "Back-Translation Verification (%@)",
        "hub_ai.outreach.back_hint": "Verify factual nuance before sending.",
        "hub_ai.outreach.copy_bilingual": "Copy Bilingual Note",
        "hub_ai.outreach.open_compose": "Open in Compose",

        // Feedback & Markdown
        "hub_ai.toast.md_copied": "Copied bilingual cross-doc Markdown report.",
        "hub_ai.toast.draft_copied": "Copied bilingual outreach draft.",
        "hub_ai.toast.compose_ready": "Cross-doc bilingual draft loaded into Compose.",
        "hub_ai.error.prefix": "Cross-doc AI error: %@",
        "hub_ai.md.title": "# Attachments Hub Cross-Doc Bilingual Brief",
        "hub_ai.md.docs_heading": "## Source Documents",
        "hub_ai.md.summary_heading": "## Executive Bilingual Synthesis",
        "hub_ai.md.discrepancies_heading": "## Discrepancy Radar",
        "hub_ai.md.missing_heading": "## Missing Deliverables",
        "hub_ai.md.matrix_heading": "## Comparison Matrix",
    ]

    public static let zhHansTable: [String: String] = [
        // Hub Entry & Header
        "hub_ai.hub.open_button": "AI 跨文档编译",
        "hub_ai.hub.open_help": "跨语种综合比对 2–8 份附件、识别条款与金额冲突并生成双语追问邮件",
        "hub_ai.studio.title": "附件中心 · 多文档 AI 跨语种综合编译工作室",
        "hub_ai.studio.subtitle": "横向对比 2–8 份多语种附件，自动识别金额/账期冲突并生成带回译核验的双语汇报。",
        "hub_ai.studio.close": "关闭",
        "hub_ai.studio.selected_count": "已选 %lld / 8 份",
        "hub_ai.studio.target_lang": "平行译文语种",
        "hub_ai.studio.glossary_pill": "已启用 %lld 条术语锁",
        "hub_ai.studio.glossary_none": "未启用术语锁",
        "hub_ai.studio.refresh": "强制重算",
        "hub_ai.studio.refresh_help": "跳过 6 小时缓存，重新调用 AI 编译",

        // Badges
        "hub_ai.badge.live": "实时 AI",
        "hub_ai.badge.demo": "演示 AI",
        "hub_ai.badge.cached": "已缓存 · 6h",
        "hub_ai.badge.local": "本地扫描",
        "hub_ai.badge.indexed": "已索引正文",
        "hub_ai.badge.metadata_only": "仅元数据",

        // Sidebar & Quick Grouping
        "hub_ai.sidebar.heading": "待编译文档包（2–8 份）",
        "hub_ai.sidebar.group_thread": "同会话全部",
        "hub_ai.sidebar.group_top5": "前 5 份",
        "hub_ai.sidebar.group_docs": "文档/PDF 优先",
        "hub_ai.sidebar.group_demo": "三语演示包",
        "hub_ai.sidebar.group_clear": "清除选择",
        "hub_ai.sidebar.index_btn": "提取正文",
        "hub_ai.sidebar.indexing": "索引中…",
        "hub_ai.sidebar.empty": "当前视图暂无附件，可加载「三语演示包」或调整附件中心筛选条件。",
        "hub_ai.sidebar.limit_hint": "单次跨文档综合编译最多支持 8 份附件。",
        "hub_ai.sidebar.compile_btn": "开始跨文档编译",
        "hub_ai.sidebar.recompile_btn": "重新编译矩阵",
        "hub_ai.sidebar.compiling": "正在跨语种综合编译…",
        "hub_ai.sidebar.select_min_hint": "请至少选择 2 份文档以启动跨文档综合编译。",

        // Tabs
        "hub_ai.tab.matrix": "比对矩阵与摘要",
        "hub_ai.tab.outreach": "双语汇报与追问草稿",

        // Risk & Severity
        "hub_ai.risk.low": "低风险",
        "hub_ai.risk.medium": "中风险",
        "hub_ai.risk.high": "高风险",
        "hub_ai.severity.high": "高危冲突",
        "hub_ai.severity.medium": "中度差异",
        "hub_ai.severity.low": "提示",

        // Drawer / Matrix View
        "hub_ai.matrix.empty_title": "请在左侧勾选 2–8 份附件",
        "hub_ai.matrix.empty_subtitle": "组合跨语种合同、报价单与排期表，自动标出金额/账期矛盾并生成带回译核验的邮件。",
        "hub_ai.matrix.summary_heading": "双语执行摘要",
        "hub_ai.matrix.display.bilingual": "双语对照",
        "hub_ai.matrix.display.native": "主摘要",
        "hub_ai.matrix.display.parallel": "平行译文",
        "hub_ai.matrix.copy_md": "复制双语 Markdown",
        "hub_ai.matrix.ai_disabled_notice": "当前未开启实时 AI —— 已展示确定性本地扫描结果；开启 AI 设置可使用完整 Responses API 综合编译。",
        "hub_ai.matrix.open_settings": "前往 AI 设置…",
        "hub_ai.matrix.discrepancies_heading": "跨文档冲突雷达（%lld）",
        "hub_ai.matrix.no_discrepancies": "暂未检测到跨文档金额、账期或交期冲突。",
        "hub_ai.matrix.resolution_label": "建议处理：",
        "hub_ai.matrix.missing_heading": "缺失交付物与签署缺口",
        "hub_ai.matrix.table_heading": "跨语种横向比对矩阵（%lld）",
        "hub_ai.matrix.col_scope": "范围 / 标的",
        "hub_ai.matrix.col_commercial": "商务条款（金额/账期）",
        "hub_ai.matrix.col_dates": "关键节点",
        "hub_ai.matrix.col_takeaway": "双语核心提炼",

        // Fact Guard
        "hub_ai.factguard.passed": "Fact Guard · %1$lld/%2$lld 关键事实已保真",
        "hub_ai.factguard.warning": "Fact Guard · %1$lld/%2$lld 已保真（%3$lld 项待复核）",
        "hub_ai.factguard.empty": "Fact Guard · 源文档无显著数值或日期",
        "hub_ai.factguard.missing_prefix": "请复核未出现在输出中的源事实：",

        // Outreach Tab
        "hub_ai.outreach.mode.executivePackageBrief": "内部高管双语汇总结论",
        "hub_ai.outreach.mode.executivePackageBrief.desc": "面向内部管理层的多文档双语汇总简报与审批结论。",
        "hub_ai.outreach.mode.vendorDiscrepancyClarification": "供应商差异澄清追问",
        "hub_ai.outreach.mode.vendorDiscrepancyClarification.desc": "针对币种、账期不一致及缺失附表向供应商发函核对。",
        "hub_ai.outreach.mode.signOffChecklist": "法务 / 采购签署核验清单",
        "hub_ai.outreach.mode.signOffChecklist.desc": "引用各文档风险点与缺口，生成签署前逐项核验邮件。",
        "hub_ai.outreach.generate": "生成双语外发草稿",
        "hub_ai.outreach.regenerate": "重新生成草稿",
        "hub_ai.outreach.generating": "正在生成目标语种邮件与母语回译…",
        "hub_ai.outreach.need_synthesis": "请先完成左侧跨文档矩阵编译，再生成有据可依的双语邮件草稿。",
        "hub_ai.outreach.draft_card": "目标语种草稿（%@）",
        "hub_ai.outreach.subject_label": "邮件主题",
        "hub_ai.outreach.body_label": "正文内容",
        "hub_ai.outreach.back_card": "即时回译核验（%@）",
        "hub_ai.outreach.back_hint": "发送前核对语气与金额细节是否准确。",
        "hub_ai.outreach.copy_bilingual": "复制双语全文",
        "hub_ai.outreach.open_compose": "在写信窗口打开",

        // Feedback & Markdown
        "hub_ai.toast.md_copied": "已复制双语跨文档比对 Markdown 报告。",
        "hub_ai.toast.draft_copied": "已复制双语邮件与回译对照文本。",
        "hub_ai.toast.compose_ready": "跨文档双语草稿已填入写信窗口。",
        "hub_ai.error.prefix": "跨文档 AI 编译失败：%@",
        "hub_ai.md.title": "# 附件中心跨文档双语综合编译报告",
        "hub_ai.md.docs_heading": "## 参与编译文档",
        "hub_ai.md.summary_heading": "## 双语执行摘要",
        "hub_ai.md.discrepancies_heading": "## 跨文档冲突雷达",
        "hub_ai.md.missing_heading": "## 缺失交付物与缺口",
        "hub_ai.md.matrix_heading": "## 横向比对矩阵",
    ]
}
