import Foundation
import PlumeModels

/// Self-contained EN / ZH-Hans localization table for Accounts Health & Multi-Provider Auth AI Troubleshooter Studio.
public enum AccountHealthAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Card & Drawer
        "acct_health_ai.card.title": "AI ACCOUNT HEALTH & AUTH TROUBLESHOOTER",
        "acct_health_ai.drawer.score_pill": "Health %lld/100",
        "acct_health_ai.drawer.healthy_count": "%lld Healthy",
        "acct_health_ai.drawer.attention_count": "%lld Attention",
        "acct_health_ai.drawer.all_clear": "All %lld account(s) passing auth hygiene checks",
        "acct_health_ai.drawer.top_finding": "Top Check",
        "acct_health_ai.drawer.run_audit": "AI Audit",
        "acct_health_ai.drawer.open_studio": "Troubleshooter Studio",
        "acct_health_ai.drawer.chip.audit": "Auth Audit",
        "acct_health_ai.drawer.chip.decode_error": "Decode Error",
        "acct_health_ai.drawer.chip.it_ticket": "IT Ticket",
        "acct_health_ai.drawer.auditing": "Auditing multi-provider auth posture…",

        // Source & Severity
        "acct_health_ai.source.ai": "Live AI",
        "acct_health_ai.source.local": "Local Analyzer",
        "acct_health_ai.source.demo": "Demo",
        "acct_health_ai.severity.healthy": "Healthy",
        "acct_health_ai.severity.advisory": "Advisory",
        "acct_health_ai.severity.warning": "Warning",
        "acct_health_ai.severity.critical": "Critical",

        // Presets
        "acct_health_ai.preset.imap_auth_failed": "AUTHENTICATIONFAILED",
        "acct_health_ai.preset.oauth_token_expired": "XOAUTH2 Expired",
        "acct_health_ai.preset.graph_admin_consent": "AADSTS65001",
        "acct_health_ai.preset.qq_auth_code_invalid": "QQ/163 授权码失效",
        "acct_health_ai.preset.starttls_port_mismatch": "STARTTLS / Port",
        "acct_health_ai.preset.proxy_timeout": "Proxy Timeout",

        // Studio Shell
        "acct_health_ai.studio.title": "Accounts Health & Auth AI Troubleshooter Studio",
        "acct_health_ai.studio.subtitle": "Audit OAuth/IMAP/Graph/JMAP posture, decode cryptic auth errors, and draft zero-secret IT tickets",
        "acct_health_ai.studio.close": "Done",
        "acct_health_ai.studio.tab.audit": "Auth & Posture Audit",
        "acct_health_ai.studio.tab.error_doctor": "Error Code Bilingual Doctor",
        "acct_health_ai.studio.tab.it_ticket": "IT Escalation Ticket",
        "acct_health_ai.studio.ai_off_banner": "AI is currently off — displaying deterministic local auth analysis. Enable AI in Settings for live bilingual playbooks.",
        "acct_health_ai.studio.open_ai_settings": "AI Settings",

        // Tab 1: Audit
        "acct_health_ai.audit.run_live": "Run Live AI Audit",
        "acct_health_ai.audit.running": "Auditing…",
        "acct_health_ai.audit.copy_brief": "Copy Brief",
        "acct_health_ai.audit.toast_copied": "Copied account health audit brief",
        "acct_health_ai.audit.summary_title": "Multi-Provider Auth Posture Summary",
        "acct_health_ai.audit.steps_title": "Recommended Checklist",
        "acct_health_ai.audit.empty": "Connect an account to run multi-provider auth hygiene checks.",

        // Tab 2: Error Doctor
        "acct_health_ai.doctor.account_label": "Account",
        "acct_health_ai.doctor.no_account": "Generic / Custom Server",
        "acct_health_ai.doctor.presets_label": "Quick-Load Provider Error",
        "acct_health_ai.doctor.input_label": "Raw Provider / Protocol Error Log",
        "acct_health_ai.doctor.input_placeholder": "Paste IMAP/SMTP/OAuth/Graph error message (passwords & tokens are scrubbed automatically before AI)…",
        "acct_health_ai.doctor.diagnose_btn": "Diagnose Error",
        "acct_health_ai.doctor.diagnosing": "Decoding error…",
        "acct_health_ai.doctor.scrub_btn": "Scrub Secrets",
        "acct_health_ai.doctor.guard_clean": "Secret Redaction Active · No raw credentials detected",
        "acct_health_ai.doctor.guard_detected": "Secret Redaction Ready · Will scrub %lld pattern(s) before AI: %@",
        "acct_health_ai.doctor.ports_tls_label": "Recommended Ports & TLS",
        "acct_health_ai.doctor.portal_steps_label": "Provider Portal Repair Steps",
        "acct_health_ai.doctor.escalate_btn": "Draft IT Ticket from Diagnosis",

        // Tab 3: IT Ticket
        "acct_health_ai.ticket.language_label": "Ticket Language",
        "acct_health_ai.ticket.generate_btn": "Generate AI Ticket",
        "acct_health_ai.ticket.generating": "Drafting secret-safe ticket…",
        "acct_health_ai.ticket.guard_clean": "Secret Leak Guard: Clean · 0 credentials detected",
        "acct_health_ai.ticket.guard_flagged": "Secret Leak Guard: Detected %@ — scrub before sharing",
        "acct_health_ai.ticket.scrub_now": "Scrub Secrets",
        "acct_health_ai.ticket.subject_label": "Ticket Subject",
        "acct_health_ai.ticket.body_label": "IT Escalation Email Body",
        "acct_health_ai.ticket.table_label": "Redacted Diagnostics Summary Table",
        "acct_health_ai.ticket.copy_btn": "Copy Ticket",
        "acct_health_ai.ticket.copied_btn": "Copied",
        "acct_health_ai.ticket.open_compose_btn": "Open in Compose",
        "acct_health_ai.ticket.toast_copied": "Copied secret-safe IT escalation ticket",
        "acct_health_ai.ticket.toast_scrubbed": "Scrubbed sensitive tokens from ticket draft",
        "acct_health_ai.ticket.toast_compose_ready": "Secret-safe IT ticket loaded into Compose",
    ]

    public static let zhHansTable: [String: String] = [
        // Card & Drawer
        "acct_health_ai.card.title": "AI 账号健康巡检与认证排障",
        "acct_health_ai.drawer.score_pill": "健康分 %lld/100",
        "acct_health_ai.drawer.healthy_count": "%lld 正常",
        "acct_health_ai.drawer.attention_count": "%lld 需关注",
        "acct_health_ai.drawer.all_clear": "全部 %lld 个邮箱账号已通过认证配置体检",
        "acct_health_ai.drawer.top_finding": "重点发现",
        "acct_health_ai.drawer.run_audit": "AI 巡检",
        "acct_health_ai.drawer.open_studio": "排障工作室",
        "acct_health_ai.drawer.chip.audit": "认证巡检",
        "acct_health_ai.drawer.chip.decode_error": "报错解码",
        "acct_health_ai.drawer.chip.it_ticket": "IT 工单",
        "acct_health_ai.drawer.auditing": "正在巡检多厂商账号认证健康状态…",

        // Source & Severity
        "acct_health_ai.source.ai": "实时 AI",
        "acct_health_ai.source.local": "本地分析",
        "acct_health_ai.source.demo": "演示模式",
        "acct_health_ai.severity.healthy": "健康",
        "acct_health_ai.severity.advisory": "建议优化",
        "acct_health_ai.severity.warning": "警告",
        "acct_health_ai.severity.critical": "严重",

        // Presets
        "acct_health_ai.preset.imap_auth_failed": "AUTHENTICATIONFAILED",
        "acct_health_ai.preset.oauth_token_expired": "XOAUTH2 令牌过期",
        "acct_health_ai.preset.graph_admin_consent": "AADSTS65001 同意",
        "acct_health_ai.preset.qq_auth_code_invalid": "QQ/163 授权码失效",
        "acct_health_ai.preset.starttls_port_mismatch": "STARTTLS / 端口冲突",
        "acct_health_ai.preset.proxy_timeout": "代理超时",

        // Studio Shell
        "acct_health_ai.studio.title": "多邮箱账号健康巡检与 AI 双语排障工作室",
        "acct_health_ai.studio.subtitle": "审计 OAuth/IMAP/Graph/JMAP 认证配置、双语解码协议报错并生成零密钥泄漏 IT 工单",
        "acct_health_ai.studio.close": "完成",
        "acct_health_ai.studio.tab.audit": "认证与配置巡检",
        "acct_health_ai.studio.tab.error_doctor": "报错双语排障医生",
        "acct_health_ai.studio.tab.it_ticket": "跨语种 IT 工单",
        "acct_health_ai.studio.ai_off_banner": "当前未开启实时 AI，已启用本地确定性认证分析。可在设置中开启 AI 获取实时双语排障指南。",
        "acct_health_ai.studio.open_ai_settings": "AI 设置",

        // Tab 1: Audit
        "acct_health_ai.audit.run_live": "运行实时 AI 巡检",
        "acct_health_ai.audit.running": "巡检中…",
        "acct_health_ai.audit.copy_brief": "复制巡检摘要",
        "acct_health_ai.audit.toast_copied": "已复制账号健康巡检摘要",
        "acct_health_ai.audit.summary_title": "多厂商认证态势总览",
        "acct_health_ai.audit.steps_title": "建议操作清单",
        "acct_health_ai.audit.empty": "添加邮箱账号后即可执行多厂商认证配置巡检。",

        // Tab 2: Error Doctor
        "acct_health_ai.doctor.account_label": "目标账号",
        "acct_health_ai.doctor.no_account": "通用 / 自定义服务器",
        "acct_health_ai.doctor.presets_label": "一键载入常见厂商报错",
        "acct_health_ai.doctor.input_label": "原始厂商 / 协议报错日志",
        "acct_health_ai.doctor.input_placeholder": "粘贴 IMAP/SMTP/OAuth/Graph 报错原文（发送 AI 前会自动脱敏密码与令牌）…",
        "acct_health_ai.doctor.diagnose_btn": "AI 解码报错",
        "acct_health_ai.doctor.diagnosing": "正在解码…",
        "acct_health_ai.doctor.scrub_btn": "立即脱敏",
        "acct_health_ai.doctor.guard_clean": "密钥脱敏保护已就绪 · 未检测到明文凭据",
        "acct_health_ai.doctor.guard_detected": "密钥脱敏就绪 · 调用 AI 前将自动擦除 %lld 类凭据：%@",
        "acct_health_ai.doctor.ports_tls_label": "推荐端口与 TLS 配置",
        "acct_health_ai.doctor.portal_steps_label": "厂商控制台修复步骤",
        "acct_health_ai.doctor.escalate_btn": "基于诊断起草 IT 工单",

        // Tab 3: IT Ticket
        "acct_health_ai.ticket.language_label": "工单语言",
        "acct_health_ai.ticket.generate_btn": "AI 生成工单",
        "acct_health_ai.ticket.generating": "正在起草脱敏工单…",
        "acct_health_ai.ticket.guard_clean": "密钥防泄漏门禁：安全 · 未检测到敏感凭据",
        "acct_health_ai.ticket.guard_flagged": "密钥防泄漏门禁：检测到 %@ — 发送前请先脱敏",
        "acct_health_ai.ticket.scrub_now": "一键脱敏",
        "acct_health_ai.ticket.subject_label": "工单主题",
        "acct_health_ai.ticket.body_label": "IT 升级工单正文",
        "acct_health_ai.ticket.table_label": "已脱敏诊断摘要表",
        "acct_health_ai.ticket.copy_btn": "复制工单",
        "acct_health_ai.ticket.copied_btn": "已复制",
        "acct_health_ai.ticket.open_compose_btn": "在写信窗口打开",
        "acct_health_ai.ticket.toast_copied": "已复制零密钥泄漏 IT 升级工单",
        "acct_health_ai.ticket.toast_scrubbed": "已自动擦除工单草稿中的敏感凭据",
        "acct_health_ai.ticket.toast_compose_ready": "脱敏 IT 工单已载入写信窗口",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? zhHansTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
