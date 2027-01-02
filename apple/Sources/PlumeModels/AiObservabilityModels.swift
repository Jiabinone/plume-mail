import Foundation

public struct AiTelemetryRecord: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let timestampTs: Int64
    public let scenario: AiScenario
    public let model: String
    public let protocolName: String
    public let sseFallback: Bool
    public let reasoningChunks: UInt64
    public let latencyMs: UInt64
    public let inputTokens: UInt64?
    public let outputTokens: UInt64?
    public let reasoningTokens: UInt64?
    public let ok: Bool
    public let errorSummary: String?

    enum CodingKeys: String, CodingKey {
        case id, scenario, model, ok
        case timestampTs = "timestamp_ts"
        case protocolName = "protocol"
        case sseFallback = "sse_fallback"
        case reasoningChunks = "reasoning_chunks"
        case latencyMs = "latency_ms"
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case reasoningTokens = "reasoning_tokens"
        case errorSummary = "error_summary"
    }

    public init(
        id: String,
        timestampTs: Int64,
        scenario: AiScenario,
        model: String,
        protocolName: String,
        sseFallback: Bool,
        reasoningChunks: UInt64,
        latencyMs: UInt64,
        inputTokens: UInt64?,
        outputTokens: UInt64?,
        reasoningTokens: UInt64?,
        ok: Bool,
        errorSummary: String?
    ) {
        self.id = id
        self.timestampTs = timestampTs
        self.scenario = scenario
        self.model = model
        self.protocolName = protocolName
        self.sseFallback = sseFallback
        self.reasoningChunks = reasoningChunks
        self.latencyMs = latencyMs
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.reasoningTokens = reasoningTokens
        self.ok = ok
        self.errorSummary = errorSummary
    }

    public var totalTokens: UInt64 {
        (inputTokens ?? 0) + (outputTokens ?? 0)
    }

    public var isResponsesProtocol: Bool {
        protocolName.hasPrefix("responses")
    }
}

public struct AiTelemetryScenarioStat: Codable, Sendable, Equatable, Identifiable {
    public var id: String { scenario.rawValue }
    public let scenario: AiScenario
    public let calls: UInt64
    public let successCalls: UInt64
    public let totalTokens: UInt64
    public let avgLatencyMs: UInt64

    enum CodingKeys: String, CodingKey {
        case scenario, calls
        case successCalls = "success_calls"
        case totalTokens = "total_tokens"
        case avgLatencyMs = "avg_latency_ms"
    }

    public init(
        scenario: AiScenario,
        calls: UInt64,
        successCalls: UInt64,
        totalTokens: UInt64,
        avgLatencyMs: UInt64
    ) {
        self.scenario = scenario
        self.calls = calls
        self.successCalls = successCalls
        self.totalTokens = totalTokens
        self.avgLatencyMs = avgLatencyMs
    }
}

public struct AiTelemetrySummaryResult: Codable, Sendable, Equatable {
    public let totalCalls: UInt64
    public let successCalls: UInt64
    public let errorCalls: UInt64
    public let responsesCalls: UInt64
    public let chatCompletionsCalls: UInt64
    public let cliCalls: UInt64
    public let totalInputTokens: UInt64
    public let totalOutputTokens: UInt64
    public let totalReasoningTokens: UInt64
    public let avgLatencyMs: UInt64
    public let p95LatencyMs: UInt64
    public let byScenario: [AiTelemetryScenarioStat]
    public let recentRecords: [AiTelemetryRecord]
    public let isDemoSeeded: Bool

    enum CodingKeys: String, CodingKey {
        case totalCalls = "total_calls"
        case successCalls = "success_calls"
        case errorCalls = "error_calls"
        case responsesCalls = "responses_calls"
        case chatCompletionsCalls = "chat_completions_calls"
        case cliCalls = "cli_calls"
        case totalInputTokens = "total_input_tokens"
        case totalOutputTokens = "total_output_tokens"
        case totalReasoningTokens = "total_reasoning_tokens"
        case avgLatencyMs = "avg_latency_ms"
        case p95LatencyMs = "p95_latency_ms"
        case byScenario = "by_scenario"
        case recentRecords = "recent_records"
        case isDemoSeeded = "is_demo_seeded"
    }

    public init(
        totalCalls: UInt64,
        successCalls: UInt64,
        errorCalls: UInt64,
        responsesCalls: UInt64,
        chatCompletionsCalls: UInt64,
        cliCalls: UInt64,
        totalInputTokens: UInt64,
        totalOutputTokens: UInt64,
        totalReasoningTokens: UInt64,
        avgLatencyMs: UInt64,
        p95LatencyMs: UInt64,
        byScenario: [AiTelemetryScenarioStat],
        recentRecords: [AiTelemetryRecord],
        isDemoSeeded: Bool
    ) {
        self.totalCalls = totalCalls
        self.successCalls = successCalls
        self.errorCalls = errorCalls
        self.responsesCalls = responsesCalls
        self.chatCompletionsCalls = chatCompletionsCalls
        self.cliCalls = cliCalls
        self.totalInputTokens = totalInputTokens
        self.totalOutputTokens = totalOutputTokens
        self.totalReasoningTokens = totalReasoningTokens
        self.avgLatencyMs = avgLatencyMs
        self.p95LatencyMs = p95LatencyMs
        self.byScenario = byScenario
        self.recentRecords = recentRecords
        self.isDemoSeeded = isDemoSeeded
    }

    public static let empty = AiTelemetrySummaryResult(
        totalCalls: 0,
        successCalls: 0,
        errorCalls: 0,
        responsesCalls: 0,
        chatCompletionsCalls: 0,
        cliCalls: 0,
        totalInputTokens: 0,
        totalOutputTokens: 0,
        totalReasoningTokens: 0,
        avgLatencyMs: 0,
        p95LatencyMs: 0,
        byScenario: [],
        recentRecords: [],
        isDemoSeeded: false
    )

    public var totalTokens: UInt64 {
        totalInputTokens + totalOutputTokens
    }

    public var successRate: Double {
        guard totalCalls > 0 else { return 0 }
        return Double(successCalls) / Double(totalCalls)
    }

    public var responsesShare: Double {
        guard totalCalls > 0 else { return 0 }
        return Double(responsesCalls) / Double(totalCalls)
    }
}

public struct AiTelemetryClearResult: Codable, Sendable, Equatable {
    public let cleared: Int

    public init(cleared: Int) {
        self.cleared = cleared
    }
}
