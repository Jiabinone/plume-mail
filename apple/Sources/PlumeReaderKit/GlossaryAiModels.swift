import Foundation
import PlumeModels

/// Lightweight Sendable snapshot of the currently open email passed from the reader into
/// the AI Translation Glossary Architect & Live Fidelity Sandbox.
public struct GlossaryMessageContext: Sendable, Equatable {
    public let messageId: String
    public let subject: String
    public let sender: String
    public let bodyExcerpt: String
    public let detectedLanguageHint: String?

    public init(
        messageId: String,
        subject: String,
        sender: String,
        bodyExcerpt: String,
        detectedLanguageHint: String? = nil
    ) {
        self.messageId = messageId
        self.subject = subject
        self.sender = sender
        self.bodyExcerpt = bodyExcerpt
        self.detectedLanguageHint = detectedLanguageHint
    }
}

/// Scope for context-aware terminology mining.
public enum GlossaryMiningScope: String, CaseIterable, Identifiable, Codable, Sendable {
    case currentEmail = "current_email"
    case recentMailbox = "recent_mailbox"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .currentEmail: "envelope.open"
        case .recentMailbox: "tray.2"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        GlossaryAiL10n.string("glossary_ai.scope.\(rawValue)", localeCode: localeCode)
    }
}

/// Sub-tabs inside the collapsible AI Glossary Architect drawer.
public enum GlossaryArchitectTab: String, CaseIterable, Identifiable, Sendable {
    case mine = "mine"
    case domainPack = "domain_pack"
    case audit = "audit"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .mine: "text.magnifyingglass"
        case .domainPack: "wand.and.stars"
        case .audit: "checklist.checked"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        GlossaryAiL10n.string("glossary_ai.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// Semantic category for mined or generated glossary terms.
public enum GlossaryTermCategory: String, CaseIterable, Codable, Sendable, Hashable {
    case brand
    case acronym
    case technical
    case legalFinance = "legal_finance"
    case personOrg = "person_org"

    public var systemImage: String {
        switch self {
        case .brand: "tag"
        case .acronym: "textformat.abc"
        case .technical: "cpu"
        case .legalFinance: "building.columns"
        case .personOrg: "person.2"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        GlossaryAiL10n.string("glossary_ai.cat.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> GlossaryTermCategory {
        guard let raw else { return .technical }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "brand", "product":
            return .brand
        case "acronym", "abbreviation":
            return .acronym
        case "legal_finance", "legalfinance", "legal", "finance":
            return .legalFinance
        case "person_org", "personorg", "person", "org", "organization":
            return .personOrg
        default:
            return .technical
        }
    }
}

/// Extraction confidence tier for candidate glossary terms.
public enum GlossaryTermConfidence: String, Codable, Sendable, Hashable {
    case high
    case medium

    public func localizedTitle(localeCode: String) -> String {
        GlossaryAiL10n.string("glossary_ai.conf.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> GlossaryTermConfidence {
        guard let raw else { return .medium }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "high"
            ? .high
            : .medium
    }
}

/// Origin mode badge for mined terms, domain packs, audits, and sandbox results.
public enum GlossaryAiSourceMode: String, Codable, Sendable, Hashable {
    case ai
    case heuristic
    case demo
    case cached

    public func localizedTitle(localeCode: String) -> String {
        GlossaryAiL10n.string("glossary_ai.mode.\(rawValue)", localeCode: localeCode)
    }
}

/// Candidate terminology rule mined from mailbox content or generated from a domain brief.
public struct GlossaryTermCandidate: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public var source: String
    public var suggestedTarget: String
    public var preserveOriginal: Bool
    public var category: GlossaryTermCategory
    public var rationale: String
    public var sampleSnippet: String
    public var occurrenceCount: Int
    public var confidence: GlossaryTermConfidence
    public var alreadyInGlossary: Bool

    public init(
        source: String,
        suggestedTarget: String = "",
        preserveOriginal: Bool = true,
        category: GlossaryTermCategory = .technical,
        rationale: String = "",
        sampleSnippet: String = "",
        occurrenceCount: Int = 1,
        confidence: GlossaryTermConfidence = .high,
        alreadyInGlossary: Bool = false
    ) {
        let normalizedKey = source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.id = normalizedKey.isEmpty ? UUID().uuidString : normalizedKey
        self.source = source
        self.suggestedTarget = suggestedTarget
        self.preserveOriginal = preserveOriginal
        self.category = category
        self.rationale = rationale
        self.sampleSnippet = sampleSnippet
        self.occurrenceCount = max(1, occurrenceCount)
        self.confidence = confidence
        self.alreadyInGlossary = alreadyInGlossary
    }

    public var effectivePreserveOriginal: Bool {
        preserveOriginal || suggestedTarget.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func toGlossaryEntry() -> TranslationGlossaryEntry {
        TranslationGlossaryEntry(
            source: source.trimmingCharacters(in: .whitespacesAndNewlines),
            target: effectivePreserveOriginal ? "" : suggestedTarget.trimmingCharacters(in: .whitespacesAndNewlines),
            preserveOriginal: effectivePreserveOriginal,
            note: rationale.trimmingCharacters(in: .whitespacesAndNewlines),
            isEnabled: true
        )
    }
}

/// Result bundle for AI term mining or natural-language domain pack generation.
public struct GlossaryMiningResult: Codable, Sendable, Equatable {
    public var candidates: [GlossaryTermCandidate]
    public var sourceMode: GlossaryAiSourceMode
    public var summaryNote: String
    public var generatedAtTs: Int64

    public init(
        candidates: [GlossaryTermCandidate],
        sourceMode: GlossaryAiSourceMode,
        summaryNote: String = "",
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.candidates = candidates
        self.sourceMode = sourceMode
        self.summaryNote = summaryNote
        self.generatedAtTs = generatedAtTs
    }
}

/// Quick-chip preset brief for natural-language domain glossary pack generation.
public struct GlossaryDomainPresetBrief: Identifiable, Sendable, Hashable {
    public let id: String
    public let titleEn: String
    public let titleZh: String
    public let briefEn: String
    public let briefZh: String
    public let systemImage: String

    public init(
        id: String,
        titleEn: String,
        titleZh: String,
        briefEn: String,
        briefZh: String,
        systemImage: String
    ) {
        self.id = id
        self.titleEn = titleEn
        self.titleZh = titleZh
        self.briefEn = briefEn
        self.briefZh = briefZh
        self.systemImage = systemImage
    }

    public func localizedTitle(localeCode: String) -> String {
        localeCode.lowercased().hasPrefix("zh") ? titleZh : titleEn
    }

    public func localizedBrief(localeCode: String) -> String {
        localeCode.lowercased().hasPrefix("zh") ? briefZh : briefEn
    }
}

/// Severity level for glossary conflict and hygiene audit findings.
public enum GlossaryAuditSeverity: String, Codable, Sendable, Comparable {
    case critical
    case warning
    case info

    private var sortRank: Int {
        switch self {
        case .critical: 0
        case .warning: 1
        case .info: 2
        }
    }

    public static func < (lhs: GlossaryAuditSeverity, rhs: GlossaryAuditSeverity) -> Bool {
        lhs.sortRank < rhs.sortRank
    }

    public var systemImage: String {
        switch self {
        case .critical: "xmark.octagon.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .info: "info.circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        GlossaryAiL10n.string("glossary_ai.sev.\(rawValue)", localeCode: localeCode)
    }
}

/// Specific category of glossary hygiene or conflict issue.
public enum GlossaryAuditIssueKind: String, Codable, Sendable {
    case duplicateSource = "duplicate_source"
    case substringMasking = "substring_masking"
    case emptyTarget = "empty_target"
    case genericStopword = "generic_stopword"
    case inconsistentCase = "inconsistent_case"
    case literalDrift = "literal_drift"

    public func localizedTitle(localeCode: String) -> String {
        GlossaryAiL10n.string("glossary_ai.issue.\(rawValue)", localeCode: localeCode)
    }
}

/// Single actionable finding detected by the glossary auditor.
public struct GlossaryAuditIssue: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public var severity: GlossaryAuditSeverity
    public var kind: GlossaryAuditIssueKind
    public var affectedEntryIds: [UUID]
    public var affectedTerms: [String]
    public var explanation: String
    public var suggestedFixSummary: String
    public var canAutoFix: Bool

    public init(
        id: String,
        severity: GlossaryAuditSeverity,
        kind: GlossaryAuditIssueKind,
        affectedEntryIds: [UUID],
        affectedTerms: [String],
        explanation: String,
        suggestedFixSummary: String,
        canAutoFix: Bool
    ) {
        self.id = id
        self.severity = severity
        self.kind = kind
        self.affectedEntryIds = affectedEntryIds
        self.affectedTerms = affectedTerms
        self.explanation = explanation
        self.suggestedFixSummary = suggestedFixSummary
        self.canAutoFix = canAutoFix
    }
}

/// Complete conflict & hygiene audit report for the active glossary.
public struct GlossaryAuditReport: Codable, Sendable, Equatable {
    public var healthScore: Int
    public var summary: String
    public var issues: [GlossaryAuditIssue]
    public var sourceMode: GlossaryAiSourceMode
    public var generatedAtTs: Int64

    public var autoFixableCount: Int {
        issues.filter(\.canAutoFix).count
    }

    public init(
        healthScore: Int,
        summary: String,
        issues: [GlossaryAuditIssue],
        sourceMode: GlossaryAiSourceMode,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.healthScore = min(max(healthScore, 0), 100)
        self.summary = summary
        self.issues = issues
        self.sourceMode = sourceMode
        self.generatedAtTs = generatedAtTs
    }
}

/// Verification status of a single enabled glossary rule inside the Live Fidelity Sandbox.
public struct GlossaryTermVerification: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID { entryId }
    public let entryId: UUID
    public let sourceTerm: String
    public let expectedSurface: String
    public let preserveOriginal: Bool
    public let matchedInOutput: Bool

    public init(
        entryId: UUID,
        sourceTerm: String,
        expectedSurface: String,
        preserveOriginal: Bool,
        matchedInOutput: Bool
    ) {
        self.entryId = entryId
        self.sourceTerm = sourceTerm
        self.expectedSurface = expectedSurface
        self.preserveOriginal = preserveOriginal
        self.matchedInOutput = matchedInOutput
    }
}

/// Side-by-side With-Glossary vs Baseline translation comparison produced by the Sandbox Studio.
public struct GlossarySandboxComparison: Codable, Sendable, Equatable {
    public var sampleText: String
    public var targetLanguage: TranslationTargetLanguage
    public var withGlossaryText: String
    public var baselineText: String
    public var termChecks: [GlossaryTermVerification]
    public var preservedCount: Int
    public var expectedCount: Int
    public var sourceMode: GlossaryAiSourceMode
    public var generatedAtTs: Int64

    public init(
        sampleText: String,
        targetLanguage: TranslationTargetLanguage,
        withGlossaryText: String,
        baselineText: String,
        termChecks: [GlossaryTermVerification],
        preservedCount: Int,
        expectedCount: Int,
        sourceMode: GlossaryAiSourceMode,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.sampleText = sampleText
        self.targetLanguage = targetLanguage
        self.withGlossaryText = withGlossaryText
        self.baselineText = baselineText
        self.termChecks = termChecks
        self.preservedCount = preservedCount
        self.expectedCount = expectedCount
        self.sourceMode = sourceMode
        self.generatedAtTs = generatedAtTs
    }
}

/// Versioned SQLite KV cache envelope with creation timestamp for 12-hour TTL invalidation.
public struct GlossaryAiCacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    public var savedAtTs: Int64
    public var payload: Payload

    public init(savedAtTs: Int64, payload: Payload) {
        self.savedAtTs = savedAtTs
        self.payload = payload
    }
}

/// Portable JSON document format for exporting and importing glossary rule sets.
public struct GlossaryJsonTransferDocument: Codable, Sendable {
    public var version: Int
    public var exportedAtIso: String
    public var entries: [TranslationGlossaryEntry]

    public init(
        version: Int = 1,
        exportedAtIso: String,
        entries: [TranslationGlossaryEntry]
    ) {
        self.version = version
        self.exportedAtIso = exportedAtIso
        self.entries = entries
    }
}
