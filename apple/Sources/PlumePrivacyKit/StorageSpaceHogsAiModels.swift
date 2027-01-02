import Foundation
import PlumeModels

/// Seven-language export target supported by the Storage Space Hogs Bilingual Strategist Studio.
public typealias StorageHogExportLanguage = TranslationTargetLanguage

/// Four-level offline retention verdict assigned by the AI Storage Space Hogs Strategist.
public enum StorageHogRetentionVerdict: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case safeToEvictNow = "safe_to_evict_now"
    case archiveBeforeEvict = "archive_before_evict"
    case keepOfflineCritical = "keep_offline_critical"
    case reviewLargeAttachments = "review_large_attachments"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .safeToEvictNow: "checkmark.shield.fill"
        case .archiveBeforeEvict: "archivebox.fill"
        case .keepOfflineCritical: "lock.shield.fill"
        case .reviewLargeAttachments: "exclamationmark.triangle.fill"
        }
    }

    public var isDefaultSafe: Bool {
        self == .safeToEvictNow
    }

    public func localizedTitle(localeCode: String) -> String {
        StorageSpaceHogsAiL10n.string("hog_ai.verdict.\(rawValue)", localeCode: localeCode)
    }

    public func localizedShortLabel(localeCode: String) -> String {
        StorageSpaceHogsAiL10n.string("hog_ai.verdict.\(rawValue).short", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> StorageHogRetentionVerdict {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        if let exact = StorageHogRetentionVerdict(rawValue: norm) {
            return exact
        }
        if norm.contains("keep") || norm.contains("critical") || norm.contains("legal") || norm.contains("contract") || norm.contains("invoice") {
            return .keepOfflineCritical
        }
        if norm.contains("archive") || norm.contains("export") || norm.contains("backup") {
            return .archiveBeforeEvict
        }
        if norm.contains("safe") || norm.contains("evict_now") || norm.contains("promo") || norm.contains("newsletter") {
            return .safeToEvictNow
        }
        if norm.contains("review") || norm.contains("large") || norm.contains("attach") {
            return .reviewLargeAttachments
        }
        return .reviewLargeAttachments
    }
}

/// Filter pills inside `StorageSpaceHogsAiStudioSheetView`.
public enum StorageHogMessageFilter: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case all = "all"
    case safeToEvictNow = "safe_to_evict_now"
    case archiveBeforeEvict = "archive_before_evict"
    case keepOfflineCritical = "keep_offline_critical"
    case reviewLargeAttachments = "review_large_attachments"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        StorageSpaceHogsAiL10n.string("hog_ai.filter.\(rawValue)", localeCode: localeCode)
    }

    public func matches(_ verdict: StorageHogRetentionVerdict) -> Bool {
        switch self {
        case .all: true
        case .safeToEvictNow: verdict == .safeToEvictNow
        case .archiveBeforeEvict: verdict == .archiveBeforeEvict
        case .keepOfflineCritical: verdict == .keepOfflineCritical
        case .reviewLargeAttachments: verdict == .reviewLargeAttachments
        }
    }
}

/// Studio workspace tab modes inside `StorageSpaceHogsAiStudioSheetView`.
public enum StorageHogStudioTab: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case emailAssessments = "email_assessments"
    case senderGovernance = "sender_governance"
    case bilingualBrief = "bilingual_brief"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .emailAssessments: "doc.text.magnifyingglass"
        case .senderGovernance: "person.2.badge.gearshape"
        case .bilingualBrief: "globe.badge.chevron.backward"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        StorageSpaceHogsAiL10n.string("hog_ai.studio.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// Storage governance recommendation policy for a heavy sender.
public enum StorageHogSenderPolicy: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case autoEvictNewsletter = "auto_evict_newsletter"
    case archiveAttachmentsFirst = "archive_attachments_first"
    case keepVipOffline = "keep_vip_offline"
    case reviewRetentionRule = "review_retention_rule"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .autoEvictNewsletter: "sparkles.rectangle.stack"
        case .archiveAttachmentsFirst: "externaldrive.badge.checkmark"
        case .keepVipOffline: "lock.shield.fill"
        case .reviewRetentionRule: "slider.horizontal.3"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        StorageSpaceHogsAiL10n.string("hog_ai.sender_policy.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> StorageHogSenderPolicy {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        if let exact = StorageHogSenderPolicy(rawValue: norm) {
            return exact
        }
        if norm.contains("vip") || norm.contains("keep") || norm.contains("offline") || norm.contains("legal") {
            return .keepVipOffline
        }
        if norm.contains("archive") || norm.contains("export") {
            return .archiveAttachmentsFirst
        }
        if norm.contains("auto") || norm.contains("newsletter") || norm.contains("evict") || norm.contains("unsub") {
            return .autoEvictNewsletter
        }
        return .reviewRetentionRule
    }
}

/// Per-email bilingual retention assessment inside `StorageSpaceHogsAiReport`.
public struct StorageHogMessageFinding: Identifiable, Codable, Sendable, Equatable {
    public var id: String { messageId }
    public let messageId: String
    public let originalSubject: String
    public let translatedSubject: String
    public let sourceLanguage: String
    public let senderDisplay: String
    public let totalBytes: UInt64
    public let attachmentBytes: UInt64
    public let attachmentCount: UInt64
    public let verdict: StorageHogRetentionVerdict
    public let rationale: String
    public let recommendedAction: String

    public var bodyBytes: UInt64 {
        totalBytes >= attachmentBytes ? totalBytes - attachmentBytes : 0
    }

    public init(
        messageId: String,
        originalSubject: String,
        translatedSubject: String,
        sourceLanguage: String,
        senderDisplay: String,
        totalBytes: UInt64,
        attachmentBytes: UInt64,
        attachmentCount: UInt64,
        verdict: StorageHogRetentionVerdict,
        rationale: String,
        recommendedAction: String
    ) {
        self.messageId = messageId
        self.originalSubject = originalSubject
        self.translatedSubject = translatedSubject
        self.sourceLanguage = sourceLanguage
        self.senderDisplay = senderDisplay
        self.totalBytes = totalBytes
        self.attachmentBytes = attachmentBytes
        self.attachmentCount = attachmentCount
        self.verdict = verdict
        self.rationale = rationale
        self.recommendedAction = recommendedAction
    }
}

/// Per-sender storage governance advice inside `StorageSpaceHogsAiReport`.
public struct StorageHogSenderAdvice: Identifiable, Codable, Sendable, Equatable {
    public var id: String { senderAddress }
    public let senderAddress: String
    public let senderDisplay: String
    public let messageCount: UInt64
    public let attachmentCount: UInt64
    public let totalBytes: UInt64
    public let policy: StorageHogSenderPolicy
    public let adviceTitle: String
    public let rationale: String
    public let suggestedRuleNote: String

    public init(
        senderAddress: String,
        senderDisplay: String,
        messageCount: UInt64,
        attachmentCount: UInt64,
        totalBytes: UInt64,
        policy: StorageHogSenderPolicy,
        adviceTitle: String,
        rationale: String,
        suggestedRuleNote: String
    ) {
        self.senderAddress = senderAddress
        self.senderDisplay = senderDisplay
        self.messageCount = messageCount
        self.attachmentCount = attachmentCount
        self.totalBytes = totalBytes
        self.policy = policy
        self.adviceTitle = adviceTitle
        self.rationale = rationale
        self.suggestedRuleNote = suggestedRuleNote
    }
}

/// Deterministic Fact Guard verifying message IDs, counts, and byte totals match `StorageSpaceHogsReport`.
public struct StorageHogFactCheck: Codable, Sendable, Equatable {
    public let passed: Bool
    public let verifiedMessageCount: Int
    public let verifiedSenderCount: Int
    public let verifiedTotalBytes: UInt64
    public let verifiedSafeReclaimBytes: UInt64
    public let warnings: [String]

    public init(
        passed: Bool,
        verifiedMessageCount: Int,
        verifiedSenderCount: Int,
        verifiedTotalBytes: UInt64,
        verifiedSafeReclaimBytes: UInt64,
        warnings: [String] = []
    ) {
        self.passed = passed
        self.verifiedMessageCount = verifiedMessageCount
        self.verifiedSenderCount = verifiedSenderCount
        self.verifiedTotalBytes = verifiedTotalBytes
        self.verifiedSafeReclaimBytes = verifiedSafeReclaimBytes
        self.warnings = warnings
    }
}

/// Complete AI Bilingual Retention Strategist & Safe-Reclaim report for `StorageSpaceHogsReport`.
public struct StorageSpaceHogsAiReport: Codable, Sendable, Equatable {
    public let headline: String
    public let executiveSummary: String
    public let findings: [StorageHogMessageFinding]
    public let senderAdvices: [StorageHogSenderAdvice]
    public let safeToEvictMessageIds: [String]
    public let safeReclaimableBytes: UInt64
    public let protectedOfflineBytes: UInt64
    public let factCheck: StorageHogFactCheck
    public var isFromCache: Bool
    public let isDemoFallback: Bool
    public let generatedAtTs: Int64

    public var safeCount: Int {
        findings.filter { $0.verdict == .safeToEvictNow }.count
    }

    public var archiveCount: Int {
        findings.filter { $0.verdict == .archiveBeforeEvict }.count
    }

    public var keepCount: Int {
        findings.filter { $0.verdict == .keepOfflineCritical }.count
    }

    public var reviewCount: Int {
        findings.filter { $0.verdict == .reviewLargeAttachments }.count
    }

    public var protectedCount: Int {
        findings.count - safeCount
    }

    public var bilingualTranslatedCount: Int {
        findings.filter { !$0.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }

    public func finding(for messageId: String) -> StorageHogMessageFinding? {
        findings.first { $0.messageId == messageId }
    }

    public init(
        headline: String,
        executiveSummary: String,
        findings: [StorageHogMessageFinding],
        senderAdvices: [StorageHogSenderAdvice],
        safeToEvictMessageIds: [String],
        safeReclaimableBytes: UInt64,
        protectedOfflineBytes: UInt64,
        factCheck: StorageHogFactCheck,
        isFromCache: Bool = false,
        isDemoFallback: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.headline = headline
        self.executiveSummary = executiveSummary
        self.findings = findings
        self.senderAdvices = senderAdvices
        self.safeToEvictMessageIds = safeToEvictMessageIds
        self.safeReclaimableBytes = safeReclaimableBytes
        self.protectedOfflineBytes = protectedOfflineBytes
        self.factCheck = factCheck
        self.isFromCache = isFromCache
        self.isDemoFallback = isDemoFallback
        self.generatedAtTs = generatedAtTs
    }
}

/// 6-hour SQLite KV cache envelope stored via `translation.cache_set`.
public struct StorageSpaceHogsAiCacheEnvelope: Codable, Sendable, Equatable {
    public static let currentVersion = 1
    public static let defaultTtlSeconds: Int64 = 6 * 3600

    public let version: Int
    public let createdAtTs: Int64
    public let expiresAtTs: Int64
    public let report: StorageSpaceHogsAiReport

    public init(
        version: Int = StorageSpaceHogsAiCacheEnvelope.currentVersion,
        createdAtTs: Int64,
        expiresAtTs: Int64,
        report: StorageSpaceHogsAiReport
    ) {
        self.version = version
        self.createdAtTs = createdAtTs
        self.expiresAtTs = expiresAtTs
        self.report = report
    }
}
