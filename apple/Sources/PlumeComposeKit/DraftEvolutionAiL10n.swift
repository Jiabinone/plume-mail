import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// Compose Draft Evolution AI Semantic Diff, Tone/Commitment Drift Auditor & Bilingual Advisor Studio.
public enum DraftEvolutionAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "evo.trigger.button": "AI Evolution",
        "evo.trigger.help": "Semantic evolution audit, tone drift & bilingual draft synthesis",

        "evo.sheet.title": "Draft Evolution AI Studio",
        "evo.sheet.subtitle": "Compare semantic & tone shifts, guard dropped facts, and synthesize bilingual finals",

        "evo.tab.audit": "Semantic Audit & Drift",
        "evo.tab.synthesis": "Bilingual Synthesis & Verify",

        "evo.badge.live": "Live AI",
        "evo.badge.demo": "Demo Studio",
        "evo.badge.heuristic": "Local Guard",
        "evo.badge.cached": "Cached (24h)",

        "evo.action.done": "Done",
        "evo.action.refresh": "Re-analyze",
        "evo.action.copy": "Copy Draft",
        "evo.action.copied": "Copied",
        "evo.action.apply": "Apply to Draft",
        "evo.action.applied_toast": "Applied (backup saved)",

        "evo.compare.snapshot": "Snapshot",
        "evo.compare.current": "Current Draft",
        "evo.compare.untitled": "(No subject)",
        "evo.compare.identical_note": "Snapshot matches current draft — you can still localize or refine tone in Synthesis.",

        "evo.audit.summary_title": "Semantic Evolution Summary",
        "evo.audit.improvements_title": "Key Improvements",
        "evo.audit.risks_title": "Risks & Subtle Shifts",
        "evo.audit.coaching_title": "Cross-Border Etiquette Coaching",
        "evo.audit.running": "Analyzing semantic & tone evolution…",
        "evo.audit.empty_items": "None flagged.",

        "evo.tone.title": "Tone & Diplomacy Shift Radar",
        "evo.tone.axis.directness": "Directness",
        "evo.tone.axis.warmth": "Warmth",
        "evo.tone.axis.formality": "Formality",
        "evo.tone.axis.clarity": "Clarity",
        "evo.tone.dir.higher": "Higher",
        "evo.tone.dir.steady": "Steady",
        "evo.tone.dir.lower": "Lower",

        "evo.facts.title": "Dropped-Fact & Commitment Guard",
        "evo.facts.subtitle": "Click items from the snapshot to pin & restore them in Bilingual Synthesis",
        "evo.facts.preserved_fmt": "%lld verified preserved",
        "evo.facts.none_dropped": "All numbers, dates, amounts, links, and commitments from the snapshot are still intact.",
        "evo.facts.kind.amount": "Amount",
        "evo.facts.kind.date": "Date / Time",
        "evo.facts.kind.url": "URL",
        "evo.facts.kind.email": "Email",
        "evo.facts.kind.number": "Number",
        "evo.facts.kind.commitment": "Commitment",
        "evo.facts.status.dropped": "Dropped",
        "evo.facts.status.altered": "Altered",
        "evo.facts.selected_count_fmt": "%lld pinned to restore",
        "evo.facts.select_all": "Select All",
        "evo.facts.clear_selection": "Clear",
        "evo.facts.send_to_synthesis": "Restore in Synthesis",

        "evo.goal.label": "Synthesis Goal",
        "evo.goal.restore_facts": "Restore Dropped Facts",
        "evo.goal.restore_facts.desc": "Weave pinned facts & commitments back into the current draft cleanly",
        "evo.goal.executive_concise": "Executive Concise",
        "evo.goal.executive_concise.desc": "Tighten prose into crisp executive bullets while keeping all facts",
        "evo.goal.diplomatic_soften": "Diplomatic & Tactful",
        "evo.goal.diplomatic_soften.desc": "Soften blunt phrasing and add collaborative cross-border framing",
        "evo.goal.merge_localize": "Merge Best & Localize",
        "evo.goal.merge_localize.desc": "Combine strongest phrasing from both versions in target language",

        "evo.lang.label": "Target Language",
        "evo.instruction.label": "Extra Guidance (Optional)",
        "evo.instruction.placeholder": "e.g., Keep the Q4 launch date bolded and soften the escalation closing…",
        "evo.synthesis.pinned_facts_fmt": "%lld pinned fact(s) guarded",
        "evo.synthesis.glossary_fmt": "%lld glossary rule(s) active",
        "evo.synthesis.generate": "Synthesize & Verify",
        "evo.synthesis.generating": "Synthesizing & Back-Translating…",
        "evo.synthesis.regenerate": "Regenerate",

        "evo.preview.subject_label": "Synthesized Subject",
        "evo.preview.body_label": "Synthesized Body (Editable)",
        "evo.preview.rationale_title": "Synthesis Rationale",
        "evo.preview.back_translation_title": "Back-Translation Verification",
        "evo.preview.back_translation_refresh": "Re-verify",
        "evo.preview.fact_guard_pass_fmt": "Fact Guard: %lld/%lld preserved",
        "evo.preview.fact_guard_warn_fmt": "Fact Guard: missing %@",
        "evo.preview.fact_guard_none": "Fact Guard: no pinned facts",
        "evo.preview.placeholder_empty": "Choose a goal and target language above, then click Synthesize & Verify to generate an editable draft with back-translation.",

        "evo.footer.safe_apply_note": "Auto-saves a Pre-restore backup checkpoint before updating your compose draft.",

        "evo.disabled.title": "Cloud AI is disabled — Local Fact Guard active",
        "evo.disabled.subtitle": "Enable AI in Settings to unlock live semantic evolution coaching and multilingual synthesis.",
        "evo.disabled.open_settings": "AI Settings",
        "evo.error.prefix": "AI Advisor error: %@",
        "evo.error.empty_draft": "Both the snapshot and current draft are empty.",
    ]

    public static let zhHansTable: [String: String] = [
        "evo.trigger.button": "AI 演进",
        "evo.trigger.help": "草稿语义演进审计、语气偏移分析与双语定稿合成",

        "evo.sheet.title": "草稿演进 AI 工作室",
        "evo.sheet.subtitle": "洞察语义与语气偏移、守卫遗漏事实，并合成带回译校验的多语种定稿",

        "evo.tab.audit": "语义审计与事实守卫",
        "evo.tab.synthesis": "双语合成与回译校验",

        "evo.badge.live": "实时 AI",
        "evo.badge.demo": "演示模式",
        "evo.badge.heuristic": "本地守卫",
        "evo.badge.cached": "缓存命中 (24h)",

        "evo.action.done": "完成",
        "evo.action.refresh": "重新分析",
        "evo.action.copy": "复制定稿",
        "evo.action.copied": "已复制",
        "evo.action.apply": "应用到草稿",
        "evo.action.applied_toast": "已应用（已自动备份）",

        "evo.compare.snapshot": "历史快照",
        "evo.compare.current": "当前草稿",
        "evo.compare.untitled": "（无主题）",
        "evo.compare.identical_note": "所选快照与当前草稿内容一致——仍可前往「双语合成」进行本地化或语气微调。",

        "evo.audit.summary_title": "语义演进总结",
        "evo.audit.improvements_title": "核心优化点",
        "evo.audit.risks_title": "潜在风险与微妙偏移",
        "evo.audit.coaching_title": "跨文化商务礼仪建议",
        "evo.audit.running": "正在分析语义演进与语气偏移…",
        "evo.audit.empty_items": "暂未发现显著问题。",

        "evo.tone.title": "语气与外交维度雷达",
        "evo.tone.axis.directness": "直接度",
        "evo.tone.axis.warmth": "亲和度",
        "evo.tone.axis.formality": "正式度",
        "evo.tone.axis.clarity": "清晰度",
        "evo.tone.dir.higher": "增强",
        "evo.tone.dir.steady": "持平",
        "evo.tone.dir.lower": "减弱",

        "evo.facts.title": "遗漏事实与承诺守卫",
        "evo.facts.subtitle": "点击历史快照中的关键事实标签，即可固定并在双语合成中恢复",
        "evo.facts.preserved_fmt": "%lld 项已保留",
        "evo.facts.none_dropped": "快照中的金额、日期、数字、链接与承诺条款均在当前草稿中完整保留。",
        "evo.facts.kind.amount": "金额/比例",
        "evo.facts.kind.date": "日期/时间",
        "evo.facts.kind.url": "链接",
        "evo.facts.kind.email": "邮箱",
        "evo.facts.kind.number": "数值",
        "evo.facts.kind.commitment": "承诺条款",
        "evo.facts.status.dropped": "已遗漏",
        "evo.facts.status.altered": "已变更",
        "evo.facts.selected_count_fmt": "已固定 %lld 项待恢复",
        "evo.facts.select_all": "全选",
        "evo.facts.clear_selection": "清空",
        "evo.facts.send_to_synthesis": "前往合成恢复",

        "evo.goal.label": "合成目标",
        "evo.goal.restore_facts": "恢复遗漏事实",
        "evo.goal.restore_facts.desc": "将已固定的关键事实与承诺自然融入当前草稿",
        "evo.goal.executive_concise": "高管精炼版",
        "evo.goal.executive_concise.desc": "保留全部事实的前提下提炼成条理清晰的高管简报语气",
        "evo.goal.diplomatic_soften": "外交润色降噪",
        "evo.goal.diplomatic_soften.desc": "柔化生硬措辞，增加跨文化协作与缓冲表达",
        "evo.goal.merge_localize": "融合最优并本地化",
        "evo.goal.merge_localize.desc": "融合两版精华并输出自然地道的指定目标语言",

        "evo.lang.label": "目标语言",
        "evo.instruction.label": "补充指令（可选）",
        "evo.instruction.placeholder": "例如：保留周二上午 10:00 时间点，结尾语气更委婉一些…",
        "evo.synthesis.pinned_facts_fmt": "已锁定 %lld 项待守卫事实",
        "evo.synthesis.glossary_fmt": "%lld 条术语表生效中",
        "evo.synthesis.generate": "合成并回译校验",
        "evo.synthesis.generating": "正在合成与回译校验…",
        "evo.synthesis.regenerate": "重新生成",

        "evo.preview.subject_label": "合成主题",
        "evo.preview.body_label": "合成正文（可直接编辑）",
        "evo.preview.rationale_title": "合成说明",
        "evo.preview.back_translation_title": "回译对照校验",
        "evo.preview.back_translation_refresh": "重新回译",
        "evo.preview.fact_guard_pass_fmt": "事实守卫：%lld/%lld 全部保留",
        "evo.preview.fact_guard_warn_fmt": "事实守卫：缺失 %@",
        "evo.preview.fact_guard_none": "事实守卫：未锁定特定条款",
        "evo.preview.placeholder_empty": "在上方选择合成目标与目标语言后，点击「合成并回译校验」生成可编辑的双语定稿。",

        "evo.footer.safe_apply_note": "应用前将自动向版本历史写入一条「恢复前备份」快照，随时可一键撤销。",

        "evo.disabled.title": "云端 AI 未开启 — 本地事实守卫已就绪",
        "evo.disabled.subtitle": "在设置中启用 AI 后，即可解锁实时语义演进教练与多语种融合定稿。",
        "evo.disabled.open_settings": "打开 AI 设置",
        "evo.error.prefix": "AI 演进助手错误：%@",
        "evo.error.empty_draft": "所选快照与当前草稿均为空。",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        format(key, localeCode: localeCode, arguments: args)
    }

    public static func format(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let pattern = string(key, localeCode: localeCode)
        let locale = Locale(identifier: resolvedLocaleCode(from: localeCode))
        return String(format: pattern, locale: locale, arguments: arguments)
    }
}
