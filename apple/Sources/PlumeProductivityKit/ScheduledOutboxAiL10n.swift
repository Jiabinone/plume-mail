import Foundation

public enum ScheduledOutboxAiL10n: Sendable {
    public static func resolvedLocale(from localeCode: String) -> String {
        localeCode.lowercased().hasPrefix("zh") ? "zh" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let lang = resolvedLocale(from: localeCode)
        if lang == "zh", let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let lang = resolvedLocale(from: localeCode)
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: lang == "zh" ? "zh_Hans" : "en"), arguments: args)
    }

    private static let en: [String: String] = [
        // Verdicts
        "sched_outbox_ai.verdict.ready": "Ready to Dispatch",
        "sched_outbox_ai.verdict.timing_caution": "Timing Caution",
        "sched_outbox_ai.verdict.review_before_send": "Review Before Send",

        // Risk kinds
        "sched_outbox_ai.risk.off_hours_timezone": "Off-Hours Recipient Landing",
        "sched_outbox_ai.risk.weekend_delivery": "Weekend Recipient Landing",
        "sched_outbox_ai.risk.relative_date_drift": "Relative-Date Drift",
        "sched_outbox_ai.risk.missing_attachment_cue": "Missing Attachment Cue",
        "sched_outbox_ai.risk.cross_language_tone_check": "Cross-Language Audit",
        "sched_outbox_ai.risk.failed_delivery_recovery": "Delivery Recovery Audit",

        // Findings
        "sched_outbox_ai.finding.off_hours.title": "Lands outside recipient business hours",
        "sched_outbox_ai.finding.off_hours.detail": "Arrives at %@ in recipient zone (%@), outside 08:30–19:00.",
        "sched_outbox_ai.finding.weekend.title": "Lands on recipient weekend",
        "sched_outbox_ai.finding.weekend.detail": "Arrives on %@ in recipient zone (%@), which may wait until Monday.",
        "sched_outbox_ai.finding.date_drift.title": "Relative time phrase may drift",
        "sched_outbox_ai.finding.date_drift.detail": "Draft mentions \"%@\" while dispatch is %lldh ahead; consider an explicit date.",
        "sched_outbox_ai.finding.missing_attachment.title": "Attachment mentioned, none queued",
        "sched_outbox_ai.finding.missing_attachment.detail": "Body mentions \"%@\" with 0 attachments in the queued payload.",
        "sched_outbox_ai.finding.cross_lang.title": "Cross-language & cultural check recommended",
        "sched_outbox_ai.finding.cross_lang.detail": "Draft is in %@ (preferred/UI: %@). Verify back-translation before dispatch.",
        "sched_outbox_ai.finding.failed_recovery.title": "Failed send ready for AI repair",
        "sched_outbox_ai.finding.failed_recovery.detail": "Polish tone, fix stale date references, and pull back into Compose to re-send.",

        // Timing recommendations
        "sched_outbox_ai.timing.next_morning.label": "Recipient Morning (09:15)",
        "sched_outbox_ai.timing.next_morning.rationale": "High-visibility start of business day in recipient timezone.",
        "sched_outbox_ai.timing.overlap.label": "Cross-Timezone Overlap",
        "sched_outbox_ai.timing.overlap.rationale": "Shared active window when both sender and recipient are online.",
        "sched_outbox_ai.timing.earliest_safe.label": "Earliest Safe Window",
        "sched_outbox_ai.timing.earliest_safe.rationale": "Earliest weekday business-hour dispatch without off-hours delay.",
        "sched_outbox_ai.timing.recommended_badge": "Recommended",
        "sched_outbox_ai.timing.sender_time": "Sender",
        "sched_outbox_ai.timing.recipient_time": "Recipient",

        // Rewrite goals
        "sched_outbox_ai.goal.executive_concise": "Executive Concise",
        "sched_outbox_ai.goal.executive_concise.desc": "Trim filler and surface the key ask first",
        "sched_outbox_ai.goal.warm_diplomatic": "Warm & Diplomatic",
        "sched_outbox_ai.goal.warm_diplomatic.desc": "Soften edge with polite cross-cultural courtesy",
        "sched_outbox_ai.goal.formal_client": "Client Formal",
        "sched_outbox_ai.goal.formal_client.desc": "Polished external business register",
        "sched_outbox_ai.goal.fix_date_and_clarity": "Anchor Dates & Clarity",
        "sched_outbox_ai.goal.fix_date_and_clarity.desc": "Replace vague words like \"today\" with explicit dates",
        "sched_outbox_ai.goal.localize_recipient_language": "Localize + Glossary",
        "sched_outbox_ai.goal.localize_recipient_language.desc": "Translate for recipient with glossary & back-translation",

        // Region labels
        "sched_outbox_ai.region.tokyo": "Tokyo (JST)",
        "sched_outbox_ai.region.shanghai": "Shanghai (CST)",
        "sched_outbox_ai.region.london": "London (GMT/BST)",
        "sched_outbox_ai.region.berlin": "Central Europe (CET)",
        "sched_outbox_ai.region.sydney": "Sydney (AEST)",
        "sched_outbox_ai.region.seoul": "Seoul (KST)",
        "sched_outbox_ai.region.pacific": "US Pacific (PT)",
        "sched_outbox_ai.region.eastern": "US Eastern (ET)",
        "sched_outbox_ai.region.local": "Local Zone",

        // Card UI
        "sched_outbox_ai.card.title": "AI Pre-Send & Bilingual Preflight",
        "sched_outbox_ai.card.subtitle": "Audits recipient timezone, relative dates, attachment cues, and bilingual nuance before dispatch.",
        "sched_outbox_ai.card.badge.demo": "Demo",
        "sched_outbox_ai.card.badge.live": "Live AI",
        "sched_outbox_ai.card.loading": "Inspecting queued payload…",
        "sched_outbox_ai.card.detected_lang": "Draft: %@",
        "sched_outbox_ai.card.recipient_tz": "Recipient: %@",
        "sched_outbox_ai.card.clean_pass": "No timing drift, missing attachment, or off-hours issues detected.",
        "sched_outbox_ai.card.open_studio": "AI Pre-Send & Bilingual Review",
        "sched_outbox_ai.card.more_findings": "+%lld more",

        // Studio Sheet UI
        "sched_outbox_ai.studio.title": "Scheduled Outbox AI Pre-Send & Rewrite Studio",
        "sched_outbox_ai.studio.subtitle": "Verify bilingual meaning, cross-timezone landing, and Fact Guard before dispatch.",
        "sched_outbox_ai.studio.close": "Close",
        "sched_outbox_ai.studio.copy_brief": "Copy Brief",
        "sched_outbox_ai.studio.brief_copied": "Pre-send brief copied",
        "sched_outbox_ai.studio.section.diagnostics": "Pre-Send Risk Diagnostics",
        "sched_outbox_ai.studio.section.timing": "Cross-Timezone Dispatch Strategy",
        "sched_outbox_ai.studio.section.bilingual": "Side-by-Side Bilingual Verification",
        "sched_outbox_ai.studio.section.rewrite": "Last-Mile AI Rewrite Lab",
        "sched_outbox_ai.studio.badge.cached": "Cached",
        "sched_outbox_ai.studio.badge.streaming": "Streaming",
        "sched_outbox_ai.studio.badge.demo": "Demo",
        "sched_outbox_ai.studio.badge.live": "Live AI",
        "sched_outbox_ai.studio.glossary_badge": "%lld Glossary Terms",
        "sched_outbox_ai.studio.original_pane": "Queued Draft",
        "sched_outbox_ai.studio.back_translation_pane": "Back-Translation Verification",
        "sched_outbox_ai.studio.revised_pane": "AI Last-Mile Rewrite",
        "sched_outbox_ai.studio.subject_label": "Subject",
        "sched_outbox_ai.studio.target_language": "Target Language",
        "sched_outbox_ai.studio.run_back_translation": "Verify Back-Translation",
        "sched_outbox_ai.studio.run_rewrite": "Run AI Rewrite",
        "sched_outbox_ai.studio.rerun_rewrite": "Re-run Rewrite",
        "sched_outbox_ai.studio.back_translating": "Running bilingual back-translation…",
        "sched_outbox_ai.studio.rewriting": "Streaming last-mile rewrite…",
        "sched_outbox_ai.studio.ai_disabled_title": "AI provider not configured",
        "sched_outbox_ai.studio.ai_disabled_desc": "Local timezone, date-drift, and attachment diagnostics remain active. Enable AI in Settings for live bilingual rewrite & back-translation.",
        "sched_outbox_ai.studio.open_ai_settings": "AI Settings",
        "sched_outbox_ai.studio.fact_guard.title": "Fact Guard",
        "sched_outbox_ai.studio.fact_guard.all_ok": "All numbers, dates, links & glossary terms preserved",
        "sched_outbox_ai.studio.fact_guard.warning": "%lld token(s) missing or altered in rewrite",
        "sched_outbox_ai.studio.fact_guard.empty": "No numeric, date, or URL tokens to lock",
        "sched_outbox_ai.studio.cultural_note.title": "Cultural & Delivery Note",
        "sched_outbox_ai.studio.action.pull_to_compose": "Pull Back to Compose with AI Rewrite",
        "sched_outbox_ai.studio.action.pulling": "Restoring to Compose…",
        "sched_outbox_ai.studio.action.copy_draft": "Copy Revised Draft",
        "sched_outbox_ai.studio.toast_draft_copied": "Revised draft copied",
        "sched_outbox_ai.studio.toast_pulled_to_compose": "Pulled back to Compose with AI revision",
        "sched_outbox_ai.studio.no_body_placeholder": "No body text found in queued payload.",
        "sched_outbox_ai.studio.attachments_count": "%lld attachment(s)",
        "sched_outbox_ai.studio.attachments_none": "No attachments",
        "sched_outbox_ai.studio.scheduled_at": "Scheduled: %@",
        "sched_outbox_ai.studio.unscheduled": "Immediate / Failed Queue",

        // Fact guard categories
        "sched_outbox_ai.fact.number": "Number",
        "sched_outbox_ai.fact.currency": "Amount",
        "sched_outbox_ai.fact.date": "Date",
        "sched_outbox_ai.fact.url": "Link",
        "sched_outbox_ai.fact.email": "Email",
        "sched_outbox_ai.fact.glossary": "Glossary",

        // Markdown export
        "sched_outbox_ai.md.title": "Scheduled Outbox Pre-Send Brief",
        "sched_outbox_ai.md.verdict": "Verdict",
        "sched_outbox_ai.md.recipients": "Recipients",
        "sched_outbox_ai.md.scheduled_time": "Scheduled Window",
        "sched_outbox_ai.md.findings": "Risk Findings",
        "sched_outbox_ai.md.timing": "Recommended Windows",
        "sched_outbox_ai.md.revised_draft": "AI Revised Draft",
        "sched_outbox_ai.md.back_translation": "Back-Translation Verification",
    ]

    private static let zhHans: [String: String] = [
        // Verdicts
        "sched_outbox_ai.verdict.ready": "可安心发送",
        "sched_outbox_ai.verdict.timing_caution": "建议调整时机",
        "sched_outbox_ai.verdict.review_before_send": "发前需复核",

        // Risk kinds
        "sched_outbox_ai.risk.off_hours_timezone": "收件人非工作时段送达",
        "sched_outbox_ai.risk.weekend_delivery": "收件人周末送达",
        "sched_outbox_ai.risk.relative_date_drift": "相对时间表述漂移",
        "sched_outbox_ai.risk.missing_attachment_cue": "疑似遗漏附件",
        "sched_outbox_ai.risk.cross_language_tone_check": "跨语种语气核验",
        "sched_outbox_ai.risk.failed_delivery_recovery": "失败队列 AI 修复",

        // Findings
        "sched_outbox_ai.finding.off_hours.title": "将落在收件人非工作时间",
        "sched_outbox_ai.finding.off_hours.detail": "预计于收件人所在时区（%@）%@ 送达，超出 08:30–19:00 常规办公时段。",
        "sched_outbox_ai.finding.weekend.title": "将落在收件人周末时段",
        "sched_outbox_ai.finding.weekend.detail": "预计于收件人所在时区（%@）%@ 送达，可能会被延后至周一处理。",
        "sched_outbox_ai.finding.date_drift.title": "正文包含可能失效的相对日期",
        "sched_outbox_ai.finding.date_drift.detail": "正文中出现“%@”，但计划发送在 %lld 小时后，建议改写为明确日期。",
        "sched_outbox_ai.finding.missing_attachment.title": "正文提及附件但队列中无附件",
        "sched_outbox_ai.finding.missing_attachment.detail": "正文包含“%@”，但当前待发邮件未携带任何附件。",
        "sched_outbox_ai.finding.cross_lang.title": "建议进行双语回译与礼仪复核",
        "sched_outbox_ai.finding.cross_lang.detail": "当前草稿语种为 %@（偏好/界面语种：%@），建议发前先核对回译语义。",
        "sched_outbox_ai.finding.failed_recovery.title": "发送失败邮件可直接 AI 润色重发",
        "sched_outbox_ai.finding.failed_recovery.detail": "可先由 AI 更新过期日期并润色措辞，再一键撤回至写信窗口重发。",

        // Timing recommendations
        "sched_outbox_ai.timing.next_morning.label": "收件人工作日上午 (09:15)",
        "sched_outbox_ai.timing.next_morning.rationale": "落在收件人所在时区的晨间黄金收信窗口。",
        "sched_outbox_ai.timing.overlap.label": "跨时区协同窗口",
        "sched_outbox_ai.timing.overlap.rationale": "双方均处于白天活跃在线时段的黄金交集。",
        "sched_outbox_ai.timing.earliest_safe.label": "最早安全发送窗口",
        "sched_outbox_ai.timing.earliest_safe.rationale": "避开深夜与周末的最早工作日投递时间。",
        "sched_outbox_ai.timing.recommended_badge": "推荐",
        "sched_outbox_ai.timing.sender_time": "发件方",
        "sched_outbox_ai.timing.recipient_time": "收件方",

        // Rewrite goals
        "sched_outbox_ai.goal.executive_concise": "高管极简提炼",
        "sched_outbox_ai.goal.executive_concise.desc": "删去冗余铺垫，首句直达核心结论与诉求",
        "sched_outbox_ai.goal.warm_diplomatic": "温和得体润色",
        "sched_outbox_ai.goal.warm_diplomatic.desc": "柔化生硬表达，增强跨文化商务礼貌感",
        "sched_outbox_ai.goal.formal_client": "正式客户商务",
        "sched_outbox_ai.goal.formal_client.desc": "提升为严谨得体的对外合作书面语域",
        "sched_outbox_ai.goal.fix_date_and_clarity": "锚定日期与清晰度",
        "sched_outbox_ai.goal.fix_date_and_clarity.desc": "将“今天/今晚”等模糊词汇自动锚定为绝对日期",
        "sched_outbox_ai.goal.localize_recipient_language": "术语锁定本土化",
        "sched_outbox_ai.goal.localize_recipient_language.desc": "按术语表译为收件人母语并附带回译核验",

        // Region labels
        "sched_outbox_ai.region.tokyo": "东京 (JST)",
        "sched_outbox_ai.region.shanghai": "上海 (CST)",
        "sched_outbox_ai.region.london": "伦敦 (GMT/BST)",
        "sched_outbox_ai.region.berlin": "中欧 (CET)",
        "sched_outbox_ai.region.sydney": "悉尼 (AEST)",
        "sched_outbox_ai.region.seoul": "首尔 (KST)",
        "sched_outbox_ai.region.pacific": "美西太平洋 (PT)",
        "sched_outbox_ai.region.eastern": "美东 (ET)",
        "sched_outbox_ai.region.local": "本地时区",

        // Card UI
        "sched_outbox_ai.card.title": "AI 发前双语巡检与时机策略",
        "sched_outbox_ai.card.subtitle": "发送前自动检查收件人时区、相对日期漂移、漏附提醒与跨语种表达。",
        "sched_outbox_ai.card.badge.demo": "演示",
        "sched_outbox_ai.card.badge.live": "Live AI",
        "sched_outbox_ai.card.loading": "正在读取待发邮件完整正文…",
        "sched_outbox_ai.card.detected_lang": "正文语种：%@",
        "sched_outbox_ai.card.recipient_tz": "收件时区：%@",
        "sched_outbox_ai.card.clean_pass": "未发现时区冲突、相对日期漂移或漏附风险。",
        "sched_outbox_ai.card.open_studio": "AI 发前巡检与改写",
        "sched_outbox_ai.card.more_findings": "另有 %lld 项",

        // Studio Sheet UI
        "sched_outbox_ai.studio.title": "定时发件箱 AI 双语巡检与临发改写工作室",
        "sched_outbox_ai.studio.subtitle": "自动投递前核对双语回译语义、跨时区落点与事实守卫。",
        "sched_outbox_ai.studio.close": "关闭",
        "sched_outbox_ai.studio.copy_brief": "复制巡检简报",
        "sched_outbox_ai.studio.brief_copied": "发前巡检简报已复制",
        "sched_outbox_ai.studio.section.diagnostics": "发前风险诊断",
        "sched_outbox_ai.studio.section.timing": "跨时区投递时机策略",
        "sched_outbox_ai.studio.section.bilingual": "双语对照回译核验",
        "sched_outbox_ai.studio.section.rewrite": "临发 AI 改写实验室",
        "sched_outbox_ai.studio.badge.cached": "已缓存",
        "sched_outbox_ai.studio.badge.streaming": "流式生成中",
        "sched_outbox_ai.studio.badge.demo": "演示",
        "sched_outbox_ai.studio.badge.live": "Live AI",
        "sched_outbox_ai.studio.glossary_badge": "%lld 条术语锁定",
        "sched_outbox_ai.studio.original_pane": "当前待发原文",
        "sched_outbox_ai.studio.back_translation_pane": "回译语义核验",
        "sched_outbox_ai.studio.revised_pane": "AI 临发改写稿",
        "sched_outbox_ai.studio.subject_label": "主题",
        "sched_outbox_ai.studio.target_language": "目标语种",
        "sched_outbox_ai.studio.run_back_translation": "生成回译核验",
        "sched_outbox_ai.studio.run_rewrite": "执行 AI 改写",
        "sched_outbox_ai.studio.rerun_rewrite": "重新生成改写",
        "sched_outbox_ai.studio.back_translating": "正在进行双语回译核验…",
        "sched_outbox_ai.studio.rewriting": "正在流式生成临发改写…",
        "sched_outbox_ai.studio.ai_disabled_title": "尚未启用 AI 服务",
        "sched_outbox_ai.studio.ai_disabled_desc": "本地时区、日期漂移与漏附检测可正常使用；在设置中启用 AI 后可开启实流式改写与双语回译。",
        "sched_outbox_ai.studio.open_ai_settings": "打开 AI 设置",
        "sched_outbox_ai.studio.fact_guard.title": "事实守卫",
        "sched_outbox_ai.studio.fact_guard.all_ok": "全部数字、日期、链接与术语已完整保留",
        "sched_outbox_ai.studio.fact_guard.warning": "改写稿中有 %lld 项关键事实可能缺失",
        "sched_outbox_ai.studio.fact_guard.empty": "正文中暂无需要锁定的数字、日期或链接",
        "sched_outbox_ai.studio.cultural_note.title": "跨文化与投递建议",
        "sched_outbox_ai.studio.action.pull_to_compose": "撤回至写信窗口并应用 AI 改写",
        "sched_outbox_ai.studio.action.pulling": "正在撤回至写信窗口…",
        "sched_outbox_ai.studio.action.copy_draft": "复制改写稿",
        "sched_outbox_ai.studio.toast_draft_copied": "已复制改写后的主题与正文",
        "sched_outbox_ai.studio.toast_pulled_to_compose": "已撤回至写信窗口并填入 AI 改写稿",
        "sched_outbox_ai.studio.no_body_placeholder": "当前队列载荷中无正文内容。",
        "sched_outbox_ai.studio.attachments_count": "%lld 个附件",
        "sched_outbox_ai.studio.attachments_none": "无附件",
        "sched_outbox_ai.studio.scheduled_at": "计划发送：%@",
        "sched_outbox_ai.studio.unscheduled": "即时 / 失败队列",

        // Fact guard categories
        "sched_outbox_ai.fact.number": "数字",
        "sched_outbox_ai.fact.currency": "金额",
        "sched_outbox_ai.fact.date": "日期",
        "sched_outbox_ai.fact.url": "链接",
        "sched_outbox_ai.fact.email": "邮箱",
        "sched_outbox_ai.fact.glossary": "术语",

        // Markdown export
        "sched_outbox_ai.md.title": "定时发件箱 AI 发前巡检简报",
        "sched_outbox_ai.md.verdict": "巡检结论",
        "sched_outbox_ai.md.recipients": "收件人",
        "sched_outbox_ai.md.scheduled_time": "计划发送窗口",
        "sched_outbox_ai.md.findings": "风险排查项",
        "sched_outbox_ai.md.timing": "推荐跨时区窗口",
        "sched_outbox_ai.md.revised_draft": "AI 临发改写稿",
        "sched_outbox_ai.md.back_translation": "双语回译核验",
    ]
}
