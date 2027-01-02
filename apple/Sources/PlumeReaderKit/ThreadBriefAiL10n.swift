import Foundation

/// English and Simplified Chinese localization dictionary for AI Thread Decisions & Q&A
/// Bilingual Synthesizer, Open-Loop Radar, and Alignment Reply Studio.
public enum ThreadBriefAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Header triggers
        "tb_ai.trigger.title": "AI Deep Brief",
        "tb_ai.trigger.help": "Run AI bilingual semantic decision synthesis and cross-language open-loop radar",
        "tb_ai.reply_trigger.title": "Alignment Reply",
        "tb_ai.reply_trigger.help": "Open Cross-Language Alignment & Follow-Up Reply Studio",

        // Consensus & Open-Loop statuses
        "tb_ai.consensus.confirmed": "Confirmed",
        "tb_ai.consensus.tentative": "Tentative",
        "tb_ai.consensus.contested": "Contested",
        "tb_ai.openloop.blocking_open": "Blocking Open",
        "tb_ai.openloop.resolved_cross_lingually": "Resolved Cross-Lingually",
        "tb_ai.openloop.needs_clarification": "Needs Clarification",

        // Intents & Tones
        "tb_ai.intent.alignment_recap": "Alignment Recap",
        "tb_ai.intent.alignment_recap.desc": "Summarize agreed decisions, owners, and cutoffs",
        "tb_ai.intent.chase_open_loops": "Chase Open Loops",
        "tb_ai.intent.chase_open_loops.desc": "Politely follow up only on unresolved blockers",
        "tb_ai.intent.dual_language_update": "Dual-Language Update",
        "tb_ai.intent.dual_language_update.desc": "Parallel bilingual update for mixed-language teams",
        "tb_ai.tone.executive_concise": "Executive Concise",
        "tb_ai.tone.collaborative_warm": "Collaborative Warm",
        "tb_ai.tone.formal_board": "Formal Board",

        // Drawer UI
        "tb_ai.drawer.title": "AI Bilingual Deep Brief",
        "tb_ai.drawer.badge.demo": "Demo Sample",
        "tb_ai.drawer.badge.cached": "Cached",
        "tb_ai.drawer.badge.heuristic": "Local Fallback",
        "tb_ai.drawer.badge.glossary": "%lld terms",
        "tb_ai.drawer.refresh": "Refresh",
        "tb_ai.drawer.refresh_help": "Re-synthesize decisions and cross-language open loops",
        "tb_ai.drawer.copy_md": "Copy Bilingual Markdown",
        "tb_ai.drawer.copied_md": "Copied",
        "tb_ai.drawer.open_studio": "Alignment Reply",
        "tb_ai.drawer.close": "Collapse",
        "tb_ai.drawer.loading": "Synthesizing semantic decisions and cross-language Q&A…",
        "tb_ai.drawer.retry": "Retry",
        "tb_ai.drawer.empty_title": "Ready to synthesize across languages",
        "tb_ai.drawer.empty_subtitle": "Extract implicit decisions, pair cross-language Q&A, and surface blocking open loops.",
        "tb_ai.drawer.run": "Run AI Synthesis",
        "tb_ai.drawer.ai_disabled_notice": "AI is disabled. Showing deterministic local synthesis — enable AI in Settings for cross-language synthesis.",
        "tb_ai.drawer.open_ai_settings": "AI Settings",
        "tb_ai.drawer.tab.tldr": "Bilingual TL;DR",
        "tb_ai.drawer.tab.decisions": "Decisions (%lld)",
        "tb_ai.drawer.tab.radar": "Open-Loop Radar (%lld)",
        "tb_ai.drawer.tab.commitments": "Commitments (%lld)",
        "tb_ai.drawer.tldr.parallel": "Parallel Gloss",
        "tb_ai.drawer.decisions.empty": "No implicit or explicit decisions identified yet.",
        "tb_ai.drawer.owner_prefix": "Owner: %@",
        "tb_ai.drawer.jump": "Jump",
        "tb_ai.drawer.radar.empty": "No open loops or cross-language questions detected.",
        "tb_ai.drawer.radar.asked_by": "Asked by %@",
        "tb_ai.drawer.radar.awaiting": "Awaiting %@",
        "tb_ai.drawer.radar.resolved_note": "Resolution: %@",
        "tb_ai.drawer.commitments.empty": "No explicit dates or monetary figures captured.",
        "tb_ai.drawer.summary_counts": "%lld confirmed · %lld blocking open · %lld resolved cross-lingually",

        // Alignment Reply Studio Sheet
        "tb_ai.studio.title": "Cross-Language Alignment & Follow-Up Studio",
        "tb_ai.studio.subtitle": "Select confirmed decisions and blocking open loops to compose a calibrated reply",
        "tb_ai.studio.close": "Close",
        "tb_ai.studio.intent_label": "Reply Intent",
        "tb_ai.studio.tone_label": "Tone",
        "tb_ai.studio.lang_label": "Target Language",
        "tb_ai.studio.reply_all": "Reply All recipients",
        "tb_ai.studio.select_decisions": "Include Decisions (%lld/%lld)",
        "tb_ai.studio.select_loops": "Include Open Loops (%lld/%lld)",
        "tb_ai.studio.select_all": "All",
        "tb_ai.studio.select_none": "None",
        "tb_ai.studio.generate": "Generate Draft",
        "tb_ai.studio.regenerate": "Regenerate",
        "tb_ai.studio.generating": "Drafting aligned reply & verifying facts…",
        "tb_ai.studio.subject_label": "Subject",
        "tb_ai.studio.body_label": "Draft Body (%@)",
        "tb_ai.studio.back_translation_toggle": "Back-Translation Verification (%@)",
        "tb_ai.studio.back_translation_subject": "Subject: %@",
        "tb_ai.studio.fact_guard.clean": "Fact Guard: %lld/%lld figures, dates & IDs preserved",
        "tb_ai.studio.fact_guard.missing": "Fact Guard Warning: Missing %@",
        "tb_ai.studio.fact_guard.none": "Fact Guard: No numeric/date anchors required",
        "tb_ai.studio.copy_draft": "Copy Draft",
        "tb_ai.studio.copied_draft": "Copied",
        "tb_ai.studio.open_compose": "Open in Compose",
        "tb_ai.studio.ai_disabled": "Enable AI in Settings to draft live cross-language replies.",
        "tb_ai.studio.empty_hint": "Pick decisions or open loops on the left and generate a tailored reply.",

        // Markdown Export
        "tb_ai.md.title": "AI Bilingual Thread Synthesis",
        "tb_ai.md.languages": "Detected Languages",
        "tb_ai.md.tldr": "Executive TL;DR",
        "tb_ai.md.bilingual_tldr": "Parallel Gloss",
        "tb_ai.md.decisions": "Semantic Decisions",
        "tb_ai.md.open_loops": "Cross-Language Open-Loop Radar",
        "tb_ai.md.commitments": "Commitments & Key Figures",
        "tb_ai.md.none": "_None_",
    ]

    public static let zhHansTable: [String: String] = [
        // Header triggers
        "tb_ai.trigger.title": "AI 深度编译",
        "tb_ai.trigger.help": "运行 AI 双语语义决策编译与跨语种未决问题雷达",
        "tb_ai.reply_trigger.title": "跨语言对齐回复",
        "tb_ai.reply_trigger.help": "打开跨语言对齐纪要与未决追问回复工作室",

        // Consensus & Open-Loop statuses
        "tb_ai.consensus.confirmed": "已拍板",
        "tb_ai.consensus.tentative": "暂定",
        "tb_ai.consensus.contested": "有分歧",
        "tb_ai.openloop.blocking_open": "阻塞未决",
        "tb_ai.openloop.resolved_cross_lingually": "跨语种已答复",
        "tb_ai.openloop.needs_clarification": "待澄清",

        // Intents & Tones
        "tb_ai.intent.alignment_recap": "拍板对齐纪要",
        "tb_ai.intent.alignment_recap.desc": "汇总已达成决策、负责人与截止日期",
        "tb_ai.intent.chase_open_loops": "定向催办未决",
        "tb_ai.intent.chase_open_loops.desc": "仅列出尚未回答的阻塞问题并点名确认",
        "tb_ai.intent.dual_language_update": "双语同步简报",
        "tb_ai.intent.dual_language_update.desc": "输出适合跨国团队群发的双语对照正文",
        "tb_ai.tone.executive_concise": "高管精炼",
        "tb_ai.tone.collaborative_warm": "协作温和",
        "tb_ai.tone.formal_board": "正式书面",

        // Drawer UI
        "tb_ai.drawer.title": "AI 双语深度简报",
        "tb_ai.drawer.badge.demo": "演示样本",
        "tb_ai.drawer.badge.cached": "已缓存",
        "tb_ai.drawer.badge.heuristic": "本地降级",
        "tb_ai.drawer.badge.glossary": "%lld 术语",
        "tb_ai.drawer.refresh": "重新编译",
        "tb_ai.drawer.refresh_help": "重新运行 AI 语义决策与跨语种问答配对",
        "tb_ai.drawer.copy_md": "复制双语纪要",
        "tb_ai.drawer.copied_md": "已复制",
        "tb_ai.drawer.open_studio": "对齐回复",
        "tb_ai.drawer.close": "收起",
        "tb_ai.drawer.loading": "正在编译跨语种语义决策与未决问题雷达…",
        "tb_ai.drawer.retry": "重试",
        "tb_ai.drawer.empty_title": "准备就绪：AI 跨语种深度编译",
        "tb_ai.drawer.empty_subtitle": "识别隐性拍板、跨语种匹配问答闭环，并提炼阻塞追问与关键承诺。",
        "tb_ai.drawer.run": "开始 AI 编译",
        "tb_ai.drawer.ai_disabled_notice": "AI 未启用，当前展示本地确定性降级视图；前往设置开启 AI 可解锁跨语种深度编译。",
        "tb_ai.drawer.open_ai_settings": "前往 AI 设置",
        "tb_ai.drawer.tab.tldr": "双语 TL;DR",
        "tb_ai.drawer.tab.decisions": "决策台账 (%lld)",
        "tb_ai.drawer.tab.radar": "未决雷达 (%lld)",
        "tb_ai.drawer.tab.commitments": "承诺与数值 (%lld)",
        "tb_ai.drawer.tldr.parallel": "双语对照译文",
        "tb_ai.drawer.decisions.empty": "暂未识别到明确的语义决策。",
        "tb_ai.drawer.owner_prefix": "负责人：%@",
        "tb_ai.drawer.jump": "直达原邮件",
        "tb_ai.drawer.radar.empty": "未发现未决问题或跨语种问答记录。",
        "tb_ai.drawer.radar.asked_by": "提问：%@",
        "tb_ai.drawer.radar.awaiting": "待 %@ 回复",
        "tb_ai.drawer.radar.resolved_note": "已回应：%@",
        "tb_ai.drawer.commitments.empty": "未检测到明确的截止时间或金额承诺。",
        "tb_ai.drawer.summary_counts": "%lld 项已拍板 · %lld 项阻塞未决 · %lld 项跨语种已答复",

        // Alignment Reply Studio Sheet
        "tb_ai.studio.title": "跨语言对齐纪要与未决追问回复工作室",
        "tb_ai.studio.subtitle": "勾选需纳入的决策与阻塞未决项，一键生成含回译核验与事实保真的回复草稿",
        "tb_ai.studio.close": "关闭",
        "tb_ai.studio.intent_label": "回复意图",
        "tb_ai.studio.tone_label": "表达语气",
        "tb_ai.studio.lang_label": "目标语种",
        "tb_ai.studio.reply_all": "回复全部收件人 (Reply All)",
        "tb_ai.studio.select_decisions": "纳入决策 (%lld/%lld)",
        "tb_ai.studio.select_loops": "纳入未决项 (%lld/%lld)",
        "tb_ai.studio.select_all": "全选",
        "tb_ai.studio.select_none": "清空",
        "tb_ai.studio.generate": "生成对齐草稿",
        "tb_ai.studio.regenerate": "重新生成",
        "tb_ai.studio.generating": "正在生成双语对齐草稿并校验关键数值…",
        "tb_ai.studio.subject_label": "邮件主题",
        "tb_ai.studio.body_label": "草稿正文 (%@)",
        "tb_ai.studio.back_translation_toggle": "回译核验 (%@)",
        "tb_ai.studio.back_translation_subject": "主题：%@",
        "tb_ai.studio.fact_guard.clean": "Fact Guard 通过：已完整保留 %lld/%lld 项金额、日期与编号",
        "tb_ai.studio.fact_guard.missing": "Fact Guard 提醒：草稿中缺少 %@",
        "tb_ai.studio.fact_guard.none": "Fact Guard：所选条目暂无需要校验的数值或日期锚点",
        "tb_ai.studio.copy_draft": "复制草稿",
        "tb_ai.studio.copied_draft": "已复制",
        "tb_ai.studio.open_compose": "写入撰写窗口",
        "tb_ai.studio.ai_disabled": "请在设置中启用 AI 后生成实时跨语言对齐回复。",
        "tb_ai.studio.empty_hint": "在左侧勾选需要对齐的决策或未决追问，点击生成回复草稿。",

        // Markdown Export
        "tb_ai.md.title": "AI 双语会话决策与问答简报",
        "tb_ai.md.languages": "识别语种",
        "tb_ai.md.tldr": "核心结论 TL;DR",
        "tb_ai.md.bilingual_tldr": "双语对照",
        "tb_ai.md.decisions": "语义决策台账",
        "tb_ai.md.open_loops": "跨语种未决问题雷达",
        "tb_ai.md.commitments": "承诺与关键数值",
        "tb_ai.md.none": "_暂无_",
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

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
