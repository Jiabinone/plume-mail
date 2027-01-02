import Foundation
import PlumeModels

/// Semantic intent classification produced by the AI First-Contact Decoder
/// for an unknown sender awaiting screening.
public enum ScreenerAiIntent: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
    case highValueIntro = "high_value_intro"
    case warmBusiness = "warm_business"
    case coldSalesPitch = "cold_sales_pitch"
    case newsletterPromo = "newsletter_promo"
    case billingOps = "billing_ops"
    case suspiciousSpoof = "suspicious_spoof"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .highValueIntro:
            return "sparkles"
        case .warmBusiness:
            return "briefcase.fill"
        case .coldSalesPitch:
            return "megaphone.fill"
        case .newsletterPromo:
            return "newspaper.fill"
        case .billingOps:
            return "doc.text.fill"
        case .suspiciousSpoof:
            return "exclamationmark.shield.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ScreenerAiGatekeeperL10n.string("screener_ai.intent.\(rawValue)", localeCode: localeCode)
    }

    /// Whether a cross-language polite decline reply makes sense for this intent.
    public var supportsPoliteDecline: Bool {
        switch self {
        case .coldSalesPitch, .warmBusiness, .highValueIntro:
            return true
        case .newsletterPromo, .billingOps, .suspiciousSpoof:
            return false
        }
    }
}

/// Quick-filter chips inside the AI Gatekeeper strip.
public enum ScreenerAiVerdictFilter: String, Sendable, Hashable, CaseIterable, Identifiable {
    case all
    case recommendedInbox = "recommended_inbox"
    case recommendedFeed = "recommended_feed"
    case recommendedBlock = "recommended_block"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ScreenerAiGatekeeperL10n.string("screener_ai.filter.\(rawValue)", localeCode: localeCode)
    }

    public func matchesDecision(_ decision: ScreenerDecision) -> Bool {
        switch self {
        case .all:
            return true
        case .recommendedInbox:
            return decision == .approvedPrimary
        case .recommendedFeed:
            return decision == .approvedFeed
        case .recommendedBlock:
            return decision == .screenedOut
        }
    }
}

/// Structured AI verdict, bilingual summary, and risk rationale for one unknown sender.
public struct ScreenerAiSenderVerdict: Codable, Sendable, Equatable, Identifiable {
    public var id: String { senderAddress.lowercased() }

    public let senderAddress: String
    public let latestMessageId: String
    public let detectedLanguage: TranslationTargetLanguage
    public let semanticIntent: ScreenerAiIntent
    public let recommendedDecision: ScreenerDecision
    public let confidence: Int
    public let translatedSubject: String?
    public let coreAsk: String
    public let rationale: String
    public let fromCache: Bool
    public let isDemo: Bool
    public let isHeuristicFallback: Bool

    enum CodingKeys: String, CodingKey {
        case senderAddress = "sender_address"
        case latestMessageId = "latest_message_id"
        case detectedLanguage = "detected_language"
        case semanticIntent = "semantic_intent"
        case recommendedDecision = "recommended_decision"
        case confidence
        case translatedSubject = "translated_subject"
        case coreAsk = "core_ask"
        case rationale
        case fromCache = "from_cache"
        case isDemo = "is_demo"
        case isHeuristicFallback = "is_heuristic_fallback"
    }

    public init(
        senderAddress: String,
        latestMessageId: String,
        detectedLanguage: TranslationTargetLanguage,
        semanticIntent: ScreenerAiIntent,
        recommendedDecision: ScreenerDecision,
        confidence: Int,
        translatedSubject: String?,
        coreAsk: String,
        rationale: String,
        fromCache: Bool = false,
        isDemo: Bool = false,
        isHeuristicFallback: Bool = false
    ) {
        self.senderAddress = senderAddress
        self.latestMessageId = latestMessageId
        self.detectedLanguage = detectedLanguage
        self.semanticIntent = semanticIntent
        self.recommendedDecision = recommendedDecision
        self.confidence = min(100, max(0, confidence))
        self.translatedSubject = translatedSubject
        self.coreAsk = coreAsk
        self.rationale = rationale
        self.fromCache = fromCache
        self.isDemo = isDemo
        self.isHeuristicFallback = isHeuristicFallback
    }

    public func withCacheFlag(_ cached: Bool) -> ScreenerAiSenderVerdict {
        ScreenerAiSenderVerdict(
            senderAddress: senderAddress,
            latestMessageId: latestMessageId,
            detectedLanguage: detectedLanguage,
            semanticIntent: semanticIntent,
            recommendedDecision: recommendedDecision,
            confidence: confidence,
            translatedSubject: translatedSubject,
            coreAsk: coreAsk,
            rationale: rationale,
            fromCache: cached,
            isDemo: isDemo,
            isHeuristicFallback: isHeuristicFallback
        )
    }
}

/// Presets for the Cross-Language AI Polite Decline sheet.
public enum ScreenerPoliteDeclinePreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case notAFit = "not_a_fit"
    case noBandwidth = "no_bandwidth"
    case existingVendor = "existing_vendor"
    case doNotContact = "do_not_contact"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .notAFit:
            return "hand.raised.fill"
        case .noBandwidth:
            return "calendar.badge.clock"
        case .existingVendor:
            return "checkmark.seal.fill"
        case .doNotContact:
            return "bell.slash.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ScreenerAiGatekeeperL10n.string("screener_ai.decline.preset.\(rawValue)", localeCode: localeCode)
    }
}

/// Generated cross-language polite decline draft with mother-tongue back-translation.
public struct ScreenerPoliteDeclineDraft: Codable, Sendable, Equatable {
    public let targetLanguage: TranslationTargetLanguage
    public let subject: String
    public let body: String
    public let backTranslation: String
    public let toneNote: String
    public let fromCache: Bool
    public let isDemo: Bool

    enum CodingKeys: String, CodingKey {
        case targetLanguage = "target_language"
        case subject
        case body
        case backTranslation = "back_translation"
        case toneNote = "tone_note"
        case fromCache = "from_cache"
        case isDemo = "is_demo"
    }

    public init(
        targetLanguage: TranslationTargetLanguage,
        subject: String,
        body: String,
        backTranslation: String,
        toneNote: String,
        fromCache: Bool = false,
        isDemo: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.toneNote = toneNote
        self.fromCache = fromCache
        self.isDemo = isDemo
    }

    public func withCacheFlag(_ cached: Bool) -> ScreenerPoliteDeclineDraft {
        ScreenerPoliteDeclineDraft(
            targetLanguage: targetLanguage,
            subject: subject,
            body: body,
            backTranslation: backTranslation,
            toneNote: toneNote,
            fromCache: cached,
            isDemo: isDemo
        )
    }
}

/// Grouped safe batch targets partitioned from AI verdicts (never touches Inbox-recommended or undecoded senders).
public struct ScreenerAiBatchTargets: Sendable, Equatable {
    public let feedTargets: [ScreenerCandidate]
    public let blockTargets: [ScreenerCandidate]

    public init(feedTargets: [ScreenerCandidate], blockTargets: [ScreenerCandidate]) {
        self.feedTargets = feedTargets
        self.blockTargets = blockTargets
    }

    public var totalCount: Int {
        feedTargets.count + blockTargets.count
    }

    public var isEmpty: Bool {
        feedTargets.isEmpty && blockTargets.isEmpty
    }
}

/// Count summary across currently decoded verdicts.
public struct ScreenerAiSummaryCounts: Sendable, Equatable {
    public let inboxCount: Int
    public let feedCount: Int
    public let blockCount: Int

    public init(inboxCount: Int, feedCount: Int, blockCount: Int) {
        self.inboxCount = inboxCount
        self.feedCount = feedCount
        self.blockCount = blockCount
    }

    public var totalCount: Int {
        inboxCount + feedCount + blockCount
    }
}
