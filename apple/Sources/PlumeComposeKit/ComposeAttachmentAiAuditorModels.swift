import Foundation
import PlumeModels

/// Tone styles supported by the Compose Attachment Bilingual Cover-Note Studio.
public enum ComposeAttachmentAiTone: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case executive
    case clientFriendly = "client_friendly"
    case legalFormal = "legal_formal"
    case concise

    public var id: String { rawValue }

    public var polishStyle: ComposePolishStyle {
        switch self {
        case .executive, .legalFormal:
            return .professional
        case .clientFriendly:
            return .polite
        case .concise:
            return .concise
        }
    }

    public var translationTone: String {
        switch self {
        case .executive: return "formal"
        case .clientFriendly: return "friendly"
        case .legalFormal: return "legal"
        case .concise: return "concise"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeAttachmentAiAuditorL10n.string("attach_ai.tone.\(rawValue)", localeCode: localeCode)
    }
}

/// Target recipient language choice for attachment cover notes and filename localization.
public enum ComposeAttachmentAiTargetLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case auto = "auto"
    case en = "en"
    case zhHans = "zh-Hans"
    case ja = "ja"
    case ko = "ko"
    case fr = "fr"
    case de = "de"
    case es = "es"

    public var id: String { rawValue }

    public var translationTarget: TranslationTargetLanguage? {
        switch self {
        case .auto: return nil
        case .en: return .en
        case .zhHans: return .zhHans
        case .ja: return .ja
        case .ko: return .ko
        case .fr: return .fr
        case .de: return .de
        case .es: return .es
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        if let target = translationTarget {
            return target.nativeName
        }
        return ComposeAttachmentAiAuditorL10n.string("attach_ai.lang.auto", localeCode: localeCode)
    }

    public func resolvedTarget(recommended: TranslationTargetLanguage) -> TranslationTargetLanguage {
        translationTarget ?? recommended
    }
}

/// Severity levels for deterministic pre-send attachment package audit findings.
public enum ComposeAttachmentAiFindingSeverity: String, Codable, Sendable, Comparable, CaseIterable, Equatable, Hashable {
    case high
    case medium
    case info

    private var rank: Int {
        switch self {
        case .high: return 0
        case .medium: return 1
        case .info: return 2
        }
    }

    public static func < (lhs: ComposeAttachmentAiFindingSeverity, rhs: ComposeAttachmentAiFindingSeverity) -> Bool {
        lhs.rank < rhs.rank
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeAttachmentAiAuditorL10n.string("attach_ai.severity.\(rawValue)", localeCode: localeCode)
    }
}

/// Categories of deterministic pre-send attachment package findings.
public enum ComposeAttachmentAiFindingKind: String, Codable, Sendable, CaseIterable, Equatable, Hashable {
    case missingReference = "missing_reference"
    case internalDraftFilename = "internal_draft_filename"
    case nonAsciiFilename = "non_ascii_filename"
    case sizeLimitRisk = "size_limit_risk"
    case privacyPending = "privacy_pending"
    case duplicateStem = "duplicate_stem"

    public var sfSymbol: String {
        switch self {
        case .missingReference: return "doc.questionmark.fill"
        case .internalDraftFilename: return "tag.slash.fill"
        case .nonAsciiFilename: return "character.book.closed.fill"
        case .sizeLimitRisk: return "externaldrive.badge.exclamationmark"
        case .privacyPending: return "lock.trianglebadge.exclamationmark.fill"
        case .duplicateStem: return "doc.on.doc.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeAttachmentAiAuditorL10n.string("attach_ai.finding_kind.\(rawValue)", localeCode: localeCode)
    }
}

/// Overall readiness tier of the compose attachment package.
public enum ComposeAttachmentAiStatus: String, Codable, Sendable, Equatable, Hashable {
    case ready
    case polishRecommended = "polish_recommended"
    case actionRequired = "action_required"

    public func localizedTitle(localeCode: String) -> String {
        ComposeAttachmentAiAuditorL10n.string("attach_ai.status.\(rawValue)", localeCode: localeCode)
    }
}

/// Single deterministic audit finding with actionable remediation guidance.
public struct ComposeAttachmentAiFinding: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let kind: ComposeAttachmentAiFindingKind
    public let severity: ComposeAttachmentAiFindingSeverity
    public let attachmentFilename: String?
    public let title: String
    public let detail: String
    public let suggestedFix: String

    public init(
        id: String? = nil,
        kind: ComposeAttachmentAiFindingKind,
        severity: ComposeAttachmentAiFindingSeverity,
        attachmentFilename: String? = nil,
        title: String,
        detail: String,
        suggestedFix: String
    ) {
        self.id = id ?? "\(kind.rawValue):\(attachmentFilename ?? "pkg"):\(title)"
        self.kind = kind
        self.severity = severity
        self.attachmentFilename = attachmentFilename
        self.title = title
        self.detail = detail
        self.suggestedFix = suggestedFix
    }
}

/// Per-file bilingual deliverable summary and internationalized filename suggestion.
public struct ComposeAttachmentAiFileBrief: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let originalFilename: String
    public let suggestedInternationalFilename: String
    public let targetSummary: String
    public let backTranslationSummary: String
    public let sizeDisplay: String
    public let securityBadges: [String]

    public init(
        id: String? = nil,
        originalFilename: String,
        suggestedInternationalFilename: String,
        targetSummary: String,
        backTranslationSummary: String,
        sizeDisplay: String,
        securityBadges: [String]
    ) {
        self.id = id ?? originalFilename
        self.originalFilename = originalFilename
        self.suggestedInternationalFilename = suggestedInternationalFilename
        self.targetSummary = targetSummary
        self.backTranslationSummary = backTranslationSummary
        self.sizeDisplay = sizeDisplay
        self.securityBadges = securityBadges
    }

    public var hasRenameSuggestion: Bool {
        let orig = originalFilename.trimmingCharacters(in: .whitespacesAndNewlines)
        let sug = suggestedInternationalFilename.trimmingCharacters(in: .whitespacesAndNewlines)
        return !sug.isEmpty && sug.caseInsensitiveCompare(orig) != .orderedSame
    }
}

/// Deterministic factual verification ensuring all attached deliverables & counts appear accurately.
public struct ComposeAttachmentAiFactGuard: Codable, Sendable, Equatable, Hashable {
    public let expectedCount: Int
    public let referencedCount: Int
    public let missingFilenames: [String]
    public let unmatchedNumbers: [String]
    public let isVerified: Bool

    public init(
        expectedCount: Int,
        referencedCount: Int,
        missingFilenames: [String],
        unmatchedNumbers: [String],
        isVerified: Bool
    ) {
        self.expectedCount = max(0, expectedCount)
        self.referencedCount = max(0, referencedCount)
        self.missingFilenames = missingFilenames
        self.unmatchedNumbers = unmatchedNumbers
        self.isVerified = isVerified
    }
}

/// Deterministic pre-send attachment package audit report.
public struct ComposeAttachmentAiAuditReport: Codable, Sendable, Equatable {
    public let readinessScore: Int
    public let status: ComposeAttachmentAiStatus
    public let statusBadge: String
    public let detectedDraftLanguage: String
    public let recommendedTargetLanguage: String
    public let findings: [ComposeAttachmentAiFinding]
    public let summaryText: String

    public init(
        readinessScore: Int,
        status: ComposeAttachmentAiStatus,
        statusBadge: String,
        detectedDraftLanguage: String,
        recommendedTargetLanguage: String,
        findings: [ComposeAttachmentAiFinding],
        summaryText: String
    ) {
        self.readinessScore = min(100, max(0, readinessScore))
        self.status = status
        self.statusBadge = statusBadge
        self.detectedDraftLanguage = detectedDraftLanguage
        self.recommendedTargetLanguage = recommendedTargetLanguage
        self.findings = findings
        self.summaryText = summaryText
    }

    public var highRiskCount: Int {
        findings.filter { $0.severity == .high }.count
    }

    public var mediumRiskCount: Int {
        findings.filter { $0.severity == .medium }.count
    }

    public var missingReferenceCount: Int {
        findings.filter { $0.kind == .missingReference }.count
    }
}

/// Full AI bilingual attachment manifest and executive cover-note result.
public struct ComposeAttachmentAiStudioResult: Codable, Sendable, Equatable {
    public let targetLanguage: String
    public let tone: ComposeAttachmentAiTone
    public var coverNoteTarget: String
    public var coverNoteBackTranslation: String
    public let fileBriefs: [ComposeAttachmentAiFileBrief]
    public let factGuard: ComposeAttachmentAiFactGuard
    public let reasoningTrace: String?
    public let glossaryAppliedCount: Int
    public let generatedAtTs: Int64
    public let isDemoFallback: Bool
    public var isFromCache: Bool

    public init(
        targetLanguage: String,
        tone: ComposeAttachmentAiTone,
        coverNoteTarget: String,
        coverNoteBackTranslation: String,
        fileBriefs: [ComposeAttachmentAiFileBrief],
        factGuard: ComposeAttachmentAiFactGuard,
        reasoningTrace: String? = nil,
        glossaryAppliedCount: Int,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        isDemoFallback: Bool,
        isFromCache: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.coverNoteTarget = coverNoteTarget
        self.coverNoteBackTranslation = coverNoteBackTranslation
        self.fileBriefs = fileBriefs
        self.factGuard = factGuard
        self.reasoningTrace = reasoningTrace
        self.glossaryAppliedCount = max(0, glossaryAppliedCount)
        self.generatedAtTs = generatedAtTs
        self.isDemoFallback = isDemoFallback
        self.isFromCache = isFromCache
    }
}

/// Snapshot of image EXIF, watermark, and PDF encryption state for deterministic package auditing.
public struct ComposeAttachmentAiSecurityContext: Sendable, Equatable {
    public let cleanedImageIds: Set<UUID>
    public let uncleanedImageIds: Set<UUID>
    public let watermarkedIds: Set<UUID>
    public let unwatermarkedIds: Set<UUID>
    public let encryptedPdfIds: Set<UUID>
    public let unencryptedPdfIds: Set<UUID>

    public init(
        cleanedImageIds: Set<UUID> = [],
        uncleanedImageIds: Set<UUID> = [],
        watermarkedIds: Set<UUID> = [],
        unwatermarkedIds: Set<UUID> = [],
        encryptedPdfIds: Set<UUID> = [],
        unencryptedPdfIds: Set<UUID> = []
    ) {
        self.cleanedImageIds = cleanedImageIds
        self.uncleanedImageIds = uncleanedImageIds
        self.watermarkedIds = watermarkedIds
        self.unwatermarkedIds = unwatermarkedIds
        self.encryptedPdfIds = encryptedPdfIds
        self.unencryptedPdfIds = unencryptedPdfIds
    }
}

/// 6-hour SQLite KV cache wrapper for generated cover-note studio results.
public struct ComposeAttachmentAiCacheEnvelope: Codable, Sendable, Equatable {
    public static let ttlSeconds: Int64 = 6 * 3600

    public let savedAtTs: Int64
    public let result: ComposeAttachmentAiStudioResult

    public init(savedAtTs: Int64 = Int64(Date().timeIntervalSince1970), result: ComposeAttachmentAiStudioResult) {
        self.savedAtTs = savedAtTs
        self.result = result
    }

    public func isExpired(now: Date = Date()) -> Bool {
        let nowTs = Int64(now.timeIntervalSince1970)
        return (nowTs - savedAtTs) > Self.ttlSeconds
    }
}
