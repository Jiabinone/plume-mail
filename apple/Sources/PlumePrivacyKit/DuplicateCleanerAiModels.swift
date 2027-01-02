import Foundation
import PlumeModels

/// Seven-language export target supported by the Bilingual Safety Auditor Studio.
public typealias DuplicateAiExportLanguage = TranslationTargetLanguage

/// Safety verdict assigned to each duplicate message group by the AI Bilingual Safety Auditor.
public enum DuplicateAiSafetyVerdict: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case safeToPurge = "safe_to_purge"
    case reviewDivergence = "review_divergence"
    case bilingualOrContextKeep = "bilingual_or_context_keep"
    case legalOrStarredHold = "legal_or_starred_hold"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .safeToPurge: "checkmark.shield.fill"
        case .reviewDivergence: "exclamationmark.triangle.fill"
        case .bilingualOrContextKeep: "globe.badge.chevron.backward"
        case .legalOrStarredHold: "lock.shield.fill"
        }
    }

    public var isDefaultSafe: Bool {
        self == .safeToPurge
    }

    public func localizedTitle(localeCode: String) -> String {
        DuplicateCleanerAiL10n.string("dup_ai.verdict.\(rawValue)", localeCode: localeCode)
    }

    public func localizedShortLabel(localeCode: String) -> String {
        DuplicateCleanerAiL10n.string("dup_ai.verdict.\(rawValue).short", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> DuplicateAiSafetyVerdict {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        if let exact = DuplicateAiSafetyVerdict(rawValue: norm) {
            return exact
        }
        if norm.contains("legal") || norm.contains("starred") || norm.contains("hold") || norm.contains("protect") {
            return .legalOrStarredHold
        }
        if norm.contains("bilingual") || norm.contains("context") || norm.contains("language") {
            return .bilingualOrContextKeep
        }
        if norm.contains("review") || norm.contains("diverg") || norm.contains("size") || norm.contains("warn") {
            return .reviewDivergence
        }
        if norm.contains("safe") || norm.contains("purge") || norm.contains("mirror") {
            return .safeToPurge
        }
        return .reviewDivergence
    }
}

/// Filter pills for the Duplicate Cleaner AI Audit Studio.
public enum DuplicateAiGroupFilter: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case all = "all"
    case safeToPurge = "safe_to_purge"
    case review = "review"
    case hold = "hold"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        DuplicateCleanerAiL10n.string("dup_ai.filter.\(rawValue)", localeCode: localeCode)
    }

    public func matches(_ verdict: DuplicateAiSafetyVerdict) -> Bool {
        switch self {
        case .all: true
        case .safeToPurge: verdict == .safeToPurge
        case .review: verdict == .reviewDivergence || verdict == .bilingualOrContextKeep
        case .hold: verdict == .legalOrStarredHold
        }
    }
}

/// Studio workspace tab modes inside `DuplicateCleanerAiStudioSheetView`.
public enum DuplicateAiStudioTab: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case groupComparison = "group_comparison"
    case bilingualBrief = "bilingual_brief"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .groupComparison: "rectangle.split.2x1"
        case .bilingualBrief: "doc.text.magnifyingglass"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        DuplicateCleanerAiL10n.string("dup_ai.studio.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// Deterministic divergence signal tags attached to a duplicate message group.
public enum DuplicateAiDivergenceFlag: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case crossAccount = "cross_account"
    case crossFolder = "cross_folder"
    case starredRedundant = "starred_redundant"
    case unreadRedundant = "unread_redundant"
    case sizeDelta = "size_delta"
    case highValueKeyword = "high_value_keyword"
    case foreignOrMixedLanguage = "foreign_or_mixed_language"
    case identicalMirror = "identical_mirror"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .crossAccount: "person.2.fill"
        case .crossFolder: "folder.badge.questionmark"
        case .starredRedundant: "star.fill"
        case .unreadRedundant: "envelope.badge.fill"
        case .sizeDelta: "scalemass.fill"
        case .highValueKeyword: "doc.badge.gearshape.fill"
        case .foreignOrMixedLanguage: "character.book.closed.fill"
        case .identicalMirror: "equal.circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        DuplicateCleanerAiL10n.string("dup_ai.flag.\(rawValue)", localeCode: localeCode)
    }
}

/// Per-group semantic & bilingual safety finding inside `DuplicateAiAuditReport`.
public struct DuplicateAiGroupFinding: Identifiable, Codable, Sendable, Equatable {
    public var id: String { dedupKey }
    public let dedupKey: String
    public let verdict: DuplicateAiSafetyVerdict
    public let translatedSubject: String
    public let detectedLanguage: String
    public let rationale: String
    public let canonicalKeepNote: String
    public let divergenceFlags: [DuplicateAiDivergenceFlag]
    public let redundantCount: Int
    public let reclaimableBytes: UInt64

    public init(
        dedupKey: String,
        verdict: DuplicateAiSafetyVerdict,
        translatedSubject: String,
        detectedLanguage: String,
        rationale: String,
        canonicalKeepNote: String,
        divergenceFlags: [DuplicateAiDivergenceFlag],
        redundantCount: Int,
        reclaimableBytes: UInt64
    ) {
        self.dedupKey = dedupKey
        self.verdict = verdict
        self.translatedSubject = translatedSubject
        self.detectedLanguage = detectedLanguage
        self.rationale = rationale
        self.canonicalKeepNote = canonicalKeepNote
        self.divergenceFlags = divergenceFlags
        self.redundantCount = redundantCount
        self.reclaimableBytes = reclaimableBytes
    }
}

/// Deterministic Fact Guard verifying AI audit counts, dedup keys, and byte totals match `DuplicateScanReport`.
public struct DuplicateAiFactCheck: Codable, Sendable, Equatable {
    public let passed: Bool
    public let verifiedGroupCount: Int
    public let verifiedReclaimableBytes: UInt64
    public let warnings: [String]

    public init(
        passed: Bool,
        verifiedGroupCount: Int,
        verifiedReclaimableBytes: UInt64,
        warnings: [String] = []
    ) {
        self.passed = passed
        self.verifiedGroupCount = verifiedGroupCount
        self.verifiedReclaimableBytes = verifiedReclaimableBytes
        self.warnings = warnings
    }
}

/// Complete semantic & bilingual safety audit report for a `DuplicateScanReport`.
public struct DuplicateAiAuditReport: Codable, Sendable, Equatable {
    public let headline: String
    public let executiveSummary: String
    public let findings: [DuplicateAiGroupFinding]
    public let safeRedundantMessageIds: [String]
    public let safeReclaimableBytes: UInt64
    public let heldGroupCount: Int
    public let factCheck: DuplicateAiFactCheck
    public var isFromCache: Bool
    public let isDemoFallback: Bool
    public let generatedAtTs: Int64

    public var safeGroupCount: Int {
        findings.filter { $0.verdict == .safeToPurge }.count
    }

    public var reviewGroupCount: Int {
        findings.filter { $0.verdict == .reviewDivergence || $0.verdict == .bilingualOrContextKeep }.count
    }

    public var legalHoldGroupCount: Int {
        findings.filter { $0.verdict == .legalOrStarredHold }.count
    }

    public var bilingualTranslatedCount: Int {
        findings.filter { !$0.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }

    public func finding(for dedupKey: String) -> DuplicateAiGroupFinding? {
        findings.first { $0.dedupKey == dedupKey }
    }

    public init(
        headline: String,
        executiveSummary: String,
        findings: [DuplicateAiGroupFinding],
        safeRedundantMessageIds: [String],
        safeReclaimableBytes: UInt64,
        heldGroupCount: Int,
        factCheck: DuplicateAiFactCheck,
        isFromCache: Bool = false,
        isDemoFallback: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.headline = headline
        self.executiveSummary = executiveSummary
        self.findings = findings
        self.safeRedundantMessageIds = safeRedundantMessageIds
        self.safeReclaimableBytes = safeReclaimableBytes
        self.heldGroupCount = heldGroupCount
        self.factCheck = factCheck
        self.isFromCache = isFromCache
        self.isDemoFallback = isDemoFallback
        self.generatedAtTs = generatedAtTs
    }
}

/// 6-hour SQLite KV cache envelope stored via `translation.cache_set`.
public struct DuplicateAiCacheEnvelope: Codable, Sendable, Equatable {
    public static let currentVersion = 1
    public static let defaultTtlSeconds: Int64 = 6 * 3600

    public let version: Int
    public let createdAtTs: Int64
    public let expiresAtTs: Int64
    public let report: DuplicateAiAuditReport

    public init(
        version: Int = DuplicateAiCacheEnvelope.currentVersion,
        createdAtTs: Int64,
        expiresAtTs: Int64,
        report: DuplicateAiAuditReport
    ) {
        self.version = version
        self.createdAtTs = createdAtTs
        self.expiresAtTs = expiresAtTs
        self.report = report
    }
}
