import Foundation

/// Complete English and Simplified Chinese localization table for
/// Related Threads AI Bilingual Context Synthesizer & Delta Radar Studio.
/// Every key in `enTable` has an exact 1:1 counterpart in `zhHansTable`.
public enum RelatedThreadsAiL10n: Sendable {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        format(key, localeCode: localeCode, arguments: args)
    }

    public static func format(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: arguments)
    }

    public static let enTable: [String: String] = [
        "rt_ai.trigger.title": "AI Context Brief",
        "rt_ai.trigger.help": "Synthesize cross-thread bilingual context, detect deltas, and draft a verified reply",

        "rt_ai.severity.high": "Critical Shift",
        "rt_ai.severity.medium": "Changed",
        "rt_ai.severity.info": "Context",

        "rt_ai.tone.executive": "Executive",
        "rt_ai.tone.diplomatic": "Diplomatic",
        "rt_ai.tone.direct": "Direct",
        "rt_ai.tone.warm": "Warm",

        "rt_ai.drawer.title": "Cross-Thread Bilingual Brief",
        "rt_ai.drawer.bilingual": "Bilingual",
        "rt_ai.drawer.badge_demo": "Demo",
        "rt_ai.drawer.badge_cached": "Cached",
        "rt_ai.drawer.badge_heuristic": "Local Radar",
        "rt_ai.drawer.fact_ok": "Facts Verified (%lld)",
        "rt_ai.drawer.fact_warn": "Review Facts (%lld)",
        "rt_ai.drawer.fx_warn": "FX Review (%lld)",
        "rt_ai.drawer.fx_warn_help": "Currency unit differs from source threads — verify FX conversion: %@",
        "rt_ai.drawer.refresh": "Refresh brief",
        "rt_ai.drawer.close": "Hide brief",
        "rt_ai.drawer.loading": "Hydrating related threads & synthesizing cross-language brief…",
        "rt_ai.drawer.retry": "Retry",
        "rt_ai.drawer.ai_disabled": "AI is disabled; showing local cross-thread comparison. Enable AI in Settings for bilingual synthesis.",
        "rt_ai.drawer.open_settings": "AI Settings…",
        "rt_ai.drawer.deltas_label": "Detected Deltas",
        "rt_ai.drawer.citations_label": "Referenced Threads",
        "rt_ai.drawer.carryover_count": "%lld unresolved carry-over item(s)",
        "rt_ai.drawer.open_studio": "Open Full Synthesizer Studio",
        "rt_ai.drawer.jump_thread": "Open thread [#%lld]",
        "rt_ai.drawer.empty": "Click refresh to synthesize context across these related conversations.",

        "rt_ai.studio.title": "Related Threads Bilingual Synthesizer & Delta Radar",
        "rt_ai.studio.subtitle": "Cross-language timeline compilation, term/figure delta detection, and verified reply composer",
        "rt_ai.studio.close": "Close",
        "rt_ai.studio.target_lang": "Brief Language",
        "rt_ai.studio.bilingual_toggle": "Bilingual View",
        "rt_ai.studio.refresh": "Regenerate",
        "rt_ai.studio.copy_markdown": "Copy Bilingual Brief",
        "rt_ai.studio.copied": "Copied",
        "rt_ai.studio.open_compose": "Open in Compose",

        "rt_ai.tab.overview": "Overview & Deltas (%lld)",
        "rt_ai.tab.timeline": "Bilingual Timeline (%lld)",
        "rt_ai.tab.reply": "Context Reply",

        "rt_ai.overview.narrative_title": "Cross-Thread Executive Narrative",
        "rt_ai.overview.bilingual_ref": "Parallel Reference (%@)",
        "rt_ai.overview.fact_banner_ok": "Fact & Number Guard: %lld verified figure(s)/ID(s), %lld valid [#N] citation(s).",
        "rt_ai.overview.fact_banner_warn": "Fact & Number Guard flagged items to verify before acting: %@",
        "rt_ai.overview.deltas_title": "Delta & Contradiction Radar",
        "rt_ai.overview.deltas_empty": "No conflicting amounts, deadlines, or scope shifts detected across related threads.",
        "rt_ai.overview.earlier_label": "Earlier [#%lld]",
        "rt_ai.overview.current_label": "Current Email",
        "rt_ai.overview.carryover_preview_title": "Unresolved Carry-Over Items (%lld)",
        "rt_ai.overview.carryover_empty": "All questions and commitments from earlier related threads appear addressed.",

        "rt_ai.timeline.current_badge": "Current Email",
        "rt_ai.timeline.snippet_fallback": "Snippet only",
        "rt_ai.timeline.translate_all": "Translate Timeline Segments",
        "rt_ai.timeline.translating": "Translating…",
        "rt_ai.timeline.jump": "Jump to Thread",
        "rt_ai.timeline.bilingual_summary": "Parallel Summary (%@)",

        "rt_ai.reply.carryover_title": "Carry-Over Items to Resolve",
        "rt_ai.reply.carryover_hint": "Check items from earlier threads to explicitly address in your reply",
        "rt_ai.reply.select_all": "Select All",
        "rt_ai.reply.clear_all": "Clear",
        "rt_ai.reply.lang_label": "Recipient Reply Language",
        "rt_ai.reply.tone_label": "Tone & Register",
        "rt_ai.reply.instruction_label": "Additional Guidance",
        "rt_ai.reply.instruction_placeholder": "Optional constraint, approval stance, or counter-proposal…",
        "rt_ai.reply.generate": "Draft Context Reply",
        "rt_ai.reply.regenerate": "Regenerate Draft",
        "rt_ai.reply.generating": "Drafting bilingual reply & back-translation verification…",
        "rt_ai.reply.subject_label": "Subject",
        "rt_ai.reply.body_label": "Reply Body (%@)",
        "rt_ai.reply.back_translation_title": "Back-Translation Verification (%@)",
        "rt_ai.reply.fact_ok": "All cited figures, dates, and reference IDs verified against source threads.",
        "rt_ai.reply.fact_warn": "Review unverified or modified tokens: %@",
        "rt_ai.reply.ai_disabled_notice": "Enable AI in Settings to draft live cross-language replies outside Demo mode.",
        "rt_ai.reply.empty_cta": "Select carry-over items on the left and draft a verified reply.",

        "rt_ai.md.title": "Cross-Thread Bilingual Context Brief",
        "rt_ai.md.anchor": "Current Email",
        "rt_ai.md.deltas": "Detected Deltas & Shifts",
        "rt_ai.md.carryover": "Carry-Over Unresolved Items",
        "rt_ai.md.timeline": "Chronological Bilingual Timeline",
    ]

    public static let zhHansTable: [String: String] = [
        "rt_ai.trigger.title": "AI 脉络简报",
        "rt_ai.trigger.help": "跨会话编译双语背景脉络、识别金额/交期变更并起草核验回复",

        "rt_ai.severity.high": "关键变更",
        "rt_ai.severity.medium": "条款变化",
        "rt_ai.severity.info": "背景参考",

        "rt_ai.tone.executive": "高管精炼",
        "rt_ai.tone.diplomatic": "委婉外交",
        "rt_ai.tone.direct": "直接明确",
        "rt_ai.tone.warm": "友善协作",

        "rt_ai.drawer.title": "跨会话双语脉络简报",
        "rt_ai.drawer.bilingual": "双语对照",
        "rt_ai.drawer.badge_demo": "演示样本",
        "rt_ai.drawer.badge_cached": "已缓存",
        "rt_ai.drawer.badge_heuristic": "本地雷达",
        "rt_ai.drawer.fact_ok": "事实核验通过 (%lld)",
        "rt_ai.drawer.fact_warn": "需复核 (%lld)",
        "rt_ai.drawer.fx_warn": "币种复核 (%lld)",
        "rt_ai.drawer.fx_warn_help": "输出币种与源会话金额不一致，请复核汇率换算：%@",
        "rt_ai.drawer.refresh": "重新编译简报",
        "rt_ai.drawer.close": "收起简报",
        "rt_ai.drawer.loading": "正在并行读取关联会话并编译双语脉络…",
        "rt_ai.drawer.retry": "重试",
        "rt_ai.drawer.ai_disabled": "AI 未启用，当前展示本地跨会话数值与单号比对；可在设置中开启 AI 获取双语脉络编译。",
        "rt_ai.drawer.open_settings": "AI 设置…",
        "rt_ai.drawer.deltas_label": "变更雷达",
        "rt_ai.drawer.citations_label": "引用关联会话",
        "rt_ai.drawer.carryover_count": "%lld 项历史遗留问题待回复",
        "rt_ai.drawer.open_studio": "打开双语编译工作室",
        "rt_ai.drawer.jump_thread": "跳转关联会话 [#%lld]",
        "rt_ai.drawer.empty": "点击刷新即可跨关联会话编译双语背景脉络。",

        "rt_ai.studio.title": "关联会话跨语种脉络编译与变更雷达工作室",
        "rt_ai.studio.subtitle": "多语种时间线编译、跨邮件金额/交期差异雷达及回译核验回复台",
        "rt_ai.studio.close": "关闭",
        "rt_ai.studio.target_lang": "简报语言",
        "rt_ai.studio.bilingual_toggle": "双语对照",
        "rt_ai.studio.refresh": "重新编译",
        "rt_ai.studio.copy_markdown": "复制双语简报",
        "rt_ai.studio.copied": "已复制",
        "rt_ai.studio.open_compose": "在写信窗口打开",

        "rt_ai.tab.overview": "总览与变更雷达 (%lld)",
        "rt_ai.tab.timeline": "双语时间线 (%lld)",
        "rt_ai.tab.reply": "脉络回复台",

        "rt_ai.overview.narrative_title": "跨会话执行摘要",
        "rt_ai.overview.bilingual_ref": "双语参考对照（%@）",
        "rt_ai.overview.fact_banner_ok": "事实与数字守卫：已核验 %lld 处金额/日期/单号，%lld 处 [#N] 会话引用有效。",
        "rt_ai.overview.fact_banner_warn": "事实与数字守卫提醒复核以下内容：%@",
        "rt_ai.overview.deltas_title": "跨会话变更与矛盾雷达",
        "rt_ai.overview.deltas_empty": "暂未在关联会话之间检测到金额、交期或范围冲突。",
        "rt_ai.overview.earlier_label": "早先会话 [#%lld]",
        "rt_ai.overview.current_label": "当前邮件",
        "rt_ai.overview.carryover_preview_title": "历史未决问题与隐含承诺 (%lld)",
        "rt_ai.overview.carryover_empty": "早先关联会话中的提问与承诺似乎均已得到回应。",

        "rt_ai.timeline.current_badge": "当前邮件",
        "rt_ai.timeline.snippet_fallback": "仅摘要片段",
        "rt_ai.timeline.translate_all": "批量翻译时间线",
        "rt_ai.timeline.translating": "翻译中…",
        "rt_ai.timeline.jump": "跳转该会话",
        "rt_ai.timeline.bilingual_summary": "双语译文（%@）",

        "rt_ai.reply.carryover_title": "勾选需回应的历史遗留项",
        "rt_ai.reply.carryover_hint": "勾选早先关联会话中尚未闭环的问题或承诺，自动融入本次回复",
        "rt_ai.reply.select_all": "全选",
        "rt_ai.reply.clear_all": "清空",
        "rt_ai.reply.lang_label": "对方回复语言",
        "rt_ai.reply.tone_label": "回复语气",
        "rt_ai.reply.instruction_label": "补充指示",
        "rt_ai.reply.instruction_placeholder": "可选：审批态度、反提案条件或补充截止期限…",
        "rt_ai.reply.generate": "生成脉络回复",
        "rt_ai.reply.regenerate": "重新生成",
        "rt_ai.reply.generating": "正在生成跨语种回复并执行母语回译核验…",
        "rt_ai.reply.subject_label": "回复主题",
        "rt_ai.reply.body_label": "回复正文（%@）",
        "rt_ai.reply.back_translation_title": "母语回译核验（%@）",
        "rt_ai.reply.fact_ok": "草稿中的所有金额、日期与单号均已与源会话核验一致。",
        "rt_ai.reply.fact_warn": "检测到待复核的数值或编号：%@",
        "rt_ai.reply.ai_disabled_notice": "请在设置中开启 AI，以便在非演示模式下生成实时跨语种回复。",
        "rt_ai.reply.empty_cta": "在左侧勾选需回应的历史遗留项并生成经核验的回复草稿。",

        "rt_ai.md.title": "跨会话双语脉络编译简报",
        "rt_ai.md.anchor": "当前邮件",
        "rt_ai.md.deltas": "变更与差异雷达",
        "rt_ai.md.carryover": "历史遗留未决项",
        "rt_ai.md.timeline": "时间线双语脉络",
    ]
}
