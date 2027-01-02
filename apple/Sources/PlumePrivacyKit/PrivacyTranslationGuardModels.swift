import Foundation
import PlumeModels

/// Severity rating for a cloud-translation or sender-policy privacy boundary finding.
public enum PrivacyTranslationGuardSeverity: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case high
    case medium
    case low

    public var id: String { rawValue }

    public var sortRank: Int {
        switch self {
        case .high: return 0
        case .medium: return 1
        case .low: return 2
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        PrivacyTranslationGuardL10n.string("ptg.severity.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> PrivacyTranslationGuardSeverity {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch norm {
        case "high", "critical", "severe", "urgent":
            return .high
        case "medium", "moderate", "warning", "elevated":
            return .medium
        case "low", "info", "minor":
            return .low
        default:
            return .medium
        }
    }
}

/// Specific category of privacy × translation boundary risk detected locally.
public enum PrivacyTranslationGuardRiskKind: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case confidentialCloudAutoTranslate = "confidential_cloud_auto_translate"
    case composeCloudExposure = "compose_cloud_exposure"
    case trackerTrustedImageSender = "tracker_trusted_image_sender"
    case globalAutoTranslateUnguarded = "global_auto_translate_unguarded"

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .confidentialCloudAutoTranslate: return "exclamationmark.shield.fill"
        case .composeCloudExposure: return "square.and.pencil"
        case .trackerTrustedImageSender: return "eye.trianglebadge.exclamationmark"
        case .globalAutoTranslateUnguarded: return "globe.badge.chevron.backward"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        PrivacyTranslationGuardL10n.string("ptg.risk_kind.\(rawValue)", localeCode: localeCode)
    }
}

/// Concrete one-click remediation action that updates real `AppStore` state.
public enum PrivacyTranslationGuardActionKind: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case pinOnDeviceSystemTranslation = "pin_on_device_system_translation"
    case disableAutoTranslate = "disable_auto_translate"
    case enableComposeLocalOnly = "enable_compose_local_only"
    case revokeTrustedSender = "revoke_trusted_sender"

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .pinOnDeviceSystemTranslation: return "cpu"
        case .disableAutoTranslate: return "hand.raised.fill"
        case .enableComposeLocalOnly: return "lock.shield.fill"
        case .revokeTrustedSender: return "eye.slash.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        PrivacyTranslationGuardL10n.string("ptg.action.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> PrivacyTranslationGuardActionKind? {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "pin_on_device_system_translation", "pin_on_device", "system_translation", "on_device":
            return .pinOnDeviceSystemTranslation
        case "disable_auto_translate", "never_translate", "disable_translate":
            return .disableAutoTranslate
        case "enable_compose_local_only", "compose_local_only", "local_compose":
            return .enableComposeLocalOnly
        case "revoke_trusted_sender", "untrust_sender", "revoke_whitelist":
            return .revokeTrustedSender
        default:
            return nil
        }
    }
}

/// Functional sensitivity classification of a sender address or domain.
public enum PrivacyTranslationDomainCategory: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case finance
    case legal
    case hrPayroll = "hr_payroll"
    case healthcare
    case securityAuth = "security_auth"
    case marketingTracker = "marketing_tracker"
    case general

    public var id: String { rawValue }

    public var isSensitive: Bool {
        switch self {
        case .finance, .legal, .hrPayroll, .healthcare, .securityAuth:
            return true
        case .marketingTracker, .general:
            return false
        }
    }

    public var symbolName: String {
        switch self {
        case .finance: return "banknote.fill"
        case .legal: return "building.columns.fill"
        case .hrPayroll: return "person.text.rectangle.fill"
        case .healthcare: return "cross.case.fill"
        case .securityAuth: return "key.fill"
        case .marketingTracker: return "megaphone.fill"
        case .general: return "envelope.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        PrivacyTranslationGuardL10n.string("ptg.domain_cat.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> PrivacyTranslationDomainCategory {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "finance", "banking", "billing": return .finance
        case "legal", "law", "compliance", "nda": return .legal
        case "hr_payroll", "hr", "payroll": return .hrPayroll
        case "healthcare", "health", "medical": return .healthcare
        case "security_auth", "security", "auth": return .securityAuth
        case "marketing_tracker", "marketing", "tracker": return .marketingTracker
        default: return .general
        }
    }
}

/// Overall boundary health tier derived from the 0–100 guard score.
public enum PrivacyTranslationGuardTier: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case strong
    case moderate
    case attention

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        PrivacyTranslationGuardL10n.string("ptg.tier.\(rawValue)", localeCode: localeCode)
    }
}

/// Single deterministic boundary risk item surfaced in the Radar tab and summary card.
public struct PrivacyTranslationGuardFinding: Codable, Sendable, Hashable, Identifiable {
    public let id: String
    public let kind: PrivacyTranslationGuardRiskKind
    public let severity: PrivacyTranslationGuardSeverity
    public let targetIdentifier: String
    public let domainCategory: PrivacyTranslationDomainCategory
    public let title: String
    public let detail: String
    public let recommendedAction: PrivacyTranslationGuardActionKind
    public let isDemoSample: Bool

    public init(
        id: String? = nil,
        kind: PrivacyTranslationGuardRiskKind,
        severity: PrivacyTranslationGuardSeverity,
        targetIdentifier: String,
        domainCategory: PrivacyTranslationDomainCategory,
        title: String,
        detail: String,
        recommendedAction: PrivacyTranslationGuardActionKind,
        isDemoSample: Bool = false
    ) {
        self.id = id ?? "\(kind.rawValue)|\(targetIdentifier.lowercased())"
        self.kind = kind
        self.severity = severity
        self.targetIdentifier = targetIdentifier
        self.domainCategory = domainCategory
        self.title = title
        self.detail = detail
        self.recommendedAction = recommendedAction
        self.isDemoSample = isDemoSample
    }
}

/// Complete deterministic snapshot of the user's Privacy × Translation boundary posture.
public struct PrivacyTranslationGuardSnapshot: Codable, Sendable, Hashable {
    public let score: Int
    public let tier: PrivacyTranslationGuardTier
    public let cloudAiActive: Bool
    public let cloudEndpointLabel: String
    public let globalAutoTranslateEnabled: Bool
    public let preferredEngine: TranslationEngine
    public let composeTranslateLocalOnly: Bool
    public let confidentialSenderCount: Int
    public let riskyTrustedSenderCount: Int
    public let guardedSenderCount: Int
    public let findings: [PrivacyTranslationGuardFinding]
    public let usingDemoSamples: Bool
    public let scannedAtTs: Int64

    public var confidentialCloudRiskCount: Int {
        findings.filter {
            $0.kind == .confidentialCloudAutoTranslate || $0.kind == .globalAutoTranslateUnguarded
        }.count
    }

    public init(
        score: Int,
        tier: PrivacyTranslationGuardTier,
        cloudAiActive: Bool,
        cloudEndpointLabel: String,
        globalAutoTranslateEnabled: Bool,
        preferredEngine: TranslationEngine,
        composeTranslateLocalOnly: Bool,
        confidentialSenderCount: Int,
        riskyTrustedSenderCount: Int,
        guardedSenderCount: Int,
        findings: [PrivacyTranslationGuardFinding],
        usingDemoSamples: Bool,
        scannedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.score = max(0, min(100, score))
        self.tier = tier
        self.cloudAiActive = cloudAiActive
        self.cloudEndpointLabel = cloudEndpointLabel
        self.globalAutoTranslateEnabled = globalAutoTranslateEnabled
        self.preferredEngine = preferredEngine
        self.composeTranslateLocalOnly = composeTranslateLocalOnly
        self.confidentialSenderCount = max(0, confidentialSenderCount)
        self.riskyTrustedSenderCount = max(0, riskyTrustedSenderCount)
        self.guardedSenderCount = max(0, guardedSenderCount)
        self.findings = findings
        self.usingDemoSamples = usingDemoSamples
        self.scannedAtTs = scannedAtTs
    }
}

/// AI-synthesized bilingual hardening tip mapped to a concrete action.
public struct PrivacyTranslationGuardAiTip: Codable, Sendable, Hashable, Identifiable {
    public let id: String
    public let targetIdentifier: String
    public let domainCategory: PrivacyTranslationDomainCategory
    public let severity: PrivacyTranslationGuardSeverity
    public let recommendedAction: PrivacyTranslationGuardActionKind
    public let titleEn: String
    public let titleZh: String
    public let rationaleEn: String
    public let rationaleZh: String

    public init(
        id: String? = nil,
        targetIdentifier: String,
        domainCategory: PrivacyTranslationDomainCategory,
        severity: PrivacyTranslationGuardSeverity,
        recommendedAction: PrivacyTranslationGuardActionKind,
        titleEn: String,
        titleZh: String,
        rationaleEn: String,
        rationaleZh: String
    ) {
        self.id = id ?? "\(recommendedAction.rawValue)|\(targetIdentifier.lowercased())"
        self.targetIdentifier = targetIdentifier
        self.domainCategory = domainCategory
        self.severity = severity
        self.recommendedAction = recommendedAction
        self.titleEn = titleEn
        self.titleZh = titleZh
        self.rationaleEn = rationaleEn
        self.rationaleZh = rationaleZh
    }

    public func localizedTitle(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? titleZh : titleEn
    }

    public func localizedRationale(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? rationaleZh : rationaleEn
    }
}

/// Bilingual AI audit report and shareable data-boundary policy memo.
public struct PrivacyTranslationGuardAiReport: Codable, Sendable, Hashable {
    public let headlineEn: String
    public let headlineZh: String
    public let summaryEn: String
    public let summaryZh: String
    public let recommendations: [PrivacyTranslationGuardAiTip]
    public let policyBriefEn: String
    public let policyBriefZh: String
    public let usedDemoFallback: Bool
    public let isHeuristicFallback: Bool
    public let generatedAtTs: Int64

    public init(
        headlineEn: String,
        headlineZh: String,
        summaryEn: String,
        summaryZh: String,
        recommendations: [PrivacyTranslationGuardAiTip],
        policyBriefEn: String,
        policyBriefZh: String,
        usedDemoFallback: Bool = false,
        isHeuristicFallback: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.headlineEn = headlineEn
        self.headlineZh = headlineZh
        self.summaryEn = summaryEn
        self.summaryZh = summaryZh
        self.recommendations = recommendations
        self.policyBriefEn = policyBriefEn
        self.policyBriefZh = policyBriefZh
        self.usedDemoFallback = usedDemoFallback
        self.isHeuristicFallback = isHeuristicFallback
        self.generatedAtTs = generatedAtTs
    }

    public func headline(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? headlineZh : headlineEn
    }

    public func summary(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? summaryZh : summaryEn
    }

    public var bilingualPolicyBriefMarkdown: String {
        """
        \(policyBriefZh)

        ---

        \(policyBriefEn)
        """
    }
}
