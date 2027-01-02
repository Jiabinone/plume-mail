import Foundation
import PlumeModels

public enum AiRoutingPresetKind: String, CaseIterable, Identifiable, Sendable {
    case precisionBilingualTranslation = "precision_translation"
    case deepReasoningAnalysis = "deep_analysis"
    case naturalCrossLanguageCompose = "natural_compose"
    case fastTriageDigest = "fast_triage"

    public var id: String { rawValue }

    public var targetScenario: AiScenario {
        switch self {
        case .precisionBilingualTranslation: .translation
        case .deepReasoningAnalysis: .analysis
        case .naturalCrossLanguageCompose: .compose
        case .fastTriageDigest: .triage
        }
    }

    public var sfSymbol: String {
        switch self {
        case .precisionBilingualTranslation: "character.book.closed"
        case .deepReasoningAnalysis: "brain.head.profile"
        case .naturalCrossLanguageCompose: "pencil.and.outline"
        case .fastTriageDigest: "bolt.horizontal.circle"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiRoutingObservabilityL10n.string("preset.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        AiRoutingObservabilityL10n.string("preset.\(rawValue).subtitle", localeCode: localeCode)
    }
}

public enum AiTelemetryStatusFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case ok
    case error

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        AiRoutingObservabilityL10n.string("telemetry.filter.status_\(rawValue)", localeCode: localeCode)
    }
}

public enum AiRoutingObservabilityEngine: Sendable {
    public static func scenarioTitle(_ scenario: AiScenario, localeCode: String) -> String {
        AiRoutingObservabilityL10n.string("scenario.\(scenario.rawValue)", localeCode: localeCode)
    }

    public static func scenarioDescription(_ scenario: AiScenario, localeCode: String) -> String {
        AiRoutingObservabilityL10n.string("scenario.\(scenario.rawValue).desc", localeCode: localeCode)
    }

    public static func scenarioIcon(_ scenario: AiScenario) -> String {
        switch scenario {
        case .translation: "translate"
        case .analysis: "sparkles.rectangle.stack"
        case .compose: "square.and.pencil"
        case .triage: "tray.2"
        case .general: "cpu"
        }
    }

    public static func applyRecommendedPreset(
        _ preset: AiRoutingPresetKind,
        to routes: inout AiScenarioRoutes,
        baseConfig: AiConfig,
        availableModels: [AiModelInfo]
    ) {
        let modelIds = availableModels.map(\.id)
        switch preset {
        case .precisionBilingualTranslation:
            let preferred = pickModel(
                from: modelIds,
                keywords: ["flash", "mini", "4o-mini", "haiku", "chat"]
            )
            routes.translation = AiScenarioRoute(
                enabled: true,
                model: preferred,
                reasoningEffort: .low,
                temperatureX100: 10,
                outputLanguage: baseConfig.targetLanguage
            )

        case .deepReasoningAnalysis:
            let preferred = pickModel(
                from: modelIds,
                keywords: ["o4", "o3", "reasoner", "r1", "gpt-5", "pro", "v4"]
            )
            routes.analysis = AiScenarioRoute(
                enabled: true,
                model: preferred,
                reasoningEffort: .high,
                temperatureX100: nil,
                outputLanguage: "follow_target"
            )

        case .naturalCrossLanguageCompose:
            let preferred = pickModel(
                from: modelIds,
                keywords: ["gpt-4o", "sonnet", "v4", "pro", "chat"]
            )
            routes.compose = AiScenarioRoute(
                enabled: true,
                model: preferred,
                reasoningEffort: .medium,
                temperatureX100: 55,
                outputLanguage: "auto"
            )

        case .fastTriageDigest:
            let preferred = pickModel(
                from: modelIds,
                keywords: ["mini", "flash", "nano", "lite", "haiku"]
            )
            routes.triage = AiScenarioRoute(
                enabled: true,
                model: preferred,
                reasoningEffort: .low,
                temperatureX100: 15,
                outputLanguage: "follow_target"
            )
        }
    }

    private static func pickModel(from ids: [String], keywords: [String]) -> String? {
        guard !ids.isEmpty else { return nil }
        for keyword in keywords {
            if let match = ids.first(where: { $0.lowercased().contains(keyword) }) {
                return match
            }
        }
        return nil
    }

    public static func isLikelyReasoningModel(_ model: String) -> Bool {
        let lower = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lower.hasPrefix("o1")
            || lower.hasPrefix("o3")
            || lower.hasPrefix("o4")
            || lower.hasPrefix("gpt-5")
            || lower.contains("codex")
            || lower.contains("deepseek-r1")
            || lower.contains("deepseek-reasoner")
            || lower.contains("deepseek-v4")
            || lower.contains("qwq")
    }

    public static func formatTokens(_ count: UInt64) -> String {
        if count >= 1_000_000 {
            return String(format: "%.2fM", Double(count) / 1_000_000.0)
        } else if count >= 10_000 {
            return String(format: "%.1fk", Double(count) / 1_000.0)
        } else if count >= 1_000 {
            return String(format: "%.2fk", Double(count) / 1_000.0)
        } else {
            return "\(count)"
        }
    }

    public static func formatLatency(_ ms: UInt64) -> String {
        if ms >= 1_000 {
            return String(format: "%.2fs", Double(ms) / 1_000.0)
        }
        return "\(ms) ms"
    }

    public static func formatSuccessRate(success: UInt64, total: UInt64) -> String {
        guard total > 0 else { return "—" }
        let pct = (Double(success) / Double(total)) * 100.0
        if pct >= 99.95 {
            return "100%"
        }
        return String(format: "%.1f%%", pct)
    }

    public static func formatTemperature(_ x100: UInt16?) -> String {
        guard let x100 else { return "0.20" }
        return String(format: "%.2f", Double(min(x100, 150)) / 100.0)
    }

    public static func protocolDisplayLabel(_ rawProtocol: String, localeCode: String) -> String {
        let key: String
        if rawProtocol == "responses_stream" {
            key = "telemetry.protocol.responses_stream"
        } else if rawProtocol == "responses" {
            key = "telemetry.protocol.responses"
        } else if rawProtocol == "chat_completions_stream" {
            key = "telemetry.protocol.chat_completions_stream"
        } else if rawProtocol == "chat_completions" {
            key = "telemetry.protocol.chat_completions"
        } else if rawProtocol.hasPrefix("cli") || rawProtocol.hasPrefix("acp") {
            key = "telemetry.protocol.cli"
        } else {
            return rawProtocol
        }
        return AiRoutingObservabilityL10n.string(key, localeCode: localeCode)
    }

    public static func formatRelativeTime(
        timestampTs: Int64,
        now: Date = Date(),
        localeCode: String
    ) -> String {
        let delta = max(0, Int64(now.timeIntervalSince1970) - timestampTs)
        if delta < 10 {
            return AiRoutingObservabilityL10n.string("telemetry.time.just_now", localeCode: localeCode)
        }
        if delta < 60 {
            return AiRoutingObservabilityL10n.format("telemetry.time.seconds_ago", localeCode: localeCode, delta)
        }
        if delta < 3_600 {
            return AiRoutingObservabilityL10n.format("telemetry.time.minutes_ago", localeCode: localeCode, delta / 60)
        }
        if delta < 86_400 {
            return AiRoutingObservabilityL10n.format("telemetry.time.hours_ago", localeCode: localeCode, delta / 3_600)
        }
        return AiRoutingObservabilityL10n.format("telemetry.time.days_ago", localeCode: localeCode, delta / 86_400)
    }

    public static func filterRecords(
        _ records: [AiTelemetryRecord],
        scenario: AiScenario?,
        status: AiTelemetryStatusFilter
    ) -> [AiTelemetryRecord] {
        records.filter { record in
            if let scenario, record.scenario != scenario {
                return false
            }
            switch status {
            case .all: return true
            case .ok: return record.ok
            case .error: return !record.ok
            }
        }
    }

    /// Exports a sanitized telemetry and routing snapshot (never includes base URLs, proxies, or vault IDs).
    public static func buildSanitizedJsonReport(
        summary: AiTelemetrySummaryResult,
        config: AiConfig,
        pricing: AiPricingPreferences? = nil
    ) -> String {
        struct SanitizedConfig: Encodable {
            let enabled: Bool
            let backend: String
            let apiProtocol: String
            let model: String
            let reasoningEffort: String
            let outputLanguage: String
            let scenarioRoutes: AiScenarioRoutes

            enum CodingKeys: String, CodingKey {
                case enabled, backend, model
                case apiProtocol = "api_protocol"
                case reasoningEffort = "reasoning_effort"
                case outputLanguage = "output_language"
                case scenarioRoutes = "scenario_routes"
            }
        }

        struct SanitizedScenarioCost: Encodable {
            let scenario: String
            let calls: UInt64
            let inputTokens: UInt64
            let outputTokens: UInt64
            let reasoningTokens: UInt64
            let inputUsdPer1M: Double
            let outputUsdPer1M: Double
            let hasCustomOverride: Bool
            let estimatedUsd: Double

            enum CodingKeys: String, CodingKey {
                case scenario, calls
                case inputTokens = "input_tokens"
                case outputTokens = "output_tokens"
                case reasoningTokens = "reasoning_tokens"
                case inputUsdPer1M = "input_usd_per_1m"
                case outputUsdPer1M = "output_usd_per_1m"
                case hasCustomOverride = "has_custom_override"
                case estimatedUsd = "estimated_usd"
            }
        }

        struct SanitizedCostEstimation: Encodable {
            let currency: String
            let totalEstimatedUsd: Double
            let unpricedRecordCount: Int
            let scenarios: [SanitizedScenarioCost]

            enum CodingKeys: String, CodingKey {
                case currency, scenarios
                case totalEstimatedUsd = "total_estimated_usd"
                case unpricedRecordCount = "unpriced_record_count"
            }
        }

        struct ExportEnvelope: Encodable {
            let exportedAtIso: String
            let routing: SanitizedConfig
            let telemetry: AiTelemetrySummaryResult
            let costEstimation: SanitizedCostEstimation?

            enum CodingKeys: String, CodingKey {
                case routing, telemetry
                case exportedAtIso = "exported_at"
                case costEstimation = "cost_estimation"
            }
        }

        let costEstimation: SanitizedCostEstimation? = pricing.map { prefs in
            let cost = AiCostEstimationEngine.estimateCost(summary: summary, pricing: prefs)
            let scenarioRows = cost.rows.map { row in
                SanitizedScenarioCost(
                    scenario: row.scenario.rawValue,
                    calls: row.calls,
                    inputTokens: row.inputTokens,
                    outputTokens: row.outputTokens,
                    reasoningTokens: row.reasoningTokens,
                    inputUsdPer1M: row.effectiveInputPer1M.isFinite ? row.effectiveInputPer1M : 0,
                    outputUsdPer1M: row.effectiveOutputPer1M.isFinite ? row.effectiveOutputPer1M : 0,
                    hasCustomOverride: row.hasCustomOverride,
                    estimatedUsd: row.estimatedUsd.isFinite ? row.estimatedUsd : 0
                )
            }
            return SanitizedCostEstimation(
                currency: "USD",
                totalEstimatedUsd: cost.totalEstimatedUsd.isFinite ? cost.totalEstimatedUsd : 0,
                unpricedRecordCount: cost.unpricedRecordCount,
                scenarios: scenarioRows
            )
        }

        let formatter = ISO8601DateFormatter()
        let envelope = ExportEnvelope(
            exportedAtIso: formatter.string(from: Date()),
            routing: SanitizedConfig(
                enabled: config.enabled,
                backend: config.backend.rawValue,
                apiProtocol: config.apiProtocol.rawValue,
                model: config.backend == .api ? config.model : config.cliModel,
                reasoningEffort: config.reasoningEffort.rawValue,
                outputLanguage: config.outputLanguage,
                scenarioRoutes: config.scenarioRoutes
            ),
            telemetry: summary,
            costEstimation: costEstimation
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(envelope),
              let json = String(data: data, encoding: .utf8)
        else {
            return "{}"
        }
        return json
    }
}
