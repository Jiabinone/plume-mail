import Foundation

/// Self-contained EN / ZH-Hans localization table with 100% key parity for
/// Reader AI Contract & Terms Clause Bilingual Risk Decoder & Redline Negotiation Studio.
public enum ContractRedlineAiL10n: Sendable {
    public static func resolvedLocaleCode(from localeCode: String) -> String {
        let norm = localeCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        return norm.hasPrefix("zh") ? "zh-Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = (resolved == "zh-Hans") ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func formatted(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }

    public static let enTable: [String: String] = [
        // Banner
        "contract_ai.banner.title": "Contract & Terms Redline Radar",
        "contract_ai.banner.signals_count": "%lld clause signals",
        "contract_ai.banner.demo_badge": "Demo",
        "contract_ai.banner.open_studio": "AI Redline Decode",
        "contract_ai.banner.help": "Open AI Contract Clause Risk Decoder & Bilingual Redline Studio",
        "contract_ai.banner.a11y": "Contract and terms redline radar detected %@ with %lld clause signals",

        // Dimensions
        "contract_ai.dim.all": "All Dimensions",
        "contract_ai.dim.auto_renewal": "Auto-Renewal & Lock-In",
        "contract_ai.dim.liability_indemnity": "Liability & Indemnity",
        "contract_ai.dim.ip_exclusivity": "IP & Exclusivity",
        "contract_ai.dim.price_escalation": "Price Escalation",
        "contract_ai.dim.termination_penalty": "Termination Penalty",
        "contract_ai.dim.data_ai_rights": "Data & AI Rights",
        "contract_ai.dim.governing_law_arbitration": "Governing Law & Arbitration",

        // Risk Levels
        "contract_ai.risk.all": "All Severities",
        "contract_ai.risk.critical": "Critical",
        "contract_ai.risk.high": "High Risk",
        "contract_ai.risk.moderate": "Moderate",
        "contract_ai.risk.favorable": "Favorable",

        // Stances
        "contract_ai.stance.collaborative": "Collaborative Soften",
        "contract_ai.stance.collaborative.desc": "Preserve partnership goodwill while requesting balanced market edits",
        "contract_ai.stance.firm_commercial": "Firm Commercial Baseline",
        "contract_ai.stance.firm_commercial.desc": "Hold liability caps, notice windows, and price ceilings unambiguously",
        "contract_ai.stance.legal_counsel_escalation": "Legal Counsel Escalation",
        "contract_ai.stance.legal_counsel_escalation.desc": "Request formal redline markup & counsel review prior to execution",

        // Fact-Guard & Source
        "contract_ai.fact_guard.verified": "Fact-Guard Verified",
        "contract_ai.fact_guard.unverified_token": "Verify Figures",
        "contract_ai.fact_guard.all_verified": "Fact-Guard: All numbers & notice windows verified in source",
        "contract_ai.fact_guard.unverified_warning": "Fact-Guard: %lld item(s) contain figures requiring manual check",
        "contract_ai.source.live_ai": "Live AI",
        "contract_ai.source.local_fallback": "Offline Heuristic",
        "contract_ai.source.demo": "Demo Sample",

        // Studio Sheet Header & Hero
        "contract_ai.studio.title": "Contract Clause Redline Studio",
        "contract_ai.studio.subtitle": "Bilingual risk decoding, market benchmarks & cross-language counter-proposals",
        "contract_ai.studio.close": "Close",
        "contract_ai.studio.reanalyze": "Re-analyze",
        "contract_ai.studio.reanalyze_help": "Re-run clause risk audit against the email text",
        "contract_ai.studio.loading": "Decoding contract clauses & running numeric Fact-Guard…",
        "contract_ai.studio.risk_score": "Risk %lld/100",
        "contract_ai.studio.grade_label": "Grade %@",
        "contract_ai.studio.lang_badge": "Lang: %@",
        "contract_ai.studio.deadlines_title": "Key Notice & Milestone Windows",
        "contract_ai.studio.deadline_unverified": "Not verbatim in email",

        // Filters & Selection
        "contract_ai.filter.dimension": "Dimension",
        "contract_ai.filter.select_high": "Select Critical & High",
        "contract_ai.filter.select_all": "Select All",
        "contract_ai.filter.clear_all": "Clear",
        "contract_ai.filter.selected_count": "%lld/%lld selected for counter-proposal",
        "contract_ai.filter.empty": "No clauses match the active severity or dimension filter.",

        // Clause Card
        "contract_ai.clause.include_toggle": "Include in counter-proposal",
        "contract_ai.clause.verbatim_quote": "Verbatim Source Quote",
        "contract_ai.clause.plain_impact_en": "Plain Impact (EN)",
        "contract_ai.clause.plain_impact_zh": "白话影响 (ZH)",
        "contract_ai.clause.market_benchmark": "Market Benchmark",
        "contract_ai.clause.suggested_redline": "Suggested Redline (Counterparty Lang)",
        "contract_ai.clause.back_translation": "Native Back-Translation Verification",
        "contract_ai.clause.tokens_label": "Tokens: %@",
        "contract_ai.clause.expand": "Expand clause details",
        "contract_ai.clause.collapse": "Collapse clause details",

        // Counter-Proposal Panel
        "contract_ai.counter.title": "Cross-Language Counter-Proposal Studio",
        "contract_ai.counter.show_drawer": "Open Counter-Proposal Studio",
        "contract_ai.counter.hide_drawer": "Collapse",
        "contract_ai.counter.stance_label": "Stance",
        "contract_ai.counter.target_lang": "Reply Language",
        "contract_ai.counter.auto_lang": "Auto (%@)",
        "contract_ai.counter.instruction_placeholder": "Optional deal constraint (e.g., 30-day notice, 5% cap, 12-month liability)…",
        "contract_ai.counter.generate": "Generate Counter-Proposal",
        "contract_ai.counter.regenerate": "Regenerate",
        "contract_ai.counter.generating": "Drafting counterparty redline & mother-tongue back-translation…",
        "contract_ai.counter.need_selection": "Check at least one clause above to generate a targeted counter-proposal.",
        "contract_ai.counter.target_pane": "Counterparty Draft (%@)",
        "contract_ai.counter.back_pane": "Mother-Tongue Back-Translation (%@)",
        "contract_ai.counter.subject_prefix": "Subject: %@",
        "contract_ai.counter.unverified_nums": "Verify newly introduced figures: %@",
        "contract_ai.counter.verified_nums": "All quoted source figures preserved",

        // Footer & Notices
        "contract_ai.footer.disclaimer": "AI-assisted commercial clause review — not formal legal advice.",
        "contract_ai.footer.copy_brief": "Copy Bilingual Brief",
        "contract_ai.footer.copied_brief": "Brief Copied",
        "contract_ai.footer.open_reply_draft": "Open in Reply Draft",
        "contract_ai.notice.ai_disabled": "Live AI is off — showing deterministic offline analysis.",
        "contract_ai.notice.open_ai_settings": "AI Settings",
        "contract_ai.notice.error_fallback": "Live AI unavailable (%@). Switched to deterministic fallback.",

        // Markdown Brief
        "contract_ai.md.title": "# Contract & Terms AI Bilingual Redline Brief",
        "contract_ai.md.doc_type": "Document Type",
        "contract_ai.md.grade": "Risk Grade",
        "contract_ai.md.summary": "Executive Summary",
        "contract_ai.md.deadlines": "Key Notice Windows",
        "contract_ai.md.findings": "Clause Redline Findings",
        "contract_ai.md.counter": "Draft Counter-Proposal",
    ]

    public static let zhHansTable: [String: String] = [
        // Banner
        "contract_ai.banner.title": "合同与条款红线雷达",
        "contract_ai.banner.signals_count": "检出 %lld 项条款信号",
        "contract_ai.banner.demo_badge": "演示",
        "contract_ai.banner.open_studio": "AI 红线解码",
        "contract_ai.banner.help": "打开合同条款 AI 双语红线解码与反提案协商工作室",
        "contract_ai.banner.a11y": "合同与条款红线雷达识别到%@，共检出 %lld 项条款信号",

        // Dimensions
        "contract_ai.dim.all": "全部维度",
        "contract_ai.dim.auto_renewal": "自动续期与锁定期",
        "contract_ai.dim.liability_indemnity": "责任上限与赔偿",
        "contract_ai.dim.ip_exclusivity": "知识产权与排他性",
        "contract_ai.dim.price_escalation": "单方调价与涨价",
        "contract_ai.dim.termination_penalty": "提前解约违约金",
        "contract_ai.dim.data_ai_rights": "数据与 AI 训练授权",
        "contract_ai.dim.governing_law_arbitration": "管辖法律与仲裁",

        // Risk Levels
        "contract_ai.risk.all": "全部等级",
        "contract_ai.risk.critical": "高危红线",
        "contract_ai.risk.high": "高风险",
        "contract_ai.risk.moderate": "需留意",
        "contract_ai.risk.favorable": "利好/标准",

        // Stances
        "contract_ai.stance.collaborative": "合作共赢・柔化修改",
        "contract_ai.stance.collaborative.desc": "维持合作关系基调，温和请求按行业惯例对等修订条款",
        "contract_ai.stance.firm_commercial": "坚定商业底线",
        "contract_ai.stance.firm_commercial.desc": "明确守住责任上限、通知窗口与年度调价封顶红线",
        "contract_ai.stance.legal_counsel_escalation": "法务审阅升级",
        "contract_ai.stance.legal_counsel_escalation.desc": "要求对方提供正式红线修订稿并交由双方律师核阅",

        // Fact-Guard & Source
        "contract_ai.fact_guard.verified": "数字守卫已核验",
        "contract_ai.fact_guard.unverified_token": "需核对数值",
        "contract_ai.fact_guard.all_verified": "数字守卫：全部金额、比例与通知期均在原文核实",
        "contract_ai.fact_guard.unverified_warning": "数字守卫：%lld 项包含需人工复核的数值",
        "contract_ai.source.live_ai": "实时 AI",
        "contract_ai.source.local_fallback": "离线启发式",
        "contract_ai.source.demo": "演示样例",

        // Studio Sheet Header & Hero
        "contract_ai.studio.title": "合同条款双语红线工作室",
        "contract_ai.studio.subtitle": "双语风险解码、行业基准对照与跨语种反提案协商",
        "contract_ai.studio.close": "关闭",
        "contract_ai.studio.reanalyze": "重新解码",
        "contract_ai.studio.reanalyze_help": "基于邮件原文重新执行 7 维条款风险审计",
        "contract_ai.studio.loading": "正在解码条款风险并运行数字事实守卫…",
        "contract_ai.studio.risk_score": "风险分 %lld/100",
        "contract_ai.studio.grade_label": "评级 %@",
        "contract_ai.studio.lang_badge": "原文语种：%@",
        "contract_ai.studio.deadlines_title": "关键通知期与时间窗口",
        "contract_ai.studio.deadline_unverified": "原文未逐字匹配",

        // Filters & Selection
        "contract_ai.filter.dimension": "风险维度",
        "contract_ai.filter.select_high": "仅选高危/高风险",
        "contract_ai.filter.select_all": "全选条款",
        "contract_ai.filter.clear_all": "清空",
        "contract_ai.filter.selected_count": "已勾选 %lld/%lld 条纳入反提案",
        "contract_ai.filter.empty": "当前风险等级或维度筛选下暂无条款。",

        // Clause Card
        "contract_ai.clause.include_toggle": "纳入反提案",
        "contract_ai.clause.verbatim_quote": "原文逐字摘录",
        "contract_ai.clause.plain_impact_en": "Plain Impact (EN)",
        "contract_ai.clause.plain_impact_zh": "中文白话影响解析",
        "contract_ai.clause.market_benchmark": "行业市场基准对照",
        "contract_ai.clause.suggested_redline": "建议红线替换条文（对方语种）",
        "contract_ai.clause.back_translation": "母语回译核验",
        "contract_ai.clause.tokens_label": "关键数值：%@",
        "contract_ai.clause.expand": "展开条款详情",
        "contract_ai.clause.collapse": "收起条款详情",

        // Counter-Proposal Panel
        "contract_ai.counter.title": "跨语种反提案生成器",
        "contract_ai.counter.show_drawer": "展开反提案生成器",
        "contract_ai.counter.hide_drawer": "收起面板",
        "contract_ai.counter.stance_label": "谈判立场",
        "contract_ai.counter.target_lang": "回复语种",
        "contract_ai.counter.auto_lang": "自动匹配（%@）",
        "contract_ai.counter.instruction_placeholder": "可选底线备注（如：要求 30 天通知期、5% 涨价上限、12 个月责任封顶）…",
        "contract_ai.counter.generate": "生成反提案邮件",
        "contract_ai.counter.regenerate": "重新生成",
        "contract_ai.counter.generating": "正在起草外语反提案邮件并生成母语回译核验…",
        "contract_ai.counter.need_selection": "请先在上方勾选至少一条需要修改的条款。",
        "contract_ai.counter.target_pane": "对方语种反提案正文（%@）",
        "contract_ai.counter.back_pane": "母语回译核验（%@）",
        "contract_ai.counter.subject_prefix": "主题：%@",
        "contract_ai.counter.unverified_nums": "请复核反提案新增数值：%@",
        "contract_ai.counter.verified_nums": "引用的原合同数值已完整保留",

        // Footer & Notices
        "contract_ai.footer.disclaimer": "AI 辅助商业条款审阅，不构成正式法律意见。",
        "contract_ai.footer.copy_brief": "复制双语审阅简报",
        "contract_ai.footer.copied_brief": "已复制简报",
        "contract_ai.footer.open_reply_draft": "写入回复草稿",
        "contract_ai.notice.ai_disabled": "实时 AI 未开启，当前展示确定性离线解码结果。",
        "contract_ai.notice.open_ai_settings": "AI 设置",
        "contract_ai.notice.error_fallback": "实时 AI 暂不可用（%@），已切换离线兜底解析。",

        // Markdown Brief
        "contract_ai.md.title": "# 合同与条款 AI 双语红线审阅简报",
        "contract_ai.md.doc_type": "文档类型",
        "contract_ai.md.grade": "综合风险评级",
        "contract_ai.md.summary": "核心摘要",
        "contract_ai.md.deadlines": "关键通知期",
        "contract_ai.md.findings": "条款红线解析",
        "contract_ai.md.counter": "跨语种反提案草稿",
    ]
}
