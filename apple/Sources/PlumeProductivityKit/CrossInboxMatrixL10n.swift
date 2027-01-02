import Foundation

/// Symmetric EN / ZH-Hans localization strings for the Cross-Inbox AI Bilingual Comparison Matrix
/// & Multi-Thread Research Studio (`cross_matrix.*`).
public enum CrossInboxMatrixL10n {
    public static func resolvedLocale(from raw: String) -> String {
        raw.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocale(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }

    public static var allEnKeys: Set<String> { Set(en.keys) }
    public static var allZhKeys: Set<String> { Set(zhHans.keys) }

    private static let en: [String: String] = [
        // Trigger
        "cross_matrix.trigger.title": "Compare Matrix",
        "cross_matrix.trigger.help": "Synthesize multi-language emails into a side-by-side bilingual comparison matrix",
        "cross_matrix.trigger.a11y": "Open Cross-Inbox Bilingual Comparison Matrix Studio",

        // Studio Header & Banners
        "cross_matrix.studio.title": "Cross-Inbox Bilingual Matrix Studio",
        "cross_matrix.studio.subtitle": "Auto-recall multilingual threads, stream Responses API reasoning, and export cited bilingual matrices.",
        "cross_matrix.studio.badge.live": "Live Stream",
        "cross_matrix.studio.badge.demo": "Demo Studio",
        "cross_matrix.studio.badge.streaming": "Streaming…",
        "cross_matrix.studio.badge.glossary": "%d glossary terms",
        "cross_matrix.studio.close": "Close",
        "cross_matrix.studio.ai_disabled_title": "AI Assistant is disabled",
        "cross_matrix.studio.ai_disabled_desc": "Configure an AI provider in Settings → AI to run live cross-inbox matrix synthesis, or switch to Demo Mode.",
        "cross_matrix.studio.open_ai_settings": "Open AI Settings",

        // Presets
        "cross_matrix.preset.vendor_quotes.title": "Vendor Quotes & SLA",
        "cross_matrix.preset.vendor_quotes.subtitle": "Compare pricing, SLA uptime, lead time & hidden risks",
        "cross_matrix.preset.vendor_quotes.query": "Compare vendor quotes, total cost, SLA uptime, delivery timeline, and key contract risks across emails.",
        "cross_matrix.preset.project_milestones.title": "Cross-Team Milestones",
        "cross_matrix.preset.project_milestones.subtitle": "Align regional owners, dates, blockers & escalations",
        "cross_matrix.preset.project_milestones.query": "Synthesize project milestones, regional status, blockers, owners, and next deadlines across teams.",
        "cross_matrix.preset.contract_terms.title": "Contract & Approval Terms",
        "cross_matrix.preset.contract_terms.subtitle": "Spot indemnity, auto-renewal, notice windows & gaps",
        "cross_matrix.preset.contract_terms.query": "Compare contract and approval clauses including liability caps, renewal terms, payment conditions, and missing obligations.",
        "cross_matrix.preset.executive_pulse.title": "Multilingual High-Priority Pulse",
        "cross_matrix.preset.executive_pulse.subtitle": "Executive radar across EN / ZH / JA / DE / FR threads",
        "cross_matrix.preset.executive_pulse.query": "Build an executive comparison matrix of this week's highest-priority multilingual threads, decisions needed, and risks.",

        // Controls & Recall Strip
        "cross_matrix.controls.query_placeholder": "Enter a cross-inbox research question (e.g. compare cloud quotes & SLA)…",
        "cross_matrix.controls.output_language": "Output",
        "cross_matrix.controls.generate": "Generate Matrix",
        "cross_matrix.controls.regenerate": "Re-synthesize",
        "cross_matrix.controls.stop": "Stop",
        "cross_matrix.controls.refresh_recall": "Re-recall",
        "cross_matrix.controls.recall_header": "Recalled Sources (%d/%d selected)",
        "cross_matrix.controls.recall_empty": "No matching emails found in current inbox. Adjust keywords or enable Demo Mode.",
        "cross_matrix.controls.select_all": "Select All",
        "cross_matrix.controls.clear_selection": "Clear",
        "cross_matrix.controls.min_selection_hint": "Select at least 1 email source to synthesize.",

        // Streaming & Reasoning Trace
        "cross_matrix.stream.reasoning_live": "Reasoning live…",
        "cross_matrix.stream.reasoning_title": "Responses API Reasoning Trace",
        "cross_matrix.stream.reasoning_chars": "%d chars",
        "cross_matrix.stream.reasoning_waiting": "Waiting for reasoning tokens…",
        "cross_matrix.stream.preview_title": "Live Streaming Synthesis",
        "cross_matrix.stream.preview_waiting": "Connecting to stream and reading recalled multilingual emails…",
        "cross_matrix.stream.ttft": "TTFT %dms",
        "cross_matrix.stream.speed": "%.0f ch/s",
        "cross_matrix.stream.elapsed": "%.1fs",
        "cross_matrix.stream.stopped_note": "Stream stopped early — rendered best available matrix.",
        "cross_matrix.stream.empty_title": "Ready for Cross-Inbox Bilingual Matrix",
        "cross_matrix.stream.empty_subtitle": "Pick a research preset or type your own question above, adjust the recalled email chips, and click Generate Matrix.",

        // Matrix Table & Decision Card
        "cross_matrix.table.recommendation_title": "Executive Decision Brief",
        "cross_matrix.table.winner_label": "Recommended",
        "cross_matrix.table.risk_label": "Highest Risk",
        "cross_matrix.table.display_mode": "Cell Mode",
        "cross_matrix.table.mode.bilingual": "Bilingual",
        "cross_matrix.table.mode.target_only": "Target Only",
        "cross_matrix.table.criterion_header": "Dimension",
        "cross_matrix.table.open_email_help": "Jump to original email [#%d]",
        "cross_matrix.table.demo_preview_title": "Demo Source Excerpt [#%d]",
        "cross_matrix.table.open_questions_title": "Follow-Up Questions & Missing Gaps (%d)",
        "cross_matrix.table.status.best": "Best",
        "cross_matrix.table.status.risk": "Risk",
        "cross_matrix.table.status.missing": "Missing",
        "cross_matrix.table.status.neutral": "Neutral",
        "cross_matrix.table.no_rows": "No structured comparison rows parsed yet.",

        // Export & Compose Handoff
        "cross_matrix.export.copy_markdown": "Copy Markdown",
        "cross_matrix.export.copy_csv": "Copy CSV",
        "cross_matrix.export.draft_brief": "Draft Executive Email",
        "cross_matrix.toast.markdown_copied": "Comparison matrix Markdown copied",
        "cross_matrix.toast.csv_copied": "Comparison matrix CSV copied",
        "cross_matrix.toast.compose_ready": "Executive bilingual brief loaded in Compose",
        "cross_matrix.toast.demo_citation_fallback": "Opened closest inbox message for demo citation",
        "cross_matrix.compose.subject_prefix": "[Bilingual Matrix Brief]",
        "cross_matrix.compose.section_summary": "1. Executive Summary",
        "cross_matrix.compose.section_matrix": "2. Bilingual Comparison Matrix",
        "cross_matrix.compose.section_questions": "3. Open Questions & Follow-ups",
        "cross_matrix.compose.section_sources": "4. Cited Sources",
    ]

    private static let zhHans: [String: String] = [
        // Trigger
        "cross_matrix.trigger.title": "双语对比矩阵",
        "cross_matrix.trigger.help": "将多封跨语种邮件流式综合为双语横向对比矩阵",
        "cross_matrix.trigger.a11y": "打开跨邮件 AI 双语对比矩阵工作室",

        // Studio Header & Banners
        "cross_matrix.studio.title": "跨邮件 AI 双语对比矩阵工作室",
        "cross_matrix.studio.subtitle": "自动召回多语种关联邮件，实时流式对比推理，支持可点引用溯源与双语研报导出。",
        "cross_matrix.studio.badge.live": "实时流式",
        "cross_matrix.studio.badge.demo": "演示模式",
        "cross_matrix.studio.badge.streaming": "流式生成中…",
        "cross_matrix.studio.badge.glossary": "已注入 %d 条术语",
        "cross_matrix.studio.close": "关闭",
        "cross_matrix.studio.ai_disabled_title": "尚未启用 AI 助手",
        "cross_matrix.studio.ai_disabled_desc": "请在「设置 → AI 助手」配置模型接口以运行实时跨邮件对比，或开启演示模式体验。",
        "cross_matrix.studio.open_ai_settings": "前往 AI 设置",

        // Presets
        "cross_matrix.preset.vendor_quotes.title": "供应商报价与 SLA 对比",
        "cross_matrix.preset.vendor_quotes.subtitle": "横向对比单价、SLA 可用性、交付周期与隐性风险",
        "cross_matrix.preset.vendor_quotes.query": "横向对比各供应商报价、总成本、SLA 可用性、交付周期与核心履约风险。",
        "cross_matrix.preset.project_milestones.title": "跨团队里程碑与风险矩阵",
        "cross_matrix.preset.project_milestones.subtitle": "对齐各地区负责人、上线节点、阻塞项与升级路径",
        "cross_matrix.preset.project_milestones.query": "梳理各地区团队当前里程碑进度、阻塞风险、负责人与下周关键截止时间。",
        "cross_matrix.preset.contract_terms.title": "合同/审批关键条款比对",
        "cross_matrix.preset.contract_terms.subtitle": "比对赔偿上限、自动续约、通知期与缺失条款",
        "cross_matrix.preset.contract_terms.query": "逐项比对合同与审批邮件中的责任上限、续约条款、付款条件及缺失承诺。",
        "cross_matrix.preset.executive_pulse.title": "本周多语种高优议题全景",
        "cross_matrix.preset.executive_pulse.subtitle": "全景汇总 EN / ZH / JA / DE / FR 高优来信诉求与决策项",
        "cross_matrix.preset.executive_pulse.query": "生成本周多语种高优先级邮件全景对比矩阵，提炼待拍板事项与风险。",

        // Controls & Recall Strip
        "cross_matrix.controls.query_placeholder": "输入跨邮件研究命题（如：对比三家云厂商报价、SLA 与合规条款）…",
        "cross_matrix.controls.output_language": "输出语言",
        "cross_matrix.controls.generate": "流式生成矩阵",
        "cross_matrix.controls.regenerate": "重新生成",
        "cross_matrix.controls.stop": "停止生成",
        "cross_matrix.controls.refresh_recall": "重新召回",
        "cross_matrix.controls.recall_header": "自动召回语料（已选 %d/%d 封）",
        "cross_matrix.controls.recall_empty": "当前收件箱暂无匹配邮件，请调整关键词或切换演示模式。",
        "cross_matrix.controls.select_all": "全选",
        "cross_matrix.controls.clear_selection": "清空",
        "cross_matrix.controls.min_selection_hint": "请至少勾选 1 封邮件语料以开始对比分析。",

        // Streaming & Reasoning Trace
        "cross_matrix.stream.reasoning_live": "深度推理中…",
        "cross_matrix.stream.reasoning_title": "Responses API 思考轨迹",
        "cross_matrix.stream.reasoning_chars": "%d 字符",
        "cross_matrix.stream.reasoning_waiting": "等待推理轨迹流式返回…",
        "cross_matrix.stream.preview_title": "实时流式综合预览",
        "cross_matrix.stream.preview_waiting": "正在连接流式推理并读取已召回的多语种邮件…",
        "cross_matrix.stream.ttft": "首字 %dms",
        "cross_matrix.stream.speed": "%.0f 字/秒",
        "cross_matrix.stream.elapsed": "%.1fs",
        "cross_matrix.stream.stopped_note": "已提前停止流式输出 — 已尽力解析可用对比矩阵。",
        "cross_matrix.stream.empty_title": "准备就绪：跨邮件双语对比矩阵",
        "cross_matrix.stream.empty_subtitle": "选择上方研究预设或输入自由命题，确认下方召回的多语种邮件芯片后点击「流式生成矩阵」。",

        // Matrix Table & Decision Card
        "cross_matrix.table.recommendation_title": "高管决策建议",
        "cross_matrix.table.winner_label": "优胜推荐",
        "cross_matrix.table.risk_label": "最高风险",
        "cross_matrix.table.display_mode": "单元格模式",
        "cross_matrix.table.mode.bilingual": "双语对照",
        "cross_matrix.table.mode.target_only": "仅目标语",
        "cross_matrix.table.criterion_header": "评估维度",
        "cross_matrix.table.open_email_help": "跳转到原邮件 [#%d]",
        "cross_matrix.table.demo_preview_title": "演示语料原文摘录 [#%d]",
        "cross_matrix.table.open_questions_title": "仍需追问的空白与待澄清问题（%d 项）",
        "cross_matrix.table.status.best": "优胜",
        "cross_matrix.table.status.risk": "风险",
        "cross_matrix.table.status.missing": "未提及",
        "cross_matrix.table.status.neutral": "中性",
        "cross_matrix.table.no_rows": "暂未解析出结构化对比行。",

        // Export & Compose Handoff
        "cross_matrix.export.copy_markdown": "复制 Markdown",
        "cross_matrix.export.copy_csv": "复制 CSV",
        "cross_matrix.export.draft_brief": "生成双语决策汇报邮件",
        "cross_matrix.toast.markdown_copied": "已复制双语对比矩阵 Markdown",
        "cross_matrix.toast.csv_copied": "已复制对比矩阵 CSV",
        "cross_matrix.toast.compose_ready": "双语决策汇报已填入撰写窗口",
        "cross_matrix.toast.demo_citation_fallback": "已定位到关联演示邮件",
        "cross_matrix.compose.subject_prefix": "[双语对比研报]",
        "cross_matrix.compose.section_summary": "一、高管决策建议",
        "cross_matrix.compose.section_matrix": "二、多语种横向对比矩阵",
        "cross_matrix.compose.section_questions": "三、待追问事项",
        "cross_matrix.compose.section_sources": "四、引用邮件溯源",
    ]
}
