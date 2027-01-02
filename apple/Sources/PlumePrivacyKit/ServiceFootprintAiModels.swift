import Foundation
import PlumeModels

/// AI-assessed privacy exposure severity for a registered third-party service.
public enum FootprintAiRiskLevel: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case critical
    case high
    case moderate
    case low

    public var id: String { rawValue }

    public var rank: Int {
        switch self {
        case .critical: 4
        case .high: 3
        case .moderate: 2
        case .low: 1
        }
    }

    public var systemImage: String {
        switch self {
        case .critical: "exclamationmark.octagon.fill"
        case .high: "exclamationmark.triangle.fill"
        case .moderate: "shield.lefthalf.filled"
        case .low: "checkmark.shield.fill"
        }
    }

    public static func parse(_ raw: String?) -> FootprintAiRiskLevel {
        let normalized = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")

        switch normalized {
        case "critical", "severe", "urgent", "very_high":
            return .critical
        case "high", "elevated":
            return .high
        case "moderate", "medium", "caution", "warn":
            return .moderate
        case "low", "minimal", "safe", "benign":
            return .low
        default:
            if normalized.contains("crit") || normalized.contains("sever") { return .critical }
            if normalized.contains("high") { return .high }
            if normalized.contains("mod") || normalized.contains("med") { return .moderate }
            return .low
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ServiceFootprintAiL10n.string("footprint_ai.risk.\(rawValue)", localeCode: localeCode)
    }
}

/// Statutory privacy framework used to ground risk rationale and DSAR legal drafting.
public enum FootprintJurisdiction: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case auto
    case gdpr
    case ccpa
    case pipl
    case appi
    case general

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .auto: "wand.and.stars"
        case .gdpr: "globe.europe.africa.fill"
        case .ccpa: "building.columns.fill"
        case .pipl: "doc.text.fill"
        case .appi: "seal.fill"
        case .general: "globe"
        }
    }

    public static func parse(_ raw: String?) -> FootprintJurisdiction {
        let normalized = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")

        switch normalized {
        case "auto": return .auto
        case "gdpr", "eu", "uk_gdpr", "eu_gdpr": return .gdpr
        case "ccpa", "cpra", "california", "ccpa_cpra": return .ccpa
        case "pipl", "china", "prc": return .pipl
        case "appi", "japan": return .appi
        case "general", "standard", "global": return .general
        default:
            if normalized.contains("gdpr") { return .gdpr }
            if normalized.contains("ccpa") || normalized.contains("cpra") { return .ccpa }
            if normalized.contains("pipl") { return .pipl }
            if normalized.contains("appi") { return .appi }
            return .general
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ServiceFootprintAiL10n.string("footprint_ai.jurisdiction.\(rawValue)", localeCode: localeCode)
    }

    public func statutoryCitation(localeCode: String) -> String {
        ServiceFootprintAiL10n.string("footprint_ai.jurisdiction.\(rawValue).citation", localeCode: localeCode)
    }
}

/// Statutory or account-hygiene request kind supported by the DSAR Letter Studio.
public enum FootprintDsarRequestKind: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case erasureDeletion = "erasure_deletion"
    case dataPortability = "data_portability"
    case marketingOptOut = "marketing_opt_out"
    case aliasMigration = "alias_migration"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .erasureDeletion: "trash.slash.fill"
        case .dataPortability: "square.and.arrow.down.on.square.fill"
        case .marketingOptOut: "hand.raised.fill"
        case .aliasMigration: "arrow.triangle.2.circlepath"
        }
    }

    public static func parse(_ raw: String?) -> FootprintDsarRequestKind {
        let normalized = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")

        switch normalized {
        case "erasure_deletion", "erasure", "deletion", "delete": return .erasureDeletion
        case "data_portability", "portability", "export", "access": return .dataPortability
        case "marketing_opt_out", "opt_out", "unsubscribe": return .marketingOptOut
        case "alias_migration", "migration", "migrate": return .aliasMigration
        default: return .erasureDeletion
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ServiceFootprintAiL10n.string("footprint_ai.dsar_kind.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ServiceFootprintAiL10n.string("footprint_ai.dsar_kind.\(rawValue).desc", localeCode: localeCode)
    }
}

/// Filter applied from the AI Risk Auditor card to the service list.
public enum FootprintAiRiskFilter: String, Sendable, CaseIterable, Identifiable, Hashable {
    case all
    case criticalHigh = "critical_high"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ServiceFootprintAiL10n.string("footprint_ai.filter.\(rawValue)", localeCode: localeCode)
    }
}

/// Per-service AI privacy assessment stored inside `ServiceFootprintAiAuditReport`.
public struct ServiceFootprintAiServiceAssessment: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String { serviceDomain }
    public var serviceDomain: String
    public var riskLevel: FootprintAiRiskLevel
    public var recommendedStatus: ServiceMigrationStatus
    public var jurisdiction: FootprintJurisdiction
    public var rationale: String
    public var suggestedRecipientEmail: String

    enum CodingKeys: String, CodingKey {
        case serviceDomain = "service_domain"
        case riskLevel = "risk_level"
        case recommendedStatus = "recommended_status"
        case jurisdiction
        case rationale
        case suggestedRecipientEmail = "suggested_recipient_email"
    }

    public init(
        serviceDomain: String,
        riskLevel: FootprintAiRiskLevel,
        recommendedStatus: ServiceMigrationStatus,
        jurisdiction: FootprintJurisdiction,
        rationale: String,
        suggestedRecipientEmail: String
    ) {
        self.serviceDomain = serviceDomain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.riskLevel = riskLevel
        self.recommendedStatus = recommendedStatus
        self.jurisdiction = jurisdiction
        self.rationale = rationale
        self.suggestedRecipientEmail = suggestedRecipientEmail.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let domain = (try c.decodeIfPresent(String.self, forKey: .serviceDomain) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        self.serviceDomain = domain
        let riskRaw = try c.decodeIfPresent(String.self, forKey: .riskLevel)
        self.riskLevel = FootprintAiRiskLevel.parse(riskRaw)
        let statusRaw = (try c.decodeIfPresent(String.self, forKey: .recommendedStatus) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        self.recommendedStatus = ServiceMigrationStatus(rawValue: statusRaw) ?? .unreviewed
        let jurRaw = try c.decodeIfPresent(String.self, forKey: .jurisdiction)
        self.jurisdiction = FootprintJurisdiction.parse(jurRaw)
        self.rationale = try c.decodeIfPresent(String.self, forKey: .rationale) ?? ""
        self.suggestedRecipientEmail = (try c.decodeIfPresent(String.self, forKey: .suggestedRecipientEmail) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }
}

/// Portfolio-wide AI privacy risk audit report cached in SQLite (`translation.cache_get`/`cache_set`).
public struct ServiceFootprintAiAuditReport: Codable, Sendable, Equatable, Hashable {
    public var targetLanguage: String
    public var executiveBrief: String
    public var overallScore: Int
    public var assessmentsByDomain: [String: ServiceFootprintAiServiceAssessment]
    public var fromCache: Bool
    public var isDemo: Bool
    public var isHeuristicFallback: Bool
    public var generatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case targetLanguage = "target_language"
        case executiveBrief = "executive_brief"
        case overallScore = "overall_score"
        case assessmentsByDomain = "assessments_by_domain"
        case fromCache = "from_cache"
        case isDemo = "is_demo"
        case isHeuristicFallback = "is_heuristic_fallback"
        case generatedAtTs = "generated_at_ts"
    }

    public init(
        targetLanguage: String,
        executiveBrief: String,
        overallScore: Int,
        assessmentsByDomain: [String: ServiceFootprintAiServiceAssessment],
        fromCache: Bool = false,
        isDemo: Bool = false,
        isHeuristicFallback: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.targetLanguage = targetLanguage
        self.executiveBrief = executiveBrief
        self.overallScore = min(100, max(0, overallScore))
        self.assessmentsByDomain = assessmentsByDomain
        self.fromCache = fromCache
        self.isDemo = isDemo
        self.isHeuristicFallback = isHeuristicFallback
        self.generatedAtTs = generatedAtTs
    }

    public func assessment(for domain: String) -> ServiceFootprintAiServiceAssessment? {
        assessmentsByDomain[domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()]
    }

    public func withCacheFlag(_ cached: Bool) -> ServiceFootprintAiAuditReport {
        var copy = self
        copy.fromCache = cached
        return copy
    }

    public var criticalHighCount: Int {
        assessmentsByDomain.values.filter { $0.riskLevel == .critical || $0.riskLevel == .high }.count
    }

    public func recommendedCloseDomains(among records: [ServiceAccountRecord]) -> [String] {
        records.compactMap { rec in
            guard let assessment = assessment(for: rec.serviceDomain),
                  assessment.recommendedStatus == .close,
                  rec.migrationStatus != .close else {
                return nil
            }
            return rec.serviceDomain
        }
    }

    public func recommendedMigrateDomains(among records: [ServiceAccountRecord]) -> [String] {
        records.compactMap { rec in
            guard let assessment = assessment(for: rec.serviceDomain),
                  assessment.recommendedStatus == .migrate,
                  rec.migrationStatus != .migrate else {
                return nil
            }
            return rec.serviceDomain
        }
    }
}

/// Generated cross-language DSAR / account-deletion formal request with back-translation & fact verification.
public struct ServiceFootprintAiDsarDraft: Codable, Sendable, Equatable, Hashable {
    public var serviceDomain: String
    public var registeredAlias: String
    public var recipientEmail: String
    public var requestKind: FootprintDsarRequestKind
    public var jurisdiction: FootprintJurisdiction
    public var targetLanguage: TranslationTargetLanguage
    public var subject: String
    public var body: String
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public var verifiedFacts: [String]
    public var missingFacts: [String]
    public var isDemo: Bool

    public var isIdentityVerified: Bool {
        missingFacts.isEmpty && !verifiedFacts.isEmpty
    }

    public init(
        serviceDomain: String,
        registeredAlias: String,
        recipientEmail: String,
        requestKind: FootprintDsarRequestKind,
        jurisdiction: FootprintJurisdiction,
        targetLanguage: TranslationTargetLanguage,
        subject: String,
        body: String,
        backTranslationSubject: String = "",
        backTranslationBody: String = "",
        verifiedFacts: [String] = [],
        missingFacts: [String] = [],
        isDemo: Bool = false
    ) {
        self.serviceDomain = serviceDomain
        self.registeredAlias = registeredAlias
        self.recipientEmail = recipientEmail
        self.requestKind = requestKind
        self.jurisdiction = jurisdiction
        self.targetLanguage = targetLanguage
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.verifiedFacts = verifiedFacts
        self.missingFacts = missingFacts
        self.isDemo = isDemo
    }
}
