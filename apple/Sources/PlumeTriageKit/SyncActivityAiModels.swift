import Foundation
import PlumeModels

// MARK: - Sync Activity AI Bilingual Forensics & Escalation Studio Models

/// Seven supported target languages for bilingual timeline forensics and escalation tickets.
public enum SyncActivityAiLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case zhHans = "zh-Hans"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case fr = "fr"
    case de = "de"
    case es = "es"

    public var id: String { rawValue }

    public var nativeName: String {
        switch self {
        case .zhHans: return "简体中文"
        case .en: return "English"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .fr: return "Français"
        case .de: return "Deutsch"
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

    public static func from(code: String) -> SyncActivityAiLanguage {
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
        if norm == "fr" || norm.hasPrefix("fr-") { return .fr }
        if norm == "de" || norm.hasPrefix("de-") { return .de }
        if norm == "es" || norm.hasPrefix("es-") { return .es }
        return .en
    }

    public static func secondaryLanguage(
        for primary: SyncActivityAiLanguage,
        userLocaleCode: String
    ) -> SyncActivityAiLanguage {
        let userLang = from(code: userLocaleCode)
        if primary != userLang {
            return userLang
        }
        return primary == .zhHans ? .en : .zhHans
    }
}

/// Overall health and actionability verdict across the analyzed sync timeline.
public enum SyncActivityForensicVerdict: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case healthy
    case transientFlapping = "transient_flapping"
    case rateLimited = "rate_limited"
    case authActionRequired = "auth_action_required"
    case networkOrServerDegraded = "network_or_server_degraded"

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .healthy: return "checkmark.shield.fill"
        case .transientFlapping: return "waveform.path.ecg"
        case .rateLimited: return "gauge.with.dots.needle.67percent"
        case .authActionRequired: return "key.slash.fill"
        case .networkOrServerDegraded: return "network.slash"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SyncActivityAiL10n.string("sync_ai.verdict.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedGuidance(localeCode: String) -> String {
        SyncActivityAiL10n.string("sync_ai.verdict.\(rawValue).guidance", localeCode: localeCode)
    }
}

/// Deterministic failure pattern classification per account + protocol cluster.
public enum SyncActivityPatternKind: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case authExpiryCascade = "auth_expiry_cascade"
    case providerRateLimit = "provider_rate_limit"
    case idleFlapping = "idle_flapping"
    case latencySpike = "latency_spike"
    case tlsOrDnsFailure = "tls_or_dns_failure"
    case healthySteadyState = "healthy_steady_state"

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .authExpiryCascade: return "person.badge.key.fill"
        case .providerRateLimit: return "speedometer"
        case .idleFlapping: return "bolt.horizontal.circle.fill"
        case .latencySpike: return "clock.arrow.circlepath"
        case .tlsOrDnsFailure: return "lock.trianglebadge.exclamationmark.fill"
        case .healthySteadyState: return "checkmark.circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SyncActivityAiL10n.string("sync_ai.pattern.\(rawValue)", localeCode: localeCode)
    }
}

/// Aggregated anomaly or steady-state cluster for one account + mail protocol pair.
public struct SyncActivityCluster: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let accountId: String
    public let displayName: String
    public let email: String
    public let protocolName: String
    public let protocolBadge: String
    public let pattern: SyncActivityPatternKind
    public let eventCount: Int
    public let warnCount: Int
    public let errorCount: Int
    public let maxConsecutiveErrors: UInt32
    public let maxBackoffSecs: UInt64
    public let avgDurationMs: UInt64?
    public let extractedCodes: [String]
    public let redactedSampleError: String
    public var bilingualSummaryPrimary: String
    public var bilingualSummarySecondary: String
    public let safeToRetryNow: Bool

    public init(
        id: String,
        accountId: String,
        displayName: String,
        email: String,
        protocolName: String,
        protocolBadge: String,
        pattern: SyncActivityPatternKind,
        eventCount: Int,
        warnCount: Int,
        errorCount: Int,
        maxConsecutiveErrors: UInt32,
        maxBackoffSecs: UInt64,
        avgDurationMs: UInt64?,
        extractedCodes: [String],
        redactedSampleError: String,
        bilingualSummaryPrimary: String,
        bilingualSummarySecondary: String,
        safeToRetryNow: Bool
    ) {
        self.id = id
        self.accountId = accountId
        self.displayName = displayName
        self.email = email
        self.protocolName = protocolName
        self.protocolBadge = protocolBadge
        self.pattern = pattern
        self.eventCount = eventCount
        self.warnCount = warnCount
        self.errorCount = errorCount
        self.maxConsecutiveErrors = maxConsecutiveErrors
        self.maxBackoffSecs = maxBackoffSecs
        self.avgDurationMs = avgDurationMs
        self.extractedCodes = extractedCodes
        self.redactedSampleError = redactedSampleError
        self.bilingualSummaryPrimary = bilingualSummaryPrimary
        self.bilingualSummarySecondary = bilingualSummarySecondary
        self.safeToRetryNow = safeToRetryNow
    }
}

/// Optional direct action triggered from a remediation checklist item.
public enum SyncActivityRemediationActionKind: String, Codable, Sendable, Equatable {
    case none
    case retrySafeSync = "retry_safe_sync"
    case openAccountsSettings = "open_accounts_settings"
    case openConnectionSettings = "open_connection_settings"
    case waitBackoff = "wait_backoff"
}

/// Ordered bilingual remediation instruction step.
public struct SyncActivityRemediationStep: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let order: Int
    public let titlePrimary: String
    public let titleSecondary: String
    public let instructionPrimary: String
    public let instructionSecondary: String
    public let isImmediateSafeAction: Bool
    public let accountId: String?
    public let actionKind: SyncActivityRemediationActionKind

    public init(
        id: String,
        order: Int,
        titlePrimary: String,
        titleSecondary: String,
        instructionPrimary: String,
        instructionSecondary: String,
        isImmediateSafeAction: Bool,
        accountId: String? = nil,
        actionKind: SyncActivityRemediationActionKind = .none
    ) {
        self.id = id
        self.order = order
        self.titlePrimary = titlePrimary
        self.titleSecondary = titleSecondary
        self.instructionPrimary = instructionPrimary
        self.instructionSecondary = instructionSecondary
        self.isImmediateSafeAction = isImmediateSafeAction
        self.accountId = accountId
        self.actionKind = actionKind
    }
}

/// Target audience preset for sanitized cross-language escalation tickets.
public enum SyncActivityTicketAudience: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case providerSupport = "provider_support"
    case corporateIt = "corporate_it"
    case selfOpsNote = "self_ops_note"

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .providerSupport: return "building.2.fill"
        case .corporateIt: return "person.2.badge.gearshape.fill"
        case .selfOpsNote: return "note.text"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SyncActivityAiL10n.string("sync_ai.audience.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        SyncActivityAiL10n.string("sync_ai.audience.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Protocol and secret-scrubbing verification report ensuring facts stay 100% faithful.
public struct SyncActivityFactGuardReport: Codable, Sendable, Equatable {
    public let passed: Bool
    public let verifiedAccountCount: Int
    public let verifiedProtocols: [String]
    public let verifiedCodes: [String]
    public let verifiedErrorCount: Int
    public let verifiedMaxBackoffSecs: UInt64
    public let redactedSecretCount: Int
    public let notes: [String]

    public init(
        passed: Bool,
        verifiedAccountCount: Int,
        verifiedProtocols: [String],
        verifiedCodes: [String],
        verifiedErrorCount: Int,
        verifiedMaxBackoffSecs: UInt64,
        redactedSecretCount: Int,
        notes: [String] = []
    ) {
        self.passed = passed
        self.verifiedAccountCount = verifiedAccountCount
        self.verifiedProtocols = verifiedProtocols
        self.verifiedCodes = verifiedCodes
        self.verifiedErrorCount = verifiedErrorCount
        self.verifiedMaxBackoffSecs = verifiedMaxBackoffSecs
        self.redactedSecretCount = redactedSecretCount
        self.notes = notes
    }
}

/// Full bilingual timeline forensic report produced locally or refined by live AI.
public struct SyncActivityAiReport: Codable, Sendable, Equatable {
    public let generatedAtTs: Int64
    public let userLocaleCode: String
    public let targetLanguage: SyncActivityAiLanguage
    public let secondaryLanguage: SyncActivityAiLanguage
    public let verdict: SyncActivityForensicVerdict
    public let redactedSecretCount: Int
    public var headlinePrimary: String
    public var headlineSecondary: String
    public var narrativePrimary: String
    public var narrativeSecondary: String
    public var clusters: [SyncActivityCluster]
    public var remediationSteps: [SyncActivityRemediationStep]
    public let factGuard: SyncActivityFactGuardReport
    public var isHeuristicFallback: Bool
    public var fromCache: Bool
    public let isDemo: Bool

    public init(
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        userLocaleCode: String,
        targetLanguage: SyncActivityAiLanguage,
        secondaryLanguage: SyncActivityAiLanguage,
        verdict: SyncActivityForensicVerdict,
        redactedSecretCount: Int,
        headlinePrimary: String,
        headlineSecondary: String,
        narrativePrimary: String,
        narrativeSecondary: String,
        clusters: [SyncActivityCluster],
        remediationSteps: [SyncActivityRemediationStep],
        factGuard: SyncActivityFactGuardReport,
        isHeuristicFallback: Bool,
        fromCache: Bool = false,
        isDemo: Bool = false
    ) {
        self.generatedAtTs = generatedAtTs
        self.userLocaleCode = userLocaleCode
        self.targetLanguage = targetLanguage
        self.secondaryLanguage = secondaryLanguage
        self.verdict = verdict
        self.redactedSecretCount = redactedSecretCount
        self.headlinePrimary = headlinePrimary
        self.headlineSecondary = headlineSecondary
        self.narrativePrimary = narrativePrimary
        self.narrativeSecondary = narrativeSecondary
        self.clusters = clusters
        self.remediationSteps = remediationSteps
        self.factGuard = factGuard
        self.isHeuristicFallback = isHeuristicFallback
        self.fromCache = fromCache
        self.isDemo = isDemo
    }
}

/// Sanitized cross-language IT / provider escalation ticket draft with back-translation check.
public struct SyncActivityAiTicketDraft: Codable, Sendable, Equatable {
    public let audience: SyncActivityTicketAudience
    public let targetLanguage: SyncActivityAiLanguage
    public let backTranslationLanguage: SyncActivityAiLanguage
    public var subject: String
    public var body: String
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public let factGuard: SyncActivityFactGuardReport
    public var isHeuristicFallback: Bool
    public var fromCache: Bool
    public let generatedAtTs: Int64

    public init(
        audience: SyncActivityTicketAudience,
        targetLanguage: SyncActivityAiLanguage,
        backTranslationLanguage: SyncActivityAiLanguage,
        subject: String,
        body: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        factGuard: SyncActivityFactGuardReport,
        isHeuristicFallback: Bool,
        fromCache: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.audience = audience
        self.targetLanguage = targetLanguage
        self.backTranslationLanguage = backTranslationLanguage
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.factGuard = factGuard
        self.isHeuristicFallback = isHeuristicFallback
        self.fromCache = fromCache
        self.generatedAtTs = generatedAtTs
    }
}

/// Cache envelope stored in SQLite KV translation cache (6-hour TTL).
public struct SyncActivityAiReportCacheEnvelope: Codable, Sendable, Equatable {
    public static let ttlSeconds: Int64 = 6 * 3600
    public let cachedAtTs: Int64
    public let report: SyncActivityAiReport

    public init(cachedAtTs: Int64, report: SyncActivityAiReport) {
        self.cachedAtTs = cachedAtTs
        self.report = report
    }
}

/// Cache envelope for escalation ticket drafts (6-hour TTL).
public struct SyncActivityAiTicketCacheEnvelope: Codable, Sendable, Equatable {
    public static let ttlSeconds: Int64 = 6 * 3600
    public let cachedAtTs: Int64
    public let draft: SyncActivityAiTicketDraft

    public init(cachedAtTs: Int64, draft: SyncActivityAiTicketDraft) {
        self.cachedAtTs = cachedAtTs
        self.draft = draft
    }
}
