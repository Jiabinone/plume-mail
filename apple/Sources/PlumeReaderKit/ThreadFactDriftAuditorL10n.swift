import Foundation

/// Symmetric EN and ZH-Hans localization table for the Thread AI Bilingual Fact-Drift,
/// Contradiction & Scope-Creep Auditor Studio.
public enum ThreadFactDriftAuditorL10n {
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
        "fact_drift.trigger.help": "Thread Fact-Drift & Contradiction Auditor Studio",
        "fact_drift.trigger.detected_count": "Fact-Drift Auditor (%d potential figure/date shifts detected)",

        "fact_drift.sheet.title": "Thread Fact-Drift & Contradiction Auditor",
        "fact_drift.sheet.subtitle": "Detect silent price/date edits, scope creep, and cross-language contradictions across replies — and draft clarification emails.",
        "fact_drift.sheet.close": "Done",

        "fact_drift.scope.fullThread": "Full Thread",
        "fact_drift.scope.singleMessage": "This Message",

        "fact_drift.lang.explain_in": "Explain in",
        "fact_drift.lang.reply_in": "Reply in",

        "fact_drift.action.run_ai": "Run AI Audit",
        "fact_drift.action.re_audit": "Re-Audit",
        "fact_drift.action.running": "Auditing Thread…",
        "fact_drift.action.copy_ledger": "Copy Audit Ledger",
        "fact_drift.action.draft_reply": "Draft Reply",
        "fact_drift.action.draft_reply_all": "Draft Reply All",
        "fact_drift.action.select_all": "Select All",
        "fact_drift.action.clear_selection": "Clear",
        "fact_drift.action.show_back_translation": "Show Back-Translation",
        "fact_drift.action.hide_back_translation": "Hide Back-Translation",

        "fact_drift.badge.ai": "AI Audited",
        "fact_drift.badge.local": "Local Pre-Scan",
        "fact_drift.badge.demo": "Demo Preview",
        "fact_drift.badge.local_endpoint": "Local AI (%@)",
        "fact_drift.badge.cloud_endpoint": "Cloud AI (%@)",

        "fact_drift.verdict.consistent": "Consistent",
        "fact_drift.verdict.minorDrift": "Minor Drift",
        "fact_drift.verdict.contradictionDetected": "Contradictions Detected",

        "fact_drift.category.all": "All",
        "fact_drift.category.priceTerms": "Price & Terms",
        "fact_drift.category.dateDeadline": "Dates & Deadlines",
        "fact_drift.category.scopeDeliverable": "Scope & Deliverables",
        "fact_drift.category.ownershipDecision": "Ownership & Sign-off",
        "fact_drift.category.quantitySpec": "Quantities & SLA",
        "fact_drift.category.policyCondition": "Policy & Liability",

        "fact_drift.severity.critical": "Critical",
        "fact_drift.severity.warning": "Warning",
        "fact_drift.severity.watch": "Watch",

        "fact_drift.score.label": "Consistency Score",
        "fact_drift.score.messages_analyzed": "%d messages audited",
        "fact_drift.score.unresolved_count": "%d unresolved discrepancies",
        "fact_drift.kpi.critical": "%d Critical",
        "fact_drift.kpi.warning": "%d Warning",
        "fact_drift.kpi.watch": "%d Watch",

        "fact_drift.card.earlier": "Earlier Statement",
        "fact_drift.card.later": "Later / Shifted Statement",
        "fact_drift.card.original_quote": "Original Quote",
        "fact_drift.card.translated_quote": "Bilingual Gloss",
        "fact_drift.card.impact": "Bilingual Risk & Impact",
        "fact_drift.card.clarify_q": "Recommended Clarification Point",
        "fact_drift.card.include_clarify": "Include in Clarification Reply",

        "fact_drift.clarify.title": "Clarification Reply Preview",
        "fact_drift.clarify.selected_count": "%d of %d discrepancies selected",
        "fact_drift.clarify.target_draft": "Target Reply Draft (%@)",
        "fact_drift.clarify.native_back_translation": "Native Back-Translation",
        "fact_drift.clarify.none_selected": "Select one or more discrepancy cards above to assemble a structured clarification email.",

        "fact_drift.demo.banner": "Demo Preview: Illustrating cross-language procurement & milestone drift ($18,500 vs $19,800 +VAT, March 15 vs March 31, Net-30 vs Net-15) with interactive clarification drafting.",
        "fact_drift.ai_disabled.banner": "Live AI is disabled in Settings. Showing instant local token pre-scan — enable AI to run deep cross-language factual auditing.",
        "fact_drift.ai_disabled.settings": "AI Settings",
        "fact_drift.privacy.cloud_blocked": "Local-Only Translation Privacy Guard is enabled, and the configured AI endpoint (%@) is a cloud host. Switch to a local endpoint or disable Local-Only mode in Settings to run live AI audit.",
        "fact_drift.privacy.cloud_notice": "Live AI audits send trimmed thread excerpts to cloud host %@.",
        "fact_drift.privacy.local_notice": "Live AI audits stay strictly on local endpoint %@.",
        "fact_drift.error.ai_failed": "Live AI audit fell back to local pre-scan: %@",
        "fact_drift.error.empty": "Not enough message text is available to audit for factual drift.",

        "fact_drift.loading.title": "Auditing Thread for Fact Drift & Contradictions…",
        "fact_drift.loading.subtitle": "Comparing prices, dates, deliverables, ownership, and terms across chronological turns.",
        "fact_drift.empty.title": "No Factual Drift or Contradictions Found",
        "fact_drift.empty.subtitle": "No numeric, date, or term shifts were flagged across the scanned content. Click Run AI Audit to perform a full semantic review.",
        "fact_drift.empty_filter.title": "No Findings in This Category",
        "fact_drift.empty_filter.subtitle": "Switch the category filter to All to inspect all detected discrepancies.",

        "fact_drift.toast.copied_ledger": "Copied bilingual Markdown audit ledger to clipboard",
        "fact_drift.toast.opened_compose": "Pre-filled structured clarification draft in Compose",

        "fact_drift.footer.candidate_hint": "Local pre-scan: %d currency, %d date, %d rate shifts",
        "fact_drift.footer.generated_at": "Updated %@",
    ]

    private static let zhHans: [String: String] = [
        "fact_drift.trigger.help": "会话跨语种事实漂移、矛盾与范围变更 AI 审计工作室",
        "fact_drift.trigger.detected_count": "事实漂移审计（预检发现 %d 处金额/日期变化）",

        "fact_drift.sheet.title": "会话跨语种事实漂移与矛盾 AI 审计工作室",
        "fact_drift.sheet.subtitle": "对照早晚轮次邮件原文与双语译文，精准揪出价格改口、交期暗拖、范围蔓延与条款矛盾，并一键起草澄清回复。",
        "fact_drift.sheet.close": "完成",

        "fact_drift.scope.fullThread": "整条会话",
        "fact_drift.scope.singleMessage": "仅当前邮件",

        "fact_drift.lang.explain_in": "审计说明语言",
        "fact_drift.lang.reply_in": "澄清回复语言",

        "fact_drift.action.run_ai": "运行 AI 审计",
        "fact_drift.action.re_audit": "重新 AI 审计",
        "fact_drift.action.running": "正在审计会话…",
        "fact_drift.action.copy_ledger": "复制双语审计台账",
        "fact_drift.action.draft_reply": "起草澄清回复",
        "fact_drift.action.draft_reply_all": "全部回复澄清",
        "fact_drift.action.select_all": "全选",
        "fact_drift.action.clear_selection": "清空",
        "fact_drift.action.show_back_translation": "显示回译对照",
        "fact_drift.action.hide_back_translation": "收起回译对照",

        "fact_drift.badge.ai": "AI 深度审计",
        "fact_drift.badge.local": "本地秒扫预检",
        "fact_drift.badge.demo": "演示预览",
        "fact_drift.badge.local_endpoint": "本地 AI (%@)",
        "fact_drift.badge.cloud_endpoint": "云端 AI (%@)",

        "fact_drift.verdict.consistent": "事实基本一致",
        "fact_drift.verdict.minorDrift": "存在轻微漂移",
        "fact_drift.verdict.contradictionDetected": "发现明显矛盾",

        "fact_drift.category.all": "全部",
        "fact_drift.category.priceTerms": "价格与账期",
        "fact_drift.category.dateDeadline": "日期与交期",
        "fact_drift.category.scopeDeliverable": "范围与交付物",
        "fact_drift.category.ownershipDecision": "责任人与拍板",
        "fact_drift.category.quantitySpec": "数量与 SLA",
        "fact_drift.category.policyCondition": "合规与免责条款",

        "fact_drift.severity.critical": "严重矛盾",
        "fact_drift.severity.warning": "漂移预警",
        "fact_drift.severity.watch": "关注项",

        "fact_drift.score.label": "一致性评分",
        "fact_drift.score.messages_analyzed": "已审计 %d 封邮件",
        "fact_drift.score.unresolved_count": "共 %d 项待澄清差异",
        "fact_drift.kpi.critical": "%d 严重",
        "fact_drift.kpi.warning": "%d 预警",
        "fact_drift.kpi.watch": "%d 关注",

        "fact_drift.card.earlier": "早期承诺 / 原表述",
        "fact_drift.card.later": "后续改口 / 漂移表述",
        "fact_drift.card.original_quote": "原文摘录",
        "fact_drift.card.translated_quote": "双语对照",
        "fact_drift.card.impact": "双语风险与业务影响",
        "fact_drift.card.clarify_q": "建议澄清核对点",
        "fact_drift.card.include_clarify": "纳入澄清回复",

        "fact_drift.clarify.title": "礼貌澄清回复草稿预览",
        "fact_drift.clarify.selected_count": "已勾选 %d / %d 项差异纳入回复",
        "fact_drift.clarify.target_draft": "目标语种回复草稿 (%@)",
        "fact_drift.clarify.native_back_translation": "中文回译核对",
        "fact_drift.clarify.none_selected": "请在上方勾选一项或多项差异卡片，系统将自动拼装条理清晰的澄清邮件草稿。",

        "fact_drift.demo.banner": "演示模式：展示跨境采购会话中的隐性涨价（$18,500 → $19,800 +VAT）、交期后移（3/15 → 3/31）及账期收紧（Net-30 → Net-15）双语证据对比与澄清起草。",
        "fact_drift.ai_disabled.banner": "设置中尚未开启实时 AI，当前展示毫秒级本地数字/日期预检；开启 AI 可进行跨语种语义矛盾深审。",
        "fact_drift.ai_disabled.settings": "前往 AI 设置",
        "fact_drift.privacy.cloud_blocked": "已开启「仅本地翻译隐私保护」，当前 AI 端点（%@）属于云端服务。请切换至本地端点或在设置中关闭仅本地保护后再运行实时审计。",
        "fact_drift.privacy.cloud_notice": "实时审计将把脱敏裁剪后的会话正文发送至云端端点 %@。",
        "fact_drift.privacy.local_notice": "实时审计全程运行于本地端点 %@，正文不出本机。",
        "fact_drift.error.ai_failed": "实时 AI 审计失败，已回退为本地预检：%@",
        "fact_drift.error.empty": "当前邮件/会话正文过短，暂无足够文本可供事实漂移审计。",

        "fact_drift.loading.title": "正在跨语种审计会话事实漂移与矛盾…",
        "fact_drift.loading.subtitle": "正在按时间轴逐轮比对报价金额、税费、截止日期、交付范围与责任归属。",
        "fact_drift.empty.title": "暂未发现事实漂移或前后矛盾",
        "fact_drift.empty.subtitle": "本地扫描未发现跨轮次数字或日期变化；您仍可点击右上角「运行 AI 审计」排查隐性语义或范围变更。",
        "fact_drift.empty_filter.title": "当前分类下无差异项",
        "fact_drift.empty_filter.subtitle": "请切换筛选标签为「全部」以查看所有已识别的审计发现。",

        "fact_drift.toast.copied_ledger": "已复制双语 Markdown 审计对账台账",
        "fact_drift.toast.opened_compose": "已在写信窗口预填条理化澄清回复草稿",

        "fact_drift.footer.candidate_hint": "本地预检：%d 处金额、%d 处日期、%d 处比例变动",
        "fact_drift.footer.generated_at": "更新于 %@",
    ]
}
