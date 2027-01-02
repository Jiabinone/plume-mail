import Foundation
import PlumeModels

/// Semantic confidentiality categories layered on top of local regex redaction rules.
public enum SemanticRedactionCategory: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case commercialPricing = "commercial_pricing"
    case clientIdentity = "client_identity"
    case internalCodename = "internal_codename"
    case hrCompensation = "hr_compensation"
    case legalNda = "legal_nda"
    case foreignPii = "foreign_pii"

    public var id: String { rawValue }

    /// Canonical suffix used by `.labeledTag` (`[REDACTED:<TAG>]`).
    public var tagToken: String {
        switch self {
        case .commercialPricing: "PRICING"
        case .clientIdentity: "CLIENT"
        case .internalCodename: "CODENAME"
        case .hrCompensation: "HR"
        case .legalNda: "LEGAL"
        case .foreignPii: "PII"
        }
    }

    public var systemImage: String {
        switch self {
        case .commercialPricing: "dollarsign.circle.fill"
        case .clientIdentity: "building.2.fill"
        case .internalCodename: "tag.fill"
        case .hrCompensation: "person.badge.key.fill"
        case .legalNda: "doc.plaintext.fill"
        case .foreignPii: "globe"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        MessageRedactionAiL10n.string("redact_ai.category.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> SemanticRedactionCategory {
        guard let norm = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_") else {
            return .commercialPricing
        }
        if let exact = SemanticRedactionCategory(rawValue: norm) {
            return exact
        }
        if norm.contains("pric") || norm.contains("margin") || norm.contains("discount") || norm.contains("cost") || norm.contains("budget") {
            return .commercialPricing
        }
        if norm.contains("client") || norm.contains("customer") || norm.contains("partner") || norm.contains("company") || norm.contains("account") {
            return .clientIdentity
        }
        if norm.contains("code") || norm.contains("project") || norm.contains("internal") || norm.contains("secret") {
            return .internalCodename
        }
        if norm.contains("hr") || norm.contains("salary") || norm.contains("comp") || norm.contains("med") || norm.contains("perf") {
            return .hrCompensation
        }
        if norm.contains("legal") || norm.contains("nda") || norm.contains("liab") || norm.contains("clause") {
            return .legalNda
        }
        if norm.contains("pii") || norm.contains("addr") || norm.contains("foreign") || norm.contains("bank") {
            return .foreignPii
        }
        return .commercialPricing
    }
}

/// Risk severity assigned to an AI semantic confidentiality finding.
public enum SemanticRedactionSeverity: String, CaseIterable, Identifiable, Codable, Sendable, Hashable, Comparable {
    case high
    case medium
    case low

    public var id: String { rawValue }

    public var rank: Int {
        switch self {
        case .high: 3
        case .medium: 2
        case .low: 1
        }
    }

    public static func < (lhs: SemanticRedactionSeverity, rhs: SemanticRedactionSeverity) -> Bool {
        lhs.rank < rhs.rank
    }

    public var systemImage: String {
        switch self {
        case .high: "exclamationmark.triangle.fill"
        case .medium: "exclamationmark.circle.fill"
        case .low: "info.circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        MessageRedactionAiL10n.string("redact_ai.severity.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> SemanticRedactionSeverity {
        let norm = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        switch norm {
        case "high", "critical", "severe": return .high
        case "medium", "moderate", "watch": return .medium
        case "low", "minor", "info": return .low
        default: return .medium
        }
    }
}

/// A single AI-detected semantic confidentiality finding anchored to a verified UTF-16 span.
public struct SemanticRedactionFinding: Identifiable, Codable, Sendable, Hashable {
    public let id: String
    public let target: RedactionTarget
    public let category: SemanticRedactionCategory
    public let severity: SemanticRedactionSeverity
    public let quote: String
    public let replacementTag: String
    public let reason: String
    public let utf16Start: Int
    public let utf16Length: Int
    public let isHeuristicFallback: Bool

    public var nsRange: NSRange {
        NSRange(location: utf16Start, length: utf16Length)
    }

    public init(
        id: String? = nil,
        target: RedactionTarget,
        category: SemanticRedactionCategory,
        severity: SemanticRedactionSeverity,
        quote: String,
        replacementTag: String,
        reason: String,
        utf16Start: Int,
        utf16Length: Int,
        isHeuristicFallback: Bool = false
    ) {
        self.id = id ?? "ai:\(target.rawValue):\(category.rawValue):\(utf16Start):\(utf16Length)"
        self.target = target
        self.category = category
        self.severity = severity
        self.quote = quote
        self.replacementTag = replacementTag
        self.reason = reason
        self.utf16Start = utf16Start
        self.utf16Length = utf16Length
        self.isHeuristicFallback = isHeuristicFallback
    }

    /// Computes replacement string matching `RedactionStyle` for preview and export.
    public func maskedReplacement(style: RedactionStyle) -> String {
        switch style {
        case .bullets:
            return "••••••••"
        case .labeledTag, .partialLast4:
            let trimmed = replacementTag.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") && trimmed.count > 2 {
                return trimmed
            }
            return "[REDACTED:\(category.tagToken)]"
        }
    }
}

/// Full AI semantic confidentiality audit report for a message.
public struct SemanticRedactionReport: Codable, Sendable, Equatable {
    public let messageId: String
    public let targetLanguage: TranslationTargetLanguage
    public let overallRisk: SemanticRedactionSeverity
    public let executiveSummary: String
    public let findings: [SemanticRedactionFinding]
    public var fromCache: Bool
    public var isDemo: Bool
    public var isHeuristicFallback: Bool
    public let generatedAtTs: TimeInterval

    public init(
        messageId: String,
        targetLanguage: TranslationTargetLanguage,
        overallRisk: SemanticRedactionSeverity,
        executiveSummary: String,
        findings: [SemanticRedactionFinding],
        fromCache: Bool = false,
        isDemo: Bool = false,
        isHeuristicFallback: Bool = false,
        generatedAtTs: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.messageId = messageId
        self.targetLanguage = targetLanguage
        self.overallRisk = overallRisk
        self.executiveSummary = executiveSummary
        self.findings = findings
        self.fromCache = fromCache
        self.isDemo = isDemo
        self.isHeuristicFallback = isHeuristicFallback
        self.generatedAtTs = generatedAtTs
    }

    public var highRiskCount: Int {
        findings.filter { $0.severity == .high }.count
    }

    public var subjectFindings: [SemanticRedactionFinding] {
        findings.filter { $0.target == .subject }
    }

    public var bodyFindings: [SemanticRedactionFinding] {
        findings.filter { $0.target == .body }
    }
}

/// Target audience tone & privacy posture for the Safe Bilingual Forward Studio.
public enum SafeForwardAudience: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case externalClient = "external_client"
    case legalCompliance = "legal_compliance"
    case executiveBrief = "executive_brief"
    case partnerHandoff = "partner_handoff"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .externalClient: "person.2.fill"
        case .legalCompliance: "checkmark.shield.fill"
        case .executiveBrief: "briefcase.fill"
        case .partnerHandoff: "arrow.triangle.2.circlepath"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        MessageRedactionAiL10n.string("redact_ai.audience.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        MessageRedactionAiL10n.string("redact_ai.audience.\(rawValue).desc", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .externalClient:
            "Write for an external client: warm, clear, action-oriented, omitting all internal pricing concessions, margins, codenames, and staff details."
        case .legalCompliance:
            "Write for legal & compliance counsel: precise, neutral, structured summary of obligations and timeline without exposing privileged commercial figures or PII."
        case .executiveBrief:
            "Write for senior leadership: ultra-concise decision-ready brief (key context, risks, next steps) with zero confidential raw tokens."
        case .partnerHandoff:
            "Write for an external delivery partner: operational scope, milestones, and owners only, keeping customer identity and internal financials strictly sanitized."
        }
    }
}

/// Generated cross-language executive forward draft with back-translation and leakage audit state.
public struct SafeBilingualForwardDraft: Codable, Sendable, Equatable {
    public var subject: String
    public var body: String
    public let targetLanguage: TranslationTargetLanguage
    public let audience: SafeForwardAudience
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public var leakedTokens: [String]
    public let glossaryAppliedCount: Int
    public let isDemo: Bool

    public init(
        subject: String,
        body: String,
        targetLanguage: TranslationTargetLanguage,
        audience: SafeForwardAudience,
        backTranslationSubject: String = "",
        backTranslationBody: String = "",
        leakedTokens: [String] = [],
        glossaryAppliedCount: Int = 0,
        isDemo: Bool = false
    ) {
        self.subject = subject
        self.body = body
        self.targetLanguage = targetLanguage
        self.audience = audience
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.leakedTokens = leakedTokens
        self.glossaryAppliedCount = glossaryAppliedCount
        self.isDemo = isDemo
    }
}

/// Unified preview segment merging deterministic regex findings and AI semantic findings.
public struct CombinedRedactionSegment: Identifiable, Sendable, Equatable {
    public let id: String
    public let text: String
    public let isRedacted: Bool
    public let isSemanticAi: Bool
    public let regexFinding: RedactionFinding?
    public let semanticFinding: SemanticRedactionFinding?

    public init(
        id: String,
        text: String,
        isRedacted: Bool,
        isSemanticAi: Bool,
        regexFinding: RedactionFinding? = nil,
        semanticFinding: SemanticRedactionFinding? = nil
    ) {
        self.id = id
        self.text = text
        self.isRedacted = isRedacted
        self.isSemanticAi = isSemanticAi
        self.regexFinding = regexFinding
        self.semanticFinding = semanticFinding
    }
}
