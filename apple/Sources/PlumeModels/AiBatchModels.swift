import Foundation

/// Single cross-language structured fact row returned by `ai.batch_analyze`.
public struct AiBatchFactRow: Codable, Sendable, Equatable, Identifiable {
    public var id: String { messageId }

    public let messageId: String
    public let sender: String
    public let topic: String
    public let keyValue: String
    public let detectedLanguage: String
    public let translatedSummary: String

    public init(
        messageId: String,
        sender: String,
        topic: String,
        keyValue: String,
        detectedLanguage: String,
        translatedSummary: String
    ) {
        self.messageId = messageId
        self.sender = sender
        self.topic = topic
        self.keyValue = keyValue
        self.detectedLanguage = detectedLanguage
        self.translatedSummary = translatedSummary
    }

    enum CodingKeys: String, CodingKey {
        case messageId = "message_id"
        case sender
        case topic
        case keyValue = "key_value"
        case detectedLanguage = "detected_language"
        case translatedSummary = "translated_summary"
    }
}

/// Priority & triage action recommendation returned by `ai.batch_analyze`.
public struct AiBatchTriageItem: Codable, Sendable, Equatable, Identifiable {
    public var id: String { messageId }

    public let messageId: String
    public let priority: String
    public let recommendedAction: String
    public let reason: String

    public init(
        messageId: String,
        priority: String,
        recommendedAction: String,
        reason: String
    ) {
        self.messageId = messageId
        self.priority = priority
        self.recommendedAction = recommendedAction
        self.reason = reason
    }

    enum CodingKeys: String, CodingKey {
        case messageId = "message_id"
        case priority
        case recommendedAction = "recommended_action"
        case reason
    }
}

/// Grounded multi-message AI synthesis, comparison matrix, and priority triage result.
public struct AiBatchAnalyzeResult: Codable, Sendable, Equatable {
    public let mode: String
    public let outputLanguage: String
    public let headline: String
    public let keyFindings: [String]
    public let comparisonRows: [AiBatchFactRow]
    public let triageItems: [AiBatchTriageItem]
    public let analyzedCount: Int
    public let languagesDetected: [String]
    public let cached: Bool

    public init(
        mode: String,
        outputLanguage: String,
        headline: String,
        keyFindings: [String],
        comparisonRows: [AiBatchFactRow],
        triageItems: [AiBatchTriageItem],
        analyzedCount: Int,
        languagesDetected: [String],
        cached: Bool
    ) {
        self.mode = mode
        self.outputLanguage = outputLanguage
        self.headline = headline
        self.keyFindings = keyFindings
        self.comparisonRows = comparisonRows
        self.triageItems = triageItems
        self.analyzedCount = analyzedCount
        self.languagesDetected = languagesDetected
        self.cached = cached
    }

    enum CodingKeys: String, CodingKey {
        case mode
        case outputLanguage = "output_language"
        case headline
        case keyFindings = "key_findings"
        case comparisonRows = "comparison_rows"
        case triageItems = "triage_items"
        case analyzedCount = "analyzed_count"
        case languagesDetected = "languages_detected"
        case cached
    }
}
