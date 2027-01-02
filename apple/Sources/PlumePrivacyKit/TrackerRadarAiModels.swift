import Foundation
import PlumeModels

/// Regulatory framework or tone preset for cross-language tracker opt-out notices.
public enum TrackerOptOutFramework: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case gdprArt21Objection = "gdpr_art_21_objection"
    case ccpaCpraOptOut = "ccpa_cpra_opt_out"
    case piplConsentWithdrawal = "pipl_consent_withdrawal"
    case politeTrackingRemoval = "polite_tracking_removal"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .gdprArt21Objection: return "globe.europe.africa.fill"
        case .ccpaCpraOptOut: return "hand.raised.shield.fill"
        case .piplConsentWithdrawal: return "checkmark.shield.fill"
        case .politeTrackingRemoval: return "envelope.badge.shield.half.filled"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TrackerRadarAiL10n.string("tracker_ai.framework.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        TrackerRadarAiL10n.string("tracker_ai.framework.\(rawValue).desc", localeCode: localeCode)
    }

    public static func defaultFramework(
        for category: TrackerVendorCategory,
        targetLanguage: TranslationTargetLanguage
    ) -> TrackerOptOutFramework {
        if targetLanguage == .zhHans {
            return .piplConsentWithdrawal
        }
        switch category {
        case .salesSpyPixel, .analyticsAd:
            return targetLanguage == .en ? .gdprArt21Objection : .gdprArt21Objection
        case .marketingAutomation:
            return targetLanguage == .en ? .ccpaCpraOptOut : .gdprArt21Objection
        case .espDelivery, .unknown:
            return .politeTrackingRemoval
        }
    }

    public static func parse(_ raw: String?) -> TrackerOptOutFramework {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let direct = TrackerOptOutFramework(rawValue: norm) {
            return direct
        }
        if norm.contains("gdpr") || norm.contains("21") { return .gdprArt21Objection }
        if norm.contains("ccpa") || norm.contains("cpra") { return .ccpaCpraOptOut }
        if norm.contains("pipl") { return .piplConsentWithdrawal }
        return .politeTrackingRemoval
    }
}

/// Behavioral surveillance profiling vector identified across blocked tracker pixels.
public struct TrackerAiProfilingVector: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let severity: TrackerVendorRisk
    public let dataCollectedSummary: String
    public let affectedVendors: [String]
    public let blockedHits: Int

    public init(
        id: String,
        title: String,
        severity: TrackerVendorRisk,
        dataCollectedSummary: String,
        affectedVendors: [String],
        blockedHits: Int
    ) {
        self.id = id
        self.title = title
        self.severity = severity
        self.dataCollectedSummary = dataCollectedSummary
        self.affectedVendors = affectedVendors
        self.blockedHits = blockedHits
    }
}

/// Actionable domain trust policy recommendation produced by the AI Forensic Auditor.
public struct TrackerAiPolicyRecommendation: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let domain: String
    public let vendorName: String
    public let recommendedLevel: DomainTrustLevel
    public let rationale: String
    public let blockedCount: Int

    public init(
        id: String,
        domain: String,
        vendorName: String,
        recommendedLevel: DomainTrustLevel,
        rationale: String,
        blockedCount: Int
    ) {
        self.id = id
        self.domain = domain
        self.vendorName = vendorName
        self.recommendedLevel = recommendedLevel
        self.rationale = rationale
        self.blockedCount = blockedCount
    }
}

/// Complete bilingual AI surveillance audit report cached in SQLite KV.
public struct TrackerAiAuditReport: Codable, Sendable, Equatable {
    public let targetLanguage: TranslationTargetLanguage
    public let surveillanceRiskScore: Int
    public let headline: String
    public let executiveSummary: String
    public let bilingualSummary: String?
    public let profilingVectors: [TrackerAiProfilingVector]
    public let policyRecommendations: [TrackerAiPolicyRecommendation]
    public let topActionItems: [String]
    public var fromCache: Bool
    public let isHeuristicFallback: Bool
    public let generatedAtIso: String

    public init(
        targetLanguage: TranslationTargetLanguage,
        surveillanceRiskScore: Int,
        headline: String,
        executiveSummary: String,
        bilingualSummary: String? = nil,
        profilingVectors: [TrackerAiProfilingVector],
        policyRecommendations: [TrackerAiPolicyRecommendation],
        topActionItems: [String],
        fromCache: Bool = false,
        isHeuristicFallback: Bool = false,
        generatedAtIso: String
    ) {
        self.targetLanguage = targetLanguage
        self.surveillanceRiskScore = min(100, max(0, surveillanceRiskScore))
        self.headline = headline
        self.executiveSummary = executiveSummary
        self.bilingualSummary = bilingualSummary
        self.profilingVectors = profilingVectors
        self.policyRecommendations = policyRecommendations
        self.topActionItems = topActionItems
        self.fromCache = fromCache
        self.isHeuristicFallback = isHeuristicFallback
        self.generatedAtIso = generatedAtIso
    }
}

/// Deterministic fact-verification report checking that vendor, host, and count citations are preserved.
public struct TrackerAiEvidenceGuardReport: Codable, Sendable, Equatable, Hashable {
    public let verifiedHost: Bool
    public let verifiedVendor: Bool
    public let verifiedBlockedCount: Bool
    public let warnings: [String]
    public let isVerified: Bool

    public init(
        verifiedHost: Bool,
        verifiedVendor: Bool,
        verifiedBlockedCount: Bool,
        warnings: [String],
        isVerified: Bool? = nil
    ) {
        self.verifiedHost = verifiedHost
        self.verifiedVendor = verifiedVendor
        self.verifiedBlockedCount = verifiedBlockedCount
        self.warnings = warnings
        self.isVerified = isVerified ?? (verifiedHost && verifiedVendor && verifiedBlockedCount)
    }
}

/// Cross-language tracking-objection draft with optional UI-language back-translation and Evidence Guard.
public struct TrackerAiOptOutDraft: Codable, Sendable, Equatable {
    public let targetHost: String
    public let vendorName: String
    public let suggestedRecipient: String
    public let framework: TrackerOptOutFramework
    public let targetLanguage: TranslationTargetLanguage
    public var subject: String
    public var body: String
    public var backTranslationSubject: String?
    public var backTranslationBody: String?
    public var evidenceGuard: TrackerAiEvidenceGuardReport
    public var fromCache: Bool
    public var isHeuristicFallback: Bool

    public init(
        targetHost: String,
        vendorName: String,
        suggestedRecipient: String,
        framework: TrackerOptOutFramework,
        targetLanguage: TranslationTargetLanguage,
        subject: String,
        body: String,
        backTranslationSubject: String? = nil,
        backTranslationBody: String? = nil,
        evidenceGuard: TrackerAiEvidenceGuardReport,
        fromCache: Bool = false,
        isHeuristicFallback: Bool = false
    ) {
        self.targetHost = targetHost
        self.vendorName = vendorName
        self.suggestedRecipient = suggestedRecipient
        self.framework = framework
        self.targetLanguage = targetLanguage
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.evidenceGuard = evidenceGuard
        self.fromCache = fromCache
        self.isHeuristicFallback = isHeuristicFallback
    }
}

/// Sheet selection target launching `TrackerRadarAiOptOutSheetView` pre-scoped to a host/vendor.
public struct TrackerRadarOptOutTarget: Identifiable, Hashable, Sendable {
    public var id: String { "\(host)::\(vendorName)" }
    public let host: String
    public let vendorName: String
    public let category: TrackerVendorCategory
    public let risk: TrackerVendorRisk
    public let blockedCount: Int
    public let messageCount: Int

    public init(
        host: String,
        vendorName: String,
        category: TrackerVendorCategory,
        risk: TrackerVendorRisk,
        blockedCount: Int,
        messageCount: Int
    ) {
        self.host = host
        self.vendorName = vendorName
        self.category = category
        self.risk = risk
        self.blockedCount = blockedCount
        self.messageCount = messageCount
    }

    public init(hostItem: AttributedTrackerHost) {
        self.init(
            host: hostItem.host,
            vendorName: hostItem.vendorName,
            category: hostItem.category,
            risk: hostItem.risk,
            blockedCount: hostItem.blockedCount,
            messageCount: hostItem.messageCount
        )
    }

    public func displayVendorName(localeCode: String) -> String {
        if category == .unknown {
            return TrackerRadarL10n.string("tracker_radar.vendor.unknown", localeCode: localeCode)
        }
        return vendorName
    }
}
