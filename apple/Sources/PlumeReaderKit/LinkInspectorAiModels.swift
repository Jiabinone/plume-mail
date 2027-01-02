import Foundation
import PlumeModels

/// Clearance verdict for an outbound email link or overall message link audit.
public enum LinkClearanceVerdict: String, CaseIterable, Codable, Equatable, Hashable, Identifiable, Sendable {
    case safe
    case verifyFirst = "verify_first"
    case suspicious
    case doNotClick = "do_not_click"

    public var id: String { rawValue }

    public var severityRank: Int {
        switch self {
        case .safe: 0
        case .verifyFirst: 1
        case .suspicious: 2
        case .doNotClick: 3
        }
    }

    public var l10nKey: String {
        "link_ai.verdict.\(rawValue)"
    }

    public var detailL10nKey: String {
        "link_ai.verdict_detail.\(rawValue)"
    }

    public var systemImage: String {
        switch self {
        case .safe: "checkmark.shield.fill"
        case .verifyFirst: "questionmark.shield.fill"
        case .suspicious: "exclamationmark.shield.fill"
        case .doNotClick: "xmark.shield.fill"
        }
    }

    public var shouldDefangByDefault: Bool {
        self == .suspicious || self == .doNotClick
    }

    public func localizedTitle(localeCode: String) -> String {
        LinkInspectorAiL10n.string(l10nKey, localeCode: localeCode)
    }

    public func localizedDetail(localeCode: String) -> String {
        LinkInspectorAiL10n.string(detailL10nKey, localeCode: localeCode)
    }
}

/// Privacy / PII / tracking exposure category found in an outbound link's query parameters.
public enum LinkPiiExposureKind: String, CaseIterable, Codable, Equatable, Hashable, Identifiable, Sendable {
    case emailHashOrLiteral = "email_hash_or_literal"
    case campaignTracker = "campaign_tracker"
    case sessionOrAuthToken = "session_or_auth_token"
    case nestedRedirect = "nested_redirect"
    case userIdentifier = "user_identifier"

    public var id: String { rawValue }

    public var l10nKey: String {
        "link_ai.pii.\(rawValue)"
    }

    public var systemImage: String {
        switch self {
        case .emailHashOrLiteral: "envelope.badge.shield.half.filled"
        case .campaignTracker: "tag.fill"
        case .sessionOrAuthToken: "key.fill"
        case .nestedRedirect: "arrow.triangle.branch"
        case .userIdentifier: "person.text.rectangle"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        LinkInspectorAiL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Decoded query parameter privacy or redirect finding (with sensitive values masked).
public struct LinkQueryParamFinding: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let paramName: String
    public let maskedValuePreview: String
    public let exposureKind: LinkPiiExposureKind
    public let nestedTargetHost: String?
    public let explanation: String

    public init(
        id: String? = nil,
        paramName: String,
        maskedValuePreview: String,
        exposureKind: LinkPiiExposureKind,
        nestedTargetHost: String? = nil,
        explanation: String
    ) {
        self.id = id ?? "\(paramName)-\(exposureKind.rawValue)-\(maskedValuePreview.prefix(16))"
        self.paramName = paramName
        self.maskedValuePreview = maskedValuePreview
        self.exposureKind = exposureKind
        self.nestedTargetHost = nestedTargetHost
        self.explanation = explanation
    }
}

/// Zero-network local forensic evidence extracted for a single `InspectedOutboundLink`.
public struct LinkLocalForensicSignal: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let linkId: String
    public let anchorText: String
    public let rawUrl: String
    public let cleanUrl: String
    public let defangedUrl: String
    public let targetHost: String
    public let displayHost: String?
    public let senderDomain: String?
    public let senderDomainMismatch: Bool
    public let nestedRedirectUrls: [String]
    public let nestedRedirectHosts: [String]
    public let paramFindings: [LinkQueryParamFinding]
    public let exposureKinds: [LinkPiiExposureKind]
    public let sensitiveActionPaths: [String]
    public let isPunycode: Bool
    public let isShortener: Bool
    public let isInsecureHttp: Bool
    public let hasMismatchedDisplayHost: Bool
    public let baselineVerdict: LinkClearanceVerdict
    public let occurrenceCount: Int

    public init(
        linkId: String,
        anchorText: String,
        rawUrl: String,
        cleanUrl: String,
        defangedUrl: String,
        targetHost: String,
        displayHost: String? = nil,
        senderDomain: String? = nil,
        senderDomainMismatch: Bool = false,
        nestedRedirectUrls: [String] = [],
        nestedRedirectHosts: [String] = [],
        paramFindings: [LinkQueryParamFinding] = [],
        exposureKinds: [LinkPiiExposureKind] = [],
        sensitiveActionPaths: [String] = [],
        isPunycode: Bool = false,
        isShortener: Bool = false,
        isInsecureHttp: Bool = false,
        hasMismatchedDisplayHost: Bool = false,
        baselineVerdict: LinkClearanceVerdict,
        occurrenceCount: Int = 1
    ) {
        self.id = linkId
        self.linkId = linkId
        self.anchorText = anchorText
        self.rawUrl = rawUrl
        self.cleanUrl = cleanUrl
        self.defangedUrl = defangedUrl
        self.targetHost = targetHost
        self.displayHost = displayHost
        self.senderDomain = senderDomain
        self.senderDomainMismatch = senderDomainMismatch
        self.nestedRedirectUrls = nestedRedirectUrls
        self.nestedRedirectHosts = nestedRedirectHosts
        self.paramFindings = paramFindings
        self.exposureKinds = exposureKinds
        self.sensitiveActionPaths = sensitiveActionPaths
        self.isPunycode = isPunycode
        self.isShortener = isShortener
        self.isInsecureHttp = isInsecureHttp
        self.hasMismatchedDisplayHost = hasMismatchedDisplayHost
        self.baselineVerdict = baselineVerdict
        self.occurrenceCount = occurrenceCount
    }
}

/// Bilingual semantic destination & privacy audit for a single outbound link.
public struct LinkAiItemAudit: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let linkId: String
    public let anchorText: String
    public let targetHost: String
    public let displayHost: String?
    public let cleanUrl: String
    public let defangedUrl: String
    public let verdict: LinkClearanceVerdict
    public let destinationIntentSummary: String
    public let bilingualCounterpartIntent: String?
    public let anchorTargetAlignmentNote: String
    public let paramPrivacyExplanation: String
    public let safeAlternativeAction: String
    public let exposureKinds: [LinkPiiExposureKind]
    public let paramFindings: [LinkQueryParamFinding]
    public let sensitiveActionPaths: [String]
    public let nestedRedirectHosts: [String]
    public let senderDomainMismatch: Bool
    public let hasMismatchedDisplayHost: Bool
    public let isPunycode: Bool
    public let isShortener: Bool
    public let isInsecureHttp: Bool
    public let occurrenceCount: Int

    public init(
        linkId: String,
        anchorText: String,
        targetHost: String,
        displayHost: String? = nil,
        cleanUrl: String,
        defangedUrl: String,
        verdict: LinkClearanceVerdict,
        destinationIntentSummary: String,
        bilingualCounterpartIntent: String? = nil,
        anchorTargetAlignmentNote: String,
        paramPrivacyExplanation: String,
        safeAlternativeAction: String,
        exposureKinds: [LinkPiiExposureKind] = [],
        paramFindings: [LinkQueryParamFinding] = [],
        sensitiveActionPaths: [String] = [],
        nestedRedirectHosts: [String] = [],
        senderDomainMismatch: Bool = false,
        hasMismatchedDisplayHost: Bool = false,
        isPunycode: Bool = false,
        isShortener: Bool = false,
        isInsecureHttp: Bool = false,
        occurrenceCount: Int = 1
    ) {
        self.id = linkId
        self.linkId = linkId
        self.anchorText = anchorText
        self.targetHost = targetHost
        self.displayHost = displayHost
        self.cleanUrl = cleanUrl
        self.defangedUrl = defangedUrl
        self.verdict = verdict
        self.destinationIntentSummary = destinationIntentSummary
        self.bilingualCounterpartIntent = bilingualCounterpartIntent
        self.anchorTargetAlignmentNote = anchorTargetAlignmentNote
        self.paramPrivacyExplanation = paramPrivacyExplanation
        self.safeAlternativeAction = safeAlternativeAction
        self.exposureKinds = exposureKinds
        self.paramFindings = paramFindings
        self.sensitiveActionPaths = sensitiveActionPaths
        self.nestedRedirectHosts = nestedRedirectHosts
        self.senderDomainMismatch = senderDomainMismatch
        self.hasMismatchedDisplayHost = hasMismatchedDisplayHost
        self.isPunycode = isPunycode
        self.isShortener = isShortener
        self.isInsecureHttp = isInsecureHttp
        self.occurrenceCount = occurrenceCount
    }
}

/// Complete bilingual forensic report for all prioritized outbound links in an email.
public struct LinkAuditBilingualReport: Codable, Equatable, Sendable {
    public let overallVerdict: LinkClearanceVerdict
    public let headline: String
    public let executiveSummary: String
    public let bilingualCounterpartSummary: String?
    public let bilingualCounterpartLanguageCode: String?
    public let topRedFlag: String?
    public let privacyExposureCount: Int
    public let riskyLinkCount: Int
    public let totalAuditedCount: Int
    public let detectedSenderLanguageCode: String
    public let items: [LinkAiItemAudit]
    public let targetLanguage: TranslationTargetLanguage
    public var isFromCache: Bool
    public let isDemoFallback: Bool
    public let isHeuristicFallback: Bool
    public let generatedAtTs: Int64

    public init(
        overallVerdict: LinkClearanceVerdict,
        headline: String,
        executiveSummary: String,
        bilingualCounterpartSummary: String? = nil,
        bilingualCounterpartLanguageCode: String? = nil,
        topRedFlag: String? = nil,
        privacyExposureCount: Int,
        riskyLinkCount: Int,
        totalAuditedCount: Int,
        detectedSenderLanguageCode: String,
        items: [LinkAiItemAudit],
        targetLanguage: TranslationTargetLanguage,
        isFromCache: Bool = false,
        isDemoFallback: Bool = false,
        isHeuristicFallback: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.overallVerdict = overallVerdict
        self.headline = headline
        self.executiveSummary = executiveSummary
        self.bilingualCounterpartSummary = bilingualCounterpartSummary
        self.bilingualCounterpartLanguageCode = bilingualCounterpartLanguageCode
        self.topRedFlag = topRedFlag
        self.privacyExposureCount = privacyExposureCount
        self.riskyLinkCount = riskyLinkCount
        self.totalAuditedCount = totalAuditedCount
        self.detectedSenderLanguageCode = detectedSenderLanguageCode
        self.items = items
        self.targetLanguage = targetLanguage
        self.isFromCache = isFromCache
        self.isDemoFallback = isDemoFallback
        self.isHeuristicFallback = isHeuristicFallback
        self.generatedAtTs = generatedAtTs
    }
}

/// Tone preset for drafting an out-of-band link verification reply to the sender.
public enum LinkVerificationReplyTone: String, CaseIterable, Codable, Equatable, Hashable, Identifiable, Sendable {
    case politeVendorCheck = "polite_vendor_check"
    case securityEscalation = "security_escalation"
    case conciseConfirm = "concise_confirm"

    public var id: String { rawValue }

    public var l10nKey: String {
        "link_ai.tone.\(rawValue)"
    }

    public var systemImage: String {
        switch self {
        case .politeVendorCheck: "checkmark.bubble"
        case .securityEscalation: "exclamationmark.shield"
        case .conciseConfirm: "bolt.horizontal.circle"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        LinkInspectorAiL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Verification invariant checks ensuring no clickable malicious URLs leak into replies
/// and domain/reference/amount/glossary facts stay intact.
public struct LinkFactGuardReport: Codable, Equatable, Sendable {
    public let passed: Bool
    public let preservedTokens: [String]
    public let missingTokens: [String]
    public let unredactedUrlsFound: [String]
    public let glossaryVerifiedCount: Int
    public let currencyShifts: [String]

    public init(
        passed: Bool,
        preservedTokens: [String] = [],
        missingTokens: [String] = [],
        unredactedUrlsFound: [String] = [],
        glossaryVerifiedCount: Int = 0,
        currencyShifts: [String] = []
    ) {
        self.passed = passed
        self.preservedTokens = preservedTokens
        self.missingTokens = missingTokens
        self.unredactedUrlsFound = unredactedUrlsFound
        self.glossaryVerifiedCount = glossaryVerifiedCount
        self.currencyShifts = currencyShifts
    }
}

/// Out-of-band sender verification email draft with back-translation and Fact Guard audit.
public struct LinkVerificationDraftResult: Codable, Equatable, Sendable {
    public let subject: String
    public let body: String
    public var backTranslation: String
    public let targetLanguage: TranslationTargetLanguage
    public let tone: LinkVerificationReplyTone
    public let factGuard: LinkFactGuardReport
    public let isDemoFallback: Bool

    public init(
        subject: String,
        body: String,
        backTranslation: String,
        targetLanguage: TranslationTargetLanguage,
        tone: LinkVerificationReplyTone,
        factGuard: LinkFactGuardReport,
        isDemoFallback: Bool = false
    ) {
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.factGuard = factGuard
        self.isDemoFallback = isDemoFallback
    }
}

/// SQLite KV cache envelope (`link_audit_ai_v1:<fnv1a64>`, 6-hour TTL).
public struct LinkInspectorAiCacheEnvelope: Codable, Equatable, Sendable {
    public static let defaultTtlSeconds: Int64 = 21_600

    public let version: Int
    public let createdAtTs: Int64
    public let ttlSeconds: Int64
    public let report: LinkAuditBilingualReport

    public init(
        version: Int = 1,
        createdAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        ttlSeconds: Int64 = LinkInspectorAiCacheEnvelope.defaultTtlSeconds,
        report: LinkAuditBilingualReport
    ) {
        self.version = version
        self.createdAtTs = createdAtTs
        self.ttlSeconds = ttlSeconds
        self.report = report
    }

    public func isValid(nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> Bool {
        version == 1 && (nowTs - createdAtTs) <= ttlSeconds
    }
}
