import Foundation

/// Self-contained English and Simplified Chinese localization dictionary for
/// AI Natural-Language Retention Policy Architect, Bilingual Compliance Auditor & Safe-Hardening Studio.
public enum RetentionAiArchitectL10n: Sendable {
    public static func isChineseLocale(_ localeCode: String) -> Bool {
        localeCode.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .hasPrefix("zh")
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let table = isChineseLocale(localeCode) ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    public static let enTable: [String: String] = [
        // Entry points
        "retention_ai.entry.studio_button": "AI Policy Architect",
        "retention_ai.entry.studio_help": "Open AI Natural-Language Retention Architect, Risk Auditor & Bilingual Brief Studio",
        "retention_ai.entry.auditor_toggle": "AI Audit",
        "retention_ai.entry.auditor_help": "Inspect active retention policies for blast-radius risks, scope overlaps, and 1-click hardening",

        // Severities & risk kinds
        "retention_ai.severity.safe": "Safe",
        "retention_ai.severity.caution": "Caution",
        "retention_ai.severity.high_risk": "High Risk",
        "retention_ai.risk_kind.aggressive_trash": "Aggressive Trash Window",
        "retention_ai.risk_kind.missing_vip": "Missing VIP Guard",
        "retention_ai.risk_kind.missing_starred_pinned": "Missing Star/Pin Guard",
        "retention_ai.risk_kind.unread_sweep": "Unread Sweep Risk",
        "retention_ai.risk_kind.overlapping_scope": "Overlapping Scope",
        "retention_ai.risk_kind.redundant_disabled": "Redundant Disabled Rule",

        // 1-click patch actions
        "retention_ai.patch.enable_all_protections": "Enable Star/Pin/VIP Guards",
        "retention_ai.patch.switch_to_archive": "Switch Action to Archive",
        "retention_ai.patch.widen_window_30_days": "Widen Window to 30 Days",
        "retention_ai.patch.require_read_only": "Require Read-Only",
        "retention_ai.patch.disable_duplicate": "Disable Duplicate Policy",

        // Inline auditor drawer
        "retention_ai.drawer.title": "AI Retention Compliance & Blast-Radius Auditor",
        "retention_ai.drawer.score_badge": "Health %lld/100",
        "retention_ai.drawer.active_count": "%lld Active",
        "retention_ai.drawer.destructive_count": "%lld Trash",
        "retention_ai.drawer.overlap_count": "%lld Overlap",
        "retention_ai.drawer.badge.demo": "Demo Audit",
        "retention_ai.drawer.badge.cached": "Cached",
        "retention_ai.drawer.badge.live": "AI Audit",
        "retention_ai.drawer.badge.local": "Deterministic",
        "retention_ai.drawer.refresh": "Re-Audit",
        "retention_ai.drawer.collapse": "Collapse",
        "retention_ai.drawer.open_studio": "Open AI Policy Architect",
        "retention_ai.drawer.apply_patch": "Apply Safe Patch",
        "retention_ai.drawer.ai_disabled_hint": "Cloud AI is off — showing deterministic safety audit. Enable AI in Settings for tailored bilingual review.",
        "retention_ai.drawer.ai_settings_cta": "AI Settings",
        "retention_ai.drawer.clean_title": "All active retention policies pass safety guardrails.",
        "retention_ai.drawer.more_findings": "+%lld more findings in Studio",
        "retention_ai.drawer.empty_policies": "No retention policies configured yet. Open AI Policy Architect to draft one from natural language.",
        "retention_ai.drawer.patch_applied_toast": "Applied safe hardening patch to \"%@\".",

        // Studio sheet chrome & tabs
        "retention_ai.sheet.title": "AI Retention Policy Architect & Safe-Hardening Studio",
        "retention_ai.sheet.subtitle": "Compile ZH/EN housekeeping intent into verified RetentionPolicy drafts, harden blast-radius risks, and export bilingual briefs.",
        "retention_ai.sheet.close": "Close",
        "retention_ai.sheet.tab.compiler": "NL Policy Compiler",
        "retention_ai.sheet.tab.auditor": "Bilingual Risk Auditor",
        "retention_ai.sheet.tab.brief": "Governance Brief",

        // Tab 1: NL Compiler
        "retention_ai.compiler.prompt_header": "Retention Intent (Chinese or English)",
        "retention_ai.compiler.prompt_placeholder": "e.g. Archive read promotions older than 30 days, but never touch starred, pinned, or VIP senders…",
        "retention_ai.compiler.presets_header": "Curated Quick Intents",
        "retention_ai.compiler.compile_btn": "Compile Policy",
        "retention_ai.compiler.compiling": "Compiling…",
        "retention_ai.compiler.glossary_badge": "Glossary: %lld terms locked",
        "retention_ai.compiler.ai_off_note": "AI is off — using deterministic bilingual policy compiler. Enable AI in Settings for open-ended phrasing.",
        "retention_ai.compiler.empty_title": "Ready to Compile Natural-Language Policy",
        "retention_ai.compiler.empty_desc": "Enter a retention rule in Chinese or English or pick a preset, then click Compile Policy.",
        "retention_ai.compiler.preview_header": "Structured RetentionPolicy Draft",
        "retention_ai.compiler.field.scope": "Scope",
        "retention_ai.compiler.field.window": "Age Threshold",
        "retention_ai.compiler.field.window_days": "Older than %lld days",
        "retention_ai.compiler.field.action": "Sweep Action",
        "retention_ai.compiler.field.guardrails": "Safety Exclusions",
        "retention_ai.compiler.guard.read_only": "Read Only",
        "retention_ai.compiler.guard.unread_allowed": "Includes Unread",
        "retention_ai.compiler.guard.starred": "Keep Starred",
        "retention_ai.compiler.guard.pinned": "Keep Pinned",
        "retention_ai.compiler.guard.vip": "Keep VIP",
        "retention_ai.compiler.bilingual_header": "Bilingual Plain-Language Explanation & Blast Radius",
        "retention_ai.compiler.lang_zh": "中文规则解读",
        "retention_ai.compiler.lang_en": "English Rule Summary",
        "retention_ai.compiler.warnings_header": "Safety Advisories",
        "retention_ai.compiler.fact_guard_header": "Prompt Fact Guard",
        "retention_ai.compiler.fact_guard_ok": "%lld/%lld constraints verified",
        "retention_ai.compiler.fact_guard_warn": "%lld/%lld constraints matched — review below",
        "retention_ai.compiler.fact_guard_empty": "No explicit day counts, domains, or actions specified; safe defaults applied.",
        "retention_ai.fact.days": "Window",
        "retention_ai.fact.action": "Action",
        "retention_ai.fact.scope": "Scope",
        "retention_ai.fact.domain": "Domain",
        "retention_ai.fact.guardrail": "Guardrail",
        "retention_ai.compiler.save_direct": "Save Policy Directly",
        "retention_ai.compiler.saving": "Saving…",
        "retention_ai.compiler.refine_editor": "Refine in Policy Editor",

        // Quick-intent presets
        "retention_ai.preset.otp_3d.title": "OTP 3d Trash",
        "retention_ai.preset.otp_3d.prompt": "Trash verification & OTP codes older than 3 days, keep starred, pinned, and VIP.",
        "retention_ai.preset.promotions_30d.title": "Promos 30d Archive",
        "retention_ai.preset.promotions_30d.prompt": "Archive read promotions older than 30 days, never touch starred, pinned, or VIP senders.",
        "retention_ai.preset.newsletters_90d.title": "Newsletters 90d Read-Only",
        "retention_ai.preset.newsletters_90d.prompt": "90天后自动归档已读新闻订阅邮件，但绝不碰星标、置顶和 VIP 发件人。",
        "retention_ai.preset.domain.title": "Domain Housekeeping",
        "retention_ai.preset.domain.prompt": "Archive read emails from @notifications.github.com older than 45 days while keeping starred, pinned, and VIP.",

        // Tab 2: Risk & Overlap Auditor
        "retention_ai.auditor.header": "Portfolio Governance Score & Findings",
        "retention_ai.auditor.refresh_btn": "Refresh AI Audit",
        "retention_ai.auditor.auditing": "Auditing…",
        "retention_ai.auditor.metric.score": "Health Score",
        "retention_ai.auditor.metric.active": "Active Rules",
        "retention_ai.auditor.metric.trash": "Trash Rules",
        "retention_ai.auditor.metric.protected": "Fully Guarded",
        "retention_ai.auditor.metric.overlaps": "Scope Overlaps",
        "retention_ai.auditor.findings_header": "Detected Blast-Radius Risks (%lld)",
        "retention_ai.auditor.clean_title": "Zero Compliance or Blast-Radius Risks Detected",
        "retention_ai.auditor.clean_desc": "All active policies enforce safe retention windows, read-only guards, and non-overlapping scopes.",
        "retention_ai.auditor.patch_rationale": "Patch Rationale",

        // Tab 3: Governance Brief Export
        "retention_ai.brief.header": "Bilingual Retention Governance Brief (ZH / EN Markdown)",
        "retention_ai.brief.subtitle": "Ready for IT security review, legal retention audits, or personal archiving documentation.",
        "retention_ai.brief.copy_btn": "Copy Markdown",
        "retention_ai.brief.copied_btn": "Copied",
    ]

    public static let zhHansTable: [String: String] = [
        // Entry points
        "retention_ai.entry.studio_button": "AI 策略架构师",
        "retention_ai.entry.studio_help": "打开收件箱保留策略 AI 自然语言双语架构师、合规风险审计与安全加固工作室",
        "retention_ai.entry.auditor_toggle": "AI 风险审计",
        "retention_ai.entry.auditor_help": "审计当前保留策略的误删爆炸半径、范围冲突并提供一键安全加固",

        // Severities & risk kinds
        "retention_ai.severity.safe": "安全",
        "retention_ai.severity.caution": "需关注",
        "retention_ai.severity.high_risk": "高风险",
        "retention_ai.risk_kind.aggressive_trash": "激进短周期删除",
        "retention_ai.risk_kind.missing_vip": "缺少 VIP 保护",
        "retention_ai.risk_kind.missing_starred_pinned": "缺少星标/置顶保护",
        "retention_ai.risk_kind.unread_sweep": "未读邮件清扫风险",
        "retention_ai.risk_kind.overlapping_scope": "同范围策略重叠",
        "retention_ai.risk_kind.redundant_disabled": "冗余停用策略",

        // 1-click patch actions
        "retention_ai.patch.enable_all_protections": "开启星标/置顶/VIP 保护",
        "retention_ai.patch.switch_to_archive": "改为安全归档",
        "retention_ai.patch.widen_window_30_days": "放宽窗口至 30 天",
        "retention_ai.patch.require_read_only": "限定仅处理已读",
        "retention_ai.patch.disable_duplicate": "停用重复策略",

        // Inline auditor drawer
        "retention_ai.drawer.title": "AI 保留策略合规与爆炸半径审计",
        "retention_ai.drawer.score_badge": "健康分 %lld/100",
        "retention_ai.drawer.active_count": "%lld 条启用",
        "retention_ai.drawer.destructive_count": "%lld 条删除",
        "retention_ai.drawer.overlap_count": "%lld 处重叠",
        "retention_ai.drawer.badge.demo": "演示审计",
        "retention_ai.drawer.badge.cached": "已缓存",
        "retention_ai.drawer.badge.live": "AI 审计",
        "retention_ai.drawer.badge.local": "确定性审计",
        "retention_ai.drawer.refresh": "重新审计",
        "retention_ai.drawer.collapse": "收起",
        "retention_ai.drawer.open_studio": "打开 AI 策略架构师",
        "retention_ai.drawer.apply_patch": "一键安全加固",
        "retention_ai.drawer.ai_disabled_hint": "云端 AI 未开启 — 当前显示确定性安全审计。可在设置中开启 AI 获取双语深度合规解读。",
        "retention_ai.drawer.ai_settings_cta": "AI 设置",
        "retention_ai.drawer.clean_title": "所有已启用保留策略均满足安全护栏要求。",
        "retention_ai.drawer.more_findings": "工作室内还有 %lld 项待处理发现",
        "retention_ai.drawer.empty_policies": "暂无保留策略。点击打开 AI 策略架构师，直接用自然语言生成安全策略。",
        "retention_ai.drawer.patch_applied_toast": "已对「%@」应用安全加固补丁。",

        // Studio sheet chrome & tabs
        "retention_ai.sheet.title": "AI 保留策略双语架构师与安全加固工作室",
        "retention_ai.sheet.subtitle": "将中英文整理意图编译为校验过的保留策略草稿、消除爆炸半径风险并导出双语合规简报。",
        "retention_ai.sheet.close": "关闭",
        "retention_ai.sheet.tab.compiler": "自然语言编译",
        "retention_ai.sheet.tab.auditor": "双语风险审计",
        "retention_ai.sheet.tab.brief": "双语治理简报",

        // Tab 1: NL Compiler
        "retention_ai.compiler.prompt_header": "保留策略意图（支持中文或英文）",
        "retention_ai.compiler.prompt_placeholder": "例如：90天后自动归档已读促销邮件，但绝不碰星标、置顶和 VIP 发件人…",
        "retention_ai.compiler.presets_header": "精选场景模板",
        "retention_ai.compiler.compile_btn": "编译策略",
        "retention_ai.compiler.compiling": "编译中…",
        "retention_ai.compiler.glossary_badge": "术语表：已锁定 %lld 词",
        "retention_ai.compiler.ai_off_note": "云端 AI 未开启 — 当前使用确定性双语策略编译器。开启 AI 可支持更自由的自然语言描述。",
        "retention_ai.compiler.empty_title": "准备将自然语言编译为保留策略",
        "retention_ai.compiler.empty_desc": "在左侧输入中英文清理意图或点选预设模板，然后点击「编译策略」。",
        "retention_ai.compiler.preview_header": "结构化 RetentionPolicy 策略预览",
        "retention_ai.compiler.field.scope": "作用范围",
        "retention_ai.compiler.field.window": "时间阈值",
        "retention_ai.compiler.field.window_days": "超过 %lld 天",
        "retention_ai.compiler.field.action": "执行动作",
        "retention_ai.compiler.field.guardrails": "安全豁免护栏",
        "retention_ai.compiler.guard.read_only": "仅限已读",
        "retention_ai.compiler.guard.unread_allowed": "含未读邮件",
        "retention_ai.compiler.guard.starred": "保留星标",
        "retention_ai.compiler.guard.pinned": "保留置顶",
        "retention_ai.compiler.guard.vip": "保留 VIP",
        "retention_ai.compiler.bilingual_header": "双语白话规则解读与爆炸半径说明",
        "retention_ai.compiler.lang_zh": "中文规则解读",
        "retention_ai.compiler.lang_en": "English Rule Summary",
        "retention_ai.compiler.warnings_header": "安全提示",
        "retention_ai.compiler.fact_guard_header": "意图事实核验守卫",
        "retention_ai.compiler.fact_guard_ok": "已核验 %lld/%lld 项约束一致",
        "retention_ai.compiler.fact_guard_warn": "匹配 %lld/%lld 项约束 — 请核对下方差异",
        "retention_ai.compiler.fact_guard_empty": "提示中未显式指定天数、域名或动作，已应用安全默认值。",
        "retention_ai.fact.days": "天数",
        "retention_ai.fact.action": "动作",
        "retention_ai.fact.scope": "范围",
        "retention_ai.fact.domain": "域名",
        "retention_ai.fact.guardrail": "护栏",
        "retention_ai.compiler.save_direct": "直接保存策略",
        "retention_ai.compiler.saving": "保存中…",
        "retention_ai.compiler.refine_editor": "在策略编辑器中微调",

        // Quick-intent presets
        "retention_ai.preset.otp_3d.title": "验证码 3 天清理",
        "retention_ai.preset.otp_3d.prompt": "超过 3 天的验证码和一次性密码邮件移入废纸篓，保留星标、置顶和 VIP。",
        "retention_ai.preset.promotions_30d.title": "促销邮件 30 天归档",
        "retention_ai.preset.promotions_30d.prompt": "30天后自动归档已读促销邮件，但绝不碰星标、置顶和 VIP 发件人。",
        "retention_ai.preset.newsletters_90d.title": "订阅 90 天仅已读归档",
        "retention_ai.preset.newsletters_90d.prompt": "90天后自动归档已读新闻订阅邮件，但绝不碰星标、置顶和 VIP 发件人。",
        "retention_ai.preset.domain.title": "发件域名定向清理",
        "retention_ai.preset.domain.prompt": "自动归档来自 @notifications.github.com 超过 45 天的已读通知邮件，保留星标、置顶和 VIP。",

        // Tab 2: Risk & Overlap Auditor
        "retention_ai.auditor.header": "策略组合治理评分与风险清单",
        "retention_ai.auditor.refresh_btn": "刷新 AI 审计",
        "retention_ai.auditor.auditing": "审计中…",
        "retention_ai.auditor.metric.score": "合规健康分",
        "retention_ai.auditor.metric.active": "启用策略",
        "retention_ai.auditor.metric.trash": "删除型策略",
        "retention_ai.auditor.metric.protected": "全护栏策略",
        "retention_ai.auditor.metric.overlaps": "范围重叠",
        "retention_ai.auditor.findings_header": "检出的爆炸半径风险（%lld）",
        "retention_ai.auditor.clean_title": "未检出合规或爆炸半径风险",
        "retention_ai.auditor.clean_desc": "所有已启用策略均具备安全时间窗口、已读保护及无冲突的作用范围。",
        "retention_ai.auditor.patch_rationale": "加固依据",

        // Tab 3: Governance Brief Export
        "retention_ai.brief.header": "双语收件箱保留治理简报（ZH / EN Markdown）",
        "retention_ai.brief.subtitle": "适用于 IT 安全合规审查、法务保留审计或个人邮箱归档规范留档。",
        "retention_ai.brief.copy_btn": "复制 Markdown",
        "retention_ai.brief.copied_btn": "已复制",
    ]
}
