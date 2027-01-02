import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for the
/// AI Bounce/NDR Bilingual Forensics & Recovery Studio (`bounce_ai.*`).
public enum BounceAiForensicsL10n: Sendable {
    public static let enTable: [String: String] = [
        // Audience
        "bounce_ai.audience.plain_language_user": "Plain Language",
        "bounce_ai.audience.mail_admin_dns": "Mail Admin & DNS",

        // Root-Cause Owners
        "bounce_ai.owner.recipient_invalid": "Recipient Address Invalid",
        "bounce_ai.owner.recipient_quota": "Recipient Mailbox Full",
        "bounce_ai.owner.sender_auth_dmarc": "Sender Auth / DMARC",
        "bounce_ai.owner.sender_reputation_blocklist": "Sender Reputation / Blocklist",
        "bounce_ai.owner.message_size_or_attachment": "Message Size / Attachment",
        "bounce_ai.owner.transient_greylist_server": "Remote Greylist / Transient",

        // Retryability Verdicts
        "bounce_ai.verdict.do_not_retry_suppress": "Do Not Retry · Suppress",
        "bounce_ai.verdict.retry_after_delay": "Safe to Retry Later",
        "bounce_ai.verdict.fix_dns_then_retry": "Fix DNS / Auth First",
        "bounce_ai.verdict.verify_address_and_resend": "Verify & Resend",

        // Outreach Intents
        "bounce_ai.intent.recipient_verify_alternate": "Verify Address",
        "bounce_ai.intent.recipient_verify_alternate.desc": "Ask a colleague or alternate contact to confirm the recipient's active email address",
        "bounce_ai.intent.postmaster_dns_escalation": "IT / DNS Escalation",
        "bounce_ai.intent.postmaster_dns_escalation.desc": "Escalate SPF, DKIM, DMARC, or blocklist diagnostics to IT / Postmaster",
        "bounce_ai.intent.resend_reduced_size": "Resend Lighter",
        "bounce_ai.intent.resend_reduced_size.desc": "Follow up with a compressed attachment or cloud link when quota or size is exceeded",
        "bounce_ai.intent.internal_ops_incident_summary": "Ops Incident Brief",
        "bounce_ai.intent.internal_ops_incident_summary.desc": "Share a bilingual delivery incident summary with your team or operations channel",

        // Header & Card Entrypoints
        "bounce_ai.card.decode_button": "AI Forensic Decode",
        "bounce_ai.card.hide_decode": "Hide AI Forensics",
        "bounce_ai.card.outreach_button": "AI Recovery Draft",
        "bounce_ai.sheet.header_button": "AI Forensics",
        "bounce_ai.sheet.header_button_help": "Open AI Bounce/NDR bilingual forensic decoder and recovery escalation studio",

        // Drawer
        "bounce_ai.drawer.title": "AI Bounce Forensic Decoder",
        "bounce_ai.drawer.badge_cached": "Cached",
        "bounce_ai.drawer.badge_demo": "Demo",
        "bounce_ai.drawer.badge_live": "Live AI",
        "bounce_ai.drawer.badge_heuristic": "Local Heuristic",
        "bounce_ai.drawer.copy_markdown": "Copy MD",
        "bounce_ai.drawer.refresh": "Refresh",
        "bounce_ai.drawer.analyze": "Decode",
        "bounce_ai.drawer.collapse": "Collapse",
        "bounce_ai.drawer.loading": "Decoding SMTP / RFC 3463 diagnostics and building remediation steps…",
        "bounce_ai.drawer.empty": "Select a bounce item or click Decode for bilingual root-cause forensics.",
        "bounce_ai.drawer.disabled_title": "AI is running in local RFC 3463 heuristic mode",
        "bounce_ai.drawer.disabled_body": "Enable AI in Settings for live cross-language diagnostic translation and tailored remediation.",
        "bounce_ai.drawer.open_settings": "AI Settings",
        "bounce_ai.drawer.bilingual_counterpart": "Bilingual Counterpart",
        "bounce_ai.drawer.typo_suggestion_label": "Possible address typo detected:",
        "bounce_ai.drawer.copy_typo": "Copy Fix",
        "bounce_ai.drawer.batch_pattern_title": "Cross-Mailbox Pattern",
        "bounce_ai.drawer.steps_heading": "Recommended Recovery Checklist",
        "bounce_ai.drawer.copy_command": "Copy",
        "bounce_ai.drawer.cta_outreach": "Draft Bilingual Outreach / Escalation",
        "bounce_ai.drawer.item_selector": "Inspecting:",
        "bounce_ai.drawer.toast_copied_cmd": "Copied command / snippet",
        "bounce_ai.drawer.toast_copied_typo": "Copied suggested address: %@",
        "bounce_ai.drawer.toast_copied_md": "Copied AI forensic report Markdown",

        // Outreach & Escalation Studio Sheet
        "bounce_ai.studio.title": "AI Bilingual Recovery & Escalation Studio",
        "bounce_ai.studio.subtitle": "Draft cross-language IT escalations or alternate outreach with SMTP fact protection",
        "bounce_ai.studio.close": "Done",
        "bounce_ai.studio.intent_label": "Mode",
        "bounce_ai.studio.language_label": "Target Language",
        "bounce_ai.studio.regenerate": "Regenerate",
        "bounce_ai.studio.to_label": "To",
        "bounce_ai.studio.to_placeholder": "postmaster@domain.com or alternate contact",
        "bounce_ai.studio.note_label": "Context Note",
        "bounce_ai.studio.note_placeholder": "Optional detail (e.g., ticket ID, cloud link URL, or alternate colleague)…",
        "bounce_ai.studio.subject_label": "Subject",
        "bounce_ai.studio.body_label": "Editable Recovery Draft",
        "bounce_ai.studio.generating": "Drafting bilingual recovery message and verifying SMTP facts…",
        "bounce_ai.studio.back_translation_title": "Mother-Tongue Back-Translation (%@)",
        "bounce_ai.studio.back_translation_verify": "Re-verify",
        "bounce_ai.studio.back_translation_loading": "Verifying meaning in your UI language…",
        "bounce_ai.studio.back_translation_empty": "Back-translation preview will appear here after drafting.",
        "bounce_ai.studio.fact_guard_all_ok": "SMTP & Recipient Fact Guard: %lld/%lld tokens intact",
        "bounce_ai.studio.fact_guard_missing": "Fact Guard: %lld forensic token(s) missing",
        "bounce_ai.studio.fact_guard_none": "No mandatory SMTP/MTA tokens required for this message",
        "bounce_ai.studio.insert_missing": "Insert Missing Tokens",
        "bounce_ai.studio.missing_tokens_prefix": "Missing:",
        "bounce_ai.studio.include_appendix": "Include bilingual reference appendix",
        "bounce_ai.studio.copy_draft": "Copy Draft",
        "bounce_ai.studio.copied_draft": "Copied",
        "bounce_ai.studio.open_compose": "Open in Compose",
        "bounce_ai.studio.demo_badge": "Demo Fixture",
        "bounce_ai.studio.live_badge": "Live AI",
        "bounce_ai.studio.heuristic_badge": "Local Template",
        "bounce_ai.studio.toast_compose_ready": "Recovery draft pre-filled in Compose",
        "bounce_ai.studio.toast_copied_draft": "Copied recovery draft to clipboard",
        "bounce_ai.studio.toast_inserted_tokens": "Inserted missing SMTP/recipient forensic tokens",

        // Markdown Export
        "bounce_ai.md.title": "Plume Mail AI Bounce/NDR Forensic Report",
        "bounce_ai.md.recipient": "Failed Recipient",
        "bounce_ai.md.status": "SMTP / DSN Code",
        "bounce_ai.md.mta": "Remote MTA",
        "bounce_ai.md.owner": "Root-Cause Owner",
        "bounce_ai.md.verdict": "Retry Verdict",
        "bounce_ai.md.explanation": "Diagnosis",
        "bounce_ai.md.steps": "Recovery Checklist",
        "bounce_ai.md.pattern": "Cross-Mailbox Pattern",
    ]

    public static let zhHansTable: [String: String] = [
        // Audience
        "bounce_ai.audience.plain_language_user": "通俗解读",
        "bounce_ai.audience.mail_admin_dns": "邮件运维与 DNS",

        // Root-Cause Owners
        "bounce_ai.owner.recipient_invalid": "收件人地址无效",
        "bounce_ai.owner.recipient_quota": "收件方邮箱已满",
        "bounce_ai.owner.sender_auth_dmarc": "发件方认证 / DMARC",
        "bounce_ai.owner.sender_reputation_blocklist": "发件信誉 / 黑名单拦截",
        "bounce_ai.owner.message_size_or_attachment": "邮件体积或附件超限",
        "bounce_ai.owner.transient_greylist_server": "远端灰名单 / 临时拥塞",

        // Retryability Verdicts
        "bounce_ai.verdict.do_not_retry_suppress": "切勿重发 · 建议静默",
        "bounce_ai.verdict.retry_after_delay": "稍后可安全重试",
        "bounce_ai.verdict.fix_dns_then_retry": "先修 DNS 认证再重发",
        "bounce_ai.verdict.verify_address_and_resend": "核实或精简后重发",

        // Outreach Intents
        "bounce_ai.intent.recipient_verify_alternate": "核实新地址",
        "bounce_ai.intent.recipient_verify_alternate.desc": "联系同事或备用渠道确认收件人当前有效邮箱地址",
        "bounce_ai.intent.postmaster_dns_escalation": "IT / DNS 升级工单",
        "bounce_ai.intent.postmaster_dns_escalation.desc": "向 IT 或 Postmaster 升级 SPF、DKIM、DMARC 或拦截排障",
        "bounce_ai.intent.resend_reduced_size": "精简重发通知",
        "bounce_ai.intent.resend_reduced_size.desc": "邮箱满或体积超限时，改用压缩包或云盘外链重发",
        "bounce_ai.intent.internal_ops_incident_summary": "团队同步简报",
        "bounce_ai.intent.internal_ops_incident_summary.desc": "生成双语退信事故简报，同步给团队或运营频道",

        // Header & Card Entrypoints
        "bounce_ai.card.decode_button": "AI 退信解码",
        "bounce_ai.card.hide_decode": "收起 AI 解码",
        "bounce_ai.card.outreach_button": "AI 恢复草稿",
        "bounce_ai.sheet.header_button": "AI 法证解码",
        "bounce_ai.sheet.header_button_help": "打开 AI 退信/NDR 双语法证解码与跨语言恢复升级工作室",

        // Drawer
        "bounce_ai.drawer.title": "AI 退信双语法证解码器",
        "bounce_ai.drawer.badge_cached": "已缓存",
        "bounce_ai.drawer.badge_demo": "演示模式",
        "bounce_ai.drawer.badge_live": "实时 AI",
        "bounce_ai.drawer.badge_heuristic": "本地启发式",
        "bounce_ai.drawer.copy_markdown": "复制 MD",
        "bounce_ai.drawer.refresh": "刷新解码",
        "bounce_ai.drawer.analyze": "开始解码",
        "bounce_ai.drawer.collapse": "收起",
        "bounce_ai.drawer.loading": "正在解码 SMTP / RFC 3463 退信日志并生成排查步骤…",
        "bounce_ai.drawer.empty": "选择一条退信记录或点击“开始解码”，生成双语根因研判。",
        "bounce_ai.drawer.disabled_title": "当前以本地 RFC 3463 启发式模式运行",
        "bounce_ai.drawer.disabled_body": "前往设置开启 AI 后，可获取跨语言退信原文翻译与定制排障建议。",
        "bounce_ai.drawer.open_settings": "AI 设置",
        "bounce_ai.drawer.bilingual_counterpart": "双语对照摘要",
        "bounce_ai.drawer.typo_suggestion_label": "检测到疑似域名拼写错误：",
        "bounce_ai.drawer.copy_typo": "复制修正地址",
        "bounce_ai.drawer.batch_pattern_title": "跨邮箱批模式洞察",
        "bounce_ai.drawer.steps_heading": "推荐恢复核查清单",
        "bounce_ai.drawer.copy_command": "复制",
        "bounce_ai.drawer.cta_outreach": "起草跨语言沟通 / 升级工单",
        "bounce_ai.drawer.item_selector": "正在分析：",
        "bounce_ai.drawer.toast_copied_cmd": "已复制命令或片段",
        "bounce_ai.drawer.toast_copied_typo": "已复制建议地址：%@",
        "bounce_ai.drawer.toast_copied_md": "已复制 AI 退信法证 Markdown 报告",

        // Outreach & Escalation Studio Sheet
        "bounce_ai.studio.title": "AI 跨语言恢复沟通与 IT 升级工作室",
        "bounce_ai.studio.subtitle": "起草带 SMTP 原码防丢失校验的 IT 升级工单或备用渠道确认信",
        "bounce_ai.studio.close": "完成",
        "bounce_ai.studio.intent_label": "场景",
        "bounce_ai.studio.language_label": "目标语言",
        "bounce_ai.studio.regenerate": "重新生成",
        "bounce_ai.studio.to_label": "收件人",
        "bounce_ai.studio.to_placeholder": "postmaster@domain.com 或备用联系人",
        "bounce_ai.studio.note_label": "补充说明",
        "bounce_ai.studio.note_placeholder": "可选补充（如工单号、云盘外链或同事姓名）…",
        "bounce_ai.studio.subject_label": "邮件主题",
        "bounce_ai.studio.body_label": "可编辑恢复草稿",
        "bounce_ai.studio.generating": "正在生成跨语言恢复草稿并校验 SMTP 关键凭据…",
        "bounce_ai.studio.back_translation_title": "母语回译核验（%@）",
        "bounce_ai.studio.back_translation_verify": "重新核验",
        "bounce_ai.studio.back_translation_loading": "正在将草稿回译为您的界面语言以便核对…",
        "bounce_ai.studio.back_translation_empty": "生成草稿后，此处将显示母语回译对照。",
        "bounce_ai.studio.fact_guard_all_ok": "SMTP 与收件人事实守卫：%lld/%lld 项关键标识完整保留",
        "bounce_ai.studio.fact_guard_missing": "事实守卫告警：缺失 %lld 项关键退信标识",
        "bounce_ai.studio.fact_guard_none": "该退信无需强制校验的 SMTP/MTA 标识",
        "bounce_ai.studio.insert_missing": "一键补全缺失标识",
        "bounce_ai.studio.missing_tokens_prefix": "缺失项：",
        "bounce_ai.studio.include_appendix": "附带双语诊断参考附录",
        "bounce_ai.studio.copy_draft": "复制草稿",
        "bounce_ai.studio.copied_draft": "已复制",
        "bounce_ai.studio.open_compose": "转入写信",
        "bounce_ai.studio.demo_badge": "演示模板",
        "bounce_ai.studio.live_badge": "实时 AI",
        "bounce_ai.studio.heuristic_badge": "本地模板",
        "bounce_ai.studio.toast_compose_ready": "恢复草稿已预填至写信窗口",
        "bounce_ai.studio.toast_copied_draft": "已复制恢复草稿到剪贴板",
        "bounce_ai.studio.toast_inserted_tokens": "已自动补全缺失的 SMTP 与收件人标识",

        // Markdown Export
        "bounce_ai.md.title": "Plume Mail AI 退信/NDR 双语法证报告",
        "bounce_ai.md.recipient": "退信收件人",
        "bounce_ai.md.status": "SMTP / DSN 状态码",
        "bounce_ai.md.mta": "远端 MTA 服务器",
        "bounce_ai.md.owner": "根因归属",
        "bounce_ai.md.verdict": "重发判定",
        "bounce_ai.md.explanation": "法证解读",
        "bounce_ai.md.steps": "恢复核查步骤",
        "bounce_ai.md.pattern": "跨邮箱批模式洞察",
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
