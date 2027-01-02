import Foundation

/// Request parameters for the `ai.batch_analyze_stream` JSON-RPC endpoint.
public struct AiBatchAnalyzeStreamParams: Encodable, Sendable, Equatable {
    public var streamId: String?
    public var messageIds: [String]
    public var mode: String
    public var outputLanguage: String?
    public var uiLocale: String?
    public var forceRefresh: Bool
    public var injectStoredGlossary: Bool

    enum CodingKeys: String, CodingKey {
        case streamId = "stream_id"
        case messageIds = "message_ids"
        case mode
        case outputLanguage = "output_language"
        case uiLocale = "ui_locale"
        case forceRefresh = "force_refresh"
        case injectStoredGlossary = "inject_stored_glossary"
    }

    public init(
        streamId: String? = nil,
        messageIds: [String],
        mode: String = "executive_brief",
        outputLanguage: String? = nil,
        uiLocale: String? = nil,
        forceRefresh: Bool = false,
        injectStoredGlossary: Bool = true
    ) {
        self.streamId = streamId
        self.messageIds = messageIds
        self.mode = mode
        self.outputLanguage = outputLanguage
        self.uiLocale = uiLocale
        self.forceRefresh = forceRefresh
        self.injectStoredGlossary = injectStoredGlossary
    }
}

/// Immediate acknowledgment returned by `ai.batch_analyze_stream`.
/// When `cached` is `true` and `forceRefresh` is `false`, `result` is hydrated immediately.
public struct AiBatchAnalyzeStreamStartResult: Codable, Sendable, Equatable {
    public var streamId: String
    public var cached: Bool
    public var glossaryInjectedCount: Int
    public var analyzedCount: Int
    public var result: AiBatchAnalyzeResult?

    enum CodingKeys: String, CodingKey {
        case streamId = "stream_id"
        case cached
        case glossaryInjectedCount = "glossary_injected_count"
        case analyzedCount = "analyzed_count"
        case result
    }

    public init(
        streamId: String,
        cached: Bool,
        glossaryInjectedCount: Int,
        analyzedCount: Int,
        result: AiBatchAnalyzeResult? = nil
    ) {
        self.streamId = streamId
        self.cached = cached
        self.glossaryInjectedCount = glossaryInjectedCount
        self.analyzedCount = analyzedCount
        self.result = result
    }
}
