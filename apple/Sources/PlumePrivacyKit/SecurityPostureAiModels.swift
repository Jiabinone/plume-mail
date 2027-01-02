import Foundation
import PlumeModels

/// Overall urgency rating for the mailbox security & domain trust posture.
public enum SecurityPostureAiUrgency: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case critical
    case elevated
    case steady

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .critical: return "exclamationmark.octagon.fill"
        case .elevated: return "exclamationmark.shield.fill"
        case .steady: return "checkmark.shield.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SecurityPostureAiL10n.string("posture_ai.urgency.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> SecurityPostureAiUrgency {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "critical", "high", "urgent", "severe", "p0":
            return .critical
        case "elevated", "medium", "moderate", "caution", "warning":
            return .elevated
        case "steady", "low", "healthy", "safe", "clean":
            return .steady
        default:
            if norm.contains("crit") || norm.contains("high") || norm.contains("urg") {
                return .critical
            }
            if norm.contains("elev") || norm.contains("warn") || norm.contains("med") {
                return .elevated
            }
            return .steady
        }
    }
}

/// Concrete policy action kind aligned with `DomainTrustLevel`.
public enum SecurityPostureAiActionKind: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case block
    case markSuspicious = "mark_suspicious"
    case trust

    public var id: String { rawValue }

    public var trustLevel: DomainTrustLevel {
        switch self {
        case .block: return .blocked
        case .markSuspicious: return .suspicious
        case .trust: return .trusted
        }
    }

    public init(trustLevel: DomainTrustLevel) {
        switch trustLevel {
        case .blocked: self = .block
        case .suspicious: self = .markSuspicious
        case .trusted: self = .trust
        }
    }

    public func localizedActionLabel(localeCode: String) -> String {
        SecurityPostureAiL10n.string("posture_ai.action.\(rawValue)", localeCode: localeCode)
    }
}

/// Detected contradiction between a saved `DomainTrustPolicy` and recent `SecurityAuditReport` findings.
public struct SecurityPostureAiConflict: Codable, Sendable, Hashable, Identifiable {
    public let id: String
    public let domain: String
    public let currentPolicyLevel: DomainTrustLevel
    public let findingCategory: String
    public let findingCount: Int
    public let explanation: String

    public init(
        id: String? = nil,
        domain: String,
        currentPolicyLevel: DomainTrustLevel,
        findingCategory: String,
        findingCount: Int,
        explanation: String
    ) {
        self.id = id ?? "\(domain)|\(currentPolicyLevel.rawValue)|\(findingCategory)"
        self.domain = domain
        self.currentPolicyLevel = currentPolicyLevel
        self.findingCategory = findingCategory
        self.findingCount = max(1, findingCount)
        self.explanation = explanation
    }
}

/// Actionable domain trust hardening recommendation surfaced in the AI Posture Drawer.
public struct SecurityPostureAiPolicyAction: Codable, Sendable, Hashable, Identifiable {
    public let id: String
    public let domain: String
    public let recommendedLevel: DomainTrustLevel
    public let rationale: String
    public let urgency: SecurityPostureAiUrgency
    public let affectedFindingsCount: Int

    public var actionKind: SecurityPostureAiActionKind {
        SecurityPostureAiActionKind(trustLevel: recommendedLevel)
    }

    public init(
        id: String? = nil,
        domain: String,
        recommendedLevel: DomainTrustLevel,
        rationale: String,
        urgency: SecurityPostureAiUrgency,
        affectedFindingsCount: Int
    ) {
        self.id = id ?? "\(domain)|\(recommendedLevel.rawValue)"
        self.domain = domain
        self.recommendedLevel = recommendedLevel
        self.rationale = rationale
        self.urgency = urgency
        self.affectedFindingsCount = max(1, affectedFindingsCount)
    }
}

/// Plain-language glossary card explaining an observed technical security signal.
public struct SecurityPostureAiTermExplanation: Codable, Sendable, Hashable, Identifiable {
    public let id: String
    public let term: String
    public let plainLanguageSummary: String

    public init(id: String? = nil, term: String, plainLanguageSummary: String) {
        self.id = id ?? term.lowercased()
        self.term = term
        self.plainLanguageSummary = plainLanguageSummary
    }
}

/// Holistic bilingual AI security posture assessment cached in SQLite KV.
public struct SecurityPostureAiReport: Codable, Sendable, Hashable {
    public let urgency: SecurityPostureAiUrgency
    public let headline: String
    public let executiveSummary: String
    public let secondarySummary: String?
    public let conflicts: [SecurityPostureAiConflict]
    public let recommendations: [SecurityPostureAiPolicyAction]
    public let glossaryNotes: [SecurityPostureAiTermExplanation]
    public let outputLanguage: TranslationTargetLanguage
    public var fromCache: Bool
    public let isHeuristicFallback: Bool
    public let isDemoSample: Bool
    public let generatedAtTs: Int64

    public init(
        urgency: SecurityPostureAiUrgency,
        headline: String,
        executiveSummary: String,
        secondarySummary: String? = nil,
        conflicts: [SecurityPostureAiConflict],
        recommendations: [SecurityPostureAiPolicyAction],
        glossaryNotes: [SecurityPostureAiTermExplanation],
        outputLanguage: TranslationTargetLanguage,
        fromCache: Bool = false,
        isHeuristicFallback: Bool = false,
        isDemoSample: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.urgency = urgency
        self.headline = headline
        self.executiveSummary = executiveSummary
        self.secondarySummary = secondarySummary
        self.conflicts = conflicts
        self.recommendations = recommendations
        self.glossaryNotes = glossaryNotes
        self.outputLanguage = outputLanguage
        self.fromCache = fromCache
        self.isHeuristicFallback = isHeuristicFallback
        self.isDemoSample = isDemoSample
        self.generatedAtTs = generatedAtTs
    }
}

/// Outbound communication intent for the Bilingual IT/Vendor Compliance Studio.
public enum SecurityComplianceIntent: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case vendorAuthFixRequest = "vendor_auth_fix_request"
    case itSecurityIncidentBrief = "it_security_incident_brief"
    case executiveComplianceAttestation = "executive_compliance_attestation"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .vendorAuthFixRequest: return "wrench.and.screwdriver.fill"
        case .itSecurityIncidentBrief: return "shield.lefthalf.filled.trianglebadge.exclamationmark"
        case .executiveComplianceAttestation: return "checkmark.seal.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SecurityPostureAiL10n.string("posture_ai.intent.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        SecurityPostureAiL10n.string("posture_ai.intent.\(rawValue).desc", localeCode: localeCode)
    }
}

/// Tone preset for compliance and escalation communications.
public enum SecurityComplianceTone: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case formal
    case urgent
    case collaborative

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        SecurityPostureAiL10n.string("posture_ai.tone.\(rawValue)", localeCode: localeCode)
    }
}

/// Generated cross-language vendor DMARC / IT escalation / compliance draft.
public struct SecurityComplianceDraft: Codable, Sendable, Hashable {
    public let intent: SecurityComplianceIntent
    public let tone: SecurityComplianceTone
    public let targetLanguage: TranslationTargetLanguage
    public let targetDomain: String?
    public let suggestedRecipient: String
    public var subject: String
    public var body: String
    public var backTranslationSubject: String?
    public var backTranslationBody: String?
    public var fromCache: Bool
    public let isHeuristicFallback: Bool
    public let isDemoSample: Bool
    public let generatedAtTs: Int64

    public init(
        intent: SecurityComplianceIntent,
        tone: SecurityComplianceTone,
        targetLanguage: TranslationTargetLanguage,
        targetDomain: String?,
        suggestedRecipient: String,
        subject: String,
        body: String,
        backTranslationSubject: String? = nil,
        backTranslationBody: String? = nil,
        fromCache: Bool = false,
        isHeuristicFallback: Bool = false,
        isDemoSample: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.intent = intent
        self.tone = tone
        self.targetLanguage = targetLanguage
        self.targetDomain = targetDomain
        self.suggestedRecipient = suggestedRecipient
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.fromCache = fromCache
        self.isHeuristicFallback = isHeuristicFallback
        self.isDemoSample = isDemoSample
        self.generatedAtTs = generatedAtTs
    }
}

/// Single verification item checked by the Zero-Leak Domain & Finding Fact Guard.
public struct SecurityComplianceFactGuardItem: Codable, Sendable, Hashable, Identifiable {
    public let id: String
    public let label: String
    public let token: String
    public let isViolation: Bool
    public let isPreserved: Bool

    public init(
        id: String? = nil,
        label: String,
        token: String,
        isViolation: Bool = false,
        isPreserved: Bool
    ) {
        self.id = id ?? "\(label)|\(token)|\(isViolation)"
        self.label = label
        self.token = token
        self.isViolation = isViolation
        self.isPreserved = isPreserved
    }
}

/// Verification report guaranteeing factual domain/score preservation AND zero private note leakage.
public struct SecurityComplianceFactGuardReport: Codable, Sendable, Hashable {
    public let requiredItems: [SecurityComplianceFactGuardItem]
    public let leakedPrivateNotes: [String]
    public let isClean: Bool
    public let preservedCount: Int
    public let totalRequiredCount: Int

    public init(
        requiredItems: [SecurityComplianceFactGuardItem],
        leakedPrivateNotes: [String]
    ) {
        self.requiredItems = requiredItems
        self.leakedPrivateNotes = leakedPrivateNotes
        self.preservedCount = requiredItems.filter(\.isPreserved).count
        self.totalRequiredCount = requiredItems.count
        let allRequiredOk = requiredItems.allSatisfy(\.isPreserved)
        self.isClean = leakedPrivateNotes.isEmpty && allRequiredOk
    }
}
