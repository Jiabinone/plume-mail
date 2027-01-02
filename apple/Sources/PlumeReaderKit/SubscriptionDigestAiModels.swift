import Foundation
import PlumeModels

/// Bilingual magazine compilation mode inside the Digest Issue AI Editorial Desk.
public enum DigestAiEditionMode: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case bilingualParallel = "bilingual_parallel"
    case targetExecutiveOnly = "target_executive_only"
    case trendSynthesis = "trend_synthesis"

    public var id: String { rawValue }

    public var l10nKey: String {
        "subs_ai.mode.\(rawValue)"
    }

    public func localizedTitle(localeCode: String) -> String {
        SubscriptionDigestAiL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Editorial register for AI-compiled bilingual magazine editions.
public enum DigestAiTone: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case editorialBrief = "editorial_brief"
    case executiveMemo = "executive_memo"
    case casualCurated = "casual_curated"

    public var id: String { rawValue }

    public var l10nKey: String {
        "subs_ai.tone.\(rawValue)"
    }

    public var aiTranslateToneCode: String {
        switch self {
        case .editorialBrief: "natural"
        case .executiveMemo: "formal"
        case .casualCurated: "natural"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SubscriptionDigestAiL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Cross-newsletter synthesis signal classification.
public enum DigestAiTrendSignalKind: String, Codable, Sendable, CaseIterable, Equatable, Hashable {
    case consensus
    case divergence
    case emerging

    public var l10nKey: String {
        "subs_ai.signal.\(rawValue)"
    }

    public var sfSymbol: String {
        switch self {
        case .consensus: "checkmark.seal.fill"
        case .divergence: "arrow.triangle.branch"
        case .emerging: "sparkle"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SubscriptionDigestAiL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Bilingual per-article executive takeaway with preserved quantitative metrics.
public struct DigestAiArticleTakeaway: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { articleId }
    public let articleId: String
    public let sourceTitle: String
    public let translatedTitle: String
    public let sourceLanguage: String
    public let executiveTakeawayBilingual: String
    public let keyMetrics: [String]
    public let signalScore: Int

    public init(
        articleId: String,
        sourceTitle: String,
        translatedTitle: String,
        sourceLanguage: String,
        executiveTakeawayBilingual: String,
        keyMetrics: [String] = [],
        signalScore: Int = 75
    ) {
        self.articleId = articleId
        self.sourceTitle = sourceTitle
        self.translatedTitle = translatedTitle
        self.sourceLanguage = sourceLanguage
        self.executiveTakeawayBilingual = executiveTakeawayBilingual
        self.keyMetrics = keyMetrics
        self.signalScore = min(max(signalScore, 0), 100)
    }
}

/// Cross-source thematic synthesis, consensus, or divergence across multiple newsletters.
public struct DigestAiCrossSourceTrend: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let themeTitleBilingual: String
    public let consensusOrTensionBilingual: String
    public let citedArticleIds: [String]
    public let signalKind: DigestAiTrendSignalKind

    public init(
        id: String,
        themeTitleBilingual: String,
        consensusOrTensionBilingual: String,
        citedArticleIds: [String] = [],
        signalKind: DigestAiTrendSignalKind = .consensus
    ) {
        self.id = id
        self.themeTitleBilingual = themeTitleBilingual
        self.consensusOrTensionBilingual = consensusOrTensionBilingual
        self.citedArticleIds = citedArticleIds
        self.signalKind = signalKind
    }
}

/// Deterministic Fact Guard comparing numeric, currency, percentage, date, and URL tokens.
public struct DigestAiFactGuard: Codable, Sendable, Equatable, Hashable {
    public let checkedCount: Int
    public let preservedCount: Int
    public let missingTokens: [String]
    public let isClean: Bool

    public init(
        checkedCount: Int,
        preservedCount: Int,
        missingTokens: [String],
        isClean: Bool? = nil
    ) {
        self.checkedCount = max(0, checkedCount)
        self.preservedCount = min(max(0, preservedCount), max(0, checkedCount))
        self.missingTokens = missingTokens
        self.isClean = isClean ?? missingTokens.isEmpty
    }
}

/// Complete AI-compiled bilingual magazine edition for a `SubscriptionDigestIssue`.
public struct DigestAiEditionResult: Codable, Sendable, Equatable, Hashable {
    public let issueWindow: DigestIssueWindow
    public let targetLanguage: TranslationTargetLanguage
    public let editionMode: DigestAiEditionMode
    public let tone: DigestAiTone
    public let leadHeadlineSource: String
    public let leadHeadlineTranslated: String
    public let executiveLeadBilingual: String
    public let trends: [DigestAiCrossSourceTrend]
    public let articleTakeaways: [DigestAiArticleTakeaway]
    public let factGuard: DigestAiFactGuard
    public let appliedGlossaryCount: Int
    public let usedLiveAi: Bool
    public let generatedAt: Date
    public let fromCache: Bool

    enum CodingKeys: String, CodingKey {
        case issueWindowRaw = "issueWindow"
        case targetLanguage
        case editionMode
        case tone
        case leadHeadlineSource
        case leadHeadlineTranslated
        case executiveLeadBilingual
        case trends
        case articleTakeaways
        case factGuard
        case appliedGlossaryCount
        case usedLiveAi
        case generatedAt
        case fromCache
    }

    public init(
        issueWindow: DigestIssueWindow,
        targetLanguage: TranslationTargetLanguage,
        editionMode: DigestAiEditionMode,
        tone: DigestAiTone,
        leadHeadlineSource: String,
        leadHeadlineTranslated: String,
        executiveLeadBilingual: String,
        trends: [DigestAiCrossSourceTrend],
        articleTakeaways: [DigestAiArticleTakeaway],
        factGuard: DigestAiFactGuard,
        appliedGlossaryCount: Int,
        usedLiveAi: Bool,
        generatedAt: Date = Date(),
        fromCache: Bool = false
    ) {
        self.issueWindow = issueWindow
        self.targetLanguage = targetLanguage
        self.editionMode = editionMode
        self.tone = tone
        self.leadHeadlineSource = leadHeadlineSource
        self.leadHeadlineTranslated = leadHeadlineTranslated
        self.executiveLeadBilingual = executiveLeadBilingual
        self.trends = trends
        self.articleTakeaways = articleTakeaways
        self.factGuard = factGuard
        self.appliedGlossaryCount = max(0, appliedGlossaryCount)
        self.usedLiveAi = usedLiveAi
        self.generatedAt = generatedAt
        self.fromCache = fromCache
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let windowRaw = try c.decodeIfPresent(String.self, forKey: .issueWindowRaw) ?? DigestIssueWindow.week.rawValue
        self.issueWindow = DigestIssueWindow(rawValue: windowRaw) ?? .week
        self.targetLanguage = try c.decode(TranslationTargetLanguage.self, forKey: .targetLanguage)
        self.editionMode = try c.decode(DigestAiEditionMode.self, forKey: .editionMode)
        self.tone = try c.decode(DigestAiTone.self, forKey: .tone)
        self.leadHeadlineSource = try c.decode(String.self, forKey: .leadHeadlineSource)
        self.leadHeadlineTranslated = try c.decode(String.self, forKey: .leadHeadlineTranslated)
        self.executiveLeadBilingual = try c.decode(String.self, forKey: .executiveLeadBilingual)
        self.trends = try c.decodeIfPresent([DigestAiCrossSourceTrend].self, forKey: .trends) ?? []
        self.articleTakeaways = try c.decodeIfPresent([DigestAiArticleTakeaway].self, forKey: .articleTakeaways) ?? []
        self.factGuard = try c.decode(DigestAiFactGuard.self, forKey: .factGuard)
        self.appliedGlossaryCount = max(0, try c.decodeIfPresent(Int.self, forKey: .appliedGlossaryCount) ?? 0)
        self.usedLiveAi = try c.decodeIfPresent(Bool.self, forKey: .usedLiveAi) ?? false
        self.generatedAt = try c.decodeIfPresent(Date.self, forKey: .generatedAt) ?? Date()
        self.fromCache = try c.decodeIfPresent(Bool.self, forKey: .fromCache) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(issueWindow.rawValue, forKey: .issueWindowRaw)
        try c.encode(targetLanguage, forKey: .targetLanguage)
        try c.encode(editionMode, forKey: .editionMode)
        try c.encode(tone, forKey: .tone)
        try c.encode(leadHeadlineSource, forKey: .leadHeadlineSource)
        try c.encode(leadHeadlineTranslated, forKey: .leadHeadlineTranslated)
        try c.encode(executiveLeadBilingual, forKey: .executiveLeadBilingual)
        try c.encode(trends, forKey: .trends)
        try c.encode(articleTakeaways, forKey: .articleTakeaways)
        try c.encode(factGuard, forKey: .factGuard)
        try c.encode(appliedGlossaryCount, forKey: .appliedGlossaryCount)
        try c.encode(usedLiveAi, forKey: .usedLiveAi)
        try c.encode(generatedAt, forKey: .generatedAt)
        try c.encode(fromCache, forKey: .fromCache)
    }

    public func withFromCache(_ cached: Bool) -> DigestAiEditionResult {
        DigestAiEditionResult(
            issueWindow: issueWindow,
            targetLanguage: targetLanguage,
            editionMode: editionMode,
            tone: tone,
            leadHeadlineSource: leadHeadlineSource,
            leadHeadlineTranslated: leadHeadlineTranslated,
            executiveLeadBilingual: executiveLeadBilingual,
            trends: trends,
            articleTakeaways: articleTakeaways,
            factGuard: factGuard,
            appliedGlossaryCount: appliedGlossaryCount,
            usedLiveAi: usedLiveAi,
            generatedAt: generatedAt,
            fromCache: cached
        )
    }
}

/// AI recommendation for managing a newsletter subscription sender.
public enum SubscriptionPortfolioVerdict: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case keepActive = "keep_active"
    case moveToDigest = "move_to_digest"
    case unsubscribeCandidate = "unsubscribe_candidate"

    public var id: String { rawValue }

    public var l10nKey: String {
        "subs_ai.verdict.\(rawValue)"
    }

    public var sfSymbol: String {
        switch self {
        case .keepActive: "checkmark.circle.fill"
        case .moveToDigest: "book.pages.fill"
        case .unsubscribeCandidate: "hand.raised.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SubscriptionDigestAiL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Per-sender signal-to-noise audit entry.
public struct SubscriptionPortfolioAiItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { senderAddr }
    public let senderAddr: String
    public let senderName: String
    public let detectedLanguage: String
    public let signalScore: Int
    public let noiseScore: Int
    public let verdict: SubscriptionPortfolioVerdict
    public let topicCluster: String
    public let rationaleBilingual: String
    public let overlapPeerName: String?

    public init(
        senderAddr: String,
        senderName: String,
        detectedLanguage: String,
        signalScore: Int,
        noiseScore: Int,
        verdict: SubscriptionPortfolioVerdict,
        topicCluster: String,
        rationaleBilingual: String,
        overlapPeerName: String? = nil
    ) {
        self.senderAddr = senderAddr
        self.senderName = senderName
        self.detectedLanguage = detectedLanguage
        self.signalScore = min(max(signalScore, 0), 100)
        self.noiseScore = min(max(noiseScore, 0), 100)
        self.verdict = verdict
        self.topicCluster = topicCluster
        self.rationaleBilingual = rationaleBilingual
        self.overlapPeerName = overlapPeerName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true
            ? nil
            : overlapPeerName?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Full AI portfolio signal-to-noise audit across subscription senders.
public struct SubscriptionPortfolioAiAuditResult: Codable, Sendable, Equatable, Hashable {
    public let items: [SubscriptionPortfolioAiItem]
    public let totalSenders: Int
    public let keepCount: Int
    public let digestCount: Int
    public let unsubscribeCount: Int
    public let estimatedWeeklyMinutesSaved: Int
    public let executiveNoteBilingual: String
    public let usedLiveAi: Bool
    public let generatedAt: Date
    public let fromCache: Bool

    public init(
        items: [SubscriptionPortfolioAiItem],
        totalSenders: Int,
        keepCount: Int,
        digestCount: Int,
        unsubscribeCount: Int,
        estimatedWeeklyMinutesSaved: Int,
        executiveNoteBilingual: String,
        usedLiveAi: Bool,
        generatedAt: Date = Date(),
        fromCache: Bool = false
    ) {
        self.items = items
        self.totalSenders = max(0, totalSenders)
        self.keepCount = max(0, keepCount)
        self.digestCount = max(0, digestCount)
        self.unsubscribeCount = max(0, unsubscribeCount)
        self.estimatedWeeklyMinutesSaved = max(0, estimatedWeeklyMinutesSaved)
        self.executiveNoteBilingual = executiveNoteBilingual
        self.usedLiveAi = usedLiveAi
        self.generatedAt = generatedAt
        self.fromCache = fromCache
    }

    public func withFromCache(_ cached: Bool) -> SubscriptionPortfolioAiAuditResult {
        SubscriptionPortfolioAiAuditResult(
            items: items,
            totalSenders: totalSenders,
            keepCount: keepCount,
            digestCount: digestCount,
            unsubscribeCount: unsubscribeCount,
            estimatedWeeklyMinutesSaved: estimatedWeeklyMinutesSaved,
            executiveNoteBilingual: executiveNoteBilingual,
            usedLiveAi: usedLiveAi,
            generatedAt: generatedAt,
            fromCache: cached
        )
    }
}

/// Outreach goal for cross-language polite opt-out or cadence adjustments.
public enum SubscriptionOptOutGoal: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case unsubscribePolite = "unsubscribe_polite"
    case switchToWeeklyDigest = "switch_to_weekly_digest"
    case updateTopicPrefs = "update_topic_prefs"

    public var id: String { rawValue }

    public var l10nKey: String {
        "subs_ai.optout_goal.\(rawValue)"
    }

    public var sfSymbol: String {
        switch self {
        case .unsubscribePolite: "hand.wave"
        case .switchToWeeklyDigest: "calendar.badge.clock"
        case .updateTopicPrefs: "slider.horizontal.3"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SubscriptionDigestAiL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Generated cross-language opt-out or frequency-change draft with back-translation.
public struct SubscriptionOptOutDraftResult: Codable, Sendable, Equatable, Hashable {
    public let senderAddr: String
    public let targetLanguage: TranslationTargetLanguage
    public let goal: SubscriptionOptOutGoal
    public let subject: String
    public let body: String
    public let backTranslation: String
    public let usedLiveAi: Bool
    public let generatedAt: Date

    public init(
        senderAddr: String,
        targetLanguage: TranslationTargetLanguage,
        goal: SubscriptionOptOutGoal,
        subject: String,
        body: String,
        backTranslation: String,
        usedLiveAi: Bool,
        generatedAt: Date = Date()
    ) {
        self.senderAddr = senderAddr
        self.targetLanguage = targetLanguage
        self.goal = goal
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.usedLiveAi = usedLiveAi
        self.generatedAt = generatedAt
    }
}

/// 6-hour TTL SQLite KV cache envelope for AI Digest Edition, Portfolio Audit, and Opt-Out drafts.
public struct SubscriptionDigestAiCacheEnvelope<T: Codable & Sendable>: Codable, Sendable {
    public let savedAtTs: Int64
    public let payload: T

    public init(
        savedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        payload: T
    ) {
        self.savedAtTs = savedAtTs
        self.payload = payload
    }

    public func isValid(
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        ttlSeconds: Int64 = 6 * 3600
    ) -> Bool {
        ttlSeconds > 0 && (nowTs - savedAtTs) <= ttlSeconds
    }
}
