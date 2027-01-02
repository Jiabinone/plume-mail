import Foundation
import PlumeModels

// MARK: - Risk & Change Taxonomy

/// Overall or per-clause risk verdict for an attachment version diff.
public enum AttachmentDiffRiskLevel: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case low
    case medium
    case high
    case critical

    public var id: String { rawValue }

    /// Numeric severity rank (`low = 0` .. `critical = 3`) for sorting highest-risk clauses first.
    public var sortRank: Int {
        switch self {
        case .low: 0
        case .medium: 1
        case .high: 2
        case .critical: 3
        }
    }

    public var l10nKey: String { "diff_ai.risk.\(rawValue)" }

    public var sfSymbolName: String {
        switch self {
        case .low: "checkmark.shield"
        case .medium: "exclamationmark.circle"
        case .high: "exclamationmark.triangle"
        case .critical: "flame.fill"
        }
    }
}

/// Semantic category for a detected clause or spreadsheet change.
public enum AttachmentDiffChangeCategory: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case pricing
    case liability
    case deadline
    case scope
    case compliance
    case editorial

    public var id: String { rawValue }

    public var sfSymbolName: String {
        switch self {
        case .pricing: "dollarsign.circle"
        case .liability: "shield.lefthalf.filled"
        case .deadline: "calendar.badge.clock"
        case .scope: "square.stack.3d.up"
        case .compliance: "checkmark.seal"
        case .editorial: "text.alignleft"
        }
    }

    public var l10nKey: String { "diff_ai.category.\(rawValue)" }
}

// MARK: - Semantic Redline Report Models

/// Structured commercial, numeric, or term delta extracted between attachment versions.
public struct AttachmentDiffNumericDelta: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var label: String
    public var beforeValue: String
    public var afterValue: String
    public var deltaSummary: String
    public var riskLevel: AttachmentDiffRiskLevel

    public init(
        id: String = UUID().uuidString,
        label: String,
        beforeValue: String,
        afterValue: String,
        deltaSummary: String,
        riskLevel: AttachmentDiffRiskLevel
    ) {
        self.id = id
        self.label = label
        self.beforeValue = beforeValue
        self.afterValue = afterValue
        self.deltaSummary = deltaSummary
        self.riskLevel = riskLevel
    }
}

/// Individual clause or row-level semantic redline finding with optional diff jump target.
public struct AttachmentDiffSemanticChange: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var title: String
    public var category: AttachmentDiffChangeCategory
    public var riskLevel: AttachmentDiffRiskLevel
    public var oldExcerpt: String
    public var newExcerpt: String
    public var bilingualExplanation: String
    public var recommendedAction: String
    public var targetLineIndex: Int?
    public var targetCsvRowIndex: Int?

    public init(
        id: String = UUID().uuidString,
        title: String,
        category: AttachmentDiffChangeCategory,
        riskLevel: AttachmentDiffRiskLevel,
        oldExcerpt: String,
        newExcerpt: String,
        bilingualExplanation: String,
        recommendedAction: String,
        targetLineIndex: Int? = nil,
        targetCsvRowIndex: Int? = nil
    ) {
        self.id = id
        self.title = title
        self.category = category
        self.riskLevel = riskLevel
        self.oldExcerpt = oldExcerpt
        self.newExcerpt = newExcerpt
        self.bilingualExplanation = bilingualExplanation
        self.recommendedAction = recommendedAction
        self.targetLineIndex = targetLineIndex
        self.targetCsvRowIndex = targetCsvRowIndex
    }
}

/// Full AI Semantic Redline Audit report cached per attachment version pair and target language.
public struct AttachmentDiffAiReport: Codable, Sendable, Equatable, Hashable {
    public var olderId: String
    public var newerId: String
    public var targetLanguageCode: String
    public var detectedSourceLanguage: String
    public var overallRisk: AttachmentDiffRiskLevel
    public var executiveHeadline: String
    public var executiveSummary: String
    public var numericDeltas: [AttachmentDiffNumericDelta]
    public var changes: [AttachmentDiffSemanticChange]
    public var generatedAtTs: Int64
    public var isHeuristicFallback: Bool

    public init(
        olderId: String,
        newerId: String,
        targetLanguageCode: String,
        detectedSourceLanguage: String,
        overallRisk: AttachmentDiffRiskLevel,
        executiveHeadline: String,
        executiveSummary: String,
        numericDeltas: [AttachmentDiffNumericDelta],
        changes: [AttachmentDiffSemanticChange],
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        isHeuristicFallback: Bool = false
    ) {
        self.olderId = olderId
        self.newerId = newerId
        self.targetLanguageCode = targetLanguageCode
        self.detectedSourceLanguage = detectedSourceLanguage
        self.overallRisk = overallRisk
        self.executiveHeadline = executiveHeadline
        self.executiveSummary = executiveSummary
        self.numericDeltas = numericDeltas
        self.changes = changes
        self.generatedAtTs = generatedAtTs
        self.isHeuristicFallback = isHeuristicFallback
    }
}

// MARK: - Bilingual Sign-Off & Pushback Studio Models

/// Negotiation or escalation intent for the Bilingual Sign-Off Studio.
public enum AttachmentDiffSignOffIntent: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case approveAsRevised
    case requestEdits
    case askClarification
    case internalEscalation

    public var id: String { rawValue }

    public var l10nKey: String { "diff_ai.signoff.intent.\(rawValue)" }

    public var descL10nKey: String { "diff_ai.signoff.intent.\(rawValue).desc" }

    public var sfSymbolName: String {
        switch self {
        case .approveAsRevised: "checkmark.seal"
        case .requestEdits: "pencil.and.outline"
        case .askClarification: "questionmark.bubble"
        case .internalEscalation: "person.2.badge.gearshape"
        }
    }
}

/// Communication tone for the generated sign-off or pushback message.
public enum AttachmentDiffSignOffTone: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case formal
    case collaborative
    case firm
    case concise

    public var id: String { rawValue }

    public var l10nKey: String { "diff_ai.signoff.tone.\(rawValue)" }
}

/// Token classification for deterministic factual preservation verification.
public enum AttachmentDiffFactualCategory: String, Codable, Sendable, Equatable, Hashable {
    case currency
    case number
    case date
    case percent
    case identifier

    public var l10nKey: String { "diff_ai.factual.\(rawValue)" }
}

/// Result of verifying that a critical numeric/date/identifier token survived into the reply draft.
public struct AttachmentDiffFactualCheckItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var token: String
    public var category: AttachmentDiffFactualCategory
    public var isPreserved: Bool

    public init(
        id: String? = nil,
        token: String,
        category: AttachmentDiffFactualCategory,
        isPreserved: Bool
    ) {
        self.id = id ?? "\(category.rawValue):\(token)"
        self.token = token
        self.category = category
        self.isPreserved = isPreserved
    }
}

/// Generated target-language reply paired with native-language back-translation and factual checks.
public struct AttachmentDiffSignOffDraft: Codable, Sendable, Equatable, Hashable {
    public var intent: AttachmentDiffSignOffIntent
    public var tone: AttachmentDiffSignOffTone
    public var targetLanguage: TranslationTargetLanguage
    public var subject: String
    public var body: String
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public var factualChecks: [AttachmentDiffFactualCheckItem]
    public var citedChangeIds: [String]

    public init(
        intent: AttachmentDiffSignOffIntent,
        tone: AttachmentDiffSignOffTone,
        targetLanguage: TranslationTargetLanguage,
        subject: String,
        body: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        factualChecks: [AttachmentDiffFactualCheckItem],
        citedChangeIds: [String]
    ) {
        self.intent = intent
        self.tone = tone
        self.targetLanguage = targetLanguage
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.factualChecks = factualChecks
        self.citedChangeIds = citedChangeIds
    }
}
