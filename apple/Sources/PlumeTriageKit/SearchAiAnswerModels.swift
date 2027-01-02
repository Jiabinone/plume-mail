import Foundation
import PlumeModels

/// Preferred output language for inline live-streaming AI search synthesis.
public enum SearchAiAnswerOutputLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case auto
    case zhHans
    case en
    case ja

    public var id: String { rawValue }

    public func resolvedLanguageCode(appLocaleCode: String) -> String {
        switch self {
        case .auto:
            return appLocaleCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
        case .zhHans:
            return "zh-Hans"
        case .en:
            return "en"
        case .ja:
            return "ja"
        }
    }

    public var aiOutputLanguageParam: String? {
        switch self {
        case .auto: nil
        case .zhHans: "zh-Hans"
        case .en: "en"
        case .ja: "ja"
        }
    }

    public var shortTag: String {
        switch self {
        case .auto: "Auto"
        case .zhHans: "中文"
        case .en: "EN"
        case .ja: "日本語"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .auto: SearchAiAnswerL10n.string("search_ai.lang.auto", localeCode: localeCode)
        case .zhHans: SearchAiAnswerL10n.string("search_ai.lang.zh_hans", localeCode: localeCode)
        case .en: SearchAiAnswerL10n.string("search_ai.lang.en", localeCode: localeCode)
        case .ja: SearchAiAnswerL10n.string("search_ai.lang.ja", localeCode: localeCode)
        }
    }
}

/// A single grounded source email evidence item linked to an inline `[N]` citation.
public struct SearchAiEvidenceItem: Codable, Sendable, Identifiable, Hashable {
    public var id: String { "\(index)-\(messageId)" }
    public var index: Int
    public var messageId: String
    public var sender: String
    public var subject: String
    public var detectedLanguage: String
    public var bilingualTakeaway: String
    public var originalSnippet: String
    public var dateTs: Int64

    public init(
        index: Int,
        messageId: String,
        sender: String,
        subject: String,
        detectedLanguage: String,
        bilingualTakeaway: String,
        originalSnippet: String,
        dateTs: Int64 = 0
    ) {
        self.index = index
        self.messageId = messageId
        self.sender = sender
        self.subject = subject
        self.detectedLanguage = detectedLanguage
        self.bilingualTakeaway = bilingualTakeaway
        self.originalSnippet = originalSnippet
        self.dateTs = dateTs
    }
}

/// A suggested cross-language or broadened query when current search returns zero hits.
public struct SearchAiSuggestedQuery: Codable, Sendable, Identifiable, Hashable {
    public var id: String { query.lowercased() }
    public var query: String
    public var rationale: String

    public init(query: String, rationale: String) {
        self.query = query
        self.rationale = rationale
    }
}

/// Completed (or canceled partial) synthesis result for the inline search AI answer strip.
public struct SearchAiAnswerSynthesis: Codable, Sendable, Equatable {
    public var query: String
    public var outputLanguage: SearchAiAnswerOutputLanguage
    public var resolvedLanguageCode: String
    public var answerText: String
    public var reasoningTrace: String
    public var evidence: [SearchAiEvidenceItem]
    public var suggestedQueries: [SearchAiSuggestedQuery]
    public var citedIndices: [Int]
    public var glossaryInjectedCount: Int
    public var ttftMs: Int?
    public var elapsedMs: Int
    public var charsPerSecond: Double
    public var isDemo: Bool
    public var isZeroHitRecovery: Bool
    public var wasCanceled: Bool
    public var detectedLanguages: [String]

    public init(
        query: String,
        outputLanguage: SearchAiAnswerOutputLanguage,
        resolvedLanguageCode: String,
        answerText: String,
        reasoningTrace: String,
        evidence: [SearchAiEvidenceItem],
        suggestedQueries: [SearchAiSuggestedQuery] = [],
        citedIndices: [Int] = [],
        glossaryInjectedCount: Int = 0,
        ttftMs: Int? = nil,
        elapsedMs: Int = 0,
        charsPerSecond: Double = 0,
        isDemo: Bool = false,
        isZeroHitRecovery: Bool = false,
        wasCanceled: Bool = false,
        detectedLanguages: [String] = []
    ) {
        self.query = query
        self.outputLanguage = outputLanguage
        self.resolvedLanguageCode = resolvedLanguageCode
        self.answerText = answerText
        self.reasoningTrace = reasoningTrace
        self.evidence = evidence
        self.suggestedQueries = suggestedQueries
        self.citedIndices = citedIndices
        self.glossaryInjectedCount = glossaryInjectedCount
        self.ttftMs = ttftMs
        self.elapsedMs = elapsedMs
        self.charsPerSecond = charsPerSecond
        self.isDemo = isDemo
        self.isZeroHitRecovery = isZeroHitRecovery
        self.wasCanceled = wasCanceled
        self.detectedLanguages = detectedLanguages
    }
}

/// Snapshot of in-flight streaming progress rendered by `SearchAiAnswerStripView`.
public struct SearchAiAnswerStreamSnapshot: Codable, Sendable, Equatable {
    public var query: String
    public var isStreaming: Bool
    public var isReasoningActive: Bool
    public var displayText: String
    public var reasoningText: String
    public var ttftMs: Int?
    public var elapsedMs: Int
    public var charsPerSecond: Double
    public var glossaryInjectedCount: Int
    public var isDemo: Bool

    public init(
        query: String,
        isStreaming: Bool,
        isReasoningActive: Bool,
        displayText: String,
        reasoningText: String,
        ttftMs: Int? = nil,
        elapsedMs: Int = 0,
        charsPerSecond: Double = 0,
        glossaryInjectedCount: Int = 0,
        isDemo: Bool = false
    ) {
        self.query = query
        self.isStreaming = isStreaming
        self.isReasoningActive = isReasoningActive
        self.displayText = displayText
        self.reasoningText = reasoningText
        self.ttftMs = ttftMs
        self.elapsedMs = elapsedMs
        self.charsPerSecond = charsPerSecond
        self.glossaryInjectedCount = glossaryInjectedCount
        self.isDemo = isDemo
    }
}

/// In-memory session cache key isolating answers by query, top-8 message IDs, and output language.
public struct SearchAiAnswerCacheKey: Hashable, Sendable {
    public let normalizedQuery: String
    public let messageIdsSignature: String
    public let resolvedLanguageCode: String

    public init(
        query: String,
        messages: [MessageSummary],
        outputLanguage: SearchAiAnswerOutputLanguage,
        appLocaleCode: String
    ) {
        self.normalizedQuery = query
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let topIds = messages.prefix(8).map(\.id)
        self.messageIdsSignature = topIds.isEmpty ? "EMPTY" : topIds.joined(separator: ",")
        self.resolvedLanguageCode = outputLanguage.resolvedLanguageCode(appLocaleCode: appLocaleCode)
    }
}
