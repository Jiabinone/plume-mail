import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for the
/// Sync & Storage Health AI Bilingual Doctor, Root-Cause Translator & IT Escalation Studio.
public enum SyncStorageAiDoctorL10n: Sendable {
    public static let enTable: [String: String] = [
        // Grades & Urgency
        "sync_doctor_ai.grade.healthy": "Healthy",
        "sync_doctor_ai.grade.degraded": "Degraded",
        "sync_doctor_ai.grade.critical": "Needs Attention",
        "sync_doctor_ai.urgency.low": "Low",
        "sync_doctor_ai.urgency.medium": "Medium",
        "sync_doctor_ai.urgency.high": "High Priority",

        // Categories
        "sync_doctor_ai.category.auth_expired": "Auth / Token Expired",
        "sync_doctor_ai.category.rate_limit_backoff": "Rate Limit / Backoff",
        "sync_doctor_ai.category.tls_or_network": "TLS / Network Reset",
        "sync_doctor_ai.category.protocol_drift": "Protocol / State Drift",
        "sync_doctor_ai.category.storage_bloat": "Storage Footprint Bloat",
        "sync_doctor_ai.category.wal_or_cache_growth": "WAL / Cache Growth",
        "sync_doctor_ai.category.healthy": "Nominal",

        // Audiences
        "sync_doctor_ai.audience.it_helpdesk": "IT Helpdesk",
        "sync_doctor_ai.audience.it_helpdesk.desc": "Clear user impact, account info & safe request for OAuth/VPN review",
        "sync_doctor_ai.audience.mail_admin": "Mail Admin",
        "sync_doctor_ai.audience.mail_admin.desc": "Protocol codes, UIDVALIDITY/IDLE/TLS details & server-side log pointers",
        "sync_doctor_ai.audience.vendor_support": "Provider Support",
        "sync_doctor_ai.audience.vendor_support.desc": "Escalation to Gmail / Microsoft 365 / Fastmail API or IMAP support",

        // Entry & Drawer
        "sync_doctor_ai.entry.pill": "AI Doctor",
        "sync_doctor_ai.entry.pill_help": "Open AI Sync & Storage Health Bilingual Doctor Studio",
        "sync_doctor_ai.drawer.section_title": "AI SYNC & STORAGE DOCTOR",
        "sync_doctor_ai.drawer.title": "AI Sync & Storage Health Doctor",
        "sync_doctor_ai.drawer.score_badge": "Score %lld",
        "sync_doctor_ai.drawer.failing_pill": "%lld Failing",
        "sync_doctor_ai.drawer.backoff_pill": "%lld Backoff",
        "sync_doctor_ai.drawer.all_synced_pill": "All Accounts Synced",
        "sync_doctor_ai.drawer.top_driver": "Top Storage Driver: %@ (%@ · %lld%%)",
        "sync_doctor_ai.drawer.run_diagnosis": "Run AI Diagnosis",
        "sync_doctor_ai.drawer.run_diagnosis_short": "Diagnose",
        "sync_doctor_ai.drawer.open_studio": "Open AI Bilingual Doctor Studio",
        "sync_doctor_ai.drawer.open_studio_short": "Open Studio",
        "sync_doctor_ai.drawer.expand": "Expand summary",
        "sync_doctor_ai.drawer.collapse": "Collapse summary",
        "sync_doctor_ai.drawer.loading": "Analyzing sync protocol errors and local storage footprint…",
        "sync_doctor_ai.drawer.empty": "Run AI Diagnosis to translate cryptic sync errors and rank storage cleanup actions.",
        "sync_doctor_ai.drawer.preview_accounts": "Flagged Accounts",
        "sync_doctor_ai.drawer.preview_storage": "Top Reclaimable Target: %@ (est. %@)",

        // Source Badges
        "sync_doctor_ai.badge.cached": "Cached · 6h",
        "sync_doctor_ai.badge.demo": "Demo",
        "sync_doctor_ai.badge.live": "Live AI",
        "sync_doctor_ai.badge.heuristic": "Local Triage",
        "sync_doctor_ai.badge.redacted": "%lld Secret(s) Redacted",

        // Studio Sheet Chrome & Tabs
        "sync_doctor_ai.studio.title": "AI Sync & Storage Health Bilingual Doctor Studio",
        "sync_doctor_ai.studio.subtitle": "Translate cryptic IMAP/Gmail/Graph/JMAP errors, plan storage cleanup, and draft secret-free IT tickets",
        "sync_doctor_ai.studio.close": "Done",
        "sync_doctor_ai.studio.tab.sync_translator": "Sync Error Translator",
        "sync_doctor_ai.studio.tab.storage_plan": "Storage Quota Plan",
        "sync_doctor_ai.studio.tab.it_ticket": "Bilingual IT Ticket",
        "sync_doctor_ai.studio.ai_off_banner": "AI is currently off — displaying deterministic local protocol triage. Enable AI in Settings for live translation.",
        "sync_doctor_ai.studio.open_ai_settings": "AI Settings",
        "sync_doctor_ai.studio.refresh_diagnostics": "Refresh Diagnostics",
        "sync_doctor_ai.studio.copy_markdown": "Copy Bilingual Brief (MD)",
        "sync_doctor_ai.studio.toast_copied_md": "Copied bilingual diagnostic brief (Markdown)",

        // Tab 1: Sync Error Translator & Bilingual Runbook
        "sync_doctor_ai.sync.summary_title": "Bilingual Executive Diagnosis",
        "sync_doctor_ai.sync.zh_label": "中文根因说明",
        "sync_doctor_ai.sync.en_label": "English Root Cause",
        "sync_doctor_ai.sync.raw_error": "Sanitized Protocol Telemetry",
        "sync_doctor_ai.sync.consecutive_errors": "%lld consecutive error(s)",
        "sync_doctor_ai.sync.backoff_secs": "Backoff %llds",
        "sync_doctor_ai.sync.checklist_title": "Bilingual Remediation Runbook",
        "sync_doctor_ai.sync.reasoning_title": "AI Diagnostic Reasoning Summary",
        "sync_doctor_ai.sync.fact_guard_ok": "Fact Guard: %lld/%lld protocol & domain tokens intact · 0 secrets leaked",
        "sync_doctor_ai.sync.fact_guard_warn": "Fact Guard: %lld token(s) missing · %lld secret(s) scrubbed",
        "sync_doctor_ai.sync.no_accounts": "No mail accounts found in diagnostics snapshot.",

        // Tab 2: Storage Optimization & Quota Plan
        "sync_doctor_ai.storage.total_footprint": "Total Disk Footprint",
        "sync_doctor_ai.storage.wal_footprint": "SQLite WAL Journal",
        "sync_doctor_ai.storage.reclaimable_label": "Est. Reclaimable Space",
        "sync_doctor_ai.storage.estimated_reclaim": "Est. Reclaimable: %@",
        "sync_doctor_ai.storage.share_percent": "%lld%% of footprint",
        "sync_doctor_ai.storage.ranked_title": "AI-Ranked Bilingual Cleanup Plan",
        "sync_doctor_ai.storage.segment.bodies": "Cached Bodies",
        "sync_doctor_ai.storage.segment.attachments": "Attachment Cache",
        "sync_doctor_ai.storage.segment.ai_cache": "AI Translation Cache",
        "sync_doctor_ai.storage.segment.metadata": "DB, WAL & Index",

        // Tab 3: Privacy-Safe Bilingual IT Escalation Ticket
        "sync_doctor_ai.ticket.account_label": "Target Account",
        "sync_doctor_ai.ticket.language_label": "Ticket Language",
        "sync_doctor_ai.ticket.audience_label": "Audience Tone",
        "sync_doctor_ai.ticket.note_label": "Extra Context",
        "sync_doctor_ai.ticket.note_placeholder": "Optional VPN name, corporate proxy, or recent password change…",
        "sync_doctor_ai.ticket.generate": "Generate Bilingual Ticket",
        "sync_doctor_ai.ticket.regenerate": "Regenerate Ticket",
        "sync_doctor_ai.ticket.generating": "Sanitizing tokens and drafting bilingual IT escalation ticket…",
        "sync_doctor_ai.ticket.redaction_ok": "Privacy Sanitizer: %lld secret token(s) scrubbed before AI & export",
        "sync_doctor_ai.ticket.redaction_clean": "Privacy Sanitizer: No raw credentials detected · Safe to escalate",
        "sync_doctor_ai.ticket.subject_label": "Ticket Subject",
        "sync_doctor_ai.ticket.body_label": "Editable Escalation Ticket Body",
        "sync_doctor_ai.ticket.back_title": "Mother-Tongue Back-Translation (%@)",
        "sync_doctor_ai.ticket.back_verify": "Re-verify",
        "sync_doctor_ai.ticket.back_verifying": "Verifying back-translation…",
        "sync_doctor_ai.ticket.copy_ticket": "Copy Bilingual Ticket",
        "sync_doctor_ai.ticket.copied_ticket": "Copied",
        "sync_doctor_ai.ticket.open_compose": "Open in Compose",
        "sync_doctor_ai.ticket.toast_copied": "Copied bilingual IT ticket to clipboard",
        "sync_doctor_ai.ticket.toast_compose_ready": "IT escalation ticket pre-filled in Compose",

        // Markdown Export
        "sync_doctor_ai.md.title": "Plume Mail AI Sync & Storage Health Bilingual Brief",
        "sync_doctor_ai.md.score": "Health Score",
        "sync_doctor_ai.md.total_disk": "Total Disk Footprint",
        "sync_doctor_ai.md.accounts": "Account Sync Diagnoses",
        "sync_doctor_ai.md.storage": "Storage Optimization Recommendations",
        "sync_doctor_ai.md.fact_guard": "Fact Guard Status",
    ]

    public static let zhHansTable: [String: String] = [
        // Grades & Urgency
        "sync_doctor_ai.grade.healthy": "健康",
        "sync_doctor_ai.grade.degraded": "轻度异常",
        "sync_doctor_ai.grade.critical": "需要关注",
        "sync_doctor_ai.urgency.low": "低",
        "sync_doctor_ai.urgency.medium": "中",
        "sync_doctor_ai.urgency.high": "高优先级",

        // Categories
        "sync_doctor_ai.category.auth_expired": "认证 / 令牌过期",
        "sync_doctor_ai.category.rate_limit_backoff": "速率限制 / 退避中",
        "sync_doctor_ai.category.tls_or_network": "TLS / 网络断开",
        "sync_doctor_ai.category.protocol_drift": "协议 / 状态漂移",
        "sync_doctor_ai.category.storage_bloat": "存储占用膨胀",
        "sync_doctor_ai.category.wal_or_cache_growth": "WAL / 缓存增长",
        "sync_doctor_ai.category.healthy": "运行正常",

        // Audiences
        "sync_doctor_ai.audience.it_helpdesk": "IT 服务台",
        "sync_doctor_ai.audience.it_helpdesk.desc": "清晰描述用户影响、账号信息与 OAuth/VPN 排查请求",
        "sync_doctor_ai.audience.mail_admin": "邮件管理员",
        "sync_doctor_ai.audience.mail_admin.desc": "聚焦协议错误码、UIDVALIDITY/IDLE/TLS 与服务端日志定位",
        "sync_doctor_ai.audience.vendor_support": "厂商技术支持",
        "sync_doctor_ai.audience.vendor_support.desc": "适用于向 Gmail / Microsoft 365 / Fastmail 官方工单升级",

        // Entry & Drawer
        "sync_doctor_ai.entry.pill": "AI 诊断医生",
        "sync_doctor_ai.entry.pill_help": "打开同步与存储健康 AI 双语诊断医生工作室",
        "sync_doctor_ai.drawer.section_title": "AI 同步与存储健康医生",
        "sync_doctor_ai.drawer.title": "AI 同步与存储健康双语诊断医生",
        "sync_doctor_ai.drawer.score_badge": "健康分 %lld",
        "sync_doctor_ai.drawer.failing_pill": "%lld 故障",
        "sync_doctor_ai.drawer.backoff_pill": "%lld 退避中",
        "sync_doctor_ai.drawer.all_synced_pill": "全部账号同步正常",
        "sync_doctor_ai.drawer.top_driver": "最大存储占用：%@（%@ · %lld%%）",
        "sync_doctor_ai.drawer.run_diagnosis": "运行 AI 诊断",
        "sync_doctor_ai.drawer.run_diagnosis_short": "重新诊断",
        "sync_doctor_ai.drawer.open_studio": "打开 AI 双语诊断工作室",
        "sync_doctor_ai.drawer.open_studio_short": "诊断工作室",
        "sync_doctor_ai.drawer.expand": "展开摘要",
        "sync_doctor_ai.drawer.collapse": "收起摘要",
        "sync_doctor_ai.drawer.loading": "正在翻译同步协议错误并评估本地存储结构…",
        "sync_doctor_ai.drawer.empty": "点击「运行 AI 诊断」即可翻译晦涩协议报错并生成存储清理排序。",
        "sync_doctor_ai.drawer.preview_accounts": "重点诊断账号",
        "sync_doctor_ai.drawer.preview_storage": "优先可释放空间：%@（预计可回收 %@）",

        // Source Badges
        "sync_doctor_ai.badge.cached": "已缓存 · 6小时",
        "sync_doctor_ai.badge.demo": "演示模式",
        "sync_doctor_ai.badge.live": "实时 AI",
        "sync_doctor_ai.badge.heuristic": "本地分诊",
        "sync_doctor_ai.badge.redacted": "已脱敏 %lld 处密钥",

        // Studio Sheet Chrome & Tabs
        "sync_doctor_ai.studio.title": "同步与存储健康 AI 双语诊断与 IT 工单工作室",
        "sync_doctor_ai.studio.subtitle": "翻译 IMAP/Gmail/Graph/JMAP 协议报错、制定存储瘦身方案并生成脱敏双语 IT 工单",
        "sync_doctor_ai.studio.close": "完成",
        "sync_doctor_ai.studio.tab.sync_translator": "同步报错双语翻译",
        "sync_doctor_ai.studio.tab.storage_plan": "存储配额优化方案",
        "sync_doctor_ai.studio.tab.it_ticket": "脱敏双语 IT 工单",
        "sync_doctor_ai.studio.ai_off_banner": "当前未开启实时 AI，已启用本地确定性协议分诊。可在设置中启用 AI 获得实时翻译。",
        "sync_doctor_ai.studio.open_ai_settings": "AI 设置",
        "sync_doctor_ai.studio.refresh_diagnostics": "刷新诊断数据",
        "sync_doctor_ai.studio.copy_markdown": "复制双语报告 (MD)",
        "sync_doctor_ai.studio.toast_copied_md": "已复制双语诊断报告 (Markdown)",

        // Tab 1: Sync Error Translator & Bilingual Runbook
        "sync_doctor_ai.sync.summary_title": "双语综合诊断摘要",
        "sync_doctor_ai.sync.zh_label": "中文根因说明",
        "sync_doctor_ai.sync.en_label": "English Root Cause",
        "sync_doctor_ai.sync.raw_error": "脱敏后协议遥测原文",
        "sync_doctor_ai.sync.consecutive_errors": "连续失败 %lld 次",
        "sync_doctor_ai.sync.backoff_secs": "退避等待 %lld 秒",
        "sync_doctor_ai.sync.checklist_title": "双语分步排障清单",
        "sync_doctor_ai.sync.reasoning_title": "AI 诊断推理过程摘要",
        "sync_doctor_ai.sync.fact_guard_ok": "事实守卫：%lld/%lld 项协议与域名标识完整保留 · 0 密钥泄露",
        "sync_doctor_ai.sync.fact_guard_warn": "事实守卫：缺失 %lld 项关键标识 · 已脱敏 %lld 处密钥",
        "sync_doctor_ai.sync.no_accounts": "当前诊断快照中暂无邮箱账号。",

        // Tab 2: Storage Optimization & Quota Plan
        "sync_doctor_ai.storage.total_footprint": "本地磁盘总占用",
        "sync_doctor_ai.storage.wal_footprint": "SQLite WAL 日志大小",
        "sync_doctor_ai.storage.reclaimable_label": "预计可释放空间",
        "sync_doctor_ai.storage.estimated_reclaim": "预计可释放：%@",
        "sync_doctor_ai.storage.share_percent": "占总空间 %lld%%",
        "sync_doctor_ai.storage.ranked_title": "AI 排序双语存储瘦身建议",
        "sync_doctor_ai.storage.segment.bodies": "邮件正文缓存",
        "sync_doctor_ai.storage.segment.attachments": "附件缓存",
        "sync_doctor_ai.storage.segment.ai_cache": "AI 翻译与摘要缓存",
        "sync_doctor_ai.storage.segment.metadata": "数据库、WAL 与索引",

        // Tab 3: Privacy-Safe Bilingual IT Escalation Ticket
        "sync_doctor_ai.ticket.account_label": "排查账号",
        "sync_doctor_ai.ticket.language_label": "工单语言",
        "sync_doctor_ai.ticket.audience_label": "工单受众",
        "sync_doctor_ai.ticket.note_label": "补充上下文",
        "sync_doctor_ai.ticket.note_placeholder": "可选填写 VPN 名称、企业代理或近期改密情况…",
        "sync_doctor_ai.ticket.generate": "生成双语工单",
        "sync_doctor_ai.ticket.regenerate": "重新生成工单",
        "sync_doctor_ai.ticket.generating": "正在执行凭据脱敏并生成双语 IT 升级工单…",
        "sync_doctor_ai.ticket.redaction_ok": "隐私脱敏守卫：已在送审与导出前自动清除 %lld 处敏感凭据",
        "sync_doctor_ai.ticket.redaction_clean": "隐私脱敏守卫：未发现明文密钥 · 可安全外发",
        "sync_doctor_ai.ticket.subject_label": "工单主题",
        "sync_doctor_ai.ticket.body_label": "可编辑 IT 升级工单正文",
        "sync_doctor_ai.ticket.back_title": "母语回译核验（%@）",
        "sync_doctor_ai.ticket.back_verify": "重新核验",
        "sync_doctor_ai.ticket.back_verifying": "正在进行母语回译核验…",
        "sync_doctor_ai.ticket.copy_ticket": "复制双语工单",
        "sync_doctor_ai.ticket.copied_ticket": "已复制",
        "sync_doctor_ai.ticket.open_compose": "转入写信发送",
        "sync_doctor_ai.ticket.toast_copied": "已复制双语 IT 工单到剪贴板",
        "sync_doctor_ai.ticket.toast_compose_ready": "IT 升级工单已预填至写信窗口",

        // Markdown Export
        "sync_doctor_ai.md.title": "Plume Mail 同步与存储健康 AI 双语诊断简报",
        "sync_doctor_ai.md.score": "健康评分",
        "sync_doctor_ai.md.total_disk": "磁盘总占用",
        "sync_doctor_ai.md.accounts": "账号同步诊断明细",
        "sync_doctor_ai.md.storage": "存储空间优化建议",
        "sync_doctor_ai.md.fact_guard": "事实与隐私守卫状态",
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
