import Foundation
import PlumeModels

/// Risk dimension audited by the Compose Bilingual Commitment & Pre-Send Risk Gate.
package enum CommitmentRiskCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case all
    case liabilityWarranty = "liability_warranty"
    case pricingScope = "pricing_scope"
    case deadlineTimezone = "deadline_timezone"
    case authorityApproval = "authority_approval"
    case factMismatch = "fact_mismatch"

    package var id: String { rawValue }

    /// Concrete risk dimensions (excludes `.all`).
    package static var auditCategories: [CommitmentRiskCategory] {
        [.liabilityWarranty, .pricingScope, .deadlineTimezone, .authorityApproval, .factMismatch]
    }

    package var sfSymbol: String {
        switch self {
        case .all: "square.grid.2x2"
        case .liabilityWarranty: "shield.lefthalf.filled"
        case .pricingScope: "dollarsign.circle"
        case .deadlineTimezone: "clock.badge.exclamationmark"
        case .authorityApproval: "person.badge.key"
        case .factMismatch: "exclamationmark.triangle"
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        ComposeCommitmentGateL10n.string("commit_gate.category.\(rawValue)", localeCode: localeCode)
    }
}

/// Severity rating of a flagged commitment or commercial risk clause.
package enum CommitmentRiskSeverity: String, Codable, Sendable, CaseIterable {
    case high
    case medium
    case low

    package var sortRank: Int {
        switch self {
        case .high: 0
        case .medium: 1
        case .low: 2
        }
    }

    package var scoreWeight: Int {
        switch self {
        case .high: 28
        case .medium: 16
        case .low: 8
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        ComposeCommitmentGateL10n.string("commit_gate.severity.\(rawValue)", localeCode: localeCode)
    }
}

/// Overall pre-send risk gate verdict computed from flagged findings.
package enum CommitmentGateVerdict: String, Codable, Sendable {
    case safe
    case caution
    case highRisk = "high_risk"

    package var sfSymbol: String {
        switch self {
        case .safe: "checkmark.shield.fill"
        case .caution: "shield.lefthalf.filled.badge.checkmark"
        case .highRisk: "exclamationmark.shield"
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        ComposeCommitmentGateL10n.string("commit_gate.verdict.\(rawValue)", localeCode: localeCode)
    }

    package func localizedSubtitle(localeCode: String) -> String {
        ComposeCommitmentGateL10n.string("commit_gate.verdict.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Individual commitment, over-promise, or factual discrepancy finding with safer conditioned replacement.
package struct CommitmentRiskFinding: Identifiable, Equatable, Codable, Sendable {
    package let id: String
    package let category: CommitmentRiskCategory
    package let severity: CommitmentRiskSeverity
    package let originalQuote: String
    package let riskTitle: String
    package let bilingualRiskExplanation: String
    package let saferReplacement: String
    package let backTranslation: String
    package let isAppliedByDefault: Bool
    package let isFromAi: Bool

    package init(
        id: String,
        category: CommitmentRiskCategory,
        severity: CommitmentRiskSeverity,
        originalQuote: String,
        riskTitle: String,
        bilingualRiskExplanation: String,
        saferReplacement: String,
        backTranslation: String,
        isAppliedByDefault: Bool = true,
        isFromAi: Bool = false
    ) {
        self.id = id
        self.category = category
        self.severity = severity
        self.originalQuote = originalQuote
        self.riskTitle = riskTitle
        self.bilingualRiskExplanation = bilingualRiskExplanation
        self.saferReplacement = saferReplacement
        self.backTranslation = backTranslation
        self.isAppliedByDefault = isAppliedByDefault
        self.isFromAi = isFromAi
    }
}

/// Optional localized non-binding / subject-to-written-agreement disclaimer footer.
package struct CommitmentCaveatFooter: Equatable, Codable, Sendable {
    package let targetLanguageText: String
    package let nativeBackTranslation: String

    package init(targetLanguageText: String, nativeBackTranslation: String) {
        self.targetLanguageText = targetLanguageText
        self.nativeBackTranslation = nativeBackTranslation
    }
}

/// Full pre-send commitment & commercial risk gate audit report.
package struct ComposeCommitmentGateReport: Equatable, Codable, Sendable {
    package let riskScore: Int
    package let verdict: CommitmentGateVerdict
    package let draftLanguageCode: String
    package let executiveSummary: String
    package let findings: [CommitmentRiskFinding]
    package let fullSafeDraftBody: String
    package let fullSafeDraftBackTranslation: String
    package let caveatFooter: CommitmentCaveatFooter?
    package let isAiEnriched: Bool
    package let generatedAt: Date

    package init(
        riskScore: Int,
        verdict: CommitmentGateVerdict,
        draftLanguageCode: String,
        executiveSummary: String,
        findings: [CommitmentRiskFinding],
        fullSafeDraftBody: String,
        fullSafeDraftBackTranslation: String,
        caveatFooter: CommitmentCaveatFooter?,
        isAiEnriched: Bool,
        generatedAt: Date = Date()
    ) {
        self.riskScore = max(0, min(100, riskScore))
        self.verdict = verdict
        self.draftLanguageCode = draftLanguageCode
        self.executiveSummary = executiveSummary
        self.findings = findings.sorted {
            if $0.severity.sortRank != $1.severity.sortRank {
                return $0.severity.sortRank < $1.severity.sortRank
            }
            return $0.id < $1.id
        }
        self.fullSafeDraftBody = fullSafeDraftBody
        self.fullSafeDraftBackTranslation = fullSafeDraftBackTranslation
        self.caveatFooter = caveatFooter
        self.isAiEnriched = isAiEnriched
        self.generatedAt = generatedAt
    }

    package func findings(in category: CommitmentRiskCategory) -> [CommitmentRiskFinding] {
        guard category != .all else { return findings }
        return findings.filter { $0.category == category }
    }

    package func count(in category: CommitmentRiskCategory) -> Int {
        findings(in: category).count
    }

    package var draftLanguageDisplayName: String {
        TranslationTargetLanguage.from(code: draftLanguageCode).nativeName
    }
}
