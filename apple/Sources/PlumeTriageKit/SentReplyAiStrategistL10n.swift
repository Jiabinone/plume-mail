import Foundation

/// Symmetric English and Simplified Chinese localization table for the Sent Reply Radar
/// AI Ghosting Risk Auditor & Bilingual Re-Engagement Studio.
public enum SentReplyAiStrategistL10n: Sendable {
    public static func resolvedLocaleCode(from localeCode: String) -> String {
        localeCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
    }

    public static let enTable: [String: String] = [
        "sent_ai.trigger.title": "AI Strategist",
        "sent_ai.trigger.risk_badge": "%lld Risk",
        "sent_ai.trigger.help": "Diagnose unanswered sent emails for ghosting risk and draft 3-angle bilingual follow-ups",

        "sent_ai.drawer.title": "AI Ghosting Risk Auditor",
        "sent_ai.drawer.demo_badge": "Demo",
        "sent_ai.drawer.local_badge": "Local Scan",
        "sent_ai.drawer.live_badge": "Live AI",
        "sent_ai.drawer.cached_badge": "Cached",
        "sent_ai.drawer.glossary_badge": "Glossary %lld",
        "sent_ai.drawer.high_risk_count": "%lld High/Critical",
        "sent_ai.drawer.awaiting_count": "%lld Unanswered",
        "sent_ai.drawer.languages_badge": "Languages: %@",
        "sent_ai.drawer.open_studio": "Open Bilingual Nudge Studio",
        "sent_ai.drawer.draft_top": "Draft Follow-Up",
        "sent_ai.drawer.refresh": "Refresh live AI diagnosis",
        "sent_ai.drawer.hide": "Collapse AI drawer",
        "sent_ai.drawer.loading": "Scanning unanswered sent threads and cross-language signals…",
        "sent_ai.drawer.empty": "All visible sent threads already received replies.",
        "sent_ai.drawer.wait_hours": "%lldh waiting",
        "sent_ai.drawer.wait_days": "%lldd waiting",

        "sent_ai.studio.title": "Bilingual Re-Engagement Studio",
        "sent_ai.studio.subtitle": "Ghosting risk diagnosis, 3-angle follow-ups, back-translation & Fact Guard",
        "sent_ai.studio.close": "Close",
        "sent_ai.studio.refresh_help": "Regenerate live AI diagnosis and follow-up (bypass cache)",
        "sent_ai.studio.copy_markdown": "Copy Briefing",
        "sent_ai.studio.message_picker": "Stalled Thread",
        "sent_ai.studio.no_unanswered": "No unanswered sent emails to analyze right now.",
        "sent_ai.studio.detected_lang": "Recipient Lang: %@",
        "sent_ai.studio.hint_lang": "Profile Hint: %@",
        "sent_ai.studio.recommended_window": "Best Send Window: %@",
        "sent_ai.studio.recommended_angle": "Suggested: %@",
        "sent_ai.studio.apply_angle": "Use Suggested",
        "sent_ai.studio.target_lang": "Reply Language",
        "sent_ai.studio.tone": "Tone",
        "sent_ai.studio.glossary_active": "Glossary %lld",
        "sent_ai.studio.loading_draft": "Generating bilingual follow-up and back-translation…",
        "sent_ai.studio.target_pane": "Target Follow-Up Draft",
        "sent_ai.studio.target_editable": "Editable",
        "sent_ai.studio.subject_label": "Subject",
        "sent_ai.studio.body_label": "Body",
        "sent_ai.studio.back_pane": "Back-Translation Verification",
        "sent_ai.studio.back_hint": "Verify nuance in your native language",
        "sent_ai.studio.sync_back": "Re-Verify Back-Translation",
        "sent_ai.studio.etiquette_title": "Cultural Etiquette & Timing",
        "sent_ai.studio.fact_guard_title": "Fact Guard Audit",
        "sent_ai.studio.fact_guard_clean": "Verified %lld/%lld",
        "sent_ai.studio.fact_guard_warn": "Review %lld missing",
        "sent_ai.studio.fact_guard_none": "No numeric/ID tokens detected in source",
        "sent_ai.studio.fact_guard_preserved": "Preserved verbatim",
        "sent_ai.studio.fact_guard_missing": "Missing or altered from original email",
        "sent_ai.studio.error_ai_disabled": "Live AI is disabled — showing deterministic local strategy",
        "sent_ai.studio.error_prefix": "Live AI request failed (%@); showing local fallback",

        "sent_ai.action.open_compose": "Open in Compose",
        "sent_ai.action.copy_bilingual": "Copy Bilingual Nudge",
        "sent_ai.action.track_3d": "Track +3 Days",
        "sent_ai.action.regenerate": "Regenerate",

        "sent_ai.toast.copied_nudge": "Copied target draft & back-translation",
        "sent_ai.toast.copied_markdown": "Copied Markdown strategist briefing",
        "sent_ai.toast.tracked_3d": "Follow-up reminder set for +3 days",
        "sent_ai.toast.back_synced": "Back-translation refreshed",

        "sent_ai.risk.low": "Low Risk",
        "sent_ai.risk.medium": "Medium Risk",
        "sent_ai.risk.high": "High Risk",
        "sent_ai.risk.critical": "Critical Risk",

        "sent_ai.cause.buried_cta": "Buried CTA",
        "sent_ai.cause.decision_bottleneck": "Decision Bottleneck",
        "sent_ai.cause.language_friction": "Cross-Language Friction",
        "sent_ai.cause.timing_slip": "Timing / Weekend Slip",
        "sent_ai.cause.missing_context": "Missing Context",
        "sent_ai.cause.stakeholder_alignment": "Stakeholder Alignment",

        "sent_ai.angle.gentle_value_add": "Gentle Value-Add",
        "sent_ai.angle.gentle_value_add.desc": "Warm recap with helpful context",
        "sent_ai.angle.executive_yes_no": "Executive Yes/No",
        "sent_ai.angle.executive_yes_no.desc": "10-second A/B binary choice",
        "sent_ai.angle.graceful_close_loop": "Graceful Close-Loop",
        "sent_ai.angle.graceful_close_loop.desc": "Polite opt-out / loop closure",

        "sent_ai.tone.formal": "Formal",
        "sent_ai.tone.natural": "Natural",
        "sent_ai.tone.concise": "Concise",

        "sent_ai.lang.auto": "Auto-Match Recipient",

        "sent_ai.fact_kind.amount": "Amount",
        "sent_ai.fact_kind.date": "Date",
        "sent_ai.fact_kind.identifier": "ID",
        "sent_ai.fact_kind.percentage": "Percent",
        "sent_ai.fact_kind.glossary_term": "Glossary",
    ]

    public static let zhHansTable: [String: String] = [
        "sent_ai.trigger.title": "AI 追问策略",
        "sent_ai.trigger.risk_badge": "%lld 项风险",
        "sent_ai.trigger.help": "诊断已发未回邮件的失联风险，并生成三策略跨语言追问草稿",

        "sent_ai.drawer.title": "AI 失联风险诊断官",
        "sent_ai.drawer.demo_badge": "演示",
        "sent_ai.drawer.local_badge": "本地扫描",
        "sent_ai.drawer.live_badge": "实时 AI",
        "sent_ai.drawer.cached_badge": "已缓存",
        "sent_ai.drawer.glossary_badge": "术语库 %lld",
        "sent_ai.drawer.high_risk_count": "%lld 项高危/严重",
        "sent_ai.drawer.awaiting_count": "%lld 封未回",
        "sent_ai.drawer.languages_badge": "识别语种：%@",
        "sent_ai.drawer.open_studio": "打开双语追问工作室",
        "sent_ai.drawer.draft_top": "生成追问",
        "sent_ai.drawer.refresh": "刷新实时 AI 诊断",
        "sent_ai.drawer.hide": "收起 AI 抽屉",
        "sent_ai.drawer.loading": "正在扫描未回已发邮件结构信号与语种摩擦…",
        "sent_ai.drawer.empty": "当前可见的已发邮件均已收到回复。",
        "sent_ai.drawer.wait_hours": "已等待 %lld 小时",
        "sent_ai.drawer.wait_days": "已等待 %lld 天",

        "sent_ai.studio.title": "跨语言追问与风险诊断工作室",
        "sent_ai.studio.subtitle": "失联风险归因、三策略双语追问、母语回译核验与事实护栏",
        "sent_ai.studio.close": "关闭",
        "sent_ai.studio.refresh_help": "忽略缓存，重新执行实时 AI 诊断与草稿生成",
        "sent_ai.studio.copy_markdown": "复制简报",
        "sent_ai.studio.message_picker": "未回邮件",
        "sent_ai.studio.no_unanswered": "当前暂无待诊断的未回已发邮件。",
        "sent_ai.studio.detected_lang": "对方语种：%@",
        "sent_ai.studio.hint_lang": "联系人偏好：%@",
        "sent_ai.studio.recommended_window": "建议发送窗口：%@",
        "sent_ai.studio.recommended_angle": "AI 推荐：%@",
        "sent_ai.studio.apply_angle": "采纳推荐",
        "sent_ai.studio.target_lang": "目标语种",
        "sent_ai.studio.tone": "语气",
        "sent_ai.studio.glossary_active": "术语锁定 %lld",
        "sent_ai.studio.loading_draft": "正在生成目标语种追问与母语回译…",
        "sent_ai.studio.target_pane": "目标语种追问草稿",
        "sent_ai.studio.target_editable": "可直接编辑",
        "sent_ai.studio.subject_label": "主题",
        "sent_ai.studio.body_label": "正文",
        "sent_ai.studio.back_pane": "母语回译核验",
        "sent_ai.studio.back_hint": "发前确认语义分寸与礼仪",
        "sent_ai.studio.sync_back": "重新核验回译",
        "sent_ai.studio.etiquette_title": "跨文化礼仪与时机建议",
        "sent_ai.studio.fact_guard_title": "Fact Guard 事实护栏",
        "sent_ai.studio.fact_guard_clean": "已核验 %lld/%lld",
        "sent_ai.studio.fact_guard_warn": "%lld 项需核对",
        "sent_ai.studio.fact_guard_none": "原文未检出金额/日期/单号等硬事实",
        "sent_ai.studio.fact_guard_preserved": "原文硬事实已原样保留",
        "sent_ai.studio.fact_guard_missing": "草稿中遗漏或改写了原邮件关键事实",
        "sent_ai.studio.error_ai_disabled": "实时 AI 未启用 — 当前显示确定性本地策略",
        "sent_ai.studio.error_prefix": "实时 AI 调用异常（%@），已回退本地策略",

        "sent_ai.action.open_compose": "写入写信草稿",
        "sent_ai.action.copy_bilingual": "复制双语追问",
        "sent_ai.action.track_3d": "跟踪 +3 天",
        "sent_ai.action.regenerate": "重新生成",

        "sent_ai.toast.copied_nudge": "已复制目标语种草稿与母语回译",
        "sent_ai.toast.copied_markdown": "已复制 Markdown 诊断简报",
        "sent_ai.toast.tracked_3d": "已设置 +3 天未回跟踪提醒",
        "sent_ai.toast.back_synced": "已刷新母语回译核验",

        "sent_ai.risk.low": "低风险",
        "sent_ai.risk.medium": "中风险",
        "sent_ai.risk.high": "高风险",
        "sent_ai.risk.critical": "严重失联",

        "sent_ai.cause.buried_cta": "行动号召被埋没",
        "sent_ai.cause.decision_bottleneck": "决策过载卡点",
        "sent_ai.cause.language_friction": "跨语种阅读摩擦",
        "sent_ai.cause.timing_slip": "发送时段/周末滑落",
        "sent_ai.cause.missing_context": "关键上下文缺口",
        "sent_ai.cause.stakeholder_alignment": "多方/采购内部对齐",

        "sent_ai.angle.gentle_value_add": "温和增值跟进",
        "sent_ai.angle.gentle_value_add.desc": "简明回顾背景并补充助力",
        "sent_ai.angle.executive_yes_no": "高管二选一速决",
        "sent_ai.angle.executive_yes_no.desc": "10 秒内可回复的 A/B 选项",
        "sent_ai.angle.graceful_close_loop": "体面收口确认",
        "sent_ai.angle.graceful_close_loop.desc": "礼貌留白，给对方体面退出通道",

        "sent_ai.tone.formal": "正式商务",
        "sent_ai.tone.natural": "自然友好",
        "sent_ai.tone.concise": "极简干练",

        "sent_ai.lang.auto": "自动匹配收件人语种",

        "sent_ai.fact_kind.amount": "金额",
        "sent_ai.fact_kind.date": "日期",
        "sent_ai.fact_kind.identifier": "编号",
        "sent_ai.fact_kind.percentage": "比例",
        "sent_ai.fact_kind.glossary_term": "术语",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: resolvedLocaleCode(from: localeCode)), arguments: arguments)
    }
}
