import Foundation
import PlumeModels

/// Tabs available inside the collapsible Image EXIF AI Privacy Auditor drawer.
public enum ImageExifAiDrawerTab: String, Codable, Sendable, CaseIterable, Identifiable {
    case audit
    case bilingualTags = "bilingual_tags"

    public var id: String { rawValue }

    public var sfSymbolName: String {
        switch self {
        case .audit: "shield.lefthalf.filled"
        case .bilingualTags: "character.book.closed"
        }
    }

    public var l10nKey: String {
        "image_exif_ai.tab.\(rawValue)"
    }
}

/// Overall AI safe-share privacy verdict for an inspected image attachment.
public enum ImageExifPrivacyVerdict: String, Codable, Sendable, CaseIterable {
    case clearToShare = "clear_to_share"
    case scrubBeforeExternalShare = "scrub_before_external_share"
    case highRiskHold = "high_risk_hold"

    public var sfSymbolName: String {
        switch self {
        case .clearToShare: "checkmark.seal.fill"
        case .scrubBeforeExternalShare: "exclamationmark.shield.fill"
        case .highRiskHold: "xmark.shield.fill"
        }
    }

    public var l10nKey: String {
        "image_exif_ai.verdict.\(rawValue)"
    }
}

/// Categorization of AI-diagnosed EXIF / GPS / IPTC / XMP privacy leak vectors.
public enum ImageExifLeakVectorKind: String, Codable, Sendable, CaseIterable {
    case geolocationGps = "geolocation_gps"
    case deviceFingerprint = "device_fingerprint"
    case editingTrail = "editing_trail"
    case iptcXmpText = "iptc_xmp_text"
    case timestampTimezone = "timestamp_timezone"

    public var sfSymbolName: String {
        switch self {
        case .geolocationGps: "location.fill.viewfinder"
        case .deviceFingerprint: "camera.aperture"
        case .editingTrail: "slider.horizontal.3"
        case .iptcXmpText: "text.bubble"
        case .timestampTimezone: "clock.badge.exclamationmark"
        }
    }

    public var l10nKey: String {
        "image_exif_ai.vector.\(rawValue)"
    }
}

/// Severity level for an individual EXIF / visual privacy finding.
public enum ImageExifRiskSeverity: String, Codable, Sendable, CaseIterable, Comparable {
    case low
    case medium
    case high

    private var rank: Int {
        switch self {
        case .low: 0
        case .medium: 1
        case .high: 2
        }
    }

    public static func < (lhs: ImageExifRiskSeverity, rhs: ImageExifRiskSeverity) -> Bool {
        lhs.rank < rhs.rank
    }

    public var l10nKey: String {
        "image_exif_ai.severity.\(rawValue)"
    }
}

/// A single AI-explained image privacy exposure mapped back to extracted EXIF/GPS/IPTC/XMP keys.
public struct ImageExifLeakFinding: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let kind: ImageExifLeakVectorKind
    public let severity: ImageExifRiskSeverity
    public let title: String
    public let explanation: String
    public let evidenceKeys: [String]
    public let remediationHint: String

    public init(
        id: String,
        kind: ImageExifLeakVectorKind,
        severity: ImageExifRiskSeverity,
        title: String,
        explanation: String,
        evidenceKeys: [String],
        remediationHint: String = ""
    ) {
        self.id = id
        self.kind = kind
        self.severity = severity
        self.title = title
        self.explanation = explanation
        self.evidenceKeys = evidenceKeys
        self.remediationHint = remediationHint
    }
}

/// AI-recommended scrub toggles mapping directly onto `ImageMetadataScrubOptions`.
public struct ImageExifRecommendedPreset: Codable, Sendable, Equatable {
    public let stripGps: Bool
    public let stripCameraAndLens: Bool
    public let stripCaptureTimeAndSoftware: Bool
    public let stripIptcAndXmp: Bool
    public let rationale: String

    public init(
        stripGps: Bool,
        stripCameraAndLens: Bool,
        stripCaptureTimeAndSoftware: Bool,
        stripIptcAndXmp: Bool,
        rationale: String
    ) {
        self.stripGps = stripGps
        self.stripCameraAndLens = stripCameraAndLens
        self.stripCaptureTimeAndSoftware = stripCaptureTimeAndSoftware
        self.stripIptcAndXmp = stripIptcAndXmp
        self.rationale = rationale
    }

    /// Converts the AI recommendation into a new `ImageMetadataScrubOptions` with safe defaults.
    public func toScrubOptions() -> ImageMetadataScrubOptions {
        ImageMetadataScrubOptions(
            stripGps: stripGps,
            stripCameraAndSerial: stripCameraAndLens,
            stripTimestamps: stripCaptureTimeAndSoftware,
            stripIptcAndXmp: stripIptcAndXmp,
            preserveOrientation: true,
            outputQuality: 0.92
        )
    }

    /// Applies the AI scrub flags while preserving the user's orientation and output quality settings.
    public func applying(to current: ImageMetadataScrubOptions) -> ImageMetadataScrubOptions {
        ImageMetadataScrubOptions(
            stripGps: stripGps,
            stripCameraAndSerial: stripCameraAndLens,
            stripTimestamps: stripCaptureTimeAndSoftware,
            stripIptcAndXmp: stripIptcAndXmp,
            preserveOrientation: current.preserveOrientation,
            outputQuality: current.outputQuality
        )
    }

    /// Returns `true` when `options` already matches all four AI scrub flags.
    public func matches(_ options: ImageMetadataScrubOptions) -> Bool {
        options.stripGps == stripGps
            && options.stripCameraAndSerial == stripCameraAndLens
            && options.stripTimestamps == stripCaptureTimeAndSoftware
            && options.stripIptcAndXmp == stripIptcAndXmp
    }
}

/// Complete AI Privacy Risk Audit report for an inspected image attachment.
public struct ImageExifAiAuditReport: Codable, Sendable, Equatable {
    public let filename: String
    public let targetLanguage: TranslationTargetLanguage
    public let verdict: ImageExifPrivacyVerdict
    public let riskScore: Int
    public let executiveSummary: String
    public let findings: [ImageExifLeakFinding]
    public let recommendedPreset: ImageExifRecommendedPreset
    public var fromCache: Bool
    public let usedFallback: Bool
    public let latencyMs: Int
    public let generatedAt: Date
    public let isDemo: Bool

    public init(
        filename: String,
        targetLanguage: TranslationTargetLanguage,
        verdict: ImageExifPrivacyVerdict,
        riskScore: Int,
        executiveSummary: String,
        findings: [ImageExifLeakFinding],
        recommendedPreset: ImageExifRecommendedPreset,
        fromCache: Bool = false,
        usedFallback: Bool = false,
        latencyMs: Int = 0,
        generatedAt: Date = Date(),
        isDemo: Bool = false
    ) {
        self.filename = filename
        self.targetLanguage = targetLanguage
        self.verdict = verdict
        self.riskScore = min(100, max(0, riskScore))
        self.executiveSummary = executiveSummary
        self.findings = findings
        self.recommendedPreset = recommendedPreset
        self.fromCache = fromCache
        self.usedFallback = usedFallback
        self.latencyMs = max(0, latencyMs)
        self.generatedAt = generatedAt
        self.isDemo = isDemo
    }
}

/// Single side-by-side bilingual IPTC/XMP/EXIF descriptive metadata item.
public struct ImageExifBilingualTagItem: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let rawKey: String
    public let label: String
    public let category: ImageMetadataCategory
    public let originalValue: String
    public let translatedValue: String
    public let isSensitive: Bool

    public init(
        id: String,
        rawKey: String,
        label: String,
        category: ImageMetadataCategory,
        originalValue: String,
        translatedValue: String,
        isSensitive: Bool
    ) {
        self.id = id
        self.rawKey = rawKey
        self.label = label
        self.category = category
        self.originalValue = originalValue
        self.translatedValue = translatedValue
        self.isSensitive = isSensitive
    }
}

/// Batch bilingual translation result for descriptive EXIF/IPTC/XMP image tags.
public struct ImageExifBilingualTagResult: Codable, Sendable, Equatable {
    public let targetLanguage: TranslationTargetLanguage
    public let items: [ImageExifBilingualTagItem]
    public var fromCache: Bool
    public let usedFallback: Bool
    public let summaryNote: String
    public let glossaryTermCount: Int
    public let isDemo: Bool
    public let generatedAt: Date

    public init(
        targetLanguage: TranslationTargetLanguage,
        items: [ImageExifBilingualTagItem],
        fromCache: Bool = false,
        usedFallback: Bool = false,
        summaryNote: String = "",
        glossaryTermCount: Int = 0,
        isDemo: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.targetLanguage = targetLanguage
        self.items = items
        self.fromCache = fromCache
        self.usedFallback = usedFallback
        self.summaryNote = summaryNote
        self.glossaryTermCount = glossaryTermCount
        self.isDemo = isDemo
        self.generatedAt = generatedAt
    }
}

/// Target audience for a generated Safe-Share Clearance cover note or compliance memo.
public enum ImageExifClearanceAudience: String, Codable, Sendable, CaseIterable, Identifiable {
    case externalClient = "external_client"
    case legalCompliance = "legal_compliance"
    case pressMedia = "press_media"
    case internalTeam = "internal_team"

    public var id: String { rawValue }

    public var sfSymbolName: String {
        switch self {
        case .externalClient: "building.2"
        case .legalCompliance: "scale.3d"
        case .pressMedia: "newspaper"
        case .internalTeam: "person.3"
        }
    }

    public var l10nKey: String {
        "image_exif_ai.clearance.audience.\(rawValue)"
    }

    public var descL10nKey: String {
        "image_exif_ai.clearance.audience.\(rawValue).desc"
    }

    /// External-facing audiences must never echo exact GPS coordinates or camera/lens serial numbers.
    public var isExternalFacing: Bool {
        switch self {
        case .externalClient, .legalCompliance, .pressMedia: true
        case .internalTeam: false
        }
    }
}

/// Structured Fact-Guard verification summary checking preserved photo facts & zero GPS/serial leakage.
public struct ImageExifClearanceFactGuard: Codable, Sendable, Equatable {
    public let preservedFacts: [String]
    public let missingFacts: [String]
    public let leakedSensitiveTokens: [String]
    public let isClean: Bool

    public init(
        preservedFacts: [String] = [],
        missingFacts: [String] = [],
        leakedSensitiveTokens: [String] = []
    ) {
        self.preservedFacts = preservedFacts
        self.missingFacts = missingFacts
        self.leakedSensitiveTokens = leakedSensitiveTokens
        self.isClean = missingFacts.isEmpty && leakedSensitiveTokens.isEmpty
    }

    public var warningStrings: [String] {
        var warnings: [String] = []
        for missing in missingFacts {
            warnings.append("Missing fact: \(missing)")
        }
        for leaked in leakedSensitiveTokens {
            warnings.append("Sensitive leak: \(leaked)")
        }
        return warnings
    }
}

/// Editable cross-language Safe-Share Clearance draft with back-translation and Fact Guard.
public struct ImageExifClearanceDraft: Codable, Sendable, Equatable {
    public let audience: ImageExifClearanceAudience
    public let targetLanguage: TranslationTargetLanguage
    public var recipientSuggestion: String
    public var subject: String
    public var body: String
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public var factGuardWarnings: [String]
    public var factGuard: ImageExifClearanceFactGuard
    public let isDemo: Bool
    public let usedFallback: Bool
    public let generatedAt: Date

    public var backTranslation: String {
        if backTranslationSubject.isEmpty { return backTranslationBody }
        if backTranslationBody.isEmpty { return backTranslationSubject }
        return "\(backTranslationSubject)\n\n\(backTranslationBody)"
    }

    public init(
        audience: ImageExifClearanceAudience,
        targetLanguage: TranslationTargetLanguage,
        recipientSuggestion: String = "",
        subject: String,
        body: String,
        backTranslationSubject: String = "",
        backTranslationBody: String,
        factGuardWarnings: [String] = [],
        factGuard: ImageExifClearanceFactGuard = ImageExifClearanceFactGuard(),
        isDemo: Bool = false,
        usedFallback: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.audience = audience
        self.targetLanguage = targetLanguage
        self.recipientSuggestion = recipientSuggestion
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.factGuardWarnings = factGuardWarnings
        self.factGuard = factGuard
        self.isDemo = isDemo
        self.usedFallback = usedFallback
        self.generatedAt = generatedAt
    }
}
