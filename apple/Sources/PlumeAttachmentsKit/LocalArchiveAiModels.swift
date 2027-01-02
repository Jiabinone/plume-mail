import Foundation
import PlumeModels

// MARK: - Message Translation Models

/// Reading layout for a translated local archive message.
public enum LocalArchiveTranslationLayout: String, Codable, Sendable, CaseIterable, Identifiable {
    case bilingual
    case translatedOnly

    public var id: String { rawValue }

    public var l10nKey: String { "local_archive_ai.layout.\(rawValue)" }
}

/// Single aligned source + translated paragraph pair for an archived `.eml` / `.mbox` message.
public struct LocalArchiveBilingualParagraph: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let index: Int
    public let sourceText: String
    public let translatedText: String

    public var id: Int { index }

    public init(index: Int, sourceText: String, translatedText: String) {
        self.index = index
        self.sourceText = sourceText
        self.translatedText = translatedText
    }
}

// MARK: - Key Facts & Fact Guard Models

/// Semantic kind for an extracted fact across local archive messages.
public enum LocalArchiveKeyFactKind: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case amount
    case date
    case owner
    case decision
    case risk
    case reference

    public var id: String { rawValue }

    public var l10nKey: String { "local_archive_ai.fact_kind.\(rawValue)" }

    public var sfSymbolName: String {
        switch self {
        case .amount: "dollarsign.circle"
        case .date: "calendar.badge.clock"
        case .owner: "person.text.rectangle"
        case .decision: "checkmark.seal"
        case .risk: "exclamationmark.triangle"
        case .reference: "number.circle"
        }
    }
}

/// Structured entity, amount, date, decision, or risk item extracted from archive messages.
public struct LocalArchiveKeyFactItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let kind: LocalArchiveKeyFactKind
    public let label: String
    public let value: String
    public let context: String
    public let citedMessageIndices: [Int]

    public init(
        id: String = UUID().uuidString,
        kind: LocalArchiveKeyFactKind,
        label: String,
        value: String,
        context: String,
        citedMessageIndices: [Int] = []
    ) {
        self.id = id
        self.kind = kind
        self.label = label
        self.value = value
        self.context = context
        self.citedMessageIndices = citedMessageIndices
    }
}

/// Verification status of a single high-stakes source token (currency, date, reference ID).
public struct LocalArchiveFactGuardToken: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let kind: LocalArchiveKeyFactKind
    public let token: String
    public let isPreserved: Bool

    public init(id: String, kind: LocalArchiveKeyFactKind, token: String, isPreserved: Bool) {
        self.id = id
        self.kind = kind
        self.token = token
        self.isPreserved = isPreserved
    }
}

/// Deterministic Archive Fact Guard report checking preservation of currencies, dates, and reference numbers.
public struct LocalArchiveFactGuardReport: Codable, Sendable, Equatable, Hashable {
    public let items: [LocalArchiveFactGuardToken]

    public init(items: [LocalArchiveFactGuardToken] = []) {
        self.items = items
    }

    public var totalCount: Int { items.count }
    public var preservedCount: Int { items.filter(\.isPreserved).count }
    public var allPreserved: Bool { !items.isEmpty && preservedCount == totalCount }
    public var missingTokens: [LocalArchiveFactGuardToken] { items.filter { !$0.isPreserved } }
}

/// Cached bilingual translation, executive brief, and Fact Guard result for one archived message.
public struct LocalArchiveMessageAiTranslation: Codable, Sendable, Equatable {
    public let messageId: String
    public let detectedSourceLanguage: String
    public let targetLanguage: TranslationTargetLanguage
    public let translatedSubject: String
    public let paragraphs: [LocalArchiveBilingualParagraph]
    public let briefBullets: [String]
    public let keyFacts: [LocalArchiveKeyFactItem]
    public let factGuard: LocalArchiveFactGuardReport
    public let glossaryTermCount: Int
    public let wasTruncated: Bool
    public let isHeuristicFallback: Bool
    public let generatedAt: Date

    public init(
        messageId: String,
        detectedSourceLanguage: String,
        targetLanguage: TranslationTargetLanguage,
        translatedSubject: String,
        paragraphs: [LocalArchiveBilingualParagraph],
        briefBullets: [String],
        keyFacts: [LocalArchiveKeyFactItem],
        factGuard: LocalArchiveFactGuardReport,
        glossaryTermCount: Int = 0,
        wasTruncated: Bool = false,
        isHeuristicFallback: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.messageId = messageId
        self.detectedSourceLanguage = detectedSourceLanguage
        self.targetLanguage = targetLanguage
        self.translatedSubject = translatedSubject
        self.paragraphs = paragraphs
        self.briefBullets = briefBullets
        self.keyFacts = keyFacts
        self.factGuard = factGuard
        self.glossaryTermCount = glossaryTermCount
        self.wasTruncated = wasTruncated
        self.isHeuristicFallback = isHeuristicFallback
        self.generatedAt = generatedAt
    }
}

// MARK: - Cross-Archive Historian Dossier & Q&A Models

/// Chronological milestone or key decision synthesized across archived messages.
public struct LocalArchiveTimelineMilestone: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let dateLabel: String
    public let title: String
    public let detail: String
    public let citedMessageIndices: [Int]

    public init(
        id: String = UUID().uuidString,
        dateLabel: String,
        title: String,
        detail: String,
        citedMessageIndices: [Int] = []
    ) {
        self.id = id
        self.dateLabel = dateLabel
        self.title = title
        self.detail = detail
        self.citedMessageIndices = citedMessageIndices
    }
}

/// Complete bilingual archive dossier produced by the Cross-Archive AI Historian.
public struct LocalArchiveHistorianDossier: Codable, Sendable, Equatable {
    public let archiveName: String
    public let targetLanguage: TranslationTargetLanguage
    public let messageCountAnalyzed: Int
    public let totalMessagesInScope: Int
    public let executiveOverview: String
    public let milestones: [LocalArchiveTimelineMilestone]
    public let keyFacts: [LocalArchiveKeyFactItem]
    public let factGuard: LocalArchiveFactGuardReport
    public let isHeuristicFallback: Bool
    public let generatedAt: Date

    public init(
        archiveName: String,
        targetLanguage: TranslationTargetLanguage,
        messageCountAnalyzed: Int,
        totalMessagesInScope: Int,
        executiveOverview: String,
        milestones: [LocalArchiveTimelineMilestone],
        keyFacts: [LocalArchiveKeyFactItem],
        factGuard: LocalArchiveFactGuardReport,
        isHeuristicFallback: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.archiveName = archiveName
        self.targetLanguage = targetLanguage
        self.messageCountAnalyzed = messageCountAnalyzed
        self.totalMessagesInScope = totalMessagesInScope
        self.executiveOverview = executiveOverview
        self.milestones = milestones
        self.keyFacts = keyFacts
        self.factGuard = factGuard
        self.isHeuristicFallback = isHeuristicFallback
        self.generatedAt = generatedAt
    }
}

/// Speaker role inside the Cross-Archive Q&A Copilot.
public enum LocalArchiveQaRole: String, Codable, Sendable {
    case user
    case assistant
}

/// Single turn in the Cross-Archive cited Q&A conversation.
public struct LocalArchiveQaTurn: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let role: LocalArchiveQaRole
    public let text: String
    public let citedMessageIndices: [Int]
    public let factGuard: LocalArchiveFactGuardReport?
    public let createdAt: Date

    public init(
        id: String = UUID().uuidString,
        role: LocalArchiveQaRole,
        text: String,
        citedMessageIndices: [Int] = [],
        factGuard: LocalArchiveFactGuardReport? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.citedMessageIndices = citedMessageIndices
        self.factGuard = factGuard
        self.createdAt = createdAt
    }
}

/// Active tab inside `LocalArchiveAiHistorianSheetView`.
public enum LocalArchiveHistorianTab: String, Codable, Sendable, CaseIterable, Identifiable {
    case dossier
    case qa

    public var id: String { rawValue }

    public var l10nKey: String { "local_archive_ai.historian.tab.\(rawValue)" }

    public var sfSymbolName: String {
        switch self {
        case .dossier: "clock.arrow.trianglehead.counterclockwise.rotate.90"
        case .qa: "bubble.left.and.text.bubble.right"
        }
    }
}

/// 24-hour TTL wrapper for SQLite KV cached archive translations and historian dossiers.
public struct LocalArchiveAiCacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    public let cachedAt: Date
    public let payload: Payload

    public init(cachedAt: Date = Date(), payload: Payload) {
        self.cachedAt = cachedAt
        self.payload = payload
    }

    public func isExpired(ttl: TimeInterval = 86_400, now: Date = Date()) -> Bool {
        now.timeIntervalSince(cachedAt) > ttl
    }
}
