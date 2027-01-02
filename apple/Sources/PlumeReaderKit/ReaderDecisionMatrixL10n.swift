import Foundation

/// Symmetric EN and ZH-Hans localization table for the Reader AI Bilingual Decision Matrix
/// & Weighted Trade-Off Studio.
public enum ReaderDecisionMatrixL10n {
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
        "decision_matrix.trigger.help": "AI Bilingual Decision Matrix & Trade-Off Studio",

        "decision_matrix.sheet.title": "AI Bilingual Decision Matrix & Trade-Off Studio",
        "decision_matrix.sheet.subtitle": "Extract competing proposals, adjust priority weights live on-device, spot missing terms, and draft cross-language replies.",
        "decision_matrix.sheet.close": "Done",

        "decision_matrix.lang.target": "Analysis Language",
        "decision_matrix.lang.detected_source": "Source: %@",

        "decision_matrix.tab.matrix": "Scorecard & Matrix",
        "decision_matrix.tab.gaps": "Missing Gaps (%d)",
        "decision_matrix.tab.reply": "Reply Composer",

        "decision_matrix.action.analyze": "Analyze with AI",
        "decision_matrix.action.refresh": "Refresh",
        "decision_matrix.action.analyzing": "Analyzing Options…",
        "decision_matrix.action.copy_markdown": "Copy Markdown Matrix",
        "decision_matrix.action.draft_compose": "Draft in Compose",
        "decision_matrix.action.select_all_gaps": "Select All",
        "decision_matrix.action.clear_gaps": "Clear",
        "decision_matrix.action.preview_demo": "Demo Preview",

        "decision_matrix.badge.liveAi": "Live AI",
        "decision_matrix.badge.demoFallback": "Demo Matrix",
        "decision_matrix.badge.local_endpoint": "Local AI (%@)",
        "decision_matrix.badge.cloud_endpoint": "Cloud AI (%@)",

        "decision_matrix.criterion.cost": "Cost / Value",
        "decision_matrix.criterion.timeline": "Timeline / Speed",
        "decision_matrix.criterion.scope": "Scope / Capability",
        "decision_matrix.criterion.risk": "Risk / Compliance",

        "decision_matrix.preset.balanced": "Balanced",
        "decision_matrix.preset.costFirst": "Cost-First",
        "decision_matrix.preset.speedFirst": "Speed-First",
        "decision_matrix.preset.lowRisk": "Low-Risk",

        "decision_matrix.weights.title": "Priority Weights (Instant On-Device Re-Scoring)",
        "decision_matrix.weights.subtitle": "Drag sliders or tap a preset — rankings update at zero extra AI cost.",

        "decision_matrix.exec.winner_label": "Top Weighted Pick",
        "decision_matrix.exec.options_count": "%d options compared",
        "decision_matrix.exec.gaps_count": "%d blind spots",

        "decision_matrix.card.recommended": "#1 Recommended",
        "decision_matrix.card.rank": "#%d",
        "decision_matrix.card.weighted_score": "Weighted Score",
        "decision_matrix.card.select_for_reply": "Select for Decision Reply",
        "decision_matrix.card.selected_for_reply": "Selected for Reply",
        "decision_matrix.card.pros": "Pros",
        "decision_matrix.card.cons": "Cons / Trade-offs",
        "decision_matrix.card.hidden_risk": "Hidden Risk",
        "decision_matrix.card.source_quote": "Source Evidence Quote",
        "decision_matrix.card.original_excerpt": "Original",
        "decision_matrix.card.translated_detail": "Bilingual Detail",

        "decision_matrix.grid.title": "Bilingual Comparison Matrix",
        "decision_matrix.grid.criterion": "Criterion (Weight)",
        "decision_matrix.grid.weighted_total": "Weighted Total",

        "decision_matrix.gaps.title": "Missing-Information Gap Detector",
        "decision_matrix.gaps.subtitle": "Spot omitted commercial, SLA, or legal terms before committing — check items to include in a clarification email.",
        "decision_matrix.gaps.why_matters": "Why it matters",
        "decision_matrix.gaps.suggested_question": "Suggested follow-up",
        "decision_matrix.gaps.empty": "No obvious information gaps were flagged across these options.",

        "decision_matrix.reply_mode.announceDecision": "Announce Decision",
        "decision_matrix.reply_mode.requestClarifications": "Ask Missing Info",
        "decision_matrix.reply_format.recipientLanguage": "Sender Language",
        "decision_matrix.reply_format.bilingualParallel": "Bilingual Parallel",

        "decision_matrix.reply.title": "Cross-Language Reply Studio",
        "decision_matrix.reply.subtitle": "Generate either a decision confirmation for your chosen option or a structured clarification email covering missing terms.",
        "decision_matrix.reply.subject_label": "Subject",
        "decision_matrix.reply.body_label": "Draft Body Preview",
        "decision_matrix.reply.target_option": "Target Option: %@",
        "decision_matrix.reply.gaps_included": "%d gap(s) included",

        "decision_matrix.banner.demo": "Demo Preview: Illustrating a cross-language vendor & architecture trade-off matrix with live local weight sliders, hidden-risk flags, and gap detection.",
        "decision_matrix.banner.ai_disabled": "Live AI is disabled in Settings. Showing a realistic demo decision matrix — enable AI to extract options from the current email thread.",
        "decision_matrix.banner.settings": "AI Settings",
        "decision_matrix.banner.cloud_blocked": "Local-Only Translation Privacy Guard is enabled, and the configured AI endpoint (%@) is a cloud host. Switch to a local endpoint or disable Local-Only mode in Settings.",
        "decision_matrix.banner.local_notice": "Live analysis runs locally on endpoint %@.",
        "decision_matrix.banner.cloud_notice": "Live analysis sends trimmed thread excerpts to cloud host %@.",
        "decision_matrix.banner.ai_failed": "Live AI analysis failed and fell back to demo preview: %@",

        "decision_matrix.loading.title": "Building Bilingual Decision Matrix…",
        "decision_matrix.loading.subtitle": "Extracting competing proposals, scoring criteria, hidden risks, and missing-information blind spots.",

        "decision_matrix.toast.copied_markdown": "Copied bilingual Markdown decision matrix to clipboard",
        "decision_matrix.toast.opened_compose": "Pre-filled decision matrix draft in Compose",
        "decision_matrix.footer.hint": "Adjust sliders above to re-rank options live without extra AI calls.",
    ]

    private static let zhHans: [String: String] = [
        "decision_matrix.trigger.help": "阅读器多方案 AI 双语决策矩阵与权重对比工作室",

        "decision_matrix.sheet.title": "AI 双语决策矩阵与权重对比工作室",
        "decision_matrix.sheet.subtitle": "自动拆解邮件与会话中的多套竞争方案，本地实时调节权重重算排名、揪出遗漏盲区并一键起草跨语种回复。",
        "decision_matrix.sheet.close": "完成",

        "decision_matrix.lang.target": "分析输出语言",
        "decision_matrix.lang.detected_source": "识别原文：%@",

        "decision_matrix.tab.matrix": "评分卡与对比矩阵",
        "decision_matrix.tab.gaps": "信息缺口 (%d)",
        "decision_matrix.tab.reply": "跨语种回复草稿",

        "decision_matrix.action.analyze": "AI 提取对比",
        "decision_matrix.action.refresh": "重新分析",
        "decision_matrix.action.analyzing": "正在拆解多方案…",
        "decision_matrix.action.copy_markdown": "复制 Markdown 矩阵",
        "decision_matrix.action.draft_compose": "在写信窗口打开",
        "decision_matrix.action.select_all_gaps": "全选缺口",
        "decision_matrix.action.clear_gaps": "清空",
        "decision_matrix.action.preview_demo": "演示预览",

        "decision_matrix.badge.liveAi": "实时 AI",
        "decision_matrix.badge.demoFallback": "演示矩阵",
        "decision_matrix.badge.local_endpoint": "本地 AI (%@)",
        "decision_matrix.badge.cloud_endpoint": "云端 AI (%@)",

        "decision_matrix.criterion.cost": "成本与性价比",
        "decision_matrix.criterion.timeline": "周期与交付速度",
        "decision_matrix.criterion.scope": "能力与覆盖范围",
        "decision_matrix.criterion.risk": "风险与合规稳健度",

        "decision_matrix.preset.balanced": "均衡权重",
        "decision_matrix.preset.costFirst": "成本优先",
        "decision_matrix.preset.speedFirst": "速度优先",
        "decision_matrix.preset.lowRisk": "低风险优先",

        "decision_matrix.weights.title": "决策权重调节（本地零延迟实时重算）",
        "decision_matrix.weights.subtitle": "拖动滑块或点击预设模板，方案排名与推荐结论实时刷新，不产生额外 AI 调用。",

        "decision_matrix.exec.winner_label": "当前权重首选",
        "decision_matrix.exec.options_count": "对比 %d 个方案",
        "decision_matrix.exec.gaps_count": "%d 项信息缺口",

        "decision_matrix.card.recommended": "#1 综合推荐",
        "decision_matrix.card.rank": "#%d",
        "decision_matrix.card.weighted_score": "加权总分",
        "decision_matrix.card.select_for_reply": "选为拍板回复目标",
        "decision_matrix.card.selected_for_reply": "已选为回复方案",
        "decision_matrix.card.pros": "核心优势",
        "decision_matrix.card.cons": "短板与权衡",
        "decision_matrix.card.hidden_risk": "隐性风险提示",
        "decision_matrix.card.source_quote": "原文依据摘录",
        "decision_matrix.card.original_excerpt": "原文证据",
        "decision_matrix.card.translated_detail": "双语解析",

        "decision_matrix.grid.title": "双语维度横向对比矩阵",
        "decision_matrix.grid.criterion": "评估维度（占比）",
        "decision_matrix.grid.weighted_total": "加权总分",

        "decision_matrix.gaps.title": "缺失信息盲区检测器",
        "decision_matrix.gaps.subtitle": "提前排查各方案未说明的 SLA、税费、锁定期或交付边界；勾选缺口即可自动拼装追问邮件。",
        "decision_matrix.gaps.why_matters": "潜在影响",
        "decision_matrix.gaps.suggested_question": "建议追问话术",
        "decision_matrix.gaps.empty": "当前各方案关键条款相对完整，未发现明显信息缺口。",

        "decision_matrix.reply_mode.announceDecision": "拍板选定方案",
        "decision_matrix.reply_mode.requestClarifications": "追问缺失条款",
        "decision_matrix.reply_format.recipientLanguage": "发件人原语种",
        "decision_matrix.reply_format.bilingualParallel": "双语对照格式",

        "decision_matrix.reply.title": "跨语种决策 / 澄清回复工作室",
        "decision_matrix.reply.subtitle": "支持针对选定优胜方案起草拍板回复，或汇总勾选的信息缺口一键发送条理化追问清单。",
        "decision_matrix.reply.subject_label": "邮件主题",
        "decision_matrix.reply.body_label": "草稿正文预览",
        "decision_matrix.reply.target_option": "目标方案：%@",
        "decision_matrix.reply.gaps_included": "已纳入 %d 项缺口",

        "decision_matrix.banner.demo": "演示模式：展示跨语种供应商方案双语决策矩阵，支持本地权重滑块实时重算、隐性风险提示与缺失条款追问。",
        "decision_matrix.banner.ai_disabled": "设置中尚未开启实时 AI，当前展示演示决策矩阵；开启 AI 后可自动拆解当前邮件会话中的真实方案。",
        "decision_matrix.banner.settings": "前往 AI 设置",
        "decision_matrix.banner.cloud_blocked": "已开启「仅本地翻译隐私保护」，当前 AI 端点（%@）为云端主机。请切换至本地端点或在设置中关闭仅本地保护。",
        "decision_matrix.banner.local_notice": "实时多方案拆解全程运行于本地端点 %@，正文不出本机。",
        "decision_matrix.banner.cloud_notice": "实时多方案拆解将把裁剪后的会话正文发送至云端端点 %@。",
        "decision_matrix.banner.ai_failed": "实时 AI 分析失败，已回退为演示预览：%@",

        "decision_matrix.loading.title": "正在生成双语决策矩阵…",
        "decision_matrix.loading.subtitle": "正在提取竞争方案、计算四维评分、识别隐性风险与缺失条款盲区。",

        "decision_matrix.toast.copied_markdown": "已复制双语 Markdown 决策矩阵到剪贴板",
        "decision_matrix.toast.opened_compose": "已在写信窗口预填决策回复草稿",
        "decision_matrix.footer.hint": "拖动上方权重滑块即可本地实时重排方案，无需额外 AI 请求。",
    ]
}
