import Foundation
import PlumeModels

/// Target etiquette language for cross-timezone courtesy messaging.
public enum ComposeTimezoneAiLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case auto = "auto"
    case zhHans = "zh-Hans"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case fr = "fr"
    case de = "de"
    case es = "es"

    public var id: String { rawValue }

    public static let selectableLanguages: [ComposeTimezoneAiLanguage] = [
        .auto, .en, .zhHans, .ja, .ko, .fr, .de, .es
    ]

    public static let concreteLanguages: [ComposeTimezoneAiLanguage] = [
        .en, .zhHans, .ja, .ko, .fr, .de, .es
    ]

    public var shortCode: String {
        switch self {
        case .auto: "AUTO"
        case .zhHans: "ZH"
        case .en: "EN"
        case .ja: "JA"
        case .ko: "KO"
        case .fr: "FR"
        case .de: "DE"
        case .es: "ES"
        }
    }

    public var nativeName: String {
        switch self {
        case .auto: "Auto"
        case .zhHans: "简体中文"
        case .en: "English"
        case .ja: "日本語"
        case .ko: "한국어"
        case .fr: "Français"
        case .de: "Deutsch"
        case .es: "Español"
        }
    }

    public var aiLanguageCode: String {
        switch self {
        case .auto: "en"
        case .zhHans: "zh-CN"
        default: rawValue
        }
    }

    public var translationTargetLanguage: TranslationTargetLanguage? {
        switch self {
        case .auto: nil
        case .zhHans: .zhHans
        case .en: .en
        case .ja: .ja
        case .ko: .ko
        case .fr: .fr
        case .de: .de
        case .es: .es
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        switch self {
        case .auto:
            return ComposeTimezoneAiL10n.string("tz_ai.lang.auto", localeCode: localeCode)
        default:
            return "\(shortCode) · \(nativeName)"
        }
    }
}

/// Register / tone for the generated cross-timezone courtesy note.
public enum ComposeTimezoneEtiquetteTone: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case warmRespectful
    case executiveBrief
    case urgentEscalation

    public var id: String { rawValue }

    public func localizedLabel(localeCode: String) -> String {
        switch self {
        case .warmRespectful:
            ComposeTimezoneAiL10n.string("tz_ai.tone.warm_respectful", localeCode: localeCode)
        case .executiveBrief:
            ComposeTimezoneAiL10n.string("tz_ai.tone.executive_brief", localeCode: localeCode)
        case .urgentEscalation:
            ComposeTimezoneAiL10n.string("tz_ai.tone.urgent_escalation", localeCode: localeCode)
        }
    }

    public var aiToneInstruction: String {
        switch self {
        case .warmRespectful:
            "warm, polite, cross-culturally respectful business etiquette with zero reply pressure"
        case .executiveBrief:
            "concise, executive, crisp cross-timezone acknowledgment"
        case .urgentEscalation:
            "polite yet urgent escalation apologizing for off-hours contact while explaining immediate priority"
        }
    }
}

/// Where to insert the generated courtesy phrase in the compose draft while preserving signature.
public enum ComposeTimezonePlacement: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case prependOpening
    case appendClosing

    public var id: String { rawValue }

    public func localizedLabel(localeCode: String) -> String {
        switch self {
        case .prependOpening:
            ComposeTimezoneAiL10n.string("tz_ai.placement.prepend_opening", localeCode: localeCode)
        case .appendClosing:
            ComposeTimezoneAiL10n.string("tz_ai.placement.append_closing", localeCode: localeCode)
        }
    }
}

/// Strategic verdict for when to send across detected recipient timezones.
public enum ComposeTimezoneTimingVerdict: String, Codable, Sendable, Equatable, Hashable {
    case sendNowFriendly
    case scheduleLocalMorning
    case weekendCaution
    case multiRegionOverlap

    public var systemImage: String {
        switch self {
        case .sendNowFriendly: "checkmark.circle.fill"
        case .scheduleLocalMorning: "sunrise.fill"
        case .weekendCaution: "calendar.badge.exclamationmark"
        case .multiRegionOverlap: "globe.badge.chevron.backward"
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        switch self {
        case .sendNowFriendly:
            ComposeTimezoneAiL10n.string("tz_ai.verdict.send_now_friendly", localeCode: localeCode)
        case .scheduleLocalMorning:
            ComposeTimezoneAiL10n.string("tz_ai.verdict.schedule_local_morning", localeCode: localeCode)
        case .weekendCaution:
            ComposeTimezoneAiL10n.string("tz_ai.verdict.weekend_caution", localeCode: localeCode)
        case .multiRegionOverlap:
            ComposeTimezoneAiL10n.string("tz_ai.verdict.multi_region_overlap", localeCode: localeCode)
        }
    }
}

/// A deterministic send-window candidate computed across recipient timezones.
public struct ComposeTimezoneWindowOption: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: String
    public var titleEn: String
    public var titleZh: String
    public var targetDate: Date
    public var coveredWorkingCount: Int
    public var totalRecipientCount: Int
    public var rationaleEn: String
    public var rationaleZh: String
    public var isRecommended: Bool
    public var isImmediate: Bool

    public init(
        id: String,
        titleEn: String,
        titleZh: String,
        targetDate: Date,
        coveredWorkingCount: Int,
        totalRecipientCount: Int,
        rationaleEn: String,
        rationaleZh: String,
        isRecommended: Bool,
        isImmediate: Bool = false
    ) {
        self.id = id
        self.titleEn = titleEn
        self.titleZh = titleZh
        self.targetDate = targetDate
        self.coveredWorkingCount = coveredWorkingCount
        self.totalRecipientCount = totalRecipientCount
        self.rationaleEn = rationaleEn
        self.rationaleZh = rationaleZh
        self.isRecommended = isRecommended
        self.isImmediate = isImmediate
    }

    public func localizedTitle(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? titleZh : titleEn
    }

    public func localizedRationale(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? rationaleZh : rationaleEn
    }
}

/// Cross-cultural business etiquette card for one resolved recipient timezone region.
public struct ComposeTimezoneCulturalNote: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: String
    public var regionLabelEn: String
    public var regionLabelZh: String
    public var timeZoneId: String
    public var localTimeFormatted: String
    public var inferredLanguage: ComposeTimezoneAiLanguage
    public var typicalWorkWindow: String
    public var etiquetteAdviceEn: String
    public var etiquetteAdviceZh: String
    public var courtesyStatus: RecipientCourtesyStatus

    public init(
        id: String,
        regionLabelEn: String,
        regionLabelZh: String,
        timeZoneId: String,
        localTimeFormatted: String,
        inferredLanguage: ComposeTimezoneAiLanguage,
        typicalWorkWindow: String,
        etiquetteAdviceEn: String,
        etiquetteAdviceZh: String,
        courtesyStatus: RecipientCourtesyStatus
    ) {
        self.id = id
        self.regionLabelEn = regionLabelEn
        self.regionLabelZh = regionLabelZh
        self.timeZoneId = timeZoneId
        self.localTimeFormatted = localTimeFormatted
        self.inferredLanguage = inferredLanguage
        self.typicalWorkWindow = typicalWorkWindow
        self.etiquetteAdviceEn = etiquetteAdviceEn
        self.etiquetteAdviceZh = etiquetteAdviceZh
        self.courtesyStatus = courtesyStatus
    }

    public func localizedRegionLabel(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? regionLabelZh : regionLabelEn
    }

    public func localizedAdvice(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? etiquetteAdviceZh : etiquetteAdviceEn
    }
}

/// Verifies that timezone codes, local clock times, and region anchors were preserved verbatim.
public struct ComposeTimezoneFactGuardReport: Codable, Sendable, Equatable, Hashable {
    public var requiredAnchors: [String]
    public var matchedAnchors: [String]
    public var missingAnchors: [String]

    public var isClean: Bool { missingAnchors.isEmpty }
    public var totalCount: Int { requiredAnchors.count }
    public var matchedCount: Int { matchedAnchors.count }

    public init(
        requiredAnchors: [String],
        matchedAnchors: [String],
        missingAnchors: [String]
    ) {
        self.requiredAnchors = requiredAnchors
        self.matchedAnchors = matchedAnchors
        self.missingAnchors = missingAnchors
    }
}

/// Complete cross-timezone etiquette & bilingual send-window advisory.
public struct ComposeTimezoneAiAdvisory: Codable, Sendable, Equatable {
    public var verdict: ComposeTimezoneTimingVerdict
    public var inferredPrimaryLanguage: ComposeTimezoneAiLanguage
    public var effectiveTargetLanguage: ComposeTimezoneAiLanguage
    public var strategySummaryEn: String
    public var strategySummaryZh: String
    public var windowOptions: [ComposeTimezoneWindowOption]
    public var culturalNotes: [ComposeTimezoneCulturalNote]
    public var courtesyNoteTarget: String
    public var courtesyNoteBackTranslation: String
    public var backTranslationLocaleCode: String
    public var factGuard: ComposeTimezoneFactGuardReport
    public var isOfflineHeuristic: Bool
    public var isUrgentDetected: Bool
    public var placement: ComposeTimezonePlacement
    public var tone: ComposeTimezoneEtiquetteTone
    public var generatedAt: Date

    public init(
        verdict: ComposeTimezoneTimingVerdict,
        inferredPrimaryLanguage: ComposeTimezoneAiLanguage,
        effectiveTargetLanguage: ComposeTimezoneAiLanguage,
        strategySummaryEn: String,
        strategySummaryZh: String,
        windowOptions: [ComposeTimezoneWindowOption],
        culturalNotes: [ComposeTimezoneCulturalNote],
        courtesyNoteTarget: String,
        courtesyNoteBackTranslation: String,
        backTranslationLocaleCode: String,
        factGuard: ComposeTimezoneFactGuardReport,
        isOfflineHeuristic: Bool,
        isUrgentDetected: Bool,
        placement: ComposeTimezonePlacement,
        tone: ComposeTimezoneEtiquetteTone,
        generatedAt: Date = Date()
    ) {
        self.verdict = verdict
        self.inferredPrimaryLanguage = inferredPrimaryLanguage
        self.effectiveTargetLanguage = effectiveTargetLanguage
        self.strategySummaryEn = strategySummaryEn
        self.strategySummaryZh = strategySummaryZh
        self.windowOptions = windowOptions
        self.culturalNotes = culturalNotes
        self.courtesyNoteTarget = courtesyNoteTarget
        self.courtesyNoteBackTranslation = courtesyNoteBackTranslation
        self.backTranslationLocaleCode = backTranslationLocaleCode
        self.factGuard = factGuard
        self.isOfflineHeuristic = isOfflineHeuristic
        self.isUrgentDetected = isUrgentDetected
        self.placement = placement
        self.tone = tone
        self.generatedAt = generatedAt
    }

    public func localizedStrategySummary(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? strategySummaryZh : strategySummaryEn
    }
}

/// Compact UI state container for the inline AI Etiquette Advisor & Studio.
public struct ComposeTimezoneAiSessionState: Sendable, Equatable {
    public var advisory: ComposeTimezoneAiAdvisory?
    public var isRunning: Bool
    public var preferredLanguage: ComposeTimezoneAiLanguage
    public var tone: ComposeTimezoneEtiquetteTone
    public var placement: ComposeTimezonePlacement
    public var showSecondaryBilingual: Bool
    public var errorMessage: String?

    public init(
        advisory: ComposeTimezoneAiAdvisory? = nil,
        isRunning: Bool = false,
        preferredLanguage: ComposeTimezoneAiLanguage = .auto,
        tone: ComposeTimezoneEtiquetteTone = .warmRespectful,
        placement: ComposeTimezonePlacement = .prependOpening,
        showSecondaryBilingual: Bool = true,
        errorMessage: String? = nil
    ) {
        self.advisory = advisory
        self.isRunning = isRunning
        self.preferredLanguage = preferredLanguage
        self.tone = tone
        self.placement = placement
        self.showSecondaryBilingual = showSecondaryBilingual
        self.errorMessage = errorMessage
    }
}
