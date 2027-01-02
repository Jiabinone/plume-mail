import Foundation
import PlumeModels

/// Display mode for translated table headers and cells in the Table Extractor grid.
public enum EmailTableAiDisplayMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case original
    case translated
    case bilingual

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        EmailTableAiL10n.string("table_ai.display_mode.\(rawValue)", localeCode: localeCode)
    }
}

/// Active tab inside the trailing AI Table Analyst drawer.
public enum EmailTableAiDrawerTab: String, CaseIterable, Identifiable, Sendable {
    case insights
    case bilingual
    case qa

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .insights: "sparkles"
        case .bilingual: "character.book.closed"
        case .qa: "bubble.left.and.bubble.right"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        EmailTableAiL10n.string("table_ai.drawer.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// Risk / anomaly severity rank for table audit findings.
public enum EmailTableAiSeverity: String, CaseIterable, Identifiable, Codable, Sendable {
    case high
    case medium
    case low

    public var id: String { rawValue }

    public var sortRank: Int {
        switch self {
        case .high: 0
        case .medium: 1
        case .low: 2
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        EmailTableAiL10n.string("table_ai.severity.\(rawValue)", localeCode: localeCode)
    }
}

/// Glossary-aware, numeric-shielded translation payload for an extracted email table.
public struct EmailTableTranslationResult: Codable, Equatable, Sendable {
    public let targetLanguage: TranslationTargetLanguage
    public let translatedHeaders: [String]
    public let translatedRows: [[String]]
    public let cellLookup: [String: String]
    public let skippedNumericCount: Int
    public let glossaryTermsApplied: Int
    public let verifiedCellCount: Int
    public let generatedAt: Date
    public var fromCache: Bool
    public let isDemoFallback: Bool

    public init(
        targetLanguage: TranslationTargetLanguage,
        translatedHeaders: [String],
        translatedRows: [[String]],
        cellLookup: [String: String] = [:],
        skippedNumericCount: Int,
        glossaryTermsApplied: Int,
        verifiedCellCount: Int = 0,
        generatedAt: Date = Date(),
        fromCache: Bool = false,
        isDemoFallback: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.translatedHeaders = translatedHeaders
        self.translatedRows = translatedRows
        self.cellLookup = cellLookup
        self.skippedNumericCount = skippedNumericCount
        self.glossaryTermsApplied = glossaryTermsApplied
        self.verifiedCellCount = verifiedCellCount
        self.generatedAt = generatedAt
        self.fromCache = fromCache
        self.isDemoFallback = isDemoFallback
    }

    /// Resolves the translated header for `columnIndex`, falling back to the original header.
    public func translatedHeader(at columnIndex: Int, fallback: String) -> String {
        if columnIndex >= 0 && columnIndex < translatedHeaders.count {
            let candidate = translatedHeaders[columnIndex].trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidate.isEmpty { return candidate }
        }
        let key = fallback.trimmingCharacters(in: .whitespacesAndNewlines)
        if let mapped = cellLookup[key], !mapped.isEmpty { return mapped }
        return fallback
    }

    /// Resolves the translated text for a cell (works even when the table grid is filtered or sorted).
    public func translatedCell(original: String, rowIndex: Int? = nil, columnIndex: Int? = nil) -> String {
        let key = original.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return original }
        if let r = rowIndex, let c = columnIndex,
           r >= 0 && r < translatedRows.count,
           c >= 0 && c < translatedRows[r].count {
            let candidate = translatedRows[r][c].trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidate.isEmpty { return candidate }
        }
        if let mapped = cellLookup[key], !mapped.isEmpty {
            return mapped
        }
        return original
    }
}

/// Executive takeaway synthesized from the table with an optional clickable row citation.
public struct EmailTableAiTakeaway: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let citedRowIndex: Int?
    public let metricHighlight: String?

    public init(
        id: String = UUID().uuidString,
        title: String,
        detail: String,
        citedRowIndex: Int? = nil,
        metricHighlight: String? = nil
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.citedRowIndex = citedRowIndex
        self.metricHighlight = metricHighlight
    }
}

/// Flagged pricing, specification, unit, or completeness anomaly in the table.
public struct EmailTableAiAnomaly: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let severity: EmailTableAiSeverity
    public let rowIndex: Int?
    public let columnIndex: Int?
    public let quotedValue: String?

    public init(
        id: String = UUID().uuidString,
        title: String,
        detail: String,
        severity: EmailTableAiSeverity,
        rowIndex: Int? = nil,
        columnIndex: Int? = nil,
        quotedValue: String? = nil
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.severity = severity
        self.rowIndex = rowIndex
        self.columnIndex = columnIndex
        self.quotedValue = quotedValue
    }
}

/// Structured executive brief & anomaly radar report for an extracted email table.
public struct EmailTableAiBrief: Codable, Equatable, Sendable {
    public let targetLanguage: TranslationTargetLanguage
    public let headline: String
    public let summary: String
    public let recommendedAction: String
    public let detectedSourceLanguage: String
    public let takeaways: [EmailTableAiTakeaway]
    public let anomalies: [EmailTableAiAnomaly]
    public let generatedAt: Date
    public var fromCache: Bool
    public let isHeuristicFallback: Bool
    public let isDemoFallback: Bool

    public init(
        targetLanguage: TranslationTargetLanguage,
        headline: String,
        summary: String,
        recommendedAction: String,
        detectedSourceLanguage: String,
        takeaways: [EmailTableAiTakeaway],
        anomalies: [EmailTableAiAnomaly],
        generatedAt: Date = Date(),
        fromCache: Bool = false,
        isHeuristicFallback: Bool = false,
        isDemoFallback: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.headline = headline
        self.summary = summary
        self.recommendedAction = recommendedAction
        self.detectedSourceLanguage = detectedSourceLanguage
        self.takeaways = takeaways
        self.anomalies = anomalies
        self.generatedAt = generatedAt
        self.fromCache = fromCache
        self.isHeuristicFallback = isHeuristicFallback
        self.isDemoFallback = isDemoFallback
    }
}

/// A single natural-language Q&A turn grounded in the extracted table.
public struct EmailTableAiQaTurn: Identifiable, Equatable, Sendable {
    public let id: String
    public let question: String
    public let answer: String
    public let citedRows: [Int]
    public let createdAt: Date

    public init(
        id: String = UUID().uuidString,
        question: String,
        answer: String,
        citedRows: [Int] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.question = question
        self.answer = answer
        self.citedRows = citedRows
        self.createdAt = createdAt
    }
}

/// Follow-up intent for the Cross-Language Inquiry Studio.
public enum EmailTableAiInquiryIntent: String, CaseIterable, Identifiable, Codable, Sendable {
    case clarifyPricing = "clarify_pricing"
    case requestRevision = "request_revision"
    case confirmApprove = "confirm_approve"
    case askMissingDetails = "ask_missing_details"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .clarifyPricing: "dollarsign.circle"
        case .requestRevision: "slider.horizontal.3"
        case .confirmApprove: "checkmark.seal"
        case .askMissingDetails: "questionmark.square.dashed"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        EmailTableAiL10n.string("table_ai.inquiry.intent.\(rawValue)", localeCode: localeCode)
    }
}

/// Tone selector for generated cross-language inquiries.
public enum EmailTableAiInquiryTone: String, CaseIterable, Identifiable, Codable, Sendable {
    case diplomatic
    case direct
    case executive

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        EmailTableAiL10n.string("table_ai.inquiry.tone.\(rawValue)", localeCode: localeCode)
    }
}

/// Single numeric / currency / percentage / date token verified by the Cell & Numeric Fact Guard.
public struct EmailTableAiFactGuardItem: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let token: String
    public let rowIndex: Int?
    public let isVerified: Bool

    public init(id: String = UUID().uuidString, token: String, rowIndex: Int? = nil, isVerified: Bool) {
        self.id = id
        self.token = token
        self.rowIndex = rowIndex
        self.isVerified = isVerified
    }
}

/// Aggregated result from verifying referenced table facts inside an outgoing inquiry draft.
public struct EmailTableAiFactGuardResult: Equatable, Sendable {
    public let items: [EmailTableAiFactGuardItem]

    public init(items: [EmailTableAiFactGuardItem]) {
        self.items = items
    }

    public var verifiedTokens: [String] {
        items.filter(\.isVerified).map(\.token)
    }

    public var missingTokens: [String] {
        items.filter { !$0.isVerified }.map(\.token)
    }

    public var isAllVerified: Bool {
        !items.isEmpty && missingTokens.isEmpty
    }

    public static let empty = EmailTableAiFactGuardResult(items: [])
}

/// Bilingual inquiry draft with recipient-language text, mother-tongue back-translation, and fact guard.
public struct EmailTableAiInquiryDraft: Equatable, Sendable {
    public let targetLanguage: TranslationTargetLanguage
    public let recipientEmail: String
    public var subject: String
    public var body: String
    public let backTranslationSubject: String
    public let backTranslationBody: String
    public var factGuard: EmailTableAiFactGuardResult
    public let isDemoFallback: Bool

    public init(
        targetLanguage: TranslationTargetLanguage,
        recipientEmail: String,
        subject: String,
        body: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        factGuard: EmailTableAiFactGuardResult,
        isDemoFallback: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.recipientEmail = recipientEmail
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.factGuard = factGuard
        self.isDemoFallback = isDemoFallback
    }
}

/// Versioned SQLite cache wrapper for table translations and executive briefs.
public struct EmailTableAiCacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    public let savedAtTs: Int64
    public let isDemo: Bool
    public let payload: Payload

    public init(savedAtTs: Int64, isDemo: Bool, payload: Payload) {
        self.savedAtTs = savedAtTs
        self.isDemo = isDemo
        self.payload = payload
    }
}
