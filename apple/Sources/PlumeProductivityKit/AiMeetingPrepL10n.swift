import Foundation

/// Bilingual English & Simplified Chinese localization table for
/// the AI Meeting Prep Brief & Cross-Language RSVP Studio (100% key parity).
public enum AiMeetingPrepL10n: Sendable {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    public static let enTable: [String: String] = [
        "meeting_prep.entry.button": "AI Prep",
        "meeting_prep.entry.help": "Open AI Meeting Prep Brief & Cross-Language RSVP Studio",

        "meeting_prep.sheet.title": "AI Meeting Prep & RSVP Studio",
        "meeting_prep.sheet.subtitle": "Bilingual agenda synthesis · Thread context · Cross-language RSVP",
        "meeting_prep.sheet.refresh": "Regenerate (bypass cache)",
        "meeting_prep.sheet.close": "Close",
        "meeting_prep.sheet.target_lang": "Brief Language",

        "meeting_prep.badge.live": "Live AI",
        "meeting_prep.badge.demo": "Demo Mode",
        "meeting_prep.badge.cached": "Cached",
        "meeting_prep.badge.baseline": "Local Baseline",
        "meeting_prep.badge.ai_off": "AI Off",
        "meeting_prep.badge.detected_lang": "Invite: %@",
        "meeting_prep.badge.glossary_active": "%lld glossary terms",

        "meeting_prep.tab.brief": "Prep Brief & Bilingual Agenda",
        "meeting_prep.tab.rsvp": "Cross-Language RSVP",

        "meeting_prep.context.attendees": "%lld attendees",
        "meeting_prep.context.related_emails": "%lld related emails",
        "meeting_prep.context.no_related": "No linked threads",
        "meeting_prep.context.conflict_badge": "Conflict (%lld)",
        "meeting_prep.context.schedule_clear": "Schedule Clear",
        "meeting_prep.context.related_header": "Auto-Linked Mailbox Context",
        "meeting_prep.context.toggle_related": "Inspect threads",

        "meeting_prep.ai_off.banner": "Cloud AI is turned off. Showing a deterministic local baseline brief. Enable AI in Settings for full bilingual synthesis and RSVP drafting.",
        "meeting_prep.ai_off.open_settings": "Open AI Settings",

        "meeting_prep.brief.loading": "Synthesizing bilingual meeting brief and cross-thread context…",
        "meeting_prep.brief.empty_title": "Ready to Prepare Your Meeting Brief",
        "meeting_prep.brief.empty_subtitle": "Generate a bilingual agenda, key decisions, talking points, and conflict watchouts.",
        "meeting_prep.brief.generate": "Generate Prep Brief",
        "meeting_prep.brief.bilingual_title": "Bilingual Title & Agenda",
        "meeting_prep.brief.original_label": "Original",
        "meeting_prep.brief.translated_label": "Brief",
        "meeting_prep.brief.summary_section": "Executive Prep Summary",
        "meeting_prep.brief.agenda_section": "Bilingual Agenda Breakdown",
        "meeting_prep.brief.questions_section": "Open Questions & Decisions Needed",
        "meeting_prep.brief.talking_points_section": "Suggested Talking Points",
        "meeting_prep.brief.risks_section": "Timezone, Conflict & Pre-Read Watchouts",
        "meeting_prep.brief.recommended_rsvp": "Recommended RSVP:",
        "meeting_prep.brief.draft_recommended_rsvp": "Draft %@ in RSVP Studio",
        "meeting_prep.brief.copy_markdown": "Copy Brief (Markdown)",
        "meeting_prep.brief.copied_markdown": "Prep brief copied as Markdown",

        "meeting_prep.rsvp.intent_label": "RSVP Intent",
        "meeting_prep.rsvp.tone_label": "Reply Tone",
        "meeting_prep.rsvp.language_label": "Reply Language",
        "meeting_prep.rsvp.language_auto": "Auto (%@)",
        "meeting_prep.rsvp.note_label": "Optional Note or Proposed Slot",
        "meeting_prep.rsvp.note_placeholder": "e.g. Can we move to Thursday 15:00 JST, or allocate 10 min for API review?",
        "meeting_prep.rsvp.generate": "Generate RSVP Draft",
        "meeting_prep.rsvp.regenerate": "Regenerate Draft",
        "meeting_prep.rsvp.generating": "Drafting culturally adapted RSVP & back-translation…",
        "meeting_prep.rsvp.empty_title": "Cross-Language RSVP Composer",
        "meeting_prep.rsvp.empty_subtitle": "Choose an intent and tone above, then generate a foreign-language reply with mother-tongue back-translation.",
        "meeting_prep.rsvp.subject_label": "Subject",
        "meeting_prep.rsvp.body_label": "Editable Reply Body",
        "meeting_prep.rsvp.back_translation_title": "Mother-Tongue Back-Translation Verification (%@)",
        "meeting_prep.rsvp.cultural_note_label": "Cultural & Etiquette Note",
        "meeting_prep.rsvp.factual_title": "Factual Preservation Check",
        "meeting_prep.rsvp.factual_empty": "No explicit times, dates, or meeting IDs detected to verify.",
        "meeting_prep.rsvp.factual_preserved": "Preserved",
        "meeting_prep.rsvp.factual_missing": "Not echoed",
        "meeting_prep.rsvp.copy_draft": "Copy RSVP",
        "meeting_prep.rsvp.copied_draft": "RSVP draft copied",
        "meeting_prep.rsvp.open_compose": "Open in Compose",

        "meeting_prep.rsvp.intent.accept": "Accept",
        "meeting_prep.rsvp.intent.tentative": "Tentative",
        "meeting_prep.rsvp.intent.decline": "Decline",
        "meeting_prep.rsvp.intent.propose_new_time": "Propose New Time",

        "meeting_prep.rsvp.tone.polite_formal": "Polite Formal",
        "meeting_prep.rsvp.tone.direct_executive": "Direct Executive",
        "meeting_prep.rsvp.tone.warm_collaborative": "Warm Collaborative",

        "meeting_prep.conflict.suggested_slot": "Suggested open window: %@",
        "meeting_prep.conflict.tight_buffer": "%lld min buffer near \"%@\"",
        "meeting_prep.conflict.overlaps_list": "Overlaps with: %@",

        "meeting_prep.meta.time_tbd": "Time TBD",
        "meeting_prep.meta.unknown_organizer": "Organizer",
        "meeting_prep.action.retry": "Retry",
        "meeting_prep.error.prefix": "Unable to complete AI request: %@",
    ]

    public static let zhHansTable: [String: String] = [
        "meeting_prep.entry.button": "AI 备忘",
        "meeting_prep.entry.help": "打开 AI 会议备忘与跨语言 RSVP 工作室",

        "meeting_prep.sheet.title": "AI 会议备忘与跨语言 RSVP 工作室",
        "meeting_prep.sheet.subtitle": "双语议程提炼 · 往来邮件关联 · 跨语言得体回复",
        "meeting_prep.sheet.refresh": "重新生成（跳过缓存）",
        "meeting_prep.sheet.close": "关闭",
        "meeting_prep.sheet.target_lang": "备忘语言",

        "meeting_prep.badge.live": "实时 AI",
        "meeting_prep.badge.demo": "演示模式",
        "meeting_prep.badge.cached": "已缓存",
        "meeting_prep.badge.baseline": "本地基线",
        "meeting_prep.badge.ai_off": "AI 未开启",
        "meeting_prep.badge.detected_lang": "邀请原文：%@",
        "meeting_prep.badge.glossary_active": "已启用 %lld 条术语",

        "meeting_prep.tab.brief": "会前备忘与双语议程",
        "meeting_prep.tab.rsvp": "跨语言 RSVP 工作台",

        "meeting_prep.context.attendees": "%lld 位参会人",
        "meeting_prep.context.related_emails": "关联 %lld 封邮件",
        "meeting_prep.context.no_related": "暂无关联往来邮件",
        "meeting_prep.context.conflict_badge": "日程冲突 (%lld)",
        "meeting_prep.context.schedule_clear": "时段空闲",
        "meeting_prep.context.related_header": "自动关联的邮箱往来上下文",
        "meeting_prep.context.toggle_related": "查看关联邮件",

        "meeting_prep.ai_off.banner": "云端 AI 尚未开启，当前展示本地规则生成的基线备忘。前往设置开启 AI 后即可解锁完整双语提炼与跨语言 RSVP 起草。",
        "meeting_prep.ai_off.open_settings": "打开 AI 设置",

        "meeting_prep.brief.loading": "正在提炼双语议程与往来邮件上下文…",
        "meeting_prep.brief.empty_title": "准备生成 AI 会前备忘",
        "meeting_prep.brief.empty_subtitle": "自动提炼双语议程、待决事项、发言要点与时区/日程冲突提醒。",
        "meeting_prep.brief.generate": "生成会前备忘",
        "meeting_prep.brief.bilingual_title": "双语标题与议程对照",
        "meeting_prep.brief.original_label": "原文",
        "meeting_prep.brief.translated_label": "译文",
        "meeting_prep.brief.summary_section": "核心会前摘要",
        "meeting_prep.brief.agenda_section": "双语议程拆解",
        "meeting_prep.brief.questions_section": "会前待确认问题与决策项",
        "meeting_prep.brief.talking_points_section": "建议发言要点",
        "meeting_prep.brief.risks_section": "时区、冲突与预读风险提示",
        "meeting_prep.brief.recommended_rsvp": "建议 RSVP 策略：",
        "meeting_prep.brief.draft_recommended_rsvp": "前往起草「%@」回复",
        "meeting_prep.brief.copy_markdown": "复制备忘 (Markdown)",
        "meeting_prep.brief.copied_markdown": "已复制 Markdown 格式会前备忘",

        "meeting_prep.rsvp.intent_label": "回复意向",
        "meeting_prep.rsvp.tone_label": "语气风格",
        "meeting_prep.rsvp.language_label": "目标回复语言",
        "meeting_prep.rsvp.language_auto": "自动识别（%@）",
        "meeting_prep.rsvp.note_label": "补充说明或改期建议时间",
        "meeting_prep.rsvp.note_placeholder": "例如：能否改到周四 15:00 JST？或希望预留 10 分钟评审 API 方案",
        "meeting_prep.rsvp.generate": "生成 RSVP 草稿",
        "meeting_prep.rsvp.regenerate": "重新生成草稿",
        "meeting_prep.rsvp.generating": "正在生成跨语言礼貌 RSVP 与母语回译核验…",
        "meeting_prep.rsvp.empty_title": "跨语言 RSVP 起草工作室",
        "meeting_prep.rsvp.empty_subtitle": "选择回复意向与语气后，生成目标语言专业回复并附带母语回译与事实核验。",
        "meeting_prep.rsvp.subject_label": "邮件主题",
        "meeting_prep.rsvp.body_label": "可编辑回复正文",
        "meeting_prep.rsvp.back_translation_title": "母语回译核验（%@）",
        "meeting_prep.rsvp.cultural_note_label": "跨文化礼仪提示",
        "meeting_prep.rsvp.factual_title": "关键事实保留核验",
        "meeting_prep.rsvp.factual_empty": "未检测到需要核对的时间、日期或会议号。",
        "meeting_prep.rsvp.factual_preserved": "已保留",
        "meeting_prep.rsvp.factual_missing": "未复述",
        "meeting_prep.rsvp.copy_draft": "复制 RSVP",
        "meeting_prep.rsvp.copied_draft": "已复制 RSVP 草稿",
        "meeting_prep.rsvp.open_compose": "在写信窗口打开",

        "meeting_prep.rsvp.intent.accept": "接受参会",
        "meeting_prep.rsvp.intent.tentative": "暂定待定",
        "meeting_prep.rsvp.intent.decline": "礼貌谢绝",
        "meeting_prep.rsvp.intent.propose_new_time": "建议改期",

        "meeting_prep.rsvp.tone.polite_formal": "礼貌正式",
        "meeting_prep.rsvp.tone.direct_executive": "干练高管",
        "meeting_prep.rsvp.tone.warm_collaborative": "温和协作",

        "meeting_prep.conflict.suggested_slot": "建议空闲时段：%@",
        "meeting_prep.conflict.tight_buffer": "与「%@」间隔仅 %lld 分钟",
        "meeting_prep.conflict.overlaps_list": "与以下日程重叠：%@",

        "meeting_prep.meta.time_tbd": "时间待定",
        "meeting_prep.meta.unknown_organizer": "组织者",
        "meeting_prep.action.retry": "重试",
        "meeting_prep.error.prefix": "AI 请求未能完成：%@",
    ]
}
