import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// the AI Semantic PII Redaction Advisor & Safe Bilingual Forward Studio.
public enum MessageRedactionAiL10n: Sendable {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }

    public static let enTable: [String: String] = [
        "redact_ai.trigger.title": "AI Semantic Audit",
        "redact_ai.trigger.help": "Scan for semantic leaks (pricing, client names, codenames, NDA/HR) using AI",
        "redact_ai.summary.ai_suffix": " · +%lld AI",

        "redact_ai.category.commercial_pricing": "Pricing & Margin",
        "redact_ai.category.client_identity": "Client / Partner",
        "redact_ai.category.internal_codename": "Internal Codename",
        "redact_ai.category.hr_compensation": "HR & Comp",
        "redact_ai.category.legal_nda": "Legal & NDA",
        "redact_ai.category.foreign_pii": "Foreign PII",

        "redact_ai.severity.high": "High Risk",
        "redact_ai.severity.medium": "Medium Risk",
        "redact_ai.severity.low": "Low Risk",

        "redact_ai.audience.external_client": "External Client",
        "redact_ai.audience.external_client.desc": "Polite, action-oriented update",
        "redact_ai.audience.legal_compliance": "Legal & Compliance",
        "redact_ai.audience.legal_compliance.desc": "Neutral terms & risk summary",
        "redact_ai.audience.executive_brief": "Executive Brief",
        "redact_ai.audience.executive_brief.desc": "Concise decision-ready digest",
        "redact_ai.audience.partner_handoff": "Partner Handoff",
        "redact_ai.audience.partner_handoff.desc": "Scope & milestones only",

        "redact_ai.advisor.title": "AI Semantic Redaction Advisor",
        "redact_ai.advisor.badge_demo": "Demo",
        "redact_ai.advisor.badge_cached": "Cached",
        "redact_ai.advisor.badge_heuristic": "Local Heuristic",
        "redact_ai.advisor.refresh_help": "Re-run AI semantic confidentiality audit",
        "redact_ai.advisor.loading": "Auditing commercial, legal, and contextual leaks…",
        "redact_ai.advisor.error_retry": "Retry Audit",
        "redact_ai.advisor.ai_disabled_notice": "Live AI is disabled — showing local semantic heuristics. Enable AI in Settings for deep contextual inspection.",
        "redact_ai.advisor.open_settings": "Configure AI",
        "redact_ai.advisor.accept_high": "Accept High Risk",
        "redact_ai.advisor.accept_all": "Accept All",
        "redact_ai.advisor.clear_all": "Clear AI Masks",
        "redact_ai.advisor.active_count": "%lld/%lld AI masked",
        "redact_ai.advisor.empty_findings": "No additional semantic confidentiality leaks detected beyond local regex rules.",
        "redact_ai.advisor.location_subject": "Subject",
        "redact_ai.advisor.location_body": "Body",

        "redact_ai.markdown.ai_note": "Redacted locally + AI Semantic Audit by Plume Mail",

        "redact_ai.forward.cta": "AI Bilingual Forward…",
        "redact_ai.forward.title": "Safe Bilingual Forward Studio",
        "redact_ai.forward.subtitle": "Transform redacted facts into a clean cross-language handoff with zero-leak verification.",
        "redact_ai.forward.close": "Done",
        "redact_ai.forward.target_lang": "Target Language",
        "redact_ai.forward.audience_label": "Audience Preset",
        "redact_ai.forward.instruction_label": "Optional Context Note",
        "redact_ai.forward.instruction_placeholder": "e.g., Emphasize Q2 launch date and exclude budget numbers…",
        "redact_ai.forward.generate": "Generate Safe Forward",
        "redact_ai.forward.regenerate": "Regenerate",
        "redact_ai.forward.generating": "Synthesizing sanitized bilingual forward…",
        "redact_ai.forward.target_pane_title": "Target Forward (%@)",
        "redact_ai.forward.subject_label": "Subject",
        "redact_ai.forward.body_label": "Message Body",
        "redact_ai.forward.back_pane_title": "Back-Translation Check (%@)",
        "redact_ai.forward.back_loading": "Verifying back-translation…",
        "redact_ai.forward.back_empty": "Back-translation appears here after generating the forward.",
        "redact_ai.forward.glossary_badge": "%lld glossary rule(s) applied",
        "redact_ai.forward.guard_clean_title": "Zero-Leak Audit Passed",
        "redact_ai.forward.guard_clean_desc": "0 active redacted literals detected in the generated subject or body.",
        "redact_ai.forward.guard_leak_title": "Potential Leak Detected (%lld)",
        "redact_ai.forward.guard_leak_desc": "Active sensitive string(s) survived in the draft:",
        "redact_ai.forward.auto_scrub": "Auto-Scrub Leaks",
        "redact_ai.forward.scrubbed_toast": "Scrubbed leaked tokens from forward draft",
        "redact_ai.forward.copy_markdown": "Copy Markdown",
        "redact_ai.forward.copied_markdown": "Copied",
        "redact_ai.forward.open_compose": "Open in Compose",
        "redact_ai.forward.ai_disabled_banner": "Enable AI in Settings for live cross-language synthesis.",
        "redact_ai.forward.empty_title": "Ready to Synthesize",
        "redact_ai.forward.empty_subtitle": "Choose a target language and audience to generate a clean, zero-leak executive forward.",
        "redact_ai.forward.toast_ready": "Opened Compose with verified bilingual safe forward",
    ]

    public static let zhHansTable: [String: String] = [
        "redact_ai.trigger.title": "AI 语义脱敏审计",
        "redact_ai.trigger.help": "使用 AI 深度识别商业报价、客户名、内部代号、法务与薪酬等语义级泄密风险",
        "redact_ai.summary.ai_suffix": " · +%lld AI 语义",

        "redact_ai.category.commercial_pricing": "商业报价/利润",
        "redact_ai.category.client_identity": "客户/合作方",
        "redact_ai.category.internal_codename": "内部代号",
        "redact_ai.category.hr_compensation": "人事与薪酬",
        "redact_ai.category.legal_nda": "法务/保密条款",
        "redact_ai.category.foreign_pii": "跨语种隐私",

        "redact_ai.severity.high": "高风险",
        "redact_ai.severity.medium": "中风险",
        "redact_ai.severity.low": "低风险",

        "redact_ai.audience.external_client": "外部客户",
        "redact_ai.audience.external_client.desc": "礼貌清晰、聚焦下一步行动",
        "redact_ai.audience.legal_compliance": "法务合规",
        "redact_ai.audience.legal_compliance.desc": "客观严谨、提炼条款与风险",
        "redact_ai.audience.executive_brief": "高管简报",
        "redact_ai.audience.executive_brief.desc": "精炼汇报核心事实与决策点",
        "redact_ai.audience.partner_handoff": "合作方交接",
        "redact_ai.audience.partner_handoff.desc": "仅同步范围与节点，剥离隐私",

        "redact_ai.advisor.title": "AI 语义隐私顾问",
        "redact_ai.advisor.badge_demo": "演示",
        "redact_ai.advisor.badge_cached": "已缓存",
        "redact_ai.advisor.badge_heuristic": "本地启发式",
        "redact_ai.advisor.refresh_help": "重新执行 AI 语义泄密审计",
        "redact_ai.advisor.loading": "正在审计商业报价、法务条款与语义级隐私风险…",
        "redact_ai.advisor.error_retry": "重试审计",
        "redact_ai.advisor.ai_disabled_notice": "实时 AI 尚未启用，当前展示本地语义规则启发式结果；在设置中开启 AI 可获得完整上下文识别。",
        "redact_ai.advisor.open_settings": "配置 AI",
        "redact_ai.advisor.accept_high": "采纳高风险",
        "redact_ai.advisor.accept_all": "全部采纳",
        "redact_ai.advisor.clear_all": "清空 AI 脱敏",
        "redact_ai.advisor.active_count": "已启用 %lld/%lld 条 AI 脱敏",
        "redact_ai.advisor.empty_findings": "除本地正则规则外，未发现额外语义级保密泄露风险。",
        "redact_ai.advisor.location_subject": "主题",
        "redact_ai.advisor.location_body": "正文",

        "redact_ai.markdown.ai_note": "已由 Plume Mail 本地规则 + AI 语义审计脱敏",

        "redact_ai.forward.cta": "AI 双语安全转发…",
        "redact_ai.forward.title": "安全双语转发工作室",
        "redact_ai.forward.subtitle": "将脱敏后的核心事实重构为目标语言商务简报，并执行零泄露校验与回译核对。",
        "redact_ai.forward.close": "完成",
        "redact_ai.forward.target_lang": "目标语言",
        "redact_ai.forward.audience_label": "受众预设",
        "redact_ai.forward.instruction_label": "母语补充要求（可选）",
        "redact_ai.forward.instruction_placeholder": "例如：重点突出二季度上线节点，剔除所有预算与折扣信息…",
        "redact_ai.forward.generate": "生成安全转发稿",
        "redact_ai.forward.regenerate": "重新生成",
        "redact_ai.forward.generating": "正在合成脱敏双语转发稿…",
        "redact_ai.forward.target_pane_title": "目标语言转发稿（%@）",
        "redact_ai.forward.subject_label": "主题",
        "redact_ai.forward.body_label": "正文",
        "redact_ai.forward.back_pane_title": "母语回译核对（%@）",
        "redact_ai.forward.back_loading": "正在生成回译核对…",
        "redact_ai.forward.back_empty": "生成转发稿后，此处将展示母语回译以便核对语义。",
        "redact_ai.forward.glossary_badge": "已应用 %lld 条术语规则",
        "redact_ai.forward.guard_clean_title": "零泄露校验通过",
        "redact_ai.forward.guard_clean_desc": "生成的主题与正文中未检测到任何已脱敏原始字面量。",
        "redact_ai.forward.guard_leak_title": "检测到疑似残留敏感词（%lld）",
        "redact_ai.forward.guard_leak_desc": "以下已启用脱敏的原始字面量仍出现在草稿中：",
        "redact_ai.forward.auto_scrub": "一键清理残留",
        "redact_ai.forward.scrubbed_toast": "已自动擦除草稿中的残留敏感字面量",
        "redact_ai.forward.copy_markdown": "复制 Markdown",
        "redact_ai.forward.copied_markdown": "已复制",
        "redact_ai.forward.open_compose": "在写信窗口打开",
        "redact_ai.forward.ai_disabled_banner": "请在设置中启用 AI 以进行实时跨语言脱敏重构。",
        "redact_ai.forward.empty_title": "准备就绪",
        "redact_ai.forward.empty_subtitle": "选择目标语言与受众角色，一键生成无泄密风险的双语安全转发稿。",
        "redact_ai.forward.toast_ready": "已将校验通过的双语安全转发稿填入写信窗口",
    ]
}
