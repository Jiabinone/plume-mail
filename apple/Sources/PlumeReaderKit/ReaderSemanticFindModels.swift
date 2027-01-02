import Foundation
import PlumeModels

// MARK: - Indexed Passage Segment

public struct ReaderPassageSegment: Identifiable, Codable, Sendable, Equatable {
    public var id: Int { index }
    /// 1-based paragraph index for consistent `[P1]`, `[P2]` citations across prompt, parser, and UI.
    public let index: Int
    public let text: String
    public let charOffset: Int
    public let detectedLanguageHint: String?

    public init(
        index: Int,
        text: String,
        charOffset: Int,
        detectedLanguageHint: String? = nil
    ) {
        self.index = index
        self.text = text
        self.charOffset = charOffset
        self.detectedLanguageHint = detectedLanguageHint
    }
}

// MARK: - Match Classification

public enum ReaderSemanticMatchKind: String, Codable, Sendable, CaseIterable, Equatable {
    case exact = "exact"
    case crossLanguage = "cross_language"
    case semantic = "semantic"
    case implied = "implied"

    public var systemImage: String {
        switch self {
        case .exact: "text.magnifyingglass"
        case .crossLanguage: "character.book.closed"
        case .semantic: "sparkles"
        case .implied: "lightbulb"
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        ReaderSemanticFindL10n.string("match_kind.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> ReaderSemanticMatchKind {
        guard let raw else { return .semantic }
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch normalized {
        case "exact", "literal":
            return .exact
        case "cross_language", "crosslanguage", "bilingual", "translated":
            return .crossLanguage
        case "implied", "inferred", "contextual":
            return .implied
        default:
            return .semantic
        }
    }
}

// MARK: - Fact Anchor Models

public enum ReaderSemanticFactKind: String, Codable, Sendable, CaseIterable, Equatable {
    case date = "date"
    case amount = "amount"
    case entity = "entity"
    case term = "term"

    public var systemImage: String {
        switch self {
        case .date: "calendar"
        case .amount: "dollarsign.circle"
        case .entity: "building.2"
        case .term: "bookmark"
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        ReaderSemanticFindL10n.string("fact_kind.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> ReaderSemanticFactKind {
        guard let raw else { return .term }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "date", "time", "deadline", "duration":
            return .date
        case "amount", "currency", "money", "number", "price", "fee", "rate", "percent":
            return .amount
        case "entity", "org", "organization", "company", "person", "product":
            return .entity
        default:
            return .term
        }
    }
}

public struct ReaderSemanticFactItem: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let kind: ReaderSemanticFactKind
    public let originalValue: String
    public let localizedMeaning: String
    public let preservedInTranslation: Bool

    public init(
        id: String? = nil,
        kind: ReaderSemanticFactKind,
        originalValue: String,
        localizedMeaning: String,
        preservedInTranslation: Bool
    ) {
        self.id = id ?? "\(kind.rawValue)::\(originalValue.lowercased())"
        self.kind = kind
        self.originalValue = originalValue
        self.localizedMeaning = localizedMeaning
        self.preservedInTranslation = preservedInTranslation
    }
}

// MARK: - Term Suggestion

public struct ReaderSemanticTermSuggestion: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let source: String
    public let target: String
    public let note: String

    public init(
        id: String? = nil,
        source: String,
        target: String,
        note: String = ""
    ) {
        self.id = id ?? "\(source.lowercased())=>\(target.lowercased())"
        self.source = source
        self.target = target
        self.note = note
    }
}

// MARK: - Ranked Hit & Report

public struct ReaderSemanticFindHit: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let paragraphIndex: Int
    public let relevanceScore: Int
    public let matchKind: ReaderSemanticMatchKind
    public let sourceQuote: String
    public let translatedExcerpt: String
    public let whyItMatches: String
    public let facts: [ReaderSemanticFactItem]
    public let suggestedTerms: [ReaderSemanticTermSuggestion]

    public var allFactsPreserved: Bool {
        facts.allSatisfy(\.preservedInTranslation)
    }

    public init(
        id: String? = nil,
        paragraphIndex: Int,
        relevanceScore: Int,
        matchKind: ReaderSemanticMatchKind,
        sourceQuote: String,
        translatedExcerpt: String,
        whyItMatches: String,
        facts: [ReaderSemanticFactItem] = [],
        suggestedTerms: [ReaderSemanticTermSuggestion] = []
    ) {
        let clampedScore = max(0, min(100, relevanceScore))
        self.id = id ?? "hit-p\(paragraphIndex)-\(abs(sourceQuote.hashValue))"
        self.paragraphIndex = max(1, paragraphIndex)
        self.relevanceScore = clampedScore
        self.matchKind = matchKind
        self.sourceQuote = sourceQuote
        self.translatedExcerpt = translatedExcerpt
        self.whyItMatches = whyItMatches
        self.facts = facts
        self.suggestedTerms = suggestedTerms
    }
}

public enum ReaderSemanticFindSource: String, Codable, Sendable, Equatable {
    case ai = "ai"
    case localFallback = "local_fallback"
    case demo = "demo"

    public func localizedTitle(localeCode: String) -> String {
        ReaderSemanticFindL10n.string("source.\(rawValue)", localeCode: localeCode)
    }
}

public struct ReaderSemanticFactGuardSummary: Codable, Sendable, Equatable {
    public let totalFacts: Int
    public let preservedCount: Int
    public let missingValues: [String]

    public var allPreserved: Bool {
        missingValues.isEmpty
    }

    public init(
        totalFacts: Int,
        preservedCount: Int,
        missingValues: [String] = []
    ) {
        self.totalFacts = max(0, totalFacts)
        self.preservedCount = max(0, min(totalFacts, preservedCount))
        self.missingValues = missingValues
    }

    public static let empty = ReaderSemanticFactGuardSummary(
        totalFacts: 0,
        preservedCount: 0,
        missingValues: []
    )
}

public struct ReaderSemanticFindReport: Codable, Sendable, Equatable {
    public let query: String
    public let targetLanguage: TranslationTargetLanguage
    public let detectedEmailLanguage: String?
    public let directAnswerBilingual: String
    public let hits: [ReaderSemanticFindHit]
    public let source: ReaderSemanticFindSource
    public let latencyMs: Int?
    public let factGuardSummary: ReaderSemanticFactGuardSummary
    public let passageCount: Int
    public let generatedAt: Date

    public init(
        query: String,
        targetLanguage: TranslationTargetLanguage,
        detectedEmailLanguage: String? = nil,
        directAnswerBilingual: String,
        hits: [ReaderSemanticFindHit],
        source: ReaderSemanticFindSource,
        latencyMs: Int? = nil,
        factGuardSummary: ReaderSemanticFactGuardSummary,
        passageCount: Int,
        generatedAt: Date = Date()
    ) {
        self.query = query
        self.targetLanguage = targetLanguage
        self.detectedEmailLanguage = detectedEmailLanguage
        self.directAnswerBilingual = directAnswerBilingual
        self.hits = hits
        self.source = source
        self.latencyMs = latencyMs
        self.factGuardSummary = factGuardSummary
        self.passageCount = passageCount
        self.generatedAt = generatedAt
    }
}

// MARK: - Quick Topic Presets & Search History

public enum ReaderSemanticQueryPreset: String, CaseIterable, Identifiable, Sendable {
    case costsAndFees = "costs_and_fees"
    case deadlinesAndDates = "deadlines_and_dates"
    case actionRequests = "action_requests"
    case risksAndExceptions = "risks_and_exceptions"
    case deliverables = "deliverables"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .costsAndFees: "yensign.circle"
        case .deadlinesAndDates: "calendar.badge.clock"
        case .actionRequests: "checklist"
        case .risksAndExceptions: "exclamationmark.shield"
        case .deliverables: "shippingbox"
        }
    }

    public func localizedChipTitle(localeCode: String) -> String {
        ReaderSemanticFindL10n.string("preset.\(rawValue).chip", localeCode: localeCode)
    }

    public func queryText(localeCode: String) -> String {
        ReaderSemanticFindL10n.string("preset.\(rawValue).query", localeCode: localeCode)
    }
}

public struct ReaderSemanticSearchHistoryItem: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let query: String
    public let targetLanguage: TranslationTargetLanguage
    public let hitCount: Int
    public let source: ReaderSemanticFindSource
    public let report: ReaderSemanticFindReport

    public init(
        id: UUID = UUID(),
        report: ReaderSemanticFindReport
    ) {
        self.id = id
        self.query = report.query
        self.targetLanguage = report.targetLanguage
        self.hitCount = report.hits.count
        self.source = report.source
        self.report = report
    }
}
