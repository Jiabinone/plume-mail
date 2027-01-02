import Foundation
import PlumeModels

/// Active tab inside the Contact Groups AI Studio modal sheet.
public enum ContactGroupAiStudioTab: String, Codable, CaseIterable, Identifiable, Sendable, Equatable {
    case architect
    case broadcast

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ContactGroupsAiL10n.string("groups_ai.studio.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// Output format for cross-language group broadcast announcements.
public enum ContactGroupAiBroadcastFormat: String, Codable, CaseIterable, Identifiable, Sendable, Equatable {
    case dualLanguage
    case targetWithBackTranslation
    case localizedSingle

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ContactGroupsAiL10n.string("groups_ai.format.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ContactGroupsAiL10n.string("groups_ai.format.\(rawValue).desc", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .dualLanguage:
            return "Write a clean dual-language announcement containing BOTH a crisp English section and a natural Simplified Chinese section (or target language + English bridge) separated by a subtle divider."
        case .targetWithBackTranslation:
            return "Write the email subject and body in the target language only, and provide an accurate sender-language back-translation summary for verification."
        case .localizedSingle:
            return "Write a single idiomatic, culturally calibrated edition strictly in the chosen target language."
        }
    }
}

/// Tone preset for group announcements.
public enum ContactGroupAiBroadcastTone: String, Codable, CaseIterable, Identifiable, Sendable, Equatable {
    case executive
    case partnerWarm
    case formalNotice
    case conciseUpdate

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ContactGroupsAiL10n.string("groups_ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .executive:
            return "Executive BLUF style: lead with the decision/milestone, structured bullets, crisp timeline."
        case .partnerWarm:
            return "Warm partner tone: appreciative, collaborative, relationship-forward while staying clear."
        case .formalNotice:
            return "Formal notice tone: courteous, precise, policy/schedule accurate with zero ambiguity."
        case .conciseUpdate:
            return "Ultra-concise update: scannable 3-4 bullet summary respecting busy readers."
        }
    }
}

/// Severity level for deterministic cross-language audience & privacy findings.
public enum ContactGroupAiAuditSeverity: String, Codable, CaseIterable, Sendable, Equatable, Comparable {
    case high
    case medium
    case info

    private var sortRank: Int {
        switch self {
        case .high: 0
        case .medium: 1
        case .info: 2
        }
    }

    public static func < (lhs: ContactGroupAiAuditSeverity, rhs: ContactGroupAiAuditSeverity) -> Bool {
        lhs.sortRank < rhs.sortRank
    }

    public func localizedTitle(localeCode: String) -> String {
        ContactGroupsAiL10n.string("groups_ai.severity.\(rawValue)", localeCode: localeCode)
    }
}

/// Deterministic hygiene & cross-language audience audit categories.
public enum ContactGroupAiAuditKind: String, Codable, CaseIterable, Sendable, Equatable {
    case externalMultiDomainExposed
    case mixedLanguageAudience
    case oversizedGroup
    case singleMemberGroup
    case missingDisplayNames
}

/// Language breakdown bucket across a group or full portfolio.
public struct ContactGroupAiLanguageBucket: Identifiable, Codable, Equatable, Sendable, Hashable {
    public var id: String { languageCode }
    public let languageCode: String
    public let displayName: String
    public let memberCount: Int

    public init(languageCode: String, displayName: String, memberCount: Int) {
        self.languageCode = languageCode
        self.displayName = displayName
        self.memberCount = max(0, memberCount)
    }
}

/// Single prioritized finding emitted by `ContactGroupsAiEngine.auditPortfolio`.
public struct ContactGroupAiAuditFinding: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let groupId: UUID
    public let groupHandle: String
    public let kind: ContactGroupAiAuditKind
    public let severity: ContactGroupAiAuditSeverity
    public let title: String
    public let detail: String
    public let canAutoSwitchToBcc: Bool

    public init(
        id: String,
        groupId: UUID,
        groupHandle: String,
        kind: ContactGroupAiAuditKind,
        severity: ContactGroupAiAuditSeverity,
        title: String,
        detail: String,
        canAutoSwitchToBcc: Bool
    ) {
        self.id = id
        self.groupId = groupId
        self.groupHandle = groupHandle
        self.kind = kind
        self.severity = severity
        self.title = title
        self.detail = detail
        self.canAutoSwitchToBcc = canAutoSwitchToBcc
    }
}

/// Portfolio-wide audience & BCC privacy readiness report.
public struct ContactGroupAiPortfolioAudit: Codable, Equatable, Sendable {
    public let hygieneScore: Int
    public let totalGroups: Int
    public let totalMembers: Int
    public let externalExposedCount: Int
    public let mixedLanguageGroupCount: Int
    public let languageBuckets: [ContactGroupAiLanguageBucket]
    public let findings: [ContactGroupAiAuditFinding]
    public let summaryText: String

    public init(
        hygieneScore: Int,
        totalGroups: Int,
        totalMembers: Int,
        externalExposedCount: Int,
        mixedLanguageGroupCount: Int,
        languageBuckets: [ContactGroupAiLanguageBucket],
        findings: [ContactGroupAiAuditFinding],
        summaryText: String
    ) {
        self.hygieneScore = min(100, max(0, hygieneScore))
        self.totalGroups = totalGroups
        self.totalMembers = totalMembers
        self.externalExposedCount = externalExposedCount
        self.mixedLanguageGroupCount = mixedLanguageGroupCount
        self.languageBuckets = languageBuckets
        self.findings = findings
        self.summaryText = summaryText
    }
}

/// Grounded AI-generated smart group blueprint ready for 1-click save.
public struct ContactGroupAiBlueprint: Codable, Equatable, Sendable {
    public var name: String
    public var handle: String
    public var color: ContactGroupColor
    public var recommendedRole: ContactGroupDefaultRole
    public var groundedMembers: [String]
    public var droppedHallucinatedCount: Int
    public var languageSummary: String
    public var rationaleTarget: String
    public var rationaleBackTranslation: String
    public var reasoningTrace: String?
    public var isDemoFallback: Bool
    public var fromCache: Bool

    public init(
        name: String,
        handle: String,
        color: ContactGroupColor,
        recommendedRole: ContactGroupDefaultRole,
        groundedMembers: [String],
        droppedHallucinatedCount: Int = 0,
        languageSummary: String = "",
        rationaleTarget: String = "",
        rationaleBackTranslation: String = "",
        reasoningTrace: String? = nil,
        isDemoFallback: Bool = false,
        fromCache: Bool = false
    ) {
        self.name = name
        self.handle = handle
        self.color = color
        self.recommendedRole = recommendedRole
        self.groundedMembers = groundedMembers
        self.droppedHallucinatedCount = max(0, droppedHallucinatedCount)
        self.languageSummary = languageSummary
        self.rationaleTarget = rationaleTarget
        self.rationaleBackTranslation = rationaleBackTranslation
        self.reasoningTrace = reasoningTrace
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
    }
}

/// Generated bilingual group broadcast draft with Fact Guard & Glossary verification.
public struct ContactGroupAiBroadcastDraft: Codable, Equatable, Sendable {
    public var groupId: UUID
    public var groupHandle: String
    public var targetLanguage: String
    public var format: ContactGroupAiBroadcastFormat
    public var tone: ContactGroupAiBroadcastTone
    public var subjectTarget: String
    public var bodyTarget: String
    public var backTranslationSummary: String
    public var factGuardPassed: Bool
    public var unmatchedTokens: [String]
    public var glossaryAppliedCount: Int
    public var reasoningTrace: String?
    public var isDemoFallback: Bool
    public var fromCache: Bool

    public init(
        groupId: UUID,
        groupHandle: String,
        targetLanguage: String,
        format: ContactGroupAiBroadcastFormat,
        tone: ContactGroupAiBroadcastTone,
        subjectTarget: String,
        bodyTarget: String,
        backTranslationSummary: String,
        factGuardPassed: Bool,
        unmatchedTokens: [String] = [],
        glossaryAppliedCount: Int = 0,
        reasoningTrace: String? = nil,
        isDemoFallback: Bool = false,
        fromCache: Bool = false
    ) {
        self.groupId = groupId
        self.groupHandle = groupHandle
        self.targetLanguage = targetLanguage
        self.format = format
        self.tone = tone
        self.subjectTarget = subjectTarget
        self.bodyTarget = bodyTarget
        self.backTranslationSummary = backTranslationSummary
        self.factGuardPassed = factGuardPassed
        self.unmatchedTokens = unmatchedTokens
        self.glossaryAppliedCount = max(0, glossaryAppliedCount)
        self.reasoningTrace = reasoningTrace
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
    }
}

/// Localized quick-start prompt chip for Smart Group Architect.
public struct ContactGroupAiQuickPrompt: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let prompt: String
    public let systemImage: String

    public init(id: String, title: String, prompt: String, systemImage: String) {
        self.id = id
        self.title = title
        self.prompt = prompt
        self.systemImage = systemImage
    }
}

/// Versioned SQLite KV cache envelope for 6-hour persistence.
public struct ContactGroupAiCacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    public let version: Int
    public let cachedAtTs: Int64
    public let payload: Payload

    public init(version: Int, cachedAtTs: Int64, payload: Payload) {
        self.version = version
        self.cachedAtTs = cachedAtTs
        self.payload = payload
    }
}
