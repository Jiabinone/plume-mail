import Foundation
import PlumeModels

/// Four executive clarity and cross-cultural rewrite presets offered by the Compose Clarity AI Studio.
public enum ComposeClarityAiPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case executiveBluf = "executive_bluf"
    case crossCulturalDiplomacy = "cross_cultural_diplomacy"
    case plainGlobal = "plain_global"
    case bilingualMirror = "bilingual_mirror"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executiveBluf: "bolt.horizontal.circle"
        case .crossCulturalDiplomacy: "globe.americas"
        case .plainGlobal: "text.badge.checkmark"
        case .bilingualMirror: "rectangle.split.2x1"
        }
    }

    /// Structured tone directive forwarded to `ai.translate_text`.
    public var toneDirective: String {
        switch self {
        case .executiveBluf:
            "formal"
        case .crossCulturalDiplomacy:
            "formal"
        case .plainGlobal:
            "natural"
        case .bilingualMirror:
            "formal"
        }
    }

    /// Detailed rewrite instruction embedded into the structured prompt for the selected preset.
    public var promptInstruction: String {
        switch self {
        case .executiveBluf:
            "Restructure into Executive BLUF (Bottom Line Up Front): state the core decision or ask in the opening sentence, cut ~40% filler/throat-clearing, and convert dense action items into crisp scannable bullet points."
        case .crossCulturalDiplomacy:
            "Rewrite into Cross-Cultural Diplomacy register: soften blunt imperatives or abrupt phrasing into culturally appropriate, high-context polite business prose with clear next steps and mutual respect."
        case .plainGlobal:
            "Rewrite into Plain Global Business Language: replace regional idioms, nested passive voice, and obscure jargon with crisp, unambiguous international prose easy for non-native readers to scan."
        case .bilingualMirror:
            "Produce a tightened, executive-ready primary rewrite AND provide a faithful, culturally calibrated executive mirror translation in \"parallel_translation\"."
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeClarityAiL10n.string("clarity_ai.preset.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeClarityAiL10n.string("clarity_ai.preset.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Verification summary confirming numbers, currency amounts, dates, URLs, and emails survived rewrite.
public struct ComposeClarityAiFactGuard: Codable, Sendable, Equatable {
    public let preservedCount: Int
    public let totalCount: Int
    public let missingTokens: [String]
    public let isClean: Bool

    public init(
        preservedCount: Int,
        totalCount: Int = 0,
        missingTokens: [String],
        isClean: Bool? = nil
    ) {
        let clampedPreserved = max(0, preservedCount)
        let computedTotal = max(clampedPreserved + missingTokens.count, totalCount)
        self.preservedCount = clampedPreserved
        self.totalCount = computedTotal
        self.missingTokens = missingTokens
        self.isClean = isClean ?? missingTokens.isEmpty
    }
}

/// Complete structured output from the Compose Clarity AI Executive & Bilingual Rewriter.
public struct ComposeClarityAiRewriteResult: Codable, Sendable, Equatable {
    public let preset: ComposeClarityAiPreset
    public let targetLanguage: TranslationTargetLanguage
    public var rewrittenSubject: String
    public var rewrittenBody: String
    public var parallelTranslation: String?
    public var backTranslation: String?
    public let clarityChanges: [String]
    public let jargonNotes: [String]
    public let culturalTip: String?
    public var factGuard: ComposeClarityAiFactGuard
    public let glossaryAppliedCount: Int
    public let usedLiveAi: Bool
    public let generatedAt: Date

    public init(
        preset: ComposeClarityAiPreset,
        targetLanguage: TranslationTargetLanguage,
        rewrittenSubject: String,
        rewrittenBody: String,
        parallelTranslation: String? = nil,
        backTranslation: String? = nil,
        clarityChanges: [String] = [],
        jargonNotes: [String] = [],
        culturalTip: String? = nil,
        factGuard: ComposeClarityAiFactGuard,
        glossaryAppliedCount: Int = 0,
        usedLiveAi: Bool,
        generatedAt: Date = Date()
    ) {
        self.preset = preset
        self.targetLanguage = targetLanguage
        self.rewrittenSubject = rewrittenSubject
        self.rewrittenBody = rewrittenBody
        self.parallelTranslation = parallelTranslation
        self.backTranslation = backTranslation
        self.clarityChanges = clarityChanges
        self.jargonNotes = jargonNotes
        self.culturalTip = culturalTip
        self.factGuard = factGuard
        self.glossaryAppliedCount = max(0, glossaryAppliedCount)
        self.usedLiveAi = usedLiveAi
        self.generatedAt = generatedAt
    }
}

/// 6-hour SQLite KV cache envelope (`translation.cache_get` / `translation.cache_set`).
public struct ComposeClarityAiCacheEnvelope: Codable, Sendable, Equatable {
    public static let ttlSeconds: TimeInterval = 21_600

    public let cachedAt: Date
    public let result: ComposeClarityAiRewriteResult

    public init(cachedAt: Date = Date(), result: ComposeClarityAiRewriteResult) {
        self.cachedAt = cachedAt
        self.result = result
    }

    public func isExpired(now: Date = Date()) -> Bool {
        now.timeIntervalSince(cachedAt) >= Self.ttlSeconds
    }
}

/// Deterministic before-vs-after clarity comparison metrics powered by `ComposeClarityEngine`.
public struct ComposeClarityAiDeltaMetrics: Equatable, Sendable {
    public let originalReport: ComposeClarityReport
    public let rewrittenReport: ComposeClarityReport
    public let wordDeltaPercent: Int
    public let cjkDeltaPercent: Int
    public let combinedUnitDeltaPercent: Int
    public let secondsSaved: Int
    public let gradeImproved: Bool

    public init(
        originalReport: ComposeClarityReport,
        rewrittenReport: ComposeClarityReport,
        wordDeltaPercent: Int,
        cjkDeltaPercent: Int,
        combinedUnitDeltaPercent: Int,
        secondsSaved: Int,
        gradeImproved: Bool
    ) {
        self.originalReport = originalReport
        self.rewrittenReport = rewrittenReport
        self.wordDeltaPercent = wordDeltaPercent
        self.cjkDeltaPercent = cjkDeltaPercent
        self.combinedUnitDeltaPercent = combinedUnitDeltaPercent
        self.secondsSaved = secondsSaved
        self.gradeImproved = gradeImproved
    }
}
