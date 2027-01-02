import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// AI Bilingual Calendar Invite Architect & Cross-Timezone Agenda Localizer Studio.
public enum CalendarInviteAiL10n: Sendable {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        let localeId = AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en"
        return String(format: template, locale: Locale(identifier: localeId), arguments: args)
    }

    public static let enTable: [String: String] = [
        // Header controls
        "cal_invite_ai.header.toggle": "AI Architect",
        "cal_invite_ai.header.toggle_help": "Open AI Bilingual Calendar Invite Architect & Cross-Timezone Radar",
        "cal_invite_ai.header.undo": "Undo AI",
        "cal_invite_ai.header.undo_help": "Restore the calendar invite draft from before AI apply",

        // Drawer header & status
        "cal_invite_ai.drawer.title": "AI Invite Architect",
        "cal_invite_ai.drawer.subtitle": "Bilingual agenda & cross-timezone radar",
        "cal_invite_ai.badge.live": "Live AI",
        "cal_invite_ai.badge.demo": "Demo AI",
        "cal_invite_ai.badge.cached": "Cached",
        "cal_invite_ai.badge.heuristic": "Local Scaffold",
        "cal_invite_ai.badge.glossary_fmt": "%lld Glossary",

        // Language layout, pickers & tone
        "cal_invite_ai.layout.label": "Mode",
        "cal_invite_ai.layout.bilingualDual": "Bilingual",
        "cal_invite_ai.layout.singleTarget": "Single",
        "cal_invite_ai.lang.primary": "Primary",
        "cal_invite_ai.lang.secondary": "Second",
        "cal_invite_ai.tone.label": "Tone",
        "cal_invite_ai.tone.executive": "Executive",
        "cal_invite_ai.tone.collaborative": "Collaborative",
        "cal_invite_ai.tone.clientFormal": "Client Formal",
        "cal_invite_ai.tone.concise": "Concise",

        // Prompt composer & actions
        "cal_invite_ai.prompt.label": "Meeting Brief",
        "cal_invite_ai.prompt.placeholder": "Describe the meeting in any language (e.g. 45m Q3 review with Tokyo & SF on milestones and SLA)...",
        "cal_invite_ai.action.generate": "Generate Invite",
        "cal_invite_ai.action.generating": "Synthesizing…",
        "cal_invite_ai.action.from_email": "From Email",
        "cal_invite_ai.action.from_email_help": "Extract title, attendees, and agenda from the current compose draft and active reply thread",
        "cal_invite_ai.action.localize_draft": "Localize Draft",
        "cal_invite_ai.action.localize_draft_help": "Translate and structure your current invite title and notes bilingually",
        "cal_invite_ai.presets.label": "Quick Starters",

        // Curated starter prompts
        "cal_invite_ai.preset.qbr.title": "Cross-Border QBR",
        "cal_invite_ai.preset.qbr.prompt": "45-min Q3 cross-border QBR in Tokyo time with Tanaka (tanaka@acme-jp.co.jp) and Sarah (sarah@acme.com) covering ARR milestones, SLA review, and localization launch dates.",
        "cal_invite_ai.preset.kickoff.title": "Client Kickoff",
        "cal_invite_ai.preset.kickoff.prompt": "60-min bilingual client kickoff with Berlin and Shanghai stakeholders covering scope, Responses API integration timeline, and weekly check-in cadence.",
        "cal_invite_ai.preset.eng_sync.title": "Tokyo / US Sync",
        "cal_invite_ai.preset.eng_sync.prompt": "30-min recurring weekly engineering sync between Tokyo and San Francisco teams on release readiness, incident SLA, and next sprint handoff.",
        "cal_invite_ai.preset.contract.title": "Contract Review",
        "cal_invite_ai.preset.contract.prompt": "45-min Q3 contract sign-off review with legal and finance covering payment terms, renewal milestones, and Plume Mail enterprise rollout.",

        // Cross-timezone radar
        "cal_invite_ai.tz.title": "Cross-Timezone Impact Radar",
        "cal_invite_ai.tz.all_day_hint": "All-day event — local work-hour overlap check applies to timed meetings.",
        "cal_invite_ai.tz.primary_badge": "Invite TZ",
        "cal_invite_ai.tz.health.businessHours": "Business",
        "cal_invite_ai.tz.health.stretchHours": "Stretch",
        "cal_invite_ai.tz.health.offHours": "Off-Hours",
        "cal_invite_ai.tz.shift_cta_fmt": "Shift %@ for Fairer Overlap",
        "cal_invite_ai.tz.all_comfortable": "All regions land within reasonable work hours.",
        "cal_invite_ai.tz.region.local": "Local",
        "cal_invite_ai.tz.region.tokyo": "Tokyo",
        "cal_invite_ai.tz.region.shanghai": "Shanghai",
        "cal_invite_ai.tz.region.singapore": "Singapore",
        "cal_invite_ai.tz.region.seoul": "Seoul",
        "cal_invite_ai.tz.region.berlin": "Berlin",
        "cal_invite_ai.tz.region.london": "London",
        "cal_invite_ai.tz.region.new_york": "New York",
        "cal_invite_ai.tz.region.san_francisco": "San Francisco",
        "cal_invite_ai.tz.region.utc": "UTC",

        // Generated plan card
        "cal_invite_ai.plan.title": "Synthesized Blueprint",
        "cal_invite_ai.plan.agenda_count_fmt": "%lld items · %lldm",
        "cal_invite_ai.plan.preread_label": "Pre-Read",
        "cal_invite_ai.plan.attendees_fmt": "+%lld suggested attendee(s)",
        "cal_invite_ai.plan.inspect_verify": "Inspect & Verify",
        "cal_invite_ai.plan.apply": "Apply to Invite",
        "cal_invite_ai.plan.empty_hint": "Enter a brief or extract from your email to generate a bilingual invite blueprint.",

        // Token Guard
        "cal_invite_ai.guard.title": "Schedule Token Guard",
        "cal_invite_ai.guard.all_ok_fmt": "%lld/%lld facts preserved",
        "cal_invite_ai.guard.flagged_fmt": "%lld item(s) need review",
        "cal_invite_ai.guard.item.timezone": "IANA Timezone",
        "cal_invite_ai.guard.item.duration": "Duration Match",
        "cal_invite_ai.guard.item.meeting_url": "Meeting URL",
        "cal_invite_ai.guard.item.numbers": "Key Figures",
        "cal_invite_ai.guard.item.glossary": "Glossary Term",

        // Verification modal
        "cal_invite_ai.verify.title": "Bilingual Agenda & Back-Translation Verification",
        "cal_invite_ai.verify.subtitle": "Review final bilingual wording, verify meaning in your native language, and audit schedule facts before updating .ics",
        "cal_invite_ai.verify.final_title_label": "Final Event Title",
        "cal_invite_ai.verify.final_notes_label": "Final Bilingual Agenda & Notes (Editable)",
        "cal_invite_ai.verify.back_title": "Native Back-Translation Check",
        "cal_invite_ai.verify.back_subtitle": "Verify that every agenda nuance, owner, and decision matches your intent",
        "cal_invite_ai.verify.tz_summary_title": "Cross-Timezone Schedule Summary",
        "cal_invite_ai.verify.copy_agenda": "Copy Bilingual Agenda",
        "cal_invite_ai.verify.copied": "Copied",
        "cal_invite_ai.verify.apply_ics": "Apply to .ics Invite",
        "cal_invite_ai.verify.close": "Close",

        // Formatting headings inside generated notes
        "cal_invite_ai.notes.agenda_heading": "Agenda",
        "cal_invite_ai.notes.preread_heading": "Pre-Read Checklist",
        "cal_invite_ai.notes.timezones_heading": "World Times",
        "cal_invite_ai.notes.min_fmt": "%lldm",

        // AI-disabled fallback & feedback
        "cal_invite_ai.disabled.title": "AI Provider Not Enabled",
        "cal_invite_ai.disabled.subtitle": "Timezone radar and local scaffolding still work offline. Enable AI in Settings for full bilingual synthesis.",
        "cal_invite_ai.disabled.open_settings": "Open AI Settings",
        "cal_invite_ai.feedback.applied": "Applied AI bilingual blueprint to invite draft",
        "cal_invite_ai.feedback.undone": "Restored pre-AI calendar invite draft",
        "cal_invite_ai.feedback.shifted_fmt": "Shifted meeting time by %@ for better cross-timezone overlap",
        "cal_invite_ai.error.empty_prompt": "Enter a brief or fill your email subject/body first.",
        "cal_invite_ai.error.request_fmt": "AI Architect failed: %@",
    ]

    public static let zhHansTable: [String: String] = [
        // Header controls
        "cal_invite_ai.header.toggle": "AI 会议策划",
        "cal_invite_ai.header.toggle_help": "打开 AI 双语日程策划与跨时区参会雷达",
        "cal_invite_ai.header.undo": "撤销 AI 应用",
        "cal_invite_ai.header.undo_help": "恢复应用 AI 方案前的日程邀请草稿",

        // Drawer header & status
        "cal_invite_ai.drawer.title": "AI 双语日程策划",
        "cal_invite_ai.drawer.subtitle": "双语议程生成与跨时区参会雷达",
        "cal_invite_ai.badge.live": "实时 AI",
        "cal_invite_ai.badge.demo": "演示 AI",
        "cal_invite_ai.badge.cached": "已缓存",
        "cal_invite_ai.badge.heuristic": "本地草拟",
        "cal_invite_ai.badge.glossary_fmt": "%lld 条术语库",

        // Language layout, pickers & tone
        "cal_invite_ai.layout.label": "输出",
        "cal_invite_ai.layout.bilingualDual": "双语对照",
        "cal_invite_ai.layout.singleTarget": "单语目标",
        "cal_invite_ai.lang.primary": "主语",
        "cal_invite_ai.lang.secondary": "辅语",
        "cal_invite_ai.tone.label": "语气",
        "cal_invite_ai.tone.executive": "高管决策",
        "cal_invite_ai.tone.collaborative": "协作友好",
        "cal_invite_ai.tone.clientFormal": "客户正式",
        "cal_invite_ai.tone.concise": "精简高效",

        // Prompt composer & actions
        "cal_invite_ai.prompt.label": "一句话需求",
        "cal_invite_ai.prompt.placeholder": "用任意语言描述会议（如：东京时间下午3点与田中和Sarah开45分钟Q3合同复盘会，含里程碑与SLA）…",
        "cal_invite_ai.action.generate": "生成日程方案",
        "cal_invite_ai.action.generating": "正在生成…",
        "cal_invite_ai.action.from_email": "从邮件提取",
        "cal_invite_ai.action.from_email_help": "结合当前撰写正文与所选回复线程自动提取主题、参会人与议程",
        "cal_invite_ai.action.localize_draft": "双语化当前草稿",
        "cal_invite_ai.action.localize_draft_help": "将当前日历邀请的主题和议程本地化为双语/目标语版本",
        "cal_invite_ai.presets.label": "快捷模板",

        // Curated starter prompts
        "cal_invite_ai.preset.qbr.title": "跨境季度复盘",
        "cal_invite_ai.preset.qbr.prompt": "安排45分钟东京时间 Q3 跨境季度复盘会，邀请田中（tanaka@acme-jp.co.jp）和 Sarah（sarah@acme.com），讨论 ARR 里程碑、SLA 评审与本地化排期。",
        "cal_invite_ai.preset.kickoff.title": "双语客户启动",
        "cal_invite_ai.preset.kickoff.prompt": "安排60分钟柏林与上海团队的双语客户启动会，对齐交付范围、Responses API 集成时间线与每周同步节奏。",
        "cal_invite_ai.preset.eng_sync.title": "东京/硅谷研发",
        "cal_invite_ai.preset.eng_sync.prompt": "安排30分钟每周重复的东京与旧金山研发同步会，讨论发版就绪度、故障 SLA 与下个迭代交接。",
        "cal_invite_ai.preset.contract.title": "合同终审会",
        "cal_invite_ai.preset.contract.prompt": "安排45分钟 Q3 合同终审会，与法务及财务核对付款条款、续约里程碑和 Plume Mail 企业版上线安排。",

        // Cross-timezone radar
        "cal_invite_ai.tz.title": "跨时区参会雷达",
        "cal_invite_ai.tz.all_day_hint": "当前为全天日程，工作时段碰撞检测仅针对定时会议生效。",
        "cal_invite_ai.tz.primary_badge": "邀请时区",
        "cal_invite_ai.tz.health.businessHours": "工作时段",
        "cal_invite_ai.tz.health.stretchHours": "早晚边界",
        "cal_invite_ai.tz.health.offHours": "深夜/凌晨",
        "cal_invite_ai.tz.shift_cta_fmt": "顺移 %@ 优化重叠时段",
        "cal_invite_ai.tz.all_comfortable": "所有参会地区均处于较舒适的工作时间段。",
        "cal_invite_ai.tz.region.local": "本地",
        "cal_invite_ai.tz.region.tokyo": "东京",
        "cal_invite_ai.tz.region.shanghai": "上海",
        "cal_invite_ai.tz.region.singapore": "新加坡",
        "cal_invite_ai.tz.region.seoul": "首尔",
        "cal_invite_ai.tz.region.berlin": "柏林",
        "cal_invite_ai.tz.region.london": "伦敦",
        "cal_invite_ai.tz.region.new_york": "纽约",
        "cal_invite_ai.tz.region.san_francisco": "旧金山",
        "cal_invite_ai.tz.region.utc": "UTC",

        // Generated plan card
        "cal_invite_ai.plan.title": "AI 日程蓝图",
        "cal_invite_ai.plan.agenda_count_fmt": "%lld 项议程 · %lld分",
        "cal_invite_ai.plan.preread_label": "会前准备",
        "cal_invite_ai.plan.attendees_fmt": "建议新增 %lld 位参会人",
        "cal_invite_ai.plan.inspect_verify": "回译与核验",
        "cal_invite_ai.plan.apply": "一键写入邀请",
        "cal_invite_ai.plan.empty_hint": "输入一句话需求或点击「从邮件提取」，即可生成结构化双语日程蓝图。",

        // Token Guard
        "cal_invite_ai.guard.title": "日程事实防漂移守卫",
        "cal_invite_ai.guard.all_ok_fmt": "%lld/%lld 项事实完整保留",
        "cal_invite_ai.guard.flagged_fmt": "%lld 项待人工复核",
        "cal_invite_ai.guard.item.timezone": "IANA 时区校验",
        "cal_invite_ai.guard.item.duration": "议程时长对齐",
        "cal_invite_ai.guard.item.meeting_url": "会议链接保护",
        "cal_invite_ai.guard.item.numbers": "关键数字/季度",
        "cal_invite_ai.guard.item.glossary": "术语库一致性",

        // Verification modal
        "cal_invite_ai.verify.title": "双语议程核验与母语回译",
        "cal_invite_ai.verify.subtitle": "确认最终双语标题与议程细节，通过母语回译与事实守卫复核后再写入 .ics 邀请",
        "cal_invite_ai.verify.final_title_label": "最终会议主题",
        "cal_invite_ai.verify.final_notes_label": "最终双语议程与说明（可直接微调）",
        "cal_invite_ai.verify.back_title": "母语回译核验",
        "cal_invite_ai.verify.back_subtitle": "核对目标语议程的语气、责任人与决策项是否与原意一致",
        "cal_invite_ai.verify.tz_summary_title": "跨时区时间对照",
        "cal_invite_ai.verify.copy_agenda": "复制双语议程",
        "cal_invite_ai.verify.copied": "已复制",
        "cal_invite_ai.verify.apply_ics": "应用到 .ics 日历邀请",
        "cal_invite_ai.verify.close": "关闭",

        // Formatting headings inside generated notes
        "cal_invite_ai.notes.agenda_heading": "会议议程 / Agenda",
        "cal_invite_ai.notes.preread_heading": "会前准备 / Pre-Read",
        "cal_invite_ai.notes.timezones_heading": "跨时区时间 / World Times",
        "cal_invite_ai.notes.min_fmt": "%lld分",

        // AI-disabled fallback & feedback
        "cal_invite_ai.disabled.title": "尚未启用 AI 服务",
        "cal_invite_ai.disabled.subtitle": "跨时区雷达与本地双语草拟仍可离线使用；前往设置启用 AI 后可解锁完整语义策划与回译。",
        "cal_invite_ai.disabled.open_settings": "打开 AI 设置",
        "cal_invite_ai.feedback.applied": "已将 AI 双语日程方案写入邀请草稿",
        "cal_invite_ai.feedback.undone": "已恢复应用 AI 前的日程草稿",
        "cal_invite_ai.feedback.shifted_fmt": "已将会议时间顺移 %@ 以改善跨时区重叠度",
        "cal_invite_ai.error.empty_prompt": "请先输入会议需求，或在邮件中填写主题/正文。",
        "cal_invite_ai.error.request_fmt": "AI 会议策划失败：%@",
    ]
}
