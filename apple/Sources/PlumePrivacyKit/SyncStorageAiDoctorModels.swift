import Foundation
import PlumeModels

/// Overall health grade computed by the Sync & Storage AI Bilingual Doctor.
public enum SyncStorageAiHealthGrade: String, Codable, Sendable, Equatable, CaseIterable, Identifiable, Hashable {
    case healthy = "healthy"
    case degraded = "degraded"
    case critical = "critical"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .healthy: "checkmark.shield.fill"
        case .degraded: "exclamationmark.triangle.fill"
        case .critical: "xmark.octagon.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SyncStorageAiDoctorL10n.string("sync_doctor_ai.grade.\(rawValue)", localeCode: localeCode)
    }
}

/// Root-cause classification for account sync health and local storage anomalies.
public enum SyncStorageAiRootCauseCategory: String, Codable, Sendable, Equatable, CaseIterable, Identifiable, Hashable {
    case authExpired = "auth_expired"
    case rateLimitBackoff = "rate_limit_backoff"
    case tlsOrNetwork = "tls_or_network"
    case protocolDrift = "protocol_drift"
    case storageBloat = "storage_bloat"
    case walOrCacheGrowth = "wal_or_cache_growth"
    case healthy = "healthy"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .authExpired: "key.slash.fill"
        case .rateLimitBackoff: "gauge.with.dots.needle.67percent"
        case .tlsOrNetwork: "network.slash"
        case .protocolDrift: "arrow.triangle.2.circlepath.circle.fill"
        case .storageBloat: "externaldrive.badge.exclamationmark"
        case .walOrCacheGrowth: "cylinder.split.1x2.fill"
        case .healthy: "checkmark.circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SyncStorageAiDoctorL10n.string("sync_doctor_ai.category.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> SyncStorageAiRootCauseCategory {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        if let exact = SyncStorageAiRootCauseCategory(rawValue: norm) {
            return exact
        }
        if norm.contains("auth") || norm.contains("535") || norm.contains("oauth") || norm.contains("credential") || norm.contains("password") {
            return .authExpired
        }
        if norm.contains("429") || norm.contains("rate") || norm.contains("backoff") || norm.contains("throttl") || norm.contains("quota") {
            return .rateLimitBackoff
        }
        if norm.contains("tls") || norm.contains("ssl") || norm.contains("network") || norm.contains("eof") || norm.contains("timeout") || norm.contains("idle") {
            return .tlsOrNetwork
        }
        if norm.contains("uidvalidity") || norm.contains("protocol") || norm.contains("drift") || norm.contains("jmap") || norm.contains("graph") {
            return .protocolDrift
        }
        if norm.contains("wal") || norm.contains("cache") || norm.contains("sqlite") {
            return .walOrCacheGrowth
        }
        if norm.contains("storage") || norm.contains("disk") || norm.contains("bloat") || norm.contains("attachment") {
            return .storageBloat
        }
        return .healthy
    }
}

/// Action urgency for an individual diagnosed account.
public enum SyncStorageAiUrgency: String, Codable, Sendable, Equatable, CaseIterable, Identifiable, Hashable {
    case low = "low"
    case medium = "medium"
    case high = "high"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        SyncStorageAiDoctorL10n.string("sync_doctor_ai.urgency.\(rawValue)", localeCode: localeCode)
    }
}

/// Target audience tone for privacy-safe bilingual IT escalation tickets.
public enum SyncStorageAiTicketAudience: String, Codable, Sendable, Equatable, CaseIterable, Identifiable, Hashable {
    case itHelpdesk = "it_helpdesk"
    case mailAdmin = "mail_admin"
    case vendorSupport = "vendor_support"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .itHelpdesk: "person.badge.shield.checkmark.fill"
        case .mailAdmin: "server.rack"
        case .vendorSupport: "building.2.crop.circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SyncStorageAiDoctorL10n.string("sync_doctor_ai.audience.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        SyncStorageAiDoctorL10n.string("sync_doctor_ai.audience.\(rawValue).desc", localeCode: localeCode)
    }
}

/// Result of privacy sanitization scrubbing secrets before AI calls or ticket export.
public struct SyncStorageAiSanitizationResult: Codable, Sendable, Equatable {
    public let sanitizedText: String
    public let redactedCount: Int

    public init(sanitizedText: String, redactedCount: Int) {
        self.sanitizedText = sanitizedText
        self.redactedCount = redactedCount
    }
}

/// Deterministic fact-preservation and zero-secret-leak audit report.
public struct SyncStorageAiFactGuardReport: Codable, Sendable, Equatable {
    public let passed: Bool
    public let checkedCount: Int
    public let matchedCount: Int
    public let missingTokens: [String]
    public let leakedSecretCount: Int
    public let notes: [String]

    public var isAllClear: Bool {
        passed && leakedSecretCount == 0
    }

    public init(
        passed: Bool,
        checkedCount: Int,
        matchedCount: Int,
        missingTokens: [String],
        leakedSecretCount: Int,
        notes: [String] = []
    ) {
        self.passed = passed
        self.checkedCount = checkedCount
        self.matchedCount = matchedCount
        self.missingTokens = missingTokens
        self.leakedSecretCount = leakedSecretCount
        self.notes = notes
    }
}

/// Per-account bilingual sync diagnosis and ordered remediation runbook.
public struct SyncStorageAiAccountDiagnosis: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let accountId: String
    public let displayName: String
    public let email: String
    public let protocolName: String
    public let state: SyncHealthState
    public let category: SyncStorageAiRootCauseCategory
    public let rawError: String?
    public let redactedTokenCount: Int
    public let consecutiveErrors: UInt32
    public let backoffSecs: UInt64?
    public let rootCauseZh: String
    public let rootCauseEn: String
    public let remediationStepsZh: [String]
    public let remediationStepsEn: [String]
    public let urgency: SyncStorageAiUrgency

    /// Human-readable protocol label so raw snake_case wire tokens (`imap_smtp`, `gmail_api`,
    /// `microsoft_graph`) never leak directly into UI chrome or bilingual runbooks.
    public var displayProtocolName: String {
        Self.formatProtocolName(protocolName)
    }

    public static func formatProtocolName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        switch trimmed.lowercased() {
        case "imap_smtp": return "IMAP / SMTP"
        case "gmail_api": return "Gmail API"
        case "microsoft_graph": return "Microsoft Graph"
        case "jmap": return "JMAP"
        case "imap": return "IMAP"
        case "": return "IMAP"
        default: return trimmed.uppercased()
        }
    }

    public init(
        accountId: String,
        displayName: String,
        email: String,
        protocolName: String,
        state: SyncHealthState,
        category: SyncStorageAiRootCauseCategory,
        rawError: String?,
        redactedTokenCount: Int = 0,
        consecutiveErrors: UInt32 = 0,
        backoffSecs: UInt64? = nil,
        rootCauseZh: String,
        rootCauseEn: String,
        remediationStepsZh: [String],
        remediationStepsEn: [String],
        urgency: SyncStorageAiUrgency
    ) {
        self.id = accountId
        self.accountId = accountId
        self.displayName = displayName
        self.email = email
        self.protocolName = protocolName
        self.state = state
        self.category = category
        self.rawError = rawError
        self.redactedTokenCount = redactedTokenCount
        self.consecutiveErrors = consecutiveErrors
        self.backoffSecs = backoffSecs
        self.rootCauseZh = rootCauseZh
        self.rootCauseEn = rootCauseEn
        self.remediationStepsZh = remediationStepsZh
        self.remediationStepsEn = remediationStepsEn
        self.urgency = urgency
    }
}

/// Ranked bilingual local storage optimization recommendation.
public struct SyncStorageAiStorageRecommendation: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let segmentKind: StorageSegmentKind
    public let bytes: UInt64
    public let sharePercent: Int
    public let titleZh: String
    public let titleEn: String
    public let actionHintZh: String
    public let actionHintEn: String
    public let estimatedReclaimBytes: UInt64

    public func segmentLabel(localeCode: String) -> String {
        let key: String
        switch segmentKind {
        case .bodies: key = "sync_doctor_ai.storage.segment.bodies"
        case .attachments: key = "sync_doctor_ai.storage.segment.attachments"
        case .aiCache: key = "sync_doctor_ai.storage.segment.ai_cache"
        case .metadata: key = "sync_doctor_ai.storage.segment.metadata"
        }
        return SyncStorageAiDoctorL10n.string(key, localeCode: localeCode)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case segmentKind = "segment_kind"
        case bytes
        case sharePercent = "share_percent"
        case titleZh = "title_zh"
        case titleEn = "title_en"
        case actionHintZh = "action_hint_zh"
        case actionHintEn = "action_hint_en"
        case estimatedReclaimBytes = "estimated_reclaim_bytes"
    }

    public init(
        id: String,
        segmentKind: StorageSegmentKind,
        bytes: UInt64,
        sharePercent: Int,
        titleZh: String,
        titleEn: String,
        actionHintZh: String,
        actionHintEn: String,
        estimatedReclaimBytes: UInt64
    ) {
        self.id = id
        self.segmentKind = segmentKind
        self.bytes = bytes
        self.sharePercent = sharePercent
        self.titleZh = titleZh
        self.titleEn = titleEn
        self.actionHintZh = actionHintZh
        self.actionHintEn = actionHintEn
        self.estimatedReclaimBytes = estimatedReclaimBytes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        let rawKind = try container.decode(String.self, forKey: .segmentKind)
        self.segmentKind = StorageSegmentKind(rawValue: rawKind) ?? .metadata
        self.bytes = try container.decode(UInt64.self, forKey: .bytes)
        self.sharePercent = try container.decode(Int.self, forKey: .sharePercent)
        self.titleZh = try container.decode(String.self, forKey: .titleZh)
        self.titleEn = try container.decode(String.self, forKey: .titleEn)
        self.actionHintZh = try container.decode(String.self, forKey: .actionHintZh)
        self.actionHintEn = try container.decode(String.self, forKey: .actionHintEn)
        self.estimatedReclaimBytes = try container.decode(UInt64.self, forKey: .estimatedReclaimBytes)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(segmentKind.rawValue, forKey: .segmentKind)
        try container.encode(bytes, forKey: .bytes)
        try container.encode(sharePercent, forKey: .sharePercent)
        try container.encode(titleZh, forKey: .titleZh)
        try container.encode(titleEn, forKey: .titleEn)
        try container.encode(actionHintZh, forKey: .actionHintZh)
        try container.encode(actionHintEn, forKey: .actionHintEn)
        try container.encode(estimatedReclaimBytes, forKey: .estimatedReclaimBytes)
    }
}

/// Complete bilingual diagnostic snapshot across sync health and local storage footprint.
public struct SyncStorageAiDiagnosticReport: Codable, Sendable, Equatable {
    public let healthScore: Int
    public let grade: SyncStorageAiHealthGrade
    public let failingAccountCount: Int
    public let backoffAccountCount: Int
    public let totalDiskBytes: UInt64
    public let walBytes: UInt64
    public let summaryZh: String
    public let summaryEn: String
    public let accountDiagnoses: [SyncStorageAiAccountDiagnosis]
    public let storageRecommendations: [SyncStorageAiStorageRecommendation]
    public let factGuard: SyncStorageAiFactGuardReport
    public let reasoningSummary: String
    public let isDemoFallback: Bool
    public var isFromCache: Bool
    public let redactedSecretCount: Int

    public init(
        healthScore: Int,
        grade: SyncStorageAiHealthGrade,
        failingAccountCount: Int,
        backoffAccountCount: Int,
        totalDiskBytes: UInt64,
        walBytes: UInt64 = 0,
        summaryZh: String,
        summaryEn: String,
        accountDiagnoses: [SyncStorageAiAccountDiagnosis],
        storageRecommendations: [SyncStorageAiStorageRecommendation],
        factGuard: SyncStorageAiFactGuardReport,
        reasoningSummary: String,
        isDemoFallback: Bool,
        isFromCache: Bool = false,
        redactedSecretCount: Int = 0
    ) {
        self.healthScore = healthScore
        self.grade = grade
        self.failingAccountCount = failingAccountCount
        self.backoffAccountCount = backoffAccountCount
        self.totalDiskBytes = totalDiskBytes
        self.walBytes = walBytes
        self.summaryZh = summaryZh
        self.summaryEn = summaryEn
        self.accountDiagnoses = accountDiagnoses
        self.storageRecommendations = storageRecommendations
        self.factGuard = factGuard
        self.reasoningSummary = reasoningSummary
        self.isDemoFallback = isDemoFallback
        self.isFromCache = isFromCache
        self.redactedSecretCount = redactedSecretCount
    }
}

/// Privacy-safe bilingual IT escalation ticket draft with mother-tongue back-translation.
public struct SyncStorageAiItTicketDraft: Codable, Sendable, Equatable {
    public let accountId: String
    public let targetLanguage: TranslationTargetLanguage
    public let audienceTone: SyncStorageAiTicketAudience
    public let subject: String
    public let body: String
    public let backTranslationSubject: String
    public let backTranslationBody: String
    public let redactedSensitiveCount: Int
    public let factGuard: SyncStorageAiFactGuardReport
    public let isDemoFallback: Bool
    public var isFromCache: Bool

    public init(
        accountId: String,
        targetLanguage: TranslationTargetLanguage,
        audienceTone: SyncStorageAiTicketAudience,
        subject: String,
        body: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        redactedSensitiveCount: Int,
        factGuard: SyncStorageAiFactGuardReport,
        isDemoFallback: Bool,
        isFromCache: Bool = false
    ) {
        self.accountId = accountId
        self.targetLanguage = targetLanguage
        self.audienceTone = audienceTone
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.redactedSensitiveCount = redactedSensitiveCount
        self.factGuard = factGuard
        self.isDemoFallback = isDemoFallback
        self.isFromCache = isFromCache
    }
}
