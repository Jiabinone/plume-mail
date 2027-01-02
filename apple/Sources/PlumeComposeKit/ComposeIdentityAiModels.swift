import Foundation
import PlumeModels

// MARK: - Risk & Finding Models

public enum ComposeAudienceRiskLevel: String, Codable, Sendable, CaseIterable {
    case safe
    case caution
    case highRisk = "high_risk"

    public func localizedLabel(localeCode: String) -> String {
        ComposeIdentityAiL10n.string("identity_ai.risk.\(rawValue)", localeCode: localeCode)
    }
}

public enum ComposeAudienceFindingKind: String, Codable, Sendable, CaseIterable {
    case identityAccountMismatch = "identity_account_mismatch"
    case mixedInternalExternalAudience = "mixed_internal_external_audience"
    case internalJargonLeak = "internal_jargon_leak"
    case sensitivePricingOrMarginMention = "sensitive_pricing_or_margin_mention"
    case personaLanguageMismatch = "persona_language_mismatch"
    case bccOrExternalDomainExposure = "bcc_or_external_domain_exposure"

    public var systemImage: String {
        switch self {
        case .identityAccountMismatch: "person.crop.circle.badge.exclamationmark"
        case .mixedInternalExternalAudience: "building.2.crop.circle"
        case .internalJargonLeak: "eye.trianglebadge.exclamationmark"
        case .sensitivePricingOrMarginMention: "dollarsign.arrow.circlepath"
        case .personaLanguageMismatch: "character.bubble"
        case .bccOrExternalDomainExposure: "envelope.badge.shield.half.filled"
        }
    }
}

public struct ComposeAudienceFinding: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let severity: ComposeAudienceRiskLevel
    public let kind: ComposeAudienceFindingKind
    public let titleZh: String
    public let titleEn: String
    public let detailZh: String
    public let detailEn: String
    public let excerpt: String?
    public let suggestedActionTitleZh: String
    public let suggestedActionTitleEn: String

    public init(
        id: String,
        severity: ComposeAudienceRiskLevel,
        kind: ComposeAudienceFindingKind,
        titleZh: String,
        titleEn: String,
        detailZh: String,
        detailEn: String,
        excerpt: String? = nil,
        suggestedActionTitleZh: String,
        suggestedActionTitleEn: String
    ) {
        self.id = id
        self.severity = severity
        self.kind = kind
        self.titleZh = titleZh
        self.titleEn = titleEn
        self.detailZh = detailZh
        self.detailEn = detailEn
        self.excerpt = excerpt
        self.suggestedActionTitleZh = suggestedActionTitleZh
        self.suggestedActionTitleEn = suggestedActionTitleEn
    }

    public func localizedTitle(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? titleZh : titleEn
    }

    public func localizedDetail(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? detailZh : detailEn
    }

    public func localizedSuggestedAction(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? suggestedActionTitleZh : suggestedActionTitleEn
    }
}

public struct ComposeAudienceAuditReport: Codable, Sendable, Equatable {
    public let safetyScore: Int
    public let riskLevel: ComposeAudienceRiskLevel
    public let detectedDraftLanguage: String
    public let recommendedRecipientLanguage: String
    public let externalDomainCount: Int
    public let internalDomain: String?
    public let externalDomains: [String]
    public let internalRecipients: [String]
    public let externalRecipients: [String]
    public let recommendedSwitchAccount: IdentitySwitchRecommendation?
    public let findings: [ComposeAudienceFinding]
    public let executiveSummaryZh: String
    public let executiveSummaryEn: String
    public let isDemoFallback: Bool

    public init(
        safetyScore: Int,
        riskLevel: ComposeAudienceRiskLevel,
        detectedDraftLanguage: String,
        recommendedRecipientLanguage: String,
        externalDomainCount: Int,
        internalDomain: String? = nil,
        externalDomains: [String] = [],
        internalRecipients: [String] = [],
        externalRecipients: [String] = [],
        recommendedSwitchAccount: IdentitySwitchRecommendation? = nil,
        findings: [ComposeAudienceFinding],
        executiveSummaryZh: String,
        executiveSummaryEn: String,
        isDemoFallback: Bool = false
    ) {
        self.safetyScore = max(0, min(100, safetyScore))
        self.riskLevel = riskLevel
        self.detectedDraftLanguage = detectedDraftLanguage
        self.recommendedRecipientLanguage = recommendedRecipientLanguage
        self.externalDomainCount = externalDomainCount
        self.internalDomain = internalDomain
        self.externalDomains = externalDomains
        self.internalRecipients = internalRecipients
        self.externalRecipients = externalRecipients
        self.recommendedSwitchAccount = recommendedSwitchAccount
        self.findings = findings
        self.executiveSummaryZh = executiveSummaryZh
        self.executiveSummaryEn = executiveSummaryEn
        self.isDemoFallback = isDemoFallback
    }

    public func localizedSummary(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? executiveSummaryZh : executiveSummaryEn
    }
}

// MARK: - Rewrite & Fact Guard Models

public enum ComposeIdentityRewriteTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case diplomaticExecutive = "diplomatic_executive"
    case concisePartner = "concise_partner"
    case formalCompliance = "formal_compliance"

    public var id: String { rawValue }

    public var toneDirective: String {
        switch self {
        case .diplomaticExecutive: "formal"
        case .concisePartner: "natural"
        case .formalCompliance: "formal"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeIdentityAiL10n.string("identity_ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptGuidance: String {
        switch self {
        case .diplomaticExecutive:
            "Diplomatic executive register: clear, warm, partner-appropriate wording that strips internal remarks and margin/cost chatter without sounding defensive."
        case .concisePartner:
            "Concise partner-facing update: crisp, direct external action items with zero internal team slang or confidential caveats."
        case .formalCompliance:
            "Formal compliance-safe business register: neutral, auditable external prose suitable for legal, procurement, or cross-organization review."
        }
    }
}

public struct ComposeIdentityAiFactGuardReport: Codable, Sendable, Equatable {
    public let preservedCount: Int
    public let totalCount: Int
    public let missingTokens: [String]
    public let externalDomainsPreserved: Bool
    public let isClean: Bool

    public init(
        preservedCount: Int,
        totalCount: Int,
        missingTokens: [String],
        externalDomainsPreserved: Bool = true,
        isClean: Bool? = nil
    ) {
        let clampedPreserved = max(0, preservedCount)
        let computedTotal = max(clampedPreserved + missingTokens.count, totalCount)
        self.preservedCount = clampedPreserved
        self.totalCount = computedTotal
        self.missingTokens = missingTokens
        self.externalDomainsPreserved = externalDomainsPreserved
        self.isClean = isClean ?? (missingTokens.isEmpty && externalDomainsPreserved)
    }
}

public struct ComposeAudienceRewriteResult: Codable, Sendable, Equatable {
    public let targetLanguage: TranslationTargetLanguage
    public let tone: ComposeIdentityRewriteTone
    public var sanitizedBody: String
    public var backTranslation: String
    public let removedLeakHighlights: [String]
    public let bilingualSummaryZh: String
    public let bilingualSummaryEn: String
    public var factGuard: ComposeIdentityAiFactGuardReport
    public let reasoningSummary: String
    public let glossaryAppliedCount: Int
    public let usedLiveAi: Bool
    public var fromCache: Bool
    public let isDemoFallback: Bool

    public init(
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeIdentityRewriteTone,
        sanitizedBody: String,
        backTranslation: String,
        removedLeakHighlights: [String],
        bilingualSummaryZh: String,
        bilingualSummaryEn: String,
        factGuard: ComposeIdentityAiFactGuardReport,
        reasoningSummary: String,
        glossaryAppliedCount: Int = 0,
        usedLiveAi: Bool,
        fromCache: Bool = false,
        isDemoFallback: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.sanitizedBody = sanitizedBody
        self.backTranslation = backTranslation
        self.removedLeakHighlights = removedLeakHighlights
        self.bilingualSummaryZh = bilingualSummaryZh
        self.bilingualSummaryEn = bilingualSummaryEn
        self.factGuard = factGuard
        self.reasoningSummary = reasoningSummary
        self.glossaryAppliedCount = glossaryAppliedCount
        self.usedLiveAi = usedLiveAi
        self.fromCache = fromCache
        self.isDemoFallback = isDemoFallback
    }

    public func localizedSummary(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? bilingualSummaryZh : bilingualSummaryEn
    }
}

// MARK: - Disclosure Notice Models

public enum ComposeDisclosureNoticeStyle: String, Codable, Sendable, CaseIterable, Identifiable {
    case conciseRouting = "concise_routing"
    case formalExternalBoundary = "formal_external_boundary"
    case confidentialPartner = "confidential_partner"

    public var id: String { rawValue }

    public var toneDirective: String {
        switch self {
        case .conciseRouting: "natural"
        case .formalExternalBoundary: "formal"
        case .confidentialPartner: "formal"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeIdentityAiL10n.string("identity_ai.notice_style.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeIdentityAiL10n.string("identity_ai.notice_style.\(rawValue).subtitle", localeCode: localeCode)
    }

    public var promptGuidance: String {
        switch self {
        case .conciseRouting:
            "Write a short, friendly 1-2 line bilingual routing header noting which external partner domains are included on the thread."
        case .formalExternalBoundary:
            "Write a clear bilingual external-audience disclosure noting that external participants are copied and internal-only details should be kept in a separate thread."
        case .confidentialPartner:
            "Write a polite bilingual NDA/confidentiality partner header noting that shared materials are intended strictly for the listed organizations."
        }
    }
}

public struct ComposeDisclosureNoticeDraft: Codable, Sendable, Equatable {
    public let style: ComposeDisclosureNoticeStyle
    public let noticeTargetLanguage: TranslationTargetLanguage
    public var noticeBilingualText: String
    public var backTranslation: String
    public let usedLiveAi: Bool
    public var fromCache: Bool
    public let isDemoFallback: Bool

    public init(
        style: ComposeDisclosureNoticeStyle,
        noticeTargetLanguage: TranslationTargetLanguage,
        noticeBilingualText: String,
        backTranslation: String,
        usedLiveAi: Bool,
        fromCache: Bool = false,
        isDemoFallback: Bool = false
    ) {
        self.style = style
        self.noticeTargetLanguage = noticeTargetLanguage
        self.noticeBilingualText = noticeBilingualText
        self.backTranslation = backTranslation
        self.usedLiveAi = usedLiveAi
        self.fromCache = fromCache
        self.isDemoFallback = isDemoFallback
    }
}

// MARK: - Cache Envelopes (6-hour TTL)

public struct ComposeIdentityRewriteCacheEnvelope: Codable, Sendable {
    public static let ttlSeconds: TimeInterval = 6 * 60 * 60
    public let savedAt: Date
    public let result: ComposeAudienceRewriteResult

    public init(savedAt: Date = Date(), result: ComposeAudienceRewriteResult) {
        self.savedAt = savedAt
        self.result = result
    }

    public func isExpired(now: Date = Date()) -> Bool {
        now.timeIntervalSince(savedAt) > Self.ttlSeconds
    }
}

public struct ComposeIdentityNoticeCacheEnvelope: Codable, Sendable {
    public static let ttlSeconds: TimeInterval = 6 * 60 * 60
    public let savedAt: Date
    public let draft: ComposeDisclosureNoticeDraft

    public init(savedAt: Date = Date(), draft: ComposeDisclosureNoticeDraft) {
        self.savedAt = savedAt
        self.draft = draft
    }

    public func isExpired(now: Date = Date()) -> Bool {
        now.timeIntervalSince(savedAt) > Self.ttlSeconds
    }
}
