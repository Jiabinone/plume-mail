import Foundation
import PlumeModels

/// Risk classification assigned to each queued or failed offline mutation.
public enum OfflineQueueAiRiskLevel: String, Codable, Sendable, Equatable, CaseIterable, Identifiable {
    case safeToReplay = "safe_to_replay"
    case reviewBeforeReplay = "review_before_replay"
    case staleOrConflictRisk = "stale_or_conflict_risk"
    case likelyPermanentFailure = "likely_permanent_failure"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .safeToReplay: "checkmark.shield.fill"
        case .reviewBeforeReplay: "exclamationmark.shield.fill"
        case .staleOrConflictRisk: "arrow.triangle.2.circlepath.circle.fill"
        case .likelyPermanentFailure: "xmark.octagon.fill"
        }
    }

    public var severityRank: Int {
        switch self {
        case .likelyPermanentFailure: 0
        case .staleOrConflictRisk: 1
        case .reviewBeforeReplay: 2
        case .safeToReplay: 3
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        OfflineQueueAiL10n.string("oq_ai.risk.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> OfflineQueueAiRiskLevel? {
        guard let norm = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !norm.isEmpty else { return nil }
        if let exact = Self(rawValue: norm) {
            return exact
        }
        if norm.contains("permanent") || norm.contains("exhaust") {
            return .likelyPermanentFailure
        }
        if norm.contains("stale") || norm.contains("conflict") {
            return .staleOrConflictRisk
        }
        if norm.contains("review") || norm.contains("destructive") || norm.contains("auth") {
            return .reviewBeforeReplay
        }
        if norm.contains("safe") {
            return .safeToReplay
        }
        return nil
    }
}

/// Recommended next operator action for an offline mutation item.
public enum OfflineQueueAiRecommendedAction: String, Codable, Sendable, Equatable, CaseIterable, Identifiable {
    case retryNow = "retry_now"
    case reviewThenRetry = "review_then_retry"
    case discardDuplicateOrStale = "discard_duplicate_or_stale"
    case reauthThenRetry = "reauth_then_retry"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        OfflineQueueAiL10n.string("oq_ai.action.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> OfflineQueueAiRecommendedAction? {
        guard let norm = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !norm.isEmpty else { return nil }
        if let exact = Self(rawValue: norm) {
            return exact
        }
        if norm.contains("reauth") || norm.contains("oauth") || norm.contains("login") {
            return .reauthThenRetry
        }
        if norm.contains("discard") || norm.contains("drop") || norm.contains("stale") {
            return .discardDuplicateOrStale
        }
        if norm.contains("review") {
            return .reviewThenRetry
        }
        if norm.contains("retry") {
            return .retryNow
        }
        return nil
    }
}

/// Supported output languages for queue audit reports and catch-up outreach drafts.
public enum OfflineQueueAiLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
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
        case .zhHans: "简体中文"
        case .en: "English"
        case .ja: "日本語"
        case .ko: "한국어"
        case .de: "Deutsch"
        case .fr: "Français"
        case .es: "Español"
        }
    }

    public var aiLanguageCode: String {
        switch self {
        case .zhHans: "zh-CN"
        default: rawValue
        }
    }

    public var translationTargetLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: rawValue)
    }

    public static func from(code: String) -> OfflineQueueAiLanguage {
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

/// Bilingual diagnostic finding for a single `OfflineMutationItem`.
public struct OfflineQueueAiItemFinding: Codable, Sendable, Equatable, Identifiable {
    public var id: String { itemId }
    public let itemId: String
    public let kind: OfflineMutationKind
    public let status: OfflineMutationStatus
    public let accountId: String
    public let accountName: String
    public let folderPath: String
    public let originalSubject: String
    public let translatedSubject: String
    public let isDestructive: Bool
    public let riskLevel: OfflineQueueAiRiskLevel
    public let recommendedAction: OfflineQueueAiRecommendedAction
    public let rootCauseHeadline: String
    public let bilingualExplanation: String
    public let conflictHint: String
    public let attempts: UInt32
    public let maxAttempts: UInt32
    public let lastError: String?

    public init(
        itemId: String,
        kind: OfflineMutationKind,
        status: OfflineMutationStatus,
        accountId: String,
        accountName: String,
        folderPath: String,
        originalSubject: String,
        translatedSubject: String,
        isDestructive: Bool,
        riskLevel: OfflineQueueAiRiskLevel,
        recommendedAction: OfflineQueueAiRecommendedAction,
        rootCauseHeadline: String,
        bilingualExplanation: String,
        conflictHint: String,
        attempts: UInt32,
        maxAttempts: UInt32,
        lastError: String? = nil
    ) {
        self.itemId = itemId
        self.kind = kind
        self.status = status
        self.accountId = accountId
        self.accountName = accountName
        self.folderPath = folderPath
        self.originalSubject = originalSubject
        self.translatedSubject = translatedSubject
        self.isDestructive = isDestructive
        self.riskLevel = riskLevel
        self.recommendedAction = recommendedAction
        self.rootCauseHeadline = rootCauseHeadline
        self.bilingualExplanation = bilingualExplanation
        self.conflictHint = conflictHint
        self.attempts = attempts
        self.maxAttempts = maxAttempts
        self.lastError = lastError
    }
}

/// One recommended replay phase ordering safe reversible mutations ahead of risky ones.
public struct OfflineQueueAiReplayPhase: Codable, Sendable, Equatable, Identifiable {
    public var id: Int { phaseNumber }
    public let phaseNumber: Int
    public let title: String
    public let rationale: String
    public let itemIds: [String]

    public init(
        phaseNumber: Int,
        title: String,
        rationale: String,
        itemIds: [String]
    ) {
        self.phaseNumber = phaseNumber
        self.title = title
        self.rationale = rationale
        self.itemIds = itemIds
    }
}

/// Deterministic fact-guard verification summary for AI queue audit outputs.
public struct OfflineQueueAiFactCheck: Codable, Sendable, Equatable {
    public let passed: Bool
    public let verifiedItemCount: Int
    public let destructiveGuardEnforced: Bool
    public let warnings: [String]

    public init(
        passed: Bool,
        verifiedItemCount: Int,
        destructiveGuardEnforced: Bool,
        warnings: [String]
    ) {
        self.passed = passed
        self.verifiedItemCount = verifiedItemCount
        self.destructiveGuardEnforced = destructiveGuardEnforced
        self.warnings = warnings
    }
}

/// Full offline queue conflict & safe-replay audit report.
public struct OfflineQueueAiAuditReport: Codable, Sendable, Equatable {
    public let generatedAtTs: Int64
    public let usedLiveAi: Bool
    public var isFromCache: Bool
    public let summaryHeadline: String
    public let summaryNarrative: String
    public let findings: [OfflineQueueAiItemFinding]
    public let replayPhases: [OfflineQueueAiReplayPhase]
    public let factCheck: OfflineQueueAiFactCheck
    public let isDemoData: Bool

    public init(
        generatedAtTs: Int64,
        usedLiveAi: Bool,
        isFromCache: Bool = false,
        summaryHeadline: String,
        summaryNarrative: String,
        findings: [OfflineQueueAiItemFinding],
        replayPhases: [OfflineQueueAiReplayPhase],
        factCheck: OfflineQueueAiFactCheck,
        isDemoData: Bool
    ) {
        self.generatedAtTs = generatedAtTs
        self.usedLiveAi = usedLiveAi
        self.isFromCache = isFromCache
        self.summaryHeadline = summaryHeadline
        self.summaryNarrative = summaryNarrative
        self.findings = findings
        self.replayPhases = replayPhases
        self.factCheck = factCheck
        self.isDemoData = isDemoData
    }

    public var safeCount: Int {
        findings.filter { $0.riskLevel == .safeToReplay }.count
    }

    public var reviewCount: Int {
        findings.filter { $0.riskLevel == .reviewBeforeReplay }.count
    }

    public var conflictCount: Int {
        findings.filter { $0.riskLevel == .staleOrConflictRisk }.count
    }

    public var permanentFailureCount: Int {
        findings.filter { $0.riskLevel == .likelyPermanentFailure }.count
    }

    public var safeItemIds: [String] {
        findings
            .filter { $0.riskLevel == .safeToReplay && !$0.isDestructive && $0.kind != .deleteMessage }
            .map(\.itemId)
    }

    public var riskyOrDestructiveCount: Int {
        max(0, findings.count - safeItemIds.count)
    }

    public var topRiskFindings: [OfflineQueueAiItemFinding] {
        findings.sorted { lhs, rhs in
            if lhs.isDestructive != rhs.isDestructive {
                return lhs.isDestructive && !rhs.isDestructive
            }
            if lhs.riskLevel.severityRank != rhs.riskLevel.severityRank {
                return lhs.riskLevel.severityRank < rhs.riskLevel.severityRank
            }
            return lhs.attempts > rhs.attempts
        }
    }
}

/// Generated catch-up explanation draft with mother-tongue back-translation.
public struct OfflineQueueAiCatchUpDraft: Codable, Sendable, Equatable {
    public let language: OfflineQueueAiLanguage
    public let subject: String
    public let body: String
    public let backTranslationSubject: String
    public let backTranslationBody: String
    public let usedLiveAi: Bool
    public var isFromCache: Bool
    public let isDemoData: Bool

    public init(
        language: OfflineQueueAiLanguage,
        subject: String,
        body: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        usedLiveAi: Bool,
        isFromCache: Bool = false,
        isDemoData: Bool
    ) {
        self.language = language
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.usedLiveAi = usedLiveAi
        self.isFromCache = isFromCache
        self.isDemoData = isDemoData
    }
}

/// Left-pane risk filter in Tab 1 of the Studio sheet.
public enum OfflineQueueAiRiskFilter: String, Sendable, CaseIterable, Identifiable {
    case all
    case safeToReplay = "safe_to_replay"
    case reviewBeforeReplay = "review_before_replay"
    case staleOrConflictRisk = "stale_or_conflict_risk"
    case likelyPermanentFailure = "likely_permanent_failure"

    public var id: String { rawValue }

    public func matches(_ finding: OfflineQueueAiItemFinding) -> Bool {
        switch self {
        case .all: true
        case .safeToReplay: finding.riskLevel == .safeToReplay
        case .reviewBeforeReplay: finding.riskLevel == .reviewBeforeReplay
        case .staleOrConflictRisk: finding.riskLevel == .staleOrConflictRisk
        case .likelyPermanentFailure: finding.riskLevel == .likelyPermanentFailure
        }
    }
}

/// Document mode in Tab 2 of the Studio sheet.
public enum OfflineQueueAiReportMode: String, Sendable, CaseIterable, Identifiable {
    case auditMarkdown = "audit_markdown"
    case catchUpNote = "catch_up_note"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        OfflineQueueAiL10n.string("oq_ai.reports.mode.\(rawValue)", localeCode: localeCode)
    }
}
