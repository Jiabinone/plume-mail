import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the AI Inbox Insights Executive Strategist & Bilingual Work-Habits Digest Studio.
public enum InboxInsightsAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Header & Drawer Trigger
        "insights_ai.trigger.title": "AI Strategist",
        "insights_ai.trigger.help": "Diagnose inbox bottlenecks, quiet hours & draft bilingual digests",

        // Drawer Header & Provenance
        "insights_ai.drawer.title": "AI Executive Strategist",
        "insights_ai.drawer.subtitle": "Work-Habits Audit & Focus Playbook",
        "insights_ai.drawer.bilingual": "Bilingual",
        "insights_ai.drawer.bilingual_help": "Show side-by-side EN / ZH-Hans executive summary",
        "insights_ai.drawer.refresh": "Refresh Audit",
        "insights_ai.drawer.close": "Collapse",
        "insights_ai.drawer.open_studio": "Open Digest Studio",
        "insights_ai.drawer.loading": "Auditing inbox volume, arrival rhythm & reply bottlenecks…",
        "insights_ai.drawer.empty": "Run an AI audit to turn these charts into a concrete focus playbook.",
        "insights_ai.drawer.retry": "Retry",
        "insights_ai.drawer.badge.live": "Live AI",
        "insights_ai.drawer.badge.cached": "Cached",
        "insights_ai.drawer.badge.demo": "Demo Fixture",
        "insights_ai.drawer.badge.heuristic": "Local Heuristic",
        "insights_ai.drawer.ai_disabled": "Cloud AI is off — showing deterministic local work-habits heuristics.",
        "insights_ai.drawer.open_settings": "Enable AI in Settings",

        // Grades
        "insights_ai.grade.a": "Grade A · Peak Signal",
        "insights_ai.grade.b": "Grade B · Controlled Flow",
        "insights_ai.grade.c": "Grade C · Moderate Friction",
        "insights_ai.grade.d": "Grade D · Bottleneck Alert",
        "insights_ai.grade.f": "Grade F · Overload Risk",

        // Finding Kinds & Severities
        "insights_ai.finding.kind.overload": "Overload",
        "insights_ai.finding.kind.noise": "Noise",
        "insights_ai.finding.kind.latency": "Reply Latency",
        "insights_ai.finding.kind.focus": "Focus Rhythm",
        "insights_ai.severity.high": "High",
        "insights_ai.severity.medium": "Medium",
        "insights_ai.severity.tip": "Tip",
        "insights_ai.drawer.findings_section": "Bottleneck & Noise Audit",
        "insights_ai.drawer.playbook_section": "Focus Rhythm & Quiet-Hours Playbook",
        "insights_ai.drawer.action.filter_sender": "Filter Sender",
        "insights_ai.drawer.action.mark_vip": "Mark VIP",
        "insights_ai.drawer.action.remove_vip": "VIP",

        // Digest Studio Sheet
        "insights_ai.studio.title": "Bilingual Work-Habits Digest Studio",
        "insights_ai.studio.subtitle": "Turn inbox telemetry into verified cross-language ops digests & SLA notices",
        "insights_ai.studio.close": "Close",
        "insights_ai.studio.config_header": "Communication Brief",
        "insights_ai.studio.template_label": "Template",
        "insights_ai.studio.tone_label": "Tone",
        "insights_ai.studio.target_lang_label": "Output Language",
        "insights_ai.studio.custom_note_label": "Recipient / Focus Note (Optional)",
        "insights_ai.studio.custom_note_placeholder": "e.g. Q1 EMEA ops sync, OOO Tue–Thu, delegate newsletters to Ops",
        "insights_ai.studio.metrics_card_title": "Grounded SQLite Metrics",
        "insights_ai.studio.metrics_window": "%lldd window",
        "insights_ai.studio.metrics_received": "%lld received",
        "insights_ai.studio.metrics_unread": "%lld unread",
        "insights_ai.studio.metrics_needs_reply": "%lld needs reply",
        "insights_ai.studio.metrics_read_rate": "%@ read",
        "insights_ai.studio.metrics_avg_day": "%@/day",
        "insights_ai.studio.generate": "Generate Digest",
        "insights_ai.studio.regenerate": "Regenerate",
        "insights_ai.studio.generating": "Composing cross-language digest…",
        "insights_ai.studio.ai_disabled_banner": "Cloud AI is off — using deterministic bilingual template fallback.",
        "insights_ai.studio.subject_label": "Subject",
        "insights_ai.studio.body_label": "Message Body",
        "insights_ai.studio.back_tr_title": "Back-Translation Verification",
        "insights_ai.studio.back_tr_refresh": "Verify Back-Translation",
        "insights_ai.studio.back_tr_loading": "Verifying meaning in your UI language…",
        "insights_ai.studio.back_tr_empty": "Click Verify Back-Translation to inspect nuance in your UI language.",
        "insights_ai.studio.back_tr_same_lang": "Output language matches your UI language — back-translation is optional.",
        "insights_ai.studio.copy_bilingual_md": "Copy Bilingual Markdown",
        "insights_ai.studio.copied": "Copied",
        "insights_ai.studio.open_compose": "Open in Compose",

        // Digest Kinds & Descriptions
        "insights_ai.digest.kind.weekly_ops_digest": "Weekly Ops Digest",
        "insights_ai.digest.kind_desc.weekly_ops_digest": "Share received volume, read discipline & reply posture",
        "insights_ai.digest.kind.focus_boundary_notice": "Focus-Hours / SLA Notice",
        "insights_ai.digest.kind_desc.focus_boundary_notice": "Set clear check-in windows & response expectations",
        "insights_ai.digest.kind.delegation_handoff_brief": "Delegation Handoff Brief",
        "insights_ai.digest.kind_desc.delegation_handoff_brief": "Assign noisy senders & pending replies to teammates",

        // Digest Tones
        "insights_ai.digest.tone.executive": "Executive",
        "insights_ai.digest.tone.collaborative": "Collaborative",
        "insights_ai.digest.tone.concise": "Concise",
        "insights_ai.digest.tone.boundary": "Boundary",

        // Metric Fact Guard
        "insights_ai.guard.title": "Metric Fact Guard",
        "insights_ai.guard.all_ok": "All %lld/%lld grounded numbers preserved",
        "insights_ai.guard.partial": "%lld/%lld grounded numbers preserved — review highlighted",
        "insights_ai.guard.item.window_days": "Window (%lldd)",
        "insights_ai.guard.item.total_received": "Total Received",
        "insights_ai.guard.item.needs_reply": "Needs Reply",
        "insights_ai.guard.item.read_rate": "Read Rate",
        "insights_ai.guard.item.avg_per_day": "Avg / Day",
        "insights_ai.guard.item.top_domain": "Top Sender Domain",

        // Markdown Export Labels
        "insights_ai.md.header": "Bilingual Inbox Work-Habits Digest",
        "insights_ai.md.meta_scope": "Scope",
        "insights_ai.md.meta_window": "Window",
        "insights_ai.md.meta_template": "Template",
        "insights_ai.md.meta_language": "Language",
        "insights_ai.md.sec_draft": "Primary Draft",
        "insights_ai.md.sec_back_tr": "Back-Translation Verification",
        "insights_ai.md.sec_metrics": "Grounded Telemetry Snapshot",
    ]

    public static let zhHansTable: [String: String] = [
        // Header & Drawer Trigger
        "insights_ai.trigger.title": "AI 策略师",
        "insights_ai.trigger.help": "诊断收件箱瓶颈、规划专注时段并生成双语协作简报",

        // Drawer Header & Provenance
        "insights_ai.drawer.title": "AI 效能策略师",
        "insights_ai.drawer.subtitle": "工作习惯诊断与专注节奏方案",
        "insights_ai.drawer.bilingual": "双语对照",
        "insights_ai.drawer.bilingual_help": "并排查看中英双语执行摘要",
        "insights_ai.drawer.refresh": "重新诊断",
        "insights_ai.drawer.close": "收起",
        "insights_ai.drawer.open_studio": "打开双语简报工作室",
        "insights_ai.drawer.loading": "正在结合来信量、到达时段与待回复积压生成策略诊断…",
        "insights_ai.drawer.empty": "点击诊断，将当前图表转化为可执行的收件箱专注节奏方案。",
        "insights_ai.drawer.retry": "重试",
        "insights_ai.drawer.badge.live": "实时 AI",
        "insights_ai.drawer.badge.cached": "已缓存",
        "insights_ai.drawer.badge.demo": "演示数据",
        "insights_ai.drawer.badge.heuristic": "本地启发式",
        "insights_ai.drawer.ai_disabled": "云端 AI 未开启 — 当前显示基于本地统计规则的确定性诊断。",
        "insights_ai.drawer.open_settings": "前往设置开启 AI",

        // Grades
        "insights_ai.grade.a": "A 级 · 高信噪专注",
        "insights_ai.grade.b": "B 级 · 节奏受控",
        "insights_ai.grade.c": "C 级 · 轻度摩擦",
        "insights_ai.grade.d": "D 级 · 瓶颈预警",
        "insights_ai.grade.f": "F 级 · 过载风险",

        // Finding Kinds & Severities
        "insights_ai.finding.kind.overload": "积压过载",
        "insights_ai.finding.kind.noise": "低读噪音",
        "insights_ai.finding.kind.latency": "回复延迟",
        "insights_ai.finding.kind.focus": "专注节奏",
        "insights_ai.severity.high": "高优",
        "insights_ai.severity.medium": "关注",
        "insights_ai.severity.tip": "建议",
        "insights_ai.drawer.findings_section": "瓶颈与噪音归因",
        "insights_ai.drawer.playbook_section": "专注节奏与免打扰时段建议",
        "insights_ai.drawer.action.filter_sender": "筛选发件人",
        "insights_ai.drawer.action.mark_vip": "设为 VIP",
        "insights_ai.drawer.action.remove_vip": "已是 VIP",

        // Digest Studio Sheet
        "insights_ai.studio.title": "双语工作习惯与沟通简报工作室",
        "insights_ai.studio.subtitle": "将本地收件箱数据转为经数值校验的跨语言周报与专注边界通知",
        "insights_ai.studio.close": "关闭",
        "insights_ai.studio.config_header": "沟通配置",
        "insights_ai.studio.template_label": "简报模板",
        "insights_ai.studio.tone_label": "语气风格",
        "insights_ai.studio.target_lang_label": "输出语言",
        "insights_ai.studio.custom_note_label": "接收对象 / 补充说明（可选）",
        "insights_ai.studio.custom_note_placeholder": "例如：Q1 跨区运营同步、周二至周四专注期、订阅类交由 Ops 处理",
        "insights_ai.studio.metrics_card_title": "本地 SQLite 锚定指标",
        "insights_ai.studio.metrics_window": "%lld 天窗口",
        "insights_ai.studio.metrics_received": "收信 %lld 封",
        "insights_ai.studio.metrics_unread": "未读 %lld 封",
        "insights_ai.studio.metrics_needs_reply": "待回复 %lld 封",
        "insights_ai.studio.metrics_read_rate": "已读率 %@",
        "insights_ai.studio.metrics_avg_day": "日均 %@ 封",
        "insights_ai.studio.generate": "生成双语简报",
        "insights_ai.studio.regenerate": "重新生成",
        "insights_ai.studio.generating": "正在撰写跨语言协作简报…",
        "insights_ai.studio.ai_disabled_banner": "云端 AI 未开启 — 已切换为确定性双语模板兜底。",
        "insights_ai.studio.subject_label": "邮件主题",
        "insights_ai.studio.body_label": "正文内容",
        "insights_ai.studio.back_tr_title": "回译核验（Back-Translation）",
        "insights_ai.studio.back_tr_refresh": "执行回译核验",
        "insights_ai.studio.back_tr_loading": "正在回译为界面语言以核对语义细节…",
        "insights_ai.studio.back_tr_empty": "点击“执行回译核验”，确认跨语言表达与语气准确无误。",
        "insights_ai.studio.back_tr_same_lang": "输出语言与当前界面语言一致，无需额外回译。",
        "insights_ai.studio.copy_bilingual_md": "复制双语 Markdown",
        "insights_ai.studio.copied": "已复制",
        "insights_ai.studio.open_compose": "带入写信窗口",

        // Digest Kinds & Descriptions
        "insights_ai.digest.kind.weekly_ops_digest": "周期沟通运营简报",
        "insights_ai.digest.kind_desc.weekly_ops_digest": "同步收信总量、阅读纪律与待回复积压态势",
        "insights_ai.digest.kind.focus_boundary_notice": "专注时段 / SLA 边界通知",
        "insights_ai.digest.kind_desc.focus_boundary_notice": "明确集中处理窗口、高峰到达时段与响应 SLA",
        "insights_ai.digest.kind.delegation_handoff_brief": "收件箱分流交接简报",
        "insights_ai.digest.kind_desc.delegation_handoff_brief": "梳理高频噪音源与待回复优先事项以便团队交接",

        // Digest Tones
        "insights_ai.digest.tone.executive": "高管汇报",
        "insights_ai.digest.tone.collaborative": "团队协作",
        "insights_ai.digest.tone.concise": "极简要点",
        "insights_ai.digest.tone.boundary": "温和边界",

        // Metric Fact Guard
        "insights_ai.guard.title": "数值事实守卫",
        "insights_ai.guard.all_ok": "已校验 %lld/%lld 项真实指标完整保留",
        "insights_ai.guard.partial": "保留 %lld/%lld 项指标 — 请核对标红项",
        "insights_ai.guard.item.window_days": "统计周期 (%lld 天)",
        "insights_ai.guard.item.total_received": "收信总量",
        "insights_ai.guard.item.needs_reply": "待回复数",
        "insights_ai.guard.item.read_rate": "已读率",
        "insights_ai.guard.item.avg_per_day": "日均来信",
        "insights_ai.guard.item.top_domain": "高频发件域名",

        // Markdown Export Labels
        "insights_ai.md.header": "双语收件箱工作习惯简报",
        "insights_ai.md.meta_scope": "统计范围",
        "insights_ai.md.meta_window": "统计窗口",
        "insights_ai.md.meta_template": "简报类型",
        "insights_ai.md.meta_language": "目标语言",
        "insights_ai.md.sec_draft": "外发主稿",
        "insights_ai.md.sec_back_tr": "回译核验对照",
        "insights_ai.md.sec_metrics": "本地指标快照",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
