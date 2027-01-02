import Foundation
import PlumeModels

/// Visual tone token mapped by `PlumeReaderUI` to `PlumePalette` semantic accents.
public enum ThreadArcToneToken: String, Codable, Sendable, Equatable, Hashable {
    case accent
    case ai
    case success
    case warning
    case danger
    case neutral
}

/// Severity classification for timeline inflection & bottleneck radar points.
public enum ThreadInflectionSeverity: String, Codable, Sendable, Equatable, Hashable {
    case low
    case medium
    case high
}

/// Turn-level communicative stance along a chronological email thread.
public enum ThreadTurnStance: String, Codable, Sendable, CaseIterable, Hashable {
    case proposal
    case counter
    case approval
    case blocker
    case escalation
    case update
    case question

    public var sfSymbol: String {
        switch self {
        case .proposal: "lightbulb.fill"
        case .counter: "arrow.left.arrow.right"
        case .approval: "checkmark.seal.fill"
        case .blocker: "exclamationmark.octagon.fill"
        case .escalation: "flame.fill"
        case .update: "arrow.triangle.2.circlepath"
        case .question: "questionmark.circle.fill"
        }
    }

    public var toneToken: ThreadArcToneToken {
        switch self {
        case .proposal: .accent
        case .counter: .warning
        case .approval: .success
        case .blocker: .danger
        case .escalation: .danger
        case .update: .neutral
        case .question: .ai
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ThreadTimelineAiArcL10n.string("thread.arc.stance.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> ThreadTurnStance {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "proposal", "offer", "quote", "initial_proposal":
            return .proposal
        case "counter", "counter_proposal", "negotiation", "revision":
            return .counter
        case "approval", "approved", "sign_off", "signoff", "confirmed", "agreed":
            return .approval
        case "blocker", "blocked", "hold", "risk", "stalled":
            return .blocker
        case "escalation", "escalated", "urgent", "critical":
            return .escalation
        case "question", "inquiry", "clarification":
            return .question
        default:
            return .update
        }
    }
}

/// Turning-point classification surfaced in the Inflection & Bottleneck Radar.
public enum ThreadInflectionKind: String, Codable, Sendable, CaseIterable, Hashable {
    case scopeShift = "scope_shift"
    case pricingOrTerms = "pricing_or_terms"
    case deadlineMove = "deadline_move"
    case silenceGap = "silence_gap"
    case languageSwitch = "language_switch"
    case escalation

    public var sfSymbol: String {
        switch self {
        case .scopeShift: "arrow.triangle.branch"
        case .pricingOrTerms: "dollarsign.arrow.circlepath"
        case .deadlineMove: "calendar.badge.exclamationmark"
        case .silenceGap: "hourglass.bottomhalf.filled"
        case .languageSwitch: "globe.asia.australia.fill"
        case .escalation: "exclamationmark.triangle.fill"
        }
    }

    public var severity: ThreadInflectionSeverity {
        switch self {
        case .escalation, .silenceGap: .high
        case .pricingOrTerms, .deadlineMove, .scopeShift: .medium
        case .languageSwitch: .low
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ThreadTimelineAiArcL10n.string("thread.arc.inflection.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> ThreadInflectionKind {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "scope_shift", "scope", "scope_change":
            return .scopeShift
        case "pricing_or_terms", "pricing", "terms", "price", "concession":
            return .pricingOrTerms
        case "deadline_move", "deadline", "schedule", "delay", "eta":
            return .deadlineMove
        case "silence_gap", "silence", "gap", "latency":
            return .silenceGap
        case "language_switch", "language", "bilingual_switch":
            return .languageSwitch
        case "escalation", "escalate", "urgent":
            return .escalation
        default:
            return .scopeShift
        }
    }
}

/// Overall trajectory status of the conversation arc.
public enum ThreadArcMomentum: String, Codable, Sendable, CaseIterable, Hashable {
    case progressing
    case stalled
    case escalated
    case resolved

    public var sfSymbol: String {
        switch self {
        case .progressing: "arrow.up.right.circle.fill"
        case .stalled: "pause.circle.fill"
        case .escalated: "flame.circle.fill"
        case .resolved: "checkmark.circle.fill"
        }
    }

    public var toneToken: ThreadArcToneToken {
        switch self {
        case .progressing: .accent
        case .stalled: .warning
        case .escalated: .danger
        case .resolved: .success
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ThreadTimelineAiArcL10n.string("thread.arc.momentum.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> ThreadArcMomentum {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch norm {
        case "stalled", "blocked", "paused", "delayed":
            return .stalled
        case "escalated", "urgent", "critical":
            return .escalated
        case "resolved", "approved", "completed", "closed":
            return .resolved
        default:
            return .progressing
        }
    }
}

/// Output target language for the Thread Timeline AI Arc & Catch-Up Memo.
public enum ThreadArcTargetLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case auto
    case en
    case zhHans = "zh-Hans"
    case ja
    case ko
    case de
    case fr
    case es

    public var id: String { rawValue }

    public var translationTargetLanguage: TranslationTargetLanguage? {
        switch self {
        case .auto: nil
        case .en: .en
        case .zhHans: .zhHans
        case .ja: .ja
        case .ko: .ko
        case .de: .de
        case .fr: .fr
        case .es: .es
        }
    }

    public func resolved(forLocaleCode localeCode: String) -> TranslationTargetLanguage {
        translationTargetLanguage ?? TranslationTargetLanguage.from(code: localeCode)
    }

    public func aiLanguageCode(forLocaleCode localeCode: String) -> String {
        resolved(forLocaleCode: localeCode).aiLanguageCode
    }

    public func nativeName(localeCode: String) -> String {
        switch self {
        case .auto:
            return ThreadTimelineAiArcL10n.string("thread.arc.lang.auto", localeCode: localeCode)
        default:
            return resolved(forLocaleCode: localeCode).nativeName
        }
    }

    public func shortLabel(localeCode: String) -> String {
        switch self {
        case .auto:
            let base = TranslationTargetLanguage.from(code: localeCode)
            let code = base == .zhHans ? "ZH" : base.rawValue.uppercased()
            return "\(ThreadTimelineAiArcL10n.string("thread.arc.lang.auto_short", localeCode: localeCode)) (\(code))"
        case .en: return "EN"
        case .zhHans: return "ZH"
        case .ja: return "JA"
        case .ko: return "KO"
        case .de: return "DE"
        case .fr: return "FR"
        case .es: return "ES"
        }
    }

    public static func from(translationTargetLanguage lang: TranslationTargetLanguage) -> ThreadArcTargetLanguage {
        switch lang {
        case .en: .en
        case .zhHans: .zhHans
        case .ja: .ja
        case .ko: .ko
        case .de: .de
        case .fr: .fr
        case .es: .es
        }
    }
}

/// Chronological turn node enriched with stance, latency gap, language badge, and summary.
public struct ThreadArcTurnNode: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { messageId }

    public let messageId: String
    public let turnIndex: Int
    public let senderDisplay: String
    public let senderAddress: String
    public let dateTs: Int64
    public let gapHoursFromPrevious: Double?
    public let detectedLanguage: String
    public let stance: ThreadTurnStance
    public let translatedSummary: String
    public let originalExcerpt: String
    public let isInflectionPoint: Bool
    public let inflectionNote: String?

    enum CodingKeys: String, CodingKey {
        case messageId = "message_id"
        case turnIndex = "turn_index"
        case senderDisplay = "sender_display"
        case senderAddress = "sender_address"
        case dateTs = "date_ts"
        case gapHoursFromPrevious = "gap_hours_from_previous"
        case detectedLanguage = "detected_language"
        case stance
        case translatedSummary = "translated_summary"
        case originalExcerpt = "original_excerpt"
        case isInflectionPoint = "is_inflection_point"
        case inflectionNote = "inflection_note"
    }

    public init(
        messageId: String,
        turnIndex: Int,
        senderDisplay: String,
        senderAddress: String,
        dateTs: Int64,
        gapHoursFromPrevious: Double? = nil,
        detectedLanguage: String,
        stance: ThreadTurnStance,
        translatedSummary: String,
        originalExcerpt: String,
        isInflectionPoint: Bool = false,
        inflectionNote: String? = nil
    ) {
        self.messageId = messageId
        self.turnIndex = turnIndex
        self.senderDisplay = senderDisplay
        self.senderAddress = senderAddress
        self.dateTs = dateTs
        self.gapHoursFromPrevious = gapHoursFromPrevious
        self.detectedLanguage = detectedLanguage
        self.stance = stance
        self.translatedSummary = translatedSummary
        self.originalExcerpt = originalExcerpt
        self.isInflectionPoint = isInflectionPoint
        self.inflectionNote = inflectionNote
    }
}

/// High-level narrative chapter grouping consecutive turns along the thread arc.
public struct ThreadArcChapter: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let turnRangeLabel: String
    public let summary: String
    public let keyFactAnchor: String?
    public let stance: ThreadTurnStance

    enum CodingKeys: String, CodingKey {
        case id, title, summary, stance
        case turnRangeLabel = "turn_range_label"
        case keyFactAnchor = "key_fact_anchor"
    }

    public init(
        id: String,
        title: String,
        turnRangeLabel: String,
        summary: String,
        keyFactAnchor: String? = nil,
        stance: ThreadTurnStance
    ) {
        self.id = id
        self.title = title
        self.turnRangeLabel = turnRangeLabel
        self.summary = summary
        self.keyFactAnchor = keyFactAnchor
        self.stance = stance
    }
}

/// Detected turning point or bottleneck surfaced in the Inflection Radar.
public struct ThreadArcInflectionPoint: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let messageId: String
    public let turnIndex: Int
    public let kind: ThreadInflectionKind
    public let headline: String
    public let detail: String
    public let preservedFacts: [String]

    enum CodingKeys: String, CodingKey {
        case id, kind, headline, detail
        case messageId = "message_id"
        case turnIndex = "turn_index"
        case preservedFacts = "preserved_facts"
    }

    public init(
        id: String,
        messageId: String,
        turnIndex: Int,
        kind: ThreadInflectionKind,
        headline: String,
        detail: String,
        preservedFacts: [String] = []
    ) {
        self.id = id
        self.messageId = messageId
        self.turnIndex = turnIndex
        self.kind = kind
        self.headline = headline
        self.detail = detail
        self.preservedFacts = preservedFacts
    }
}

/// Verification report ensuring numbers, currencies, dates, and IDs survived synthesis.
public struct ThreadArcFactGuardReport: Codable, Sendable, Equatable, Hashable {
    public let preservedTokens: [String]
    public let missingTokens: [String]
    public let isVerified: Bool

    public static let empty = ThreadArcFactGuardReport(
        preservedTokens: [],
        missingTokens: [],
        isVerified: true
    )

    enum CodingKeys: String, CodingKey {
        case preservedTokens = "preserved_tokens"
        case missingTokens = "missing_tokens"
        case isVerified = "is_verified"
    }

    public init(
        preservedTokens: [String],
        missingTokens: [String],
        isVerified: Bool
    ) {
        self.preservedTokens = preservedTokens
        self.missingTokens = missingTokens
        self.isVerified = isVerified
    }
}

/// Bilingual latecomer onboarding memo with optional native back-translation and Fact Guard.
public struct ThreadArcCatchUpMemo: Codable, Sendable, Equatable, Hashable {
    public let targetLanguage: ThreadArcTargetLanguage
    public let targetText: String
    public let backTranslationText: String?
    public let glossaryAppliedCount: Int
    public let factGuard: ThreadArcFactGuardReport

    enum CodingKeys: String, CodingKey {
        case targetLanguage = "target_language"
        case targetText = "target_text"
        case backTranslationText = "back_translation_text"
        case glossaryAppliedCount = "glossary_applied_count"
        case factGuard = "fact_guard"
    }

    public init(
        targetLanguage: ThreadArcTargetLanguage,
        targetText: String,
        backTranslationText: String? = nil,
        glossaryAppliedCount: Int = 0,
        factGuard: ThreadArcFactGuardReport = .empty
    ) {
        self.targetLanguage = targetLanguage
        self.targetText = targetText
        self.backTranslationText = backTranslationText
        self.glossaryAppliedCount = glossaryAppliedCount
        self.factGuard = factGuard
    }
}

/// Complete AI Thread Timeline Bilingual Narrative Arc, Inflection Radar & Catch-Up Studio report.
public struct ThreadTimelineAiArcReport: Codable, Sendable, Equatable {
    public let threadKey: String
    public let generatedAtTs: Int64
    public let targetLanguage: ThreadArcTargetLanguage
    public let detectedLanguages: [String]
    public let overallMomentum: ThreadArcMomentum
    public let headline: String
    public let chapters: [ThreadArcChapter]
    public let turnNodes: [ThreadArcTurnNode]
    public let inflections: [ThreadArcInflectionPoint]
    public let catchUpMemo: ThreadArcCatchUpMemo
    public let usedLiveAi: Bool
    public var fromCache: Bool
    public let isDemo: Bool
    public let glossaryAppliedCount: Int

    enum CodingKeys: String, CodingKey {
        case headline, chapters, inflections
        case threadKey = "thread_key"
        case generatedAtTs = "generated_at_ts"
        case targetLanguage = "target_language"
        case detectedLanguages = "detected_languages"
        case overallMomentum = "overall_momentum"
        case turnNodes = "turn_nodes"
        case catchUpMemo = "catch_up_memo"
        case usedLiveAi = "used_live_ai"
        case fromCache = "from_cache"
        case isDemo = "is_demo"
        case glossaryAppliedCount = "glossary_applied_count"
    }

    public init(
        threadKey: String,
        generatedAtTs: Int64,
        targetLanguage: ThreadArcTargetLanguage,
        detectedLanguages: [String],
        overallMomentum: ThreadArcMomentum,
        headline: String,
        chapters: [ThreadArcChapter],
        turnNodes: [ThreadArcTurnNode],
        inflections: [ThreadArcInflectionPoint],
        catchUpMemo: ThreadArcCatchUpMemo,
        usedLiveAi: Bool = false,
        fromCache: Bool = false,
        isDemo: Bool = false,
        glossaryAppliedCount: Int = 0
    ) {
        self.threadKey = threadKey
        self.generatedAtTs = generatedAtTs
        self.targetLanguage = targetLanguage
        self.detectedLanguages = detectedLanguages
        self.overallMomentum = overallMomentum
        self.headline = headline
        self.chapters = chapters
        self.turnNodes = turnNodes
        self.inflections = inflections
        self.catchUpMemo = catchUpMemo
        self.usedLiveAi = usedLiveAi
        self.fromCache = fromCache
        self.isDemo = isDemo
        self.glossaryAppliedCount = glossaryAppliedCount
    }
}

/// SQLite KV cache envelope storing serialized `ThreadTimelineAiArcReport` with TTL timestamp.
public struct ThreadTimelineAiArcCacheEnvelope: Codable, Sendable, Equatable {
    public let cachedAtTs: Int64
    public let report: ThreadTimelineAiArcReport

    public init(
        cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        report: ThreadTimelineAiArcReport
    ) {
        self.cachedAtTs = cachedAtTs
        self.report = report
    }
}
