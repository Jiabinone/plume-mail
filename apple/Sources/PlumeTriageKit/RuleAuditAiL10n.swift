import Foundation

/// Self-contained English and Simplified Chinese localization dictionary for
/// AI Rule Audit Log Bilingual Forensics & Safe-Tightening Studio.
public enum RuleAuditAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Entry button in RuleExecutionLogView headerAccessory
        "rule_audit_ai.entry.button": "AI Forensics",
        "rule_audit_ai.entry.button_help": "Detect silent misroutes, translate foreign subjects, and apply safe rule refinements",

        // Severities
        "rule_audit_ai.severity.critical_misroute": "Critical Misroute",
        "rule_audit_ai.severity.noisy_overmatch": "Noisy Overmatch",
        "rule_audit_ai.severity.multilingual_gap": "Multilingual Gap",
        "rule_audit_ai.severity.dead_rule": "Zero-Hit Rule",
        "rule_audit_ai.severity.healthy": "Healthy",

        // Drawer header & badges
        "rule_audit_ai.drawer.title": "AI Hit Forensics & Misroute Guard",
        "rule_audit_ai.drawer.open_studio": "Open Forensics Studio",
        "rule_audit_ai.drawer.refresh": "Re-scan",
        "rule_audit_ai.drawer.refresh_help": "Run a fresh AI forensic scan over recent rule executions",
        "rule_audit_ai.drawer.collapse": "Collapse",
        "rule_audit_ai.drawer.loading": "Inspecting rule hits for VIP/invoice misroutes and multilingual blind spots…",
        "rule_audit_ai.drawer.empty_logs": "No rule executions logged yet — enable rules or run them once to unlock hit forensics.",
        "rule_audit_ai.drawer.badge.cached": "6h Cache",
        "rule_audit_ai.drawer.badge.local": "Local Forensics",
        "rule_audit_ai.drawer.badge.live": "AI Forensics",
        "rule_audit_ai.drawer.badge.demo": "Demo Sample",
        "rule_audit_ai.drawer.fact_guard.passed": "Fact Guard · %1$lld rules · %2$lld hits verified",
        "rule_audit_ai.drawer.fact_guard.filtered": "Fact Guard · %lld unverified item(s) filtered",
        "rule_audit_ai.drawer.ai_off_hint": "AI is currently off — showing deterministic local misroute detection. Enable AI in Settings for live bilingual subject decoding.",
        "rule_audit_ai.drawer.kpi.critical": "%lld Critical",
        "rule_audit_ai.drawer.kpi.overmatch": "%lld Overmatch",
        "rule_audit_ai.drawer.kpi.multilingual": "%lld Multilingual",
        "rule_audit_ai.drawer.kpi.patches": "%lld Safe Patches",
        "rule_audit_ai.drawer.finding.hits": "%lld hits",
        "rule_audit_ai.drawer.finding.translated_prefix": "Gloss:",
        "rule_audit_ai.drawer.finding.filter_rule": "Filter Rule",
        "rule_audit_ai.drawer.finding.apply_patch": "Apply Safe Patch",
        "rule_audit_ai.drawer.finding.applied": "Tightened",
        "rule_audit_ai.drawer.healthy_note": "No critical misroutes or over-broad archive sweeps detected in recent rule logs.",

        // Studio Sheet (780x580)
        "rule_audit_ai.studio.title": "Rule Audit Forensics & Safe-Tightening Studio",
        "rule_audit_ai.studio.subtitle": "Bilingual hit explanation, glossary-locked subject translation, and one-click safe rule tightening.",
        "rule_audit_ai.studio.tab.anomalies": "Anomalies & Bilingual Trace",
        "rule_audit_ai.studio.tab.tightener": "Safe Rule Tightener",
        "rule_audit_ai.studio.tab.report": "Governance Report",
        "rule_audit_ai.studio.filter.all": "All (%lld)",
        "rule_audit_ai.studio.filter.all_label": "All",
        "rule_audit_ai.studio.filter.critical": "Critical",
        "rule_audit_ai.studio.filter.overmatch": "Overmatch",
        "rule_audit_ai.studio.filter.multilingual": "Multilingual",
        "rule_audit_ai.studio.filter.dead": "Zero-Hit",
        "rule_audit_ai.studio.anomalies.empty": "No forensic findings match this severity filter.",
        "rule_audit_ai.studio.anomalies.original_subject": "Logged Subject",
        "rule_audit_ai.studio.anomalies.translated_subject": "Bilingual Gloss",
        "rule_audit_ai.studio.anomalies.actions_label": "Executed Actions",
        "rule_audit_ai.studio.anomalies.why_risk": "Forensic Rationale",
        "rule_audit_ai.studio.anomalies.recommendation": "Recommended Tightening",
        "rule_audit_ai.studio.anomalies.focus_log": "Locate in Audit Log",
        "rule_audit_ai.studio.tightener.empty": "No safe-tightening patches needed — all audited rules already have narrow scopes.",
        "rule_audit_ai.studio.tightener.before": "Before (Current Rule)",
        "rule_audit_ai.studio.tightener.after": "After (Safe Refinement)",
        "rule_audit_ai.studio.tightener.keywords_added": "Add subject keywords: %@",
        "rule_audit_ai.studio.tightener.exclusions_added": "Exclude critical terms: %@",
        "rule_audit_ai.studio.tightener.match_all": "Switch match mode to ALL conditions",
        "rule_audit_ai.studio.tightener.soften_delete": "Convert destructive Trash move to Archive",
        "rule_audit_ai.studio.tightener.apply": "1-Click Apply Safe Refinement",
        "rule_audit_ai.studio.tightener.applying": "Saving Rule…",
        "rule_audit_ai.studio.tightener.applied": "Refinement Saved",
        "rule_audit_ai.studio.tightener.rule_missing": "Target rule is no longer in your active rules list.",
        "rule_audit_ai.studio.report.language_label": "Export Language",
        "rule_audit_ai.studio.report.translate_live": "AI Polish Report",
        "rule_audit_ai.studio.report.translating": "Translating…",
        "rule_audit_ai.studio.report.copy": "Copy Markdown",
        "rule_audit_ai.studio.report.copied": "Copied Governance Report",
        "rule_audit_ai.studio.close": "Done",

        // Feedback & Status
        "rule_audit_ai.status.filtered_rule": "Filtered audit log to rule \"%@\"",
        "rule_audit_ai.status.patch_applied": "Safely refined & saved rule \"%@\"",
        "rule_audit_ai.error.patch_failed": "Could not save rule refinement: %@",
        "rule_audit_ai.error.forensics_failed": "AI Forensics fell back to local detection: %@",
    ]

    public static let zhHansTable: [String: String] = [
        // Entry button in RuleExecutionLogView headerAccessory
        "rule_audit_ai.entry.button": "AI 命中法证",
        "rule_audit_ai.entry.button_help": "自动识别静默误伤、翻译外语命中主题并提供一键安全收敛补丁",

        // Severities
        "rule_audit_ai.severity.critical_misroute": "高危误伤",
        "rule_audit_ai.severity.noisy_overmatch": "过度宽泛",
        "rule_audit_ai.severity.multilingual_gap": "跨语种盲区",
        "rule_audit_ai.severity.dead_rule": "零命中规则",
        "rule_audit_ai.severity.healthy": "运行健康",

        // Drawer header & badges
        "rule_audit_ai.drawer.title": "AI 命中法证与误伤守卫",
        "rule_audit_ai.drawer.open_studio": "打开法证工作室",
        "rule_audit_ai.drawer.refresh": "重新扫描",
        "rule_audit_ai.drawer.refresh_help": "基于最新规则执行日志重新运行 AI 双语法证",
        "rule_audit_ai.drawer.collapse": "收起",
        "rule_audit_ai.drawer.loading": "正在排查 VIP/发票误归档、高频噪点规则与跨语种漏匹配…",
        "rule_audit_ai.drawer.empty_logs": "暂无规则执行日志——启用或运行一次规则后即可解锁 AI 命中法证。",
        "rule_audit_ai.drawer.badge.cached": "6小时缓存",
        "rule_audit_ai.drawer.badge.local": "本地法证",
        "rule_audit_ai.drawer.badge.live": "AI 实时法证",
        "rule_audit_ai.drawer.badge.demo": "演示样本",
        "rule_audit_ai.drawer.fact_guard.passed": "事实守卫 · 已核验 %1$lld 条规则 / %2$lld 次命中",
        "rule_audit_ai.drawer.fact_guard.filtered": "事实守卫 · 已过滤 %lld 项未核实引用",
        "rule_audit_ai.drawer.ai_off_hint": "当前 AI 未启用，已展示确定性本地误伤检测；在“AI 与翻译”设置中启用后可获得实时外语主题深度法证。",
        "rule_audit_ai.drawer.kpi.critical": "%lld 项高危误伤",
        "rule_audit_ai.drawer.kpi.overmatch": "%lld 项过度宽泛",
        "rule_audit_ai.drawer.kpi.multilingual": "%lld 项语种盲区",
        "rule_audit_ai.drawer.kpi.patches": "%lld 个安全收敛补丁",
        "rule_audit_ai.drawer.finding.hits": "命中 %lld 次",
        "rule_audit_ai.drawer.finding.translated_prefix": "译文：",
        "rule_audit_ai.drawer.finding.filter_rule": "联动筛选",
        "rule_audit_ai.drawer.finding.apply_patch": "应用收敛补丁",
        "rule_audit_ai.drawer.finding.applied": "已收敛",
        "rule_audit_ai.drawer.healthy_note": "近期规则执行日志未发现高危误伤或大范围广撒网归档风险。",

        // Studio Sheet (780x580)
        "rule_audit_ai.studio.title": "规则审计双语法证与安全收敛工作室",
        "rule_audit_ai.studio.subtitle": "外语命中主题术语锁译文、静默误伤溯源与一键规则安全收敛落盘。",
        "rule_audit_ai.studio.tab.anomalies": "异常命中与双语溯源",
        "rule_audit_ai.studio.tab.tightener": "安全收敛补丁",
        "rule_audit_ai.studio.tab.report": "7 语种治理报告",
        "rule_audit_ai.studio.filter.all": "全部 (%lld)",
        "rule_audit_ai.studio.filter.all_label": "全部",
        "rule_audit_ai.studio.filter.critical": "高危误伤",
        "rule_audit_ai.studio.filter.overmatch": "过度宽泛",
        "rule_audit_ai.studio.filter.multilingual": "跨语种盲区",
        "rule_audit_ai.studio.filter.dead": "零命中",
        "rule_audit_ai.studio.anomalies.empty": "当前筛选条件下没有对应的法证异常记录。",
        "rule_audit_ai.studio.anomalies.original_subject": "原始命中主题",
        "rule_audit_ai.studio.anomalies.translated_subject": "双语译文",
        "rule_audit_ai.studio.anomalies.actions_label": "实际执行动作",
        "rule_audit_ai.studio.anomalies.why_risk": "法证风险判定",
        "rule_audit_ai.studio.anomalies.recommendation": "安全收敛建议",
        "rule_audit_ai.studio.anomalies.focus_log": "在日志中定位",
        "rule_audit_ai.studio.tightener.empty": "暂无需收敛的规则补丁——当前活跃规则条件均已保持安全边界。",
        "rule_audit_ai.studio.tightener.before": "调整前（当前规则）",
        "rule_audit_ai.studio.tightener.after": "调整后（安全收敛）",
        "rule_audit_ai.studio.tightener.keywords_added": "补充主题关键词：%@",
        "rule_audit_ai.studio.tightener.exclusions_added": "排除高危关键词：%@",
        "rule_audit_ai.studio.tightener.match_all": "收紧为“满足全部条件 (ALL)”",
        "rule_audit_ai.studio.tightener.soften_delete": "将高危删除/废纸篓降级为安全归档",
        "rule_audit_ai.studio.tightener.apply": "一键应用安全收敛",
        "rule_audit_ai.studio.tightener.applying": "正在保存规则…",
        "rule_audit_ai.studio.tightener.applied": "已保存收敛规则",
        "rule_audit_ai.studio.tightener.rule_missing": "目标规则已不在当前规则列表中。",
        "rule_audit_ai.studio.report.language_label": "报告导出语种",
        "rule_audit_ai.studio.report.translate_live": "AI 润色译文",
        "rule_audit_ai.studio.report.translating": "生成中…",
        "rule_audit_ai.studio.report.copy": "复制 Markdown",
        "rule_audit_ai.studio.report.copied": "已复制规则治理报告",
        "rule_audit_ai.studio.close": "完成",

        // Feedback & Status
        "rule_audit_ai.status.filtered_rule": "已将执行日志筛选至规则「%@」",
        "rule_audit_ai.status.patch_applied": "已安全收敛并保存规则「%@」",
        "rule_audit_ai.error.patch_failed": "保存收敛规则失败：%@",
        "rule_audit_ai.error.forensics_failed": "AI 法证请求失败，已自动回退至本地检测：%@",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? zhHansTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
