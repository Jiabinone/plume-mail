import Foundation
import PlumeModels

public enum AttachmentOcrStudioTab: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case bilingual
    case facts
    case rawAndQa

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .bilingual: "character.book.closed"
        case .facts: "checklist"
        case .rawAndQa: "doc.text.magnifyingglass"
        }
    }

    public var l10nKey: String {
        switch self {
        case .bilingual: "ocr_studio.tab.bilingual"
        case .facts: "ocr_studio.tab.facts"
        case .rawAndQa: "ocr_studio.tab.raw_and_qa"
        }
    }
}

public struct AttachmentOcrBilingualSegment: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let pageNumber: Int
    public let cleanedOriginal: String
    public let translatedText: String
    public let matchedGlossaryTerms: [String]

    public init(
        id: String,
        pageNumber: Int,
        cleanedOriginal: String,
        translatedText: String,
        matchedGlossaryTerms: [String] = []
    ) {
        self.id = id
        self.pageNumber = pageNumber
        self.cleanedOriginal = cleanedOriginal
        self.translatedText = translatedText
        self.matchedGlossaryTerms = matchedGlossaryTerms
    }
}

public enum AttachmentOcrFactCategory: String, Codable, Sendable, CaseIterable, Hashable {
    case issuer
    case date
    case reference
    case amount
    case party
    case clause
    case other

    public var l10nKey: String {
        "ocr_studio.fact_category.\(rawValue)"
    }

    public var systemImage: String {
        switch self {
        case .issuer: "building.2"
        case .date: "calendar"
        case .reference: "number"
        case .amount: "dollarsign.circle"
        case .party: "person.2"
        case .clause: "doc.plaintext"
        case .other: "tag"
        }
    }

    public static func parse(_ raw: String?) -> AttachmentOcrFactCategory {
        guard let normalized = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !normalized.isEmpty else {
            return .other
        }
        switch normalized {
        case "issuer", "vendor", "supplier", "company": return .issuer
        case "date", "deadline", "period", "time": return .date
        case "reference", "ref", "id", "invoice", "number", "code": return .reference
        case "amount", "total", "price", "fee", "currency", "money": return .amount
        case "party", "customer", "recipient", "client": return .party
        case "clause", "term", "terms", "risk": return .clause
        default: return .other
        }
    }
}

public struct AttachmentOcrStructuredFact: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let label: String
    public let value: String
    public let translatedValue: String
    public let category: AttachmentOcrFactCategory

    public init(
        id: String,
        label: String,
        value: String,
        translatedValue: String = "",
        category: AttachmentOcrFactCategory = .other
    ) {
        self.id = id
        self.label = label
        self.value = value
        self.translatedValue = translatedValue
        self.category = category
    }
}

public struct AttachmentOcrFactGuardReport: Codable, Sendable, Equatable, Hashable {
    public let checkedTokens: [String]
    public let missingTokens: [String]
    public let isAllPreserved: Bool

    public init(
        checkedTokens: [String],
        missingTokens: [String],
        isAllPreserved: Bool? = nil
    ) {
        self.checkedTokens = checkedTokens
        self.missingTokens = missingTokens
        self.isAllPreserved = isAllPreserved ?? missingTokens.isEmpty
    }
}

public struct AttachmentOcrBilingualReport: Codable, Sendable, Equatable {
    public let detectedSourceLanguage: String
    public let targetLanguage: TranslationTargetLanguage
    public let tone: TranslationTone
    public let documentType: String
    public let summary: String
    public let cleanedFullText: String
    public let segments: [AttachmentOcrBilingualSegment]
    public let facts: [AttachmentOcrStructuredFact]
    public let actionItems: [String]
    public let confidenceNote: String
    public let factGuard: AttachmentOcrFactGuardReport
    public let isDemoFallback: Bool
    public let generatedAtTs: Int64

    public init(
        detectedSourceLanguage: String,
        targetLanguage: TranslationTargetLanguage,
        tone: TranslationTone,
        documentType: String,
        summary: String,
        cleanedFullText: String,
        segments: [AttachmentOcrBilingualSegment],
        facts: [AttachmentOcrStructuredFact],
        actionItems: [String],
        confidenceNote: String,
        factGuard: AttachmentOcrFactGuardReport,
        isDemoFallback: Bool,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.detectedSourceLanguage = detectedSourceLanguage
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.documentType = documentType
        self.summary = summary
        self.cleanedFullText = cleanedFullText
        self.segments = segments
        self.facts = facts
        self.actionItems = actionItems
        self.confidenceNote = confidenceNote
        self.factGuard = factGuard
        self.isDemoFallback = isDemoFallback
        self.generatedAtTs = generatedAtTs
    }
}

public struct AttachmentOcrQaTurn: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let question: String
    public let answer: String
    public let evidenceQuote: String?
    public let isDemoFallback: Bool

    public init(
        id: UUID = UUID(),
        question: String,
        answer: String,
        evidenceQuote: String? = nil,
        isDemoFallback: Bool = false
    ) {
        self.id = id
        self.question = question
        self.answer = answer
        self.evidenceQuote = evidenceQuote
        self.isDemoFallback = isDemoFallback
    }
}
