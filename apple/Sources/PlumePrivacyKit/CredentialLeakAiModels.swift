import Foundation
import PlumeModels

/// Overall AI exposure verdict across scanned credential leak findings.
public enum CredentialLeakOverallRisk: String, CaseIterable, Identifiable, Codable, Sendable, Equatable {
    case criticalExposure = "critical_exposure"
    case elevatedRisk = "elevated_risk"
    case mostlyNoise = "mostly_noise"
    case clean = "clean"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .criticalExposure: "exclamationmark.octagon.fill"
        case .elevatedRisk: "exclamationmark.triangle.fill"
        case .mostlyNoise: "sparkles.rectangle.stack"
        case .clean: "checkmark.shield.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        CredentialLeakAiL10n.string("cred_ai.risk.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> CredentialLeakOverallRisk {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "critical_exposure", "critical": return .criticalExposure
        case "elevated_risk", "elevated", "high": return .elevatedRisk
        case "mostly_noise", "noise", "low": return .mostlyNoise
        case "clean", "none": return .clean
        default: return .elevatedRisk
        }
    }
}

/// AI classification distinguishing live production secrets from placeholders.
public enum CredentialLeakAiClassification: String, CaseIterable, Identifiable, Codable, Sendable, Equatable {
    case likelyLiveCredential = "likely_live_credential"
    case needsVerification = "needs_verification"
    case likelyPlaceholder = "likely_placeholder"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        CredentialLeakAiL10n.string("cred_ai.class.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> CredentialLeakAiClassification {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "likely_live_credential", "live", "likely_live": return .likelyLiveCredential
        case "likely_placeholder", "placeholder", "false_positive", "noise": return .likelyPlaceholder
        default: return .needsVerification
        }
    }
}

/// Rotation SLA tier assigned by the AI Blast-Radius Auditor.
public enum CredentialLeakRotationUrgency: String, CaseIterable, Identifiable, Codable, Sendable, Equatable {
    case immediateP0 = "immediate_p0"
    case urgent24h = "urgent_24h"
    case standardReview = "standard_review"

    public var id: String { rawValue }

    public var sortRank: Int {
        switch self {
        case .immediateP0: 3
        case .urgent24h: 2
        case .standardReview: 1
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        CredentialLeakAiL10n.string("cred_ai.urgency.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> CredentialLeakRotationUrgency {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "immediate_p0", "p0", "immediate": return .immediateP0
        case "urgent_24h", "24h", "urgent": return .urgent24h
        default: return .standardReview
        }
    }
}

/// Per-finding AI blast-radius assessment and provider rotation playbook.
public struct CredentialLeakAiFindingAssessment: Identifiable, Codable, Sendable, Equatable {
    public var id: String { fingerprint }
    public let fingerprint: String
    public let classification: CredentialLeakAiClassification
    public let urgency: CredentialLeakRotationUrgency
    public let confidence: Double
    public let blastRadius: String
    public let rationale: String
    public let rotationSteps: [String]
    public let auditLogHint: String

    public init(
        fingerprint: String,
        classification: CredentialLeakAiClassification,
        urgency: CredentialLeakRotationUrgency,
        confidence: Double,
        blastRadius: String,
        rationale: String,
        rotationSteps: [String],
        auditLogHint: String
    ) {
        self.fingerprint = fingerprint
        self.classification = classification
        self.urgency = urgency
        self.confidence = min(1.0, max(0.0, confidence))
        self.blastRadius = blastRadius
        self.rationale = rationale
        self.rotationSteps = rotationSteps
        self.auditLogHint = auditLogHint
    }
}

/// Structured AI blast-radius audit report across credential findings.
public struct CredentialLeakAiAuditReport: Codable, Sendable, Equatable {
    public let overallRisk: CredentialLeakOverallRisk
    public let headline: String
    public let summary: String
    public let assessments: [CredentialLeakAiFindingAssessment]
    public let targetLanguage: TranslationTargetLanguage
    public let redactedTokenCount: Int
    public let generatedAtTs: Int64
    public let isDemoFallback: Bool
    public var fromCache: Bool
    public var isHeuristicFallback: Bool

    public init(
        overallRisk: CredentialLeakOverallRisk,
        headline: String,
        summary: String,
        assessments: [CredentialLeakAiFindingAssessment],
        targetLanguage: TranslationTargetLanguage,
        redactedTokenCount: Int,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        isDemoFallback: Bool = false,
        fromCache: Bool = false,
        isHeuristicFallback: Bool = false
    ) {
        self.overallRisk = overallRisk
        self.headline = headline
        self.summary = summary
        self.assessments = assessments
        self.targetLanguage = targetLanguage
        self.redactedTokenCount = max(0, redactedTokenCount)
        self.generatedAtTs = generatedAtTs
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
        self.isHeuristicFallback = isHeuristicFallback
    }

    public func assessment(for fingerprint: String) -> CredentialLeakAiFindingAssessment? {
        let norm = fingerprint.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !norm.isEmpty else { return nil }
        return assessments.first { $0.fingerprint.lowercased() == norm }
    }

    public var p0Count: Int {
        assessments.filter { $0.urgency == .immediateP0 }.count
    }

    public var needsVerificationCount: Int {
        assessments.filter { $0.classification == .needsVerification }.count
    }

    public var placeholderCount: Int {
        assessments.filter { $0.classification == .likelyPlaceholder }.count
    }

    public var placeholderFingerprints: [String] {
        assessments.filter { $0.classification == .likelyPlaceholder }.map(\.fingerprint)
    }
}

/// Filter options inside the AI Audit Drawer to focus on P0 risks or placeholders.
public enum CredentialLeakAuditFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case p0Only = "p0_only"
    case placeholdersOnly = "placeholders_only"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        CredentialLeakAiL10n.string("cred_ai.filter.\(rawValue)", localeCode: localeCode)
    }
}

/// Outbound security notice intent for alerting senders, vendors, or SecOps.
public enum CredentialLeakNoticeIntent: String, CaseIterable, Identifiable, Codable, Sendable, Equatable {
    case senderRevokeAlert = "sender_revoke_alert"
    case vendorKeyRevocation = "vendor_key_revocation"
    case secOpsEscalation = "secops_escalation"
    case colleagueSafeChannelReminder = "colleague_safe_channel_reminder"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .senderRevokeAlert: "exclamationmark.shield.fill"
        case .vendorKeyRevocation: "key.slash.fill"
        case .secOpsEscalation: "bell.badge.fill"
        case .colleagueSafeChannelReminder: "lock.rotation"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        CredentialLeakAiL10n.string("cred_ai.intent.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        CredentialLeakAiL10n.string("cred_ai.intent.\(rawValue).desc", localeCode: localeCode)
    }

    public static func defaultIntent(for finding: CredentialLeakFinding) -> CredentialLeakNoticeIntent {
        if finding.folderPath.lowercased() == "sent" {
            return finding.category == .apiKey || finding.category == .cloudAccessKey
                ? .vendorKeyRevocation
                : .colleagueSafeChannelReminder
        }
        return finding.severity == .critical ? .senderRevokeAlert : .colleagueSafeChannelReminder
    }
}

/// Tone presets for cross-language security incident notices.
public enum CredentialLeakNoticeTone: String, CaseIterable, Identifiable, Codable, Sendable, Equatable {
    case urgentDirect = "urgent_direct"
    case professionalCalm = "professional_calm"
    case formalCompliance = "formal_compliance"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        CredentialLeakAiL10n.string("cred_ai.tone.\(rawValue)", localeCode: localeCode)
    }
}

/// Result of scanning an outbound notice draft for accidental secret echoes.
public struct CredentialLeakSecretEchoCheck: Codable, Sendable, Equatable {
    public let isClean: Bool
    public let flaggedSnippets: [String]

    public init(isClean: Bool, flaggedSnippets: [String] = []) {
        self.isClean = isClean
        self.flaggedSnippets = flaggedSnippets
    }
}

/// Generated cross-language incident notice draft with back-translation & echo guard.
public struct CredentialLeakNoticeDraft: Codable, Sendable, Equatable {
    public let recipientEmail: String
    public let subject: String
    public let body: String
    public let backTranslation: String
    public let targetLanguage: TranslationTargetLanguage
    public let intent: CredentialLeakNoticeIntent
    public let tone: CredentialLeakNoticeTone
    public let echoCheck: CredentialLeakSecretEchoCheck
    public let isDemoFallback: Bool

    public init(
        recipientEmail: String,
        subject: String,
        body: String,
        backTranslation: String,
        targetLanguage: TranslationTargetLanguage,
        intent: CredentialLeakNoticeIntent,
        tone: CredentialLeakNoticeTone,
        echoCheck: CredentialLeakSecretEchoCheck,
        isDemoFallback: Bool = false
    ) {
        self.recipientEmail = recipientEmail
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.targetLanguage = targetLanguage
        self.intent = intent
        self.tone = tone
        self.echoCheck = echoCheck
        self.isDemoFallback = isDemoFallback
    }
}

/// SQLite KV cache envelope enforcing a 12-hour TTL for AI audit reports.
public struct CredentialLeakAiCacheEnvelope: Codable, Sendable, Equatable {
    public let cachedAtTs: Int64
    public let report: CredentialLeakAiAuditReport

    public init(cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970), report: CredentialLeakAiAuditReport) {
        self.cachedAtTs = cachedAtTs
        self.report = report
    }

    public func isExpired(
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        ttlSeconds: Int64 = 12 * 3600
    ) -> Bool {
        nowTs - cachedAtTs > ttlSeconds
    }
}
