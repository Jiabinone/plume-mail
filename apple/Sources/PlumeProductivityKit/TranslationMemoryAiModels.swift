import Foundation
import PlumeModels

// MARK: - Studio Navigation & Filters

public enum TranslationMemoryStudioTab: String, Sendable, CaseIterable, Identifiable {
    case memory
    case policies
    case audit

    public var id: String { rawValue }
}

public enum TranslationMemoryKindFilter: String, Sendable, CaseIterable, Identifiable {
    case all
    case reader
    case stream
    case listRow = "list_row"

    public var id: String { rawValue }
}

public enum TranslationDriftSeverity: String, Codable, Sendable, CaseIterable, Identifiable {
    case high
    case medium
    case low

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .high: "exclamationmark.triangle.fill"
        case .medium: "exclamationmark.circle.fill"
        case .low: "info.circle.fill"
        }
    }

    public static func parseLoose(_ raw: String) -> TranslationDriftSeverity {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "high", "critical", "severe": .high
        case "medium", "moderate", "warn", "warning": .medium
        default: .low
        }
    }
}

// MARK: - Natural Language Policy Compiler Models

public struct CompiledTranslationPolicyDraft: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let pattern: String
    public let matchScope: TranslationPolicyMatchScope
    public let action: TranslationPolicyAction
    public let targetLanguage: String
    public let displayMode: String
    public let tone: TranslationPolicyTone
    public let rationale: String
    public let replacesExisting: Bool

    public init(
        id: UUID = UUID(),
        pattern: String,
        matchScope: TranslationPolicyMatchScope,
        action: TranslationPolicyAction,
        targetLanguage: String,
        displayMode: String,
        tone: TranslationPolicyTone,
        rationale: String,
        replacesExisting: Bool = false
    ) {
        self.id = id
        self.pattern = pattern
        self.matchScope = matchScope
        self.action = action
        self.targetLanguage = targetLanguage
        self.displayMode = displayMode
        self.tone = tone
        self.rationale = rationale
        self.replacesExisting = replacesExisting
    }

    public func toDomainRule() -> DomainTranslationRule {
        DomainTranslationRule(
            pattern: pattern,
            matchScope: matchScope,
            action: action,
            targetLanguage: targetLanguage,
            displayMode: displayMode,
            tone: tone,
            note: rationale
        )
    }
}

public struct TranslationPolicyCompileResult: Codable, Sendable, Equatable {
    public let summary: String
    public let drafts: [CompiledTranslationPolicyDraft]
    public let usedLiveAi: Bool
    public let isDemoFallback: Bool

    public init(
        summary: String,
        drafts: [CompiledTranslationPolicyDraft],
        usedLiveAi: Bool,
        isDemoFallback: Bool
    ) {
        self.summary = summary
        self.drafts = drafts
        self.usedLiveAi = usedLiveAi
        self.isDemoFallback = isDemoFallback
    }
}

// MARK: - Consistency & Terminology Drift Audit Models

public struct TranslationTermDriftItem: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let term: String
    public let variants: [String]
    public let recommendedTarget: String
    public let preserveOriginal: Bool
    public let rationale: String
    public let affectedCacheKeys: [String]
    public let severity: TranslationDriftSeverity

    public init(
        id: UUID = UUID(),
        term: String,
        variants: [String],
        recommendedTarget: String,
        preserveOriginal: Bool = false,
        rationale: String,
        affectedCacheKeys: [String],
        severity: TranslationDriftSeverity
    ) {
        self.id = id
        self.term = term
        self.variants = variants
        self.recommendedTarget = recommendedTarget
        self.preserveOriginal = preserveOriginal
        self.rationale = rationale
        self.affectedCacheKeys = affectedCacheKeys
        self.severity = severity
    }
}

public struct TranslationGlossaryCandidate: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let source: String
    public let recommendedTarget: String
    public let preserveOriginal: Bool
    public let note: String
    public let occurrences: Int

    public init(
        id: UUID = UUID(),
        source: String,
        recommendedTarget: String,
        preserveOriginal: Bool = false,
        note: String,
        occurrences: Int
    ) {
        self.id = id
        self.source = source
        self.recommendedTarget = recommendedTarget
        self.preserveOriginal = preserveOriginal
        self.note = note
        self.occurrences = occurrences
    }
}

public struct TranslationConsistencyAuditResult: Codable, Sendable, Equatable {
    public let healthScore: Int
    public let headline: String
    public let summary: String
    public let scannedEntries: Int
    public let driftItems: [TranslationTermDriftItem]
    public let glossaryCandidates: [TranslationGlossaryCandidate]
    public let usedLiveAi: Bool
    public let isDemoFallback: Bool

    public init(
        healthScore: Int,
        headline: String,
        summary: String,
        scannedEntries: Int,
        driftItems: [TranslationTermDriftItem],
        glossaryCandidates: [TranslationGlossaryCandidate],
        usedLiveAi: Bool,
        isDemoFallback: Bool
    ) {
        self.healthScore = max(0, min(100, healthScore))
        self.headline = headline
        self.summary = summary
        self.scannedEntries = scannedEntries
        self.driftItems = driftItems
        self.glossaryCandidates = glossaryCandidates
        self.usedLiveAi = usedLiveAi
        self.isDemoFallback = isDemoFallback
    }
}
