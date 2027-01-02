import Foundation

/// 100% key-symmetric English and Simplified Chinese localization dictionary for
/// AI Outbox Failed-Delivery Bilingual Doctor, Safe-Retry Guard & Apology Studio.
public enum OutboxRecoveryAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Banner Safe-Retry
        "outbox_ai.banner.safe_retry_badge": "AI Safe-Retry (%lld)",
        "outbox_ai.banner.safe_retry_retrying": "Safe-Retrying…",
        "outbox_ai.banner.safe_retry_hint": "Skips auth, size & recipient blocks",
        "outbox_ai.banner.safe_retry_help": "Retry only transient failures (network/rate-limit/temporary server errors) and skip credential, size, or recipient blocks.",
        "outbox_ai.banner.safe_retry_toast": "Re-queued %lld safe transient item(s)",

        // Card Entry & Drawer
        "outbox_ai.card.doctor_button": "AI Doctor",
        "outbox_ai.card.doctor_button_help": "Open AI bilingual delivery diagnostics, safe-retry guard, and cross-language apology studio.",
        "outbox_ai.drawer.title": "AI Outbox Doctor",
        "outbox_ai.drawer.loading": "Translating protocol logs & verifying safety guard…",
        "outbox_ai.drawer.refresh": "Refresh",
        "outbox_ai.drawer.refresh_help": "Re-run AI diagnosis bypassing the 6-hour cache.",
        "outbox_ai.drawer.open_studio": "Open Recovery Studio",
        "outbox_ai.drawer.collapse": "Hide",
        "outbox_ai.drawer.ai_off_hint": "AI is currently disabled — showing deterministic local protocol diagnosis & credential guard.",
        "outbox_ai.drawer.source.live": "AI Live",
        "outbox_ai.drawer.source.cache": "6h Cache",
        "outbox_ai.drawer.source.demo": "Demo",
        "outbox_ai.drawer.source.local": "Local Guard",
        "outbox_ai.drawer.checklist_title": "Recommended Fix Plan",
        "outbox_ai.drawer.redacted_badge": "%lld secret(s) redacted",
        "outbox_ai.drawer.clean_log_badge": "Sanitized",
        "outbox_ai.drawer.fact_guard.passed": "Fact Guard · %lld attempt(s) · %lld recipient(s)",
        "outbox_ai.drawer.fact_guard.clamped": "Fact Guard · Guarded (%lld note)",
        "outbox_ai.drawer.protocol_gloss": "Protocol Translation",
        "outbox_ai.drawer.step_action.accounts": "Open Accounts",
        "outbox_ai.drawer.step_action.draft": "Restore Draft",
        "outbox_ai.drawer.step_action.retry": "Safe Retry",

        // Four-Tier Verdicts
        "outbox_ai.verdict.safe_immediate_retry.title": "Safe Immediate Retry",
        "outbox_ai.verdict.safe_immediate_retry.guidance": "Transient transport or throttling error — safe to retry without editing the draft.",
        "outbox_ai.verdict.fix_credentials_first.title": "Fix Credentials First",
        "outbox_ai.verdict.fix_credentials_first.guidance": "Authentication failed. Re-authorize this account in Settings → Accounts before retrying.",
        "outbox_ai.verdict.shrink_or_rewrite_first.title": "Shrink or Rewrite First",
        "outbox_ai.verdict.shrink_or_rewrite_first.guidance": "Payload or policy limit exceeded. Restore to Draft to trim attachments or revise wording.",
        "outbox_ai.verdict.verify_recipient_or_dns.title": "Verify Recipient or DNS",
        "outbox_ai.verdict.verify_recipient_or_dns.guidance": "Address rejection or SPF/DKIM/DMARC policy failure. Verify recipient addresses or escalate to IT.",

        // Tones
        "outbox_ai.tone.executive_concise.title": "Executive Concise",
        "outbox_ai.tone.executive_concise.subtitle": "Brief status & ETA",
        "outbox_ai.tone.warm_apology.title": "Warm Apology",
        "outbox_ai.tone.warm_apology.subtitle": "Polite delay note",
        "outbox_ai.tone.formal_partner.title": "Formal Partner",
        "outbox_ai.tone.formal_partner.subtitle": "Contract/vendor tone",

        // Studio Sheet
        "outbox_ai.studio.title": "AI Outbox Recovery & Bilingual Studio",
        "outbox_ai.studio.subtitle": "Sanitized root-cause forensics, safe-retry guard, 7-language apology & IT escalation",
        "outbox_ai.studio.close": "Close",
        "outbox_ai.studio.tab.diagnosis": "Root-Cause & Fix Plan",
        "outbox_ai.studio.tab.apology": "Bilingual Courtesy Note",
        "outbox_ai.studio.tab.ticket": "Sanitized IT Ticket",
        "outbox_ai.studio.diagnosis.verdict_section": "Safe-Retry Guard Verdict",
        "outbox_ai.studio.diagnosis.protocol_section": "Plain-Language & Protocol Translation",
        "outbox_ai.studio.diagnosis.sanitized_log": "Sanitized Error Excerpt",
        "outbox_ai.studio.diagnosis.checklist_section": "Ordered Troubleshooting Steps",
        "outbox_ai.studio.diagnosis.fact_notes": "Fact Guard Verification",
        "outbox_ai.studio.apology.language_label": "Recipient Language",
        "outbox_ai.studio.apology.tone_label": "Tone",
        "outbox_ai.studio.apology.note_label": "Extra Context (optional)",
        "outbox_ai.studio.apology.note_placeholder": "e.g. Sending contract PDF via portal in 15 mins",
        "outbox_ai.studio.apology.regenerate": "AI Draft",
        "outbox_ai.studio.apology.regenerating": "Drafting…",
        "outbox_ai.studio.apology.subject_label": "Subject",
        "outbox_ai.studio.apology.body_label": "Courtesy Message",
        "outbox_ai.studio.apology.back_translation_label": "Mother-Tongue Back-Translation Check",
        "outbox_ai.studio.apology.copy_body": "Copy Body",
        "outbox_ai.studio.apology.copy_all": "Copy Subject + Body",
        "outbox_ai.studio.apology.copied": "Copied",
        "outbox_ai.studio.apology.copied_toast": "Copied courtesy note to clipboard",
        "outbox_ai.studio.ticket.language_label": "Escalation Language",
        "outbox_ai.studio.ticket.translate_live": "AI Translate Ticket",
        "outbox_ai.studio.ticket.translating": "Translating…",
        "outbox_ai.studio.ticket.copy": "Copy Markdown Ticket",
        "outbox_ai.studio.ticket.copied": "Copied",
        "outbox_ai.studio.ticket.copied_toast": "Copied sanitized IT ticket to clipboard",
        "outbox_ai.studio.ticket.redaction_notice": "Tokens, OAuth credentials & Base64 secrets are automatically stripped before export.",
        "outbox_ai.studio.footer.safe_retry": "Retry Send Now",
        "outbox_ai.studio.footer.blocked_retry_hint": "Fix issue before retrying",
        "outbox_ai.studio.footer.restore_draft": "Restore to Draft",
        "outbox_ai.studio.footer.open_accounts": "Account Settings",
        "outbox_ai.studio.footer.open_ai_settings": "AI Settings",

        // Errors
        "outbox_ai.error.diagnosis_failed": "AI diagnosis unavailable (%@) — showing local protocol guard.",
        "outbox_ai.error.courtesy_failed": "AI draft fallback (%@) — showing verified template.",
    ]

    public static let zhHansTable: [String: String] = [
        // Banner Safe-Retry
        "outbox_ai.banner.safe_retry_badge": "AI 安全重发 (%lld)",
        "outbox_ai.banner.safe_retry_retrying": "安全重发中…",
        "outbox_ai.banner.safe_retry_hint": "自动跳过凭据、超限与拒收项",
        "outbox_ai.banner.safe_retry_help": "仅重试瞬时网络/限流/临时服务器失败，自动跳过认证过期、体积超限或地址拒收等必败项。",
        "outbox_ai.banner.safe_retry_toast": "已安全重发 %lld 封瞬时失败邮件",

        // Card Entry & Drawer
        "outbox_ai.card.doctor_button": "AI 排障医生",
        "outbox_ai.card.doctor_button_help": "展开 AI 双语协议诊断、安全重发护盾与跨语种致歉工作室。",
        "outbox_ai.drawer.title": "AI 发件排障医生",
        "outbox_ai.drawer.loading": "正在脱敏解析协议日志并校验安全护盾…",
        "outbox_ai.drawer.refresh": "重新诊断",
        "outbox_ai.drawer.refresh_help": "忽略 6 小时缓存并重新执行 AI 排障诊断。",
        "outbox_ai.drawer.open_studio": "打开排障工作室",
        "outbox_ai.drawer.collapse": "收起",
        "outbox_ai.drawer.ai_off_hint": "当前未开启 AI —— 已启用确定性本地协议解析与凭据脱敏护盾。",
        "outbox_ai.drawer.source.live": "AI 实时",
        "outbox_ai.drawer.source.cache": "6h 缓存",
        "outbox_ai.drawer.source.demo": "演示数据",
        "outbox_ai.drawer.source.local": "本地护盾",
        "outbox_ai.drawer.checklist_title": "有序排障清单",
        "outbox_ai.drawer.redacted_badge": "已脱敏 %lld 处凭据",
        "outbox_ai.drawer.clean_log_badge": "已脱敏",
        "outbox_ai.drawer.fact_guard.passed": "事实守卫 · %lld 次尝试 · %lld 位收件人",
        "outbox_ai.drawer.fact_guard.clamped": "事实守卫 · 已校准 (%lld 项)",
        "outbox_ai.drawer.protocol_gloss": "双语协议译文",
        "outbox_ai.drawer.step_action.accounts": "前往账号设置",
        "outbox_ai.drawer.step_action.draft": "恢复为草稿",
        "outbox_ai.drawer.step_action.retry": "安全重发",

        // Four-Tier Verdicts
        "outbox_ai.verdict.safe_immediate_retry.title": "可安全立即重发",
        "outbox_ai.verdict.safe_immediate_retry.guidance": "属于瞬时网络超时或临时限流，无需修改正文即可安全重发。",
        "outbox_ai.verdict.fix_credentials_first.title": "需先修复账号凭据",
        "outbox_ai.verdict.fix_credentials_first.guidance": "账号授权或令牌已失效，请先前往「设置 → 账号」重新授权后再重发。",
        "outbox_ai.verdict.shrink_or_rewrite_first.title": "需先瘦身或改写再发",
        "outbox_ai.verdict.shrink_or_rewrite_first.guidance": "邮件体积超限或触发内容策略，建议先「恢复为草稿」压缩附件或调整措辞。",
        "outbox_ai.verdict.verify_recipient_or_dns.title": "需核验收件地址或域名策略",
        "outbox_ai.verdict.verify_recipient_or_dns.guidance": "收件人拒收或 SPF/DKIM/DMARC 策略拦截，请核对邮箱地址或升级 IT 排查。",

        // Tones
        "outbox_ai.tone.executive_concise.title": "简明商务",
        "outbox_ai.tone.executive_concise.subtitle": "同步状态与预计送达",
        "outbox_ai.tone.warm_apology.title": "礼貌致歉",
        "outbox_ai.tone.warm_apology.subtitle": "温和说明投递延误",
        "outbox_ai.tone.formal_partner.title": "正式合作方",
        "outbox_ai.tone.formal_partner.subtitle": "合同/账单严谨口吻",

        // Studio Sheet
        "outbox_ai.studio.title": "AI 发件排障与跨语种致歉工作室",
        "outbox_ai.studio.subtitle": "脱敏根因诊断、安全重发护盾、7 语种含回译致歉信与 IT 工单导出",
        "outbox_ai.studio.close": "关闭",
        "outbox_ai.studio.tab.diagnosis": "根因诊断与修复",
        "outbox_ai.studio.tab.apology": "跨语种致歉与改道",
        "outbox_ai.studio.tab.ticket": "脱敏 IT 排障工单",
        "outbox_ai.studio.diagnosis.verdict_section": "安全重发护盾判定",
        "outbox_ai.studio.diagnosis.protocol_section": "通俗根因与协议双语译文",
        "outbox_ai.studio.diagnosis.sanitized_log": "已脱敏错误摘录",
        "outbox_ai.studio.diagnosis.checklist_section": "有序排查与修复步骤",
        "outbox_ai.studio.diagnosis.fact_notes": "协议事实守卫核验",
        "outbox_ai.studio.apology.language_label": "收件人语种",
        "outbox_ai.studio.apology.tone_label": "沟通语气",
        "outbox_ai.studio.apology.note_label": "补充说明（可选）",
        "outbox_ai.studio.apology.note_placeholder": "例如：15 分钟后改用共享链接补发合同附件",
        "outbox_ai.studio.apology.regenerate": "AI 重拟致歉信",
        "outbox_ai.studio.apology.regenerating": "生成中…",
        "outbox_ai.studio.apology.subject_label": "建议主题",
        "outbox_ai.studio.apology.body_label": "致歉与改道说明正文",
        "outbox_ai.studio.apology.back_translation_label": "母语回译核验（语气与事实保真）",
        "outbox_ai.studio.apology.copy_body": "复制正文",
        "outbox_ai.studio.apology.copy_all": "复制主题与正文",
        "outbox_ai.studio.apology.copied": "已复制",
        "outbox_ai.studio.apology.copied_toast": "已复制致歉说明到剪贴板",
        "outbox_ai.studio.ticket.language_label": "工单语种",
        "outbox_ai.studio.ticket.translate_live": "AI 实时翻译工单",
        "outbox_ai.studio.ticket.translating": "翻译中…",
        "outbox_ai.studio.ticket.copy": "复制 Markdown 工单",
        "outbox_ai.studio.ticket.copied": "已复制",
        "outbox_ai.studio.ticket.copied_toast": "已复制脱敏 IT 排障工单",
        "outbox_ai.studio.ticket.redaction_notice": "导出前已自动清除 Bearer Token、OAuth 凭据与长 Base64 密钥。",
        "outbox_ai.studio.footer.safe_retry": "立即安全重发",
        "outbox_ai.studio.footer.blocked_retry_hint": "请先处理阻塞项再重发",
        "outbox_ai.studio.footer.restore_draft": "恢复为草稿",
        "outbox_ai.studio.footer.open_accounts": "账号授权设置",
        "outbox_ai.studio.footer.open_ai_settings": "AI 设置",

        // Errors
        "outbox_ai.error.diagnosis_failed": "AI 诊断暂不可用（%@）—— 已切换本地协议护盾。",
        "outbox_ai.error.courtesy_failed": "AI 生成回退（%@）—— 已提供核验模板。",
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
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
