import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// AI Credential Leak Blast-Radius Auditor & Bilingual Rotation/Notice Studio.
public enum CredentialLeakAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "cred_ai.header.button": "AI Risk Audit",
        "cred_ai.header.button_help": "Run zero-raw-secret AI blast-radius audit and rotation triage",
        "cred_ai.row.studio_button": "Rotation & Notice",
        "cred_ai.row.studio_help": "Open rotation checklist and bilingual zero-secret incident notice studio",
        "cred_ai.row.blast_prefix": "Blast Radius:",

        "cred_ai.risk.critical_exposure": "Critical Exposure",
        "cred_ai.risk.elevated_risk": "Elevated Risk",
        "cred_ai.risk.mostly_noise": "Mostly Noise",
        "cred_ai.risk.clean": "Clean",

        "cred_ai.class.likely_live_credential": "Likely Live Secret",
        "cred_ai.class.needs_verification": "Needs Verification",
        "cred_ai.class.likely_placeholder": "Likely Placeholder",

        "cred_ai.urgency.immediate_p0": "Immediate P0",
        "cred_ai.urgency.urgent_24h": "Urgent 24h",
        "cred_ai.urgency.standard_review": "Standard Review",

        "cred_ai.filter.all": "All Findings",
        "cred_ai.filter.p0_only": "P0 Immediate",
        "cred_ai.filter.placeholders_only": "Placeholders",

        "cred_ai.drawer.title": "AI Blast-Radius Auditor",
        "cred_ai.drawer.zero_secret_pill": "Zero-Raw-Secret Shield · %lld redacted",
        "cred_ai.drawer.badge_live": "Live AI",
        "cred_ai.drawer.badge_demo": "Demo",
        "cred_ai.drawer.badge_cached": "Cached",
        "cred_ai.drawer.badge_heuristic": "Local Heuristic",
        "cred_ai.drawer.badge_ai_off": "AI Off",
        "cred_ai.drawer.loading": "Assessing blast radius and placeholder probability on scrubbed metadata…",
        "cred_ai.drawer.copy_md": "Copy Playbook MD",
        "cred_ai.drawer.refresh_help": "Re-run AI blast-radius audit",
        "cred_ai.drawer.collapse_help": "Hide AI Blast-Radius Auditor",
        "cred_ai.drawer.stat_p0": "P0 Immediate: %lld",
        "cred_ai.drawer.stat_review": "Needs Review: %lld",
        "cred_ai.drawer.stat_placeholder": "Placeholders: %lld",
        "cred_ai.drawer.dismiss_placeholders": "Dismiss %lld Placeholders",
        "cred_ai.drawer.ai_off_title": "AI Auditor is running local heuristic triage",
        "cred_ai.drawer.ai_off_desc": "Enable AI in Settings for cross-finding blast-radius context and provider-specific rotation steps.",
        "cred_ai.drawer.open_settings": "AI Settings",
        "cred_ai.drawer.retry": "Retry Audit",
        "cred_ai.drawer.empty_prompt": "Click refresh to analyze blast radius and triage placeholders.",

        "cred_ai.intent.sender_revoke_alert": "Alert Sender",
        "cred_ai.intent.vendor_key_revocation": "Vendor Revocation",
        "cred_ai.intent.secops_escalation": "SecOps Escalation",
        "cred_ai.intent.colleague_safe_channel_reminder": "Safe Channel Note",

        "cred_ai.intent.sender_revoke_alert.desc": "Notify the sender that a credential appeared in email and should be rotated",
        "cred_ai.intent.vendor_key_revocation.desc": "Request emergency token revocation and audit-log review from vendor support",
        "cred_ai.intent.secops_escalation.desc": "Escalate exposed secret fingerprint and blast radius to internal security team",
        "cred_ai.intent.colleague_safe_channel_reminder.desc": "Remind colleague to rotate key and use a secret manager instead of email",

        "cred_ai.tone.urgent_direct": "Urgent Direct",
        "cred_ai.tone.professional_calm": "Professional Calm",
        "cred_ai.tone.formal_compliance": "Formal Compliance",

        "cred_ai.studio.title": "Rotation Playbook & Bilingual Notice Studio",
        "cred_ai.studio.subtitle": "%@ · %@ · fp:%@",
        "cred_ai.studio.close": "Done",
        "cred_ai.studio.playbook_heading": "Provider Rotation Checklist",
        "cred_ai.studio.audit_log_hint": "Audit Log Check: %@",
        "cred_ai.studio.mark_rotated": "Mark Finding as Rotated",
        "cred_ai.studio.already_rotated": "Marked Rotated",
        "cred_ai.studio.notice_heading": "Zero-Secret Cross-Language Incident Notice",
        "cred_ai.studio.language_label": "Language",
        "cred_ai.studio.recipient_label": "Recipient",
        "cred_ai.studio.recipient_placeholder": "security@domain.com",
        "cred_ai.studio.note_placeholder": "Optional context (e.g., ticket #, rotation deadline) without raw keys…",
        "cred_ai.studio.generate": "Generate Notice",
        "cred_ai.studio.regenerate": "Regenerate",
        "cred_ai.studio.generating": "Drafting zero-secret notice and verifying back-translation…",
        "cred_ai.studio.subject_label": "Subject",
        "cred_ai.studio.body_label": "Notice Body",
        "cred_ai.studio.echo_clean": "Zero-Secret-Echo Verified",
        "cred_ai.studio.echo_flagged": "Echo Risk: %lld suspicious token(s)",
        "cred_ai.studio.scrub_tokens": "Scrub Echoed Tokens",
        "cred_ai.studio.echo_blocked_help": "Scrub echoed tokens before copying or opening in Compose",
        "cred_ai.studio.back_translation_title": "Back-Translation Verification (%@)",
        "cred_ai.studio.verify_back_translation": "Verify",
        "cred_ai.studio.verifying": "Verifying…",
        "cred_ai.studio.back_translation_empty": "Back-translation preview will appear here.",
        "cred_ai.studio.copy_playbook_md": "Copy Playbook MD",
        "cred_ai.studio.copy_draft": "Copy Draft",
        "cred_ai.studio.copied_draft": "Copied",
        "cred_ai.studio.open_compose": "Open in Compose",
        "cred_ai.studio.footer_shield": "Raw secrets never leave your Mac or enter outbound drafts.",
        "cred_ai.studio.ai_off_banner": "AI is off — using safe zero-secret template. Enable AI in Settings for tailored notices.",

        "cred_ai.feedback.audit_copied": "Copied AI blast-radius playbook Markdown (%lld findings)",
        "cred_ai.feedback.dismissed_placeholders": "Dismissed %lld AI-flagged placeholder finding(s)",
        "cred_ai.feedback.no_placeholders": "No active AI-flagged placeholders to dismiss",
        "cred_ai.feedback.marked_rotated": "Marked finding %@ as Rotated",
        "cred_ai.feedback.playbook_copied": "Copied rotation playbook for %@",
        "cred_ai.feedback.draft_copied": "Copied zero-secret notice draft",
        "cred_ai.feedback.scrubbed_tokens": "Scrubbed suspicious token patterns from notice",
        "cred_ai.feedback.echo_blocked": "Blocked: scrub echoed tokens before exporting draft",

        "cred_ai.md.audit_title": "Plume Mail AI Credential Blast-Radius Audit",
        "cred_ai.md.shield_note": "Zero-Raw-Secret Shield active: %lld secret pattern(s) scrubbed prior to analysis.",
        "cred_ai.md.overall_risk": "Overall Exposure: %@",
        "cred_ai.md.summary_heading": "Executive Summary",
        "cred_ai.md.assessments_heading": "Per-Finding Blast Radius & Playbooks",
        "cred_ai.md.playbook_title": "Rotation Playbook: %@ (%@)",
        "cred_ai.md.blast_radius_label": "Blast Radius",
        "cred_ai.md.steps_label": "Rotation Steps",
        "cred_ai.md.audit_log_label": "Audit Log Inspection",
    ]

    public static let zhHansTable: [String: String] = [
        "cred_ai.header.button": "AI 风险鉴证",
        "cred_ai.header.button_help": "运行零明文 AI 影响面鉴证与误报分拣",
        "cred_ai.row.studio_button": "轮换与通报",
        "cred_ai.row.studio_help": "打开安全脱敏轮换清单与跨语言应急通报工作室",
        "cred_ai.row.blast_prefix": "影响面：",

        "cred_ai.risk.critical_exposure": "严重暴露",
        "cred_ai.risk.elevated_risk": "中高风险",
        "cred_ai.risk.mostly_noise": "多为误报/占位符",
        "cred_ai.risk.clean": "暂无活跃风险",

        "cred_ai.class.likely_live_credential": "疑似真实活密钥",
        "cred_ai.class.needs_verification": "待人工核验",
        "cred_ai.class.likely_placeholder": "疑似占位符/示例",

        "cred_ai.urgency.immediate_p0": "立即处置 P0",
        "cred_ai.urgency.urgent_24h": "24 小时内轮换",
        "cred_ai.urgency.standard_review": "常规复核",

        "cred_ai.filter.all": "全部鉴证项",
        "cred_ai.filter.p0_only": "仅看 P0 紧急",
        "cred_ai.filter.placeholders_only": "仅看占位符",

        "cred_ai.drawer.title": "AI 影响面鉴证与分拣",
        "cred_ai.drawer.zero_secret_pill": "零明文隔离盾 · 已脱敏 %lld 处",
        "cred_ai.drawer.badge_live": "实时 AI",
        "cred_ai.drawer.badge_demo": "演示模式",
        "cred_ai.drawer.badge_cached": "已缓存",
        "cred_ai.drawer.badge_heuristic": "本地启发式",
        "cred_ai.drawer.badge_ai_off": "AI 未开启",
        "cred_ai.drawer.loading": "正在基于脱敏元数据评估爆炸半径与误报概率…",
        "cred_ai.drawer.copy_md": "复制指南 MD",
        "cred_ai.drawer.refresh_help": "重新运行 AI 影响面鉴证",
        "cred_ai.drawer.collapse_help": "收起 AI 影响面鉴证",
        "cred_ai.drawer.stat_p0": "P0 紧急：%lld",
        "cred_ai.drawer.stat_review": "待核验：%lld",
        "cred_ai.drawer.stat_placeholder": "占位符：%lld",
        "cred_ai.drawer.dismiss_placeholders": "一键忽略 %lld 个占位符",
        "cred_ai.drawer.ai_off_title": "AI 鉴证处于本地启发式分拣模式",
        "cred_ai.drawer.ai_off_desc": "前往设置开启 AI 后，可获取跨上下文爆炸半径研判与平台专属轮换指南。",
        "cred_ai.drawer.open_settings": "AI 设置",
        "cred_ai.drawer.retry": "重试鉴证",
        "cred_ai.drawer.empty_prompt": "点击刷新即可评估爆炸半径并识别误报占位符。",

        "cred_ai.intent.sender_revoke_alert": "提醒发件方吊销",
        "cred_ai.intent.vendor_key_revocation": "厂商紧急吊销",
        "cred_ai.intent.secops_escalation": "上报安全团队",
        "cred_ai.intent.colleague_safe_channel_reminder": "合规渠道提醒",

        "cred_ai.intent.sender_revoke_alert.desc": "通知发件方邮件中存在明文凭据并建议立即轮换",
        "cred_ai.intent.vendor_key_revocation.desc": "向云/API 厂商工单请求紧急吊销密钥并核查调用日志",
        "cred_ai.intent.secops_escalation.desc": "将泄漏指纹与爆炸半径上报至内部 SecOps 安全团队",
        "cred_ai.intent.colleague_safe_channel_reminder.desc": "提醒同事轮换凭据并改用密钥库等安全渠道传输",

        "cred_ai.tone.urgent_direct": "紧急直接",
        "cred_ai.tone.professional_calm": "专业克制",
        "cred_ai.tone.formal_compliance": "正式合规",

        "cred_ai.studio.title": "安全轮换指南与跨语言通报工作室",
        "cred_ai.studio.subtitle": "%@ · %@ · 指纹:%@",
        "cred_ai.studio.close": "完成",
        "cred_ai.studio.playbook_heading": "厂商专属轮换核查清单",
        "cred_ai.studio.audit_log_hint": "日志核查指引：%@",
        "cred_ai.studio.mark_rotated": "标记为已轮换",
        "cred_ai.studio.already_rotated": "已标记轮换",
        "cred_ai.studio.notice_heading": "零密钥回显跨语言应急通报",
        "cred_ai.studio.language_label": "目标语言",
        "cred_ai.studio.recipient_label": "收件人",
        "cred_ai.studio.recipient_placeholder": "security@domain.com",
        "cred_ai.studio.note_placeholder": "可选补充说明（如工单号、轮换截止时间，切勿输入原始密钥）…",
        "cred_ai.studio.generate": "生成通报",
        "cred_ai.studio.regenerate": "重新生成",
        "cred_ai.studio.generating": "正在起草零密钥通报并校验回译…",
        "cred_ai.studio.subject_label": "邮件主题",
        "cred_ai.studio.body_label": "通报正文",
        "cred_ai.studio.echo_clean": "零密钥回显校验通过",
        "cred_ai.studio.echo_flagged": "回显风险：检测到 %lld 处疑似密钥片段",
        "cred_ai.studio.scrub_tokens": "一键擦除回显",
        "cred_ai.studio.echo_blocked_help": "请先一键擦除疑似密钥片段，再复制或转入写信",
        "cred_ai.studio.back_translation_title": "回译核验（%@）",
        "cred_ai.studio.verify_back_translation": "核验回译",
        "cred_ai.studio.verifying": "核验中…",
        "cred_ai.studio.back_translation_empty": "此处将显示回译对照文本，确保措辞准确无误。",
        "cred_ai.studio.copy_playbook_md": "复制轮换清单 MD",
        "cred_ai.studio.copy_draft": "复制通报草稿",
        "cred_ai.studio.copied_draft": "已复制",
        "cred_ai.studio.open_compose": "转入写信",
        "cred_ai.studio.footer_shield": "原始凭据绝不离开本地 Mac，也不会回显到外发邮件中。",
        "cred_ai.studio.ai_off_banner": "AI 未开启，当前使用零密钥安全模板；可在设置中开启 AI 定制通报。",

        "cred_ai.feedback.audit_copied": "已复制 AI 影响面鉴证与轮换指南（共 %lld 项）",
        "cred_ai.feedback.dismissed_placeholders": "已忽略 %lld 项 AI 标记的占位符记录",
        "cred_ai.feedback.no_placeholders": "当前没有可忽略的活跃占位符记录",
        "cred_ai.feedback.marked_rotated": "已将指纹 %@ 标记为已轮换",
        "cred_ai.feedback.playbook_copied": "已复制 %@ 的轮换操作清单",
        "cred_ai.feedback.draft_copied": "已复制零密钥应急通报草稿",
        "cred_ai.feedback.scrubbed_tokens": "已擦除通报草稿中的疑似凭据片段",
        "cred_ai.feedback.echo_blocked": "已拦截：请先擦除回显密钥再导出或发送",

        "cred_ai.md.audit_title": "Plume Mail AI 凭据泄漏影响面鉴证报告",
        "cred_ai.md.shield_note": "零明文隔离盾已启用：分析前已本地脱敏 %lld 处疑似凭据。",
        "cred_ai.md.overall_risk": "总体暴露等级：%@",
        "cred_ai.md.summary_heading": "安全研判摘要",
        "cred_ai.md.assessments_heading": "逐项爆炸半径与轮换指南",
        "cred_ai.md.playbook_title": "轮换操作指南：%@（%@）",
        "cred_ai.md.blast_radius_label": "爆炸半径",
        "cred_ai.md.steps_label": "轮换步骤",
        "cred_ai.md.audit_log_label": "审计日志核查",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        let locale = AppLanguage.from(code: localeCode) == .zhHans
            ? Locale(identifier: "zh-Hans")
            : Locale(identifier: "en_US_POSIX")
        return String(format: template, locale: locale, arguments: arguments)
    }
}
