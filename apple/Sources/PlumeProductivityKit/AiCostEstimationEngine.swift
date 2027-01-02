import Foundation
import PlumeModels

/// Per-scenario $/1M token pricing override for local cost estimation.
public struct AiScenarioPricingRate: Codable, Sendable, Equatable {
    public var inputUsdPer1M: Double
    public var outputUsdPer1M: Double

    public static let zero = AiScenarioPricingRate(inputUsdPer1M: 0, outputUsdPer1M: 0)

    public init(inputUsdPer1M: Double, outputUsdPer1M: Double) {
        self.inputUsdPer1M = inputUsdPer1M.isFinite ? max(0, inputUsdPer1M) : 0
        self.outputUsdPer1M = outputUsdPer1M.isFinite ? max(0, outputUsdPer1M) : 0
    }
}

/// Curated default $/1M token estimate for a model family.
public struct AiModelPricingPreset: Sendable, Equatable, Identifiable {
    public let id: String
    public let displayName: String
    public let matchPatterns: [String]
    public let rate: AiScenarioPricingRate

    public init(
        id: String,
        displayName: String,
        matchPatterns: [String],
        rate: AiScenarioPricingRate
    ) {
        self.id = id
        self.displayName = displayName
        self.matchPatterns = matchPatterns
        self.rate = rate
    }
}

/// User-configured per-scenario $/1M pricing overrides keyed by `AiScenario.rawValue`.
public struct AiPricingPreferences: Codable, Sendable, Equatable {
    public static let storageKey = "plume.ai.scenarioPricingOverrides.v1"

    public var scenarioOverrides: [String: AiScenarioPricingRate]

    public init(scenarioOverrides: [String: AiScenarioPricingRate] = [:]) {
        self.scenarioOverrides = scenarioOverrides
    }

    public func override(for scenario: AiScenario) -> AiScenarioPricingRate? {
        scenarioOverrides[scenario.rawValue]
    }

    public mutating func setOverride(_ rate: AiScenarioPricingRate?, for scenario: AiScenario) {
        if let rate {
            scenarioOverrides[scenario.rawValue] = rate
        } else {
            scenarioOverrides.removeValue(forKey: scenario.rawValue)
        }
    }

    public var hasAnyOverrides: Bool {
        !scenarioOverrides.isEmpty
    }

    /// Loads saved pricing overrides from `UserDefaults`, returning clean defaults in `--demo` mode.
    public static func load(
        from defaults: UserDefaults = .standard,
        isDemo: Bool
    ) -> AiPricingPreferences {
        if isDemo {
            return AiPricingPreferences()
        }
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(AiPricingPreferences.self, from: data)
        else {
            return AiPricingPreferences()
        }
        return decoded
    }

    /// Persists pricing overrides to `UserDefaults`; strictly no-ops in `--demo` mode.
    public static func save(
        _ preferences: AiPricingPreferences,
        to defaults: UserDefaults = .standard,
        isDemo: Bool
    ) {
        guard !isDemo else { return }
        if preferences.scenarioOverrides.isEmpty {
            defaults.removeObject(forKey: storageKey)
            return
        }
        if let data = try? JSONEncoder().encode(preferences) {
            defaults.set(data, forKey: storageKey)
        }
    }
}

/// Aggregated token footprint and estimated USD spend for one AI scenario.
public struct AiScenarioCostRow: Sendable, Equatable, Identifiable {
    public var id: String { scenario.rawValue }
    public let scenario: AiScenario
    public let calls: UInt64
    public let inputTokens: UInt64
    public let outputTokens: UInt64
    public let reasoningTokens: UInt64
    public let estimatedUsd: Double
    public let effectiveInputPer1M: Double
    public let effectiveOutputPer1M: Double
    public let hasCustomOverride: Bool

    public var billedOutputTokens: UInt64 {
        outputTokens + reasoningTokens
    }

    public init(
        scenario: AiScenario,
        calls: UInt64,
        inputTokens: UInt64,
        outputTokens: UInt64,
        reasoningTokens: UInt64,
        estimatedUsd: Double,
        effectiveInputPer1M: Double,
        effectiveOutputPer1M: Double,
        hasCustomOverride: Bool
    ) {
        self.scenario = scenario
        self.calls = calls
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.reasoningTokens = reasoningTokens
        self.estimatedUsd = estimatedUsd
        self.effectiveInputPer1M = effectiveInputPer1M
        self.effectiveOutputPer1M = effectiveOutputPer1M
        self.hasCustomOverride = hasCustomOverride
    }
}

/// Complete local cost estimation summary derived from telemetry records and pricing preferences.
public struct AiCostSummary: Sendable, Equatable {
    public let totalEstimatedUsd: Double
    public let rows: [AiScenarioCostRow]
    public let pricedRecordCount: Int
    public let unpricedRecordCount: Int

    public static let empty = AiCostSummary(
        totalEstimatedUsd: 0,
        rows: [],
        pricedRecordCount: 0,
        unpricedRecordCount: 0
    )

    public init(
        totalEstimatedUsd: Double,
        rows: [AiScenarioCostRow],
        pricedRecordCount: Int,
        unpricedRecordCount: Int
    ) {
        self.totalEstimatedUsd = totalEstimatedUsd
        self.rows = rows
        self.pricedRecordCount = pricedRecordCount
        self.unpricedRecordCount = unpricedRecordCount
    }
}

/// Pure, deterministic per-scenario token cost estimator and currency formatter.
public enum AiCostEstimationEngine: Sendable {
    public static let canonicalScenarioOrder: [AiScenario] = [
        .translation, .analysis, .compose, .triage, .general,
    ]

    public static let fallbackRate = AiScenarioPricingRate(
        inputUsdPer1M: 0.50,
        outputUsdPer1M: 1.50
    )

    /// Ordered from most-specific to most-general model match patterns.
    public static let defaultModelPresets: [AiModelPricingPreset] = [
        AiModelPricingPreset(
            id: "local-cli",
            displayName: "Local / CLI",
            matchPatterns: ["cli:", "ollama", "localhost", "127.0.0.1", "local:"],
            rate: .zero
        ),
        AiModelPricingPreset(
            id: "deepseek-v4.1-flash",
            displayName: "DeepSeek V4.1 Flash",
            matchPatterns: ["deepseek-v4.1-flash", "deepseek-v4-flash", "deepseek-flash"],
            rate: AiScenarioPricingRate(inputUsdPer1M: 0.14, outputUsdPer1M: 0.28)
        ),
        AiModelPricingPreset(
            id: "deepseek-reasoner",
            displayName: "DeepSeek Reasoner / R1",
            matchPatterns: ["deepseek-reasoner", "deepseek-r1"],
            rate: AiScenarioPricingRate(inputUsdPer1M: 0.55, outputUsdPer1M: 2.19)
        ),
        AiModelPricingPreset(
            id: "deepseek-chat",
            displayName: "DeepSeek Chat",
            matchPatterns: ["deepseek-chat", "deepseek-v3", "deepseek-v4"],
            rate: AiScenarioPricingRate(inputUsdPer1M: 0.27, outputUsdPer1M: 1.10)
        ),
        AiModelPricingPreset(
            id: "gpt-4o-mini",
            displayName: "GPT-4o mini",
            matchPatterns: ["gpt-4o-mini", "4o-mini"],
            rate: AiScenarioPricingRate(inputUsdPer1M: 0.15, outputUsdPer1M: 0.60)
        ),
        AiModelPricingPreset(
            id: "gpt-4o",
            displayName: "GPT-4o",
            matchPatterns: ["gpt-4o"],
            rate: AiScenarioPricingRate(inputUsdPer1M: 2.50, outputUsdPer1M: 10.00)
        ),
        AiModelPricingPreset(
            id: "o4-mini",
            displayName: "o4-mini / o3-mini",
            matchPatterns: ["o4-mini", "o3-mini", "o1-mini"],
            rate: AiScenarioPricingRate(inputUsdPer1M: 1.10, outputUsdPer1M: 4.40)
        ),
        AiModelPricingPreset(
            id: "gpt-5",
            displayName: "GPT-5",
            matchPatterns: ["gpt-5"],
            rate: AiScenarioPricingRate(inputUsdPer1M: 1.25, outputUsdPer1M: 10.00)
        ),
        AiModelPricingPreset(
            id: "claude-haiku",
            displayName: "Claude Haiku",
            matchPatterns: ["claude-haiku", "claude-3-5-haiku", "claude-3-haiku", "haiku"],
            rate: AiScenarioPricingRate(inputUsdPer1M: 0.80, outputUsdPer1M: 4.00)
        ),
        AiModelPricingPreset(
            id: "claude-sonnet",
            displayName: "Claude Sonnet",
            matchPatterns: ["claude-sonnet", "claude-3-7-sonnet", "claude-3-5-sonnet", "sonnet"],
            rate: AiScenarioPricingRate(inputUsdPer1M: 3.00, outputUsdPer1M: 15.00)
        ),
        AiModelPricingPreset(
            id: "gemini-2.5-flash",
            displayName: "Gemini 2.5 Flash",
            matchPatterns: ["gemini-2.5-flash", "gemini-2.0-flash", "gemini-flash", "flash"],
            rate: AiScenarioPricingRate(inputUsdPer1M: 0.15, outputUsdPer1M: 0.60)
        ),
        AiModelPricingPreset(
            id: "gemini-2.5-pro",
            displayName: "Gemini 2.5 Pro",
            matchPatterns: ["gemini-2.5-pro", "gemini-pro"],
            rate: AiScenarioPricingRate(inputUsdPer1M: 1.25, outputUsdPer1M: 10.00)
        ),
    ]

    /// Resolves the curated default $/1M rate for a model name and optional protocol string.
    public static func defaultRate(
        forModel model: String,
        protocolName: String? = nil
    ) -> AiScenarioPricingRate {
        if let protocolName {
            let lowerProto = protocolName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if lowerProto.hasPrefix("cli") || lowerProto.hasPrefix("acp") {
                return .zero
            }
        }
        let lowerModel = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lowerModel.isEmpty {
            return fallbackRate
        }
        for preset in defaultModelPresets {
            if preset.matchPatterns.contains(where: { lowerModel.contains($0) }) {
                return preset.rate
            }
        }
        return fallbackRate
    }

    /// Resolves the effective pricing rate for a telemetry record (scenario override or model default).
    public static func effectiveRate(
        for record: AiTelemetryRecord,
        pricing: AiPricingPreferences
    ) -> (rate: AiScenarioPricingRate, isCustom: Bool) {
        if let overrideRate = pricing.override(for: record.scenario) {
            return (overrideRate, true)
        }
        return (
            defaultRate(forModel: record.model, protocolName: record.protocolName),
            false
        )
    }

    /// Computes estimated USD cost for a single record, returning `nil` if no token counts were reported.
    public static func estimateRecordCostUsd(
        _ record: AiTelemetryRecord,
        rate: AiScenarioPricingRate
    ) -> Double? {
        guard record.inputTokens != nil || record.outputTokens != nil || record.reasoningTokens != nil else {
            return nil
        }
        let inTokens = Double(record.inputTokens ?? 0)
        let outAndReasoningTokens = Double((record.outputTokens ?? 0) + (record.reasoningTokens ?? 0))
        let inUsd = (inTokens / 1_000_000.0) * max(0, rate.inputUsdPer1M)
        let outUsd = (outAndReasoningTokens / 1_000_000.0) * max(0, rate.outputUsdPer1M)
        return inUsd + outUsd
    }

    /// Aggregates estimated USD spend per scenario across the telemetry summary's records.
    public static func estimateCost(
        summary: AiTelemetrySummaryResult,
        pricing: AiPricingPreferences
    ) -> AiCostSummary {
        struct Bucket {
            var calls: UInt64 = 0
            var inputTokens: UInt64 = 0
            var outputTokens: UInt64 = 0
            var reasoningTokens: UInt64 = 0
            var estimatedUsd: Double = 0
            var weightedInputRateNumerator: Double = 0
            var weightedOutputRateNumerator: Double = 0
            var sumInputRate: Double = 0
            var sumOutputRate: Double = 0
            var hasCustomOverride: Bool = false
        }

        var buckets: [AiScenario: Bucket] = [:]
        var pricedRecordCount = 0
        var unpricedRecordCount = 0

        for record in summary.recentRecords {
            let (rate, isCustom) = effectiveRate(for: record, pricing: pricing)
            var bucket = buckets[record.scenario] ?? Bucket()
            bucket.calls += 1
            bucket.hasCustomOverride = bucket.hasCustomOverride || isCustom
            bucket.sumInputRate += rate.inputUsdPer1M
            bucket.sumOutputRate += rate.outputUsdPer1M

            if let recordUsd = estimateRecordCostUsd(record, rate: rate) {
                pricedRecordCount += 1
                let inTok = record.inputTokens ?? 0
                let outTok = record.outputTokens ?? 0
                let reasonTok = record.reasoningTokens ?? 0
                bucket.inputTokens += inTok
                bucket.outputTokens += outTok
                bucket.reasoningTokens += reasonTok
                bucket.estimatedUsd += recordUsd
                bucket.weightedInputRateNumerator += Double(inTok) * rate.inputUsdPer1M
                bucket.weightedOutputRateNumerator += Double(outTok + reasonTok) * rate.outputUsdPer1M
            } else {
                unpricedRecordCount += 1
            }

            buckets[record.scenario] = bucket
        }

        var rows: [AiScenarioCostRow] = []
        var totalEstimatedUsd = 0.0

        for scenario in canonicalScenarioOrder {
            guard let bucket = buckets[scenario], bucket.calls > 0 else { continue }
            let overrideRate = pricing.override(for: scenario)
            let effectiveInput: Double
            let effectiveOutput: Double
            if let overrideRate {
                effectiveInput = overrideRate.inputUsdPer1M
                effectiveOutput = overrideRate.outputUsdPer1M
            } else {
                let billedOut = bucket.outputTokens + bucket.reasoningTokens
                effectiveInput = bucket.inputTokens > 0
                    ? bucket.weightedInputRateNumerator / Double(bucket.inputTokens)
                    : bucket.sumInputRate / Double(bucket.calls)
                effectiveOutput = billedOut > 0
                    ? bucket.weightedOutputRateNumerator / Double(billedOut)
                    : bucket.sumOutputRate / Double(bucket.calls)
            }

            totalEstimatedUsd += bucket.estimatedUsd
            rows.append(
                AiScenarioCostRow(
                    scenario: scenario,
                    calls: bucket.calls,
                    inputTokens: bucket.inputTokens,
                    outputTokens: bucket.outputTokens,
                    reasoningTokens: bucket.reasoningTokens,
                    estimatedUsd: bucket.estimatedUsd,
                    effectiveInputPer1M: effectiveInput,
                    effectiveOutputPer1M: effectiveOutput,
                    hasCustomOverride: bucket.hasCustomOverride
                )
            )
        }

        return AiCostSummary(
            totalEstimatedUsd: totalEstimatedUsd,
            rows: rows,
            pricedRecordCount: pricedRecordCount,
            unpricedRecordCount: unpricedRecordCount
        )
    }

    /// Formats an estimated USD amount with adaptive sub-cent precision.
    public static func formatUsd(_ amount: Double) -> String {
        guard amount.isFinite, amount > 0 else { return "$0.00" }
        if amount < 0.0001 {
            return "<$0.0001"
        }
        if amount < 0.01 {
            return String(format: "$%.4f", amount)
        }
        if amount < 1.0 {
            return String(format: "$%.3f", amount)
        }
        return String(format: "$%.2f", amount)
    }

    /// Formats a single $/1M numeric rate concisely (e.g., `0.14`, `2.50`, `10.00`).
    public static func formatRateValue(_ usdPer1M: Double) -> String {
        guard usdPer1M.isFinite, usdPer1M >= 0 else { return "0.00" }
        return String(format: "%.2f", usdPer1M)
    }

    /// Formats an input/output $/1M rate pair for compact tabular display.
    public static func formatRatePair(inputPer1M: Double, outputPer1M: Double) -> String {
        "$\(formatRateValue(inputPer1M)) / $\(formatRateValue(outputPer1M))"
    }
}
