import Foundation
import PlumeModels

/// Preferred bilingual reply tone configured per Workspace Space.
public enum WorkspaceSpaceReplyTone: String, CaseIterable, Identifiable, Codable, Sendable {
    case executive
    case formal
    case warm
    case concise

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        WorkspaceSpaceAiL10n.string("spaces_ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public func promptHint(localeCode: String) -> String {
        WorkspaceSpaceAiL10n.string("spaces_ai.tone.\(rawValue).hint", localeCode: localeCode)
    }
}

/// Cross-language communication and translation policy persisted per Workspace Space.
public struct WorkspaceSpaceLanguagePolicy: Codable, Equatable, Hashable, Sendable, Identifiable {
    public static let supportedTargetLanguageCodes: [String] = [
        "auto", "zh-Hans", "en", "ja", "ko", "fr", "de", "es",
    ]

    public static let curatedGlossaryTags: [String] = [
        "General",
        "APAC Client",
        "Legal & SaaS",
        "Finance",
        "Engineering",
        "Personal",
    ]

    public var id: String { spaceId }
    public var spaceId: String
    public var defaultTargetLanguage: String
    public var preferredReplyTone: WorkspaceSpaceReplyTone
    public var autoTranslateListPreviews: Bool
    public var glossaryDomainTag: String
    public var bilingualNameEn: String
    public var bilingualNameZh: String
    public var updatedAtTs: Int64

    public init(
        spaceId: String,
        defaultTargetLanguage: String = "auto",
        preferredReplyTone: WorkspaceSpaceReplyTone = .formal,
        autoTranslateListPreviews: Bool = true,
        glossaryDomainTag: String = "General",
        bilingualNameEn: String = "",
        bilingualNameZh: String = "",
        updatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.spaceId = spaceId
        self.defaultTargetLanguage = Self.normalizeTargetLanguage(defaultTargetLanguage)
        self.preferredReplyTone = preferredReplyTone
        self.autoTranslateListPreviews = autoTranslateListPreviews
        let trimmedGlossary = glossaryDomainTag.trimmingCharacters(in: .whitespacesAndNewlines)
        self.glossaryDomainTag = trimmedGlossary.isEmpty ? "General" : trimmedGlossary
        self.bilingualNameEn = bilingualNameEn.trimmingCharacters(in: .whitespacesAndNewlines)
        self.bilingualNameZh = bilingualNameZh.trimmingCharacters(in: .whitespacesAndNewlines)
        self.updatedAtTs = updatedAtTs
    }

    public static func normalizeTargetLanguage(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.caseInsensitiveCompare("auto") == .orderedSame {
            return "auto"
        }
        let lower = trimmed.replacingOccurrences(of: "_", with: "-").lowercased()
        if lower == "zh" || lower.hasPrefix("zh-hans") || lower.hasPrefix("zh-cn") || lower.hasPrefix("zh-sg") {
            return "zh-Hans"
        }
        for code in supportedTargetLanguageCodes where code != "auto" {
            if lower == code.lowercased() || lower.hasPrefix(code.lowercased() + "-") {
                return code
            }
        }
        return "auto"
    }

    public func localizedTargetLanguageName(localeCode: String) -> String {
        WorkspaceSpaceAiL10n.languageDisplayName(code: defaultTargetLanguage, localeCode: localeCode)
    }

    public func localizedGlossaryTag(localeCode: String) -> String {
        WorkspaceSpaceAiL10n.glossaryTagDisplayName(glossaryDomainTag, localeCode: localeCode)
    }

    public func preferredDisplayName(localeCode: String, fallback: String) -> String {
        let primary = WorkspaceSpaceAiL10n.isChineseLocale(localeCode) ? bilingualNameZh : bilingualNameEn
        if !primary.isEmpty { return primary }
        let secondary = WorkspaceSpaceAiL10n.isChineseLocale(localeCode) ? bilingualNameEn : bilingualNameZh
        return secondary.isEmpty ? fallback : secondary
    }
}

/// Severity classification for cross-space hygiene audit findings.
public enum WorkspaceSpaceAuditSeverity: String, CaseIterable, Codable, Sendable {
    case high
    case medium
    case info

    public func localizedTitle(localeCode: String) -> String {
        WorkspaceSpaceAiL10n.string("spaces_ai.severity.\(rawValue)", localeCode: localeCode)
    }
}

/// Deterministic portfolio audit finding categories.
public enum WorkspaceSpaceAuditKind: String, CaseIterable, Codable, Sendable {
    case unassignedAccount
    case personalWorkMix
    case emptySpace
    case duplicateCoverage
    case missingLanguagePolicy

    public var systemImage: String {
        switch self {
        case .unassignedAccount: return "person.crop.circle.badge.exclamationmark"
        case .personalWorkMix: return "exclamationmark.shield.fill"
        case .emptySpace: return "square.dashed"
        case .duplicateCoverage: return "square.on.square"
        case .missingLanguagePolicy: return "character.book.closed"
        }
    }
}

/// Actionable hygiene audit item produced by `WorkspaceSpaceAiEngine`.
public struct WorkspaceSpaceAuditFinding: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var kind: WorkspaceSpaceAuditKind
    public var severity: WorkspaceSpaceAuditSeverity
    public var spaceId: String?
    public var accountId: String?
    public var suggestedSpaceId: String?
    public var title: String
    public var detail: String
    public var recommendedActionLabel: String

    public init(
        id: String,
        kind: WorkspaceSpaceAuditKind,
        severity: WorkspaceSpaceAuditSeverity,
        spaceId: String? = nil,
        accountId: String? = nil,
        suggestedSpaceId: String? = nil,
        title: String,
        detail: String,
        recommendedActionLabel: String
    ) {
        self.id = id
        self.kind = kind
        self.severity = severity
        self.spaceId = spaceId
        self.accountId = accountId
        self.suggestedSpaceId = suggestedSpaceId
        self.title = title
        self.detail = detail
        self.recommendedActionLabel = recommendedActionLabel
    }
}

/// Portfolio-level workspace audit summary with deterministic hygiene score (0–100).
public struct WorkspaceSpaceAuditReport: Codable, Equatable, Sendable {
    public var hygieneScore: Int
    public var totalSpaces: Int
    public var coveredAccountCount: Int
    public var totalAccountCount: Int
    public var policyConfiguredCount: Int
    public var findings: [WorkspaceSpaceAuditFinding]
    public var summaryText: String

    public init(
        hygieneScore: Int,
        totalSpaces: Int,
        coveredAccountCount: Int,
        totalAccountCount: Int,
        policyConfiguredCount: Int,
        findings: [WorkspaceSpaceAuditFinding],
        summaryText: String
    ) {
        self.hygieneScore = max(0, min(100, hygieneScore))
        self.totalSpaces = totalSpaces
        self.coveredAccountCount = coveredAccountCount
        self.totalAccountCount = totalAccountCount
        self.policyConfiguredCount = policyConfiguredCount
        self.findings = findings
        self.summaryText = summaryText
    }

    public var unassignedCount: Int {
        findings.filter { $0.kind == .unassignedAccount }.count
    }

    public var mixRiskCount: Int {
        findings.filter { $0.kind == .personalWorkMix }.count
    }

    public var missingPolicyCount: Int {
        findings.filter { $0.kind == .missingLanguagePolicy }.count
    }

    public var structuralIssueCount: Int {
        findings.filter { $0.kind == .emptySpace || $0.kind == .duplicateCoverage }.count
    }
}

/// Grounded bilingual Workspace Space blueprint compiled from natural language.
public struct WorkspaceSpaceAiBlueprint: Codable, Equatable, Sendable {
    public var nameEn: String
    public var nameZh: String
    public var iconName: String
    public var colorHex: String
    public var matchedAccountIds: [String]
    public var unmatchedAccountHints: [String]
    public var focusQuietHint: Bool
    public var defaultSignatureHint: String?
    public var policy: WorkspaceSpaceLanguagePolicy
    public var rationaleTarget: String
    public var rationaleBackTranslation: String
    public var reasoningTrace: String?
    public var isDemoFallback: Bool
    public var fromCache: Bool

    public init(
        nameEn: String,
        nameZh: String,
        iconName: String,
        colorHex: String,
        matchedAccountIds: [String],
        unmatchedAccountHints: [String] = [],
        focusQuietHint: Bool,
        defaultSignatureHint: String? = nil,
        policy: WorkspaceSpaceLanguagePolicy,
        rationaleTarget: String,
        rationaleBackTranslation: String,
        reasoningTrace: String? = nil,
        isDemoFallback: Bool = false,
        fromCache: Bool = false
    ) {
        self.nameEn = nameEn
        self.nameZh = nameZh
        self.iconName = WorkspaceSpaceEngine.normalizeIconName(iconName)
        self.colorHex = WorkspaceSpaceEngine.normalizeColorHex(colorHex)
        self.matchedAccountIds = WorkspaceSpaceEngine.normalizeAccountIds(matchedAccountIds)
        self.unmatchedAccountHints = unmatchedAccountHints
        self.focusQuietHint = focusQuietHint
        let trimmedSig = defaultSignatureHint?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.defaultSignatureHint = (trimmedSig?.isEmpty == false) ? trimmedSig : nil
        self.policy = policy
        self.rationaleTarget = rationaleTarget
        self.rationaleBackTranslation = rationaleBackTranslation
        self.reasoningTrace = reasoningTrace
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
    }

    public func preferredSpaceName(for localeCode: String) -> String {
        let primary = WorkspaceSpaceAiL10n.isChineseLocale(localeCode) ? nameZh : nameEn
        if !primary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return primary
        }
        return nameEn.isEmpty ? nameZh : nameEn
    }
}

/// Side-by-side EN/ZH Workspace Operating Brief generated from real spaces and accounts.
public struct WorkspaceSpaceHandoverBrief: Codable, Equatable, Sendable {
    public var targetLanguage: TranslationTargetLanguage
    public var briefTargetMarkdown: String
    public var briefBackTranslationMarkdown: String
    public var reasoningTrace: String?
    public var verifiedSpaceCount: Int
    public var verifiedAccountCount: Int
    public var isDemoFallback: Bool
    public var fromCache: Bool

    public init(
        targetLanguage: TranslationTargetLanguage,
        briefTargetMarkdown: String,
        briefBackTranslationMarkdown: String,
        reasoningTrace: String? = nil,
        verifiedSpaceCount: Int,
        verifiedAccountCount: Int,
        isDemoFallback: Bool = false,
        fromCache: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.briefTargetMarkdown = briefTargetMarkdown
        self.briefBackTranslationMarkdown = briefBackTranslationMarkdown
        self.reasoningTrace = reasoningTrace
        self.verifiedSpaceCount = verifiedSpaceCount
        self.verifiedAccountCount = verifiedAccountCount
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
    }
}

/// Curated quick-start natural-language templates for the Workspace AI Architect.
public enum WorkspaceSpaceQuickTemplateKind: String, CaseIterable, Identifiable, Sendable {
    case apacClientDesk = "apac_client_desk"
    case executiveFocus = "executive_focus"
    case euVendorOps = "eu_vendor_ops"
    case personalWorkSplit = "personal_work_split"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .apacClientDesk: return "globe.asia.australia.fill"
        case .executiveFocus: return "briefcase.fill"
        case .euVendorOps: return "eurosign.circle.fill"
        case .personalWorkSplit: return "person.crop.rectangle.stack.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        WorkspaceSpaceAiL10n.string("spaces_ai.template.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedPrompt(localeCode: String) -> String {
        WorkspaceSpaceAiL10n.string("spaces_ai.template.\(rawValue).prompt", localeCode: localeCode)
    }
}
