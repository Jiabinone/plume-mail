import Foundation
import PlumeModels

// MARK: - Finding Category & Severity

/// Auditing dimension evaluated by Compose AI Glossary Compliance, Source-Thread Fact
/// Reconciliation & Bilingual Consistency Studio.
public enum ConsistencyFindingCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case glossaryDrift
    case factMismatch
    case conventionDrift
    case acronymClarity

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .glossaryDrift: "character.book.closed"
        case .factMismatch: "number.square"
        case .conventionDrift: "textformat.abc"
        case .acronymClarity: "text.magnifyingglass"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeConsistencyAuditL10n.string("consistency.category.\(rawValue)", localeCode: localeCode)
    }
}

/// Severity level for a consistency or fact-reconciliation finding.
public enum ConsistencyFindingSeverity: String, CaseIterable, Codable, Sendable, Comparable {
    case high
    case medium
    case low

    public var sortRank: Int {
        switch self {
        case .high: 0
        case .medium: 1
        case .low: 2
        }
    }

    public static func < (lhs: ConsistencyFindingSeverity, rhs: ConsistencyFindingSeverity) -> Bool {
        lhs.sortRank < rhs.sortRank
    }

    public var deductionWeight: Int {
        switch self {
        case .high: 18
        case .medium: 10
        case .low: 5
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeConsistencyAuditL10n.string("consistency.severity.\(rawValue)", localeCode: localeCode)
    }
}

/// Target compose field where the finding was detected.
public enum ConsistencyTargetField: String, Codable, Sendable {
    case subject
    case body

    public func localizedTitle(localeCode: String) -> String {
        ComposeConsistencyAuditL10n.string("consistency.field.\(rawValue)", localeCode: localeCode)
    }
}

// MARK: - Finding & Glossary Candidate Models

/// Single actionable finding returned by the local deterministic pre-audit or live AI audit.
public struct ConsistencyAuditFinding: Identifiable, Equatable, Codable, Sendable {
    public var id: String
    public var category: ConsistencyFindingCategory
    public var severity: ConsistencyFindingSeverity
    public var field: ConsistencyTargetField
    public var title: String
    public var foundText: String
    public var suggestedText: String
    public var sourceReference: String?
    public var bilingualRationale: String
    public var isApplied: Bool
    public var isDismissed: Bool
    public var isFromAi: Bool

    public var isOpen: Bool {
        !isApplied && !isDismissed
    }

    public var canApplyFix: Bool {
        let found = foundText.trimmingCharacters(in: .whitespacesAndNewlines)
        let suggested = suggestedText.trimmingCharacters(in: .whitespacesAndNewlines)
        return isOpen && !found.isEmpty && !suggested.isEmpty && found != suggested
    }

    public init(
        id: String,
        category: ConsistencyFindingCategory,
        severity: ConsistencyFindingSeverity,
        field: ConsistencyTargetField,
        title: String,
        foundText: String,
        suggestedText: String,
        sourceReference: String? = nil,
        bilingualRationale: String,
        isApplied: Bool = false,
        isDismissed: Bool = false,
        isFromAi: Bool = false
    ) {
        self.id = id
        self.category = category
        self.severity = severity
        self.field = field
        self.title = title
        self.foundText = foundText
        self.suggestedText = suggestedText
        self.sourceReference = sourceReference
        self.bilingualRationale = bilingualRationale
        self.isApplied = isApplied
        self.isDismissed = isDismissed
        self.isFromAi = isFromAi
    }
}

/// Newly discovered domain term candidate surfaced for one-click locking into `TranslationGlossaryStore`.
public struct ConsistencyGlossaryCandidate: Identifiable, Equatable, Codable, Sendable {
    public var id: String
    public var sourceTerm: String
    public var targetTerm: String
    public var preserveOriginal: Bool
    public var note: String
    public var isLocked: Bool

    public init(
        id: String,
        sourceTerm: String,
        targetTerm: String = "",
        preserveOriginal: Bool = false,
        note: String = "",
        isLocked: Bool = false
    ) {
        self.id = id
        self.sourceTerm = sourceTerm
        self.targetTerm = targetTerm
        self.preserveOriginal = preserveOriginal
        self.note = note
        self.isLocked = isLocked
    }
}

// MARK: - Source Mode & Aggregate Audit Report

/// Execution provenance of a consistency audit report.
public enum ConsistencyAuditSourceMode: String, Codable, Sendable {
    case liveAi
    case localAndDemo
}

/// Complete consistency, glossary compliance, and fact-reconciliation report for the compose draft.
public struct ComposeConsistencyAuditReport: Equatable, Sendable {
    public var consistencyScore: Int
    public var detectedDraftLanguage: String
    public var summaryBilingual: String
    public var glossaryCheckedCount: Int
    public var factChecksCount: Int
    public var findings: [ConsistencyAuditFinding]
    public var glossaryCandidates: [ConsistencyGlossaryCandidate]
    public var sourceMode: ConsistencyAuditSourceMode
    public var isDemoData: Bool
    public var auditedAt: Date

    public init(
        consistencyScore: Int,
        detectedDraftLanguage: String,
        summaryBilingual: String,
        glossaryCheckedCount: Int,
        factChecksCount: Int,
        findings: [ConsistencyAuditFinding],
        glossaryCandidates: [ConsistencyGlossaryCandidate] = [],
        sourceMode: ConsistencyAuditSourceMode,
        isDemoData: Bool = false,
        auditedAt: Date = Date()
    ) {
        self.consistencyScore = max(0, min(100, consistencyScore))
        self.detectedDraftLanguage = detectedDraftLanguage
        self.summaryBilingual = summaryBilingual
        self.glossaryCheckedCount = max(0, glossaryCheckedCount)
        self.factChecksCount = max(0, factChecksCount)
        self.findings = findings
        self.glossaryCandidates = glossaryCandidates
        self.sourceMode = sourceMode
        self.isDemoData = isDemoData
        self.auditedAt = auditedAt
    }

    public var openFindingsCount: Int {
        findings.filter(\.isOpen).count
    }

    public var applicableOpenCount: Int {
        findings.filter(\.canApplyFix).count
    }

    public func findings(in category: ConsistencyFindingCategory?) -> [ConsistencyAuditFinding] {
        guard let category else { return findings }
        return findings.filter { $0.category == category }
    }

    public func count(in category: ConsistencyFindingCategory?) -> Int {
        findings(in: category).count
    }

    public func openCount(in category: ConsistencyFindingCategory?) -> Int {
        findings(in: category).filter(\.isOpen).count
    }
}
