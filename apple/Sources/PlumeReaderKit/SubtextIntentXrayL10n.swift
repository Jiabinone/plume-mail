import Foundation

/// Symmetric EN and ZH-Hans localization dictionary for the Reader Cross-Language Subtext,
/// Cultural Pragmatics & Hidden Intent X-Ray Studio.
public enum SubtextIntentXrayL10n {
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
        "xray.trigger.help": "Cross-Language Subtext & Cultural Intent X-Ray",
        "xray.trigger.cues_detected": "Subtext & Cultural Intent X-Ray (%d pragmatic cues detected)",

        "xray.sheet.title": "Subtext & Cultural Intent X-Ray",
        "xray.sheet.subtitle": "Decode cultural pragmatics, hidden objections, misreading traps, and calibrated replies.",
        "xray.sheet.close": "Done",
        "xray.action.analyze": "Run X-Ray",
        "xray.action.reanalyze": "Re-Analyze",
        "xray.action.analyzing": "Scanning Subtext…",
        "xray.lang.output": "Analyze in",

        "xray.badge.ai": "AI X-Ray",
        "xray.badge.heuristic": "Local Heuristic",
        "xray.badge.demo": "Demo X-Ray",
        "xray.meta.source_lang": "Source: %@",
        "xray.meta.cultural_norm": "Norm: %@",
        "xray.meta.cues_count": "%d cues flagged",

        "xray.demo.banner": "Demo Mode: Showing curated cross-cultural pragmatic X-Ray & reply blueprints for this email.",
        "xray.ai_disabled.banner": "Live AI is disabled in Settings. Showing instant local pragmatic heuristics — enable AI for deep contextual decoding.",
        "xray.ai_disabled.settings": "AI Settings",
        "xray.error.failed": "Live AI X-Ray fell back to local heuristics: %@",
        "xray.error.empty_email": "This email does not contain enough body text to analyze subtext.",

        "xray.hero.tone_label": "Emotional Temperature",
        "xray.hero.directness_label": "Directness Spectrum",
        "xray.hero.urgency_label": "Pragmatic Urgency",
        "xray.hero.verdict_label": "Executive Subtext Verdict",
        "xray.urgency.low": "Low Pressure",
        "xray.urgency.moderate": "Measured Pace",
        "xray.urgency.high": "Time-Sensitive",
        "xray.urgency.critical": "Immediate Escalation",

        "xray.tone.calmConstructive": "Calm & Constructive",
        "xray.tone.warmCollaborative": "Warm & Collaborative",
        "xray.tone.guardedCautious": "Guarded & Cautious",
        "xray.tone.firmEscalating": "Firm / Escalating",
        "xray.tone.politeDecline": "Polite Soft-Decline",
        "xray.tone.urgentBlunt": "Urgent & Blunt",

        "xray.directness.highContextIndirect": "High-Context Indirect",
        "xray.directness.highContextIndirect.desc": "Relies on politeness cushions, implication, and face-saving phrasing.",
        "xray.directness.balancedProfessional": "Balanced Professional",
        "xray.directness.balancedProfessional.desc": "Mixes diplomatic framing with clear operational expectations.",
        "xray.directness.lowContextDirect": "Low-Context Direct",
        "xray.directness.lowContextDirect.desc": "States constraints and expectations explicitly with minimal softening.",

        "xray.signal_kind.softNo": "Soft No",
        "xray.signal_kind.hiddenUrgency": "Hidden Urgency",
        "xray.signal_kind.powerBoundary": "Power / Boundary",
        "xray.signal_kind.politeHedge": "Polite Hedge",
        "xray.signal_kind.sincerePraise": "Sincere Goodwill",
        "xray.signal_kind.riskWarning": "Risk Warning",
        "xray.signal_kind.directNormal": "Direct Fact",

        "xray.section.signals.title": "Between the Lines",
        "xray.section.signals.subtitle": "Exact phrases from this email paired with literal meaning vs. real cultural intent.",
        "xray.signal.literal": "Literal Surface",
        "xray.signal.subtext": "Real Pragmatic Subtext",

        "xray.section.hidden_asks.title": "Hidden Asks & Implicit Deadlines",
        "xray.section.hidden_asks.empty": "No unstated asks detected beyond the explicit text.",

        "xray.section.traps.title": "Cross-Cultural Misreading Traps",
        "xray.section.traps.why_misread": "Why It's Misread",
        "xray.section.traps.reality_check": "Reality Check",
        "xray.section.traps.empty": "Low risk of cross-cultural misreading in this message.",

        "xray.section.replies.title": "Calibrated Cross-Language Replies",
        "xray.section.replies.subtitle": "Ready-to-send drafts in the sender's language with native back-translation verification.",
        "xray.reply.target_draft": "Sender-Language Reply (%@)",
        "xray.reply.back_translation": "Native Back-Translation",
        "xray.reply.show_back_translation": "Show Back-Translation",
        "xray.reply.hide_back_translation": "Hide Back-Translation",
        "xray.reply.why_works": "Why This Works",
        "xray.reply.copy": "Copy Reply",
        "xray.reply.open_compose": "Open in Compose",

        "xray.toast.copied_reply": "Copied calibrated reply to clipboard",
        "xray.toast.opened_compose": "Pre-filled calibrated reply in Compose",

        "xray.loading.title": "Scanning Cultural Pragmatics & Subtext…",
        "xray.loading.subtitle": "Analyzing tone temperature, hedging markers, hidden objections, and drafting replies.",
        "xray.empty.title": "Ready to X-Ray This Email",
        "xray.empty.subtitle": "Run the Subtext X-Ray to uncover hidden asks, misreading risks, and calibrated cross-language replies.",

        "xray.footer.glossary_active": "%d glossary terms honored",
        "xray.footer.generated_at": "Updated %@",
    ]

    private static let zhHans: [String: String] = [
        "xray.trigger.help": "跨语言言外之意与文化语用 X 光透视",
        "xray.trigger.cues_detected": "言外之意与文化语用 X 光透视（检测到 %d 处语用信号）",

        "xray.sheet.title": "言外之意与文化语用 X 光透视",
        "xray.sheet.subtitle": "穿透表面客套，还原隐性诉求、跨文化误读陷阱，并生成母语回译校准的高情商回复。",
        "xray.sheet.close": "完成",
        "xray.action.analyze": "开始透视分析",
        "xray.action.reanalyze": "重新分析",
        "xray.action.analyzing": "正在透视潜台词…",
        "xray.lang.output": "解析语言",

        "xray.badge.ai": "AI 深度透视",
        "xray.badge.heuristic": "本地语用启发式",
        "xray.badge.demo": "演示透视样本",
        "xray.meta.source_lang": "来信语种：%@",
        "xray.meta.cultural_norm": "语境规范：%@",
        "xray.meta.cues_count": "标记 %d 处语用信号",

        "xray.demo.banner": "演示模式：已加载情境化跨文化语用 X 光分析与可一键发送的多语种回复蓝图。",
        "xray.ai_disabled.banner": "设置中尚未开启实时 AI，当前展示本地语用启发式分析；开启 AI 可获全文语义级深度透视。",
        "xray.ai_disabled.settings": "AI 设置",
        "xray.error.failed": "实时 AI 透视失败，已自动降级为本地语用分析：%@",
        "xray.error.empty_email": "当前邮件正文过短，暂无法进行言外之意分析。",

        "xray.hero.tone_label": "情绪温度",
        "xray.hero.directness_label": "表达直接度",
        "xray.hero.urgency_label": "隐性紧迫度",
        "xray.hero.verdict_label": "高管级潜台词总评",
        "xray.urgency.low": "低紧迫度",
        "xray.urgency.moderate": "节奏平稳",
        "xray.urgency.high": "需尽快推进",
        "xray.urgency.critical": "高压 / 紧急升级",

        "xray.tone.calmConstructive": "冷静且具建设性",
        "xray.tone.warmCollaborative": "温和协作",
        "xray.tone.guardedCautious": "谨慎试探 / 留有余地",
        "xray.tone.firmEscalating": "态度强硬 / 升级施压",
        "xray.tone.politeDecline": "礼貌软拒绝",
        "xray.tone.urgentBlunt": "直接急迫",

        "xray.directness.highContextIndirect": "高语境委婉型",
        "xray.directness.highContextIndirect.desc": "依赖礼貌缓冲、留白暗示与顾全双方颜面的措辞。",
        "xray.directness.balancedProfessional": "商务均衡型",
        "xray.directness.balancedProfessional.desc": "兼顾外交式得体表达与清晰的业务推进诉求。",
        "xray.directness.lowContextDirect": "低语境直白型",
        "xray.directness.lowContextDirect.desc": "直陈边界、约束条件与时间节点，几乎不做情绪修饰。",

        "xray.signal_kind.softNo": "礼貌软拒绝",
        "xray.signal_kind.hiddenUrgency": "隐性催办",
        "xray.signal_kind.powerBoundary": "权力与边界",
        "xray.signal_kind.politeHedge": "客套缓冲语",
        "xray.signal_kind.sincerePraise": "真诚善意",
        "xray.signal_kind.riskWarning": "风险预警",
        "xray.signal_kind.directNormal": "直白陈述",

        "xray.section.signals.title": "字里行间透视（表层字面 vs 真实意图）",
        "xray.section.signals.subtitle": "抽取来信原句，对照表面字面含义与跨文化语境下的真实潜台词。",
        "xray.signal.literal": "表面字面意思",
        "xray.signal.subtext": "真实语用潜台词",

        "xray.section.hidden_asks.title": "隐含诉求与未明言期限",
        "xray.section.hidden_asks.empty": "除明确列出的事项外，暂未发现额外隐性诉求。",

        "xray.section.traps.title": "跨文化误读预警",
        "xray.section.traps.why_misread": "为何容易误读",
        "xray.section.traps.reality_check": "真实语境校准",
        "xray.section.traps.empty": "该邮件跨文化误读风险较低。",

        "xray.section.replies.title": "跨语言得体回复蓝图",
        "xray.section.replies.subtitle": "直接生成对方母语的得体回复草稿，并附带中文回译以防措辞失真。",
        "xray.reply.target_draft": "对方语言回复草稿（%@）",
        "xray.reply.back_translation": "母语回译核对",
        "xray.reply.show_back_translation": "展开回译核对",
        "xray.reply.hide_back_translation": "收起回译核对",
        "xray.reply.why_works": "语用奏效原因",
        "xray.reply.copy": "复制回复",
        "xray.reply.open_compose": "在写信窗口打开",

        "xray.toast.copied_reply": "已复制得体回复草稿到剪贴板",
        "xray.toast.opened_compose": "已在写信窗口预填得体回复草稿",

        "xray.loading.title": "正在扫描跨文化语用信号与潜台词…",
        "xray.loading.subtitle": "正在评估情绪温度、委婉拒绝线索、隐性死线并起草母语回译回复。",
        "xray.empty.title": "准备透视此邮件潜台词",
        "xray.empty.subtitle": "启动 X 光透视，立即识别隐性诉求、文化误读陷阱并获得可发送的回复蓝图。",

        "xray.footer.glossary_active": "已遵循 %d 条术语库规则",
        "xray.footer.generated_at": "更新于 %@",
    ]
}
