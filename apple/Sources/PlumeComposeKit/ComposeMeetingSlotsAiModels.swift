import Foundation
import PlumeModels

/// Cross-timezone comfort grade computed deterministically from local business hours across participants.
public enum MeetingSlotFairnessGrade: String, CaseIterable, Codable, Sendable, Equatable, Hashable, Identifiable {
    case goldenOverlap = "golden_overlap"
    case balanced = "balanced"
    case stretchForRemote = "stretch_for_remote"
    case offHours = "off_hours"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .goldenOverlap: "sun.max.fill"
        case .balanced: "checkmark.circle.fill"
        case .stretchForRemote: "clock.badge.exclamationmark"
        case .offHours: "moon.zzz.fill"
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        ComposeMeetingSlotsAiL10n.string("meeting_slots_ai.grade.\(rawValue)", localeCode: localeCode)
    }
}

/// Cultural politeness and brevity register for multilingual meeting-slot proposals.
public enum MeetingProposalRegister: String, CaseIterable, Codable, Sendable, Equatable, Hashable, Identifiable {
    case executiveConcise = "executive_concise"
    case warmCollaborative = "warm_collaborative"
    case formalDiplomatic = "formal_diplomatic"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executiveConcise: "bolt"
        case .warmCollaborative: "person.2"
        case .formalDiplomatic: "building.columns"
        }
    }

    public var toneDirective: String {
        switch self {
        case .executiveConcise: "formal"
        case .warmCollaborative: "natural"
        case .formalDiplomatic: "formal"
        }
    }

    public var promptGuidance: String {
        switch self {
        case .executiveConcise:
            "Executive & concise: crisp opening, zero filler, scannable time options, decisive closing."
        case .warmCollaborative:
            "Warm & collaborative: approachable, considerate of the recipient's schedule, inviting flexibility."
        case .formalDiplomatic:
            "Formal & diplomatic: deferential business honorifics (Keigo in Japanese, Sie in German, Vous in French, polite honorifics in Korean/Spanish/Chinese), courteous cushion phrasing."
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        ComposeMeetingSlotsAiL10n.string("meeting_slots_ai.register.\(rawValue)", localeCode: localeCode)
    }
}

/// Output structure layout for the generated meeting-slot proposal block.
public enum MeetingProposalLayout: String, CaseIterable, Codable, Sendable, Equatable, Hashable, Identifiable {
    case targetLanguageOnly = "target_language_only"
    case bilingualParallel = "bilingual_parallel"
    case markdownTable = "markdown_table"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .targetLanguageOnly: "text.alignleft"
        case .bilingualParallel: "rectangle.split.2x1"
        case .markdownTable: "tablecells"
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        ComposeMeetingSlotsAiL10n.string("meeting_slots_ai.layout.\(rawValue)", localeCode: localeCode)
    }
}

/// A candidate slot enriched with dual-timezone formatting and deterministic fairness scoring.
public struct RankedMeetingSlot: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let slotId: String
    public let startDate: Date
    public let endDate: Date
    public let primaryFormatted: String
    public let secondaryFormatted: String?
    public let primaryTimeZoneLabel: String
    public let secondaryTimeZoneLabel: String?
    public let fairnessScore: Int
    public let grade: MeetingSlotFairnessGrade
    public let tradeOffNoteBilingual: String

    public var id: String { slotId }

    public var candidateSlot: MeetingCandidateSlot {
        MeetingCandidateSlot(start: startDate, end: endDate)
    }

    public init(
        slotId: String,
        startDate: Date,
        endDate: Date,
        primaryFormatted: String,
        secondaryFormatted: String? = nil,
        primaryTimeZoneLabel: String,
        secondaryTimeZoneLabel: String? = nil,
        fairnessScore: Int,
        grade: MeetingSlotFairnessGrade,
        tradeOffNoteBilingual: String
    ) {
        self.slotId = slotId
        self.startDate = startDate
        self.endDate = endDate
        self.primaryFormatted = primaryFormatted
        self.secondaryFormatted = secondaryFormatted
        self.primaryTimeZoneLabel = primaryTimeZoneLabel
        self.secondaryTimeZoneLabel = secondaryTimeZoneLabel
        self.fairnessScore = min(max(fairnessScore, 0), 100)
        self.grade = grade
        self.tradeOffNoteBilingual = tradeOffNoteBilingual
    }
}

/// Verification report confirming that every selected slot's day number, clock times,
/// and timezone abbreviations appear accurately in the generated proposal text.
public struct MeetingSlotsFactGuardReport: Codable, Sendable, Equatable, Hashable {
    public let expectedTokens: [String]
    public let matchedCount: Int
    public let missingTokens: [String]
    public let isClean: Bool

    public var totalCount: Int {
        expectedTokens.count
    }

    public init(
        expectedTokens: [String],
        matchedCount: Int,
        missingTokens: [String],
        isClean: Bool? = nil
    ) {
        self.expectedTokens = expectedTokens
        self.matchedCount = max(0, matchedCount)
        self.missingTokens = missingTokens
        self.isClean = isClean ?? missingTokens.isEmpty
    }
}

/// Complete AI-synthesized (or demo/local) multilingual meeting-slot proposal with back-translation & Fact Guard.
public struct MeetingSlotsAiProposalResult: Codable, Sendable, Equatable {
    public let targetLanguage: TranslationTargetLanguage
    public let register: MeetingProposalRegister
    public let layout: MeetingProposalLayout
    public let rankedSlots: [RankedMeetingSlot]
    public var introLine: String
    public var formattedProposalBlock: String
    public var closingLine: String
    public var fullInsertableText: String
    public var backTranslationText: String
    public let etiquetteTipBilingual: String
    public var factGuard: MeetingSlotsFactGuardReport
    public let appliedGlossaryCount: Int
    public let usedLiveAi: Bool
    public let isDemo: Bool
    public var fromCache: Bool
    public let generatedAt: Date

    public init(
        targetLanguage: TranslationTargetLanguage,
        register: MeetingProposalRegister,
        layout: MeetingProposalLayout,
        rankedSlots: [RankedMeetingSlot],
        introLine: String,
        formattedProposalBlock: String,
        closingLine: String,
        fullInsertableText: String,
        backTranslationText: String,
        etiquetteTipBilingual: String,
        factGuard: MeetingSlotsFactGuardReport,
        appliedGlossaryCount: Int = 0,
        usedLiveAi: Bool,
        isDemo: Bool = false,
        fromCache: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.targetLanguage = targetLanguage
        self.register = register
        self.layout = layout
        self.rankedSlots = rankedSlots
        self.introLine = introLine
        self.formattedProposalBlock = formattedProposalBlock
        self.closingLine = closingLine
        self.fullInsertableText = fullInsertableText
        self.backTranslationText = backTranslationText
        self.etiquetteTipBilingual = etiquetteTipBilingual
        self.factGuard = factGuard
        self.appliedGlossaryCount = max(0, appliedGlossaryCount)
        self.usedLiveAi = usedLiveAi
        self.isDemo = isDemo
        self.fromCache = fromCache
        self.generatedAt = generatedAt
    }
}

/// 6-hour SQLite KV cache envelope (`translation.cache_get` / `translation.cache_set`).
public struct MeetingSlotsAiCacheEnvelope<T: Codable & Sendable>: Codable, Sendable {
    public static var ttlSeconds: TimeInterval { 21_600 }

    public let cachedAt: Date
    public let payload: T

    public init(cachedAt: Date = Date(), payload: T) {
        self.cachedAt = cachedAt
        self.payload = payload
    }

    public func isExpired(now: Date = Date()) -> Bool {
        now.timeIntervalSince(cachedAt) >= Self.ttlSeconds
    }
}

extension MeetingSlotsAiCacheEnvelope: Equatable where T: Equatable {}

public extension TranslationTargetLanguage {
    /// Two-letter badge code used inside the Meeting Slots Bilingual Strategist Studio.
    var meetingSlotsShortCode: String {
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
