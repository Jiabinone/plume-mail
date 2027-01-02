import Foundation
import PlumeModels

/// Qualification tier assigned to an unregistered frequent sender.
public enum DiscoveryAiTier: String, CaseIterable, Identifiable, Codable, Sendable {
    case promoteVip = "promote_vip"
    case saveContact = "save_contact"
    case needsReview = "needs_review"
    case automatedNoise = "automated_noise"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .promoteVip: "crown.fill"
        case .saveContact: "person.crop.circle.badge.plus"
        case .needsReview: "questionmark.circle"
        case .automatedNoise: "tray.and.arrow.down"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ContactsDiscoveryAiL10n.string("disc_ai.tier.\(rawValue)", localeCode: localeCode)
    }

    public var isRecommendedForSave: Bool {
        self == .promoteVip || self == .saveContact
    }
}

/// Recommended communication tone for cross-border outreach.
public enum DiscoveryAiTone: String, CaseIterable, Identifiable, Codable, Sendable {
    case formal
    case warm
    case concise

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ContactsDiscoveryAiL10n.string("disc_ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .formal:
            "Formal Executive: respectful salutation, structured framing, and polished closing."
        case .warm:
            "Warm Professional: cordial, collaborative cross-border business warmth."
        case .concise:
            "Concise Direct: crisp bottom-line-up-front phrasing with minimal ceremony."
        }
    }

    public var aiTranslateTone: String {
        switch self {
        case .formal: "formal"
        case .warm: "warm"
        case .concise: "concise"
        }
    }
}

/// AI-qualified verdict for a single unregistered frequent sender candidate.
public struct DiscoveryAiCandidateVerdict: Identifiable, Codable, Equatable, Sendable, Hashable {
    public var id: String
    public var email: String
    public var displayName: String
    public var domain: String
    public var tier: DiscoveryAiTier
    public var inferredLanguage: TranslationTargetLanguage
    public var recommendedTone: DiscoveryAiTone
    public var roleHint: String
    public var rationale: String
    public var confidence: Int

    public init(
        id: String? = nil,
        email: String,
        displayName: String,
        domain: String? = nil,
        tier: DiscoveryAiTier,
        inferredLanguage: TranslationTargetLanguage,
        recommendedTone: DiscoveryAiTone,
        roleHint: String,
        rationale: String,
        confidence: Int
    ) {
        let normEmail = ContactsDirectoryBuilder.normalizeEmail(email)
        self.id = id ?? normEmail
        self.email = normEmail
        self.displayName = ContactsDirectoryBuilder.cleanDisplayName(displayName, email: normEmail)
        if let domain, !domain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.domain = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        } else {
            self.domain = ContactsDiscoveryEngine.extractDomain(from: normEmail)
        }
        self.tier = tier
        self.inferredLanguage = inferredLanguage
        self.recommendedTone = recommendedTone
        self.roleHint = roleHint.trimmingCharacters(in: .whitespacesAndNewlines)
        self.rationale = rationale.trimmingCharacters(in: .whitespacesAndNewlines)
        self.confidence = min(100, max(0, confidence))
    }

    public var effectiveTitle: String {
        displayName.isEmpty ? email : displayName
    }
}

/// Bilingual organization brief for an external or internal domain cluster.
public struct DiscoveryAiDomainBrief: Identifiable, Codable, Equatable, Sendable, Hashable {
    public var id: String
    public var domain: String
    public var orgLabel: String
    public var inferredLanguage: TranslationTargetLanguage
    public var etiquetteHint: String
    public var relationshipSummary: String
    public var recommendedAction: String
    public var memberCount: Int
    public var vipCount: Int

    public init(
        id: String? = nil,
        domain: String,
        orgLabel: String,
        inferredLanguage: TranslationTargetLanguage,
        etiquetteHint: String,
        relationshipSummary: String,
        recommendedAction: String,
        memberCount: Int,
        vipCount: Int
    ) {
        let normDomain = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.id = id ?? normDomain
        self.domain = normDomain
        self.orgLabel = orgLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        self.inferredLanguage = inferredLanguage
        self.etiquetteHint = etiquetteHint.trimmingCharacters(in: .whitespacesAndNewlines)
        self.relationshipSummary = relationshipSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        self.recommendedAction = recommendedAction.trimmingCharacters(in: .whitespacesAndNewlines)
        self.memberCount = max(1, memberCount)
        self.vipCount = max(0, vipCount)
    }
}

/// Scenario intent for the Warm-Intro & Reconnect Bilingual Composer.
public enum DiscoveryAiWarmIntroIntent: String, CaseIterable, Identifiable, Codable, Sendable {
    case warmCheckIn = "warm_check_in"
    case relationshipIntro = "relationship_intro"
    case vendorSync = "vendor_sync"
    case executiveBriefing = "executive_briefing"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .warmCheckIn: "hand.wave.fill"
        case .relationshipIntro: "person.2.wave.2.fill"
        case .vendorSync: "building.2.fill"
        case .executiveBriefing: "crown.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ContactsDiscoveryAiL10n.string("disc_ai.intent.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .warmCheckIn:
            "Warm Check-In: reconnect naturally based on ongoing thread cadence and propose a light next sync."
        case .relationshipIntro:
            "Relationship Intro: establish a clear cross-border introduction, role context, and mutual next step."
        case .vendorSync:
            "Vendor & Partner Sync: coordinate deliverables, schedule alignment, and SLA expectations concisely."
        case .executiveBriefing:
            "Executive Briefing: bottom-line-up-front summary for senior counterparts with clear decision asks."
        }
    }
}

/// Fact-guard validation summary ensuring zero hallucinated emails/domains and preserved user tokens.
public struct DiscoveryAiFactCheck: Codable, Equatable, Sendable, Hashable {
    public var validEmailCount: Int
    public var validDomainCount: Int
    public var droppedHallucinatedEmails: [String]
    public var droppedHallucinatedDomains: [String]
    public var preservedTokens: [String]
    public var missingTokens: [String]
    public var isClean: Bool

    public init(
        validEmailCount: Int = 0,
        validDomainCount: Int = 0,
        droppedHallucinatedEmails: [String] = [],
        droppedHallucinatedDomains: [String] = [],
        preservedTokens: [String] = [],
        missingTokens: [String] = [],
        isClean: Bool = true
    ) {
        self.validEmailCount = max(0, validEmailCount)
        self.validDomainCount = max(0, validDomainCount)
        self.droppedHallucinatedEmails = droppedHallucinatedEmails
        self.droppedHallucinatedDomains = droppedHallucinatedDomains
        self.preservedTokens = preservedTokens
        self.missingTokens = missingTokens
        self.isClean = isClean
    }
}

/// Generated cross-language warm-intro draft paired with back-translation verification.
public struct DiscoveryAiWarmIntroDraft: Codable, Equatable, Sendable {
    public var recipientEmail: String
    public var recipientName: String
    public var targetLanguage: TranslationTargetLanguage
    public var intent: DiscoveryAiWarmIntroIntent
    public var subject: String
    public var body: String
    public var backTranslatedSubject: String
    public var backTranslatedBody: String
    public var tone: DiscoveryAiTone
    public var etiquetteNote: String
    public var factCheck: DiscoveryAiFactCheck
    public var generatedAt: Int64
    public var isDemo: Bool
    public var isHeuristic: Bool
    public var fromCache: Bool

    public init(
        recipientEmail: String,
        recipientName: String,
        targetLanguage: TranslationTargetLanguage,
        intent: DiscoveryAiWarmIntroIntent = .warmCheckIn,
        subject: String,
        body: String,
        backTranslatedSubject: String,
        backTranslatedBody: String,
        tone: DiscoveryAiTone,
        etiquetteNote: String = "",
        factCheck: DiscoveryAiFactCheck = DiscoveryAiFactCheck(),
        generatedAt: Int64 = Int64(Date().timeIntervalSince1970),
        isDemo: Bool = false,
        isHeuristic: Bool = false,
        fromCache: Bool = false
    ) {
        self.recipientEmail = ContactsDirectoryBuilder.normalizeEmail(recipientEmail)
        self.recipientName = recipientName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.targetLanguage = targetLanguage
        self.intent = intent
        self.subject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        self.body = body.trimmingCharacters(in: .whitespacesAndNewlines)
        self.backTranslatedSubject = backTranslatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        self.backTranslatedBody = backTranslatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        self.tone = tone
        self.etiquetteNote = etiquetteNote.trimmingCharacters(in: .whitespacesAndNewlines)
        self.factCheck = factCheck
        self.generatedAt = generatedAt
        self.isDemo = isDemo
        self.isHeuristic = isHeuristic
        self.fromCache = fromCache
    }
}

/// Complete bilingual qualification report for Discovery candidates and Domain clusters.
public struct ContactsDiscoveryAiReport: Codable, Equatable, Sendable {
    public var executiveSummary: String
    public var verdicts: [DiscoveryAiCandidateVerdict]
    public var domainBriefs: [DiscoveryAiDomainBrief]
    public var factCheck: DiscoveryAiFactCheck
    public var outputLanguage: TranslationTargetLanguage
    public var generatedAt: Int64
    public var isDemo: Bool
    public var isHeuristic: Bool
    public var fromCache: Bool

    public init(
        executiveSummary: String,
        verdicts: [DiscoveryAiCandidateVerdict],
        domainBriefs: [DiscoveryAiDomainBrief],
        factCheck: DiscoveryAiFactCheck = DiscoveryAiFactCheck(),
        outputLanguage: TranslationTargetLanguage,
        generatedAt: Int64 = Int64(Date().timeIntervalSince1970),
        isDemo: Bool = false,
        isHeuristic: Bool = false,
        fromCache: Bool = false
    ) {
        self.executiveSummary = executiveSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        self.verdicts = verdicts
        self.domainBriefs = domainBriefs
        self.factCheck = factCheck
        self.outputLanguage = outputLanguage
        self.generatedAt = generatedAt
        self.isDemo = isDemo
        self.isHeuristic = isHeuristic
        self.fromCache = fromCache
    }

    public var vipRecommendedVerdicts: [DiscoveryAiCandidateVerdict] {
        verdicts.filter { $0.tier == .promoteVip }
    }

    public var saveRecommendedVerdicts: [DiscoveryAiCandidateVerdict] {
        verdicts.filter { $0.tier == .saveContact }
    }

    public var noiseVerdicts: [DiscoveryAiCandidateVerdict] {
        verdicts.filter { $0.tier == .automatedNoise }
    }

    public var recommendedSaveVerdicts: [DiscoveryAiCandidateVerdict] {
        verdicts.filter { $0.tier.isRecommendedForSave }
    }
}

/// Tabs inside the 780x580 Qualifier & Warm-Intro Studio sheet.
public enum DiscoveryAiStudioTab: String, CaseIterable, Identifiable, Sendable {
    case candidates
    case domains
    case warmIntro = "warm_intro"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .candidates: "person.badge.shield.checkmark"
        case .domains: "building.2.crop.circle"
        case .warmIntro: "globe.badge.chevron.backward"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ContactsDiscoveryAiL10n.string("disc_ai.studio.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// Filter options for the Candidates Qualifier list.
public enum DiscoveryAiCandidateFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case vip
    case save
    case noise

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ContactsDiscoveryAiL10n.string("disc_ai.filter.\(rawValue)", localeCode: localeCode)
    }
}

/// Cache envelope with schema version and timestamp for 6-hour SQLite KV TTL.
public struct DiscoveryAiCacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    public var version: Int
    public var cachedAtTs: Int64
    public var payload: Payload

    public init(version: Int, cachedAtTs: Int64, payload: Payload) {
        self.version = version
        self.cachedAtTs = cachedAtTs
        self.payload = payload
    }
}
