import Foundation
import PlumeModels

public enum AiResilienceHealthLevel: String, Sendable, Equatable {
    case healthy
    case degraded
    case failoverActive
}

public struct AiFallbackPresetDescriptor: Sendable, Equatable, Identifiable {
    public let preset: AiFallbackPreset
    public var id: AiFallbackPreset { preset }
    public let sfSymbol: String
    public let backend: AiBackend
    public let apiProtocol: OpenAiProtocol
    public let defaultBaseUrl: String
    public let defaultModel: String
    public let defaultCliPreset: AiCliPreset
    public let defaultCliProtocol: AiCliProtocol
    public let requiresApiKey: Bool

    public init(
        preset: AiFallbackPreset,
        sfSymbol: String,
        backend: AiBackend,
        apiProtocol: OpenAiProtocol,
        defaultBaseUrl: String,
        defaultModel: String,
        defaultCliPreset: AiCliPreset,
        defaultCliProtocol: AiCliProtocol,
        requiresApiKey: Bool
    ) {
        self.preset = preset
        self.sfSymbol = sfSymbol
        self.backend = backend
        self.apiProtocol = apiProtocol
        self.defaultBaseUrl = defaultBaseUrl
        self.defaultModel = defaultModel
        self.defaultCliPreset = defaultCliPreset
        self.defaultCliProtocol = defaultCliProtocol
        self.requiresApiKey = requiresApiKey
    }
}

public enum AiResilienceEngine: Sendable {
    public static let cooldownOptionsSecs: [UInt64] = [30, 60, 120, 300]

    public static func descriptor(for preset: AiFallbackPreset) -> AiFallbackPresetDescriptor {
        switch preset {
        case .localOllama:
            return AiFallbackPresetDescriptor(
                preset: .localOllama,
                sfSymbol: "desktopcomputer",
                backend: .api,
                apiProtocol: .chatCompletions,
                defaultBaseUrl: "http://127.0.0.1:11434/v1",
                defaultModel: "qwen2.5:14b",
                defaultCliPreset: .agy,
                defaultCliProtocol: .acpFirst,
                requiresApiKey: false
            )
        case .localCli:
            return AiFallbackPresetDescriptor(
                preset: .localCli,
                sfSymbol: "terminal",
                backend: .cli,
                apiProtocol: .auto,
                defaultBaseUrl: "",
                defaultModel: "",
                defaultCliPreset: .agy,
                defaultCliProtocol: .acpFirst,
                requiresApiKey: false
            )
        case .secondaryResponses:
            return AiFallbackPresetDescriptor(
                preset: .secondaryResponses,
                sfSymbol: "arrow.triangle.branch",
                backend: .api,
                apiProtocol: .responses,
                defaultBaseUrl: "https://api.openai.com/v1",
                defaultModel: "gpt-4.1-mini",
                defaultCliPreset: .agy,
                defaultCliProtocol: .acpFirst,
                requiresApiKey: true
            )
        case .openRouter:
            return AiFallbackPresetDescriptor(
                preset: .openRouter,
                sfSymbol: "globe",
                backend: .api,
                apiProtocol: .chatCompletions,
                defaultBaseUrl: "https://openrouter.ai/api/v1",
                defaultModel: "anthropic/claude-3.5-haiku",
                defaultCliPreset: .agy,
                defaultCliProtocol: .acpFirst,
                requiresApiKey: true
            )
        }
    }

    public static func applyPreset(_ preset: AiFallbackPreset, to config: inout AiFallbackConfig) {
        let desc = descriptor(for: preset)
        config.enabled = true
        config.backend = desc.backend
        switch desc.backend {
        case .api:
            config.apiProtocol = desc.apiProtocol
            config.baseUrl = desc.defaultBaseUrl
            config.model = desc.defaultModel
        case .cli:
            config.cliPreset = desc.defaultCliPreset
            config.cliProtocol = desc.defaultCliProtocol
        }
    }

    public static func matchesPreset(_ preset: AiFallbackPreset, config: AiFallbackConfig) -> Bool {
        let desc = descriptor(for: preset)
        guard config.backend == desc.backend else { return false }
        switch desc.backend {
        case .api:
            let base = config.baseUrl.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return base == desc.defaultBaseUrl.lowercased()
        case .cli:
            return config.cliPreset == desc.defaultCliPreset
        }
    }

    public static func healthLevel(for status: AiResilienceStatus) -> AiResilienceHealthLevel {
        switch status.circuitState {
        case .open:
            return .failoverActive
        case .halfOpen:
            return .degraded
        case .closed:
            return status.consecutiveFailures > 0 ? .degraded : .healthy
        }
    }

    public static func healthTitle(for level: AiResilienceHealthLevel, localeCode: String) -> String {
        switch level {
        case .healthy:
            return AiResilienceL10n.string("health.healthy", localeCode: localeCode)
        case .degraded:
            return AiResilienceL10n.string("health.degraded", localeCode: localeCode)
        case .failoverActive:
            return AiResilienceL10n.string("health.failover_active", localeCode: localeCode)
        }
    }

    public static func circuitStateLabel(_ state: AiCircuitHealthState, localeCode: String) -> String {
        switch state {
        case .closed:
            return AiResilienceL10n.string("circuit.closed", localeCode: localeCode)
        case .open:
            return AiResilienceL10n.string("circuit.open", localeCode: localeCode)
        case .halfOpen:
            return AiResilienceL10n.string("circuit.half_open", localeCode: localeCode)
        }
    }

    public static func eventKindLabel(_ kind: String, localeCode: String) -> String {
        let key = "event.\(kind)"
        let resolved = AiResilienceL10n.string(key, localeCode: localeCode)
        return resolved == key ? kind : resolved
    }

    public static func activeTargetSummary(
        config: AiFallbackConfig,
        status: AiResilienceStatus,
        localeCode: String
    ) -> String {
        let localLabel = config.targetDisplayLabel
        if !localLabel.isEmpty {
            return localLabel
        }
        if !status.fallbackTarget.isEmpty && status.fallbackTarget != "unconfigured" {
            return status.fallbackTarget
        }
        return AiResilienceL10n.string("card.kpi.fallback_unconfigured", localeCode: localeCode)
    }

    public static func formatDuration(secs: UInt64, localeCode: String) -> String {
        if secs >= 60 && secs % 60 == 0 {
            let mins = secs / 60
            return String(
                format: AiResilienceL10n.string("time.mins_short", localeCode: localeCode),
                locale: Locale(identifier: localeCode),
                Int64(mins)
            )
        }
        return String(
            format: AiResilienceL10n.string("time.secs_short", localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            Int64(secs)
        )
    }

    public static func formatRelativeTime(
        timestampTs: Int64,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        localeCode: String
    ) -> String {
        let delta = max(0, nowTs - timestampTs)
        if delta < 15 {
            return AiResilienceL10n.string("time.just_now", localeCode: localeCode)
        }
        if delta < 60 {
            return String(
                format: AiResilienceL10n.string("time.secs_ago", localeCode: localeCode),
                locale: Locale(identifier: localeCode),
                delta
            )
        }
        if delta < 3600 {
            return String(
                format: AiResilienceL10n.string("time.mins_ago", localeCode: localeCode),
                locale: Locale(identifier: localeCode),
                delta / 60
            )
        }
        return String(
            format: AiResilienceL10n.string("time.hours_ago", localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            delta / 3600
        )
    }

    public static func demoFixtureStatus(
        for config: AiConfig,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> AiResilienceStatus {
        let primaryModel = config.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "gpt-4.1-mini"
            : config.model.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = config.fallback.hasValidTarget
            ? config.fallback.targetDisplayLabel
            : "qwen2.5:14b (ollama)"

        return AiResilienceStatus(
            circuitState: .closed,
            consecutiveFailures: 0,
            failureThreshold: UInt8(config.fallback.effectiveThreshold),
            cooldownSecs: config.fallback.effectiveCooldownSecs,
            cooldownRemainingSecs: 0,
            maxRetries: UInt8(config.fallback.effectiveMaxRetries),
            totalRetries: 4,
            totalFailovers: 2,
            totalPrimaryFailures: 3,
            fallbackEnabled: config.fallback.enabled,
            fallbackConfigured: config.fallback.isConfigured,
            fallbackTarget: target,
            lastError: "HTTP 429 rate limit exceeded on primary gateway (recovered)",
            lastFailoverTs: nowTs - 420,
            recentEvents: [
                AiResilienceEvent(
                    id: "demo-ev-1",
                    timestampTs: nowTs - 180,
                    kind: "primary_recovered",
                    target: primaryModel,
                    detail: "Primary endpoint passed half-open probe; circuit closed",
                    latencyMs: 412
                ),
                AiResilienceEvent(
                    id: "demo-ev-2",
                    timestampTs: nowTs - 420,
                    kind: "failover",
                    target: target,
                    detail: "Routed translation burst via secondary fallback (responses|fallback)",
                    latencyMs: 536
                ),
                AiResilienceEvent(
                    id: "demo-ev-3",
                    timestampTs: nowTs - 424,
                    kind: "retry",
                    target: primaryModel,
                    detail: "Retry 1/1 after 390ms: HTTP 429 Too Many Requests",
                    latencyMs: 390
                ),
            ],
            isDemoSeeded: true
        )
    }

    public static func simulateDemoFailoverDrill(
        from current: AiResilienceStatus,
        config: AiConfig,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> AiResilienceStatus {
        let threshold = UInt8(config.fallback.effectiveThreshold)
        let cooldown = config.fallback.effectiveCooldownSecs
        let primaryModel = config.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "gpt-4.1-mini"
            : config.model.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = config.fallback.hasValidTarget
            ? config.fallback.targetDisplayLabel
            : "qwen2.5:14b (ollama)"
        let drillId = UUID().uuidString.prefix(8)

        let newEvents: [AiResilienceEvent] = [
            AiResilienceEvent(
                id: "drill-failover-\(drillId)",
                timestampTs: nowTs,
                kind: "failover",
                target: target,
                detail: "Simulated failover succeeded via \(target) (responses|fallback)",
                latencyMs: 468
            ),
            AiResilienceEvent(
                id: "drill-open-\(drillId)",
                timestampTs: nowTs,
                kind: "circuit_open",
                target: primaryModel,
                detail: "Circuit opened for \(cooldown)s after \(threshold) consecutive 429 errors",
                latencyMs: 910
            ),
            AiResilienceEvent(
                id: "drill-retry-\(drillId)",
                timestampTs: max(0, nowTs - 1),
                kind: "retry",
                target: primaryModel,
                detail: "Retry 1/\(max(1, config.fallback.effectiveMaxRetries)) after 380ms: HTTP 429 Too Many Requests",
                latencyMs: 380
            ),
        ]

        var merged = newEvents + current.recentEvents
        if merged.count > 12 {
            merged = Array(merged.prefix(12))
        }

        return AiResilienceStatus(
            circuitState: .open,
            consecutiveFailures: UInt32(threshold),
            failureThreshold: threshold,
            cooldownSecs: cooldown,
            cooldownRemainingSecs: cooldown,
            maxRetries: UInt8(config.fallback.effectiveMaxRetries),
            totalRetries: current.totalRetries + 1,
            totalFailovers: current.totalFailovers + 1,
            totalPrimaryFailures: current.totalPrimaryFailures + 1,
            fallbackEnabled: true,
            fallbackConfigured: true,
            fallbackTarget: target,
            lastError: "HTTP 429 Too Many Requests (simulated failover drill)",
            lastFailoverTs: nowTs,
            recentEvents: merged,
            isDemoSeeded: true
        )
    }
}
