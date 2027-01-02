import Foundation
import PlumeModels

/// Tone & diplomacy evaluation axes tracked across draft revisions.
public enum DraftToneAxis: String, Codable, Sendable, CaseIterable, Identifiable {
    case directness
    case warmth
    case formality
    case clarity

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .directness: "arrow.up.right.circle"
        case .warmth: "heart.text.square"
        case .formality: "briefcase"
        case .clarity: "text.alignleft"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        DraftEvolutionAiL10n.string("evo.tone.axis.\(rawValue)", localeCode: localeCode)
    }
}

/// Direction of shift from an older snapshot to the current draft.
public enum DraftToneShiftDirection: String, Codable, Sendable, CaseIterable {
    case higher
    case steady
    case lower

    public var systemImage: String {
        switch self {
        case .higher: "arrow.up.right"
        case .steady: "equal"
        case .lower: "arrow.down.right"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        DraftEvolutionAiL10n.string("evo.tone.dir.\(rawValue)", localeCode: localeCode)
    }
}

/// Single-axis tone comparison between an earlier snapshot and current live draft.
public struct DraftToneShiftMetric: Codable, Sendable, Equatable, Identifiable {
    public let axis: DraftToneAxis
    public let direction: DraftToneShiftDirection
    public let beforeLevel: Int
    public let afterLevel: Int
    public let note: String

    public var id: String { axis.rawValue }

    enum CodingKeys: String, CodingKey {
        case axis, direction, note
        case beforeLevel = "before_level"
        case afterLevel = "after_level"
    }

    public init(
        axis: DraftToneAxis,
        direction: DraftToneShiftDirection,
        beforeLevel: Int,
        afterLevel: Int,
        note: String
    ) {
        self.axis = axis
        self.direction = direction
        self.beforeLevel = min(5, max(1, beforeLevel))
        self.afterLevel = min(5, max(1, afterLevel))
        self.note = note
    }
}

/// Category of deterministic factual or commitment literal extracted for drift protection.
public enum DraftFactDriftKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case amount
    case date
    case url
    case email
    case number
    case commitment

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .amount: "dollarsign.circle"
        case .date: "calendar.badge.clock"
        case .url: "link"
        case .email: "envelope"
        case .number: "number.circle"
        case .commitment: "checkmark.seal"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        DraftEvolutionAiL10n.string("evo.facts.kind.\(rawValue)", localeCode: localeCode)
    }
}

/// Status of a deterministic fact from the older snapshot when compared to the live draft.
public enum DraftFactDriftStatus: String, Codable, Sendable, CaseIterable {
    case dropped
    case altered

    public func localizedTitle(localeCode: String) -> String {
        DraftEvolutionAiL10n.string("evo.facts.status.\(rawValue)", localeCode: localeCode)
    }
}

/// A concrete dropped or altered fact/commitment detected between snapshot and live draft.
public struct DraftFactDriftItem: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: String
    public let kind: DraftFactDriftKind
    public let token: String
    public let contextSnippet: String
    public let status: DraftFactDriftStatus

    public init(
        id: String? = nil,
        kind: DraftFactDriftKind,
        token: String,
        contextSnippet: String,
        status: DraftFactDriftStatus
    ) {
        let normalizedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id ?? "\(kind.rawValue):\(normalizedToken.lowercased())"
        self.kind = kind
        self.token = normalizedToken
        self.contextSnippet = contextSnippet
        self.status = status
    }
}

/// Synthesis strategy offered in the Bilingual Advisor Studio.
public enum DraftSynthesisGoal: String, Codable, Sendable, CaseIterable, Identifiable {
    case restoreDroppedFacts = "restore_facts"
    case executiveConcise = "executive_concise"
    case diplomaticSoften = "diplomatic_soften"
    case mergeBestAndLocalize = "merge_localize"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .restoreDroppedFacts: "arrow.uturn.left.circle"
        case .executiveConcise: "bolt.horizontal.circle"
        case .diplomaticSoften: "hands.sparkles"
        case .mergeBestAndLocalize: "globe"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        DraftEvolutionAiL10n.string("evo.goal.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        DraftEvolutionAiL10n.string("evo.goal.\(rawValue).desc", localeCode: localeCode)
    }
}

/// Combined AI semantic evolution + deterministic fact-drift report.
public struct DraftEvolutionAuditReport: Codable, Sendable, Equatable {
    public let semanticSummary: String
    public let improvements: [String]
    public let risks: [String]
    public let culturalCoaching: String
    public let toneShifts: [DraftToneShiftMetric]
    public let factDriftItems: [DraftFactDriftItem]
    public let preservedFactCount: Int
    public let detectedSnapshotLanguageCode: String
    public let detectedCurrentLanguageCode: String
    public let isHeuristicOnly: Bool
    public let isDemo: Bool
    public let generatedAtTs: Int64

    public init(
        semanticSummary: String,
        improvements: [String],
        risks: [String],
        culturalCoaching: String,
        toneShifts: [DraftToneShiftMetric],
        factDriftItems: [DraftFactDriftItem],
        preservedFactCount: Int,
        detectedSnapshotLanguageCode: String,
        detectedCurrentLanguageCode: String,
        isHeuristicOnly: Bool,
        isDemo: Bool,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.semanticSummary = semanticSummary
        self.improvements = improvements
        self.risks = risks
        self.culturalCoaching = culturalCoaching
        self.toneShifts = toneShifts
        self.factDriftItems = factDriftItems
        self.preservedFactCount = max(0, preservedFactCount)
        self.detectedSnapshotLanguageCode = detectedSnapshotLanguageCode
        self.detectedCurrentLanguageCode = detectedCurrentLanguageCode
        self.isHeuristicOnly = isHeuristicOnly
        self.isDemo = isDemo
        self.generatedAtTs = generatedAtTs
    }
}

/// Output of Best-of-Both Bilingual Synthesis + automatic Back-Translation verification.
public struct DraftEvolutionSynthesisResult: Codable, Sendable, Equatable {
    public let goal: DraftSynthesisGoal
    public let targetLanguage: TranslationTargetLanguage
    public var synthesizedSubject: String
    public var synthesizedBody: String
    public var backTranslatedSubject: String
    public var backTranslatedBody: String
    public let rationale: String
    public var preservedFacts: [String]
    public var missingFacts: [String]
    public let glossaryAppliedCount: Int
    public let isDemo: Bool
    public let generatedAtTs: Int64

    public var isFactGuardPassed: Bool {
        missingFacts.isEmpty
    }

    public init(
        goal: DraftSynthesisGoal,
        targetLanguage: TranslationTargetLanguage,
        synthesizedSubject: String,
        synthesizedBody: String,
        backTranslatedSubject: String,
        backTranslatedBody: String,
        rationale: String,
        preservedFacts: [String],
        missingFacts: [String],
        glossaryAppliedCount: Int,
        isDemo: Bool,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.goal = goal
        self.targetLanguage = targetLanguage
        self.synthesizedSubject = synthesizedSubject
        self.synthesizedBody = synthesizedBody
        self.backTranslatedSubject = backTranslatedSubject
        self.backTranslatedBody = backTranslatedBody
        self.rationale = rationale
        self.preservedFacts = preservedFacts
        self.missingFacts = missingFacts
        self.glossaryAppliedCount = max(0, glossaryAppliedCount)
        self.isDemo = isDemo
        self.generatedAtTs = generatedAtTs
    }
}

/// 24-hour TTL wrapper for persisting evolution audits & synthesis results in SQLite KV cache.
public struct DraftEvolutionCacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    public static var ttlSeconds: Int64 { 86_400 }

    public let cachedAtTs: Int64
    public let payload: Payload

    public init(
        cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        payload: Payload
    ) {
        self.cachedAtTs = cachedAtTs
        self.payload = payload
    }

    public func isExpired(nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> Bool {
        (nowTs - cachedAtTs) > Self.ttlSeconds
    }
}
