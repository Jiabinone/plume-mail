import Foundation

/// 100%-symmetric EN / zh-Hans localization strings for the Reader Paragraph-Level
/// Bilingual Segment Refiner, Selective Re-Translate & Cache Override Studio.
public enum TranslationSegmentRefinerL10n: Sendable {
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
        // Capsule Trigger
        "refiner.trigger.help": "Paragraph Segment Refiner & Cache Override Studio",

        // Header & KPIs
        "refiner.title": "Bilingual Segment Refiner Studio",
        "refiner.subtitle": "Audit numbers, selectively re-translate stubborn paragraphs, lock terms & save directly to cache",
        "refiner.close": "Close Segment Refiner Studio",
        "refiner.target_lang": "Target",
        "refiner.demo_badge": "Demo Mode",
        "refiner.kpi.total": "%lld segments",
        "refiner.kpi.drift": "%lld drift",
        "refiner.kpi.edited": "%lld edited",
        "refiner.kpi.glossary": "%lld terms",

        // Subject Editor
        "refiner.subject.toggle_edit": "Edit Subject",
        "refiner.subject.label": "Translated Subject",
        "refiner.subject.original_label": "Original",
        "refiner.subject.placeholder": "Enter refined translated subject…",
        "refiner.subject.revert": "Revert",

        // Filter Bar
        "refiner.filter.all": "All",
        "refiner.filter.drift_warnings": "Needs Attention",
        "refiner.filter.edited": "Edited",

        // Presets
        "refiner.preset.more_literal": "More Literal",
        "refiner.preset.more_literal.desc": "Preserve exact clauses, modals & numbers verbatim",
        "refiner.preset.executive_polish": "Executive Polish",
        "refiner.preset.executive_polish.desc": "Crisp, diplomatic senior-level business phrasing",
        "refiner.preset.plain_language": "Plain Language",
        "refiner.preset.plain_language.desc": "Clear, concise wording without jargon bloat",
        "refiner.preset.cultural_note": "Explain Nuance",
        "refiner.preset.cultural_note.desc": "Refine phrasing and decode pragmatic subtext",

        // Segment List Cards
        "refiner.segment.badge": "#%lld",
        "refiner.segment.edited_badge": "Edited",
        "refiner.segment.drift_badge": "Fact Drift",
        "refiner.segment.original_label": "Original",
        "refiner.segment.translated_label": "Refined Translation",
        "refiner.segment.translated_placeholder": "Click Re-Translate Segment on the right or type your own translation…",
        "refiner.segment.before_label": "Before",
        "refiner.segment.after_label": "Current",
        "refiner.segment.show_diff": "Diff",
        "refiner.segment.hide_diff": "Hide Diff",
        "refiner.segment.revert": "Revert",
        "refiner.segment.empty_filter": "No segments match this filter.",
        "refiner.segment.empty_email": "This email has no paragraph segments available to refine.",
        "refiner.segment.show_all": "Show All Segments",

        // Fact Drift
        "refiner.drift.missing": "Missing in translation: %@",
        "refiner.drift.extra": "Extra in translation: %@",
        "refiner.drift.clean_hint": "All numbers, dates, percentages & IDs match original.",

        // Right Inspector
        "refiner.inspector.title": "Segment AI Inspector",
        "refiner.inspector.segment_heading": "Segment #%lld",
        "refiner.inspector.select_prompt": "Select any paragraph card on the left to inspect or selectively re-translate it.",
        "refiner.inspector.presets_label": "Refinement Mode",
        "refiner.inspector.instruction_label": "Micro-Instruction (Optional)",
        "refiner.inspector.instruction_placeholder": "e.g. Keep SLA in English and soften deadline wording…",
        "refiner.inspector.retranslate_btn": "Re-Translate Segment",
        "refiner.inspector.retranslating": "Refining…",
        "refiner.inspector.nuance_title": "Cultural Nuance & Rationale",
        "refiner.inspector.nuance_empty": "Run a segment refinement or select \"Explain Nuance\" to inspect subtext and word-choice rationale.",
        "refiner.inspector.suggested_terms_title": "Suggested Terms from Segment",

        // Quick Glossary Lock
        "refiner.glossary.title": "Quick Lock Term to Glossary",
        "refiner.glossary.subtitle": "Save directly into your persistent Glossary for this and future emails",
        "refiner.glossary.source_placeholder": "Source term (e.g. SLA, QBR)",
        "refiner.glossary.target_placeholder": "Fixed translation (leave blank if preserving)",
        "refiner.glossary.preserve_toggle": "Keep Original",
        "refiner.glossary.lock_btn": "Lock Term",
        "refiner.glossary.lock_and_retranslate": "Lock & Re-Translate",
        "refiner.glossary.locked_toast": "Locked \"%@\" into Glossary",
        "refiner.glossary.invalid_source": "Enter a source phrase to lock into the Glossary.",
        "refiner.glossary.active_hits": "Matched Glossary Rules",
        "refiner.glossary.locked_badge": "Locked",

        // Banners, CTA & Toasts
        "refiner.ai_disabled.banner": "AI is off — selective re-translation uses local demo/baseline mode. Enable AI in Settings for live segment refinement.",
        "refiner.ai_disabled.open_settings": "Open AI Settings",
        "refiner.apply_save_btn": "Apply & Save to Cache",
        "refiner.saving_btn": "Saving…",
        "refiner.discard_btn": "Close",
        "refiner.toast.saved_cache": "Applied refined translation & saved to local cache",
        "refiner.toast.segment_refined": "Refined segment #%lld",
        "refiner.toast.segment_reverted": "Reverted segment #%lld to initial translation",
        "refiner.error.refine_failed": "Segment refinement failed (%@).",
        "refiner.error.empty_segment": "Selected segment has no source text to refine.",
    ]

    private static let zhHans: [String: String] = [
        // Capsule Trigger
        "refiner.trigger.help": "段落级双语精修、定向重译与缓存覆盖工作室",

        // Header & KPIs
        "refiner.title": "段落级双语精修工作室",
        "refiner.subtitle": "核对数字与条款一致性，单独重译顽固段落，一键锁定术语并写回本地缓存",
        "refiner.close": "关闭精修工作室",
        "refiner.target_lang": "目标语种",
        "refiner.demo_badge": "演示模式",
        "refiner.kpi.total": "共 %lld 段",
        "refiner.kpi.drift": "%lld 处偏差",
        "refiner.kpi.edited": "%lld 段已改",
        "refiner.kpi.glossary": "%lld 条术语",

        // Subject Editor
        "refiner.subject.toggle_edit": "修改标题译文",
        "refiner.subject.label": "译文标题",
        "refiner.subject.original_label": "原标题",
        "refiner.subject.placeholder": "输入精修后的邮件标题译文…",
        "refiner.subject.revert": "还原",

        // Filter Bar
        "refiner.filter.all": "全部段落",
        "refiner.filter.drift_warnings": "需重点核对",
        "refiner.filter.edited": "已精修",

        // Presets
        "refiner.preset.more_literal": "更忠实直译",
        "refiner.preset.more_literal.desc": "严格保留条款、情态动词与关键数字",
        "refiner.preset.executive_polish": "高管商务润色",
        "refiner.preset.executive_polish.desc": "得体、简洁且有分寸的商务高管措辞",
        "refiner.preset.plain_language": "平实通俗",
        "refiner.preset.plain_language.desc": "去掉冗长黑话，表达清晰直白",
        "refiner.preset.cultural_note": "解析隐含语境",
        "refiner.preset.cultural_note.desc": "优化译法并解释文化潜台词与分寸",

        // Segment List Cards
        "refiner.segment.badge": "#%lld",
        "refiner.segment.edited_badge": "已精修",
        "refiner.segment.drift_badge": "事实偏差",
        "refiner.segment.original_label": "原文",
        "refiner.segment.translated_label": "精修译文",
        "refiner.segment.translated_placeholder": "点击右侧「定向重译该段」或直接在此编辑译文…",
        "refiner.segment.before_label": "改前",
        "refiner.segment.after_label": "当前",
        "refiner.segment.show_diff": "对比",
        "refiner.segment.hide_diff": "收起对比",
        "refiner.segment.revert": "还原",
        "refiner.segment.empty_filter": "当前筛选条件下没有匹配段落。",
        "refiner.segment.empty_email": "该邮件暂无可精修的正文段落。",
        "refiner.segment.show_all": "显示全部段落",

        // Fact Drift
        "refiner.drift.missing": "译文疑似遗漏：%@",
        "refiner.drift.extra": "译文疑似多出：%@",
        "refiner.drift.clean_hint": "数字、日期、百分比与编号均与原文一致。",

        // Right Inspector
        "refiner.inspector.title": "单段 AI 精修台",
        "refiner.inspector.segment_heading": "第 %lld 段",
        "refiner.inspector.select_prompt": "在左侧任意段落卡片上点击，即可进行单段精修或定向重译。",
        "refiner.inspector.presets_label": "精修模式",
        "refiner.inspector.instruction_label": "微调指令（可选）",
        "refiner.inspector.instruction_placeholder": "例：保留 SLA 英文缩写，把截止期限语气放缓一些…",
        "refiner.inspector.retranslate_btn": "定向重译该段",
        "refiner.inspector.retranslating": "精修重译中…",
        "refiner.inspector.nuance_title": "文化语境与措辞解析",
        "refiner.inspector.nuance_empty": "运行单段精修或选择「解析隐含语境」，即可查看潜台词与选词依据。",
        "refiner.inspector.suggested_terms_title": "本段识别到的可锁定术语",

        // Quick Glossary Lock
        "refiner.glossary.title": "术语快锁写入词库",
        "refiner.glossary.subtitle": "立即持久化到本地术语表，自动作用于本段及后续邮件",
        "refiner.glossary.source_placeholder": "原文术语（如 SLA、QBR）",
        "refiner.glossary.target_placeholder": "固定译法（勾选保留原文可留空）",
        "refiner.glossary.preserve_toggle": "保留原文",
        "refiner.glossary.lock_btn": "锁定术语",
        "refiner.glossary.lock_and_retranslate": "锁定并重译该段",
        "refiner.glossary.locked_toast": "已将「%@」锁定写入术语表",
        "refiner.glossary.invalid_source": "请先输入需要锁定的原文术语。",
        "refiner.glossary.active_hits": "本段命中的术语规则",
        "refiner.glossary.locked_badge": "已锁定",

        // Banners, CTA & Toasts
        "refiner.ai_disabled.banner": "AI 功能尚未开启 — 单段重译当前运行在本地演示/基线模式。前往设置开启 AI 即可实时精修。",
        "refiner.ai_disabled.open_settings": "打开 AI 设置",
        "refiner.apply_save_btn": "应用并写入缓存",
        "refiner.saving_btn": "保存中…",
        "refiner.discard_btn": "关闭",
        "refiner.toast.saved_cache": "已应用精修译文并写回本地缓存",
        "refiner.toast.segment_refined": "已完成第 %lld 段的定向精修",
        "refiner.toast.segment_reverted": "已将第 %lld 段还原为初始译文",
        "refiner.error.refine_failed": "单段精修失败（%@）。",
        "refiner.error.empty_segment": "当前选中段落没有可重译的原文内容。",
    ]
}
