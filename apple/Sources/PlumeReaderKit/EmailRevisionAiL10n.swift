import Foundation

/// Self-contained EN / ZH-Hans localization table for AI Revision Diff Semantic Redline Studio.
public enum EmailRevisionAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Toolbar & Trigger
        "rev_ai.trigger.title": "AI Redline Brief",
        "rev_ai.trigger.help": "Analyze substantive commercial, SLA, and legal differences with AI",
        "rev_ai.toolbar.lang_label": "Brief Language",
        "rev_ai.toolbar.refresh": "Re-analyze",
        "rev_ai.toolbar.refresh_help": "Re-run AI semantic redline analysis (bypass cache)",

        // Categories
        "rev_ai.category.pricing": "Pricing / Financial",
        "rev_ai.category.timeline_sla": "Timeline / SLA",
        "rev_ai.category.legal_liability": "Legal / Liability",
        "rev_ai.category.scope": "Scope / Deliverables",
        "rev_ai.category.wording": "Wording / Cosmetic",

        // Severities
        "rev_ai.severity.critical": "Critical",
        "rev_ai.severity.watch": "Watch",
        "rev_ai.severity.favorable": "Favorable",
        "rev_ai.severity.neutral": "Neutral",
        "rev_ai.severity.all": "All",

        // Drawer Header & States
        "rev_ai.drawer.title": "AI Semantic Redline",
        "rev_ai.drawer.badge_cached": "Cached",
        "rev_ai.drawer.badge_demo": "Demo",
        "rev_ai.drawer.badge_heuristic": "Offline Heuristic",
        "rev_ai.drawer.loading": "Analyzing semantic changes & translating clauses…",
        "rev_ai.drawer.empty_title": "Run AI Redline Brief",
        "rev_ai.drawer.empty_subtitle": "Surface hidden pricing, SLA, scope, and legal clause shifts across languages.",
        "rev_ai.drawer.run_now": "Analyze Changes",
        "rev_ai.drawer.no_diff_title": "No changed lines to analyze",
        "rev_ai.drawer.no_diff_subtitle": "Select two distinct revisions with textual differences first.",
        "rev_ai.drawer.ai_disabled_notice": "Live AI is disabled. Showing deterministic offline classification.",
        "rev_ai.drawer.open_ai_settings": "AI Settings",
        "rev_ai.drawer.error_retry": "Retry",
        "rev_ai.drawer.detected_lang": "Source: %@",
        "rev_ai.drawer.unchanged_title": "Confirmed Unchanged",
        "rev_ai.drawer.before_label": "Before",
        "rev_ai.drawer.after_label": "After",
        "rev_ai.drawer.impact_label": "Impact",
        "rev_ai.drawer.jump_hunk": "Jump to Hunk",
        "rev_ai.drawer.jump_hunk_numbered": "Jump to #%lld",
        "rev_ai.drawer.no_filtered_changes": "No changes match this severity filter.",
        "rev_ai.drawer.copy_memo": "Copy Redline Memo",
        "rev_ai.drawer.copied_memo": "Memo Copied",
        "rev_ai.drawer.draft_counter": "Draft Counter-Proposal",

        // Stances
        "rev_ai.stance.firm": "Firm & Protect Terms",
        "rev_ai.stance.firm.desc": "Hold baseline terms and push back on adverse shifts",
        "rev_ai.stance.balanced": "Balanced Compromise",
        "rev_ai.stance.balanced.desc": "Meet halfway with structured trade-offs",
        "rev_ai.stance.clarify_and_accept": "Accept with Clarifications",
        "rev_ai.stance.clarify_and_accept.desc": "Confirm numbers and milestones in writing",

        // Counter-Proposal Sheet
        "rev_ai.counter.title": "Cross-Language Counter-Proposal",
        "rev_ai.counter.subtitle": "Turn selected semantic redlines into a clause-accurate negotiation reply",
        "rev_ai.counter.close": "Close",
        "rev_ai.counter.clauses_section": "Clauses to Address (%lld / %lld selected)",
        "rev_ai.counter.select_critical_watch": "Critical & Watch",
        "rev_ai.counter.select_all": "Select All",
        "rev_ai.counter.stance_section": "Negotiation Stance",
        "rev_ai.counter.reply_lang": "Reply Language",
        "rev_ai.counter.auto_lang": "Auto (%@)",
        "rev_ai.counter.note_label": "Negotiation Instruction (Optional)",
        "rev_ai.counter.note_placeholder": "e.g., Keep quarterly billing, lock Go-Live by Feb 20, preserve 5% discount…",
        "rev_ai.counter.generate": "Generate Counter-Proposal",
        "rev_ai.counter.regenerate": "Regenerate",
        "rev_ai.counter.generating": "Drafting counter-proposal & back-translation…",
        "rev_ai.counter.subject_label": "Subject",
        "rev_ai.counter.body_label": "Reply Body (%@)",
        "rev_ai.counter.back_translation_title": "Mother-Tongue Back-Translation (%@)",
        "rev_ai.counter.strategy_note": "Negotiation Rationale",
        "rev_ai.counter.factual_title": "Factual Preservation Check",
        "rev_ai.counter.factual_all_ok": "All %lld key figures & dates preserved",
        "rev_ai.counter.factual_missing": "%lld of %lld key figures missing in draft",
        "rev_ai.counter.factual_none": "No numeric/date tokens detected in selected clauses",
        "rev_ai.counter.copy_draft": "Copy Draft",
        "rev_ai.counter.copied_draft": "Copied",
        "rev_ai.counter.open_compose": "Open in Compose",
        "rev_ai.counter.need_clause_hint": "Select at least one clause on the left to draft a targeted counter-proposal.",
        "rev_ai.counter.ai_disabled_banner": "Live AI is off — enable AI in Settings to draft custom counter-proposals.",

        // Markdown Export
        "rev_ai.md.title": "# AI Semantic Redline Memo",
        "rev_ai.md.base": "Base Revision",
        "rev_ai.md.target": "Compare Revision",
        "rev_ai.md.overall_risk": "Overall Risk",
        "rev_ai.md.detected_lang": "Detected Source Language",
        "rev_ai.md.executive_summary": "Executive Delta",
        "rev_ai.md.changes_section": "Substantive Changes",
        "rev_ai.md.unchanged_section": "Confirmed Unchanged",
        "rev_ai.md.no_changes": "_No substantive changes reported._",
    ]

    public static let zhHansTable: [String: String] = [
        // Toolbar & Trigger
        "rev_ai.trigger.title": "AI 语义红线",
        "rev_ai.trigger.help": "使用 AI 提炼跨语言商务条款、SLA 与法务风险实质变更",
        "rev_ai.toolbar.lang_label": "批注语言",
        "rev_ai.toolbar.refresh": "重新分析",
        "rev_ai.toolbar.refresh_help": "忽略缓存重新执行 AI 语义红线分析",

        // Categories
        "rev_ai.category.pricing": "价格与付款",
        "rev_ai.category.timeline_sla": "交付与 SLA",
        "rev_ai.category.legal_liability": "法务与责任",
        "rev_ai.category.scope": "范围与交付物",
        "rev_ai.category.wording": "措辞与格式",

        // Severities
        "rev_ai.severity.critical": "高危变更",
        "rev_ai.severity.watch": "需关注",
        "rev_ai.severity.favorable": "利好项",
        "rev_ai.severity.neutral": "中性微调",
        "rev_ai.severity.all": "全部",

        // Drawer Header & States
        "rev_ai.drawer.title": "AI 语义红线批注",
        "rev_ai.drawer.badge_cached": "已缓存",
        "rev_ai.drawer.badge_demo": "演示样例",
        "rev_ai.drawer.badge_heuristic": "离线规则识别",
        "rev_ai.drawer.loading": "正在分析语义差异并翻译核心条款…",
        "rev_ai.drawer.empty_title": "开启 AI 语义红线分析",
        "rev_ai.drawer.empty_subtitle": "自动识别隐藏在行差中的涨价、账期、SLA 与法务条款变化，并支持双语对照。",
        "rev_ai.drawer.run_now": "立即分析变更",
        "rev_ai.drawer.no_diff_title": "暂无可分析的正文差异",
        "rev_ai.drawer.no_diff_subtitle": "请先选择两封存在正文改动的往来邮件。",
        "rev_ai.drawer.ai_disabled_notice": "实时 AI 未开启，当前展示本地规则分类结果。",
        "rev_ai.drawer.open_ai_settings": "AI 设置",
        "rev_ai.drawer.error_retry": "重试",
        "rev_ai.drawer.detected_lang": "原文语种：%@",
        "rev_ai.drawer.unchanged_title": "已核验未变更项",
        "rev_ai.drawer.before_label": "原条款",
        "rev_ai.drawer.after_label": "新修订",
        "rev_ai.drawer.impact_label": "影响研判",
        "rev_ai.drawer.jump_hunk": "定位差异块",
        "rev_ai.drawer.jump_hunk_numbered": "定位 #%lld",
        "rev_ai.drawer.no_filtered_changes": "当前风险筛选条件下暂无变更条目。",
        "rev_ai.drawer.copy_memo": "复制红线纪要",
        "rev_ai.drawer.copied_memo": "已复制纪要",
        "rev_ai.drawer.draft_counter": "起草反提案回复",

        // Stances
        "rev_ai.stance.firm": "立场坚定・维护原条款",
        "rev_ai.stance.firm.desc": "守住基准价格与 SLA 底线，明确驳回不利条款",
        "rev_ai.stance.balanced": "折中协商・互利妥协",
        "rev_ai.stance.balanced.desc": "在关键数字或里程碑上提出互换条件",
        "rev_ai.stance.clarify_and_accept": "附条件确认接受",
        "rev_ai.stance.clarify_and_accept.desc": "书面锁定最终金额、日期与交付边界",

        // Counter-Proposal Sheet
        "rev_ai.counter.title": "跨语言反提案谈判台",
        "rev_ai.counter.subtitle": "基于选中的红线条款生成对方语言的专业回复，附母语回译与数字校验",
        "rev_ai.counter.close": "关闭",
        "rev_ai.counter.clauses_section": "需回应的变更条款（已选 %lld / %lld）",
        "rev_ai.counter.select_critical_watch": "高危与关注项",
        "rev_ai.counter.select_all": "全选",
        "rev_ai.counter.stance_section": "谈判立场",
        "rev_ai.counter.reply_lang": "回复语言",
        "rev_ai.counter.auto_lang": "自动识别（%@）",
        "rev_ai.counter.note_label": "补充谈判指令（可选）",
        "rev_ai.counter.note_placeholder": "例如：坚持按季付款、上线日期不晚于 2 月 20 日、保留 95 折优惠…",
        "rev_ai.counter.generate": "生成反提案草稿",
        "rev_ai.counter.regenerate": "重新生成",
        "rev_ai.counter.generating": "正在生成对方语言草稿与母语回译…",
        "rev_ai.counter.subject_label": "邮件主题",
        "rev_ai.counter.body_label": "回复正文（%@）",
        "rev_ai.counter.back_translation_title": "母语回译对照（%@）",
        "rev_ai.counter.strategy_note": "谈判策略说明",
        "rev_ai.counter.factual_title": "关键数字与日期一致性校验",
        "rev_ai.counter.factual_all_ok": "全部 %lld 项关键数值与日期均已准确保留",
        "rev_ai.counter.factual_missing": "%lld / %lld 项关键数值未在草稿中体现",
        "rev_ai.counter.factual_none": "所选条款中未检测到关键数值或日期",
        "rev_ai.counter.copy_draft": "复制草稿",
        "rev_ai.counter.copied_draft": "已复制",
        "rev_ai.counter.open_compose": "转入撰写窗口",
        "rev_ai.counter.need_clause_hint": "请在左侧至少勾选一条变更条款，再生成有针对性的反提案回复。",
        "rev_ai.counter.ai_disabled_banner": "实时 AI 未开启 — 前往「设置 → AI」启用后即可生成自定义反提案。",

        // Markdown Export
        "rev_ai.md.title": "# AI 语义红线批注纪要",
        "rev_ai.md.base": "基准版本",
        "rev_ai.md.target": "对比版本",
        "rev_ai.md.overall_risk": "综合风险评级",
        "rev_ai.md.detected_lang": "识别原文语种",
        "rev_ai.md.executive_summary": "核心结论",
        "rev_ai.md.changes_section": "实质变更清单",
        "rev_ai.md.unchanged_section": "已核验未变更项",
        "rev_ai.md.no_changes": "_暂未识别到实质性变更。_",
    ]

    public static var allKeys: [String] {
        Array(enTable.keys).sorted()
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func formatted(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
