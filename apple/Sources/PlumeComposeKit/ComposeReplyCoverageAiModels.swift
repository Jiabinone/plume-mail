import Foundation
import PlumeModels

/// Audit coverage classification for a single ask extracted from the parent email.
public enum ReplyCoverageStatus: String, Codable, Sendable, CaseIterable, Identifiable {
    case covered
    case partial
    case missing
    case conflict
    case deferred

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .covered: "checkmark.circle.fill"
        case .partial: "circle.lefthalf.filled"
        case .missing: "exclamationmark.circle.fill"
        case .conflict: "exclamationmark.triangle.fill"
        case .deferred: "clock.arrow.circlepath"
        }
    }

    public var isActionable: Bool {
        switch self {
        case .partial, .missing, .conflict: true
        case .covered, .deferred: false
        }
    }

    public var isGap: Bool {
        switch self {
        case .partial, .missing: true
        case .covered, .conflict, .deferred: false
        }
    }

    public var scoreWeight: Double {
        switch self {
        case .covered: 1.0
        case .deferred: 0.85
        case .partial: 0.5
        case .conflict: 0.2
        case .missing: 0.0
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeReplyCoverageAiL10n.string("reply_cov.status.\(rawValue)", localeCode: localeCode)
    }
}

/// Semantic category of an embedded question or request in the parent email.
public enum ReplyParentAskCategory: String, Codable, Sendable, CaseIterable, Identifiable {
    case question
    case actionRequest = "action_request"
    case deadlineOrSchedule = "deadline_or_schedule"
    case pricingOrTerms = "pricing_or_terms"
    case confirmation

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .question: "questionmark.bubble"
        case .actionRequest: "checklist"
        case .deadlineOrSchedule: "calendar.badge.clock"
        case .pricingOrTerms: "banknote"
        case .confirmation: "checkmark.seal"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeReplyCoverageAiL10n.string("reply_cov.category.\(rawValue)", localeCode: localeCode)
    }
}

/// Deterministic or AI-detected factual contradiction kind between parent email and draft.
public enum ReplyFactMismatchKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case date
    case amount
    case quantity
    case identifier

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .date: "calendar.badge.exclamationmark"
        case .amount: "dollarsign.circle"
        case .quantity: "number.square"
        case .identifier: "barcode"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeReplyCoverageAiL10n.string("reply_cov.mismatch_kind.\(rawValue)", localeCode: localeCode)
    }
}

/// Single cross-language factual mismatch detected between the parent email and the user's draft.
public struct ReplyFactMismatch: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let kind: ReplyFactMismatchKind
    public let parentValue: String
    public let draftValue: String
    public let explanation: String

    public init(
        id: String? = nil,
        kind: ReplyFactMismatchKind,
        parentValue: String,
        draftValue: String,
        explanation: String
    ) {
        self.id = id ?? "\(kind.rawValue):\(parentValue.lowercased())->\(draftValue.lowercased())"
        self.kind = kind
        self.parentValue = parentValue
        self.draftValue = draftValue
        self.explanation = explanation
    }
}

/// Source backend that produced a `ReplyCoverageAuditReport`.
public enum ReplyCoverageSource: String, Codable, Sendable, Equatable {
    case ai
    case localHeuristic = "local_heuristic"
    case demo
}

/// Filter options for inspecting coverage items in the popover drawer and full studio.
public enum ReplyCoverageFilter: String, Codable, Sendable, CaseIterable, Identifiable {
    case all
    case gaps
    case conflicts

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ComposeReplyCoverageAiL10n.string("reply_cov.filter.\(rawValue)", localeCode: localeCode)
    }
}

/// Single audited question/request extracted from the parent email with bilingual gloss and draft match.
public struct ReplyCoverageItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let index: Int
    public let category: ReplyParentAskCategory
    public var status: ReplyCoverageStatus
    public let parentOriginalQuote: String
    public let parentTranslatedAsk: String
    public let draftEvidenceExcerpt: String?
    public let gapExplanation: String
    public let factMismatches: [ReplyFactMismatch]
    public let suggestedAnswerTarget: String?
    public let suggestedAnswerBackTranslation: String?

    public init(
        id: String? = nil,
        index: Int,
        category: ReplyParentAskCategory,
        status: ReplyCoverageStatus,
        parentOriginalQuote: String,
        parentTranslatedAsk: String,
        draftEvidenceExcerpt: String? = nil,
        gapExplanation: String = "",
        factMismatches: [ReplyFactMismatch] = [],
        suggestedAnswerTarget: String? = nil,
        suggestedAnswerBackTranslation: String? = nil
    ) {
        self.id = id ?? "ask-\(index)"
        self.index = max(1, index)
        self.category = category
        self.status = status
        self.parentOriginalQuote = parentOriginalQuote
        self.parentTranslatedAsk = parentTranslatedAsk
        self.draftEvidenceExcerpt = draftEvidenceExcerpt
        self.gapExplanation = gapExplanation
        self.factMismatches = factMismatches
        self.suggestedAnswerTarget = suggestedAnswerTarget
        self.suggestedAnswerBackTranslation = suggestedAnswerBackTranslation
    }

    public func matches(filter: ReplyCoverageFilter) -> Bool {
        switch filter {
        case .all: true
        case .gaps: status == .missing || status == .partial
        case .conflicts: status == .conflict || !factMismatches.isEmpty
        }
    }
}

/// Complete reply-coverage audit report comparing the parent email's asks against the active draft.
public struct ReplyCoverageAuditReport: Codable, Sendable, Equatable {
    public let coverageScore: Int
    public let parentLanguage: String
    public let draftLanguage: String
    public let targetReplyLanguage: TranslationTargetLanguage
    public let executiveVerdict: String
    public var items: [ReplyCoverageItem]
    public let deterministicMismatchCount: Int
    public let source: ReplyCoverageSource
    public var cached: Bool
    public let glossaryTermCount: Int

    public init(
        coverageScore: Int,
        parentLanguage: String,
        draftLanguage: String,
        targetReplyLanguage: TranslationTargetLanguage,
        executiveVerdict: String,
        items: [ReplyCoverageItem],
        deterministicMismatchCount: Int = 0,
        source: ReplyCoverageSource,
        cached: Bool = false,
        glossaryTermCount: Int = 0
    ) {
        self.coverageScore = min(100, max(0, coverageScore))
        self.parentLanguage = parentLanguage
        self.draftLanguage = draftLanguage
        self.targetReplyLanguage = targetReplyLanguage
        self.executiveVerdict = executiveVerdict
        self.items = items
        self.deterministicMismatchCount = max(0, deterministicMismatchCount)
        self.source = source
        self.cached = cached
        self.glossaryTermCount = max(0, glossaryTermCount)
    }

    public var coveredCount: Int { items.filter { $0.status == .covered }.count }
    public var partialCount: Int { items.filter { $0.status == .partial }.count }
    public var missingCount: Int { items.filter { $0.status == .missing }.count }
    public var conflictCount: Int { items.filter { $0.status == .conflict }.count }
    public var deferredCount: Int { items.filter { $0.status == .deferred }.count }
    public var unresolvedCount: Int { items.filter { $0.status.isActionable }.count }

    public var totalMismatchCount: Int {
        max(deterministicMismatchCount, items.reduce(0) { $0 + $1.factMismatches.count })
    }

    /// Recomputes coverage score dynamically after interactive status toggles (e.g. defer or insert).
    public var liveCoverageScore: Int {
        guard !items.isEmpty else { return coverageScore }
        let total = items.reduce(0.0) { $0 + $1.status.scoreWeight }
        return min(100, max(0, Int(((total / Double(items.count)) * 100.0).rounded())))
    }
}

/// Bilingual missing-answer or polite deferral snippet generated for insertion into the compose draft.
public struct ReplyMissingAnswerDraft: Codable, Sendable, Equatable {
    public let targetLanguageText: String
    public let backTranslationText: String
    public let registerNote: String
    public let preservedFacts: [String]
    public let coveredItemIds: [String]
    public let isDeferral: Bool
    public let targetLanguage: TranslationTargetLanguage
    public let register: ComposeCulturalRegister
    public let usedLiveAi: Bool

    public init(
        targetLanguageText: String,
        backTranslationText: String,
        registerNote: String = "",
        preservedFacts: [String] = [],
        coveredItemIds: [String] = [],
        isDeferral: Bool = false,
        targetLanguage: TranslationTargetLanguage,
        register: ComposeCulturalRegister = .formal,
        usedLiveAi: Bool = false
    ) {
        self.targetLanguageText = targetLanguageText
        self.backTranslationText = backTranslationText
        self.registerNote = registerNote
        self.preservedFacts = preservedFacts
        self.coveredItemIds = coveredItemIds
        self.isDeferral = isDeferral
        self.targetLanguage = targetLanguage
        self.register = register
        self.usedLiveAi = usedLiveAi
    }
}

/// Six-hour cache envelope for live Responses API reply-coverage audit reports.
public struct ReplyCoverageAuditCacheEnvelope: Codable, Sendable {
    public static let ttlSeconds: TimeInterval = 6 * 60 * 60

    public let report: ReplyCoverageAuditReport
    public let cachedAt: Date

    public init(report: ReplyCoverageAuditReport, cachedAt: Date = Date()) {
        self.report = report
        self.cachedAt = cachedAt
    }

    public func isExpired(now: Date = Date()) -> Bool {
        now.timeIntervalSince(cachedAt) >= Self.ttlSeconds
    }
}
