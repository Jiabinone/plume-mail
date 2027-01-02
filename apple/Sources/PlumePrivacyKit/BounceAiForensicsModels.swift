import Foundation
import PlumeModels

/// Explanation perspective in the AI Bounce/NDR Forensic Decoder.
public enum BounceAiAudience: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case plainLanguageUser = "plain_language_user"
    case mailAdminDns = "mail_admin_dns"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .plainLanguageUser: "person.text.rectangle"
        case .mailAdminDns: "server.rack"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        BounceAiForensicsL10n.string("bounce_ai.audience.\(rawValue)", localeCode: localeCode)
    }
}

/// Root-cause owner classified by the AI Bounce/NDR Forensics engine.
public enum BounceAiRootCauseOwner: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case recipientInvalid = "recipient_invalid"
    case recipientQuota = "recipient_quota"
    case senderAuthDmarc = "sender_auth_dmarc"
    case senderReputationBlocklist = "sender_reputation_blocklist"
    case messageSizeOrAttachment = "message_size_or_attachment"
    case transientGreylistServer = "transient_greylist_server"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .recipientInvalid: "person.crop.circle.badge.xmark"
        case .recipientQuota: "externaldrive.badge.exclamationmark"
        case .senderAuthDmarc: "checkmark.shield.fill"
        case .senderReputationBlocklist: "network.slash"
        case .messageSizeOrAttachment: "doc.zipper"
        case .transientGreylistServer: "clock.arrow.2.circlepath"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        BounceAiForensicsL10n.string("bounce_ai.owner.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> BounceAiRootCauseOwner {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        if let exact = BounceAiRootCauseOwner(rawValue: norm) {
            return exact
        }
        if norm.contains("dmarc") || norm.contains("spf") || norm.contains("dkim") || norm.contains("auth") {
            return .senderAuthDmarc
        }
        if norm.contains("blocklist") || norm.contains("blacklist") || norm.contains("reputation") || norm.contains("spam") {
            return .senderReputationBlocklist
        }
        if norm.contains("size") || norm.contains("attachment") || norm.contains("5.3.4") {
            return .messageSizeOrAttachment
        }
        if norm.contains("quota") || norm.contains("full") || norm.contains("5.2.2") {
            return .recipientQuota
        }
        if norm.contains("greylist") || norm.contains("transient") || norm.contains("delay") || norm.contains("4.") {
            return .transientGreylistServer
        }
        return .recipientInvalid
    }
}

/// Actionable retryability verdict for a bounced message.
public enum BounceAiRetryVerdict: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case doNotRetrySuppress = "do_not_retry_suppress"
    case retryAfterDelay = "retry_after_delay"
    case fixDnsThenRetry = "fix_dns_then_retry"
    case verifyAddressAndResend = "verify_address_and_resend"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .doNotRetrySuppress: "hand.raised.fill"
        case .retryAfterDelay: "clock.badge.checkmark"
        case .fixDnsThenRetry: "wrench.and.screwdriver.fill"
        case .verifyAddressAndResend: "envelope.badge.person.crop"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        BounceAiForensicsL10n.string("bounce_ai.verdict.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> BounceAiRetryVerdict {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        if let exact = BounceAiRetryVerdict(rawValue: norm) {
            return exact
        }
        if norm.contains("dns") || norm.contains("dmarc") || norm.contains("spf") {
            return .fixDnsThenRetry
        }
        if norm.contains("delay") || norm.contains("wait") || norm.contains("later") {
            return .retryAfterDelay
        }
        if norm.contains("verify") || norm.contains("address") || norm.contains("typo") || norm.contains("size") {
            return .verifyAddressAndResend
        }
        return .doNotRetrySuppress
    }
}

/// Cross-language recovery outreach & IT escalation modes in `BounceAiOutreachSheetView`.
public enum BounceAiOutreachIntent: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case recipientVerifyAlternate = "recipient_verify_alternate"
    case postmasterDnsEscalation = "postmaster_dns_escalation"
    case resendReducedSize = "resend_reduced_size"
    case internalOpsIncidentSummary = "internal_ops_incident_summary"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .recipientVerifyAlternate: "person.2.wave.2"
        case .postmasterDnsEscalation: "server.rack"
        case .resendReducedSize: "link.badge.plus"
        case .internalOpsIncidentSummary: "doc.text.magnifyingglass"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        BounceAiForensicsL10n.string("bounce_ai.intent.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        BounceAiForensicsL10n.string("bounce_ai.intent.\(rawValue).desc", localeCode: localeCode)
    }

    public static func defaultIntent(for kind: BounceFailureKind, diagnosticReason: String) -> BounceAiOutreachIntent {
        let lower = diagnosticReason.lowercased()
        if lower.contains("size") || lower.contains("5.3.4") || lower.contains("attachment") || lower.contains("过大") {
            return .resendReducedSize
        }
        switch kind {
        case .policyBlock:
            return .postmasterDnsEscalation
        case .mailboxFull:
            return .resendReducedSize
        case .hardBounce:
            return .recipientVerifyAlternate
        case .softBounce, .unknown:
            return .internalOpsIncidentSummary
        }
    }

    public static func parse(_ raw: String?) -> BounceAiOutreachIntent {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        if let exact = BounceAiOutreachIntent(rawValue: norm) {
            return exact
        }
        if norm.contains("postmaster") || norm.contains("dns") || norm.contains("dmarc") {
            return .postmasterDnsEscalation
        }
        if norm.contains("size") || norm.contains("link") || norm.contains("quota") || norm.contains("resend") {
            return .resendReducedSize
        }
        if norm.contains("ops") || norm.contains("incident") || norm.contains("internal") {
            return .internalOpsIncidentSummary
        }
        return .recipientVerifyAlternate
    }
}

/// Ranked remediation checklist step with optional copyable DNS lookup command or typo fix.
public struct BounceAiRecoveryStep: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let detail: String
    public let commandOrSnippet: String?

    public init(
        id: String = UUID().uuidString,
        title: String,
        detail: String,
        commandOrSnippet: String? = nil
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.commandOrSnippet = commandOrSnippet
    }
}

/// Structured bilingual forensic diagnosis returned by `BounceAiForensicsEngine`.
public struct BounceAiForensicReport: Codable, Sendable, Equatable {
    public let itemId: String
    public let owner: BounceAiRootCauseOwner
    public let retryVerdict: BounceAiRetryVerdict
    public let headline: String
    public let plainExplanation: String
    public let bilingualCounterpart: String?
    public let suggestedTypoFix: String?
    public let steps: [BounceAiRecoveryStep]
    public let batchPatternNote: String?
    public let targetLanguage: TranslationTargetLanguage
    public let audience: BounceAiAudience
    public var isFromCache: Bool
    public let isDemoFallback: Bool
    public let generatedAtTs: Int64

    public init(
        itemId: String,
        owner: BounceAiRootCauseOwner,
        retryVerdict: BounceAiRetryVerdict,
        headline: String,
        plainExplanation: String,
        bilingualCounterpart: String? = nil,
        suggestedTypoFix: String? = nil,
        steps: [BounceAiRecoveryStep] = [],
        batchPatternNote: String? = nil,
        targetLanguage: TranslationTargetLanguage,
        audience: BounceAiAudience,
        isFromCache: Bool = false,
        isDemoFallback: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.itemId = itemId
        self.owner = owner
        self.retryVerdict = retryVerdict
        self.headline = headline
        self.plainExplanation = plainExplanation
        self.bilingualCounterpart = bilingualCounterpart
        self.suggestedTypoFix = suggestedTypoFix
        self.steps = steps
        self.batchPatternNote = batchPatternNote
        self.targetLanguage = targetLanguage
        self.audience = audience
        self.isFromCache = isFromCache
        self.isDemoFallback = isDemoFallback
        self.generatedAtTs = generatedAtTs
    }
}

/// Deterministic SMTP, RFC 3463 enhanced code, MTA host, and recipient token guard result.
public struct BounceAiFactGuardResult: Codable, Sendable, Equatable, Hashable {
    public let expectedTokens: [String]
    public let matchedTokens: [String]
    public let missingTokens: [String]

    public var isAllPreserved: Bool {
        missingTokens.isEmpty
    }

    public init(
        expectedTokens: [String],
        matchedTokens: [String],
        missingTokens: [String]
    ) {
        self.expectedTokens = expectedTokens
        self.matchedTokens = matchedTokens
        self.missingTokens = missingTokens
    }

    public static let empty = BounceAiFactGuardResult(
        expectedTokens: [],
        matchedTokens: [],
        missingTokens: []
    )
}

/// Generated cross-language recovery/escalation draft with back-translation & forensic guard.
public struct BounceAiOutreachDraft: Codable, Sendable, Equatable {
    public let intent: BounceAiOutreachIntent
    public let targetLanguage: TranslationTargetLanguage
    public var suggestedTo: String
    public var subject: String
    public var body: String
    public var backTranslation: String
    public var bilingualAppendix: String
    public var factGuard: BounceAiFactGuardResult
    public let isDemoFallback: Bool

    public init(
        intent: BounceAiOutreachIntent,
        targetLanguage: TranslationTargetLanguage,
        suggestedTo: String,
        subject: String,
        body: String,
        backTranslation: String,
        bilingualAppendix: String,
        factGuard: BounceAiFactGuardResult,
        isDemoFallback: Bool = false
    ) {
        self.intent = intent
        self.targetLanguage = targetLanguage
        self.suggestedTo = suggestedTo
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.bilingualAppendix = bilingualAppendix
        self.factGuard = factGuard
        self.isDemoFallback = isDemoFallback
    }
}

/// Versioned SQLite KV cache envelope with 7-day TTL.
public struct BounceAiCacheEnvelope: Codable, Sendable, Equatable {
    public static let currentVersion = 1
    public static let defaultTtlSeconds: Int64 = 7 * 24 * 3600

    public let version: Int
    public let createdAtTs: Int64
    public let expiresAtTs: Int64
    public let report: BounceAiForensicReport

    public init(
        version: Int = BounceAiCacheEnvelope.currentVersion,
        createdAtTs: Int64,
        expiresAtTs: Int64,
        report: BounceAiForensicReport
    ) {
        self.version = version
        self.createdAtTs = createdAtTs
        self.expiresAtTs = expiresAtTs
        self.report = report
    }
}
