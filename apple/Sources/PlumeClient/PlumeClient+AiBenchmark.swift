import Foundation
import PlumeModels

/// RPC payload for `ai.benchmark_probe`.
public struct AiBenchmarkProbeParamsPayload: Encodable, Sendable {
    public let config_override: AiConfig?
    public let api_key_plaintext: String?
    public let protocol_override: OpenAiProtocol?
    public let model_override: String?
    public let reasoning_effort_override: ReasoningEffort?
    public let temperature_override: Float?
    public let target_language: String
    public let tone: String?
    public let sample_subject: String
    public let sample_body: String
    public let glossary: [TranslationGlossaryParam]
    public let expected_facts: [String]

    public init(
        configOverride: AiConfig? = nil,
        apiKeyPlaintext: String? = nil,
        protocolOverride: OpenAiProtocol? = nil,
        modelOverride: String? = nil,
        reasoningEffortOverride: ReasoningEffort? = nil,
        temperatureOverride: Float? = nil,
        targetLanguage: String,
        tone: String? = nil,
        sampleSubject: String,
        sampleBody: String,
        glossary: [TranslationGlossaryParam] = [],
        expectedFacts: [String] = []
    ) {
        self.config_override = configOverride
        self.api_key_plaintext = apiKeyPlaintext
        self.protocol_override = protocolOverride
        self.model_override = modelOverride
        self.reasoning_effort_override = reasoningEffortOverride
        self.temperature_override = temperatureOverride
        self.target_language = targetLanguage
        self.tone = tone
        self.sample_subject = sampleSubject
        self.sample_body = sampleBody
        self.glossary = glossary
        self.expected_facts = expectedFacts
    }
}

/// Measured TTFT, throughput, and deterministic translation fidelity metrics returned by `ai.benchmark_probe`.
public struct AiBenchmarkProbeResult: Decodable, Sendable, Equatable {
    public let ok: Bool
    public let error: String?
    public let isDemoSimulated: Bool
    public let protocolUsed: String
    public let modelUsed: String
    public let reasoningEffort: String
    public let ttftMs: UInt64
    public let totalLatencyMs: UInt64
    public let outputChars: UInt64
    public let charsPerSec: Double
    public let translatedSubject: String
    public let translatedBody: String
    public let glossaryTotal: UInt32
    public let glossaryMatched: UInt32
    public let glossaryScorePct: UInt8
    public let matchedTerms: [String]
    public let missedTerms: [String]
    public let factsTotal: UInt32
    public let factsPreserved: UInt32
    public let factsScorePct: UInt8
    public let missingFacts: [String]
    public let overallScore: UInt8

    enum CodingKeys: String, CodingKey {
        case ok, error
        case isDemoSimulated = "is_demo_simulated"
        case protocolUsed = "protocol_used"
        case modelUsed = "model_used"
        case reasoningEffort = "reasoning_effort"
        case ttftMs = "ttft_ms"
        case totalLatencyMs = "total_latency_ms"
        case outputChars = "output_chars"
        case charsPerSec = "chars_per_sec"
        case translatedSubject = "translated_subject"
        case translatedBody = "translated_body"
        case glossaryTotal = "glossary_total"
        case glossaryMatched = "glossary_matched"
        case glossaryScorePct = "glossary_score_pct"
        case matchedTerms = "matched_terms"
        case missedTerms = "missed_terms"
        case factsTotal = "facts_total"
        case factsPreserved = "facts_preserved"
        case factsScorePct = "facts_score_pct"
        case missingFacts = "missing_facts"
        case overallScore = "overall_score"
    }
}

extension PlumeAPIClient {
    /// Runs a non-destructive streaming translation probe against the Rust daemon to measure
    /// true TTFT, throughput, glossary lock compliance, and numeric/date fact preservation.
    public func aiBenchmarkProbe(
        configOverride: AiConfig? = nil,
        apiKeyPlaintext: String? = nil,
        protocolOverride: OpenAiProtocol? = nil,
        modelOverride: String? = nil,
        reasoningEffortOverride: ReasoningEffort? = nil,
        temperatureOverride: Float? = nil,
        targetLanguage: String,
        tone: String? = nil,
        sampleSubject: String,
        sampleBody: String,
        glossary: [TranslationGlossaryParam] = [],
        expectedFacts: [String] = []
    ) async throws -> AiBenchmarkProbeResult {
        let trimmedModel = modelOverride?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveModel = (trimmedModel?.isEmpty == false) ? trimmedModel : nil
        let trimmedKey = apiKeyPlaintext?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveKey = (trimmedKey?.isEmpty == false) ? trimmedKey : nil
        let payload = AiBenchmarkProbeParamsPayload(
            configOverride: configOverride,
            apiKeyPlaintext: effectiveKey,
            protocolOverride: protocolOverride,
            modelOverride: effectiveModel,
            reasoningEffortOverride: reasoningEffortOverride,
            temperatureOverride: temperatureOverride,
            targetLanguage: targetLanguage,
            tone: tone,
            sampleSubject: sampleSubject,
            sampleBody: sampleBody,
            glossary: glossary,
            expectedFacts: expectedFacts
        )
        return try await call(method: "ai.benchmark_probe", params: payload)
    }
}
