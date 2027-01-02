import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the AI Mailbox Security & Domain Trust Posture Strategist and Bilingual IT/Vendor Compliance Studio.
public enum SecurityPostureAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "posture_ai.drawer.section_title": "AI Security Posture Strategist",
        "posture_ai.drawer.section_footer": "Cross-correlates inbox authentication findings, blocked trackers, and domain trust rules without exposing private policy notes.",
        "posture_ai.drawer.title": "AI Domain Trust & Posture Strategist",
        "posture_ai.drawer.bilingual_toggle": "Bilingual",
        "posture_ai.drawer.bilingual_help": "Show companion English/Chinese executive posture summary",
        "posture_ai.drawer.refresh": "Refresh",
        "posture_ai.drawer.refresh_help": "Bypass cache and re-evaluate mailbox posture with AI",
        "posture_ai.drawer.studio_button": "Compliance Studio",
        "posture_ai.drawer.studio_help": "Open Bilingual IT Escalation, Vendor DMARC Fix & Compliance Attestation Studio",
        "posture_ai.drawer.collapse_help": "Collapse AI posture strategist",
        "posture_ai.drawer.expand_help": "Expand AI posture strategist",
        "posture_ai.drawer.loading": "Correlating audit findings, tracker telemetry, and domain trust policies…",
        "posture_ai.drawer.empty": "Run an AI posture analysis to spot trust-rule contradictions and generate one-click hardening actions.",
        "posture_ai.drawer.analyze_now": "Analyze Posture",

        "posture_ai.drawer.badge_live": "Live AI",
        "posture_ai.drawer.badge_demo": "Demo Sample",
        "posture_ai.drawer.badge_cached": "Cached",
        "posture_ai.drawer.badge_heuristic": "Local Analyzer",
        "posture_ai.drawer.badge_ai_off": "AI Off · Local",

        "posture_ai.drawer.ai_off_title": "Cloud AI is disabled — showing deterministic local posture analysis",
        "posture_ai.drawer.ai_off_desc": "Enable AI in Settings → AI for narrative bilingual posture synthesis and custom cross-language drafts.",
        "posture_ai.drawer.open_settings": "AI Settings",

        "posture_ai.drawer.conflicts_title": "Policy Contradictions (%lld)",
        "posture_ai.drawer.conflict_badge": "Trusted vs. %lld alert(s)",
        "posture_ai.drawer.conflict_downgrade": "Mark Suspicious",
        "posture_ai.drawer.conflict_block": "Block Domain",

        "posture_ai.drawer.recs_title": "Recommended Domain Hardening (%lld)",
        "posture_ai.drawer.apply_all_blocks": "Apply All Recommended Blocks (%lld)",
        "posture_ai.drawer.applied_badge": "Applied",
        "posture_ai.drawer.draft_notice": "Notice",
        "posture_ai.drawer.draft_notice_help": "Open Compliance Studio for %@",
        "posture_ai.drawer.findings_count": "%lld finding(s)",

        "posture_ai.drawer.glossary_title": "Plain-Language Risk Glossary",

        "posture_ai.urgency.critical": "Critical Action",
        "posture_ai.urgency.elevated": "Elevated Risk",
        "posture_ai.urgency.steady": "Posture Steady",

        "posture_ai.action.block": "Block",
        "posture_ai.action.mark_suspicious": "Mark Suspicious",
        "posture_ai.action.trust": "Trust",

        "posture_ai.intent.vendor_auth_fix_request": "Vendor SPF/DKIM/DMARC Fix",
        "posture_ai.intent.vendor_auth_fix_request.desc": "Ask an external vendor or partner to fix failing mail authentication records.",
        "posture_ai.intent.it_security_incident_brief": "IT Security Incident Brief",
        "posture_ai.intent.it_security_incident_brief.desc": "Escalate spoofed, punycode, or high-risk sender domains to IT/SOC.",
        "posture_ai.intent.executive_compliance_attestation": "Executive Compliance Attestation",
        "posture_ai.intent.executive_compliance_attestation.desc": "Summarize mailbox privacy controls and tracker shielding for leadership or audits.",

        "posture_ai.tone.formal": "Formal",
        "posture_ai.tone.urgent": "Urgent",
        "posture_ai.tone.collaborative": "Collaborative",

        "posture_ai.studio.title": "Bilingual IT & Vendor Compliance Studio",
        "posture_ai.studio.subtitle": "Draft verified 7-language vendor DMARC requests, IT escalations, and compliance attestations",
        "posture_ai.studio.close": "Close",
        "posture_ai.studio.intent_label": "Communication Intent",
        "posture_ai.studio.tone_label": "Tone",
        "posture_ai.studio.domain_label": "Target Domain",
        "posture_ai.studio.domain_all": "All Flagged Domains",
        "posture_ai.studio.language_label": "Output Language",
        "posture_ai.studio.recipient_label": "Recipient",
        "posture_ai.studio.recipient_placeholder": "security@domain.com",
        "posture_ai.studio.context_label": "Extra Context (Public Only)",
        "posture_ai.studio.context_placeholder": "Optional non-sensitive ticket ID or deadline…",
        "posture_ai.studio.generate": "Generate Draft",
        "posture_ai.studio.regenerate": "Regenerate",
        "posture_ai.studio.generating": "Drafting compliance notice…",

        "posture_ai.studio.draft_heading": "Outbound Notice Draft",
        "posture_ai.studio.subject_label": "Subject",
        "posture_ai.studio.body_label": "Message Body",
        "posture_ai.studio.back_heading": "Live Back-Translation Verification",
        "posture_ai.studio.back_refresh": "Verify Back-Translation",
        "posture_ai.studio.back_loading": "Verifying meaning in your UI language…",
        "posture_ai.studio.back_same_lang": "Draft language matches your UI language (%@). No translation hop needed.",
        "posture_ai.studio.back_empty": "Generate a draft to verify meaning back into your UI language.",

        "posture_ai.guard.title": "Zero-Leak Domain & Fact Guard",
        "posture_ai.guard.clean": "Verified · %lld/%lld facts preserved · 0 private notes leaked",
        "posture_ai.guard.facts_missing": "Missing factual citation (%lld/%lld preserved)",
        "posture_ai.guard.leak_warning": "Private policy note leak detected (%lld match)",
        "posture_ai.guard.scrub_leaks": "Scrub Leaked Notes",
        "posture_ai.guard.fact_domain": "Domain",
        "posture_ai.guard.fact_score": "Audit Grade/Score",
        "posture_ai.guard.fact_findings": "Finding Count",
        "posture_ai.guard.private_note_zero": "Zero Private Note Leak",

        "posture_ai.studio.copy_bilingual": "Copy Bilingual Report",
        "posture_ai.studio.copied": "Copied",
        "posture_ai.studio.open_compose": "Open in Compose",
        "posture_ai.studio.ai_off_banner": "AI is off — generated from deterministic compliance templates. Enable AI for custom phrasing.",
    ]

    public static let zhHansTable: [String: String] = [
        "posture_ai.drawer.section_title": "AI 邮箱安全态势与域名信任策略师",
        "posture_ai.drawer.section_footer": "交叉比对收件箱认证异常、追踪器拦截统计与域名信任规则；绝不将本地私有备注外泄至外部草稿。",
        "posture_ai.drawer.title": "AI 域名信任与安全态势策略师",
        "posture_ai.drawer.bilingual_toggle": "双语对照",
        "posture_ai.drawer.bilingual_help": "显示中英双语安全态势摘要",
        "posture_ai.drawer.refresh": "重新分析",
        "posture_ai.drawer.refresh_help": "跳过缓存并调用 AI 重新评估邮箱整体态势",
        "posture_ai.drawer.studio_button": "合规沟通工作室",
        "posture_ai.drawer.studio_help": "打开双语 IT 升级上报、供应商 DMARC 修复与合规声明工作室",
        "posture_ai.drawer.collapse_help": "收起 AI 安全态势策略师",
        "posture_ai.drawer.expand_help": "展开 AI 安全态势策略师",
        "posture_ai.drawer.loading": "正在交叉比对邮件认证异常、追踪拦截与域名信任规则…",
        "posture_ai.drawer.empty": "运行 AI 安全态势分析，自动发现信任规则冲突并生成一键域名加固建议。",
        "posture_ai.drawer.analyze_now": "立即分析态势",

        "posture_ai.drawer.badge_live": "AI 实时分析",
        "posture_ai.drawer.badge_demo": "演示态势",
        "posture_ai.drawer.badge_cached": "已缓存",
        "posture_ai.drawer.badge_heuristic": "本地规则分析",
        "posture_ai.drawer.badge_ai_off": "未开 AI · 本地",

        "posture_ai.drawer.ai_off_title": "云端 AI 未开启 — 当前展示本地确定性态势分析",
        "posture_ai.drawer.ai_off_desc": "前往「设置 → AI」启用后，可生成双语态势深度总结与 7 语种定制化沟通草稿。",
        "posture_ai.drawer.open_settings": "AI 设置",

        "posture_ai.drawer.conflicts_title": "策略冲突预警 (%lld)",
        "posture_ai.drawer.conflict_badge": "已设为信任 · 触发 %lld 条告警",
        "posture_ai.drawer.conflict_downgrade": "降级为可疑",
        "posture_ai.drawer.conflict_block": "立即拉黑",

        "posture_ai.drawer.recs_title": "域名信任加固建议 (%lld)",
        "posture_ai.drawer.apply_all_blocks": "一键拉黑全部建议域名 (%lld)",
        "posture_ai.drawer.applied_badge": "已生效",
        "posture_ai.drawer.draft_notice": "拟发通知",
        "posture_ai.drawer.draft_notice_help": "在合规工作室针对 %@ 起草通知",
        "posture_ai.drawer.findings_count": "%lld 条异常",

        "posture_ai.drawer.glossary_title": "技术风险人话词典",

        "posture_ai.urgency.critical": "需立即处置",
        "posture_ai.urgency.elevated": "中度风险",
        "posture_ai.urgency.steady": "态势稳健",

        "posture_ai.action.block": "拉黑拦截",
        "posture_ai.action.mark_suspicious": "标记可疑",
        "posture_ai.action.trust": "设为信任",

        "posture_ai.intent.vendor_auth_fix_request": "供应商 SPF/DKIM/DMARC 修复请求",
        "posture_ai.intent.vendor_auth_fix_request.desc": "致信外部合作伙伴或供应商，要求修复失败的发件认证记录。",
        "posture_ai.intent.it_security_incident_brief": "IT 安全事件升级简报",
        "posture_ai.intent.it_security_incident_brief.desc": "向企业 IT / 安全团队上报仿冒、Punycode 或高危发件域名。",
        "posture_ai.intent.executive_compliance_attestation": "管理层 / 审计合规声明",
        "posture_ai.intent.executive_compliance_attestation.desc": "汇总本地邮箱零追踪防护与域名策略执行情况，用于合规审计。",

        "posture_ai.tone.formal": "正式严谨",
        "posture_ai.tone.urgent": "紧急督办",
        "posture_ai.tone.collaborative": "友好协作",

        "posture_ai.studio.title": "双语 IT / 供应商合规沟通工作室",
        "posture_ai.studio.subtitle": "生成经事实核验的 7 语种供应商 DMARC 修复函、IT 安全简报与合规声明",
        "posture_ai.studio.close": "关闭",
        "posture_ai.studio.intent_label": "沟通场景",
        "posture_ai.studio.tone_label": "语气风格",
        "posture_ai.studio.domain_label": "目标域名",
        "posture_ai.studio.domain_all": "全部告警域名",
        "posture_ai.studio.language_label": "目标语种",
        "posture_ai.studio.recipient_label": "收件人",
        "posture_ai.studio.recipient_placeholder": "security@domain.com",
        "posture_ai.studio.context_label": "补充公开背景",
        "posture_ai.studio.context_placeholder": "可选：非涉密工单号或期望修复截止时间…",
        "posture_ai.studio.generate": "生成草稿",
        "posture_ai.studio.regenerate": "重新生成",
        "posture_ai.studio.generating": "正在生成跨语言合规通知…",

        "posture_ai.studio.draft_heading": "外发通知草稿（可编辑）",
        "posture_ai.studio.subject_label": "邮件主题",
        "posture_ai.studio.body_label": "邮件正文",
        "posture_ai.studio.back_heading": "实时回译语义核验",
        "posture_ai.studio.back_refresh": "刷新回译核验",
        "posture_ai.studio.back_loading": "正在将外发草稿回译为当前界面语言…",
        "posture_ai.studio.back_same_lang": "当前草稿语种与界面语言（%@）一致，无需额外回译。",
        "posture_ai.studio.back_empty": "生成草稿后，此处将显示回译语义核验结果。",

        "posture_ai.guard.title": "零泄露与域名事实守卫",
        "posture_ai.guard.clean": "校验通过 · 已保留 %lld/%lld 项事实 · 0 条私有备注泄露",
        "posture_ai.guard.facts_missing": "缺少关键事实引用（已保留 %lld/%lld 项）",
        "posture_ai.guard.leak_warning": "检测到本地私有备注泄露（%lld 处匹配）",
        "posture_ai.guard.scrub_leaks": "一键脱敏清理",
        "posture_ai.guard.fact_domain": "目标域名",
        "posture_ai.guard.fact_score": "审计评级/得分",
        "posture_ai.guard.fact_findings": "异常计数",
        "posture_ai.guard.private_note_zero": "私有备注零泄露",

        "posture_ai.studio.copy_bilingual": "复制双语合规报告",
        "posture_ai.studio.copied": "已复制",
        "posture_ai.studio.open_compose": "在写信窗口打开",
        "posture_ai.studio.ai_off_banner": "未开启云端 AI — 当前使用确定性合规模板生成；开启 AI 可获定制措辞。",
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
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
