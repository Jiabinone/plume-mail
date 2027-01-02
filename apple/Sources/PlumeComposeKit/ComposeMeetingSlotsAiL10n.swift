import Foundation
import PlumeModels

/// Symmetric EN + ZH-Hans localization tables for the AI Cross-Timezone Meeting Slot Strategist
/// & Bilingual Proposal Studio (`meeting_slots_ai.*` keys).
public enum ComposeMeetingSlotsAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Fairness grades
        "meeting_slots_ai.grade.golden_overlap": "Golden Overlap",
        "meeting_slots_ai.grade.balanced": "Balanced",
        "meeting_slots_ai.grade.stretch_for_remote": "Stretch Hour",
        "meeting_slots_ai.grade.off_hours": "Off-Hours",

        // Registers
        "meeting_slots_ai.register.executive_concise": "Executive",
        "meeting_slots_ai.register.warm_collaborative": "Warm",
        "meeting_slots_ai.register.formal_diplomatic": "Formal",

        // Layouts
        "meeting_slots_ai.layout.target_language_only": "Target Only",
        "meeting_slots_ai.layout.bilingual_parallel": "Bilingual",
        "meeting_slots_ai.layout.markdown_table": "Table",

        // Popover Drawer Strip
        "meeting_slots_ai.drawer.title": "AI Cross-Timezone Strategist",
        "meeting_slots_ai.drawer.golden_count_fmt": "%lld golden overlap",
        "meeting_slots_ai.drawer.top_score_fmt": "Best %lld",
        "meeting_slots_ai.drawer.no_slots": "Pick a secondary timezone or load slots to score cross-timezone overlap.",
        "meeting_slots_ai.drawer.pick_golden": "Pick Golden",
        "meeting_slots_ai.drawer.pick_golden_help": "Select the highest-scoring cross-timezone overlap slots",
        "meeting_slots_ai.drawer.open_studio": "AI Bilingual Proposal",
        "meeting_slots_ai.drawer.open_studio_help": "Open the AI Cross-Timezone Meeting Slot Strategist & Bilingual Proposal Studio",
        "meeting_slots_ai.drawer.remote_tz_fmt": "vs %@",

        // Footer trigger
        "meeting_slots_ai.action.open_studio": "AI Bilingual Proposal",

        // Studio Sheet Header & Badges
        "meeting_slots_ai.sheet.title": "AI Meeting Slot Strategist & Bilingual Studio",
        "meeting_slots_ai.sheet.subtitle": "Score cross-timezone overlap, craft culturally calibrated proposals, and verify every timestamp.",
        "meeting_slots_ai.badge.live": "Live AI",
        "meeting_slots_ai.badge.demo": "Demo",
        "meeting_slots_ai.badge.local": "Local Engine",
        "meeting_slots_ai.badge.cached": "Cached",
        "meeting_slots_ai.badge.glossary_fmt": "Glossary · %lld",

        // Left Pane: Fairness & Controls
        "meeting_slots_ai.left.slots_title": "Cross-Timezone Fairness Ranking",
        "meeting_slots_ai.left.slots_selected_fmt": "%lld / %lld selected",
        "meeting_slots_ai.left.empty_slots": "No candidate slots available. Adjust duration or days in the popover.",
        "meeting_slots_ai.left.settings_title": "Proposal Language & Etiquette",
        "meeting_slots_ai.left.target_lang": "Target Language",
        "meeting_slots_ai.left.register": "Register",
        "meeting_slots_ai.left.layout": "Format",
        "meeting_slots_ai.left.auto_lang_hint": "Auto-detected from draft & recipients",
        "meeting_slots_ai.left.generate": "Generate Proposal",
        "meeting_slots_ai.left.generating": "Generating…",
        "meeting_slots_ai.left.cancel": "Cancel",
        "meeting_slots_ai.left.regenerate": "Regenerate",

        // AI Disabled Banner
        "meeting_slots_ai.disabled.title": "Live AI is not enabled",
        "meeting_slots_ai.disabled.subtitle": "Showing deterministic multilingual templates. Enable AI in Settings to unlock full contextual phrasing.",
        "meeting_slots_ai.disabled.open_settings": "AI Settings",

        // Right Pane: Proposal Editor, Fact Guard, Back-Translation & Etiquette
        "meeting_slots_ai.right.fact_guard_title": "Time/Date/Timezone Fact Guard",
        "meeting_slots_ai.right.fact_guard_clean_fmt": "Verified · %lld / %lld timestamp tokens intact",
        "meeting_slots_ai.right.fact_guard_drift_fmt": "Drift check · missing: %@",
        "meeting_slots_ai.right.fact_guard_empty": "Select at least one time slot to verify timestamps.",
        "meeting_slots_ai.right.proposal_label": "Editable Proposal Draft",
        "meeting_slots_ai.right.proposal_empty": "Select one or more slots on the left to generate a bilingual proposal.",
        "meeting_slots_ai.right.back_translation_title": "Native Back-Translation Verifier",
        "meeting_slots_ai.right.back_translation_subtitle": "Verify exact meaning, dates, and politeness nuance before sending.",
        "meeting_slots_ai.right.etiquette_title": "Cultural Etiquette Tip",

        // Footer Actions
        "meeting_slots_ai.footer.copy": "Copy Proposal",
        "meeting_slots_ai.footer.copied": "Copied",
        "meeting_slots_ai.footer.close": "Close",
        "meeting_slots_ai.footer.insert": "Insert into Draft",

        // Trade-off notes
        "meeting_slots_ai.tradeoff.golden_dual": "Core work hours in both timezones (%@ / %@).",
        "meeting_slots_ai.tradeoff.golden_single": "Ideal mid-morning/afternoon local window (%@).",
        "meeting_slots_ai.tradeoff.balanced_lunch": "Work hours for both sides; touches midday lunch (%@).",
        "meeting_slots_ai.tradeoff.balanced_dual": "Comfortable workday overlap (%@ / %@).",
        "meeting_slots_ai.tradeoff.stretch_remote": "Stretch early/late hour for remote (%@).",
        "meeting_slots_ai.tradeoff.stretch_local": "Edge of local workday (%@).",
        "meeting_slots_ai.tradeoff.off_hours_remote": "Off-hours for remote participants (%@) — consider another slot.",
        "meeting_slots_ai.tradeoff.weekend": "Falls on weekend in at least one timezone.",

        // Errors
        "meeting_slots_ai.error.no_slots": "Please select at least one time slot before generating.",
        "meeting_slots_ai.error.request_fmt": "AI proposal failed: %@",
    ]

    public static let zhHansTable: [String: String] = [
        // Fairness grades
        "meeting_slots_ai.grade.golden_overlap": "黄金重叠",
        "meeting_slots_ai.grade.balanced": "均衡可行",
        "meeting_slots_ai.grade.stretch_for_remote": "边缘时段",
        "meeting_slots_ai.grade.off_hours": "非工作时段",

        // Registers
        "meeting_slots_ai.register.executive_concise": "高管精炼",
        "meeting_slots_ai.register.warm_collaborative": "温和协作",
        "meeting_slots_ai.register.formal_diplomatic": "正式敬语",

        // Layouts
        "meeting_slots_ai.layout.target_language_only": "仅目标语",
        "meeting_slots_ai.layout.bilingual_parallel": "双语对照",
        "meeting_slots_ai.layout.markdown_table": "表格排版",

        // Popover Drawer Strip
        "meeting_slots_ai.drawer.title": "AI 跨时区策略官",
        "meeting_slots_ai.drawer.golden_count_fmt": "%lld 个黄金重叠",
        "meeting_slots_ai.drawer.top_score_fmt": "最高 %lld 分",
        "meeting_slots_ai.drawer.no_slots": "选择对方时区或加载空闲时段，即可自动评估跨时区舒适度。",
        "meeting_slots_ai.drawer.pick_golden": "优选黄金时段",
        "meeting_slots_ai.drawer.pick_golden_help": "自动勾选跨时区公平度最高的黄金重叠时段",
        "meeting_slots_ai.drawer.open_studio": "AI 多语种邀约",
        "meeting_slots_ai.drawer.open_studio_help": "打开 AI 跨时区策略官与多语种邀约工作室",
        "meeting_slots_ai.drawer.remote_tz_fmt": "对比 %@",

        // Footer trigger
        "meeting_slots_ai.action.open_studio": "AI 多语种邀约",

        // Studio Sheet Header & Badges
        "meeting_slots_ai.sheet.title": "AI 跨时区约会策略官与多语种邀约工作室",
        "meeting_slots_ai.sheet.subtitle": "评估跨时区公平度、生成地道多语种商务邀约，并严格核验每个时间与时区。",
        "meeting_slots_ai.badge.live": "实时 AI",
        "meeting_slots_ai.badge.demo": "演示模式",
        "meeting_slots_ai.badge.local": "本地引擎",
        "meeting_slots_ai.badge.cached": "已缓存",
        "meeting_slots_ai.badge.glossary_fmt": "术语库 · %lld",

        // Left Pane: Fairness & Controls
        "meeting_slots_ai.left.slots_title": "跨时区公平度排序",
        "meeting_slots_ai.left.slots_selected_fmt": "已选 %lld / %lld",
        "meeting_slots_ai.left.empty_slots": "暂无候选时段，请在弹窗中调整时长或天数。",
        "meeting_slots_ai.left.settings_title": "语言与商务礼仪设置",
        "meeting_slots_ai.left.target_lang": "目标语言",
        "meeting_slots_ai.left.register": "商务语域",
        "meeting_slots_ai.left.layout": "排版模式",
        "meeting_slots_ai.left.auto_lang_hint": "已根据正文与收件人自动推断",
        "meeting_slots_ai.left.generate": "生成邀约文案",
        "meeting_slots_ai.left.generating": "生成中…",
        "meeting_slots_ai.left.cancel": "取消",
        "meeting_slots_ai.left.regenerate": "重新生成",

        // AI Disabled Banner
        "meeting_slots_ai.disabled.title": "尚未启用实时 AI",
        "meeting_slots_ai.disabled.subtitle": "当前使用确定性多语种模板。前往设置开启 AI 可获得更贴合语境的表达。",
        "meeting_slots_ai.disabled.open_settings": "AI 设置",

        // Right Pane: Proposal Editor, Fact Guard, Back-Translation & Etiquette
        "meeting_slots_ai.right.fact_guard_title": "时间/日期/时区事实守卫",
        "meeting_slots_ai.right.fact_guard_clean_fmt": "核验通过 · %lld / %lld 项时间与时区标记完整",
        "meeting_slots_ai.right.fact_guard_drift_fmt": "疑似漂移 · 缺失：%@",
        "meeting_slots_ai.right.fact_guard_empty": "请至少选择一个时段以进行时间核验。",
        "meeting_slots_ai.right.proposal_label": "可编辑邀约正文",
        "meeting_slots_ai.right.proposal_empty": "请在左侧选择一个或多个时段以生成多语种邀约。",
        "meeting_slots_ai.right.back_translation_title": "母语回译核验卡",
        "meeting_slots_ai.right.back_translation_subtitle": "发送前确认语气礼貌度、日期及时间表达准确无误。",
        "meeting_slots_ai.right.etiquette_title": "跨文化沟通提示",

        // Footer Actions
        "meeting_slots_ai.footer.copy": "复制邀约",
        "meeting_slots_ai.footer.copied": "已复制",
        "meeting_slots_ai.footer.close": "关闭",
        "meeting_slots_ai.footer.insert": "插入邮件正文",

        // Trade-off notes
        "meeting_slots_ai.tradeoff.golden_dual": "双方均处于核心工作时段（%@ / %@）。",
        "meeting_slots_ai.tradeoff.golden_single": "本地黄金工作时段（%@）。",
        "meeting_slots_ai.tradeoff.balanced_lunch": "双方均为工作时间，接近午休时段（%@）。",
        "meeting_slots_ai.tradeoff.balanced_dual": "双方工作时间友好重叠（%@ / %@）。",
        "meeting_slots_ai.tradeoff.stretch_remote": "对方处于偏早或偏晚边缘时段（%@）。",
        "meeting_slots_ai.tradeoff.stretch_local": "接近本地工作时间边缘（%@）。",
        "meeting_slots_ai.tradeoff.off_hours_remote": "对方处于非工作休息时段（%@）— 建议另选时段。",
        "meeting_slots_ai.tradeoff.weekend": "至少一方处于周末时段。",

        // Errors
        "meeting_slots_ai.error.no_slots": "请至少选择一个会议时段后再生成。",
        "meeting_slots_ai.error.request_fmt": "AI 邀约生成失败：%@",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }
}
