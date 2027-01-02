import Foundation

/// English and Simplified Chinese localization dictionary for AI Thread Timeline
/// Bilingual Narrative Arc, Inflection Radar & Catch-Up Studio (`thread.arc.*`).
public enum ThreadTimelineAiArcL10n: Sendable {
    public static let enTable: [String: String] = [
        // Drawer / Strip
        "thread.arc.strip.title": "AI Narrative Arc",
        "thread.arc.strip.trigger": "AI Bilingual Arc",
        "thread.arc.strip.trigger_help": "Open AI Thread Timeline Bilingual Narrative Arc, Inflection Radar & Catch-Up Studio",
        "thread.arc.strip.inflections_count": "%lld inflections",
        "thread.arc.strip.inflection_single": "1 inflection",
        "thread.arc.strip.no_inflections": "Steady cadence",
        "thread.arc.strip.jump_help": "Jump to turn T%lld",

        // Languages
        "thread.arc.lang.auto": "Auto (Locale)",
        "thread.arc.lang.auto_short": "Auto",

        // Stances
        "thread.arc.stance.proposal": "Proposal",
        "thread.arc.stance.counter": "Counter-Terms",
        "thread.arc.stance.approval": "Approval",
        "thread.arc.stance.blocker": "Blocker",
        "thread.arc.stance.escalation": "Escalation",
        "thread.arc.stance.update": "Update",
        "thread.arc.stance.question": "Question",

        // Inflection Kinds
        "thread.arc.inflection.scope_shift": "Scope Shift",
        "thread.arc.inflection.pricing_or_terms": "Pricing / Terms",
        "thread.arc.inflection.deadline_move": "Deadline Move",
        "thread.arc.inflection.silence_gap": "Silence Gap",
        "thread.arc.inflection.language_switch": "Language Switch",
        "thread.arc.inflection.escalation": "Escalation",

        // Momentum
        "thread.arc.momentum.progressing": "Progressing",
        "thread.arc.momentum.stalled": "Stalled",
        "thread.arc.momentum.escalated": "Escalated",
        "thread.arc.momentum.resolved": "Resolved",

        // Studio Shell
        "thread.arc.studio.title": "AI Bilingual Narrative Arc & Catch-Up Studio",
        "thread.arc.studio.subtitle": "Trace cross-language narrative evolution, pinpoint turning points, and brief latecomers in seconds.",
        "thread.arc.studio.close": "Close",
        "thread.arc.studio.refresh": "Refresh Live AI",
        "thread.arc.studio.refresh_help": "Re-synthesize thread arc and bilingual catch-up memo using Live AI",
        "thread.arc.studio.loading": "Hydrating thread turns & synthesizing bilingual narrative arc…",
        "thread.arc.studio.ai_disabled": "AI is disabled. Showing deterministic local timeline analysis — enable AI in Settings for live bilingual synthesis.",
        "thread.arc.studio.open_ai_settings": "AI Settings",
        "thread.arc.studio.retry": "Retry",

        // Badges
        "thread.arc.badge.demo": "Demo Sample",
        "thread.arc.badge.cached": "Cached",
        "thread.arc.badge.live_ai": "Live AI",
        "thread.arc.badge.local": "Local Baseline",
        "thread.arc.badge.glossary": "%lld terms locked",
        "thread.arc.badge.turns": "%lld turns",

        // Tabs
        "thread.arc.tab.arc": "Narrative Arc",
        "thread.arc.tab.radar": "Inflection Radar (%lld)",
        "thread.arc.tab.catchup": "Catch-Up Memo",

        // Narrative Arc Tab
        "thread.arc.arc.chapters_heading": "Narrative Chapters",
        "thread.arc.arc.turns_heading": "Chronological Turn-by-Turn Evolution",
        "thread.arc.arc.fact_anchor": "Anchor: %@",
        "thread.arc.arc.gap_hours": "+%lldh gap",
        "thread.arc.arc.gap_days": "+%lldd %lldh silence",
        "thread.arc.arc.inflection_tag": "Turning Point",
        "thread.arc.arc.show_original": "Original Quote",
        "thread.arc.arc.hide_original": "Hide Quote",
        "thread.arc.arc.jump_turn": "Jump to Turn",
        "thread.arc.arc.empty": "Select or expand a thread to inspect its narrative arc.",

        // Inflection Radar Tab
        "thread.arc.radar.heading": "Detected Turning Points & Bottlenecks",
        "thread.arc.radar.empty_title": "No sharp inflections detected",
        "thread.arc.radar.empty_subtitle": "This conversation progressed with consistent language and response cadence.",
        "thread.arc.radar.preserved_facts": "Preserved Facts",
        "thread.arc.radar.severity.high": "High Impact",
        "thread.arc.radar.severity.medium": "Key Shift",
        "thread.arc.radar.severity.low": "Signal",

        // Catch-Up Memo Tab
        "thread.arc.catchup.target_language": "Target Language",
        "thread.arc.catchup.fact_guard_ok": "Fact Guard Verified (%lld facts)",
        "thread.arc.catchup.fact_guard_warn": "Fact Guard: %lld missing (%@)",
        "thread.arc.catchup.fact_guard_none": "Fact Guard Ready",
        "thread.arc.catchup.target_pane": "Target Onboarding Memo",
        "thread.arc.catchup.back_pane": "Native Back-Translation Verification",
        "thread.arc.catchup.back_unavailable": "Back-translation matches target locale or is pending live translation.",
        "thread.arc.catchup.copy_target": "Copy Target",
        "thread.arc.catchup.copy_bilingual": "Copy Bilingual",
        "thread.arc.catchup.copied": "Copied",
        "thread.arc.catchup.open_compose": "Open in Compose (CC Handoff)",
        "thread.arc.catchup.compose_subject_prefix": "Catch-Up Brief: %@",

        // Markdown Export
        "thread.arc.md.title": "Bilingual Catch-Up Memo",
        "thread.arc.md.target_section": "Stakeholder Handoff Memo",
        "thread.arc.md.back_section": "Native Verification Back-Translation",
        "thread.arc.md.fact_guard": "Fact Guard",
    ]

    public static let zhHansTable: [String: String] = [
        // Drawer / Strip
        "thread.arc.strip.title": "AI 叙事脉络",
        "thread.arc.strip.trigger": "AI 双语脉络",
        "thread.arc.strip.trigger_help": "打开会话时间轴 AI 双语叙事脉络、转折雷达与跨语言新人接力简报工作室",
        "thread.arc.strip.inflections_count": "%lld 处转折",
        "thread.arc.strip.inflection_single": "1 处转折",
        "thread.arc.strip.no_inflections": "节奏平稳",
        "thread.arc.strip.jump_help": "跳转到第 T%lld 轮",

        // Languages
        "thread.arc.lang.auto": "自动（跟随界面语言）",
        "thread.arc.lang.auto_short": "自动",

        // Stances
        "thread.arc.stance.proposal": "初始提案",
        "thread.arc.stance.counter": "还价/改条款",
        "thread.arc.stance.approval": "拍板确认",
        "thread.arc.stance.blocker": "阻塞卡点",
        "thread.arc.stance.escalation": "升级催办",
        "thread.arc.stance.update": "进度同步",
        "thread.arc.stance.question": "待确认提问",

        // Inflection Kinds
        "thread.arc.inflection.scope_shift": "范围变更",
        "thread.arc.inflection.pricing_or_terms": "价格/条款调整",
        "thread.arc.inflection.deadline_move": "交期/截止日变动",
        "thread.arc.inflection.silence_gap": "长静默断档",
        "thread.arc.inflection.language_switch": "语种切换",
        "thread.arc.inflection.escalation": "风险升级",

        // Momentum
        "thread.arc.momentum.progressing": "推进中",
        "thread.arc.momentum.stalled": "已停滞",
        "thread.arc.momentum.escalated": "已升级",
        "thread.arc.momentum.resolved": "已拍板闭环",

        // Studio Shell
        "thread.arc.studio.title": "AI 双语叙事脉络与新人接力工作室",
        "thread.arc.studio.subtitle": "还原跨语言对话演进脉络、定位关键转折点，一键生成新人双语接力简报。",
        "thread.arc.studio.close": "关闭",
        "thread.arc.studio.refresh": "刷新 Live AI",
        "thread.arc.studio.refresh_help": "使用 Live AI 重新合成双语叙事脉络与接力简报",
        "thread.arc.studio.loading": "正在水合会话正文并合成双语叙事脉络…",
        "thread.arc.studio.ai_disabled": "AI 尚未启用，当前展示本地结构化时间轴基准——可在设置中开启 AI 以获取实时双语合成。",
        "thread.arc.studio.open_ai_settings": "AI 设置",
        "thread.arc.studio.retry": "重试",

        // Badges
        "thread.arc.badge.demo": "演示样本",
        "thread.arc.badge.cached": "已缓存",
        "thread.arc.badge.live_ai": "Live AI",
        "thread.arc.badge.local": "本地基准",
        "thread.arc.badge.glossary": "已锁定 %lld 条术语",
        "thread.arc.badge.turns": "共 %lld 轮",

        // Tabs
        "thread.arc.tab.arc": "双语叙事脉络",
        "thread.arc.tab.radar": "转折雷达 (%lld)",
        "thread.arc.tab.catchup": "新人接力简报",

        // Narrative Arc Tab
        "thread.arc.arc.chapters_heading": "叙事章节演进",
        "thread.arc.arc.turns_heading": "按时间顺序逐轮脉络",
        "thread.arc.arc.fact_anchor": "关键锚点：%@",
        "thread.arc.arc.gap_hours": "间隔 +%lld 小时",
        "thread.arc.arc.gap_days": "静默 +%lld 天 %lld 小时",
        "thread.arc.arc.inflection_tag": "关键转折",
        "thread.arc.arc.show_original": "原文摘录",
        "thread.arc.arc.hide_original": "收起原文",
        "thread.arc.arc.jump_turn": "跳转该轮",
        "thread.arc.arc.empty": "展开或选中邮件会话以查看双语叙事脉络。",

        // Inflection Radar Tab
        "thread.arc.radar.heading": "已识别的转折点与卡点雷达",
        "thread.arc.radar.empty_title": "暂未检测到剧烈转折",
        "thread.arc.radar.empty_subtitle": "当前会话语种与回复节奏保持稳定，推进顺畅。",
        "thread.arc.radar.preserved_facts": "锁定关键事实",
        "thread.arc.radar.severity.high": "高影响转折",
        "thread.arc.radar.severity.medium": "核心变更",
        "thread.arc.radar.severity.low": "跨语信号",

        // Catch-Up Memo Tab
        "thread.arc.catchup.target_language": "简报目标语种",
        "thread.arc.catchup.fact_guard_ok": "事实守卫已校验（%lld 项关键数值/日期）",
        "thread.arc.catchup.fact_guard_warn": "事实守卫提示：缺失 %lld 项（%@）",
        "thread.arc.catchup.fact_guard_none": "事实守卫就绪",
        "thread.arc.catchup.target_pane": "目标语种接力简报",
        "thread.arc.catchup.back_pane": "母语回译核验对照",
        "thread.arc.catchup.back_unavailable": "目标语种与当前界面语言一致，或尚待实时回译。",
        "thread.arc.catchup.copy_target": "复制目标语简报",
        "thread.arc.catchup.copy_bilingual": "复制双语对照",
        "thread.arc.catchup.copied": "已复制",
        "thread.arc.catchup.open_compose": "带入写信（CC 交接）",
        "thread.arc.catchup.compose_subject_prefix": "接力简报：%@",

        // Markdown Export
        "thread.arc.md.title": "跨语言新人接力简报",
        "thread.arc.md.target_section": "对外交接简报正文",
        "thread.arc.md.back_section": "母语回译核验",
        "thread.arc.md.fact_guard": "事实守卫",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let table = isZh ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func formatted(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: Locale(identifier: localeCode), arguments: args)
    }
}
