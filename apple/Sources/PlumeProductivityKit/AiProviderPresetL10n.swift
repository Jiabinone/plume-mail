import Foundation
import PlumeModels

/// Bilingual English and Simplified Chinese localization table for AI provider presets,
/// endpoint privacy scope badges, and configuration readiness indicators.
public enum AiProviderPresetL10n: Sendable {
    public static let enTable: [String: String] = [
        "ai_preset.strip.title": "Quick Provider Presets",
        "ai_preset.badge.local": "On-Device",
        "ai_preset.badge.cloud": "Cloud",
        "ai_preset.badge.key_optional": "No Key Needed",
        "ai_preset.badge.key_required": "Key Required",
        "ai_preset.name.ollama": "Ollama",
        "ai_preset.name.lm_studio": "LM Studio",
        "ai_preset.name.openai": "OpenAI",
        "ai_preset.name.deepseek": "DeepSeek",
        "ai_preset.name.gemini": "Gemini",
        "ai_preset.name.openrouter": "OpenRouter",
        "ai_preset.name.groq": "Groq",
        "ai_preset.models.matched_format": "Suggested for %@",
        "ai_preset.models.custom_hint": "Custom endpoint — enter any OpenAI-compatible model ID below.",
        "ai_preset.privacy.local.title": "100% On-Device · No External Traffic",
        "ai_preset.privacy.local.subtitle": "Requests stay on loopback or .local device (%@). Email content never leaves this Mac.",
        "ai_preset.privacy.lan.title": "Private LAN Endpoint",
        "ai_preset.privacy.lan.subtitle": "Traffic stays within private network %@ (RFC 1918 / Tailscale).",
        "ai_preset.privacy.cloud.title": "Encrypted Cloud API (HTTPS)",
        "ai_preset.privacy.cloud.subtitle": "Email snippets are transmitted over TLS to %@.",
        "ai_preset.privacy.insecure_http.title": "Unencrypted HTTP — Switch to HTTPS",
        "ai_preset.privacy.insecure_http.subtitle": "Remote host %@ uses plaintext http://. API keys and email content may be exposed.",
        "ai_preset.privacy.invalid.title": "Invalid or Empty Endpoint URL",
        "ai_preset.privacy.invalid.subtitle": "Enter a valid http:// or https:// base URL, or pick a preset above.",
        "ai_preset.readiness.endpoint": "Endpoint",
        "ai_preset.readiness.auth": "Auth",
        "ai_preset.readiness.auth_optional": "Auth (Optional)",
        "ai_preset.readiness.model": "Model",
        "ai_preset.readiness.ready": "Ready",
        "ai_preset.readiness.incomplete": "Needs Setup",
        "ai_preset.a11y.preset_button": "Apply %@ preset",
    ]

    public static let zhHansTable: [String: String] = [
        "ai_preset.strip.title": "一键服务商预设",
        "ai_preset.badge.local": "本地",
        "ai_preset.badge.cloud": "云端",
        "ai_preset.badge.key_optional": "免 API Key",
        "ai_preset.badge.key_required": "需 API Key",
        "ai_preset.name.ollama": "Ollama",
        "ai_preset.name.lm_studio": "LM Studio",
        "ai_preset.name.openai": "OpenAI",
        "ai_preset.name.deepseek": "DeepSeek",
        "ai_preset.name.gemini": "Gemini",
        "ai_preset.name.openrouter": "OpenRouter",
        "ai_preset.name.groq": "Groq",
        "ai_preset.models.matched_format": "%@ 推荐模型",
        "ai_preset.models.custom_hint": "自定义端点 — 可在下方手动输入任意 OpenAI 兼容模型 ID。",
        "ai_preset.privacy.local.title": "100% 本地推理 · 邮件内容不出本机",
        "ai_preset.privacy.local.subtitle": "请求仅发往本机回环或 .local 地址（%@），邮件内容零外部传输。",
        "ai_preset.privacy.lan.title": "局域网 / 内网私有端点",
        "ai_preset.privacy.lan.subtitle": "流量仅在私有内网节点（%@）间流转（RFC 1918 / Tailscale）。",
        "ai_preset.privacy.cloud.title": "加密云端 API（HTTPS）",
        "ai_preset.privacy.cloud.subtitle": "邮件片段将通过 TLS 加密传输至云端服务 %@。",
        "ai_preset.privacy.insecure_http.title": "未加密 HTTP — 请改用 HTTPS",
        "ai_preset.privacy.insecure_http.subtitle": "远程主机 %@ 使用明文 http://，API Key 与邮件正文存在明文泄露风险。",
        "ai_preset.privacy.invalid.title": "端点 URL 无效或为空",
        "ai_preset.privacy.invalid.subtitle": "请输入有效的 http:// 或 https:// 接口地址，或点击上方服务商预设。",
        "ai_preset.readiness.endpoint": "接口",
        "ai_preset.readiness.auth": "鉴权",
        "ai_preset.readiness.auth_optional": "鉴权（免密）",
        "ai_preset.readiness.model": "模型",
        "ai_preset.readiness.ready": "已就绪",
        "ai_preset.readiness.incomplete": "待完善",
        "ai_preset.a11y.preset_button": "应用 %@ 预设",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
