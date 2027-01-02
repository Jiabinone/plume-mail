import Foundation

/// Request payload for the `ai.complete_text_stream` JSON-RPC method.
public struct AiCompleteTextStreamParams: Encodable, Sendable, Equatable {
    public var streamId: String?
    public var system: String?
    public var prompt: String
    public var scenario: String?
    public var outputLanguage: String?
    public var responseFormat: String?
    public var glossary: [TranslationGlossaryParam]?
    public var injectStoredGlossary: Bool?

    enum CodingKeys: String, CodingKey {
        case streamId = "stream_id"
        case system
        case prompt
        case scenario
        case outputLanguage = "output_language"
        case responseFormat = "response_format"
        case glossary
        case injectStoredGlossary = "inject_stored_glossary"
    }

    public init(
        streamId: String? = nil,
        system: String? = nil,
        prompt: String,
        scenario: String? = "analysis",
        outputLanguage: String? = nil,
        responseFormat: String? = nil,
        glossary: [TranslationGlossaryParam]? = nil,
        injectStoredGlossary: Bool? = true
    ) {
        self.streamId = streamId
        self.system = system
        self.prompt = prompt
        self.scenario = scenario
        self.outputLanguage = outputLanguage
        self.responseFormat = responseFormat
        self.glossary = glossary
        self.injectStoredGlossary = injectStoredGlossary
    }
}

/// Immediate acknowledgment returned by `ai.complete_text_stream` before SSE deltas arrive.
public struct AiCompleteTextStreamResult: Codable, Sendable, Equatable {
    public var streamId: String
    public var scenario: String
    public var glossaryInjectedCount: Int
    public var isDemo: Bool

    enum CodingKeys: String, CodingKey {
        case streamId = "stream_id"
        case scenario
        case glossaryInjectedCount = "glossary_injected_count"
        case isDemo = "is_demo"
    }

    public init(
        streamId: String,
        scenario: String,
        glossaryInjectedCount: Int,
        isDemo: Bool
    ) {
        self.streamId = streamId
        self.scenario = scenario
        self.glossaryInjectedCount = glossaryInjectedCount
        self.isDemo = isDemo
    }
}

/// Scenario router choices exposed by the Live Bilingual Streaming Workbench.
public enum AiStreamingScenarioOption: String, Codable, CaseIterable, Identifiable, Sendable {
    case translation = "translation"
    case compose = "compose"
    case analysis = "analysis"
    case triage = "triage"
    case general = "general"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .translation: "character.book.closed"
        case .compose: "square.and.pencil"
        case .analysis: "waveform.path.ecg"
        case .triage: "tray.2"
        case .general: "sparkles"
        }
    }

    public var aiScenario: AiScenario {
        switch self {
        case .translation: .translation
        case .compose: .compose
        case .analysis: .analysis
        case .triage: .triage
        case .general: .general
        }
    }
}
