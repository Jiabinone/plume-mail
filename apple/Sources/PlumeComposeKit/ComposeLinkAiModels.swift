import Foundation
import PlumeModels

/// Overall pre-send risk verdict produced by the Compose Outbound Link AI Auditor.
public enum ComposeLinkAiVerdict: String, Codable, Sendable, CaseIterable, Equatable, Hashable {
    case ready
    case caution
    case block

    public var sfSymbol: String {
        switch self {
        case .ready: return "checkmark.shield.fill"
        case .caution: return "exclamationmark.shield.fill"
        case .block: return "xmark.shield.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeLinkAiL10n.string("compose_link_ai.verdict.\(rawValue)", localeCode: localeCode)
    }
}

/// Risk / hygiene categories classified for each outbound URL in a draft.
public enum ComposeLinkHazardKind: String, Codable, Sendable, CaseIterable, Equatable, Hashable {
    case internalOrStaging = "internal_or_staging"
    case secretQueryParam = "secret_query_param"
    case externalAccessWall = "external_access_wall"
    case urlShortener = "url_shortener"
    case insecureHttp = "insecure_http"
    case punycodeHost = "punycode_host"
    case trackingNoise = "tracking_noise"

    public var sfSymbol: String {
        switch self {
        case .internalOrStaging: return "network.slash"
        case .secretQueryParam: return "key.fill"
        case .externalAccessWall: return "lock.doc.fill"
        case .urlShortener: return "link.badge.plus"
        case .insecureHttp: return "lock.open.fill"
        case .punycodeHost: return "exclamationmark.triangle.fill"
        case .trackingNoise: return "tag.slash.fill"
        }
    }

    public var defaultSeverity: ComposeLinkAiSeverity {
        switch self {
        case .internalOrStaging, .secretQueryParam, .punycodeHost:
            return .high
        case .externalAccessWall, .urlShortener, .insecureHttp:
            return .medium
        case .trackingNoise:
            return .low
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeLinkAiL10n.string("compose_link_ai.hazard.\(rawValue)", localeCode: localeCode)
    }
}

/// Severity tier for a single outbound URL assessment.
public enum ComposeLinkAiSeverity: String, Codable, Sendable, Comparable, CaseIterable, Equatable, Hashable {
    case low
    case medium
    case high

    private var rank: Int {
        switch self {
        case .high: return 0
        case .medium: return 1
        case .low: return 2
        }
    }

    public static func < (lhs: ComposeLinkAiSeverity, rhs: ComposeLinkAiSeverity) -> Bool {
        lhs.rank < rhs.rank
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeLinkAiL10n.string("compose_link_ai.severity.\(rawValue)", localeCode: localeCode)
    }
}

/// Tone styles supported for the localized Reference Links & Access Guide card.
public enum ComposeLinkAiGuideTone: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case concise
    case formal
    case clientFriendly = "client_friendly"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ComposeLinkAiL10n.string("compose_link_ai.tone.\(rawValue)", localeCode: localeCode)
    }
}

/// Provenance of the outbound link audit report.
public enum ComposeLinkAiSource: String, Codable, Sendable, Equatable, Hashable {
    case ai
    case localFallback = "local_fallback"
}

/// Per-URL risk assessment, access-wall guidance, and localized label recommendation.
public struct ComposeLinkAiItemAssessment: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let rawUrl: String
    public var cleanUrl: String
    public let host: String
    public var hazards: [ComposeLinkHazardKind]
    public var severity: ComposeLinkAiSeverity
    public let strippedParams: [String]
    public let secretParamNames: [String]
    public let platformName: String?
    public var displayLabel: String
    public var accessNote: String
    public var recommendation: String
    public let occurrenceCount: Int

    public init(
        id: String? = nil,
        rawUrl: String,
        cleanUrl: String,
        host: String,
        hazards: [ComposeLinkHazardKind],
        severity: ComposeLinkAiSeverity,
        strippedParams: [String] = [],
        secretParamNames: [String] = [],
        platformName: String? = nil,
        displayLabel: String,
        accessNote: String,
        recommendation: String,
        occurrenceCount: Int = 1
    ) {
        self.id = id ?? rawUrl
        self.rawUrl = rawUrl
        self.cleanUrl = cleanUrl
        self.host = host
        self.hazards = hazards
        self.severity = severity
        self.strippedParams = strippedParams
        self.secretParamNames = secretParamNames
        self.platformName = platformName
        self.displayLabel = displayLabel
        self.accessNote = accessNote
        self.recommendation = recommendation
        self.occurrenceCount = max(1, occurrenceCount)
    }

    public var hasBlockingHazard: Bool {
        hazards.contains(.internalOrStaging) || hazards.contains(.secretQueryParam) || hazards.contains(.punycodeHost)
    }

    public var hasTrackingDiff: Bool {
        !strippedParams.isEmpty && cleanUrl != rawUrl
    }

    public var isSafeForRecipientGuide: Bool {
        !hazards.contains(.internalOrStaging) && !hazards.contains(.secretQueryParam) && !hazards.contains(.punycodeHost)
    }
}

/// Full pre-send outbound link audit report and bilingual Reference Links & Access Guide payload.
public struct ComposeLinkAiAuditReport: Codable, Sendable, Equatable {
    public static let empty = ComposeLinkAiAuditReport(
        verdict: .ready,
        summary: "",
        secondarySummary: "",
        items: [],
        suggestedGuideMarkdown: "",
        suggestedGuidePlainText: "",
        backTranslation: "",
        source: .localFallback,
        targetLanguage: .en,
        tone: .clientFriendly,
        hasExternalRecipients: false,
        glossaryAppliedCount: 0,
        isFromCache: false
    )

    public var verdict: ComposeLinkAiVerdict
    public var summary: String
    public var secondarySummary: String
    public var items: [ComposeLinkAiItemAssessment]
    public var suggestedGuideMarkdown: String
    public var suggestedGuidePlainText: String
    public var backTranslation: String
    public var source: ComposeLinkAiSource
    public var targetLanguage: TranslationTargetLanguage
    public var tone: ComposeLinkAiGuideTone
    public var hasExternalRecipients: Bool
    public var glossaryAppliedCount: Int
    public var isFromCache: Bool

    public init(
        verdict: ComposeLinkAiVerdict,
        summary: String,
        secondarySummary: String,
        items: [ComposeLinkAiItemAssessment],
        suggestedGuideMarkdown: String,
        suggestedGuidePlainText: String,
        backTranslation: String,
        source: ComposeLinkAiSource,
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeLinkAiGuideTone,
        hasExternalRecipients: Bool = false,
        glossaryAppliedCount: Int = 0,
        isFromCache: Bool = false
    ) {
        self.verdict = verdict
        self.summary = summary
        self.secondarySummary = secondarySummary
        self.items = items
        self.suggestedGuideMarkdown = suggestedGuideMarkdown
        self.suggestedGuidePlainText = suggestedGuidePlainText
        self.backTranslation = backTranslation
        self.source = source
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.hasExternalRecipients = hasExternalRecipients
        self.glossaryAppliedCount = glossaryAppliedCount
        self.isFromCache = isFromCache
    }

    public var internalOrSecretCount: Int {
        items.filter { $0.hazards.contains(.internalOrStaging) || $0.hazards.contains(.secretQueryParam) }.count
    }

    public var accessWallCount: Int {
        items.filter { $0.hazards.contains(.externalAccessWall) }.count
    }

    public var shortenerOrTrackingCount: Int {
        items.filter {
            $0.hazards.contains(.urlShortener)
                || $0.hazards.contains(.insecureHttp)
                || $0.hazards.contains(.trackingNoise)
                || $0.hazards.contains(.punycodeHost)
        }.count
    }

    public var trackedCount: Int {
        items.filter(\.hasTrackingDiff).count
    }

    public var shouldDisplayAuditStrip: Bool {
        items.contains { !$0.hazards.isEmpty }
    }
}

/// 6-hour persisted AI cache envelope stored via `translation.cache_set`.
public struct ComposeLinkAiCacheEnvelope: Codable, Sendable, Equatable {
    public let cachedAtTs: TimeInterval
    public let report: ComposeLinkAiAuditReport

    public init(cachedAtTs: TimeInterval = Date().timeIntervalSince1970, report: ComposeLinkAiAuditReport) {
        self.cachedAtTs = cachedAtTs
        self.report = report
    }

    public func isExpired(now: Date = Date()) -> Bool {
        now.timeIntervalSince1970 - cachedAtTs > 6 * 3600
    }
}
