import Foundation
import PlumeModels

/// Four AI context condensation and bilingual handoff modes for quoted reply chains.
public enum ComposeQuoteAiMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case executiveRecap = "executive_recap"
    case bilingualHandoff = "bilingual_handoff"
    case commitmentsLedger = "commitments_ledger"
    case cleanWithBilingualNotice = "clean_with_bilingual_notice"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executiveRecap: "list.bullet.rectangle"
        case .bilingualHandoff: "rectangle.split.2x1"
        case .commitmentsLedger: "checklist"
        case .cleanWithBilingualNotice: "lock.shield"
        }
    }

    public var toneDirective: String {
        switch self {
        case .executiveRecap: "formal"
        case .bilingualHandoff: "formal"
        case .commitmentsLedger: "natural"
        case .cleanWithBilingualNotice: "formal"
        }
    }

    public var promptInstruction: String {
        switch self {
        case .executiveRecap:
            "Condense the quoted email thread into 3 to 5 chronological executive bullets covering confirmed decisions, current status, and pending asks, stripping greetings, signatures, and repeated headers."
        case .bilingualHandoff:
            "Produce a crisp Prior Context Summary in the requested target language AND a faithful mirror summary in \"parallel_bilingual_block\" (in the source thread's primary language or complementary EN/ZH language) so cross-language CC recipients can onboard immediately."
        case .commitmentsLedger:
            "Extract a structured Commitments & Numbers Ledger listing each confirmed amount, currency, deadline, owner/email, ticket/quote ID, and deliverable verbatim, stripping all small talk and signature noise."
        case .cleanWithBilingualNotice:
            "Condense the quoted thread concisely and, when the source thread contains a confidentiality or legal disclaimer, distill it into a single concise bilingual confidentiality footnote in \"bilingual_legal_note\" instead of deleting it completely or keeping multi-paragraph boilerplate."
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeQuoteAiL10n.string("quote_ai.mode.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedShortTitle(localeCode: String) -> String {
        ComposeQuoteAiL10n.string("quote_ai.mode.\(rawValue).short", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeQuoteAiL10n.string("quote_ai.mode.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Deterministic structural and multilingual profile of the quoted reply tail below the boundary.
public struct ComposeQuoteChainProfile: Equatable, Hashable, Codable, Sendable {
    public let hasQuoteBoundary: Bool
    public let boundaryLineIndex: Int?
    public let freshReplyLineCount: Int
    public let quotedLineCount: Int
    public let quotedCharCount: Int
    public let maxQuoteDepth: Int
    public let detectedLanguages: [String]
    public let hasLegalDisclaimer: Bool
    public let extractedFacts: [String]

    public init(
        hasQuoteBoundary: Bool,
        boundaryLineIndex: Int? = nil,
        freshReplyLineCount: Int = 0,
        quotedLineCount: Int = 0,
        quotedCharCount: Int = 0,
        maxQuoteDepth: Int = 0,
        detectedLanguages: [String] = [],
        hasLegalDisclaimer: Bool = false,
        extractedFacts: [String] = []
    ) {
        self.hasQuoteBoundary = hasQuoteBoundary
        self.boundaryLineIndex = boundaryLineIndex
        self.freshReplyLineCount = max(0, freshReplyLineCount)
        self.quotedLineCount = max(0, quotedLineCount)
        self.quotedCharCount = max(0, quotedCharCount)
        self.maxQuoteDepth = max(0, maxQuoteDepth)
        self.detectedLanguages = detectedLanguages
        self.hasLegalDisclaimer = hasLegalDisclaimer
        self.extractedFacts = extractedFacts
    }

    public var isMultilingual: Bool {
        detectedLanguages.count >= 2
    }

    public var estimatedCondensedChars: Int {
        guard hasQuoteBoundary, quotedCharCount > 0 else { return 0 }
        return min(quotedCharCount, max(140, Int((Double(quotedCharCount) * 0.28).rounded())))
    }

    public var estimatedReductionPercent: Int {
        guard hasQuoteBoundary, quotedCharCount > 0 else { return 0 }
        let saved = max(0, quotedCharCount - estimatedCondensedChars)
        return min(92, max(0, Int(((Double(saved) / Double(quotedCharCount)) * 100.0).rounded())))
    }
}

/// Deterministic Fact Guard verifying numbers, currency amounts, dates, emails, URLs, and IDs.
public struct ComposeQuoteAiFactGuard: Equatable, Hashable, Codable, Sendable {
    public let totalFacts: Int
    public let preservedFacts: Int
    public let missingFacts: [String]
    public let passed: Bool

    public init(
        totalFacts: Int,
        preservedFacts: Int,
        missingFacts: [String],
        passed: Bool? = nil
    ) {
        let clampedPreserved = max(0, preservedFacts)
        let computedTotal = max(totalFacts, clampedPreserved + missingFacts.count)
        self.totalFacts = computedTotal
        self.preservedFacts = clampedPreserved
        self.missingFacts = missingFacts
        self.passed = passed ?? missingFacts.isEmpty
    }
}

/// Structured output from the AI Quoted-Thread Bilingual Context Condenser.
public struct ComposeQuoteAiResult: Equatable, Codable, Sendable {
    public let mode: ComposeQuoteAiMode
    public let targetLanguage: TranslationTargetLanguage
    public var summaryHeadline: String
    public var condensedBlock: String
    public var parallelBilingualBlock: String?
    public var backTranslation: String?
    public let preservedDecisions: [String]
    public let openQuestions: [String]
    public var bilingualLegalNote: String?
    public let originalQuotedChars: Int
    public var condensedChars: Int
    public var factGuard: ComposeQuoteAiFactGuard
    public let glossaryTermCount: Int
    public let usedLiveAi: Bool
    public var cached: Bool
    public let generatedAt: Date

    public init(
        mode: ComposeQuoteAiMode,
        targetLanguage: TranslationTargetLanguage,
        summaryHeadline: String,
        condensedBlock: String,
        parallelBilingualBlock: String? = nil,
        backTranslation: String? = nil,
        preservedDecisions: [String] = [],
        openQuestions: [String] = [],
        bilingualLegalNote: String? = nil,
        originalQuotedChars: Int,
        condensedChars: Int,
        factGuard: ComposeQuoteAiFactGuard,
        glossaryTermCount: Int = 0,
        usedLiveAi: Bool,
        cached: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.mode = mode
        self.targetLanguage = targetLanguage
        self.summaryHeadline = summaryHeadline
        self.condensedBlock = condensedBlock
        self.parallelBilingualBlock = parallelBilingualBlock
        self.backTranslation = backTranslation
        self.preservedDecisions = preservedDecisions
        self.openQuestions = openQuestions
        self.bilingualLegalNote = bilingualLegalNote
        self.originalQuotedChars = max(0, originalQuotedChars)
        self.condensedChars = max(0, condensedChars)
        self.factGuard = factGuard
        self.glossaryTermCount = max(0, glossaryTermCount)
        self.usedLiveAi = usedLiveAi
        self.cached = cached
        self.generatedAt = generatedAt
    }

    public var reductionPercent: Int {
        guard originalQuotedChars > 0 else { return 0 }
        let delta = max(0, originalQuotedChars - condensedChars)
        return min(99, max(0, Int(((Double(delta) / Double(originalQuotedChars)) * 100.0).rounded())))
    }
}

/// 6-hour SQLite KV cache envelope (`translation.cache_get` / `translation.cache_set`).
public struct ComposeQuoteAiCacheEnvelope: Codable, Sendable, Equatable {
    public static let ttlSeconds: TimeInterval = 21_600

    public let cachedAt: Date
    public let result: ComposeQuoteAiResult

    public init(cachedAt: Date = Date(), result: ComposeQuoteAiResult) {
        self.cachedAt = cachedAt
        self.result = result
    }

    public func isExpired(now: Date = Date()) -> Bool {
        now.timeIntervalSince(cachedAt) >= Self.ttlSeconds
    }
}
