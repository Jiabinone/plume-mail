import Foundation

public enum AiBackend: String, Codable, Sendable, CaseIterable, Identifiable {
    case api = "api"
    case cli = "cli"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("settings.ai.backend.\(rawValue)", localeCode: localeCode)
    }
}

public enum OpenAiProtocol: String, Codable, Sendable, CaseIterable, Identifiable {
    case auto = "auto"
    case chatCompletions = "chat_completions"
    case responses = "responses"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("settings.ai.protocol.\(rawValue)", localeCode: localeCode)
    }
}

public enum ReasoningEffort: String, Codable, Sendable, CaseIterable, Identifiable {
    case defaultValue = "default"
    case none = "none"
    case low = "low"
    case medium = "medium"
    case high = "high"
    case xhigh = "xhigh"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("settings.ai.reasoning.\(rawValue)", localeCode: localeCode)
    }
}

public enum AiCliPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case agy = "agy"
    case codex = "codex"
    case custom = "custom"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("settings.ai.cli_preset.\(rawValue)", localeCode: localeCode)
    }
}

public enum AiCliProtocol: String, Codable, Sendable, CaseIterable, Identifiable {
    case acpFirst = "acp_first"
    case acp = "acp"
    case headless = "headless"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("settings.ai.cli_protocol.\(rawValue)", localeCode: localeCode)
    }
}

public enum AiOutputLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case followTarget = "follow_target"
    case auto = "auto"
    case zhHans = "zh-CN"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case fr = "fr"
    case de = "de"
    case es = "es"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .followTarget:
            return L10n.string("settings.ai.output_language.follow_target", localeCode: localeCode)
        case .auto:
            return L10n.string("settings.ai.output_language.auto", localeCode: localeCode)
        case .zhHans: return "简体中文"
        case .en: return "English"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .fr: return "Français"
        case .de: return "Deutsch"
        case .es: return "Español"
        }
    }

    public static func from(code: String) -> AiOutputLanguage {
        let norm = code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if norm.isEmpty || norm == "follow-target" || norm == "follow_target" {
            return .followTarget
        }
        if norm == "auto" {
            return .auto
        }
        if norm == "zh" || norm.hasPrefix("zh-cn") || norm.hasPrefix("zh-hans") {
            return .zhHans
        }
        if norm == "en" || norm.hasPrefix("en-") {
            return .en
        }
        if norm == "ja" || norm.hasPrefix("ja-") {
            return .ja
        }
        if norm == "ko" || norm.hasPrefix("ko-") {
            return .ko
        }
        if norm == "fr" || norm.hasPrefix("fr-") {
            return .fr
        }
        if norm == "de" || norm.hasPrefix("de-") {
            return .de
        }
        if norm == "es" || norm.hasPrefix("es-") {
            return .es
        }
        return .followTarget
    }
}

public struct AiModelInfo: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let ownedBy: String?

    enum CodingKeys: String, CodingKey {
        case id
        case ownedBy = "owned_by"
    }

    public init(id: String, ownedBy: String? = nil) {
        self.id = id
        self.ownedBy = ownedBy
    }
}

public struct AiListModelsResult: Codable, Sendable, Equatable {
    public let models: [AiModelInfo]
}

public struct AiCliInfo: Codable, Sendable, Equatable, Identifiable {
    public let preset: AiCliPreset
    public let name: String
    public let binaryName: String
    public let path: String?
    public let available: Bool
    public let acpAvailable: Bool
    public let acpPath: String?

    public var id: String { preset.rawValue }

    enum CodingKeys: String, CodingKey {
        case preset, name, path, available
        case binaryName = "binary_name"
        case acpAvailable = "acp_available"
        case acpPath = "acp_path"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.preset = try c.decode(AiCliPreset.self, forKey: .preset)
        self.name = try c.decode(String.self, forKey: .name)
        self.binaryName = try c.decode(String.self, forKey: .binaryName)
        self.path = try c.decodeIfPresent(String.self, forKey: .path)
        self.available = try c.decode(Bool.self, forKey: .available)
        self.acpAvailable = try c.decodeIfPresent(Bool.self, forKey: .acpAvailable) ?? false
        self.acpPath = try c.decodeIfPresent(String.self, forKey: .acpPath)
    }
}

public struct AiTestResult: Codable, Sendable, Equatable {
    public let ok: Bool
    public let message: String
    public let protocolUsed: String?
    public let latencyMs: UInt64

    enum CodingKeys: String, CodingKey {
        case ok, message
        case protocolUsed = "protocol_used"
        case latencyMs = "latency_ms"
    }
}

public enum AiScenario: String, Codable, Sendable, CaseIterable, Identifiable {
    case translation = "translation"
    case analysis = "analysis"
    case compose = "compose"
    case triage = "triage"
    case general = "general"

    public var id: String { rawValue }

    public static let configurableCases: [AiScenario] = [.translation, .analysis, .compose, .triage]
}

public struct AiScenarioRoute: Codable, Sendable, Equatable {
    public var enabled: Bool
    public var model: String?
    public var reasoningEffort: ReasoningEffort?
    public var temperatureX100: UInt16?
    public var outputLanguage: String?

    enum CodingKeys: String, CodingKey {
        case enabled, model
        case reasoningEffort = "reasoning_effort"
        case temperatureX100 = "temperature_x100"
        case outputLanguage = "output_language"
    }

    public init(
        enabled: Bool = false,
        model: String? = nil,
        reasoningEffort: ReasoningEffort? = nil,
        temperatureX100: UInt16? = nil,
        outputLanguage: String? = nil
    ) {
        self.enabled = enabled
        self.model = model
        self.reasoningEffort = reasoningEffort
        self.temperatureX100 = temperatureX100.map { min($0, 150) }
        self.outputLanguage = outputLanguage
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        self.model = try c.decodeIfPresent(String.self, forKey: .model)
        self.reasoningEffort = try c.decodeIfPresent(ReasoningEffort.self, forKey: .reasoningEffort)
        self.temperatureX100 = try c.decodeIfPresent(UInt16.self, forKey: .temperatureX100).map { min($0, 150) }
        self.outputLanguage = try c.decodeIfPresent(String.self, forKey: .outputLanguage)
    }

    public var temperatureDouble: Double? {
        temperatureX100.map { Double(min($0, 150)) / 100.0 }
    }
}

public struct AiScenarioRoutes: Codable, Sendable, Equatable {
    public var translation: AiScenarioRoute
    public var analysis: AiScenarioRoute
    public var compose: AiScenarioRoute
    public var triage: AiScenarioRoute

    public init(
        translation: AiScenarioRoute = AiScenarioRoute(),
        analysis: AiScenarioRoute = AiScenarioRoute(),
        compose: AiScenarioRoute = AiScenarioRoute(),
        triage: AiScenarioRoute = AiScenarioRoute()
    ) {
        self.translation = translation
        self.analysis = analysis
        self.compose = compose
        self.triage = triage
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.translation = try c.decodeIfPresent(AiScenarioRoute.self, forKey: .translation) ?? AiScenarioRoute()
        self.analysis = try c.decodeIfPresent(AiScenarioRoute.self, forKey: .analysis) ?? AiScenarioRoute()
        self.compose = try c.decodeIfPresent(AiScenarioRoute.self, forKey: .compose) ?? AiScenarioRoute()
        self.triage = try c.decodeIfPresent(AiScenarioRoute.self, forKey: .triage) ?? AiScenarioRoute()
    }

    public subscript(scenario: AiScenario) -> AiScenarioRoute {
        get {
            switch scenario {
            case .translation: translation
            case .analysis: analysis
            case .compose: compose
            case .triage: triage
            case .general: AiScenarioRoute()
            }
        }
        set {
            switch scenario {
            case .translation: translation = newValue
            case .analysis: analysis = newValue
            case .compose: compose = newValue
            case .triage: triage = newValue
            case .general: break
            }
        }
    }

    public var activeOverrideCount: Int {
        [translation, analysis, compose, triage].filter(\.enabled).count
    }
}

public struct AiConfig: Codable, Sendable, Equatable {
    public var enabled: Bool
    public var backend: AiBackend
    public var apiProtocol: OpenAiProtocol
    public var reasoningEffort: ReasoningEffort
    public var baseUrl: String
    public var model: String
    public var apiKeyVaultId: String?
    public var cliPreset: AiCliPreset
    public var cliProtocol: AiCliProtocol
    public var cliCommand: String
    public var cliModel: String
    public var cliTimeoutSecs: UInt64
    public var targetLanguage: String
    public var outputLanguage: String
    public var autoSummarize: Bool
    public var proxy: String?
    public var scenarioRoutes: AiScenarioRoutes
    public var fallback: AiFallbackConfig
    public var autopilot: AiAutopilotConfig

    enum CodingKeys: String, CodingKey {
        case enabled, backend, model, proxy, fallback, autopilot
        case apiProtocol = "api_protocol"
        case reasoningEffort = "reasoning_effort"
        case baseUrl = "base_url"
        case apiKeyVaultId = "api_key_vault_id"
        case cliPreset = "cli_preset"
        case cliProtocol = "cli_protocol"
        case cliCommand = "cli_command"
        case cliModel = "cli_model"
        case cliTimeoutSecs = "cli_timeout_secs"
        case targetLanguage = "target_language"
        case outputLanguage = "output_language"
        case autoSummarize = "auto_summarize"
        case scenarioRoutes = "scenario_routes"
    }

    public init(
        enabled: Bool = false,
        backend: AiBackend = .api,
        apiProtocol: OpenAiProtocol = .auto,
        reasoningEffort: ReasoningEffort = .defaultValue,
        baseUrl: String = "https://api.openai.com/v1",
        model: String = "gpt-4o-mini",
        apiKeyVaultId: String? = nil,
        cliPreset: AiCliPreset = .agy,
        cliProtocol: AiCliProtocol = .acpFirst,
        cliCommand: String = "",
        cliModel: String = "",
        cliTimeoutSecs: UInt64 = 90,
        targetLanguage: String = "zh-CN",
        outputLanguage: String = "follow_target",
        autoSummarize: Bool = false,
        proxy: String? = nil,
        scenarioRoutes: AiScenarioRoutes = AiScenarioRoutes(),
        fallback: AiFallbackConfig = AiFallbackConfig(),
        autopilot: AiAutopilotConfig = AiAutopilotConfig()
    ) {
        self.enabled = enabled
        self.backend = backend
        self.apiProtocol = apiProtocol
        self.reasoningEffort = reasoningEffort
        self.baseUrl = baseUrl
        self.model = model
        self.apiKeyVaultId = apiKeyVaultId
        self.cliPreset = cliPreset
        self.cliProtocol = cliProtocol
        self.cliCommand = cliCommand
        self.cliModel = cliModel
        self.cliTimeoutSecs = cliTimeoutSecs
        self.targetLanguage = targetLanguage
        self.outputLanguage = outputLanguage
        self.autoSummarize = autoSummarize
        self.proxy = proxy
        self.scenarioRoutes = scenarioRoutes
        self.fallback = fallback
        self.autopilot = autopilot
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        self.backend = try c.decodeIfPresent(AiBackend.self, forKey: .backend) ?? .api
        self.apiProtocol = try c.decodeIfPresent(OpenAiProtocol.self, forKey: .apiProtocol) ?? .auto
        self.reasoningEffort = try c.decodeIfPresent(ReasoningEffort.self, forKey: .reasoningEffort) ?? .defaultValue
        self.baseUrl = try c.decodeIfPresent(String.self, forKey: .baseUrl) ?? "https://api.openai.com/v1"
        self.model = try c.decodeIfPresent(String.self, forKey: .model) ?? "gpt-4o-mini"
        self.apiKeyVaultId = try c.decodeIfPresent(String.self, forKey: .apiKeyVaultId)
        self.cliPreset = try c.decodeIfPresent(AiCliPreset.self, forKey: .cliPreset) ?? .agy
        self.cliProtocol = try c.decodeIfPresent(AiCliProtocol.self, forKey: .cliProtocol) ?? .acpFirst
        self.cliCommand = try c.decodeIfPresent(String.self, forKey: .cliCommand) ?? ""
        self.cliModel = try c.decodeIfPresent(String.self, forKey: .cliModel) ?? ""
        self.cliTimeoutSecs = try c.decodeIfPresent(UInt64.self, forKey: .cliTimeoutSecs) ?? 90
        self.targetLanguage = try c.decodeIfPresent(String.self, forKey: .targetLanguage) ?? "zh-CN"
        self.outputLanguage = try c.decodeIfPresent(String.self, forKey: .outputLanguage) ?? "follow_target"
        self.autoSummarize = try c.decodeIfPresent(Bool.self, forKey: .autoSummarize) ?? false
        self.proxy = try c.decodeIfPresent(String.self, forKey: .proxy)
        self.scenarioRoutes = try c.decodeIfPresent(AiScenarioRoutes.self, forKey: .scenarioRoutes) ?? AiScenarioRoutes()
        self.fallback = try c.decodeIfPresent(AiFallbackConfig.self, forKey: .fallback) ?? AiFallbackConfig()
        self.autopilot = try c.decodeIfPresent(AiAutopilotConfig.self, forKey: .autopilot) ?? AiAutopilotConfig()
    }
}

public struct AiSummaryResult: Codable, Sendable, Equatable {
    public var tldr: String
    public var bulletPoints: [String]
    enum CodingKeys: String, CodingKey {
        case tldr
        case bulletPoints = "bullet_points"
    }

    public init(tldr: String, bulletPoints: [String]) {
        self.tldr = tldr
        self.bulletPoints = bulletPoints
    }
}

public struct AiSummarizeStreamResult: Codable, Sendable, Equatable {
    public var streamId: String
    public var cached: AiSummaryResult?

    enum CodingKeys: String, CodingKey {
        case streamId = "stream_id"
        case cached
    }

    public init(streamId: String, cached: AiSummaryResult? = nil) {
        self.streamId = streamId
        self.cached = cached
    }
}

public struct AiDraftReplyStreamResult: Codable, Sendable, Equatable {
    public var streamId: String
    public var subject: String

    enum CodingKeys: String, CodingKey {
        case streamId = "stream_id"
        case subject
    }

    public init(streamId: String, subject: String) {
        self.streamId = streamId
        self.subject = subject
    }
}

public enum ComposePolishStyle: String, Codable, Sendable, CaseIterable, Identifiable {
    case clarity
    case professional
    case concise
    case polite

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .clarity: "sparkles"
        case .professional: "briefcase"
        case .concise: "text.alignleft"
        case .polite: "heart.text.square"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("compose.polish.style.\(rawValue)", localeCode: localeCode)
    }
}

public struct AiPolishTextStreamResult: Codable, Sendable, Equatable {
    public var streamId: String

    enum CodingKeys: String, CodingKey {
        case streamId = "stream_id"
    }

    public init(streamId: String) {
        self.streamId = streamId
    }
}

/// Incrementally parses optional `SUBJECT: ...\n---\n<body>` formatting while streaming polish output.
public enum ComposePolishStreamParser {
    public static func parse(_ raw: String, includeSubject: Bool) -> (subject: String?, body: String) {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: nl)...])
            }
            if text.hasSuffix("```") {
                text = String(text.dropLast(3))
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard includeSubject else {
            return (nil, text)
        }

        let lines = text.components(separatedBy: "\n")
        guard let first = lines.first else {
            return (nil, text)
        }
        let trimmedFirst = first.trimmingCharacters(in: .whitespaces)
        let prefixes = ["SUBJECT:", "Subject:", "主题：", "主题:"]
        if let matched = prefixes.first(where: { trimmedFirst.hasPrefix($0) }) {
            let subj = trimmedFirst.dropFirst(matched.count).trimmingCharacters(in: .whitespaces)
            let rest = Array(lines.dropFirst())
            if let sepIdx = rest.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) {
                let body = rest[(sepIdx + 1)...].joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return (subj.isEmpty ? nil : subj, body)
            }
            // Still streaming the subject/separator header before body starts
            let trailing = rest.filter { $0.trimmingCharacters(in: .whitespaces) != "---" }
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (subj.isEmpty ? nil : subj, trailing)
        }
        // Avoid flashing a partial "SUBJ" prefix while the very first token streams in
        if lines.count == 1 && "SUBJECT:".hasPrefix(trimmedFirst.uppercased()) {
            return (nil, "")
        }
        return (nil, text)
    }
}

public struct AiCancelStreamResult: Codable, Sendable, Equatable {
    public var canceled: Bool

    public init(canceled: Bool) {
        self.canceled = canceled
    }
}

public enum AiStreamingSummaryParser {
    public static func parse(_ raw: String) -> AiSummaryResult {
        let cleaned = stripCodeFences(raw)
        if cleaned.hasPrefix("{"),
           let data = cleaned.data(using: .utf8),
           let parsed = try? JSONDecoder().decode(AiSummaryResult.self, from: data) {
            return parsed
        }

        let lines = cleaned
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard let firstLine = lines.first else {
            return AiSummaryResult(tldr: "", bulletPoints: [])
        }

        let tldr = stripTldrPrefix(firstLine)
        var bullets: [String] = []
        for line in lines.dropFirst() {
            let candidate = (stripBulletPrefix(line) ?? line).trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidate.isEmpty {
                bullets.append(candidate)
            }
        }
        return AiSummaryResult(tldr: tldr, bulletPoints: bullets)
    }

    private static func stripCodeFences(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let inner: String
        if trimmed.hasPrefix("```json") {
            inner = String(trimmed.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if trimmed.hasPrefix("```") {
            inner = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            return trimmed
        }
        if inner.hasSuffix("```") {
            return String(inner.dropLast(3)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return inner
    }

    private static func stripTldrPrefix(_ line: String) -> String {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["摘要：", "摘要:"] {
            if trimmed.hasPrefix(prefix) {
                return String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        let lower = trimmed.lowercased()
        for prefix in ["tl;dr:", "tl;dr：", "tldr:", "tldr："] {
            if lower.hasPrefix(prefix) {
                return String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return trimmed
    }

    private static func stripBulletPrefix(_ line: String) -> String? {
        if line.hasPrefix("- ") {
            return String(line.dropFirst(2))
        }
        if line.hasPrefix("* ") {
            return String(line.dropFirst(2))
        }
        if line.hasPrefix("• ") {
            return String(line.dropFirst(2))
        }
        if line == "-" || line == "*" || line == "•" {
            return ""
        }
        // Numbered list prefixes: `1. `, `2) `, `1、` (or partial marker-only `1.` / `2)` / `1、`)
        var idx = line.startIndex
        var digitCount = 0
        while idx < line.endIndex, let ascii = line[idx].asciiValue, ascii >= 48 && ascii <= 57 {
            idx = line.index(after: idx)
            digitCount += 1
        }
        if digitCount > 0 && digitCount <= 3 {
            let afterDigits = line[idx...]
            if afterDigits.hasPrefix(". ") {
                return String(afterDigits.dropFirst(2))
            }
            if afterDigits.hasPrefix(") ") {
                return String(afterDigits.dropFirst(2))
            }
            if afterDigits.hasPrefix("、") {
                return String(afterDigits.dropFirst(1))
            }
            if afterDigits == "." || afterDigits == ")" {
                return ""
            }
        }
        return nil
    }
}

public struct AiTranslateResult: Codable, Sendable {
    public var targetLanguage: String
    public var translatedSubject: String
    public var translatedBody: String
    enum CodingKeys: String, CodingKey {
        case targetLanguage = "target_language"
        case translatedSubject = "translated_subject"
        case translatedBody = "translated_body"
    }

    public init(targetLanguage: String, translatedSubject: String, translatedBody: String) {
        self.targetLanguage = targetLanguage
        self.translatedSubject = translatedSubject
        self.translatedBody = translatedBody
    }
}

public struct AiCompleteTextResult: Codable, Sendable, Equatable {
    public var text: String

    public init(text: String) {
        self.text = text
    }
}

public struct AiTodoItem: Codable, Sendable, Identifiable {
    public var id: String { task }
    public var task: String
    public var dueHint: String?
    enum CodingKeys: String, CodingKey {
        case task
        case dueHint = "due_hint"
    }

    public init(task: String, dueHint: String? = nil) {
        self.task = task
        self.dueHint = dueHint
    }
}

public struct AiDraftReplyResult: Codable, Sendable, Equatable {
    public var subject: String
    public var body: String

    public init(subject: String, body: String) {
        self.subject = subject
        self.body = body
    }
}

public struct AiClassifyMessageResult: Codable, Sendable, Equatable {
    public var message: MessageSummary
    public var category: MailCategory
    public var reason: String

    public init(message: MessageSummary, category: MailCategory, reason: String) {
        self.message = message
        self.category = category
        self.reason = reason
    }
}

public struct AiSubscriptionDigestItem: Codable, Sendable, Identifiable, Equatable {
    public var id: String { messageId }
    public var messageId: String
    public var senderName: String
    public var subject: String
    public var takeaway: String

    enum CodingKeys: String, CodingKey {
        case subject, takeaway
        case messageId = "message_id"
        case senderName = "sender_name"
    }

    public init(messageId: String, senderName: String, subject: String, takeaway: String) {
        self.messageId = messageId
        self.senderName = senderName
        self.subject = subject
        self.takeaway = takeaway
    }
}

public struct AiDigestSubscriptionsResult: Codable, Sendable, Equatable {
    public var headline: String
    public var items: [AiSubscriptionDigestItem]
    public var generatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case headline, items
        case generatedAtTs = "generated_at_ts"
    }

    public init(headline: String, items: [AiSubscriptionDigestItem], generatedAtTs: Int64) {
        self.headline = headline
        self.items = items
        self.generatedAtTs = generatedAtTs
    }
}
