import Foundation
import PlumeModels

/// English and Simplified Chinese localization dictionary for the
/// Meetings Agenda Hub AI Cross-Meeting Bilingual Briefing & Prep Strategist Studio.
public enum MeetingsAgendaAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Header & Triggers
        "meetings_agenda_ai.trigger.title": "AI Briefing",
        "meetings_agenda_ai.trigger.short": "Briefing",
        "meetings_agenda_ai.trigger.help": "Open AI Cross-Meeting Bilingual Briefing & Triage Studio",

        // Scopes
        "meetings_agenda_ai.scope.label": "Focus",
        "meetings_agenda_ai.scope.visible_slate": "Visible Slate",
        "meetings_agenda_ai.scope.today_only": "Today Only",
        "meetings_agenda_ai.scope.conflicts_and_rsvp": "Conflicts & RSVP",

        // Triage Tiers
        "meetings_agenda_ai.tier.all": "All Tiers",
        "meetings_agenda_ai.tier.must_attend": "Must Attend",
        "meetings_agenda_ai.tier.prep_needed": "Prep Needed",
        "meetings_agenda_ai.tier.reschedule_candidate": "Reschedule",
        "meetings_agenda_ai.tier.delegate_or_async": "Delegate / Async",

        // Draft Intents
        "meetings_agenda_ai.intent.pre_read_reminder": "Pre-Read Reminder",
        "meetings_agenda_ai.intent.pre_read_reminder.desc": "Send bilingual pre-read questions & agenda alignment check before the slate begins",
        "meetings_agenda_ai.intent.conflict_reschedule_note": "Conflict Reschedule",
        "meetings_agenda_ai.intent.conflict_reschedule_note.desc": "Politely propose an alternative slot or async handoff for overlapping invites",
        "meetings_agenda_ai.intent.executive_handover_pack": "EA / Team Handover",
        "meetings_agenda_ai.intent.executive_handover_pack.desc": "Deliver a structured cross-meeting executive briefing & delegation pack",

        // Studio Tabs
        "meetings_agenda_ai.studio.tab.executive_digest": "Executive Digest",
        "meetings_agenda_ai.studio.tab.triage_matrix": "Triage & Conflicts",
        "meetings_agenda_ai.studio.tab.handover_studio": "Pre-Read & Handover",

        // Badges & Status
        "meetings_agenda_ai.badge.ai": "Live AI",
        "meetings_agenda_ai.badge.demo": "Demo",
        "meetings_agenda_ai.badge.local": "Local Analysis",
        "meetings_agenda_ai.badge.cached": "Cached",
        "meetings_agenda_ai.badge.conflicts": "%lld conflicts",
        "meetings_agenda_ai.badge.pending_rsvp": "%lld pending RSVP",
        "meetings_agenda_ai.badge.missing_links": "%lld missing join link",
        "meetings_agenda_ai.badge.glossary": "%lld glossary terms",

        // Inline Drawer
        "meetings_agenda_ai.drawer.title": "AI Bilingual Agenda Briefing",
        "meetings_agenda_ai.drawer.subtitle": "Cross-meeting triage · Conflict alignment · Pre-read readiness",
        "meetings_agenda_ai.drawer.refresh": "Refresh AI Briefing",
        "meetings_agenda_ai.drawer.collapse": "Collapse briefing",
        "meetings_agenda_ai.drawer.loading": "Synthesizing cross-meeting briefing & conflict triage…",
        "meetings_agenda_ai.drawer.empty": "No meetings in this scope yet. Switch scope or refresh your agenda.",
        "meetings_agenda_ai.drawer.top_priorities": "Top Prioritized Actions",
        "meetings_agenda_ai.drawer.copy_md": "Copy Bilingual Markdown",
        "meetings_agenda_ai.drawer.copied_md": "Copied Markdown",
        "meetings_agenda_ai.drawer.open_studio": "Open Briefing Studio",
        "meetings_agenda_ai.drawer.open_prep": "Meeting Prep",
        "meetings_agenda_ai.drawer.open_email": "Source Email",
        "meetings_agenda_ai.drawer.offline_hint": "AI is off — showing deterministic local cross-meeting analysis. Enable AI in Settings for live synthesis.",
        "meetings_agenda_ai.drawer.open_settings": "AI Settings",
        "meetings_agenda_ai.drawer.error_prefix": "Live AI fell back to local analysis: %@",

        // Studio Sheet
        "meetings_agenda_ai.studio.title": "AI Cross-Meeting Briefing & Prep Studio",
        "meetings_agenda_ai.studio.subtitle": "%lld meetings in scope · Target output: %@",
        "meetings_agenda_ai.studio.target_lang": "Output",
        "meetings_agenda_ai.studio.close": "Close",
        "meetings_agenda_ai.studio.executive_summary": "Executive Briefing",
        "meetings_agenda_ai.studio.secondary_summary": "Secondary Language Mirror (%@)",
        "meetings_agenda_ai.studio.show_secondary": "Show Mirror",
        "meetings_agenda_ai.studio.hide_secondary": "Hide Mirror",
        "meetings_agenda_ai.studio.translate_secondary": "Re-translate Mirror",
        "meetings_agenda_ai.studio.conflict_guidance": "Conflict Resolution Guidance",
        "meetings_agenda_ai.studio.themes": "Cross-Meeting Themes & Shared Threads",
        "meetings_agenda_ai.studio.prep_checklist": "Pre-Meeting Readiness Checklist",
        "meetings_agenda_ai.studio.checklist_progress": "%lld / %lld ready",
        "meetings_agenda_ai.studio.matrix_empty": "No meetings match this triage tier.",
        "meetings_agenda_ai.studio.readiness_gap": "Readiness Gap",
        "meetings_agenda_ai.studio.recommended_action": "Recommended Action",
        "meetings_agenda_ai.studio.secondary_action": "Backup / Follow-Up",

        // Handover & Pre-Read Composer Tab
        "meetings_agenda_ai.compose.intent_label": "Communication Intent",
        "meetings_agenda_ai.compose.lang_label": "Draft Language",
        "meetings_agenda_ai.compose.guidance_label": "Optional Focus Note",
        "meetings_agenda_ai.compose.guidance_placeholder": "e.g., Emphasize moving the 14:30 sync to tomorrow morning and request API spec pre-read",
        "meetings_agenda_ai.compose.generate": "Generate Draft",
        "meetings_agenda_ai.compose.generating": "Composing bilingual draft & verifying back-translation…",
        "meetings_agenda_ai.compose.subject": "Subject",
        "meetings_agenda_ai.compose.body": "Message Body",
        "meetings_agenda_ai.compose.back_translation": "Native Back-Translation Verification (%@)",
        "meetings_agenda_ai.compose.verify_edited": "Verify Edited Draft",
        "meetings_agenda_ai.compose.verifying": "Verifying…",
        "meetings_agenda_ai.compose.copy_handover": "Copy Bilingual Markdown",
        "meetings_agenda_ai.compose.copy_draft": "Copy Draft",
        "meetings_agenda_ai.compose.open_compose": "Open in Compose",

        // Toasts
        "meetings_agenda_ai.toast.copied_md": "Copied bilingual Markdown agenda handover",
        "meetings_agenda_ai.toast.copied_draft": "Copied draft subject & body",
        "meetings_agenda_ai.toast.opened_compose": "Loaded draft into Compose window",
        "meetings_agenda_ai.toast.back_translated": "Refreshed native back-translation verification",
    ]

    public static let zhHansTable: [String: String] = [
        // Header & Triggers
        "meetings_agenda_ai.trigger.title": "AI 议程简报",
        "meetings_agenda_ai.trigger.short": "AI 简报",
        "meetings_agenda_ai.trigger.help": "打开会议议程中心 AI 跨会双语简报与分拣工作室",

        // Scopes
        "meetings_agenda_ai.scope.label": "分析范围",
        "meetings_agenda_ai.scope.visible_slate": "当前列表",
        "meetings_agenda_ai.scope.today_only": "仅看今日",
        "meetings_agenda_ai.scope.conflicts_and_rsvp": "冲突与待回复",

        // Triage Tiers
        "meetings_agenda_ai.tier.all": "全部分级",
        "meetings_agenda_ai.tier.must_attend": "必参核心",
        "meetings_agenda_ai.tier.prep_needed": "需会前准备",
        "meetings_agenda_ai.tier.reschedule_candidate": "建议改期",
        "meetings_agenda_ai.tier.delegate_or_async": "委托 / 异步",

        // Draft Intents
        "meetings_agenda_ai.intent.pre_read_reminder": "会前预读提醒",
        "meetings_agenda_ai.intent.pre_read_reminder.desc": "开会前向相关方发送双语预读清单与议程确认邮件",
        "meetings_agenda_ai.intent.conflict_reschedule_note": "冲突改期沟通",
        "meetings_agenda_ai.intent.conflict_reschedule_note.desc": "针对时间重叠的会议礼貌提出改期窗口或异步同步方案",
        "meetings_agenda_ai.intent.executive_handover_pack": "高管 / 团队交接包",
        "meetings_agenda_ai.intent.executive_handover_pack.desc": "生成结构化跨会执行简报与团队代参 / 协同交接包",

        // Studio Tabs
        "meetings_agenda_ai.studio.tab.executive_digest": "双语执行摘要",
        "meetings_agenda_ai.studio.tab.triage_matrix": "冲突与分拣矩阵",
        "meetings_agenda_ai.studio.tab.handover_studio": "预读与多语交接",

        // Badges & Status
        "meetings_agenda_ai.badge.ai": "实时 AI",
        "meetings_agenda_ai.badge.demo": "演示模式",
        "meetings_agenda_ai.badge.local": "本地分析",
        "meetings_agenda_ai.badge.cached": "已缓存",
        "meetings_agenda_ai.badge.conflicts": "%lld 处冲突",
        "meetings_agenda_ai.badge.pending_rsvp": "%lld 场待回复",
        "meetings_agenda_ai.badge.missing_links": "%lld 场缺入会链接",
        "meetings_agenda_ai.badge.glossary": "%lld 条术语表",

        // Inline Drawer
        "meetings_agenda_ai.drawer.title": "AI 跨会双语执行简报",
        "meetings_agenda_ai.drawer.subtitle": "全局分拣优先级 · 时间冲突对齐 · 会前准备缺口",
        "meetings_agenda_ai.drawer.refresh": "重新生成 AI 简报",
        "meetings_agenda_ai.drawer.collapse": "收起简报抽屉",
        "meetings_agenda_ai.drawer.loading": "正在跨会议综合分析冲突与会前准备重点…",
        "meetings_agenda_ai.drawer.empty": "当前范围内暂无会议，可切换范围或刷新日程。",
        "meetings_agenda_ai.drawer.top_priorities": "高优会前行动建议",
        "meetings_agenda_ai.drawer.copy_md": "复制双语 Markdown",
        "meetings_agenda_ai.drawer.copied_md": "已复制 Markdown",
        "meetings_agenda_ai.drawer.open_studio": "打开简报工作室",
        "meetings_agenda_ai.drawer.open_prep": "单会筹备",
        "meetings_agenda_ai.drawer.open_email": "查看原邮件",
        "meetings_agenda_ai.drawer.offline_hint": "AI 尚未开启，当前展示本地确定性跨会分析；开启 AI 后可使用实时双语推演。",
        "meetings_agenda_ai.drawer.open_settings": "AI 设置",
        "meetings_agenda_ai.drawer.error_prefix": "实时 AI 请求异常，已回退本地分析：%@",

        // Studio Sheet
        "meetings_agenda_ai.studio.title": "AI 跨会双语简报与会前对齐工作室",
        "meetings_agenda_ai.studio.subtitle": "已纳入 %lld 场会议 · 目标输出语言：%@",
        "meetings_agenda_ai.studio.target_lang": "目标语言",
        "meetings_agenda_ai.studio.close": "关闭",
        "meetings_agenda_ai.studio.executive_summary": "跨会执行简报",
        "meetings_agenda_ai.studio.secondary_summary": "对照语言译文（%@）",
        "meetings_agenda_ai.studio.show_secondary": "展开对照",
        "meetings_agenda_ai.studio.hide_secondary": "收起对照",
        "meetings_agenda_ai.studio.translate_secondary": "重新翻译对照",
        "meetings_agenda_ai.studio.conflict_guidance": "冲突消解与排期建议",
        "meetings_agenda_ai.studio.themes": "跨会共性主题与关联人物",
        "meetings_agenda_ai.studio.prep_checklist": "会前准备就绪清单",
        "meetings_agenda_ai.studio.checklist_progress": "已完成 %lld / %lld 项",
        "meetings_agenda_ai.studio.matrix_empty": "该分拣级别下暂无会议。",
        "meetings_agenda_ai.studio.readiness_gap": "准备缺口",
        "meetings_agenda_ai.studio.recommended_action": "主建议动作",
        "meetings_agenda_ai.studio.secondary_action": "备选 / 异步方案",

        // Handover & Pre-Read Composer Tab
        "meetings_agenda_ai.compose.intent_label": "沟通意图",
        "meetings_agenda_ai.compose.lang_label": "草稿语种",
        "meetings_agenda_ai.compose.guidance_label": "补充指令（可选）",
        "meetings_agenda_ai.compose.guidance_placeholder": "例如：说明将 14:30 客户会延后至明早，并请提前审阅接口文档",
        "meetings_agenda_ai.compose.generate": "生成草稿",
        "meetings_agenda_ai.compose.generating": "正在生成多语种会前沟通草稿并校验母语回译…",
        "meetings_agenda_ai.compose.subject": "邮件主题",
        "meetings_agenda_ai.compose.body": "邮件正文",
        "meetings_agenda_ai.compose.back_translation": "母语回译校验（%@）",
        "meetings_agenda_ai.compose.verify_edited": "回译校验当前文本",
        "meetings_agenda_ai.compose.verifying": "校验中…",
        "meetings_agenda_ai.compose.copy_handover": "复制双语 Markdown 交接包",
        "meetings_agenda_ai.compose.copy_draft": "复制草稿",
        "meetings_agenda_ai.compose.open_compose": "在写信窗口打开",

        // Toasts
        "meetings_agenda_ai.toast.copied_md": "已复制双语 Markdown 议程交接包",
        "meetings_agenda_ai.toast.copied_draft": "已复制邮件主题与正文",
        "meetings_agenda_ai.toast.opened_compose": "已将草稿载入写信窗口",
        "meetings_agenda_ai.toast.back_translated": "已刷新母语回译校验",
    ]

    public static var allKeys: [String] {
        Array(enTable.keys).sorted()
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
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
