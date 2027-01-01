import Foundation
import PlumeModels

/// Bilingual English and Simplified Chinese localization table for AI provider presets,
/// endpoint privacy scope badges, and configuration readiness indicators.
public enum AiProviderPresetL10n: Sendable {
    public static let enTable: [String: String] = [
        "ai_preset.strip.title": "Quick Provider Presets",
        "ai_preset.badge.local": "On-Device",
        "ai_preset.badge.cloud": "Cloud",
        "ai_preset.badge.key_optional": "Key Optional",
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
        "ai_preset.privacy.local.title": "Loopback Address",
        "ai_preset.privacy.target.subtitle": "Requests target %@.",
        "ai_preset.privacy.local_network.title": "Local Network Address",
        "ai_preset.privacy.lan.title": "Private Network Address",
        "ai_preset.privacy.cloud.title": "HTTPS Service Address",
        "ai_preset.privacy.insecure_http.title": "Unencrypted HTTP",
        "ai_preset.privacy.insecure_http.subtitle": "%@ uses HTTP. Keys and email content may be exposed.",
        "ai_preset.privacy.invalid.title": "Service Address Needed",
        "ai_preset.privacy.invalid.subtitle": "Enter a valid HTTP or HTTPS service address.",
        "ai_preset.readiness.endpoint": "Endpoint",
        "ai_preset.readiness.auth": "Auth",
        "ai_preset.readiness.auth_optional": "Auth (Optional)",
        "ai_preset.readiness.model": "Model",
        "ai_preset.readiness.ready": "Configured",
        "ai_preset.readiness.incomplete": "Needs Setup",
        "ai_preset.a11y.preset_button": "Apply %@ preset",
    ]

    public static let zhHansTable: [String: String] = [
        "ai_preset.strip.title": "一键服务商预设",
        "ai_preset.badge.local": "本地",
        "ai_preset.badge.cloud": "云端",
        "ai_preset.badge.key_optional": "密钥可选",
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
        "ai_preset.privacy.local.title": "本机回环地址",
        "ai_preset.privacy.target.subtitle": "请求目标为 %@。",
        "ai_preset.privacy.local_network.title": "局域网地址",
        "ai_preset.privacy.lan.title": "私有网络地址",
        "ai_preset.privacy.cloud.title": "HTTPS 服务地址",
        "ai_preset.privacy.insecure_http.title": "未加密的 HTTP",
        "ai_preset.privacy.insecure_http.subtitle": "%@ 使用 HTTP，密钥和邮件内容可能泄露。",
        "ai_preset.privacy.invalid.title": "需要服务地址",
        "ai_preset.privacy.invalid.subtitle": "请输入有效的 HTTP 或 HTTPS 服务地址。",
        "ai_preset.readiness.endpoint": "接口",
        "ai_preset.readiness.auth": "鉴权",
        "ai_preset.readiness.auth_optional": "鉴权可选",
        "ai_preset.readiness.model": "模型",
        "ai_preset.readiness.ready": "配置齐全",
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
