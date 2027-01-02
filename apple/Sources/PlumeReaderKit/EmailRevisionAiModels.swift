import Foundation
import PlumeModels

/// Business/legal domain classification for a substantive email revision edit.
public enum EmailRevisionChangeCategory: String, Codable, Sendable, CaseIterable, Identifiable {
    case pricing
    case timelineSla = "timeline_sla"
    case legalLiability = "legal_liability"
    case scope
    case wording

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .pricing: "dollarsign.circle"
        case .timelineSla: "clock.badge.exclamationmark"
        case .legalLiability: "scale.3d"
        case .scope: "list.bullet.rectangle"
        case .wording: "text.quote"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        EmailRevisionAiL10n.string("rev_ai.category.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> EmailRevisionChangeCategory {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "pricing", "price", "financial", "cost", "payment", "commercial", "fee", "fees":
            return .pricing
        case "timeline_sla", "timeline", "sla", "schedule", "delivery", "milestone", "deadline", "support":
            return .timelineSla
        case "legal_liability", "legal", "liability", "compliance", "warranty", "indemnity", "risk", "terms":
            return .legalLiability
        case "scope", "deliverables", "license", "seats", "features":
            return .scope
        case "wording", "cosmetic", "formatting", "grammar", "style":
            return .wording
        default:
            if norm.contains("pric") || norm.contains("pay") || norm.contains("cost") || norm.contains("fee") {
                return .pricing
            }
            if norm.contains("time") || norm.contains("sla") || norm.contains("date") || norm.contains("deliver") {
                return .timelineSla
            }
            if norm.contains("legal") || norm.contains("liab") || norm.contains("iso") || norm.contains("comply") {
                return .legalLiability
            }
            if norm.contains("scope") || norm.contains("seat") || norm.contains("deliverable") {
                return .scope
            }
            return .wording
        }
    }
}

/// Risk / commercial impact severity for a revision change or overall report.
public enum EmailRevisionRiskSeverity: String, Codable, Sendable, CaseIterable, Identifiable {
    case critical
    case watch
    case favorable
    case neutral

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .critical: "exclamationmark.octagon.fill"
        case .watch: "exclamationmark.triangle.fill"
        case .favorable: "checkmark.seal.fill"
        case .neutral: "circle.fill"
        }
    }

    public var rank: Int {
        switch self {
        case .critical: 3
        case .watch: 2
        case .favorable: 1
        case .neutral: 0
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        EmailRevisionAiL10n.string("rev_ai.severity.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> EmailRevisionRiskSeverity {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch norm {
        case "critical", "high", "danger", "blocker", "severe":
            return .critical
        case "watch", "medium", "warning", "caution", "moderate":
            return .watch
        case "favorable", "positive", "good", "improved", "benefit":
            return .favorable
        default:
            return .neutral
        }
    }
}

/// Single substantive semantic change extracted from a revision diff pair.
public struct EmailRevisionSemanticChange: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let category: EmailRevisionChangeCategory
    public let severity: EmailRevisionRiskSeverity
    public let beforeExcerpt: String
    public let afterExcerpt: String
    public let bilingualSummary: String
    public let impactNote: String
    public let hunkIndex: Int?
    public let matchedLineHint: String?

    enum CodingKeys: String, CodingKey {
        case id, title, category, severity
        case beforeExcerpt = "before_excerpt"
        case afterExcerpt = "after_excerpt"
        case bilingualSummary = "bilingual_summary"
        case impactNote = "impact_note"
        case hunkIndex = "hunk_index"
        case matchedLineHint = "matched_line_hint"
    }

    public init(
        id: String = UUID().uuidString,
        title: String,
        category: EmailRevisionChangeCategory,
        severity: EmailRevisionRiskSeverity,
        beforeExcerpt: String,
        afterExcerpt: String,
        bilingualSummary: String,
        impactNote: String,
        hunkIndex: Int? = nil,
        matchedLineHint: String? = nil
    ) {
        self.id = id
        self.title = title
        self.category = category
        self.severity = severity
        self.beforeExcerpt = beforeExcerpt
        self.afterExcerpt = afterExcerpt
        self.bilingualSummary = bilingualSummary
        self.impactNote = impactNote
        self.hunkIndex = hunkIndex
        self.matchedLineHint = matchedLineHint
    }
}

/// Complete AI semantic redline brief for an email revision pair.
public struct EmailRevisionAiReport: Codable, Sendable, Equatable {
    public let detectedLanguage: String
    public let targetLanguage: String
    public let executiveSummary: String
    public let overallRisk: EmailRevisionRiskSeverity
    public let changes: [EmailRevisionSemanticChange]
    public let unchangedAssurances: [String]
    public var fromCache: Bool
    public var isDemoFallback: Bool
    public var isHeuristicFallback: Bool
    public let generatedAt: Date

    enum CodingKeys: String, CodingKey {
        case detectedLanguage = "detected_language"
        case targetLanguage = "target_language"
        case executiveSummary = "executive_summary"
        case overallRisk = "overall_risk"
        case changes
        case unchangedAssurances = "unchanged_assurances"
        case fromCache = "from_cache"
        case isDemoFallback = "is_demo_fallback"
        case isHeuristicFallback = "is_heuristic_fallback"
        case generatedAt = "generated_at"
    }

    public init(
        detectedLanguage: String,
        targetLanguage: String,
        executiveSummary: String,
        overallRisk: EmailRevisionRiskSeverity,
        changes: [EmailRevisionSemanticChange],
        unchangedAssurances: [String] = [],
        fromCache: Bool = false,
        isDemoFallback: Bool = false,
        isHeuristicFallback: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.detectedLanguage = detectedLanguage
        self.targetLanguage = targetLanguage
        self.executiveSummary = executiveSummary
        self.overallRisk = overallRisk
        self.changes = changes
        self.unchangedAssurances = unchangedAssurances
        self.fromCache = fromCache
        self.isDemoFallback = isDemoFallback
        self.isHeuristicFallback = isHeuristicFallback
        self.generatedAt = generatedAt
    }

    public func count(for severity: EmailRevisionRiskSeverity) -> Int {
        changes.filter { $0.severity == severity }.count
    }
}

/// User negotiation posture for drafting a cross-language counter-proposal reply.
public enum EmailRevisionNegotiationStance: String, Codable, Sendable, CaseIterable, Identifiable {
    case firm
    case balanced
    case clarifyAndAccept = "clarify_and_accept"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .firm: "shield.lefthalf.filled"
        case .balanced: "scale.3d"
        case .clarifyAndAccept: "checkmark.bubble"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        EmailRevisionAiL10n.string("rev_ai.stance.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        EmailRevisionAiL10n.string("rev_ai.stance.\(rawValue).desc", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .firm:
            return "Firm & Protect Terms: Politely push back on adverse changes, insist on preserving original baseline pricing/SLA/liability protections, and propose concrete redline conditions."
        case .balanced:
            return "Balanced Compromise: Acknowledge counterparty constraints while proposing a fair middle ground (e.g., phased milestones, split discounts, or capped liability trade-offs)."
        case .clarifyAndAccept:
            return "Accept with Clarifications: Express readiness to proceed while explicitly confirming exact numbers, dates, and deliverables in writing so there is zero ambiguity."
        }
    }
}

/// Editable cross-language counter-proposal draft paired with mother-tongue back-translation.
public struct EmailRevisionCounterDraft: Codable, Sendable, Equatable {
    public var targetLanguage: TranslationTargetLanguage
    public var subject: String
    public var body: String
    public var backTranslation: String
    public var negotiationNote: String
    public var isDemoFallback: Bool

    enum CodingKeys: String, CodingKey {
        case targetLanguage = "target_language"
        case subject, body
        case backTranslation = "back_translation"
        case negotiationNote = "negotiation_note"
        case isDemoFallback = "is_demo_fallback"
    }

    public init(
        targetLanguage: TranslationTargetLanguage,
        subject: String,
        body: String,
        backTranslation: String,
        negotiationNote: String = "",
        isDemoFallback: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.negotiationNote = negotiationNote
        self.isDemoFallback = isDemoFallback
    }
}

/// Deterministic factual preservation check item (currency, percentage, date, or numeric term).
public struct EmailRevisionFactualToken: Identifiable, Codable, Sendable, Equatable {
    public var id: String { token }
    public let token: String
    public let preserved: Bool

    public init(token: String, preserved: Bool) {
        self.token = token
        self.preserved = preserved
    }
}
