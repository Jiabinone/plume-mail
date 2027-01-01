import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// Event Webhook Notifier Studio, SSRF validation feedback, and Delivery Audit Logs.
public enum WebhookNotifierL10n {
    public static let en: [String: String] = [
        // Channels
        "webhook.channel.generic_json": "Generic JSON (HMAC)",
        "webhook.channel.slack": "Slack",
        "webhook.channel.discord": "Discord",
        "webhook.channel.bark": "Bark (iOS)",
        "webhook.channel.ntfy": "ntfy",

        // Events
        "webhook.event.new_message": "New Message",
        "webhook.event.vip_message": "VIP Sender",
        "webhook.event.otp_detected": "OTP Code",

        // URL Validation
        "webhook.validation.valid": "Endpoint URL verified",
        "webhook.validation.empty_url": "Enter an HTTPS endpoint URL.",
        "webhook.validation.invalid_url": "Invalid URL format.",
        "webhook.validation.userinfo_forbidden": "Embedded credentials (user:pass@host) are forbidden.",
        "webhook.validation.unsupported_scheme": "Only https:// (or opt-in local http://) endpoints are allowed.",
        "webhook.validation.missing_host": "Endpoint URL must include a hostname.",
        "webhook.validation.metadata_forbidden": "Cloud metadata and link-local hosts are blocked for SSRF protection.",
        "webhook.validation.public_http_forbidden": "Plaintext http:// is blocked on public hosts; use https://.",
        "webhook.validation.local_http_requires_opt_in": "Enable \"Allow local/LAN HTTP\" to use http:// on localhost or private LAN hosts.",

        // Settings Card
        "webhook.card.section": "OUTBOUND WEBHOOKS & PUSH",
        "webhook.card.title": "Webhook Notifier Studio",
        "webhook.card.subtitle": "Dispatch real-time alerts to Slack, Discord, Bark, ntfy, or HMAC-signed JSON endpoints.",
        "webhook.card.footer": "Webhooks stay 100% offline in Demo Mode, redact OTPs by default, and enforce SSRF guardrails.",
        "webhook.card.configure": "Configure Webhooks…",
        "webhook.card.pill_enabled": "%lld Active",
        "webhook.card.pill_disabled": "No Active Rules",
        "webhook.card.pill_demo": "Demo Mode (Simulated)",
        "webhook.card.pill_last_ok": "Last: HTTP %lld · %lld ms",
        "webhook.card.pill_last_sim": "Last: Simulated · %lld ms",
        "webhook.card.pill_last_err": "Last Delivery Failed",
        "webhook.card.pill_ready": "Ready",

        // Studio Sheet Header & Tabs
        "webhook.studio.title": "Webhook Notifier Studio",
        "webhook.studio.subtitle": "Configure outbound alert channels, SSRF guardrails, HMAC signatures, and delivery audit logs.",
        "webhook.studio.tab_rules": "Rules",
        "webhook.studio.tab_logs": "Delivery Logs",
        "webhook.studio.demo_banner": "Demo Mode — Outbound network calls are disabled; Test Pings return simulated 200 OK logs.",
        "webhook.studio.done": "Done",

        // Sidebar
        "webhook.studio.new_rule": "New Rule",
        "webhook.studio.empty_rules": "No webhook rules configured yet.",
        "webhook.studio.delete_rule": "Delete Rule",
        "webhook.studio.toggle_rule_help": "Enable or pause this webhook rule",
        "webhook.studio.empty_selection": "Select a rule or create a new one to configure outbound delivery.",

        // Rule Editor
        "webhook.editor.section_basics": "CHANNEL & ENDPOINT",
        "webhook.editor.rule_name": "Rule Name",
        "webhook.editor.rule_name_placeholder": "e.g. VIP Alerts to Bark",
        "webhook.editor.enabled": "Rule Enabled",
        "webhook.editor.channel": "Channel",
        "webhook.editor.endpoint": "Endpoint URL",
        "webhook.editor.allow_local_http": "Allow local / LAN HTTP",
        "webhook.editor.allow_local_http_hint": "Permits http:// only for localhost, .local, and RFC1918 private subnets.",
        "webhook.editor.signing_secret": "HMAC Signing Secret",
        "webhook.editor.signing_secret_placeholder": "Optional secret for X-Plume-Signature-256",
        "webhook.editor.signing_secret_hint": "Signs timestamp.body with HMAC-SHA256. Never written to delivery logs.",

        "webhook.editor.section_triggers": "TRIGGERS & FILTERS",
        "webhook.editor.events": "Events",
        "webhook.editor.accounts": "Accounts (empty = all)",
        "webhook.editor.accounts_all": "All Accounts",
        "webhook.editor.categories": "Categories (empty = all)",
        "webhook.editor.categories_all": "All Categories",
        "webhook.editor.sender_filter": "Sender / Domain Filter",
        "webhook.editor.sender_filter_placeholder": "e.g. stripe.com, github.com",
        "webhook.editor.subject_filter": "Subject Keywords",
        "webhook.editor.subject_filter_placeholder": "e.g. P0, incident, invoice",

        "webhook.editor.section_privacy": "PRIVACY & RATE LIMIT",
        "webhook.editor.include_snippet": "Include Message Snippet",
        "webhook.editor.include_snippet_hint": "Off by default to keep email body previews private.",
        "webhook.editor.mask_otp": "Redact OTP Codes (48••••)",
        "webhook.editor.mask_otp_hint": "Keeps only the first 2 characters of detected verification codes.",
        "webhook.editor.cooldown": "Cooldown (sec)",
        "webhook.editor.cooldown_unit": "%lld s",

        // Payload Preview & Ping
        "webhook.preview.title": "Payload Preview",
        "webhook.preview.sample_event": "Sample Event",
        "webhook.preview.masked_host": "Log Host: %@",
        "webhook.preview.invalid_endpoint": "Fix the endpoint URL to preview the outbound request.",
        "webhook.ping.button": "Send Test Ping",
        "webhook.ping.sending": "Sending…",
        "webhook.ping.success": "Delivered HTTP %lld (%lld ms)",
        "webhook.ping.simulated": "Simulated 200 OK (%lld ms · Demo)",
        "webhook.ping.failed": "Failed: %@",
        "webhook.ping.invalid_rule": "Endpoint URL is invalid.",

        // Logs Tab
        "webhook.logs.count": "%lld Delivery Records (Max 100)",
        "webhook.logs.clear": "Clear Logs",
        "webhook.logs.empty_title": "No Delivery Logs Yet",
        "webhook.logs.empty_subtitle": "Send a Test Ping or receive matching mail events to record outbound delivery telemetry.",
        "webhook.logs.status_simulated": "SIMULATED",
        "webhook.logs.status_ok": "OK",
        "webhook.logs.status_failed": "FAILED",
        "webhook.logs.http_code": "HTTP %lld",
        "webhook.logs.latency": "%lld ms",
    ]

    public static let zhHans: [String: String] = [
        // Channels
        "webhook.channel.generic_json": "通用 JSON (HMAC)",
        "webhook.channel.slack": "Slack",
        "webhook.channel.discord": "Discord",
        "webhook.channel.bark": "Bark (iOS)",
        "webhook.channel.ntfy": "ntfy",

        // Events
        "webhook.event.new_message": "常规新邮件",
        "webhook.event.vip_message": "VIP 来信",
        "webhook.event.otp_detected": "验证码检测",

        // URL Validation
        "webhook.validation.valid": "目标地址校验通过",
        "webhook.validation.empty_url": "请输入 HTTPS 目标地址。",
        "webhook.validation.invalid_url": "URL 格式无效。",
        "webhook.validation.userinfo_forbidden": "禁止在 URL 中内嵌凭据（user:pass@host）。",
        "webhook.validation.unsupported_scheme": "仅允许 https://（或显式授权的本地 http://）协议。",
        "webhook.validation.missing_host": "目标地址必须包含有效主机名。",
        "webhook.validation.metadata_forbidden": "出于 SSRF 安全防护，禁止访问云元数据与链路本地地址。",
        "webhook.validation.public_http_forbidden": "公网地址禁止明文 http://，请改用 https://。",
        "webhook.validation.local_http_requires_opt_in": "请先开启「允许本机 / 局域网 HTTP」再使用本地 http:// 地址。",

        // Settings Card
        "webhook.card.section": "实时出站 WEBHOOK 与多通道推送",
        "webhook.card.title": "Webhook 推送工坊",
        "webhook.card.subtitle": "将高优邮件、VIP 来信与验证码实时推送到 Slack、Discord、Bark、ntfy 或 HMAC 签名接口。",
        "webhook.card.footer": "演示模式下 100% 离线零外发；默认脱敏验证码并启用 SSRF 安全护栏。",
        "webhook.card.configure": "配置推送规则…",
        "webhook.card.pill_enabled": "%lld 条已启用",
        "webhook.card.pill_disabled": "未启用规则",
        "webhook.card.pill_demo": "演示模式（模拟投递）",
        "webhook.card.pill_last_ok": "最近: HTTP %lld · %lld ms",
        "webhook.card.pill_last_sim": "最近: 模拟成功 · %lld ms",
        "webhook.card.pill_last_err": "最近一次投递失败",
        "webhook.card.pill_ready": "就绪",

        // Studio Sheet Header & Tabs
        "webhook.studio.title": "Webhook 推送工坊",
        "webhook.studio.subtitle": "管理出站告警通道、SSRF 安全护栏、HMAC 签名校验与投递审计日志。",
        "webhook.studio.tab_rules": "规则配置",
        "webhook.studio.tab_logs": "投递日志",
        "webhook.studio.demo_banner": "演示模式 — 已禁止真实出站请求；发送测试 Ping 将生成 200 OK 模拟日志。",
        "webhook.studio.done": "完成",

        // Sidebar
        "webhook.studio.new_rule": "新建规则",
        "webhook.studio.empty_rules": "尚未配置任何 Webhook 规则。",
        "webhook.studio.delete_rule": "删除规则",
        "webhook.studio.toggle_rule_help": "启用或暂停此 Webhook 规则",
        "webhook.studio.empty_selection": "请选择左侧规则或新建规则以配置出站推送。",

        // Rule Editor
        "webhook.editor.section_basics": "推送通道与目标地址",
        "webhook.editor.rule_name": "规则名称",
        "webhook.editor.rule_name_placeholder": "例如：VIP 来信推送 Bark",
        "webhook.editor.enabled": "启用规则",
        "webhook.editor.channel": "推送通道",
        "webhook.editor.endpoint": "Endpoint URL",
        "webhook.editor.allow_local_http": "允许本机 / 局域网 HTTP",
        "webhook.editor.allow_local_http_hint": "仅对 localhost、.local 及 RFC1918 私网地址放行 http://。",
        "webhook.editor.signing_secret": "HMAC 签名密钥",
        "webhook.editor.signing_secret_placeholder": "可选，用于生成 X-Plume-Signature-256",
        "webhook.editor.signing_secret_hint": "对 timestamp.body 计算 HMAC-SHA256 签名，日志永不保存密钥。",

        "webhook.editor.section_triggers": "触发事件与过滤条件",
        "webhook.editor.events": "触发事件",
        "webhook.editor.accounts": "限定账号（留空表示全部）",
        "webhook.editor.accounts_all": "全部账号",
        "webhook.editor.categories": "限定分类（留空表示全部）",
        "webhook.editor.categories_all": "全部分类",
        "webhook.editor.sender_filter": "发件人 / 域名过滤",
        "webhook.editor.sender_filter_placeholder": "例如：stripe.com, github.com",
        "webhook.editor.subject_filter": "主题关键词过滤",
        "webhook.editor.subject_filter_placeholder": "例如：P0, incident, 发票",

        "webhook.editor.section_privacy": "隐私脱敏与速率限制",
        "webhook.editor.include_snippet": "包含邮件摘要正文",
        "webhook.editor.include_snippet_hint": "默认关闭，防止邮件正文摘要外发。",
        "webhook.editor.mask_otp": "脱敏验证码 (48••••)",
        "webhook.editor.mask_otp_hint": "仅保留验证码前 2 位，其余字符替换为 •。",
        "webhook.editor.cooldown": "冷却窗口（秒）",
        "webhook.editor.cooldown_unit": "%lld 秒",

        // Payload Preview & Ping
        "webhook.preview.title": "载荷实时预览",
        "webhook.preview.sample_event": "模拟事件",
        "webhook.preview.masked_host": "日志脱敏主机: %@",
        "webhook.preview.invalid_endpoint": "请先修复有效的目标 URL 以预览出站请求。",
        "webhook.ping.button": "发送测试 Ping",
        "webhook.ping.sending": "发送中…",
        "webhook.ping.success": "投递成功 HTTP %lld (%lld ms)",
        "webhook.ping.simulated": "模拟 200 OK (%lld ms · 演示模式)",
        "webhook.ping.failed": "投递失败：%@",
        "webhook.ping.invalid_rule": "目标 Endpoint URL 无效。",

        // Logs Tab
        "webhook.logs.count": "共 %lld 条投递记录（上限 100 条）",
        "webhook.logs.clear": "清空日志",
        "webhook.logs.empty_title": "暂无投递日志",
        "webhook.logs.empty_subtitle": "发送测试 Ping 或收到匹配邮件事件后，此处将记录脱敏投递状态与耗时。",
        "webhook.logs.status_simulated": "模拟",
        "webhook.logs.status_ok": "成功",
        "webhook.logs.status_failed": "失败",
        "webhook.logs.http_code": "HTTP %lld",
        "webhook.logs.latency": "%lld ms",
    ]

    public static var allKeys: Set<String> {
        Set(en.keys)
    }

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        let normalized = localeCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if normalized == "zh"
            || normalized.hasPrefix("zh-hans")
            || normalized.hasPrefix("zh-cn")
            || normalized.hasPrefix("zh-sg")
        {
            return "zh-Hans"
        }
        return "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHans : en
        return table[key] ?? en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }
}
