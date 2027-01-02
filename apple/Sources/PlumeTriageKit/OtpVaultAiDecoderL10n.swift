import Foundation

/// Self-contained EN / ZH-Hans localization catalog with 100% key parity
/// for the OTP Vault AI Multilingual Authorization Decoder & Security Escalation Studio.
public enum OtpVaultAiDecoderL10n: Sendable {
    public static func resolvedLocaleCode(from localeCode: String) -> String {
        localeCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = resolvedLocaleCode(from: localeCode) == "zh-Hans"
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        return String(format: string(key, localeCode: resolved), locale: Locale(identifier: resolved), arguments: args)
    }

    public static let enTable: [String: String] = [
        // Action Categories
        "otp_ai.category.sign_in": "Sign-In Verification",
        "otp_ai.category.sign_in.impact": "Entering this code authenticates a session login.",
        "otp_ai.category.password_reset": "Password Reset",
        "otp_ai.category.password_reset.impact": "Entering this code authorizes resetting or replacing the account password.",
        "otp_ai.category.payment_or_transfer": "Payment / Wire Authorization",
        "otp_ai.category.payment_or_transfer.impact": "Entering this code confirms a financial transfer, payout, or high-value charge.",
        "otp_ai.category.security_change": "MFA / Key / Device Change",
        "otp_ai.category.security_change.impact": "Entering this code adds a new device, MFA factor, or API access key.",
        "otp_ai.category.suspicious_phishing": "Suspected Phishing Lure",
        "otp_ai.category.suspicious_phishing.impact": "Sender domain or urgency wording looks spoofed; do NOT enter or share this code.",

        // Risk Levels
        "otp_ai.risk.routine": "Routine",
        "otp_ai.risk.elevated": "Verify Context",
        "otp_ai.risk.high_risk": "High Risk",

        // Incident Response Modes
        "otp_ai.incident_mode.unauthorized_attempt_report": "Unauthorized Freeze",
        "otp_ai.incident_mode.unauthorized_attempt_report.desc": "Report unsolicited OTP & freeze suspicious sign-in or transfer",
        "otp_ai.incident_mode.phishing_spoof_report": "Phishing Report",
        "otp_ai.incident_mode.phishing_spoof_report.desc": "Report spoofed domain or social-engineering lure to abuse desk",
        "otp_ai.incident_mode.team_security_alert": "Team IT Alert",
        "otp_ai.incident_mode.team_security_alert.desc": "Bilingual internal security incident brief for SecOps / IT",

        // Drawer / Command Bar Strip
        "otp_ai.drawer.eyebrow": "AI Security Guard",
        "otp_ai.drawer.decode_cta": "AI Security Decode",
        "otp_ai.drawer.decode_cta_short": "AI Decode",
        "otp_ai.drawer.decode_help": "Open AI Multilingual Authorization Decoder, Burst Radar & Security Escalation Studio",
        "otp_ai.drawer.burst_badge": "Burst %lld/15m",
        "otp_ai.drawer.burst_alert": "%lld codes across %lld services in 15m — verify before entering",
        "otp_ai.drawer.report_cta": "Not Me",
        "otp_ai.drawer.report_help": "Draft a zero-leak unauthorized attempt report in vendor language",
        "otp_ai.drawer.mode_demo": "Demo",
        "otp_ai.drawer.mode_live": "Live AI",
        "otp_ai.drawer.mode_local": "Local",
        "otp_ai.drawer.mode_cached": "Cached",

        // Studio Header & Radar
        "otp_ai.studio.title": "OTP AI Security & Escalation Studio",
        "otp_ai.studio.subtitle": "Decode foreign authorization intents, inspect burst anomalies, and draft zero-leak security reports.",
        "otp_ai.studio.glossary_badge": "%lld Glossary",
        "otp_ai.studio.refresh_help": "Re-run AI decoding and refresh security report",
        "otp_ai.studio.close": "Close studio",
        "otp_ai.studio.radar_anomalous": "Burst Anomaly Radar: %1$lld OTP messages across %2$lld services within %3$lld min.",
        "otp_ai.studio.radar_normal": "Burst Radar Clear: %1$lld recent OTP within %2$lld min — no abnormal multi-service spike detected.",
        "otp_ai.studio.queue_title": "OTP Queue (%lld)",
        "otp_ai.studio.loading_decode": "Decoding authorization intent & security facts…",
        "otp_ai.studio.loading_draft": "Drafting zero-leak escalation email…",
        "otp_ai.studio.empty_queue": "No verification emails available in this view.",
        "otp_ai.studio.tab.decode": "Bilingual Decode",
        "otp_ai.studio.tab.escalation": "Not Me · Security Report",
        "otp_ai.studio.decode_lang_label": "Decode To",

        // Decode Tab
        "otp_ai.decode.consequence_title": "If you enter this code, you authorize:",
        "otp_ai.decode.bilingual_summary": "Bilingual Authorization Breakdown",
        "otp_ai.decode.facts_title": "Extracted Security Context",
        "otp_ai.decode.fact.service": "Service",
        "otp_ai.decode.fact.domain": "Sender Domain",
        "otp_ai.decode.fact.ip": "Source IP",
        "otp_ai.decode.fact.location": "Location",
        "otp_ai.decode.fact.device": "Device / Client",
        "otp_ai.decode.fact.amount": "Amount / Value",
        "otp_ai.decode.fact.expiry": "Validity Window",
        "otp_ai.decode.fact.unknown": "Not specified",
        "otp_ai.decode.domain_ok": "Domain Matches",
        "otp_ai.decode.domain_mismatch": "Domain Mismatch",
        "otp_ai.decode.side_by_side": "Original vs. Translated Context",
        "otp_ai.decode.original_label": "Original (%@)",
        "otp_ai.decode.translated_label": "Translated (%@)",
        "otp_ai.decode.checklist_title": "Pre-Entry Verification Checklist",
        "otp_ai.decode.cta_escalate": "Not Me? Draft Security Report",

        // Escalation Tab & Zero-Leak Guard
        "otp_ai.escalation.mode_title": "Escalation Template",
        "otp_ai.escalation.vendor_lang": "Send Language",
        "otp_ai.escalation.zero_leak_badge": "OTP Redacted · Zero-Leak Guarded",
        "otp_ai.escalation.zero_leak_stripped": "OTP Redacted (%lld stripped)",
        "otp_ai.escalation.recipient_label": "To",
        "otp_ai.escalation.recipient_placeholder": "security@provider.com",
        "otp_ai.escalation.subject_label": "Subject",
        "otp_ai.escalation.body_label": "Security Notice Draft (OTP automatically masked as [REDACTED OTP])",
        "otp_ai.escalation.back_translation_title": "Instant Back-Translation Check (%@)",
        "otp_ai.escalation.resync_back": "Re-sync Check",
        "otp_ai.escalation.resyncing": "Checking…",

        // Fact Guard & Footer Actions
        "otp_ai.guard.passed": "Fact Guard: %1$lld/%2$lld facts intact · Zero OTP leak",
        "otp_ai.guard.warn": "Fact Guard: %1$lld/%2$lld facts intact · Missing: %3$@",
        "otp_ai.guard.leak_alert": "Security Block: Raw OTP detected — auto-redacted before export",
        "otp_ai.action.copy_record": "Copy Bilingual Record",
        "otp_ai.action.open_compose": "Open in Compose",
        "otp_ai.toast.copied": "Bilingual security record copied (OTP redacted)",
        "otp_ai.toast.redacted_guard": "Raw OTP digits automatically masked as [REDACTED OTP]",
        "otp_ai.toast.back_synced": "Back-translation refreshed",
    ]

    public static let zhHansTable: [String: String] = [
        // Action Categories
        "otp_ai.category.sign_in": "常规登录验证",
        "otp_ai.category.sign_in.impact": "输入该验证码将确认并放行一次账户登录会话。",
        "otp_ai.category.password_reset": "密码重置授权",
        "otp_ai.category.password_reset.impact": "输入该验证码将直接允许重置或更换当前账户密码。",
        "otp_ai.category.payment_or_transfer": "资金转账 / 付款确认",
        "otp_ai.category.payment_or_transfer.impact": "输入该验证码将立即放行一笔资金汇款、提现或大额扣款。",
        "otp_ai.category.security_change": "MFA / 密钥 / 新设备变更",
        "otp_ai.category.security_change.impact": "输入该验证码将授权绑定新设备、二次验证器或 API 访问密钥。",
        "otp_ai.category.suspicious_phishing": "高疑仿冒钓鱼诱导",
        "otp_ai.category.suspicious_phishing.impact": "发件域与正文紧迫话术高度可疑，切勿输入或向任何人泄露此验证码。",

        // Risk Levels
        "otp_ai.risk.routine": "常规低风险",
        "otp_ai.risk.elevated": "需核对上下文",
        "otp_ai.risk.high_risk": "高危操作警示",

        // Incident Response Modes
        "otp_ai.incident_mode.unauthorized_attempt_report": "非本人操作冻结",
        "otp_ai.incident_mode.unauthorized_attempt_report.desc": "通报未授权登录/资金验证请求，申请立即冻结与排查",
        "otp_ai.incident_mode.phishing_spoof_report": "钓鱼仿冒举报",
        "otp_ai.incident_mode.phishing_spoof_report.desc": "向服务商安全或反欺诈团队举报可疑仿冒发信与诱导链接",
        "otp_ai.incident_mode.team_security_alert": "内部安全双语预警",
        "otp_ai.incident_mode.team_security_alert.desc": "向公司 IT / SecOps 同步本次突发验证码异常摘要",

        // Drawer / Command Bar Strip
        "otp_ai.drawer.eyebrow": "AI 安全解码",
        "otp_ai.drawer.decode_cta": "AI 安全解码",
        "otp_ai.drawer.decode_cta_short": "AI 解码",
        "otp_ai.drawer.decode_help": "打开 OTP 多语种授权解码、突发异常雷达与安全申诉工作室",
        "otp_ai.drawer.burst_badge": "突发 %lld封/15m",
        "otp_ai.drawer.burst_alert": "15 分钟内跨 %2$lld 个服务连收 %1$lld 封验证码 — 输入前请核实",
        "otp_ai.drawer.report_cta": "非本人操作",
        "otp_ai.drawer.report_help": "用对方服务商语种起草脱敏安全申诉（绝不泄露验证码）",
        "otp_ai.drawer.mode_demo": "演示",
        "otp_ai.drawer.mode_live": "Live AI",
        "otp_ai.drawer.mode_local": "本地",
        "otp_ai.drawer.mode_cached": "缓存",

        // Studio Header & Radar
        "otp_ai.studio.title": "OTP 验证码 AI 安全解码与申诉工作室",
        "otp_ai.studio.subtitle": "多语种识别授权操作性质、雷达预警突发撞库，并一键起草零泄露安全申诉。",
        "otp_ai.studio.glossary_badge": "%lld 条术语锁",
        "otp_ai.studio.refresh_help": "重新执行 AI 授权解码与安全分析",
        "otp_ai.studio.close": "关闭工作室",
        "otp_ai.studio.radar_anomalous": "突发异常雷达警报：最近 %3$lld 分钟内收到 %1$lld 封验证码（涉及 %2$lld 个服务），请警惕撞库或盗号尝试。",
        "otp_ai.studio.radar_normal": "突发雷达正常：最近 %2$lld 分钟内收到 %1$lld 封验证码，暂未检测到跨服务连发异常。",
        "otp_ai.studio.queue_title": "验证码队列 (%lld)",
        "otp_ai.studio.loading_decode": "正在解码外语授权动作与提取安全上下文…",
        "otp_ai.studio.loading_draft": "正在生成零泄露跨语种安全申诉草稿…",
        "otp_ai.studio.empty_queue": "当前视图下暂无可解码的验证码邮件。",
        "otp_ai.studio.tab.decode": "双语授权解码",
        "otp_ai.studio.tab.escalation": "非本人操作 · 安全申诉",
        "otp_ai.studio.decode_lang_label": "解码语种",

        // Decode Tab
        "otp_ai.decode.consequence_title": "如果你输入此验证码，将立即生效：",
        "otp_ai.decode.bilingual_summary": "双语授权要点解读",
        "otp_ai.decode.facts_title": "结构化安全上下文事实",
        "otp_ai.decode.fact.service": "服务商",
        "otp_ai.decode.fact.domain": "发件域名",
        "otp_ai.decode.fact.ip": "请求 IP",
        "otp_ai.decode.fact.location": "地理位置",
        "otp_ai.decode.fact.device": "设备 / 客户端",
        "otp_ai.decode.fact.amount": "涉及金额",
        "otp_ai.decode.fact.expiry": "有效期",
        "otp_ai.decode.fact.unknown": "未注明",
        "otp_ai.decode.domain_ok": "域名一致",
        "otp_ai.decode.domain_mismatch": "域名存疑",
        "otp_ai.decode.side_by_side": "原文摘录与双语对照",
        "otp_ai.decode.original_label": "原文 (%@)",
        "otp_ai.decode.translated_label": "译文 (%@)",
        "otp_ai.decode.checklist_title": "输入前安全核验清单",
        "otp_ai.decode.cta_escalate": "非本人操作？起草安全申诉",

        // Escalation Tab & Zero-Leak Guard
        "otp_ai.escalation.mode_title": "应急响应模式",
        "otp_ai.escalation.vendor_lang": "申诉语种",
        "otp_ai.escalation.zero_leak_badge": "OTP 已脱敏 · 零泄露保护",
        "otp_ai.escalation.zero_leak_stripped": "已自动脱敏 (%lld 处验证码)",
        "otp_ai.escalation.recipient_label": "收件人",
        "otp_ai.escalation.recipient_placeholder": "security@provider.com",
        "otp_ai.escalation.subject_label": "申诉主题",
        "otp_ai.escalation.body_label": "安全申诉正文（原始验证码已强制脱敏为 [REDACTED OTP]）",
        "otp_ai.escalation.back_translation_title": "即时回译核验 (%@)",
        "otp_ai.escalation.resync_back": "刷新回译",
        "otp_ai.escalation.resyncing": "回译中…",

        // Fact Guard & Footer Actions
        "otp_ai.guard.passed": "Fact Guard：%1$lld/%2$lld 事实保真 · 零验证码泄露",
        "otp_ai.guard.warn": "Fact Guard：%1$lld/%2$lld 事实保真 · 缺失：%3$@",
        "otp_ai.guard.leak_alert": "安全拦截：检测到原始验证码明文，已自动替换为脱敏占位符",
        "otp_ai.action.copy_record": "复制双语安全记录",
        "otp_ai.action.open_compose": "打开写信",
        "otp_ai.toast.copied": "已复制双语安全记录（验证码已脱敏）",
        "otp_ai.toast.redacted_guard": "已自动拦截并将原始验证码脱敏为 [REDACTED OTP]",
        "otp_ai.toast.back_synced": "已更新回译核验",
    ]
}
