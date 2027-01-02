import Foundation
import Observation

/// Domain classification for decoded acronyms, abbreviations, and cross-border jargon.
package enum JargonDomainCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case all
    case legal
    case finance
    case engineering
    case logistics
    case business
    case regional

    package var id: String { rawValue }

    package static var filterCases: [JargonDomainCategory] {
        allCases
    }

    package static var entryCases: [JargonDomainCategory] {
        [.legal, .finance, .engineering, .logistics, .business, .regional]
    }

    package var sfSymbol: String {
        switch self {
        case .all: "square.grid.2x2"
        case .legal: "scale.3d"
        case .finance: "banknote"
        case .engineering: "cpu"
        case .logistics: "shippingbox"
        case .business: "briefcase"
        case .regional: "globe.asia.australia"
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        BilingualJargonDecoderL10n.string("jargon.domain.\(rawValue)", localeCode: localeCode)
    }

    /// Normalizes free-form AI domain labels into a canonical category.
    package static func parse(_ raw: String?) -> JargonDomainCategory {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
        switch norm {
        case "legal", "law", "compliance", "privacy", "contract", "regulatory":
            return .legal
        case "finance", "accounting", "tax", "payment", "treasury", "billing", "saas":
            return .finance
        case "engineering", "tech", "technical", "security", "infra", "devops", "it", "software", "standard":
            return .engineering
        case "logistics", "trade", "shipping", "supplychain", "incoterms", "customs", "freight", "procurement":
            return .logistics
        case "regional", "local", "cjk", "japanese", "german", "european", "entity":
            return .regional
        case "business", "commercial", "operations", "ops", "sales", "support", "corporate":
            return .business
        default:
            return .business
        }
    }
}

/// Disambiguation and specialist risk tier for a decoded term.
package enum JargonComplexityLevel: String, Codable, Sendable {
    case ambiguous
    case specialist
    case standard

    package var sfSymbol: String {
        switch self {
        case .ambiguous: "exclamationmark.triangle.fill"
        case .specialist: "graduationcap.fill"
        case .standard: "checkmark.circle"
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        BilingualJargonDecoderL10n.string("jargon.complexity.\(rawValue)", localeCode: localeCode)
    }

    package static func parse(_ raw: String?) -> JargonComplexityLevel {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
        switch norm {
        case "ambiguous", "polysemous", "highrisk", "confusing":
            return .ambiguous
        case "specialist", "domain", "expert", "technical", "regulatory":
            return .specialist
        case "standard", "common", "routine":
            return .standard
        default:
            return .specialist
        }
    }
}

/// A single decoded acronym, regulatory code, or industry jargon entry tied to glossary locking.
package struct DecodedJargonEntry: Identifiable, Equatable, Codable, Sendable {
    package var id: String
    package var term: String
    package var expansion: String
    package var domain: JargonDomainCategory
    package var complexity: JargonComplexityLevel
    package var nativeExplanation: String
    package var contextualImplication: String
    package var disambiguationNote: String?
    package var preferredTranslation: String
    package var preserveOriginalInGlossary: Bool
    package var clarificationQuestionTarget: String?
    package var clarificationQuestionNative: String?
    package var occurrenceCount: Int
    package var isFromAi: Bool

    package init(
        id: String? = nil,
        term: String,
        expansion: String,
        domain: JargonDomainCategory,
        complexity: JargonComplexityLevel,
        nativeExplanation: String,
        contextualImplication: String,
        disambiguationNote: String? = nil,
        preferredTranslation: String,
        preserveOriginalInGlossary: Bool,
        clarificationQuestionTarget: String? = nil,
        clarificationQuestionNative: String? = nil,
        occurrenceCount: Int = 1,
        isFromAi: Bool = false
    ) {
        let normalizedKey = term
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        self.id = id ?? (normalizedKey.isEmpty ? UUID().uuidString : normalizedKey)
        self.term = term
        self.expansion = expansion
        self.domain = domain
        self.complexity = complexity
        self.nativeExplanation = nativeExplanation
        self.contextualImplication = contextualImplication
        self.disambiguationNote = disambiguationNote
        self.preferredTranslation = preferredTranslation
        self.preserveOriginalInGlossary = preserveOriginalInGlossary
        self.clarificationQuestionTarget = clarificationQuestionTarget
        self.clarificationQuestionNative = clarificationQuestionNative
        self.occurrenceCount = max(1, occurrenceCount)
        self.isFromAi = isFromAi
    }
}

/// Complete bilingual jargon & acronym decoding report for a single message and output locale.
package struct BilingualJargonReport: Equatable, Codable, Sendable {
    package var messageId: String
    package var outputLocaleCode: String
    package var detectedSourceLanguage: String
    package var summaryNote: String
    package var entries: [DecodedJargonEntry]
    package var isAiEnriched: Bool
    package var generatedAt: Date

    package init(
        messageId: String,
        outputLocaleCode: String,
        detectedSourceLanguage: String,
        summaryNote: String,
        entries: [DecodedJargonEntry],
        isAiEnriched: Bool,
        generatedAt: Date = Date()
    ) {
        self.messageId = messageId
        self.outputLocaleCode = outputLocaleCode
        self.detectedSourceLanguage = detectedSourceLanguage
        self.summaryNote = summaryNote
        self.entries = entries
        self.isAiEnriched = isAiEnriched
        self.generatedAt = generatedAt
    }

    package var ambiguousCount: Int {
        entries.filter { $0.complexity == .ambiguous }.count
    }
}

/// Bounded in-memory LRU session cache (max 32 reports) keyed by `"\(messageId)|\(outputLocaleCode)"`.
@Observable
@MainActor
package final class BilingualJargonDecoderCache {
    package static let shared = BilingualJargonDecoderCache()
    package static let maxEntries = 32

    private var reportsByKey: [String: BilingualJargonReport] = [:]
    private var lruKeys: [String] = []

    package init() {}

    package func cacheKey(messageId: String, outputLocaleCode: String) -> String {
        "\(messageId)|\(outputLocaleCode)"
    }

    package func report(forMessageId messageId: String, outputLocaleCode: String) -> BilingualJargonReport? {
        let key = cacheKey(messageId: messageId, outputLocaleCode: outputLocaleCode)
        guard let existing = reportsByKey[key] else { return nil }
        touchKey(key)
        return existing
    }

    package func hasCachedReport(forMessageId messageId: String, outputLocaleCode: String) -> Bool {
        let key = cacheKey(messageId: messageId, outputLocaleCode: outputLocaleCode)
        return reportsByKey[key] != nil
    }

    package func hasAnyCachedReport(forMessageId messageId: String) -> Bool {
        let prefix = "\(messageId)|"
        return reportsByKey.keys.contains { $0.hasPrefix(prefix) }
    }

    package func store(_ report: BilingualJargonReport) {
        let key = cacheKey(messageId: report.messageId, outputLocaleCode: report.outputLocaleCode)
        reportsByKey[key] = report
        touchKey(key)
        while lruKeys.count > Self.maxEntries {
            let evicted = lruKeys.removeFirst()
            reportsByKey.removeValue(forKey: evicted)
        }
    }

    package func remove(forMessageId messageId: String, outputLocaleCode: String) {
        let key = cacheKey(messageId: messageId, outputLocaleCode: outputLocaleCode)
        reportsByKey.removeValue(forKey: key)
        lruKeys.removeAll { $0 == key }
    }

    package func clear() {
        reportsByKey.removeAll()
        lruKeys.removeAll()
    }

    package var count: Int {
        reportsByKey.count
    }

    private func touchKey(_ key: String) {
        lruKeys.removeAll { $0 == key }
        lruKeys.append(key)
    }
}
