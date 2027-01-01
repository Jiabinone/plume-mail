import Foundation
import PlumeModels

public struct AiProviderPreset: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let baseUrl: String
    public let defaultProtocol: OpenAiProtocol
    public let suggestedModels: [String]
    public let requiresApiKey: Bool
    public let isLocal: Bool
    public let iconName: String

    public init(
        id: String, name: String, baseUrl: String, defaultProtocol: OpenAiProtocol,
        suggestedModels: [String], requiresApiKey: Bool, isLocal: Bool, iconName: String
    ) {
        self.id = id; self.name = name; self.baseUrl = baseUrl; self.defaultProtocol = defaultProtocol
        self.suggestedModels = suggestedModels; self.requiresApiKey = requiresApiKey
        self.isLocal = isLocal; self.iconName = iconName
    }

    public func localizedName(localeCode: String) -> String {
        AiProviderPresetL10n.string("ai_preset.name.\(id)", localeCode: localeCode)
    }
}

public enum AiEndpointPrivacyScope: String, Codable, Sendable, Equatable, CaseIterable {
    case localOnDevice
    case privateLan
    case cloudHttps
    case insecureRemoteHttp
    case invalidOrEmpty

    public var isEndpointValid: Bool {
        self != .invalidOrEmpty
    }

    public var allowsKeylessAuth: Bool {
        self == .localOnDevice
    }

    public var iconName: String {
        switch self {
        case .localOnDevice: "checkmark.shield.fill"
        case .privateLan: "network"
        case .cloudHttps: "lock.fill"
        case .insecureRemoteHttp: "exclamationmark.triangle.fill"
        case .invalidOrEmpty: "questionmark.circle"
        }
    }
}

public struct AiConfigReadiness: Equatable, Sendable {
    public let endpointValid: Bool
    public let authSatisfied: Bool
    public let modelConfigured: Bool
    public let isReady: Bool
    public let privacyScope: AiEndpointPrivacyScope
    public let hostDisplay: String
}

public enum AiProviderPresetEngine: Sendable {
    public static let presets: [AiProviderPreset] = [
        AiProviderPreset(
            id: "ollama",
            name: "Ollama",
            baseUrl: "http://127.0.0.1:11434/v1",
            defaultProtocol: .chatCompletions,
            suggestedModels: ["qwen2.5:7b", "llama3.2:latest", "gemma3:4b"],
            requiresApiKey: false,
            isLocal: true,
            iconName: "desktopcomputer"
        ),
        AiProviderPreset(
            id: "lm_studio",
            name: "LM Studio",
            baseUrl: "http://127.0.0.1:1234/v1",
            defaultProtocol: .chatCompletions,
            suggestedModels: ["local-model", "qwen2.5-7b-instruct"],
            requiresApiKey: false,
            isLocal: true,
            iconName: "cpu"
        ),
        AiProviderPreset(
            id: "openai",
            name: "OpenAI",
            baseUrl: "https://api.openai.com/v1",
            defaultProtocol: .responses,
            suggestedModels: ["gpt-4.1-mini", "gpt-4o-mini", "o4-mini"],
            requiresApiKey: true,
            isLocal: false,
            iconName: "sparkles"
        ),
        AiProviderPreset(
            id: "deepseek",
            name: "DeepSeek",
            baseUrl: "https://api.deepseek.com/v1",
            defaultProtocol: .chatCompletions,
            suggestedModels: ["deepseek-chat", "deepseek-reasoner"],
            requiresApiKey: true,
            isLocal: false,
            iconName: "brain.head.profile"
        ),
        AiProviderPreset(
            id: "gemini",
            name: "Gemini",
            baseUrl: "https://generativelanguage.googleapis.com/v1beta/openai",
            defaultProtocol: .chatCompletions,
            suggestedModels: ["gemini-2.5-flash", "gemini-2.5-pro"],
            requiresApiKey: true,
            isLocal: false,
            iconName: "wand.and.stars"
        ),
        AiProviderPreset(
            id: "openrouter",
            name: "OpenRouter",
            baseUrl: "https://openrouter.ai/api/v1",
            defaultProtocol: .chatCompletions,
            suggestedModels: ["openai/gpt-4.1-mini", "anthropic/claude-sonnet-4"],
            requiresApiKey: true,
            isLocal: false,
            iconName: "arrow.triangle.branch"
        ),
        AiProviderPreset(
            id: "groq",
            name: "Groq",
            baseUrl: "https://api.groq.com/openai/v1",
            defaultProtocol: .chatCompletions,
            suggestedModels: ["llama-3.3-70b-versatile", "qwen-qwq-32b"],
            requiresApiKey: true,
            isLocal: false,
            iconName: "bolt.fill"
        ),
    ]

    private static let knownDefaultModels: Set<String> = {
        var set = Set(presets.flatMap(\.suggestedModels))
        set.insert("gpt-4o-mini")
        return set
    }()

    public static func detectPreset(forBaseUrl rawBaseUrl: String) -> AiProviderPreset? {
        guard let target = normalizedEndpointKey(rawBaseUrl, mapLocalhost: true) else {
            return nil
        }
        return presets.first { normalizedEndpointKey($0.baseUrl, mapLocalhost: true) == target }
    }

    public static func classifyEndpointPrivacy(baseUrl rawBaseUrl: String) -> AiEndpointPrivacyScope {
        guard let parsed = parseHttpEndpoint(rawBaseUrl) else {
            return .invalidOrEmpty
        }
        if isLocalHost(parsed.host) {
            return .localOnDevice
        }
        if isPrivateLanHost(parsed.host) {
            return .privateLan
        }
        if parsed.scheme == "https" {
            return .cloudHttps
        }
        return .insecureRemoteHttp
    }

    public static func evaluateReadiness(
        baseUrl: String,
        model: String,
        hasStoredApiKey: Bool,
        apiKeyInput: String
    ) -> AiConfigReadiness {
        let scope = classifyEndpointPrivacy(baseUrl: baseUrl)
        let endpointValid = scope.isEndpointValid
        let hasKey = hasStoredApiKey || !apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let authSatisfied = scope.allowsKeylessAuth || hasKey
        let modelConfigured = !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hostDisplay = parseHttpEndpoint(baseUrl)?.hostDisplay ?? ""
        return AiConfigReadiness(
            endpointValid: endpointValid,
            authSatisfied: authSatisfied,
            modelConfigured: modelConfigured,
            isReady: endpointValid && authSatisfied && modelConfigured,
            privacyScope: scope,
            hostDisplay: hostDisplay
        )
    }

    public static func applyPreset(
        _ preset: AiProviderPreset,
        currentModel: String
    ) -> (baseUrl: String, apiProtocol: OpenAiProtocol, model: String) {
        let trimmedModel = currentModel.trimmingCharacters(in: .whitespacesAndNewlines)
        let nextModel: String
        if trimmedModel.isEmpty || knownDefaultModels.contains(trimmedModel) {
            nextModel = preset.suggestedModels.first ?? trimmedModel
        } else {
            nextModel = currentModel
        }
        return (preset.baseUrl, preset.defaultProtocol, nextModel)
    }

    @discardableResult
    public static func applyDemoPresetIfDefault(
        _ config: inout AiConfig,
        isDemo: Bool,
        hasUnsavedChanges: Bool
    ) -> Bool {
        guard isDemo, !hasUnsavedChanges, !config.enabled,
              config.baseUrl == "https://api.openai.com/v1",
              config.model == "gpt-4o-mini",
              let ollama = presets.first
        else { return false }
        config.enabled = true
        config.backend = .api
        config.baseUrl = ollama.baseUrl
        config.apiProtocol = ollama.defaultProtocol
        if let firstModel = ollama.suggestedModels.first {
            config.model = firstModel
        }
        return true
    }

    // MARK: - URL Parsing & IPv4 Helpers

    private struct ParsedEndpoint {
        let scheme: String
        let host: String
        let port: Int?
        let path: String

        var hostDisplay: String {
            if let port {
                return host.contains(":") ? "[\(host)]:\(port)" : "\(host):\(port)"
            }
            return host
        }
    }

    private static func parseHttpEndpoint(_ raw: String) -> ParsedEndpoint? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let components = URLComponents(string: trimmed),
              let rawScheme = components.scheme?.lowercased(),
              rawScheme == "http" || rawScheme == "https",
              let rawHost = components.host
        else { return nil }

        let cleanHost = rawHost
            .trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            .lowercased()
        guard !cleanHost.isEmpty, !cleanHost.contains(where: { $0.isWhitespace }) else { return nil }

        var path = components.path
        while path.hasSuffix("/") {
            path.removeLast()
        }

        return ParsedEndpoint(
            scheme: rawScheme,
            host: cleanHost,
            port: components.port,
            path: path.lowercased()
        )
    }

    private static func normalizedEndpointKey(_ raw: String, mapLocalhost: Bool) -> String? {
        guard let parsed = parseHttpEndpoint(raw) else { return nil }
        let host = (mapLocalhost && parsed.host == "localhost") ? "127.0.0.1" : parsed.host
        let isDefaultPort = (parsed.scheme == "http" && parsed.port == 80)
            || (parsed.scheme == "https" && parsed.port == 443)
        let portSuffix = (parsed.port != nil && !isDefaultPort) ? ":\(parsed.port!)" : ""
        return "\(parsed.scheme)://\(host)\(portSuffix)\(parsed.path)"
    }

    private static func isLocalHost(_ host: String) -> Bool {
        if host == "localhost"
            || host.hasSuffix(".localhost")
            || host == "::1"
            || host == "0:0:0:0:0:0:0:1"
            || host.hasSuffix(".local")
        {
            return true
        }
        if let octets = parseIPv4(host), octets[0] == 127 {
            return true
        }
        return false
    }

    private static func isPrivateLanHost(_ host: String) -> Bool {
        if let octets = parseIPv4(host) {
            if octets[0] == 10 { return true }
            if octets[0] == 172, (16...31).contains(octets[1]) { return true }
            if octets[0] == 192, octets[1] == 168 { return true }
            if octets[0] == 100, (64...127).contains(octets[1]) { return true }
        }
        return false
    }

    private static func parseIPv4(_ host: String) -> [UInt8]? {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var octets: [UInt8] = []
        octets.reserveCapacity(4)
        for part in parts {
            guard !part.isEmpty, let value = UInt8(part) else { return nil }
            octets.append(value)
        }
        return octets
    }
}
