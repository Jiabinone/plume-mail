import Foundation
import PlumeModels

/// Sensitivity classification tiers for outbound watermarked attachments.
public enum WatermarkSensitivityTier: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case internalUse = "internal_use"
    case confidential = "confidential"
    case strictlyConfidentialNda = "strictly_confidential_nda"
    case boardRestricted = "board_restricted"
    case legalPrivileged = "legal_privileged"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .internalUse: return "building.2.fill"
        case .confidential: return "lock.doc.fill"
        case .strictlyConfidentialNda: return "lock.shield.fill"
        case .boardRestricted: return "person.3.sequence.fill"
        case .legalPrivileged: return "building.columns.fill"
        }
    }

    public var defaultOpacity: Double {
        switch self {
        case .internalUse: return 0.16
        case .confidential: return 0.22
        case .strictlyConfidentialNda: return 0.26
        case .boardRestricted: return 0.28
        case .legalPrivileged: return 0.24
        }
    }

    public var defaultRotationDegrees: Double {
        switch self {
        case .internalUse: return -28.0
        case .confidential: return -32.0
        case .strictlyConfidentialNda: return -34.0
        case .boardRestricted: return -36.0
        case .legalPrivileged: return -30.0
        }
    }

    public var defaultTiled: Bool {
        switch self {
        case .internalUse: return false
        case .confidential, .strictlyConfidentialNda, .boardRestricted, .legalPrivileged: return true
        }
    }

    public var defaultTint: WatermarkTint {
        switch self {
        case .internalUse: return .slate
        case .confidential: return .crimson
        case .strictlyConfidentialNda: return .crimson
        case .boardRestricted: return .amber
        case .legalPrivileged: return .blue
        }
    }

    public var baselineRiskScore: Int {
        switch self {
        case .internalUse: return 38
        case .confidential: return 68
        case .strictlyConfidentialNda: return 84
        case .boardRestricted: return 90
        case .legalPrivileged: return 82
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeWatermarkAiL10n.string("wm_ai.tier.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> WatermarkSensitivityTier {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "internal_use", "internal", "internal_only":
            return .internalUse
        case "strictly_confidential_nda", "strictly_confidential", "nda", "do_not_forward":
            return .strictlyConfidentialNda
        case "board_restricted", "board", "executive", "term_sheet":
            return .boardRestricted
        case "legal_privileged", "legal", "privileged", "attorney_client":
            return .legalPrivileged
        case "confidential":
            return .confidential
        default:
            return .confidential
        }
    }
}

/// Legal & business register for generated bilingual confidentiality / non-forwarding notices.
public enum WatermarkNoticeTone: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case standardBusiness = "standard_business"
    case strictNda = "strict_nda"
    case boardRestricted = "board_restricted"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ComposeWatermarkAiL10n.string("wm_ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> WatermarkNoticeTone {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "strict_nda", "strict", "nda", "legal":
            return .strictNda
        case "board_restricted", "board", "executive":
            return .boardRestricted
        default:
            return .standardBusiness
        }
    }
}

/// Individual sensitive content signal detected in draft context or attachment preview.
public struct WatermarkSensitiveCue: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public let category: String
    public let excerpt: String
    public let explanation: String

    public init(
        id: String = UUID().uuidString,
        category: String,
        excerpt: String,
        explanation: String
    ) {
        self.id = id
        self.category = category
        self.excerpt = excerpt
        self.explanation = explanation
    }
}

/// Recommended vector/raster watermark parameters ready for one-click application to `WatermarkOptions`.
public struct WatermarkAiRecommendation: Codable, Sendable, Equatable, Hashable {
    public static let minSafeOpacity: Double = 0.08
    public static let maxSafeOpacity: Double = 0.45
    public static let maxStampTextLength: Int = 44

    public let stampText: String
    public let includeRecipient: Bool
    public let includeDate: Bool
    public let opacity: Double
    public let rotationDegrees: Double
    public let tiled: Bool

    public init(
        stampText: String,
        includeRecipient: Bool,
        includeDate: Bool,
        opacity: Double,
        rotationDegrees: Double,
        tiled: Bool
    ) {
        let cleaned = stampText
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        self.stampText = cleaned.count > Self.maxStampTextLength
            ? String(cleaned.prefix(Self.maxStampTextLength))
            : cleaned
        self.includeRecipient = includeRecipient
        self.includeDate = includeDate
        let safeOpacity = opacity.isFinite ? opacity : 0.22
        self.opacity = min(Self.maxSafeOpacity, max(Self.minSafeOpacity, safeOpacity))
        self.rotationDegrees = WatermarkOptions.clampedAngle(rotationDegrees)
        self.tiled = tiled
    }
}

/// Complete AI sensitivity evaluation, recommended watermark configuration, and bilingual NDA notice.
public struct ComposeWatermarkAiReport: Codable, Sendable, Equatable, Hashable {
    public let tier: WatermarkSensitivityTier
    public let riskScore: Int
    public let externalAudienceWarning: String?
    public let rationale: String
    public let cues: [WatermarkSensitiveCue]
    public let recommendation: WatermarkAiRecommendation
    public let targetLanguage: TranslationTargetLanguage
    public let tone: WatermarkNoticeTone
    public let bilingualNoticeTitle: String
    public let bilingualNoticeTarget: String
    public let bilingualNoticeBackTranslation: String
    public let culturalLegalNote: String
    public let usedLiveAi: Bool
    public let generatedAt: Date

    public init(
        tier: WatermarkSensitivityTier,
        riskScore: Int,
        externalAudienceWarning: String?,
        rationale: String,
        cues: [WatermarkSensitiveCue],
        recommendation: WatermarkAiRecommendation,
        targetLanguage: TranslationTargetLanguage,
        tone: WatermarkNoticeTone,
        bilingualNoticeTitle: String,
        bilingualNoticeTarget: String,
        bilingualNoticeBackTranslation: String,
        culturalLegalNote: String,
        usedLiveAi: Bool,
        generatedAt: Date = Date()
    ) {
        self.tier = tier
        self.riskScore = min(100, max(0, riskScore))
        self.externalAudienceWarning = externalAudienceWarning
        self.rationale = rationale
        self.cues = cues
        self.recommendation = recommendation
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.bilingualNoticeTitle = bilingualNoticeTitle
        self.bilingualNoticeTarget = bilingualNoticeTarget
        self.bilingualNoticeBackTranslation = bilingualNoticeBackTranslation
        self.culturalLegalNote = culturalLegalNote
        self.usedLiveAi = usedLiveAi
        self.generatedAt = generatedAt
    }
}

/// Input bundle passed to `ComposeWatermarkAiEngine` for classification & bilingual notice synthesis.
public struct ComposeWatermarkAiInput: Sendable, Equatable {
    public let attachmentId: UUID
    public let filename: String
    public let contentType: String
    public let sizeBytes: Int
    public let isPDF: Bool
    public let pdfTextPreview: String
    public let composeSubject: String
    public let composeBody: String
    public let recipientHint: String?
    public let targetLanguage: TranslationTargetLanguage
    public let tone: WatermarkNoticeTone

    public init(
        attachmentId: UUID,
        filename: String,
        contentType: String,
        sizeBytes: Int,
        isPDF: Bool,
        pdfTextPreview: String,
        composeSubject: String,
        composeBody: String,
        recipientHint: String?,
        targetLanguage: TranslationTargetLanguage,
        tone: WatermarkNoticeTone
    ) {
        self.attachmentId = attachmentId
        self.filename = filename
        self.contentType = contentType
        self.sizeBytes = sizeBytes
        self.isPDF = isPDF
        self.pdfTextPreview = pdfTextPreview
        self.composeSubject = composeSubject
        self.composeBody = composeBody
        self.recipientHint = recipientHint
        self.targetLanguage = targetLanguage
        self.tone = tone
    }
}
