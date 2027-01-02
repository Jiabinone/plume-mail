import Foundation

/// Single inbox list row payload sent to `ai.translate_batch_stream`.
public struct BatchTranslateRowInput: Codable, Sendable, Equatable {
    public var messageId: String
    public var subject: String
    public var snippet: String
    public var sourceLanguageCode: String?

    enum CodingKeys: String, CodingKey {
        case messageId = "message_id"
        case subject
        case snippet
        case sourceLanguageCode = "source_language_code"
    }

    public init(
        messageId: String,
        subject: String,
        snippet: String,
        sourceLanguageCode: String? = nil
    ) {
        self.messageId = messageId
        self.subject = subject
        self.snippet = snippet
        self.sourceLanguageCode = sourceLanguageCode
    }
}

/// Request payload for the `ai.translate_batch_stream` JSON-RPC method.
public struct AiTranslateBatchStreamParams: Codable, Sendable, Equatable {
    public var streamId: String?
    public var targetLanguage: String?
    public var tone: String?
    public var forceRefresh: Bool
    public var items: [BatchTranslateRowInput]
    public var glossary: [TranslationGlossaryParam]

    enum CodingKeys: String, CodingKey {
        case streamId = "stream_id"
        case targetLanguage = "target_language"
        case tone
        case forceRefresh = "force_refresh"
        case items
        case glossary
    }

    public init(
        streamId: String? = nil,
        targetLanguage: String? = nil,
        tone: String? = nil,
        forceRefresh: Bool = false,
        items: [BatchTranslateRowInput],
        glossary: [TranslationGlossaryParam] = []
    ) {
        self.streamId = streamId
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.forceRefresh = forceRefresh
        self.items = items
        self.glossary = glossary
    }
}

/// Single translated inbox row returned synchronously in `cachedItems` or incrementally
/// via `DaemonEvent.aiStreamDelta` (`kind == "translate_batch_item"`).
public struct BatchTranslatedRowItem: Codable, Sendable, Equatable {
    public var messageId: String
    public var targetLanguage: String
    public var sourceLanguageCode: String?
    public var translatedSubject: String
    public var translatedSnippet: String
    public var fromCache: Bool
    public var completedCount: Int
    public var totalCount: Int

    enum CodingKeys: String, CodingKey {
        case messageId = "message_id"
        case targetLanguage = "target_language"
        case sourceLanguageCode = "source_language_code"
        case translatedSubject = "translated_subject"
        case translatedSnippet = "translated_snippet"
        case fromCache = "from_cache"
        case completedCount = "completed_count"
        case totalCount = "total_count"
    }

    public init(
        messageId: String,
        targetLanguage: String,
        sourceLanguageCode: String? = nil,
        translatedSubject: String,
        translatedSnippet: String,
        fromCache: Bool = false,
        completedCount: Int = 0,
        totalCount: Int = 0
    ) {
        self.messageId = messageId
        self.targetLanguage = targetLanguage
        self.sourceLanguageCode = sourceLanguageCode
        self.translatedSubject = translatedSubject
        self.translatedSnippet = translatedSnippet
        self.fromCache = fromCache
        self.completedCount = completedCount
        self.totalCount = totalCount
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.messageId = try c.decode(String.self, forKey: .messageId)
        self.targetLanguage = try c.decode(String.self, forKey: .targetLanguage)
        self.sourceLanguageCode = try c.decodeIfPresent(String.self, forKey: .sourceLanguageCode)
        self.translatedSubject = try c.decodeIfPresent(String.self, forKey: .translatedSubject) ?? ""
        self.translatedSnippet = try c.decodeIfPresent(String.self, forKey: .translatedSnippet) ?? ""
        self.fromCache = try c.decodeIfPresent(Bool.self, forKey: .fromCache) ?? false
        self.completedCount = try c.decodeIfPresent(Int.self, forKey: .completedCount) ?? 0
        self.totalCount = try c.decodeIfPresent(Int.self, forKey: .totalCount) ?? 0
    }
}

/// Immediate acknowledgment returned by `ai.translate_batch_stream` containing all
/// SQLite-cached rows resolved upfront and the remaining count streaming asynchronously.
public struct AiTranslateBatchStreamResult: Codable, Sendable, Equatable {
    public var streamId: String
    public var targetLanguage: String
    public var cachedItems: [BatchTranslatedRowItem]
    public var pendingCount: Int
    public var totalCount: Int
    public var isDemo: Bool

    enum CodingKeys: String, CodingKey {
        case streamId = "stream_id"
        case targetLanguage = "target_language"
        case cachedItems = "cached_items"
        case pendingCount = "pending_count"
        case totalCount = "total_count"
        case isDemo = "is_demo"
    }

    public init(
        streamId: String,
        targetLanguage: String,
        cachedItems: [BatchTranslatedRowItem] = [],
        pendingCount: Int = 0,
        totalCount: Int = 0,
        isDemo: Bool = false
    ) {
        self.streamId = streamId
        self.targetLanguage = targetLanguage
        self.cachedItems = cachedItems
        self.pendingCount = pendingCount
        self.totalCount = totalCount
        self.isDemo = isDemo
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.streamId = try c.decode(String.self, forKey: .streamId)
        self.targetLanguage = try c.decode(String.self, forKey: .targetLanguage)
        self.cachedItems = try c.decodeIfPresent([BatchTranslatedRowItem].self, forKey: .cachedItems) ?? []
        self.pendingCount = try c.decodeIfPresent(Int.self, forKey: .pendingCount) ?? 0
        self.totalCount = try c.decodeIfPresent(Int.self, forKey: .totalCount) ?? 0
        self.isDemo = try c.decodeIfPresent(Bool.self, forKey: .isDemo) ?? false
    }
}
