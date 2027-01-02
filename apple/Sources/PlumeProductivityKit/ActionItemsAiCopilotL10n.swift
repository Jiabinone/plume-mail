import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// the AI Cross-Inbox Action Plan Copilot & Bilingual Delegation Studio.
public enum ActionItemsAiCopilotL10n: Sendable {
    public static let enTable: [String: String] = [
        // Priority levels
        "action_ai.priority.critical": "Critical",
        "action_ai.priority.high": "High",
        "action_ai.priority.normal": "Normal",

        // Follow-up intents
        "action_ai.intent.delegate": "Delegate",
        "action_ai.intent.status_update": "Status Update",
        "action_ai.intent.request_extension": "Request Extension",
        "action_ai.intent.clarify_blocker": "Clarify Blocker",

        // Tones
        "action_ai.tone.professional": "Professional",
        "action_ai.tone.warm": "Warm",
        "action_ai.tone.concise": "Concise",
        "action_ai.tone.formal": "Formal",

        // Hub header & row wiring
        "action_ai.hub.trigger_plan": "AI Plan",
        "action_ai.hub.trigger_plan_help": "Generate AI Cross-Inbox Action Plan & inline translations",
        "action_ai.row.ai_draft": "AI Draft",
        "action_ai.row.ai_draft_help": "Open Bilingual Delegation & Follow-Up Studio",
        "action_ai.row.translated_prefix": "Translation",
        "action_ai.row.blocker_prefix": "Blocker",

        // Copilot Drawer
        "action_ai.drawer.title": "AI Cross-Inbox Action Plan",
        "action_ai.drawer.badge.cached": "Cached",
        "action_ai.drawer.badge.demo": "Demo",
        "action_ai.drawer.badge.heuristic": "Local Triage",
        "action_ai.drawer.badge.live": "Live AI",
        "action_ai.drawer.language_label": "Output",
        "action_ai.drawer.refresh": "Refresh",
        "action_ai.drawer.stale_notice": "Tasks changed since this plan was generated.",
        "action_ai.drawer.stale_refresh": "Refresh Plan",
        "action_ai.drawer.copy_plan": "Copy Plan",
        "action_ai.drawer.toast_copied": "Copied AI Action Plan Markdown",
        "action_ai.drawer.generating": "Synthesizing priorities and translations across open items...",
        "action_ai.drawer.empty_open": "No open action items to prioritize right now.",
        "action_ai.drawer.summary_title": "Executive Strategy",
        "action_ai.drawer.focus_title": "Top 3 Focus Queue",
        "action_ai.drawer.focus_locate": "Locate",
        "action_ai.drawer.blockers_title": "Blocker & Deadline Risks",
        "action_ai.drawer.disabled_banner": "AI is disabled in Settings — showing deterministic local triage. Enable AI for live cross-language synthesis.",
        "action_ai.drawer.open_settings": "AI Settings",
        "action_ai.drawer.collapse": "Hide",
        "action_ai.drawer.error_prefix": "AI Action Plan unavailable: %@",
        "action_ai.drawer.heuristic_summary": "Prioritized %lld open commitment(s): %lld overdue, %lld due today, and %lld remaining this week or unscheduled.",

        // Follow-up Studio Sheet
        "action_ai.followup.title": "Bilingual Delegation & Follow-Up Studio",
        "action_ai.followup.subtitle": "Draft culturally tailored outreach with back-translation and factual deadline verification",
        "action_ai.followup.close": "Close",
        "action_ai.followup.task_context": "Selected Commitment",
        "action_ai.followup.intent_label": "Follow-Up Intent",
        "action_ai.followup.tone_label": "Tone",
        "action_ai.followup.language_label": "Target Language",
        "action_ai.followup.auto_detected": "Auto (%@)",
        "action_ai.followup.recipient_label": "Recipient",
        "action_ai.followup.recipient_placeholder": "Enter teammate or stakeholder email...",
        "action_ai.followup.note_label": "Quick Note (Native Language)",
        "action_ai.followup.note_placeholder": "e.g. Need until Friday 4pm for legal sign-off, budget stays at $12,500",
        "action_ai.followup.generate": "Generate Draft",
        "action_ai.followup.regenerate": "Regenerate",
        "action_ai.followup.generating": "Drafting target-language email and back-translation...",
        "action_ai.followup.target_pane_title": "Target Email Draft",
        "action_ai.followup.subject_label": "Subject",
        "action_ai.followup.body_label": "Body",
        "action_ai.followup.back_pane_title": "Back-Translation Verification",
        "action_ai.followup.back_refresh": "Re-verify",
        "action_ai.followup.back_verifying": "Verifying...",
        "action_ai.followup.fact_ok": "Dates & numbers verified",
        "action_ai.followup.fact_missing": "Check missing details: %@",
        "action_ai.followup.glossary_badge": "%lld glossary rule(s)",
        "action_ai.followup.copy_email": "Copy Subject + Body",
        "action_ai.followup.toast_copied": "Copied follow-up email to clipboard",
        "action_ai.followup.open_compose": "Open in Compose",
        "action_ai.followup.disabled_hint": "AI is disabled in Settings — using local template fallback. Enable AI for custom neural drafting.",
        "action_ai.followup.error_prefix": "Failed to generate draft: %@",

        // Markdown export
        "action_ai.markdown.title": "# AI Cross-Inbox Action Plan",
        "action_ai.markdown.summary": "## Executive Strategy",
        "action_ai.markdown.focus": "## Top 3 Focus Queue",
        "action_ai.markdown.blockers": "## Blocker & Deadline Risks",
    ]

    public static let zhHansTable: [String: String] = [
        // Priority levels
        "action_ai.priority.critical": "极高优先",
        "action_ai.priority.high": "高优先",
        "action_ai.priority.normal": "常规",

        // Follow-up intents
        "action_ai.intent.delegate": "委派他人",
        "action_ai.intent.status_update": "同步进度",
        "action_ai.intent.request_extension": "申请延期",
        "action_ai.intent.clarify_blocker": "澄清卡点",

        // Tones
        "action_ai.tone.professional": "专业稳重",
        "action_ai.tone.warm": "温和协作",
        "action_ai.tone.concise": "简洁直达",
        "action_ai.tone.formal": "正式敬语",

        // Hub header & row wiring
        "action_ai.hub.trigger_plan": "AI 行动规划",
        "action_ai.hub.trigger_plan_help": "生成跨收件箱 AI 优先级行动方案与行内双语翻译",
        "action_ai.row.ai_draft": "AI 跟进",
        "action_ai.row.ai_draft_help": "打开双语委派与跟进起草工作台",
        "action_ai.row.translated_prefix": "译文",
        "action_ai.row.blocker_prefix": "卡点",

        // Copilot Drawer
        "action_ai.drawer.title": "AI 跨收件箱行动规划",
        "action_ai.drawer.badge.cached": "已缓存",
        "action_ai.drawer.badge.demo": "演示",
        "action_ai.drawer.badge.heuristic": "本地分诊",
        "action_ai.drawer.badge.live": "实时 AI",
        "action_ai.drawer.language_label": "输出语言",
        "action_ai.drawer.refresh": "重新生成",
        "action_ai.drawer.stale_notice": "行动项已变更，当前规划可能已过期。",
        "action_ai.drawer.stale_refresh": "刷新规划",
        "action_ai.drawer.copy_plan": "复制方案",
        "action_ai.drawer.toast_copied": "已复制 AI 行动规划 Markdown",
        "action_ai.drawer.generating": "正在跨线程梳理紧急优先级、卡点与双语译文…",
        "action_ai.drawer.empty_open": "当前没有需要规划的未完成行动项。",
        "action_ai.drawer.summary_title": "今日执行策略",
        "action_ai.drawer.focus_title": "Top 3 优先推进队列",
        "action_ai.drawer.focus_locate": "定位",
        "action_ai.drawer.blockers_title": "阻塞与逾期风险提醒",
        "action_ai.drawer.disabled_banner": "设置中尚未启用 AI，当前展示本地启发式分诊结果。启用 AI 后可生成跨语言行动方案。",
        "action_ai.drawer.open_settings": "前往 AI 设置",
        "action_ai.drawer.collapse": "收起",
        "action_ai.drawer.error_prefix": "AI 行动规划暂不可用：%@",
        "action_ai.drawer.heuristic_summary": "已梳理 %lld 项待办：其中 %lld 项已逾期、%lld 项今日到期，其余 %lld 项在本周内或未设截止时间。",

        // Follow-up Studio Sheet
        "action_ai.followup.title": "双语委派与跟进工作台",
        "action_ai.followup.subtitle": "按目标语言与礼貌语气起草邮件，附带回译校验与关键日期/金额核对",
        "action_ai.followup.close": "关闭",
        "action_ai.followup.task_context": "当前行动项",
        "action_ai.followup.intent_label": "跟进意图",
        "action_ai.followup.tone_label": "表达语气",
        "action_ai.followup.language_label": "目标语言",
        "action_ai.followup.auto_detected": "自动识别 (%@)",
        "action_ai.followup.recipient_label": "收件人",
        "action_ai.followup.recipient_placeholder": "输入同事或相关方邮箱…",
        "action_ai.followup.note_label": "母语速记要点",
        "action_ai.followup.note_placeholder": "例如：需要推迟到周五下午 4 点，等法务确认，预算维持 $12,500",
        "action_ai.followup.generate": "生成草稿",
        "action_ai.followup.regenerate": "重新生成",
        "action_ai.followup.generating": "正在生成目标语言跟进邮件与回译校验…",
        "action_ai.followup.target_pane_title": "目标语言邮件草稿",
        "action_ai.followup.subject_label": "主题",
        "action_ai.followup.body_label": "正文",
        "action_ai.followup.back_pane_title": "母语回译校验",
        "action_ai.followup.back_refresh": "重新回译",
        "action_ai.followup.back_verifying": "回译校验中…",
        "action_ai.followup.fact_ok": "关键日期与数字已保留",
        "action_ai.followup.fact_missing": "请核对可能遗漏的关键信息：%@",
        "action_ai.followup.glossary_badge": "已应用 %lld 条术语",
        "action_ai.followup.copy_email": "复制主题与正文",
        "action_ai.followup.toast_copied": "已复制跟进邮件主题与正文",
        "action_ai.followup.open_compose": "在写信窗口打开",
        "action_ai.followup.disabled_hint": "设置中未启用 AI，当前使用本地模板生成。启用 AI 后可按速记实时扩写。",
        "action_ai.followup.error_prefix": "生成跟进草稿失败：%@",

        // Markdown export
        "action_ai.markdown.title": "# AI 跨收件箱行动规划",
        "action_ai.markdown.summary": "## 今日执行策略",
        "action_ai.markdown.focus": "## Top 3 优先推进队列",
        "action_ai.markdown.blockers": "## 阻塞与逾期风险提醒",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }
}
