import Foundation
import PlumeModels

// MARK: - AI Rule Audit Log Bilingual Forensics Models

public enum RuleAuditAiSeverity: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case criticalMisroute = "critical_misroute"
    case noisyOvermatch = "noisy_overmatch"
    case multilingualGap = "multilingual_gap"
    case deadRule = "dead_rule"
    case healthy = "healthy"

    public var id: String { rawValue }

    public var sortRank: Int {
        switch self {
        case .criticalMisroute: 0
        case .noisyOvermatch: 1
        case .multilingualGap: 2
        case .deadRule: 3
        case .healthy: 4
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        RuleAuditAiL10n.string("rule_audit_ai.severity.\(rawValue)", localeCode: localeCode)
    }
}

public enum RuleAuditAiStudioFilter: String, Sendable, CaseIterable, Identifiable {
    case all
    case critical
    case overmatch
    case multilingual
    case dead

    public var id: String { rawValue }

    public func localizedLabel(localeCode: String) -> String {
        RuleAuditAiL10n.string("rule_audit_ai.studio.filter.\(rawValue)", localeCode: localeCode)
    }

    public func matches(_ severity: RuleAuditAiSeverity) -> Bool {
        switch self {
        case .all: true
        case .critical: severity == .criticalMisroute
        case .overmatch: severity == .noisyOvermatch
        case .multilingual: severity == .multilingualGap
        case .dead: severity == .deadRule
        }
    }
}

public struct RuleAuditAiFinding: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let ruleId: String
    public let ruleName: String
    public let severity: RuleAuditAiSeverity
    public let sampleSubject: String
    public let translatedSubject: String
    public let fromAddr: String
    public let actionsSummary: String
    public let hitCount: UInt64
    public let explanation: String
    public let recommendedAction: String

    public init(
        id: String,
        ruleId: String,
        ruleName: String,
        severity: RuleAuditAiSeverity,
        sampleSubject: String,
        translatedSubject: String,
        fromAddr: String,
        actionsSummary: String,
        hitCount: UInt64,
        explanation: String,
        recommendedAction: String
    ) {
        self.id = id
        self.ruleId = ruleId
        self.ruleName = ruleName
        self.severity = severity
        self.sampleSubject = sampleSubject
        self.translatedSubject = translatedSubject
        self.fromAddr = fromAddr
        self.actionsSummary = actionsSummary
        self.hitCount = hitCount
        self.explanation = explanation
        self.recommendedAction = recommendedAction
    }
}

public struct RuleAuditAiPatchProposal: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let ruleId: String
    public let ruleName: String
    public let title: String
    public let rationale: String
    public let beforeSummary: String
    public let afterSummary: String
    public let addSubjectKeywords: [String]
    public let excludeSubjectKeywords: [String]
    public let disableDeleteToArchive: Bool
    public let requireMatchAll: Bool
    public var applied: Bool

    public init(
        id: String,
        ruleId: String,
        ruleName: String,
        title: String,
        rationale: String,
        beforeSummary: String,
        afterSummary: String,
        addSubjectKeywords: [String] = [],
        excludeSubjectKeywords: [String] = [],
        disableDeleteToArchive: Bool = false,
        requireMatchAll: Bool = false,
        applied: Bool = false
    ) {
        self.id = id
        self.ruleId = ruleId
        self.ruleName = ruleName
        self.title = title
        self.rationale = rationale
        self.beforeSummary = beforeSummary
        self.afterSummary = afterSummary
        self.addSubjectKeywords = addSubjectKeywords
        self.excludeSubjectKeywords = excludeSubjectKeywords
        self.disableDeleteToArchive = disableDeleteToArchive
        self.requireMatchAll = requireMatchAll
        self.applied = applied
    }
}

public struct RuleAuditAiFactCheck: Codable, Sendable, Equatable {
    public let passed: Bool
    public let verifiedRuleCount: Int
    public let verifiedHitCount: UInt64
    public let droppedHallucinatedCount: Int
    public let notes: [String]

    public init(
        passed: Bool,
        verifiedRuleCount: Int,
        verifiedHitCount: UInt64,
        droppedHallucinatedCount: Int,
        notes: [String] = []
    ) {
        self.passed = passed
        self.verifiedRuleCount = verifiedRuleCount
        self.verifiedHitCount = verifiedHitCount
        self.droppedHallucinatedCount = droppedHallucinatedCount
        self.notes = notes
    }
}

public struct RuleAuditAiReport: Codable, Sendable, Equatable {
    public let generatedAtTs: Int64
    public let localeCode: String
    public let targetLanguageCode: String
    public let executiveSummary: String
    public let findings: [RuleAuditAiFinding]
    public let proposals: [RuleAuditAiPatchProposal]
    public let factCheck: RuleAuditAiFactCheck
    public var fromCache: Bool
    public let isHeuristicFallback: Bool
    public let isDemo: Bool

    public init(
        generatedAtTs: Int64,
        localeCode: String,
        targetLanguageCode: String,
        executiveSummary: String,
        findings: [RuleAuditAiFinding],
        proposals: [RuleAuditAiPatchProposal],
        factCheck: RuleAuditAiFactCheck,
        fromCache: Bool = false,
        isHeuristicFallback: Bool = false,
        isDemo: Bool = false
    ) {
        self.generatedAtTs = generatedAtTs
        self.localeCode = localeCode
        self.targetLanguageCode = targetLanguageCode
        self.executiveSummary = executiveSummary
        self.findings = findings
        self.proposals = proposals
        self.factCheck = factCheck
        self.fromCache = fromCache
        self.isHeuristicFallback = isHeuristicFallback
        self.isDemo = isDemo
    }

    public var criticalCount: Int {
        findings.filter { $0.severity == .criticalMisroute }.count
    }

    public var overmatchCount: Int {
        findings.filter { $0.severity == .noisyOvermatch }.count
    }

    public var multilingualCount: Int {
        findings.filter { $0.severity == .multilingualGap }.count
    }

    public var deadRuleCount: Int {
        findings.filter { $0.severity == .deadRule }.count
    }

    public var actionableFindingsCount: Int {
        findings.filter { $0.severity != .healthy }.count
    }
}

public struct RuleAuditAiCacheEnvelope: Codable, Sendable, Equatable {
    public static let ttlSeconds: Int64 = 6 * 3_600

    public let cachedAtTs: Int64
    public let report: RuleAuditAiReport

    public init(cachedAtTs: Int64, report: RuleAuditAiReport) {
        self.cachedAtTs = cachedAtTs
        self.report = report
    }
}
