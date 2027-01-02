import Foundation
import PlumeModels

/// Language family grouping for regional business localization profiles.
public enum ComposeRegionalLanguageFamily: String, CaseIterable, Identifiable, Sendable, Codable {
    case chinese
    case english
    case german
    case spanish
    case french
    case japanese

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ComposeRegionalLocalizerL10n.string("regional.family.\(rawValue)", localeCode: localeCode)
    }
}

/// Twelve regional business locale variants supported by the Regional Localizer Studio.
public enum ComposeRegionalLocale: String, CaseIterable, Identifiable, Sendable, Codable {
    case zhCN = "zh-CN"
    case zhTW = "zh-TW"
    case zhHK = "zh-HK"
    case enUS = "en-US"
    case enGB = "en-GB"
    case jaJP = "ja-JP"
    case deDE = "de-DE"
    case deCH = "de-CH"
    case esES = "es-ES"
    case esMX = "es-MX"
    case frFR = "fr-FR"
    case frCA = "fr-CA"

    public var id: String { rawValue }

    public var languageFamily: ComposeRegionalLanguageFamily {
        switch self {
        case .zhCN, .zhTW, .zhHK: .chinese
        case .enUS, .enGB: .english
        case .jaJP: .japanese
        case .deDE, .deCH: .german
        case .esES, .esMX: .spanish
        case .frFR, .frCA: .french
        }
    }

    public var regionBadge: String {
        switch self {
        case .zhCN: "CN"
        case .zhTW: "TW"
        case .zhHK: "HK"
        case .enUS: "US"
        case .enGB: "UK"
        case .jaJP: "JP"
        case .deDE: "DE"
        case .deCH: "CH"
        case .esES: "ES"
        case .esMX: "MX"
        case .frFR: "FR"
        case .frCA: "CA"
        }
    }

    public var flagEmoji: String {
        switch self {
        case .zhCN: "🇨🇳"
        case .zhTW: "🇹🇼"
        case .zhHK: "🇭🇰"
        case .enUS: "🇺🇸"
        case .enGB: "🇬🇧"
        case .jaJP: "🇯🇵"
        case .deDE: "🇩🇪"
        case .deCH: "🇨🇭"
        case .esES: "🇪🇸"
        case .esMX: "🇲🇽"
        case .frFR: "🇫🇷"
        case .frCA: "🇨🇦"
        }
    }

    public var nativeDisplayName: String {
        switch self {
        case .zhCN: "简体中文 (中国大陆)"
        case .zhTW: "繁體中文 (台灣)"
        case .zhHK: "繁體中文 (香港)"
        case .enUS: "English (US)"
        case .enGB: "English (UK)"
        case .jaJP: "日本語 (日本)"
        case .deDE: "Deutsch (DE)"
        case .deCH: "Deutsch (CH)"
        case .esES: "Español (ES)"
        case .esMX: "Español (MX)"
        case .frFR: "Français (FR)"
        case .frCA: "Français (CA)"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .zhCN, .zhTW, .zhHK: "character.zh"
        case .jaJP: "character.ja"
        case .enUS, .enGB, .deDE, .deCH, .esES, .esMX, .frFR, .frCA: "globe"
        }
    }

    public var dateConventionHint: String {
        switch self {
        case .zhCN: "YYYY年M月D日 · 24h"
        case .zhTW, .zhHK: "YYYY年M月D日 · 24h"
        case .enUS: "Month D, YYYY · 12h AM/PM"
        case .enGB: "D Month YYYY · 24h"
        case .jaJP: "YYYY年M月D日 (令和) · 24h"
        case .deDE, .deCH: "D. Month YYYY · 24h"
        case .esES, .esMX: "D de month de YYYY · 24h"
        case .frFR, .frCA: "D month YYYY · 24h"
        }
    }

    public var currencyTaxHint: String {
        switch self {
        case .zhCN: "CNY (¥) · 增值税 (VAT)"
        case .zhTW: "TWD (NT$) · 營業稅"
        case .zhHK: "HKD (HK$) · 利得稅"
        case .enUS: "USD ($) · Sales Tax · Imperial/US"
        case .enGB: "GBP (£) · VAT · Metric"
        case .jaJP: "JPY (¥) · 消費税 (税込/税抜)"
        case .deDE: "EUR (€) · MwSt. · ß"
        case .deCH: "CHF · MwSt. · ss (kein ß)"
        case .esES: "EUR (€) · IVA · vosotros"
        case .esMX: "MXN ($) · IVA · ustedes"
        case .frFR: "EUR (€) · TVA · Metro"
        case .frCA: "CAD ($) · TPS/TVQ · OQLF"
        }
    }

    public var timeConventionHint: String {
        switch self {
        case .enUS: "12-hour (AM/PM)"
        case .zhCN, .zhTW, .zhHK, .enGB, .jaJP, .deDE, .deCH, .esES, .esMX, .frFR, .frCA: "24-hour"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeRegionalLocalizerL10n.string("regional.locale.\(rawValue)", localeCode: localeCode)
    }

    public static func locales(for family: ComposeRegionalLanguageFamily) -> [ComposeRegionalLocale] {
        allCases.filter { $0.languageFamily == family }
    }
}

/// Classification of a regional localization adjustment.
public enum RegionalAdaptationCategory: String, CaseIterable, Identifiable, Sendable, Codable {
    case vocabulary
    case dateTime = "date_time"
    case currencyTax = "currency_tax"
    case spelling
    case businessConvention = "business_convention"
    case units

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .vocabulary: "text.book.closed"
        case .dateTime: "calendar.badge.clock"
        case .currencyTax: "banknote"
        case .spelling: "textformat.abc"
        case .businessConvention: "briefcase"
        case .units: "ruler"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeRegionalLocalizerL10n.string("regional.category.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> RegionalAdaptationCategory {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch norm {
        case "vocabulary", "lexical", "lexicon", "wording":
            return .vocabulary
        case "date_time", "datetime", "date", "time":
            return .dateTime
        case "currency_tax", "currency", "tax", "money":
            return .currencyTax
        case "spelling", "orthography":
            return .spelling
        case "business_convention", "convention", "etiquette", "register":
            return .businessConvention
        case "units", "unit", "measurement":
            return .units
        default:
            return .vocabulary
        }
    }
}

/// Single toggleable regional adaptation item produced by the scanner or AI engine.
public struct RegionalAdaptationItem: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let category: RegionalAdaptationCategory
    public let originalText: String
    public let localizedText: String
    public let explanation: String
    public var isEnabled: Bool

    public init(
        id: String = UUID().uuidString,
        category: RegionalAdaptationCategory,
        originalText: String,
        localizedText: String,
        explanation: String,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.category = category
        self.originalText = originalText
        self.localizedText = localizedText
        self.explanation = explanation
        self.isEnabled = isEnabled
    }
}

/// Alert for an ambiguous numeric date (e.g. `03/04/2027`) that risks US vs UK/EU misinterpretation.
public struct AmbiguousDateAlert: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let rawToken: String
    public let usInterpretation: String
    public let intlInterpretation: String
    public let recommendedRewrite: String
    public let rationale: String

    public init(
        id: String? = nil,
        rawToken: String,
        usInterpretation: String,
        intlInterpretation: String,
        recommendedRewrite: String,
        rationale: String
    ) {
        self.id = id ?? rawToken
        self.rawToken = rawToken
        self.usInterpretation = usInterpretation
        self.intlInterpretation = intlInterpretation
        self.recommendedRewrite = recommendedRewrite
        self.rationale = rationale
    }
}

/// Individual numeric or glossary preservation audit entry.
public struct RegionalFactGuardItem: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let token: String
    public let kind: String
    public let preserved: Bool

    public init(id: String? = nil, token: String, kind: String, preserved: Bool) {
        self.id = id ?? "\(kind):\(token)"
        self.token = token
        self.kind = kind
        self.preserved = preserved
    }
}

/// Verification report ensuring numbers, amounts, emails/URLs, and glossary terms were not corrupted.
public struct RegionalFactGuardReport: Codable, Sendable, Equatable {
    public let preservedCount: Int
    public let totalCount: Int
    public let missingTokens: [String]
    public let items: [RegionalFactGuardItem]
    public var isClean: Bool { missingTokens.isEmpty }

    public init(
        preservedCount: Int,
        totalCount: Int,
        missingTokens: [String],
        items: [RegionalFactGuardItem] = []
    ) {
        self.preservedCount = max(0, preservedCount)
        self.totalCount = max(preservedCount, totalCount)
        self.missingTokens = missingTokens
        self.items = items
    }
}

/// Complete Regional Locale, Lexical Variant & Convention Localization report.
public struct ComposeRegionalLocalizerReport: Codable, Sendable, Equatable {
    public let sourceLocale: ComposeRegionalLocale
    public let targetLocale: ComposeRegionalLocale
    public let localizedSubject: String
    public let localizedBody: String
    public let summaryNote: String
    public var adaptations: [RegionalAdaptationItem]
    public let ambiguousDateAlerts: [AmbiguousDateAlert]
    public let factGuard: RegionalFactGuardReport
    public let usedAi: Bool
    public let isDemoFallback: Bool
    public let usedLocalAi: Bool
    public let endpointHost: String
    public let modelName: String?
    public let latencyMs: Int?
    public let generatedAt: Date

    public init(
        sourceLocale: ComposeRegionalLocale,
        targetLocale: ComposeRegionalLocale,
        localizedSubject: String,
        localizedBody: String,
        summaryNote: String,
        adaptations: [RegionalAdaptationItem],
        ambiguousDateAlerts: [AmbiguousDateAlert],
        factGuard: RegionalFactGuardReport,
        usedAi: Bool,
        isDemoFallback: Bool,
        usedLocalAi: Bool,
        endpointHost: String,
        modelName: String? = nil,
        latencyMs: Int? = nil,
        generatedAt: Date = Date()
    ) {
        self.sourceLocale = sourceLocale
        self.targetLocale = targetLocale
        self.localizedSubject = localizedSubject
        self.localizedBody = localizedBody
        self.summaryNote = summaryNote
        self.adaptations = adaptations
        self.ambiguousDateAlerts = ambiguousDateAlerts
        self.factGuard = factGuard
        self.usedAi = usedAi
        self.isDemoFallback = isDemoFallback
        self.usedLocalAi = usedLocalAi
        self.endpointHost = endpointHost
        self.modelName = modelName
        self.latencyMs = latencyMs
        self.generatedAt = generatedAt
    }
}
