import Foundation
import PlumeModels

/// Tabs available inside the collapsible AI Privacy Auditor drawer.
public enum PdfAiDrawerTab: String, Codable, Sendable, CaseIterable, Identifiable {
    case audit
    case bilingual

    public var id: String { rawValue }

    public var sfSymbolName: String {
        switch self {
        case .audit: "shield.lefthalf.filled"
        case .bilingual: "character.book.closed"
        }
    }

    public var l10nKey: String {
        "pdf_ai.tab.\(rawValue)"
    }
}

/// Overall AI compliance clearance verdict for a PDF attachment.
public enum PdfAiClearanceVerdict: String, Codable, Sendable, CaseIterable {
    case safeToShare = "safe_to_share"
    case scrubRecommended = "scrub_recommended"
    case doNotShareUnscrubbed = "do_not_share_unscrubbed"

    public var sfSymbolName: String {
        switch self {
        case .safeToShare: "checkmark.seal.fill"
        case .scrubRecommended: "exclamationmark.shield.fill"
        case .doNotShareUnscrubbed: "xmark.shield.fill"
        }
    }

    public var l10nKey: String {
        "pdf_ai.verdict.\(rawValue)"
    }
}

/// Categorization of AI-diagnosed PDF privacy exposures.
public enum PdfAiExposureCategory: String, Codable, Sendable, CaseIterable {
    case identityLeak = "identity_leak"
    case hiddenCommentary = "hidden_commentary"
    case toolchainFingerprint = "toolchain_fingerprint"
    case timelineTrace = "timeline_trace"
    case externalLink = "external_link"
    case interactiveStructure = "interactive_structure"

    public var sfSymbolName: String {
        switch self {
        case .identityLeak: "person.badge.shield.checkmark"
        case .hiddenCommentary: "text.bubble"
        case .toolchainFingerprint: "wrench.and.screwdriver"
        case .timelineTrace: "clock.arrow.circlepath"
        case .externalLink: "link.badge.plus"
        case .interactiveStructure: "list.bullet.rectangle"
        }
    }

    public var l10nKey: String {
        "pdf_ai.category.\(rawValue)"
    }
}

/// A single AI-explained privacy risk finding mapped back to a PDF metadata key or page annotation.
public struct PdfAiExposureFinding: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let category: PdfAiExposureCategory
    public let severity: PdfRiskSeverity
    public let sourceRef: String
    public let pageIndex: Int?
    public let title: String
    public let explanation: String
    public let remediationHint: String

    public init(
        id: String,
        category: PdfAiExposureCategory,
        severity: PdfRiskSeverity,
        sourceRef: String,
        pageIndex: Int? = nil,
        title: String,
        explanation: String,
        remediationHint: String
    ) {
        self.id = id
        self.category = category
        self.severity = severity
        self.sourceRef = sourceRef
        self.pageIndex = pageIndex
        self.title = title
        self.explanation = explanation
        self.remediationHint = remediationHint
    }
}

/// AI-recommended scrub flags aligning 1:1 with `PdfScrubOptions`.
public struct PdfAiRecommendedPolicy: Codable, Sendable, Equatable {
    public let stripAuthorAndSubject: Bool
    public let stripSoftwareIdentity: Bool
    public let stripTimestamps: Bool
    public let removeCommentAnnotations: Bool
    public let stripOutlineBookmarks: Bool
    public let stripFormFields: Bool
    public let rationale: String

    public init(
        stripAuthorAndSubject: Bool,
        stripSoftwareIdentity: Bool,
        stripTimestamps: Bool,
        removeCommentAnnotations: Bool,
        stripOutlineBookmarks: Bool,
        stripFormFields: Bool,
        rationale: String
    ) {
        self.stripAuthorAndSubject = stripAuthorAndSubject
        self.stripSoftwareIdentity = stripSoftwareIdentity
        self.stripTimestamps = stripTimestamps
        self.removeCommentAnnotations = removeCommentAnnotations
        self.stripOutlineBookmarks = stripOutlineBookmarks
        self.stripFormFields = stripFormFields
        self.rationale = rationale
    }

    /// Converts the recommendation directly into a `PdfScrubOptions` policy value.
    public var asScrubOptions: PdfScrubOptions {
        PdfScrubOptions(
            stripAuthorAndSubject: stripAuthorAndSubject,
            stripSoftwareIdentity: stripSoftwareIdentity,
            stripTimestamps: stripTimestamps,
            removeCommentAnnotations: removeCommentAnnotations,
            stripOutlineBookmarks: stripOutlineBookmarks,
            stripFormFields: stripFormFields
        )
    }

    /// Returns `true` when `options` already matches every recommended toggle.
    public func matches(_ options: PdfScrubOptions) -> Bool {
        options == asScrubOptions
    }
}

/// Complete AI Risk Audit report for a PDF attachment.
public struct PdfAiAuditReport: Codable, Sendable, Equatable {
    public let riskScore: Int
    public let verdict: PdfAiClearanceVerdict
    public let executiveSummary: String
    public let findings: [PdfAiExposureFinding]
    public let recommendedPolicy: PdfAiRecommendedPolicy
    public let targetLanguage: TranslationTargetLanguage
    public let generatedAt: Date
    public let isDemo: Bool
    public let isHeuristic: Bool
    public var fromCache: Bool

    public init(
        riskScore: Int,
        verdict: PdfAiClearanceVerdict,
        executiveSummary: String,
        findings: [PdfAiExposureFinding],
        recommendedPolicy: PdfAiRecommendedPolicy,
        targetLanguage: TranslationTargetLanguage,
        generatedAt: Date = Date(),
        isDemo: Bool = false,
        isHeuristic: Bool = false,
        fromCache: Bool = false
    ) {
        self.riskScore = min(100, max(0, riskScore))
        self.verdict = verdict
        self.executiveSummary = executiveSummary
        self.findings = findings
        self.recommendedPolicy = recommendedPolicy
        self.targetLanguage = targetLanguage
        self.generatedAt = generatedAt
        self.isDemo = isDemo
        self.isHeuristic = isHeuristic
        self.fromCache = fromCache
    }
}

/// Origin kind for a bilingual translated PDF segment.
public enum PdfAiSegmentSourceKind: String, Codable, Sendable, Equatable {
    case metadata
    case annotation
}

/// One bilingual original-vs-translated PDF metadata field or hidden sticky-note comment.
public struct PdfAiTranslatedSegment: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let sourceKind: PdfAiSegmentSourceKind
    public let label: String
    public let pageIndex: Int?
    public let originalText: String
    public let translatedText: String
    public let severity: PdfRiskSeverity

    public init(
        id: String,
        sourceKind: PdfAiSegmentSourceKind,
        label: String,
        pageIndex: Int? = nil,
        originalText: String,
        translatedText: String,
        severity: PdfRiskSeverity
    ) {
        self.id = id
        self.sourceKind = sourceKind
        self.label = label
        self.pageIndex = pageIndex
        self.originalText = originalText
        self.translatedText = translatedText
        self.severity = severity
    }
}

/// Batch bilingual translation result for PDF metadata values and embedded comments.
public struct PdfAiBilingualTranslation: Codable, Sendable, Equatable {
    public let targetLanguage: TranslationTargetLanguage
    public let segments: [PdfAiTranslatedSegment]
    public let summaryNote: String
    public let glossaryTermCount: Int
    public let generatedAt: Date
    public let isDemo: Bool
    public let isHeuristic: Bool
    public var fromCache: Bool

    public init(
        targetLanguage: TranslationTargetLanguage,
        segments: [PdfAiTranslatedSegment],
        summaryNote: String,
        glossaryTermCount: Int = 0,
        generatedAt: Date = Date(),
        isDemo: Bool = false,
        isHeuristic: Bool = false,
        fromCache: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.segments = segments
        self.summaryNote = summaryNote
        self.glossaryTermCount = glossaryTermCount
        self.generatedAt = generatedAt
        self.isDemo = isDemo
        self.isHeuristic = isHeuristic
        self.fromCache = fromCache
    }
}

/// Communication intent inside the Clearance & Pushback Memo Studio.
public enum PdfAiClearanceIntent: String, Codable, Sendable, CaseIterable, Identifiable {
    case clearanceCoverNote = "clearance_cover_note"
    case senderCleanCopyRequest = "sender_clean_copy_request"
    case internalComplianceMemo = "internal_compliance_memo"

    public var id: String { rawValue }

    public var sfSymbolName: String {
        switch self {
        case .clearanceCoverNote: "checkmark.seal"
        case .senderCleanCopyRequest: "arrow.uturn.backward.circle"
        case .internalComplianceMemo: "doc.text.magnifyingglass"
        }
    }

    public var l10nKey: String { "pdf_ai.clearance.intent.\(rawValue)" }
    public var descL10nKey: String { "pdf_ai.clearance.intent.\(rawValue).desc" }

    /// External intents must never repeat scrubbed sensitive author/comment strings verbatim.
    public var isExternalFacing: Bool {
        switch self {
        case .clearanceCoverNote, .senderCleanCopyRequest: true
        case .internalComplianceMemo: false
        }
    }
}

/// Register / tone for the generated clearance or pushback draft.
public enum PdfAiClearanceTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case formalCompliance = "formal_compliance"
    case politePartner = "polite_partner"
    case internalSecurity = "internal_security"

    public var id: String { rawValue }
    public var l10nKey: String { "pdf_ai.clearance.tone.\(rawValue)" }
}

/// Dual Evidence & Non-Leak Fact Guard verification summary for a clearance draft.
public struct PdfAiFactGuardReport: Codable, Sendable, Equatable {
    public let preservedFacts: [String]
    public let missingFacts: [String]
    public let leakedSensitiveTokens: [String]
    public let isClean: Bool

    public init(
        preservedFacts: [String] = [],
        missingFacts: [String] = [],
        leakedSensitiveTokens: [String] = []
    ) {
        self.preservedFacts = preservedFacts
        self.missingFacts = missingFacts
        self.leakedSensitiveTokens = leakedSensitiveTokens
        self.isClean = missingFacts.isEmpty && leakedSensitiveTokens.isEmpty
    }
}

/// Editable bilingual clearance or pushback memo draft with back-translation and Fact Guard.
public struct PdfAiClearanceDraft: Codable, Sendable, Equatable {
    public let intent: PdfAiClearanceIntent
    public let tone: PdfAiClearanceTone
    public let targetLanguage: TranslationTargetLanguage
    public var recipientSuggestion: String
    public var subject: String
    public var body: String
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public var factGuard: PdfAiFactGuardReport
    public let generatedAt: Date
    public let isDemo: Bool
    public let isHeuristic: Bool

    public var backTranslation: String {
        if backTranslationSubject.isEmpty { return backTranslationBody }
        if backTranslationBody.isEmpty { return backTranslationSubject }
        return "\(backTranslationSubject)\n\n\(backTranslationBody)"
    }

    public init(
        intent: PdfAiClearanceIntent,
        tone: PdfAiClearanceTone,
        targetLanguage: TranslationTargetLanguage,
        recipientSuggestion: String,
        subject: String,
        body: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        factGuard: PdfAiFactGuardReport,
        generatedAt: Date = Date(),
        isDemo: Bool = false,
        isHeuristic: Bool = false
    ) {
        self.intent = intent
        self.tone = tone
        self.targetLanguage = targetLanguage
        self.recipientSuggestion = recipientSuggestion
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.factGuard = factGuard
        self.generatedAt = generatedAt
        self.isDemo = isDemo
        self.isHeuristic = isHeuristic
    }
}
