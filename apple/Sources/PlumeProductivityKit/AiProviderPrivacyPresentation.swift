package struct AiProviderPrivacyPresentation {
    package let displayScope: AiEndpointPrivacyScope
    package let title: String
    package let subtitle: String

    package init(readiness: AiConfigReadiness, localeCode: String) {
        let host = readiness.hostDisplay
        let titleKey: String
        let subtitleKey: String

        // .local 与回环共用鉴权规则。这里只按脱敏后的主机名区分展示。
        displayScope = if readiness.privacyScope == .localOnDevice,
                          host.split(separator: ":", maxSplits: 1).first?.hasSuffix(".local") == true {
            .privateLan
        } else {
            readiness.privacyScope
        }

        switch displayScope {
        case .localOnDevice:
            titleKey = "ai_preset.privacy.local.title"
            subtitleKey = "ai_preset.privacy.target.subtitle"
        case .privateLan:
            titleKey = readiness.privacyScope == .localOnDevice
                ? "ai_preset.privacy.local_network.title"
                : "ai_preset.privacy.lan.title"
            subtitleKey = "ai_preset.privacy.target.subtitle"
        case .cloudHttps:
            titleKey = "ai_preset.privacy.cloud.title"
            subtitleKey = "ai_preset.privacy.target.subtitle"
        case .insecureRemoteHttp:
            titleKey = "ai_preset.privacy.insecure_http.title"
            subtitleKey = "ai_preset.privacy.insecure_http.subtitle"
        case .invalidOrEmpty:
            titleKey = "ai_preset.privacy.invalid.title"
            subtitleKey = "ai_preset.privacy.invalid.subtitle"
        }

        title = AiProviderPresetL10n.string(titleKey, localeCode: localeCode)
        subtitle = host.isEmpty
            ? AiProviderPresetL10n.string(subtitleKey, localeCode: localeCode)
            : AiProviderPresetL10n.format(subtitleKey, localeCode: localeCode, host)
    }
}
