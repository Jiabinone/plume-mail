import Foundation

/// Bilingual English & Simplified Chinese localization dictionary for the
/// AI Bilingual Webhook Architect, Smart Alert Localizer & PII-Safe Payload Studio.
public enum WebhookAiArchitectL10n {
    public static let en: [String: String] = [
        // Languages & Formats
        "webhook.ai.lang.en": "English (EN)",
        "webhook.ai.lang.zh-Hans": "Simplified Chinese (中文)",
        "webhook.ai.lang.ja": "Japanese (日本語)",
        "webhook.ai.lang.ko": "Korean (한국어)",
        "webhook.ai.lang.de": "German (Deutsch)",
        "webhook.ai.lang.fr": "French (Français)",
        "webhook.ai.lang.es": "Spanish (Español)",

        "webhook.ai.format.target_only": "Target Only",
        "webhook.ai.format.target_only_hint": "Sends concise alert copy in the target language only.",
        "webhook.ai.format.bilingual_stacked": "Bilingual Stacked",
        "webhook.ai.format.bilingual_stacked_hint": "Stacks localized summary above the original email subject.",

        // Severities
        "webhook.ai.severity.low": "Safe",
        "webhook.ai.severity.medium": "Medium Risk",
        "webhook.ai.severity.high": "High Risk",
        "webhook.ai.severity.critical": "Critical Risk",

        // Header Button & Drawer
        "webhook.ai.header_button": "AI Bilingual Architect",
        "webhook.ai.drawer.title": "AI Privacy & Localization Guard",
        "webhook.ai.drawer.subtitle": "Real-time secret-leak audit & bilingual alert studio for this rule.",
        "webhook.ai.drawer.score_badge": "%lld/100 · %@",
        "webhook.ai.drawer.no_findings": "No privacy or flood risks detected on this rule.",
        "webhook.ai.drawer.auto_harden": "Auto-Harden Rule",
        "webhook.ai.drawer.open_studio": "AI Bilingual Architect",
        "webhook.ai.drawer.pii_scrubbed": "%lld PII token(s) scrubbed in preview",
        "webhook.ai.drawer.more_findings": "+%lld more",

        // Studio Sheet Shell
        "webhook.ai.studio.title": "AI Bilingual Webhook Architect",
        "webhook.ai.studio.subtitle": "Compile natural-language rules, localize foreign alerts, and audit PII/secret exposure.",
        "webhook.ai.studio.done": "Done",
        "webhook.ai.studio.tab.compiler": "NL Rule Compiler",
        "webhook.ai.studio.tab.localizer": "Bilingual Alert Localizer",
        "webhook.ai.studio.tab.audit": "Privacy & PII Audit",
        "webhook.ai.studio.badge_demo": "DEMO",
        "webhook.ai.studio.badge_live": "LIVE AI",
        "webhook.ai.studio.badge_cached": "CACHED",
        "webhook.ai.studio.ai_disabled_banner": "AI provider is disabled in Settings — using deterministic offline preview.",
        "webhook.ai.studio.open_ai_settings": "AI Settings…",

        // Quick Presets
        "webhook.ai.preset.vipJapaneseSupplierSlack.chip": "VIP Japanese Supplier → Slack",
        "webhook.ai.preset.vipJapaneseSupplierSlack.prompt": "Alert our Slack channel in English and Chinese whenever a VIP or .jp supplier mentions customs delay or invoice > $10k, while masking OTPs and bank numbers.",
        "webhook.ai.preset.otpMaskedBark.chip": "High-Risk OTP Masked → Bark",
        "webhook.ai.preset.otpMaskedBark.prompt": "Push masked OTP verification alerts to Bark iOS immediately with 5s cooldown and never leak raw message snippets.",
        "webhook.ai.preset.invoiceContractDiscord.chip": "Invoice & Contract → Discord",
        "webhook.ai.preset.invoiceContractDiscord.prompt": "Notify Discord when VIP or new emails from .de or stripe.com mention invoice, NDA, or contract renewal with 30s cooldown and masked secrets.",

        // Tab 1: NL Rule Compiler
        "webhook.ai.compiler.prompt_label": "Describe Your Alerting Policy (English or 中文)",
        "webhook.ai.compiler.prompt_placeholder": "e.g. Alert Slack whenever a Japanese supplier (.jp) or VIP mentions customs delay or invoice > $10k, masking OTPs…",
        "webhook.ai.compiler.presets_label": "Quick Recipes",
        "webhook.ai.compiler.compile_button": "Compile Rule",
        "webhook.ai.compiler.compiling": "Compiling…",
        "webhook.ai.compiler.empty_hint": "Describe a webhook policy above or tap a quick recipe to compile channel, triggers, filters, and privacy guardrails.",
        "webhook.ai.compiler.diff_title": "Compiled Rule Blueprint",
        "webhook.ai.compiler.field_name": "Rule Name",
        "webhook.ai.compiler.field_channel": "Channel",
        "webhook.ai.compiler.field_events": "Events",
        "webhook.ai.compiler.field_domains": "Domain Filter",
        "webhook.ai.compiler.field_keywords": "Keywords",
        "webhook.ai.compiler.field_privacy": "Privacy & Cooldown",
        "webhook.ai.compiler.any_filter": "Any",
        "webhook.ai.compiler.privacy_summary": "Mask OTP: %@ · Snippet: %@ · Cooldown: %lld s",
        "webhook.ai.compiler.on": "On",
        "webhook.ai.compiler.off": "Off",
        "webhook.ai.compiler.create_new": "Create Rule from Draft",
        "webhook.ai.compiler.apply_selected": "Apply to Selected Rule",
        "webhook.ai.compiler.applied_feedback": "Rule saved to Webhook Studio.",

        // Tab 2: Bilingual Alert Localizer
        "webhook.ai.localizer.sample_label": "Source Email",
        "webhook.ai.localizer.channel_label": "Channel",
        "webhook.ai.localizer.language_label": "Alert Language",
        "webhook.ai.localizer.format_label": "Format",
        "webhook.ai.localizer.glossary_pill": "%lld Glossary Terms Locked",
        "webhook.ai.localizer.generate_button": "Localize & Render",
        "webhook.ai.localizer.generating": "Localizing…",
        "webhook.ai.localizer.card_preview_title": "Chat Alert Card Preview",
        "webhook.ai.localizer.json_preview_title": "Sanitized Channel JSON Payload",
        "webhook.ai.localizer.pii_badge": "%lld Sensitive Token(s) Redacted",
        "webhook.ai.localizer.pii_clean": "No Secret/PII Leak",
        "webhook.ai.localizer.original_subject_label": "Original Subject",
        "webhook.ai.localizer.copy_json": "Copy JSON",
        "webhook.ai.localizer.copy_summary": "Copy Summary",
        "webhook.ai.localizer.copied": "Copied",
        "webhook.ai.localizer.source_lang_badge": "Source: %@",

        // Tab 3: Privacy & PII Audit
        "webhook.ai.audit.no_rule": "Select or create a webhook rule first to inspect its privacy posture.",
        "webhook.ai.audit.score_label": "Privacy Posture",
        "webhook.ai.audit.recommended_cooldown": "Recommended Cooldown: %lld s",
        "webhook.ai.audit.findings_title": "Security & Leak Findings",
        "webhook.ai.audit.all_clear_title": "All Privacy Guardrails Passed",
        "webhook.ai.audit.all_clear_detail": "OTP masking, HTTPS transport, and cooldown rate-limiting are properly configured.",
        "webhook.ai.audit.comparison_title": "Sample Payload Redaction Comparison",
        "webhook.ai.audit.raw_sample_label": "Raw Email Snippet (Before Redaction)",
        "webhook.ai.audit.redacted_sample_label": "Safe Redacted Snippet (%lld scrubbed)",
        "webhook.ai.audit.apply_all": "Apply All Safe Mitigations",
        "webhook.ai.audit.hardened_feedback": "Safe privacy mitigations applied.",

        // Audit Engine Headlines & Findings
        "webhook.ai.audit.headline_safe": "Strong privacy posture (%lld/100) — safe for outbound alerts.",
        "webhook.ai.audit.headline_warn": "Moderate risk (%lld/100) — %lld guardrail improvement(s) advised.",
        "webhook.ai.audit.headline_danger": "High leak risk (%lld/100) — %lld critical/high issue(s) found.",

        "webhook.ai.finding.unmasked_otp_critical.title": "Raw OTP Codes Exposed in Webhook",
        "webhook.ai.finding.unmasked_otp_critical.detail": "OTP detection is active while OTP masking is turned off, risking full 2FA code leakage into team chat.",
        "webhook.ai.finding.unmasked_otp_critical.action": "Enable OTP code masking (48••••) and disable raw snippet forwarding for OTP rules.",

        "webhook.ai.finding.unmasked_otp_high.title": "Message Snippet Unmasked for OTPs",
        "webhook.ai.finding.unmasked_otp_high.detail": "Including email snippets without OTP masking can leak verification codes embedded in body text.",
        "webhook.ai.finding.unmasked_otp_high.action": "Turn on Mask OTP Codes.",

        "webhook.ai.finding.insecure_http_critical.title": "Plaintext HTTP Endpoint Risk",
        "webhook.ai.finding.insecure_http_critical.detail": "Non-HTTPS or insecure HTTP opt-in exposes email metadata and secrets in transit.",
        "webhook.ai.finding.insecure_http_critical.action": "Enforce HTTPS and disable Allow local/LAN HTTP for remote hosts.",

        "webhook.ai.finding.insecure_http_local.title": "Local HTTP Transport Enabled",
        "webhook.ai.finding.insecure_http_local.detail": "Traffic stays on localhost/LAN without TLS encryption.",
        "webhook.ai.finding.insecure_http_local.action": "Prefer an HTTPS tunnel or reverse proxy when moving beyond localhost.",

        "webhook.ai.finding.missing_hmac.title": "Missing HMAC-SHA256 Signing Secret",
        "webhook.ai.finding.missing_hmac.detail": "Generic JSON receivers cannot verify X-Plume-Signature-256 authenticity without a shared secret.",
        "webhook.ai.finding.missing_hmac.action": "Add a strong HMAC signing secret in the Rule Editor.",

        "webhook.ai.finding.zero_cooldown.title": "Zero Cooldown (Webhook Flood Risk)",
        "webhook.ai.finding.zero_cooldown.detail": "New-message alerts with 0s cooldown can hit Slack/Discord rate limits during mail bursts.",
        "webhook.ai.finding.zero_cooldown.action": "Raise cooldown to at least 15 seconds.",

        "webhook.ai.finding.broad_snippet.title": "Unfiltered Raw Snippet Exfiltration",
        "webhook.ai.finding.broad_snippet.detail": "All new messages forward full snippets with no sender-domain or keyword filter.",
        "webhook.ai.finding.broad_snippet.action": "Disable Include Message Snippet or add sender/keyword filters.",

        "webhook.ai.finding.sample_pii.title": "Sensitive Secrets Detected in Sample Body",
        "webhook.ai.finding.sample_pii.detail": "Detected %lld sensitive token(s) (OTP, API key, IBAN, or card number) in the sample email snippet.",
        "webhook.ai.finding.sample_pii.action": "Scrub sensitive tokens before rendering third-party payloads.",
    ]

    public static let zhHans: [String: String] = [
        // Languages & Formats
        "webhook.ai.lang.en": "英文 (English)",
        "webhook.ai.lang.zh-Hans": "简体中文 (中文)",
        "webhook.ai.lang.ja": "日语 (日本語)",
        "webhook.ai.lang.ko": "韩语 (한국어)",
        "webhook.ai.lang.de": "德语 (Deutsch)",
        "webhook.ai.lang.fr": "法语 (Français)",
        "webhook.ai.lang.es": "西班牙语 (Español)",

        "webhook.ai.format.target_only": "仅目标语言",
        "webhook.ai.format.target_only_hint": "仅推送目标语言的精简告警摘要。",
        "webhook.ai.format.bilingual_stacked": "双语对照堆叠",
        "webhook.ai.format.bilingual_stacked_hint": "将译文摘要置顶，并在下方保留原始邮件主题。",

        // Severities
        "webhook.ai.severity.low": "安全",
        "webhook.ai.severity.medium": "中风险",
        "webhook.ai.severity.high": "高风险",
        "webhook.ai.severity.critical": "严重风险",

        // Header Button & Drawer
        "webhook.ai.header_button": "AI 双语告警架构师",
        "webhook.ai.drawer.title": "AI 隐私审计与双语告警守卫",
        "webhook.ai.drawer.subtitle": "实时扫描密钥/PII 泄漏风险，并一键编译多语种告警载荷。",
        "webhook.ai.drawer.score_badge": "%lld/100 · %@",
        "webhook.ai.drawer.no_findings": "当前规则未发现隐私泄漏或洪泛风险。",
        "webhook.ai.drawer.auto_harden": "一键安全加固",
        "webhook.ai.drawer.open_studio": "AI 双语架构师",
        "webhook.ai.drawer.pii_scrubbed": "预览已自动脱敏 %lld 处敏感信息",
        "webhook.ai.drawer.more_findings": "另有 %lld 项",

        // Studio Sheet Shell
        "webhook.ai.studio.title": "Webhook AI 双语告警与隐私脱敏工作室",
        "webhook.ai.studio.subtitle": "自然语言编译规则、生成多语种双语告警卡片，并执行 PII 泄漏审计。",
        "webhook.ai.studio.done": "完成",
        "webhook.ai.studio.tab.compiler": "自然语言规则编译",
        "webhook.ai.studio.tab.localizer": "双语告警本地化",
        "webhook.ai.studio.tab.audit": "隐私与 PII 审计",
        "webhook.ai.studio.badge_demo": "演示模式",
        "webhook.ai.studio.badge_live": "实时 AI",
        "webhook.ai.studio.badge_cached": "缓存命中",
        "webhook.ai.studio.ai_disabled_banner": "设置中尚未启用 AI 服务 — 当前使用离线确定性预览。",
        "webhook.ai.studio.open_ai_settings": "前往 AI 设置…",

        // Quick Presets
        "webhook.ai.preset.vipJapaneseSupplierSlack.chip": "日本 VIP 供应商延迟 → Slack",
        "webhook.ai.preset.vipJapaneseSupplierSlack.prompt": "当日本供应商（.jp）或 VIP 来信提到海关延迟（customs delay）或大额发票（invoice > $10k）时，用中英双语告警到 Slack，同时脱敏验证码与银行账号。",
        "webhook.ai.preset.otpMaskedBark.chip": "高危验证码脱敏推送 → Bark",
        "webhook.ai.preset.otpMaskedBark.prompt": "检测到 OTP 验证码时立即推送到 Bark iOS，强制脱敏验证码（5秒冷却）且绝不附带邮件正文片段。",
        "webhook.ai.preset.invoiceContractDiscord.chip": "发票与合同告警 → Discord",
        "webhook.ai.preset.invoiceContractDiscord.prompt": "当来自 .de 或 stripe.com 的重要邮件提到发票、NDA 或合同续签时通知 Discord，设置 30 秒冷却并脱敏敏感凭据。",

        // Tab 1: NL Rule Compiler
        "webhook.ai.compiler.prompt_label": "用自然语言描述告警策略（支持中文或英文）",
        "webhook.ai.compiler.prompt_placeholder": "例如：当日本供应商 (.jp) 或 VIP 提到清关延迟或大额发票时告警到 Slack，并脱敏 OTP 和银行卡号…",
        "webhook.ai.compiler.presets_label": "快捷策略模板",
        "webhook.ai.compiler.compile_button": "编译为规则",
        "webhook.ai.compiler.compiling": "编译中…",
        "webhook.ai.compiler.empty_hint": "输入中文或英文告警需求，或点击快捷模板，一键编译为通道、触发器、过滤词与隐私保护规则。",
        "webhook.ai.compiler.diff_title": "已编译规则蓝图",
        "webhook.ai.compiler.field_name": "规则名称",
        "webhook.ai.compiler.field_channel": "推送通道",
        "webhook.ai.compiler.field_events": "触发事件",
        "webhook.ai.compiler.field_domains": "发件域名过滤",
        "webhook.ai.compiler.field_keywords": "主题关键词",
        "webhook.ai.compiler.field_privacy": "隐私与冷却",
        "webhook.ai.compiler.any_filter": "不限",
        "webhook.ai.compiler.privacy_summary": "脱敏验证码: %@ · 携带正文: %@ · 冷却: %lld 秒",
        "webhook.ai.compiler.on": "开启",
        "webhook.ai.compiler.off": "关闭",
        "webhook.ai.compiler.create_new": "从草稿新建规则",
        "webhook.ai.compiler.apply_selected": "覆盖当前选中规则",
        "webhook.ai.compiler.applied_feedback": "规则已写入 Webhook 推送工坊。",

        // Tab 2: Bilingual Alert Localizer
        "webhook.ai.localizer.sample_label": "源邮件样本",
        "webhook.ai.localizer.channel_label": "目标通道",
        "webhook.ai.localizer.language_label": "告警语言",
        "webhook.ai.localizer.format_label": "展示格式",
        "webhook.ai.localizer.glossary_pill": "已锁定 %lld 条术语",
        "webhook.ai.localizer.generate_button": "生成双语告警",
        "webhook.ai.localizer.generating": "正在翻译与脱敏…",
        "webhook.ai.localizer.card_preview_title": "群聊告警卡片效果预览",
        "webhook.ai.localizer.json_preview_title": "脱敏后通道 JSON 载荷",
        "webhook.ai.localizer.pii_badge": "已脱敏 %lld 处敏感凭据",
        "webhook.ai.localizer.pii_clean": "无密钥/PII 泄漏",
        "webhook.ai.localizer.original_subject_label": "原始邮件主题",
        "webhook.ai.localizer.copy_json": "复制 JSON",
        "webhook.ai.localizer.copy_summary": "复制双语摘要",
        "webhook.ai.localizer.copied": "已复制",
        "webhook.ai.localizer.source_lang_badge": "源语言: %@",

        // Tab 3: Privacy & PII Audit
        "webhook.ai.audit.no_rule": "请先在左侧选择或创建一条 Webhook 规则以检查隐私状态。",
        "webhook.ai.audit.score_label": "隐私安全评分",
        "webhook.ai.audit.recommended_cooldown": "建议冷却间隔: %lld 秒",
        "webhook.ai.audit.findings_title": "安全与泄漏风险清单",
        "webhook.ai.audit.all_clear_title": "全部隐私安全护栏已就绪",
        "webhook.ai.audit.all_clear_detail": "验证码脱敏、HTTPS 传输与冷却防洪限制均配置妥当。",
        "webhook.ai.audit.comparison_title": "样本正文脱敏前后对比",
        "webhook.ai.audit.raw_sample_label": "原始邮件片段（脱敏前）",
        "webhook.ai.audit.redacted_sample_label": "脱敏后安全载荷（已净化 %lld 处）",
        "webhook.ai.audit.apply_all": "一键应用全部安全加固",
        "webhook.ai.audit.hardened_feedback": "已应用全部安全加固项。",

        // Audit Engine Headlines & Findings
        "webhook.ai.audit.headline_safe": "隐私配置稳健（%lld/100）— 可安全推送到外部通道。",
        "webhook.ai.audit.headline_warn": "存在中等风险（%lld/100）— 建议优化 %lld 项安全配置。",
        "webhook.ai.audit.headline_danger": "存在高危泄漏风险（%lld/100）— 发现 %lld 项严重/高危问题。",

        "webhook.ai.finding.unmasked_otp_critical.title": "Webhook 可能明文泄漏验证码",
        "webhook.ai.finding.unmasked_otp_critical.detail": "已启用验证码事件但未开启验证码脱敏，存在将完整动态码发送到群聊的高危风险。",
        "webhook.ai.finding.unmasked_otp_critical.action": "开启验证码脱敏（48••••）并关闭纯验证码规则的正文片段透传。",

        "webhook.ai.finding.unmasked_otp_high.title": "正文片段未启用 OTP 脱敏保护",
        "webhook.ai.finding.unmasked_otp_high.detail": "携带邮件正文且未开启验证码脱敏时，邮件中的动态验证码可能直接暴露。",
        "webhook.ai.finding.unmasked_otp_high.action": "开启「脱敏验证码」开关。",

        "webhook.ai.finding.insecure_http_critical.title": "存在明文 HTTP 传输风险",
        "webhook.ai.finding.insecure_http_critical.detail": "非 HTTPS 地址或局域网 HTTP 放行会导致邮件标题与凭据在传输中被窃听。",
        "webhook.ai.finding.insecure_http_critical.action": "改用 HTTPS 目标地址并关闭远程主机的本地 HTTP 放行。",

        "webhook.ai.finding.insecure_http_local.title": "已开启本机/局域网 HTTP 传输",
        "webhook.ai.finding.insecure_http_local.detail": "当前流量仅限 localhost/局域网明文传输。",
        "webhook.ai.finding.insecure_http_local.action": "跨主机部署时建议改为 HTTPS 反向代理或隧道。",

        "webhook.ai.finding.missing_hmac.title": "缺少 HMAC-SHA256 签名密钥",
        "webhook.ai.finding.missing_hmac.detail": "通用 JSON 接口未配置签名密钥，接收端无法校验 X-Plume-Signature-256 来源可信度。",
        "webhook.ai.finding.missing_hmac.action": "在规则编辑器中补充强随机 HMAC 签名密钥。",

        "webhook.ai.finding.zero_cooldown.title": "冷却时间为 0（存在告警洪泛风险）",
        "webhook.ai.finding.zero_cooldown.detail": "常规新邮件规则未设置冷却间隔，批量收信时极易触发 Slack/Discord 限流。",
        "webhook.ai.finding.zero_cooldown.action": "建议将冷却时间调高至至少 15 秒。",

        "webhook.ai.finding.broad_snippet.title": "无过滤条件的全量正文透传",
        "webhook.ai.finding.broad_snippet.detail": "所有新邮件均未设置域名或关键词过滤，且同时携带邮件正文向外推送。",
        "webhook.ai.finding.broad_snippet.action": "建议关闭「附带邮件片段」或补充发件域名/关键词过滤。",

        "webhook.ai.finding.sample_pii.title": "样本正文中检出敏感凭据或 PII",
        "webhook.ai.finding.sample_pii.detail": "在测试邮件样本中扫描到 %lld 处敏感信息（验证码、API Key、IBAN 或银行卡号）。",
        "webhook.ai.finding.sample_pii.action": "渲染第三方推送载荷前已自动替换为安全脱敏占位符。",
    ]

    public static func resolvedLocaleCode(from rawLocale: String) -> String {
        let lower = rawLocale.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower.hasPrefix("zh") {
            return "zh-Hans"
        }
        return "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        if resolved == "zh-Hans", let value = zhHans[key] {
            return value
        }
        return en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(
            format: template,
            locale: Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en"),
            arguments: args
        )
    }
}
