import Foundation
import PlumeModels

// MARK: - AI Outbox Failed-Delivery Bilingual Doctor Models

/// Four-tier safety verdict guiding whether a failed Outbox item may be retried immediately
/// or must be repaired before resending.
public enum OutboxAiRecoveryVerdict: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case safeImmediateRetry = "safe_immediate_retry"
    case fixCredentialsFirst = "fix_credentials_first"
    case shrinkOrRewriteFirst = "shrink_or_rewrite_first"
    case verifyRecipientOrDns = "verify_recipient_or_dns"

    public var id: String { rawValue }

    public var isSafeToRetryNow: Bool {
        self == .safeImmediateRetry
    }

    public var iconName: String {
        switch self {
        case .safeImmediateRetry:
            return "checkmark.shield.fill"
        case .fixCredentialsFirst:
            return "key.slash.fill"
        case .shrinkOrRewriteFirst:
            return "doc.badge.gearshape.fill"
        case .verifyRecipientOrDns:
            return "network.badge.shield.half.filled"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        OutboxRecoveryAiL10n.string("outbox_ai.verdict.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedGuidance(localeCode: String) -> String {
        OutboxRecoveryAiL10n.string("outbox_ai.verdict.\(rawValue).guidance", localeCode: localeCode)
    }
}

/// Optional direct UI action associated with an ordered fix checklist step.
public enum OutboxAiStepActionHint: String, Codable, Sendable, Equatable {
    case none
    case retryNow = "retry_now"
    case restoreDraft = "restore_draft"
    case openAccountsSettings = "open_accounts_settings"
    case openStudio = "open_studio"
}

/// Single ordered troubleshooting action in the AI doctor checklist.
public struct OutboxAiChecklistStep: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let order: Int
    public let title: String
    public let detail: String
    public let actionHint: OutboxAiStepActionHint

    public init(
        id: String,
        order: Int,
        title: String,
        detail: String,
        actionHint: OutboxAiStepActionHint = .none
    ) {
        self.id = id
        self.order = order
        self.title = title
        self.detail = detail
        self.actionHint = actionHint
    }
}

/// Protocol fact-guard verification record ensuring AI outputs match the real OutboxItem
/// without inventing SMTP/HTTP codes, inflating attempt counts, or leaking redacted tokens.
public struct OutboxAiFactCheck: Codable, Sendable, Equatable {
    public let passed: Bool
    public let verifiedStatusCodes: [String]
    public let verifiedAttempts: UInt32
    public let verifiedRecipientCount: Int
    public let redactedCredentialCount: Int
    public let notes: [String]

    public init(
        passed: Bool,
        verifiedStatusCodes: [String],
        verifiedAttempts: UInt32,
        verifiedRecipientCount: Int,
        redactedCredentialCount: Int,
        notes: [String] = []
    ) {
        self.passed = passed
        self.verifiedStatusCodes = verifiedStatusCodes
        self.verifiedAttempts = verifiedAttempts
        self.verifiedRecipientCount = verifiedRecipientCount
        self.redactedCredentialCount = redactedCredentialCount
        self.notes = notes
    }
}

/// Tone preset for cross-language recipient delay apology / reroute notices.
public enum OutboxAiTone: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case executiveConcise = "executive_concise"
    case warmApology = "warm_apology"
    case formalPartner = "formal_partner"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .executiveConcise:
            return "bolt.horizontal.circle"
        case .warmApology:
            return "hand.wave"
        case .formalPartner:
            return "building.columns"
        }
    }

    public var rpcTone: String {
        switch self {
        case .executiveConcise:
            return TranslationTone.natural.rawValue
        case .warmApology:
            return TranslationTone.natural.rawValue
        case .formalPartner:
            return TranslationTone.formal.rawValue
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        OutboxRecoveryAiL10n.string("outbox_ai.tone.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        OutboxRecoveryAiL10n.string("outbox_ai.tone.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Seven supported export languages for bilingual courtesy drafts and IT escalation tickets.
public enum OutboxAiExportLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case zhHans = "zh-Hans"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"

    public var id: String { rawValue }

    public var nativeName: String {
        switch self {
        case .zhHans: return "简体中文"
        case .en: return "English"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .de: return "Deutsch"
        case .fr: return "Français"
        case .es: return "Español"
        }
    }

    public var aiLanguageCode: String {
        switch self {
        case .zhHans: return "zh-CN"
        default: return rawValue
        }
    }

    public var translationTargetLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: rawValue)
    }

    public static func from(code: String) -> OutboxAiExportLanguage {
        let norm = code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if norm == "zh" || norm.hasPrefix("zh-hans") || norm.hasPrefix("zh-cn") || norm.hasPrefix("zh-sg") {
            return .zhHans
        }
        if norm == "en" || norm.hasPrefix("en-") { return .en }
        if norm == "ja" || norm.hasPrefix("ja-") { return .ja }
        if norm == "ko" || norm.hasPrefix("ko-") { return .ko }
        if norm == "de" || norm.hasPrefix("de-") { return .de }
        if norm == "fr" || norm.hasPrefix("fr-") { return .fr }
        if norm == "es" || norm.hasPrefix("es-") { return .es }
        return .en
    }
}

/// Cross-language recipient apology or delivery-delay explanation with mother-tongue back-translation.
public struct OutboxAiCourtesyDraft: Codable, Sendable, Equatable {
    public let targetLanguage: OutboxAiExportLanguage
    public let tone: OutboxAiTone
    public let subject: String
    public let body: String
    public let backTranslation: String
    public let fidelitySummary: String
    public let isHeuristicFallback: Bool
    public let generatedAtTs: Int64

    public init(
        targetLanguage: OutboxAiExportLanguage,
        tone: OutboxAiTone,
        subject: String,
        body: String,
        backTranslation: String,
        fidelitySummary: String,
        isHeuristicFallback: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.fidelitySummary = fidelitySummary
        self.isHeuristicFallback = isHeuristicFallback
        self.generatedAtTs = generatedAtTs
    }
}

/// Complete sanitized AI diagnosis, recovery verdict, checklist, and default courtesy draft
/// for a failed OutboxItem.
public struct OutboxRecoveryAiDiagnosis: Codable, Sendable, Equatable {
    public let itemId: String
    public let accountId: String
    public let subject: String
    public let failureCategoryRaw: String
    public let generatedAtTs: Int64
    public let localeCode: String
    public let verdict: OutboxAiRecoveryVerdict
    public let headline: String
    public let plainExplanation: String
    public let bilingualProtocolGloss: String
    public let sanitizedErrorExcerpt: String
    public let redactedCredentialCount: Int
    public let checklist: [OutboxAiChecklistStep]
    public let factCheck: OutboxAiFactCheck
    public let defaultCourtesyDraft: OutboxAiCourtesyDraft
    public let isHeuristicFallback: Bool
    public var fromCache: Bool
    public let isDemo: Bool

    public var failureCategory: OutboxFailureCategory {
        OutboxFailureCategory(rawValue: failureCategoryRaw) ?? .unknown
    }

    public init(
        itemId: String,
        accountId: String,
        subject: String,
        failureCategory: OutboxFailureCategory,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        localeCode: String,
        verdict: OutboxAiRecoveryVerdict,
        headline: String,
        plainExplanation: String,
        bilingualProtocolGloss: String,
        sanitizedErrorExcerpt: String,
        redactedCredentialCount: Int,
        checklist: [OutboxAiChecklistStep],
        factCheck: OutboxAiFactCheck,
        defaultCourtesyDraft: OutboxAiCourtesyDraft,
        isHeuristicFallback: Bool = false,
        fromCache: Bool = false,
        isDemo: Bool = false
    ) {
        self.itemId = itemId
        self.accountId = accountId
        self.subject = subject
        self.failureCategoryRaw = failureCategory.rawValue
        self.generatedAtTs = generatedAtTs
        self.localeCode = localeCode
        self.verdict = verdict
        self.headline = headline
        self.plainExplanation = plainExplanation
        self.bilingualProtocolGloss = bilingualProtocolGloss
        self.sanitizedErrorExcerpt = sanitizedErrorExcerpt
        self.redactedCredentialCount = redactedCredentialCount
        self.checklist = checklist
        self.factCheck = factCheck
        self.defaultCourtesyDraft = defaultCourtesyDraft
        self.isHeuristicFallback = isHeuristicFallback
        self.fromCache = fromCache
        self.isDemo = isDemo
    }
}

/// 6-hour SQLite KV cache envelope wrapping `OutboxRecoveryAiDiagnosis`.
public struct OutboxRecoveryAiCacheEnvelope: Codable, Sendable, Equatable {
    public static let ttlSeconds: Int64 = 6 * 3600

    public let cachedAtTs: Int64
    public let diagnosis: OutboxRecoveryAiDiagnosis

    public init(cachedAtTs: Int64, diagnosis: OutboxRecoveryAiDiagnosis) {
        self.cachedAtTs = cachedAtTs
        self.diagnosis = diagnosis
    }
}
