import Foundation

public struct AiFallbackConfig: Codable, Sendable, Equatable {
    public var enabled: Bool
    public var backend: AiBackend
    public var apiProtocol: OpenAiProtocol
    public var baseUrl: String
    public var model: String
    public var apiKeyVaultId: String?
    public var cliPreset: AiCliPreset
    public var cliProtocol: AiCliProtocol
    public var cliCommand: String
    public var cliModel: String
    public var maxRetries: UInt8
    public var circuitBreakerThreshold: UInt8
    public var circuitCooldownSecs: UInt64

    enum CodingKeys: String, CodingKey {
        case enabled, backend, model
        case apiProtocol = "api_protocol"
        case baseUrl = "base_url"
        case apiKeyVaultId = "api_key_vault_id"
        case cliPreset = "cli_preset"
        case cliProtocol = "cli_protocol"
        case cliCommand = "cli_command"
        case cliModel = "cli_model"
        case maxRetries = "max_retries"
        case circuitBreakerThreshold = "circuit_breaker_threshold"
        case circuitCooldownSecs = "circuit_cooldown_secs"
    }

    public init(
        enabled: Bool = false,
        backend: AiBackend = .api,
        apiProtocol: OpenAiProtocol = .auto,
        baseUrl: String = "",
        model: String = "",
        apiKeyVaultId: String? = nil,
        cliPreset: AiCliPreset = .agy,
        cliProtocol: AiCliProtocol = .acpFirst,
        cliCommand: String = "",
        cliModel: String = "",
        maxRetries: UInt8 = 1,
        circuitBreakerThreshold: UInt8 = 3,
        circuitCooldownSecs: UInt64 = 60
    ) {
        self.enabled = enabled
        self.backend = backend
        self.apiProtocol = apiProtocol
        self.baseUrl = baseUrl
        self.model = model
        self.apiKeyVaultId = apiKeyVaultId
        self.cliPreset = cliPreset
        self.cliProtocol = cliProtocol
        self.cliCommand = cliCommand
        self.cliModel = cliModel
        self.maxRetries = min(maxRetries, 3)
        self.circuitBreakerThreshold = max(2, min(circuitBreakerThreshold, 10))
        self.circuitCooldownSecs = max(15, min(circuitCooldownSecs, 600))
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        self.backend = try c.decodeIfPresent(AiBackend.self, forKey: .backend) ?? .api
        self.apiProtocol = try c.decodeIfPresent(OpenAiProtocol.self, forKey: .apiProtocol) ?? .auto
        self.baseUrl = try c.decodeIfPresent(String.self, forKey: .baseUrl) ?? ""
        self.model = try c.decodeIfPresent(String.self, forKey: .model) ?? ""
        self.apiKeyVaultId = try c.decodeIfPresent(String.self, forKey: .apiKeyVaultId)
        self.cliPreset = try c.decodeIfPresent(AiCliPreset.self, forKey: .cliPreset) ?? .agy
        self.cliProtocol = try c.decodeIfPresent(AiCliProtocol.self, forKey: .cliProtocol) ?? .acpFirst
        self.cliCommand = try c.decodeIfPresent(String.self, forKey: .cliCommand) ?? ""
        self.cliModel = try c.decodeIfPresent(String.self, forKey: .cliModel) ?? ""
        let rawRetries = try c.decodeIfPresent(UInt8.self, forKey: .maxRetries) ?? 1
        let rawThreshold = try c.decodeIfPresent(UInt8.self, forKey: .circuitBreakerThreshold) ?? 3
        let rawCooldown = try c.decodeIfPresent(UInt64.self, forKey: .circuitCooldownSecs) ?? 60
        self.maxRetries = min(rawRetries, 3)
        self.circuitBreakerThreshold = max(2, min(rawThreshold, 10))
        self.circuitCooldownSecs = max(15, min(rawCooldown, 600))
    }

    public var effectiveMaxRetries: Int {
        Int(min(maxRetries, 3))
    }

    public var effectiveThreshold: Int {
        Int(max(2, min(circuitBreakerThreshold, 10)))
    }

    public var effectiveCooldownSecs: UInt64 {
        max(15, min(circuitCooldownSecs, 600))
    }

    public var hasValidTarget: Bool {
        switch backend {
        case .api:
            return !baseUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .cli:
            switch cliPreset {
            case .custom:
                return !cliCommand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case .agy, .codex:
                return true
            }
        }
    }

    public var isConfigured: Bool {
        enabled && hasValidTarget
    }

    public var targetDisplayLabel: String {
        switch backend {
        case .api:
            let m = model.trimmingCharacters(in: .whitespacesAndNewlines)
            let b = baseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
            if !m.isEmpty { return m }
            if !b.isEmpty { return b }
            return ""
        case .cli:
            let m = cliModel.trimmingCharacters(in: .whitespacesAndNewlines)
            if !m.isEmpty {
                return "cli:\(cliPreset.rawValue):\(m)"
            }
            return "cli:\(cliPreset.rawValue)"
        }
    }
}

public enum AiCircuitHealthState: String, Codable, Sendable, Equatable {
    case closed = "closed"
    case open = "open"
    case halfOpen = "half_open"

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = AiCircuitHealthState(rawValue: raw) ?? .closed
    }
}

public struct AiResilienceEvent: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let timestampTs: Int64
    public let kind: String
    public let target: String
    public let detail: String
    public let latencyMs: UInt64

    enum CodingKeys: String, CodingKey {
        case id, kind, target, detail
        case timestampTs = "timestamp_ts"
        case latencyMs = "latency_ms"
    }

    public init(
        id: String,
        timestampTs: Int64,
        kind: String,
        target: String,
        detail: String,
        latencyMs: UInt64
    ) {
        self.id = id
        self.timestampTs = timestampTs
        self.kind = kind
        self.target = target
        self.detail = detail
        self.latencyMs = latencyMs
    }
}

public struct AiResilienceStatus: Codable, Sendable, Equatable {
    public var circuitState: AiCircuitHealthState
    public var consecutiveFailures: UInt32
    public var failureThreshold: UInt8
    public var cooldownSecs: UInt64
    public var cooldownRemainingSecs: UInt64
    public var maxRetries: UInt8
    public var totalRetries: UInt64
    public var totalFailovers: UInt64
    public var totalPrimaryFailures: UInt64
    public var fallbackEnabled: Bool
    public var fallbackConfigured: Bool
    public var fallbackTarget: String
    public var lastError: String?
    public var lastFailoverTs: Int64?
    public var recentEvents: [AiResilienceEvent]
    public var isDemoSeeded: Bool

    enum CodingKeys: String, CodingKey {
        case circuitState = "circuit_state"
        case consecutiveFailures = "consecutive_failures"
        case failureThreshold = "failure_threshold"
        case cooldownSecs = "cooldown_secs"
        case cooldownRemainingSecs = "cooldown_remaining_secs"
        case maxRetries = "max_retries"
        case totalRetries = "total_retries"
        case totalFailovers = "total_failovers"
        case totalPrimaryFailures = "total_primary_failures"
        case fallbackEnabled = "fallback_enabled"
        case fallbackConfigured = "fallback_configured"
        case fallbackTarget = "fallback_target"
        case lastError = "last_error"
        case lastFailoverTs = "last_failover_ts"
        case recentEvents = "recent_events"
        case isDemoSeeded = "is_demo_seeded"
    }

    public init(
        circuitState: AiCircuitHealthState = .closed,
        consecutiveFailures: UInt32 = 0,
        failureThreshold: UInt8 = 3,
        cooldownSecs: UInt64 = 60,
        cooldownRemainingSecs: UInt64 = 0,
        maxRetries: UInt8 = 1,
        totalRetries: UInt64 = 0,
        totalFailovers: UInt64 = 0,
        totalPrimaryFailures: UInt64 = 0,
        fallbackEnabled: Bool = false,
        fallbackConfigured: Bool = false,
        fallbackTarget: String = "unconfigured",
        lastError: String? = nil,
        lastFailoverTs: Int64? = nil,
        recentEvents: [AiResilienceEvent] = [],
        isDemoSeeded: Bool = false
    ) {
        self.circuitState = circuitState
        self.consecutiveFailures = consecutiveFailures
        self.failureThreshold = failureThreshold
        self.cooldownSecs = cooldownSecs
        self.cooldownRemainingSecs = cooldownRemainingSecs
        self.maxRetries = maxRetries
        self.totalRetries = totalRetries
        self.totalFailovers = totalFailovers
        self.totalPrimaryFailures = totalPrimaryFailures
        self.fallbackEnabled = fallbackEnabled
        self.fallbackConfigured = fallbackConfigured
        self.fallbackTarget = fallbackTarget
        self.lastError = lastError
        self.lastFailoverTs = lastFailoverTs
        self.recentEvents = recentEvents
        self.isDemoSeeded = isDemoSeeded
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.circuitState = try c.decodeIfPresent(AiCircuitHealthState.self, forKey: .circuitState) ?? .closed
        self.consecutiveFailures = try c.decodeIfPresent(UInt32.self, forKey: .consecutiveFailures) ?? 0
        self.failureThreshold = try c.decodeIfPresent(UInt8.self, forKey: .failureThreshold) ?? 3
        self.cooldownSecs = try c.decodeIfPresent(UInt64.self, forKey: .cooldownSecs) ?? 60
        self.cooldownRemainingSecs = try c.decodeIfPresent(UInt64.self, forKey: .cooldownRemainingSecs) ?? 0
        self.maxRetries = try c.decodeIfPresent(UInt8.self, forKey: .maxRetries) ?? 1
        self.totalRetries = try c.decodeIfPresent(UInt64.self, forKey: .totalRetries) ?? 0
        self.totalFailovers = try c.decodeIfPresent(UInt64.self, forKey: .totalFailovers) ?? 0
        self.totalPrimaryFailures = try c.decodeIfPresent(UInt64.self, forKey: .totalPrimaryFailures) ?? 0
        self.fallbackEnabled = try c.decodeIfPresent(Bool.self, forKey: .fallbackEnabled) ?? false
        self.fallbackConfigured = try c.decodeIfPresent(Bool.self, forKey: .fallbackConfigured) ?? false
        self.fallbackTarget = try c.decodeIfPresent(String.self, forKey: .fallbackTarget) ?? "unconfigured"
        self.lastError = try c.decodeIfPresent(String.self, forKey: .lastError)
        self.lastFailoverTs = try c.decodeIfPresent(Int64.self, forKey: .lastFailoverTs)
        self.recentEvents = try c.decodeIfPresent([AiResilienceEvent].self, forKey: .recentEvents) ?? []
        self.isDemoSeeded = try c.decodeIfPresent(Bool.self, forKey: .isDemoSeeded) ?? false
    }

    public static let empty = AiResilienceStatus()
}

public enum AiFallbackPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case localOllama = "local_ollama"
    case localCli = "local_cli"
    case secondaryResponses = "secondary_responses"
    case openRouter = "open_router"

    public var id: String { rawValue }
}
