import Foundation
import PlumeModels

/// Execution source for an AI-assisted quick macro audit or compilation result.
public enum QuickMacroAiSourceMode: String, Codable, Sendable, Equatable, Hashable {
    case ai
    case heuristic
    case demo

    public var l10nKey: String {
        switch self {
        case .ai: "macro_ai.source.ai"
        case .heuristic: "macro_ai.source.heuristic"
        case .demo: "macro_ai.source.demo"
        }
    }
}

/// Risk or hygiene severity level for a quick macro audit issue.
public enum QuickMacroAuditSeverity: String, Codable, Sendable, Equatable, Hashable, Comparable {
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

    public static func < (lhs: QuickMacroAuditSeverity, rhs: QuickMacroAuditSeverity) -> Bool {
        lhs.sortRank < rhs.sortRank
    }

    public var l10nKey: String {
        switch self {
        case .critical: "macro_ai.severity.critical"
        case .warning: "macro_ai.severity.warning"
        case .info: "macro_ai.severity.info"
        }
    }
}

/// Structural, safety, or naming issue category detected in a macro or suite.
public enum QuickMacroAuditIssueKind: String, Codable, Sendable, Equatable, Hashable {
    case destructiveAction = "destructive_action"
    case contradictorySteps = "contradictory_steps"
    case redundantStep = "redundant_step"
    case duplicateMacro = "duplicate_macro"
    case emptyLabel = "empty_label"
    case missingFollowUpContext = "missing_follow_up_context"
    case namingClarity = "naming_clarity"

    public var l10nKey: String {
        switch self {
        case .destructiveAction: "macro_ai.kind.destructive_action"
        case .contradictorySteps: "macro_ai.kind.contradictory_steps"
        case .redundantStep: "macro_ai.kind.redundant_step"
        case .duplicateMacro: "macro_ai.kind.duplicate_macro"
        case .emptyLabel: "macro_ai.kind.empty_label"
        case .missingFollowUpContext: "macro_ai.kind.missing_follow_up_context"
        case .namingClarity: "macro_ai.kind.naming_clarity"
        }
    }
}

/// 1-click corrective patch that updates the active draft macro safely.
public struct QuickMacroAutoFixPatch: Codable, Sendable, Equatable, Hashable {
    public let label: String
    public let patchedName: String?
    public let patchedSteps: [QuickActionStep]
    public let rationale: String

    public init(
        label: String,
        patchedName: String? = nil,
        patchedSteps: [QuickActionStep],
        rationale: String
    ) {
        self.label = label
        self.patchedName = patchedName
        self.patchedSteps = patchedSteps
        self.rationale = rationale
    }
}

/// A single finding discovered while auditing the active draft or macro suite.
public struct QuickMacroAuditIssue: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let macroId: String
    public let macroName: String
    public let severity: QuickMacroAuditSeverity
    public let kind: QuickMacroAuditIssueKind
    public let title: String
    public let explanation: String
    public let recommendation: String
    public let autoFixPatch: QuickMacroAutoFixPatch?

    public init(
        id: String,
        macroId: String,
        macroName: String,
        severity: QuickMacroAuditSeverity,
        kind: QuickMacroAuditIssueKind,
        title: String,
        explanation: String,
        recommendation: String,
        autoFixPatch: QuickMacroAutoFixPatch? = nil
    ) {
        self.id = id
        self.macroId = macroId
        self.macroName = macroName
        self.severity = severity
        self.kind = kind
        self.title = title
        self.explanation = explanation
        self.recommendation = recommendation
        self.autoFixPatch = autoFixPatch
    }
}

/// Full safety and bilingual readability report for the macro studio.
public struct QuickMacroAuditReport: Codable, Sendable, Equatable {
    public let safetyScore: Int
    public let summary: String
    public let bilingualActiveSummary: String
    public let secondaryActiveSummary: String?
    public let translatedNameSuggestion: String?
    public let issues: [QuickMacroAuditIssue]
    public let targetLanguage: TranslationTargetLanguage
    public let sourceMode: QuickMacroAiSourceMode
    public var fromCache: Bool
    public let generatedAt: Int64

    public init(
        safetyScore: Int,
        summary: String,
        bilingualActiveSummary: String,
        secondaryActiveSummary: String? = nil,
        translatedNameSuggestion: String? = nil,
        issues: [QuickMacroAuditIssue],
        targetLanguage: TranslationTargetLanguage,
        sourceMode: QuickMacroAiSourceMode,
        fromCache: Bool = false,
        generatedAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.safetyScore = min(max(safetyScore, 0), 100)
        self.summary = summary
        self.bilingualActiveSummary = bilingualActiveSummary
        self.secondaryActiveSummary = secondaryActiveSummary
        self.translatedNameSuggestion = translatedNameSuggestion
        self.issues = issues
        self.targetLanguage = targetLanguage
        self.sourceMode = sourceMode
        self.fromCache = fromCache
        self.generatedAt = generatedAt
    }
}

/// Parameter preservation check comparing requested prompt parameters against compiled steps.
public struct QuickMacroParamCheck: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let label: String
    public let expectedValue: String
    public let matched: Bool

    public init(id: String, label: String, expectedValue: String, matched: Bool) {
        self.id = id
        self.label = label
        self.expectedValue = expectedValue
        self.matched = matched
    }
}

/// Schema-validated macro proposal compiled from a natural-language workflow brief.
public struct QuickMacroCompiledProposal: Codable, Sendable, Equatable {
    public let macro: QuickActionMacro
    public let validation: QuickActionMacroValidationResult
    public let orderedSteps: [QuickActionStep]
    public let bilingualSummary: String
    public let secondarySummary: String?
    public let riskNote: String?
    public let paramChecks: [QuickMacroParamCheck]
    public let targetLanguage: TranslationTargetLanguage
    public let sourceMode: QuickMacroAiSourceMode
    public var fromCache: Bool
    public let generatedAt: Int64

    private enum CodingKeys: String, CodingKey {
        case macro
        case bilingualSummary = "bilingual_summary"
        case secondarySummary = "secondary_summary"
        case riskNote = "risk_note"
        case paramChecks = "param_checks"
        case targetLanguage = "target_language"
        case sourceMode = "source_mode"
        case fromCache = "from_cache"
        case generatedAt = "generated_at"
    }

    public init(
        macro: QuickActionMacro,
        validation: QuickActionMacroValidationResult,
        orderedSteps: [QuickActionStep],
        bilingualSummary: String,
        secondarySummary: String? = nil,
        riskNote: String? = nil,
        paramChecks: [QuickMacroParamCheck],
        targetLanguage: TranslationTargetLanguage,
        sourceMode: QuickMacroAiSourceMode,
        fromCache: Bool = false,
        generatedAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.macro = macro
        self.validation = validation
        self.orderedSteps = orderedSteps
        self.bilingualSummary = bilingualSummary
        self.secondarySummary = secondarySummary
        self.riskNote = riskNote
        self.paramChecks = paramChecks
        self.targetLanguage = targetLanguage
        self.sourceMode = sourceMode
        self.fromCache = fromCache
        self.generatedAt = generatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedMacro = QuickActionMacroEngine.normalized(
            try container.decode(QuickActionMacro.self, forKey: .macro)
        )
        self.macro = decodedMacro
        self.validation = QuickActionMacroEngine.validate(decodedMacro)
        self.orderedSteps = QuickActionMacroEngine.executionOrder(for: decodedMacro.steps)
        self.bilingualSummary = try container.decode(String.self, forKey: .bilingualSummary)
        self.secondarySummary = try container.decodeIfPresent(String.self, forKey: .secondarySummary)
        self.riskNote = try container.decodeIfPresent(String.self, forKey: .riskNote)
        self.paramChecks = try container.decodeIfPresent([QuickMacroParamCheck].self, forKey: .paramChecks) ?? []
        self.targetLanguage = try container.decodeIfPresent(TranslationTargetLanguage.self, forKey: .targetLanguage) ?? .en
        self.sourceMode = try container.decodeIfPresent(QuickMacroAiSourceMode.self, forKey: .sourceMode) ?? .ai
        self.fromCache = try container.decodeIfPresent(Bool.self, forKey: .fromCache) ?? false
        self.generatedAt = try container.decodeIfPresent(Int64.self, forKey: .generatedAt) ?? Int64(Date().timeIntervalSince1970)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(macro, forKey: .macro)
        try container.encode(bilingualSummary, forKey: .bilingualSummary)
        try container.encodeIfPresent(secondarySummary, forKey: .secondarySummary)
        try container.encodeIfPresent(riskNote, forKey: .riskNote)
        try container.encode(paramChecks, forKey: .paramChecks)
        try container.encode(targetLanguage, forKey: .targetLanguage)
        try container.encode(sourceMode, forKey: .sourceMode)
        try container.encode(fromCache, forKey: .fromCache)
        try container.encode(generatedAt, forKey: .generatedAt)
    }
}

/// Curated bilingual workflow prompt presets for the AI Macro Architect sheet.
public enum QuickMacroPromptPreset: String, CaseIterable, Identifiable, Codable, Sendable, Equatable, Hashable {
    case vendorInvoiceFollowUp = "vendor_invoice_followup"
    case newsletterZero = "newsletter_zero"
    case vipEscalationPin = "vip_escalation_pin"
    case waitingOnSnooze = "waiting_on_snooze"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .vendorInvoiceFollowUp: "doc.text.fill"
        case .newsletterZero: "tray.full.fill"
        case .vipEscalationPin: "pin.fill"
        case .waitingOnSnooze: "clock.fill"
        }
    }

    public var titleKey: String {
        switch self {
        case .vendorInvoiceFollowUp: "macro_ai.preset.vendor_invoice.title"
        case .newsletterZero: "macro_ai.preset.newsletter_zero.title"
        case .vipEscalationPin: "macro_ai.preset.vip_escalation.title"
        case .waitingOnSnooze: "macro_ai.preset.waiting_snooze.title"
        }
    }

    public var promptKey: String {
        switch self {
        case .vendorInvoiceFollowUp: "macro_ai.preset.vendor_invoice.prompt"
        case .newsletterZero: "macro_ai.preset.newsletter_zero.prompt"
        case .vipEscalationPin: "macro_ai.preset.vip_escalation.prompt"
        case .waitingOnSnooze: "macro_ai.preset.waiting_snooze.prompt"
        }
    }
}

/// 12-hour TTL wrapper for SQLite KV caching of Quick Macro AI payloads.
public struct QuickMacroAiCacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    public static var ttlSeconds: Int64 { 43_200 }

    public let storedAtTs: Int64
    public let payload: Payload

    public init(storedAtTs: Int64 = Int64(Date().timeIntervalSince1970), payload: Payload) {
        self.storedAtTs = storedAtTs
        self.payload = payload
    }

    public func isExpired(nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> Bool {
        nowTs - storedAtTs > Self.ttlSeconds
    }
}
