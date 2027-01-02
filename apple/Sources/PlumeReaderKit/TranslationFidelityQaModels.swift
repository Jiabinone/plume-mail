import Foundation

/// Severity level for an identified translation fidelity risk.
public enum TranslationQaSeverity: String, Codable, Sendable, CaseIterable, Identifiable {
    case critical
    case warning
    case info

    public var id: String { rawValue }

    /// Lower value sorts first (`critical` -> `warning` -> `info`).
    public var priorityOrder: Int {
        switch self {
        case .critical: 0
        case .warning: 1
        case .info: 2
        }
    }

    public var penaltyPoints: Int {
        switch self {
        case .critical: 26
        case .warning: 12
        case .info: 5
        }
    }

    public var systemImage: String {
        switch self {
        case .critical: "exclamationmark.octagon.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .info: "info.circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TranslationFidelityQaL10n.string("qa.severity.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> TranslationQaSeverity {
        switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "critical", "high", "severe", "blocker", "error":
            return .critical
        case "warning", "medium", "moderate", "warn":
            return .warning
        default:
            return .info
        }
    }
}

/// Risk taxonomy covering semantic distortions, omissions, numeric drift, modality shifts, and terminology drift.
public enum TranslationQaCategory: String, Codable, Sendable, CaseIterable, Identifiable {
    case polarityFlip = "polarity_flip"
    case omission = "omission"
    case numericDrift = "numeric_drift"
    case modalityShift = "modality_shift"
    case glossaryDrift = "glossary_drift"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .polarityFlip: "arrow.left.arrow.right.circle.fill"
        case .omission: "text.badge.minus"
        case .numericDrift: "number.circle.fill"
        case .modalityShift: "gauge.with.needle.fill"
        case .glossaryDrift: "character.book.closed.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TranslationFidelityQaL10n.string("qa.category.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> TranslationQaCategory {
        let normalized = raw?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            ?? ""
        switch normalized {
        case "polarity_flip", "polarity", "negation", "negation_flip", "reversal":
            return .polarityFlip
        case "omission", "missing", "truncated", "dropped", "skipped":
            return .omission
        case "numeric_drift", "numeric", "number", "currency", "date":
            return .numericDrift
        case "modality_shift", "modality", "tone", "obligation", "strength":
            return .modalityShift
        case "glossary_drift", "glossary", "terminology", "term":
            return .glossaryDrift
        default:
            return .omission
        }
    }
}

/// Overall translation fidelity verdict derived from the 0–100 fidelity score.
public enum TranslationQaVerdict: String, Codable, Sendable, CaseIterable {
    case verified
    case reviewRecommended = "review_recommended"
    case criticalRisk = "critical_risk"

    public var systemImage: String {
        switch self {
        case .verified: "checkmark.shield.fill"
        case .reviewRecommended: "exclamationmark.shield.fill"
        case .criticalRisk: "xmark.shield.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TranslationFidelityQaL10n.string("qa.verdict.\(rawValue)", localeCode: localeCode)
    }

    public static func from(score: Int) -> TranslationQaVerdict {
        if score >= 85 { return .verified }
        if score >= 60 { return .reviewRecommended }
        return .criticalRisk
    }
}

/// Filter options for severity pills inside the QA Studio.
public enum TranslationQaSeverityFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case critical
    case warning
    case info

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        TranslationFidelityQaL10n.string("qa.severity.\(rawValue)", localeCode: localeCode)
    }
}

/// Filter options for category pills inside the QA Studio.
public enum TranslationQaCategoryFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case polarityFlip = "polarity_flip"
    case omission = "omission"
    case numericDrift = "numeric_drift"
    case modalityShift = "modality_shift"
    case glossaryDrift = "glossary_drift"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        TranslationFidelityQaL10n.string("qa.category.\(rawValue)", localeCode: localeCode)
    }
}

/// Zero-token deterministic pre-audit telemetry calculated locally in milliseconds.
public struct TranslationQaLocalCheckSummary: Codable, Sendable, Equatable {
    public var numericMatchCount: Int
    public var missingNumbers: [String]
    public var negationRiskParagraphs: [Int]
    public var lengthCollapseParagraphs: [Int]
    public var glossaryCheckedCount: Int
    public var glossaryMissedTerms: [String]

    public init(
        numericMatchCount: Int = 0,
        missingNumbers: [String] = [],
        negationRiskParagraphs: [Int] = [],
        lengthCollapseParagraphs: [Int] = [],
        glossaryCheckedCount: Int = 0,
        glossaryMissedTerms: [String] = []
    ) {
        self.numericMatchCount = numericMatchCount
        self.missingNumbers = missingNumbers
        self.negationRiskParagraphs = negationRiskParagraphs
        self.lengthCollapseParagraphs = lengthCollapseParagraphs
        self.glossaryCheckedCount = glossaryCheckedCount
        self.glossaryMissedTerms = glossaryMissedTerms
    }

    public var hasAnyRisk: Bool {
        !missingNumbers.isEmpty
            || !negationRiskParagraphs.isEmpty
            || !lengthCollapseParagraphs.isEmpty
            || !glossaryMissedTerms.isEmpty
    }

    public static let empty = TranslationQaLocalCheckSummary()
}

/// A single actionable translation defect surfaced by local pre-checks or AI blind back-translation.
public struct TranslationQaFinding: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let category: TranslationQaCategory
    public let severity: TranslationQaSeverity
    public let paragraphIndex: Int
    public let sourceExcerpt: String
    public let currentTranslationExcerpt: String
    public let blindBackTranslation: String
    public let explanationZh: String
    public let explanationEn: String
    public let suggestedReplacement: String
    public let glossarySourceTerm: String?
    public let glossaryTargetTerm: String?
    public var isApplied: Bool

    public init(
        id: String = UUID().uuidString,
        category: TranslationQaCategory,
        severity: TranslationQaSeverity,
        paragraphIndex: Int,
        sourceExcerpt: String,
        currentTranslationExcerpt: String,
        blindBackTranslation: String,
        explanationZh: String,
        explanationEn: String,
        suggestedReplacement: String,
        glossarySourceTerm: String? = nil,
        glossaryTargetTerm: String? = nil,
        isApplied: Bool = false
    ) {
        self.id = id
        self.category = category
        self.severity = severity
        self.paragraphIndex = max(1, paragraphIndex)
        self.sourceExcerpt = sourceExcerpt
        self.currentTranslationExcerpt = currentTranslationExcerpt
        self.blindBackTranslation = blindBackTranslation
        self.explanationZh = explanationZh
        self.explanationEn = explanationEn
        self.suggestedReplacement = suggestedReplacement
        self.glossarySourceTerm = glossarySourceTerm
        self.glossaryTargetTerm = glossaryTargetTerm
        self.isApplied = isApplied
    }

    public func localizedExplanation(localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh {
            let trimmed = explanationZh.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? explanationEn : trimmed
        }
        let trimmed = explanationEn.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? explanationZh : trimmed
    }

    public var hasGlossarySuggestion: Bool {
        guard let src = glossarySourceTerm?.trimmingCharacters(in: .whitespacesAndNewlines),
              !src.isEmpty else {
            return false
        }
        return true
    }

    public var canApplyFix: Bool {
        !isApplied && !suggestedReplacement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Complete Reader Translation Fidelity QA & Blind Back-Translation Audit Report.
public struct TranslationQaReport: Codable, Sendable, Equatable {
    public var fidelityScore: Int
    public var verdict: TranslationQaVerdict
    public var summaryZh: String
    public var summaryEn: String
    public var localChecks: TranslationQaLocalCheckSummary
    public var findings: [TranslationQaFinding]
    public var usedLiveAi: Bool
    public var isDemo: Bool
    public var generatedAtTs: Int64

    public init(
        fidelityScore: Int,
        verdict: TranslationQaVerdict? = nil,
        summaryZh: String,
        summaryEn: String,
        localChecks: TranslationQaLocalCheckSummary,
        findings: [TranslationQaFinding],
        usedLiveAi: Bool,
        isDemo: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        let clamped = min(100, max(0, fidelityScore))
        self.fidelityScore = clamped
        self.verdict = verdict ?? TranslationQaVerdict.from(score: clamped)
        self.summaryZh = summaryZh
        self.summaryEn = summaryEn
        self.localChecks = localChecks
        self.findings = findings.sorted {
            if $0.severity.priorityOrder != $1.severity.priorityOrder {
                return $0.severity.priorityOrder < $1.severity.priorityOrder
            }
            return $0.paragraphIndex < $1.paragraphIndex
        }
        self.usedLiveAi = usedLiveAi
        self.isDemo = isDemo
        self.generatedAtTs = generatedAtTs
    }

    public func localizedSummary(localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh {
            let trimmed = summaryZh.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? summaryEn : trimmed
        }
        let trimmed = summaryEn.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? summaryZh : trimmed
    }

    public var appliedCount: Int {
        findings.filter(\.isApplied).count
    }

    public var unappliedCount: Int {
        findings.filter { !$0.isApplied }.count
    }

    public var criticalUnappliedCount: Int {
        findings.filter { !$0.isApplied && $0.severity == .critical }.count
    }

    /// Recomputes score & verdict dynamically as findings are hot-patched.
    public mutating func recalculateScoreAfterPatch() {
        let remainingPenalty = findings
            .filter { !$0.isApplied }
            .reduce(0) { $0 + $1.severity.penaltyPoints }
        let updatedScore = max(12, min(98, 100 - remainingPenalty))
        // When every finding is applied, raise score cleanly to 96+ (or 98 if clean).
        let finalScore = unappliedCount == 0 ? 98 : updatedScore
        fidelityScore = finalScore
        verdict = TranslationQaVerdict.from(score: finalScore)
    }
}
