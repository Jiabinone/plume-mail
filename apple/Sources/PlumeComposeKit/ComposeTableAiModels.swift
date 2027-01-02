import Foundation
import PlumeModels

/// Synthesis intent mode inside Compose Table AI Architect.
public enum ComposeTableAiMode: String, Codable, CaseIterable, Sendable, Identifiable, Equatable {
    case synthesize
    case refine

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ComposeTableAiL10n.string("table_ai.mode.\(rawValue)", localeCode: localeCode)
    }
}

/// Curated prompt starters for turning unstructured notes into aligned tables.
public enum ComposeTableAiPreset: String, Codable, CaseIterable, Sendable, Identifiable, Equatable {
    case vendorQuote
    case projectMilestones
    case kpiSummary
    case incidentMatrix

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .vendorQuote: "dollarsign.circle"
        case .projectMilestones: "flag.checkered"
        case .kpiSummary: "chart.bar.xaxis"
        case .incidentMatrix: "exclamationmark.shield"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .vendorQuote:
            ComposeTableAiL10n.string("table_ai.preset.vendor_quote", localeCode: localeCode)
        case .projectMilestones:
            ComposeTableAiL10n.string("table_ai.preset.milestones", localeCode: localeCode)
        case .kpiSummary:
            ComposeTableAiL10n.string("table_ai.preset.kpi_summary", localeCode: localeCode)
        case .incidentMatrix:
            ComposeTableAiL10n.string("table_ai.preset.incident_matrix", localeCode: localeCode)
        }
    }

    public func starterPrompt(localeCode: String) -> String {
        switch self {
        case .vendorQuote:
            ComposeTableAiL10n.string("table_ai.preset.vendor_quote.prompt", localeCode: localeCode)
        case .projectMilestones:
            ComposeTableAiL10n.string("table_ai.preset.milestones.prompt", localeCode: localeCode)
        case .kpiSummary:
            ComposeTableAiL10n.string("table_ai.preset.kpi_summary.prompt", localeCode: localeCode)
        case .incidentMatrix:
            ComposeTableAiL10n.string("table_ai.preset.incident_matrix.prompt", localeCode: localeCode)
        }
    }
}

/// Bilingual & single-target formatting options in the Multilingual Table Localizer.
public enum ComposeTableLocalizationLayout: String, Codable, CaseIterable, Sendable, Identifiable, Equatable {
    case targetOnly
    case bilingualDualHeader
    case bilingualDualCell

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ComposeTableAiL10n.string("table_ai.layout.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeTableAiL10n.string("table_ai.layout.\(rawValue).desc", localeCode: localeCode)
    }
}

/// Integrity verification status for numeric, currency, date, and SKU tokens in a cell.
public enum ComposeTableIntegrityStatus: String, Codable, Sendable, Equatable {
    case preserved
    case missing
    case altered
}

/// Cell-level drift report emitted by `ComposeTableAiEngine.verifyNumericAndEntityIntegrity`.
public struct ComposeTableIntegrityIssue: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let rowIndex: Int
    public let columnIndex: Int
    public let cellLocationLabel: String
    public let sourceCell: String
    public let localizedCell: String
    public let missingTokens: [String]
    public let status: ComposeTableIntegrityStatus

    public init(
        id: String? = nil,
        rowIndex: Int,
        columnIndex: Int,
        cellLocationLabel: String,
        sourceCell: String,
        localizedCell: String,
        missingTokens: [String],
        status: ComposeTableIntegrityStatus
    ) {
        self.id = id ?? "\(rowIndex):\(columnIndex)"
        self.rowIndex = rowIndex
        self.columnIndex = columnIndex
        self.cellLocationLabel = cellLocationLabel
        self.sourceCell = sourceCell
        self.localizedCell = localizedCell
        self.missingTokens = missingTokens
        self.status = status
    }
}

/// Aggregate Numeric & Entity Integrity Guard report comparing source vs localized tables.
public struct ComposeTableIntegrityReport: Codable, Sendable, Equatable {
    public let totalProtectedTokens: Int
    public let preservedTokens: [String]
    public let missingTokens: [String]
    public let issues: [ComposeTableIntegrityIssue]

    public var isAllPreserved: Bool {
        missingTokens.isEmpty && issues.isEmpty
    }

    public var preservedCount: Int {
        preservedTokens.count
    }

    public var missingCount: Int {
        missingTokens.count
    }

    public static let empty = ComposeTableIntegrityReport(
        totalProtectedTokens: 0,
        preservedTokens: [],
        missingTokens: [],
        issues: []
    )

    public init(
        totalProtectedTokens: Int,
        preservedTokens: [String],
        missingTokens: [String],
        issues: [ComposeTableIntegrityIssue]
    ) {
        self.totalProtectedTokens = totalProtectedTokens
        self.preservedTokens = preservedTokens
        self.missingTokens = missingTokens
        self.issues = issues
    }
}

public typealias ComposeTableIntegrityCheck = ComposeTableIntegrityReport

/// Structured result produced by AI Table Architect synthesis.
public struct ComposeTableAiSynthesisResult: Codable, Sendable, Equatable {
    public var document: ComposeTableDocument
    public var executiveTakeaway: String
    public var bilingualTakeaway: String?
    public var sourceMode: String
    public var fromCache: Bool
    public var generatedAtIso: String
    public var targetLanguage: TranslationTargetLanguage

    public var isDemo: Bool {
        sourceMode == "demo"
    }

    public var isHeuristicFallback: Bool {
        sourceMode == "heuristic"
    }

    public init(
        document: ComposeTableDocument,
        executiveTakeaway: String,
        bilingualTakeaway: String? = nil,
        sourceMode: String,
        fromCache: Bool = false,
        generatedAtIso: String = ISO8601DateFormatter().string(from: Date()),
        targetLanguage: TranslationTargetLanguage = .en
    ) {
        self.document = document.normalized()
        self.executiveTakeaway = executiveTakeaway.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBi = bilingualTakeaway?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.bilingualTakeaway = (trimmedBi?.isEmpty == false) ? trimmedBi : nil
        self.sourceMode = sourceMode
        self.fromCache = fromCache
        self.generatedAtIso = generatedAtIso
        self.targetLanguage = targetLanguage
    }
}

/// Structured result produced by Multilingual Table Localizer.
public struct ComposeTableAiLocalizationResult: Codable, Sendable, Equatable {
    public var targetLanguage: TranslationTargetLanguage
    public var layout: ComposeTableLocalizationLayout
    public var localizedDocument: ComposeTableDocument
    public var localizedTakeaway: String
    public var backTranslatedTakeaway: String?
    public var integrityReport: ComposeTableIntegrityReport
    public var fromCache: Bool
    public var sourceMode: String
    public var glossaryAppliedCount: Int

    public var isDemo: Bool {
        sourceMode == "demo"
    }

    public init(
        targetLanguage: TranslationTargetLanguage,
        layout: ComposeTableLocalizationLayout,
        localizedDocument: ComposeTableDocument,
        localizedTakeaway: String,
        backTranslatedTakeaway: String? = nil,
        integrityReport: ComposeTableIntegrityReport,
        fromCache: Bool = false,
        sourceMode: String = "live",
        glossaryAppliedCount: Int = 0
    ) {
        self.targetLanguage = targetLanguage
        self.layout = layout
        self.localizedDocument = localizedDocument.normalized()
        self.localizedTakeaway = localizedTakeaway.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBack = backTranslatedTakeaway?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.backTranslatedTakeaway = (trimmedBack?.isEmpty == false) ? trimmedBack : nil
        self.integrityReport = integrityReport
        self.fromCache = fromCache
        self.sourceMode = sourceMode
        self.glossaryAppliedCount = glossaryAppliedCount
    }
}

/// Versioned SQLite KV cache envelope for Compose Table AI payloads.
public struct ComposeTableAiCachedEnvelope<Payload: Codable & Sendable & Equatable>: Codable, Sendable, Equatable {
    public var version: Int
    public var cachedAtIso: String
    public var payload: Payload

    public init(
        version: Int = 1,
        cachedAtIso: String = ISO8601DateFormatter().string(from: Date()),
        payload: Payload
    ) {
        self.version = version
        self.cachedAtIso = cachedAtIso
        self.payload = payload
    }
}

/// Prepared segment mapping for `[SEG N]` multilingual table localization.
public struct PreparedTableLocalization: Sendable, Equatable {
    public let sourceDocument: ComposeTableDocument
    public let headerSegmentMap: [Int: Int]
    public let cellSegmentMap: [String: Int]
    public let takeawaySegmentIndex: Int?
    public let segmentTexts: [String]
    public let glossaryAppliedCount: Int

    public init(
        sourceDocument: ComposeTableDocument, headerSegmentMap: [Int: Int], cellSegmentMap: [String: Int],
        takeawaySegmentIndex: Int?, segmentTexts: [String], glossaryAppliedCount: Int
    ) {
        self.sourceDocument = sourceDocument
        self.headerSegmentMap = headerSegmentMap
        self.cellSegmentMap = cellSegmentMap
        self.takeawaySegmentIndex = takeawaySegmentIndex
        self.segmentTexts = segmentTexts
        self.glossaryAppliedCount = glossaryAppliedCount
    }
}

public extension TranslationTargetLanguage {
    /// Two-letter badge code for Compose Table AI Studio controls.
    var tableAiShortCode: String {
        switch self {
        case .zhHans: "ZH"
        case .en: "EN"
        case .ja: "JA"
        case .ko: "KO"
        case .fr: "FR"
        case .de: "DE"
        case .es: "ES"
        }
    }
}
