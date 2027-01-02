import Foundation
import PlumeModels

/// Seven high-impact commercial and legal risk dimensions evaluated in incoming contract/terms emails.
public enum ContractClauseDimension: String, Codable, Sendable, CaseIterable, Identifiable {
    case autoRenewal = "auto_renewal"
    case liabilityIndemnity = "liability_indemnity"
    case ipExclusivity = "ip_exclusivity"
    case priceEscalation = "price_escalation"
    case terminationPenalty = "termination_penalty"
    case dataAiRights = "data_ai_rights"
    case governingLawArbitration = "governing_law_arbitration"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .autoRenewal: "arrow.trianglehead.2.clockwise.rotate.90"
        case .liabilityIndemnity: "shield.lefthalf.filled.trianglebadge.exclamationmark"
        case .ipExclusivity: "seal"
        case .priceEscalation: "chart.line.uptrend.xyaxis"
        case .terminationPenalty: "xmark.seal"
        case .dataAiRights: "cpu"
        case .governingLawArbitration: "building.columns"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ContractRedlineAiL10n.string("contract_ai.dim.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> ContractClauseDimension {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "auto_renewal", "autorenewal", "renewal", "lock_in":
            return .autoRenewal
        case "liability_indemnity", "liability", "indemnity", "indemnification", "cap":
            return .liabilityIndemnity
        case "ip_exclusivity", "ip", "exclusivity", "intellectual_property", "non_compete":
            return .ipExclusivity
        case "price_escalation", "pricing", "price", "fee_increase", "uplift":
            return .priceEscalation
        case "termination_penalty", "termination", "penalty", "cancellation", "liquidated_damages":
            return .terminationPenalty
        case "data_ai_rights", "data", "ai_rights", "privacy", "training_data", "dpa":
            return .dataAiRights
        case "governing_law_arbitration", "governing_law", "arbitration", "jurisdiction", "venue":
            return .governingLawArbitration
        default:
            if norm.contains("renew") || norm.contains("evergreen") { return .autoRenewal }
            if norm.contains("liab") || norm.contains("indemn") || norm.contains("damag") { return .liabilityIndemnity }
            if norm.contains("ip") || norm.contains("exclus") || norm.contains("patent") || norm.contains("ownership") { return .ipExclusivity }
            if norm.contains("pric") || norm.contains("fee") || norm.contains("escal") || norm.contains("uplift") { return .priceEscalation }
            if norm.contains("termin") || norm.contains("penalt") || norm.contains("cancel") { return .terminationPenalty }
            if norm.contains("data") || norm.contains("ai") || norm.contains("train") || norm.contains("gdpr") { return .dataAiRights }
            return .governingLawArbitration
        }
    }
}

/// Risk severity grading for individual contract clauses.
public enum ContractClauseRiskLevel: String, Codable, Sendable, CaseIterable, Identifiable {
    case critical
    case high
    case moderate
    case favorable

    public var id: String { rawValue }

    public var rank: Int {
        switch self {
        case .critical: 3
        case .high: 2
        case .moderate: 1
        case .favorable: 0
        }
    }

    public var systemImage: String {
        switch self {
        case .critical: "exclamationmark.octagon.fill"
        case .high: "exclamationmark.triangle.fill"
        case .moderate: "info.circle.fill"
        case .favorable: "checkmark.seal.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ContractRedlineAiL10n.string("contract_ai.risk.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> ContractClauseRiskLevel {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch norm {
        case "critical", "blocker", "severe", "red", "extreme":
            return .critical
        case "high", "elevated", "major", "orange":
            return .high
        case "favorable", "low", "safe", "standard", "benign", "green":
            return .favorable
        default:
            return .moderate
        }
    }
}

/// Counter-proposal negotiation posture selected by the user.
public enum ContractNegotiationStance: String, Codable, Sendable, CaseIterable, Identifiable {
    case collaborative
    case firmCommercial = "firm_commercial"
    case legalCounselEscalation = "legal_counsel_escalation"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .collaborative: "handshake"
        case .firmCommercial: "shield.checkered"
        case .legalCounselEscalation: "building.columns.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ContractRedlineAiL10n.string("contract_ai.stance.\(rawValue)", localeCode: localeCode)
    }

    public func localizedDescription(localeCode: String) -> String {
        ContractRedlineAiL10n.string("contract_ai.stance.\(rawValue).desc", localeCode: localeCode)
    }
}

/// Deterministic source-verification state for monetary amounts, percentages, and notice windows.
public enum ContractFactGuardStatus: String, Codable, Sendable, Equatable {
    case verified
    case unverifiedToken = "unverified_token"

    public func localizedTitle(localeCode: String) -> String {
        ContractRedlineAiL10n.string("contract_ai.fact_guard.\(rawValue)", localeCode: localeCode)
    }
}

/// Provenance of the generated contract audit report.
public enum ContractReportSource: String, Codable, Sendable, Equatable {
    case liveAi = "live_ai"
    case localFallback = "local_fallback"
    case demo

    public func localizedTitle(localeCode: String) -> String {
        ContractRedlineAiL10n.string("contract_ai.source.\(rawValue)", localeCode: localeCode)
    }
}

/// Single contract clause finding with bilingual plain-language impact, market benchmark,
/// suggested redline in counterparty language, native back-translation, and fact-guard status.
public struct ContractClauseAiFinding: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let dimension: ContractClauseDimension
    public let riskLevel: ContractClauseRiskLevel
    public let clauseTitleEn: String
    public let clauseTitleZh: String
    public let verbatimQuote: String
    public let plainExplanationEn: String
    public let plainExplanationZh: String
    public let marketBenchmarkEn: String
    public let marketBenchmarkZh: String
    public let suggestedRedlineTargetLang: String
    public let suggestedRedlineBackTranslation: String
    public var numericTokens: [String]
    public var factGuardStatus: ContractFactGuardStatus
    public var selectedForCounterProposal: Bool

    enum CodingKeys: String, CodingKey {
        case id, dimension
        case riskLevel = "risk_level"
        case clauseTitleEn = "clause_title_en"
        case clauseTitleZh = "clause_title_zh"
        case verbatimQuote = "verbatim_quote"
        case plainExplanationEn = "plain_explanation_en"
        case plainExplanationZh = "plain_explanation_zh"
        case marketBenchmarkEn = "market_benchmark_en"
        case marketBenchmarkZh = "market_benchmark_zh"
        case suggestedRedlineTargetLang = "suggested_redline_target_lang"
        case suggestedRedlineBackTranslation = "suggested_redline_back_translation"
        case numericTokens = "numeric_tokens"
        case factGuardStatus = "fact_guard_status"
        case selectedForCounterProposal = "selected_for_counter_proposal"
    }

    public init(
        id: String = UUID().uuidString,
        dimension: ContractClauseDimension,
        riskLevel: ContractClauseRiskLevel,
        clauseTitleEn: String,
        clauseTitleZh: String,
        verbatimQuote: String,
        plainExplanationEn: String,
        plainExplanationZh: String,
        marketBenchmarkEn: String,
        marketBenchmarkZh: String,
        suggestedRedlineTargetLang: String,
        suggestedRedlineBackTranslation: String,
        numericTokens: [String] = [],
        factGuardStatus: ContractFactGuardStatus = .verified,
        selectedForCounterProposal: Bool = true
    ) {
        self.id = id
        self.dimension = dimension
        self.riskLevel = riskLevel
        self.clauseTitleEn = clauseTitleEn
        self.clauseTitleZh = clauseTitleZh
        self.verbatimQuote = verbatimQuote
        self.plainExplanationEn = plainExplanationEn
        self.plainExplanationZh = plainExplanationZh
        self.marketBenchmarkEn = marketBenchmarkEn
        self.marketBenchmarkZh = marketBenchmarkZh
        self.suggestedRedlineTargetLang = suggestedRedlineTargetLang
        self.suggestedRedlineBackTranslation = suggestedRedlineBackTranslation
        self.numericTokens = numericTokens
        self.factGuardStatus = factGuardStatus
        self.selectedForCounterProposal = selectedForCounterProposal
    }

    public func localizedTitle(localeCode: String) -> String {
        let isZh = ContractRedlineAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        if isZh && !clauseTitleZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return clauseTitleZh
        }
        return clauseTitleEn.isEmpty ? clauseTitleZh : clauseTitleEn
    }

    public func localizedExplanation(localeCode: String) -> String {
        let isZh = ContractRedlineAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        if isZh && !plainExplanationZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return plainExplanationZh
        }
        return plainExplanationEn.isEmpty ? plainExplanationZh : plainExplanationEn
    }

    public func localizedBenchmark(localeCode: String) -> String {
        let isZh = ContractRedlineAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        if isZh && !marketBenchmarkZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return marketBenchmarkZh
        }
        return marketBenchmarkEn.isEmpty ? marketBenchmarkZh : marketBenchmarkEn
    }
}

/// Key notice window, renewal lock-in, or payment deadline extracted from the contract email.
public struct ContractDeadlineMilestone: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let labelEn: String
    public let labelZh: String
    public let rawExpression: String
    public var isVerifiedInSource: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case labelEn = "label_en"
        case labelZh = "label_zh"
        case rawExpression = "raw_expression"
        case isVerifiedInSource = "is_verified_in_source"
    }

    public init(
        id: String = UUID().uuidString,
        labelEn: String,
        labelZh: String,
        rawExpression: String,
        isVerifiedInSource: Bool = true
    ) {
        self.id = id
        self.labelEn = labelEn
        self.labelZh = labelZh
        self.rawExpression = rawExpression
        self.isVerifiedInSource = isVerifiedInSource
    }

    public func localizedLabel(localeCode: String) -> String {
        let isZh = ContractRedlineAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        if isZh && !labelZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return labelZh
        }
        return labelEn.isEmpty ? labelZh : labelEn
    }
}

/// Complete contract & terms risk decoding report for a single email message.
public struct ContractRedlineAiReport: Codable, Sendable, Equatable {
    public let messageId: String
    public let documentType: String
    public let overallGrade: String
    public let riskScore: Int
    public let detectedLanguageCode: String
    public let executiveSummaryEn: String
    public let executiveSummaryZh: String
    public var deadlines: [ContractDeadlineMilestone]
    public var findings: [ContractClauseAiFinding]
    public let source: ContractReportSource
    public let latencyMs: Int

    enum CodingKeys: String, CodingKey {
        case messageId = "message_id"
        case documentType = "document_type"
        case overallGrade = "overall_grade"
        case riskScore = "risk_score"
        case detectedLanguageCode = "detected_language_code"
        case executiveSummaryEn = "executive_summary_en"
        case executiveSummaryZh = "executive_summary_zh"
        case deadlines, findings, source
        case latencyMs = "latency_ms"
    }

    public init(
        messageId: String,
        documentType: String,
        overallGrade: String,
        riskScore: Int,
        detectedLanguageCode: String,
        executiveSummaryEn: String,
        executiveSummaryZh: String,
        deadlines: [ContractDeadlineMilestone],
        findings: [ContractClauseAiFinding],
        source: ContractReportSource,
        latencyMs: Int
    ) {
        self.messageId = messageId
        self.documentType = documentType
        self.overallGrade = overallGrade
        self.riskScore = riskScore
        self.detectedLanguageCode = detectedLanguageCode
        self.executiveSummaryEn = executiveSummaryEn
        self.executiveSummaryZh = executiveSummaryZh
        self.deadlines = deadlines
        self.findings = findings
        self.source = source
        self.latencyMs = latencyMs
    }

    public func localizedExecutiveSummary(localeCode: String) -> String {
        let isZh = ContractRedlineAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        if isZh && !executiveSummaryZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return executiveSummaryZh
        }
        return executiveSummaryEn.isEmpty ? executiveSummaryZh : executiveSummaryEn
    }

    public var unverifiedFindingCount: Int {
        findings.filter { $0.factGuardStatus == .unverifiedToken }.count
    }

    public var unverifiedDeadlineCount: Int {
        deadlines.filter { !$0.isVerifiedInSource }.count
    }

    public var criticalOrHighCount: Int {
        findings.filter { $0.riskLevel == .critical || $0.riskLevel == .high }.count
    }
}

/// Generated cross-language redline counter-proposal draft paired with mother-tongue back-translation.
public struct ContractCounterProposalDraft: Codable, Sendable, Equatable {
    public let stance: ContractNegotiationStance
    public let targetLanguage: TranslationTargetLanguage
    public let subject: String
    public let targetLanguageBody: String
    public let backTranslationBody: String
    public let coveredFindingIds: [String]
    public let unverifiedNumbers: [String]

    enum CodingKeys: String, CodingKey {
        case stance
        case targetLanguage = "target_language"
        case subject
        case targetLanguageBody = "target_language_body"
        case backTranslationBody = "back_translation_body"
        case coveredFindingIds = "covered_finding_ids"
        case unverifiedNumbers = "unverified_numbers"
    }

    public init(
        stance: ContractNegotiationStance,
        targetLanguage: TranslationTargetLanguage,
        subject: String,
        targetLanguageBody: String,
        backTranslationBody: String,
        coveredFindingIds: [String],
        unverifiedNumbers: [String] = []
    ) {
        self.stance = stance
        self.targetLanguage = targetLanguage
        self.subject = subject
        self.targetLanguageBody = targetLanguageBody
        self.backTranslationBody = backTranslationBody
        self.coveredFindingIds = coveredFindingIds
        self.unverifiedNumbers = unverifiedNumbers
    }
}

/// Zero-noise deterministic gate output deciding whether to display the reader contract redline banner.
public struct ContractSignalDetection: Sendable, Equatable {
    public let isDetected: Bool
    public let isDemoTrigger: Bool
    public let documentTypeHint: String
    public let matchedSignals: [String]
    public let signalCount: Int
    public let detectedLanguageCode: String

    public init(
        isDetected: Bool,
        isDemoTrigger: Bool = false,
        documentTypeHint: String,
        matchedSignals: [String],
        signalCount: Int,
        detectedLanguageCode: String
    ) {
        self.isDetected = isDetected
        self.isDemoTrigger = isDemoTrigger
        self.documentTypeHint = documentTypeHint
        self.matchedSignals = matchedSignals
        self.signalCount = signalCount
        self.detectedLanguageCode = detectedLanguageCode
    }
}
