import Foundation
import PlumeModels

/// Delicate cross-cultural negotiation or pushback communication scenario.
public enum DiplomaticScenario: String, Codable, Sendable, CaseIterable, Identifiable {
    case politeDecline = "polite_decline"
    case scopePricePushback = "scope_price_pushback"
    case deadlineExtension = "deadline_extension"
    case overdueChase = "overdue_chase"
    case accountableApology = "accountable_apology"
    case firmBoundary = "firm_boundary"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .politeDecline: "hand.raised"
        case .scopePricePushback: "slider.horizontal.3"
        case .deadlineExtension: "calendar.badge.clock"
        case .overdueChase: "bell.badge"
        case .accountableApology: "heart.text.square"
        case .firmBoundary: "shield.lefthalf.filled"
        }
    }

    public var defaultRecommendedRung: DiplomaticFirmnessRung {
        switch self {
        case .politeDecline: .balancedDiplomatic
        case .scopePricePushback: .balancedDiplomatic
        case .deadlineExtension: .warmCushioning
        case .overdueChase: .balancedDiplomatic
        case .accountableApology: .warmCushioning
        case .firmBoundary: .firmPrincipled
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeDiplomaticLadderL10n.string("diplomatic.scenario.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeDiplomaticLadderL10n.string("diplomatic.scenario.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Target language paired with specific cultural etiquette & honorific norms.
public enum DiplomaticCulturalProfile: String, Codable, Sendable, CaseIterable, Identifiable {
    case enUS = "en_us"
    case enUK = "en_uk"
    case jaKeigo = "ja_keigo"
    case deSie = "de_sie"
    case frSoutenu = "fr_soutenu"
    case koHonorific = "ko_honorific"
    case zhHans = "zh_hans"

    public var id: String { rawValue }

    public var targetLanguage: TranslationTargetLanguage {
        switch self {
        case .enUS, .enUK: .en
        case .jaKeigo: .ja
        case .deSie: .de
        case .frSoutenu: .fr
        case .koHonorific: .ko
        case .zhHans: .zhHans
        }
    }

    public var aiLanguageCode: String {
        switch self {
        case .enUS: "en-US"
        case .enUK: "en-GB"
        case .jaKeigo: "ja"
        case .deSie: "de"
        case .frSoutenu: "fr"
        case .koHonorific: "ko"
        case .zhHans: "zh-CN"
        }
    }

    public var nativeLabel: String {
        switch self {
        case .enUS: "English (US Direct-Warm)"
        case .enUK: "English (UK Diplomatic)"
        case .jaKeigo: "日本語（ビジネス敬語）"
        case .deSie: "Deutsch (Formell Sie)"
        case .frSoutenu: "Français (Soutenu)"
        case .koHonorific: "한국어 (비즈니스 존댓말)"
        case .zhHans: "简体中文（高情商职场）"
        }
    }

    public var shortTag: String {
        switch self {
        case .enUS: "EN-US"
        case .enUK: "EN-UK"
        case .jaKeigo: "JA 敬語"
        case .deSie: "DE Sie"
        case .frSoutenu: "FR Vous"
        case .koHonorific: "KO 존댓말"
        case .zhHans: "ZH 敬辞"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeDiplomaticLadderL10n.string("diplomatic.profile.\(rawValue).title", localeCode: localeCode)
    }

    public func etiquetteHallmark(localeCode: String) -> String {
        ComposeDiplomaticLadderL10n.string("diplomatic.profile.\(rawValue).hallmark", localeCode: localeCode)
    }
}

/// 4 calibrated firmness levels along the diplomatic tone ladder.
public enum DiplomaticFirmnessRung: Int, Codable, Sendable, CaseIterable, Identifiable, Comparable {
    case warmCushioning = 1
    case balancedDiplomatic = 2
    case firmPrincipled = 3
    case formalEscalation = 4

    public var id: Int { rawValue }

    public static func < (lhs: DiplomaticFirmnessRung, rhs: DiplomaticFirmnessRung) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var stepLabel: String {
        "L\(rawValue)"
    }

    public var sfSymbol: String {
        switch self {
        case .warmCushioning: "feather"
        case .balancedDiplomatic: "scale.3d"
        case .firmPrincipled: "checkmark.shield"
        case .formalEscalation: "building.columns"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeDiplomaticLadderL10n.string("diplomatic.rung.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeDiplomaticLadderL10n.string("diplomatic.rung.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Severity rating for a cultural landmine detected in the user's draft.
public enum CulturalLandmineSeverity: String, Codable, Sendable, CaseIterable {
    case high
    case medium
    case advisory

    public var sortRank: Int {
        switch self {
        case .high: 0
        case .medium: 1
        case .advisory: 2
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeDiplomaticLadderL10n.string("diplomatic.landmine.severity.\(rawValue)", localeCode: localeCode)
    }
}

/// Single culturally blunt or high-friction phrase flagged in the user's draft.
public struct CulturalLandmineFinding: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let sourcePhrase: String
    public let severity: CulturalLandmineSeverity
    public let culturalRisk: String
    public let suggestedSoftener: String
    public let isDeterministic: Bool

    public init(
        id: String? = nil,
        sourcePhrase: String,
        severity: CulturalLandmineSeverity,
        culturalRisk: String,
        suggestedSoftener: String,
        isDeterministic: Bool = false
    ) {
        let normalized = sourcePhrase.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.id = id ?? "landmine-\(normalized)"
        self.sourcePhrase = sourcePhrase
        self.severity = severity
        self.culturalRisk = culturalRisk
        self.suggestedSoftener = suggestedSoftener
        self.isDeterministic = isDeterministic
    }
}

/// Deterministic numeric, currency, date, percentage, email, and ticket/ID fact-preservation summary.
public struct DiplomaticFactGuardSummary: Codable, Sendable, Equatable {
    public let checkedTokens: [String]
    public let missingTokens: [String]
    public let isAllPreserved: Bool

    public init(checkedTokens: [String], missingTokens: [String]) {
        self.checkedTokens = checkedTokens
        self.missingTokens = missingTokens
        self.isAllPreserved = missingTokens.isEmpty
    }
}

/// Single calibrated rung output containing target draft, native back-translation, etiquette rationale, and Fact-Guard.
public struct DiplomaticLadderRungDraft: Identifiable, Codable, Sendable, Equatable {
    public var id: Int { rung.rawValue }
    public let rung: DiplomaticFirmnessRung
    public let subject: String
    public let body: String
    public let backTranslation: String
    public let culturalRationale: String
    public let etiquetteMarkers: [String]
    public let factGuard: DiplomaticFactGuardSummary

    public init(
        rung: DiplomaticFirmnessRung,
        subject: String,
        body: String,
        backTranslation: String,
        culturalRationale: String,
        etiquetteMarkers: [String],
        factGuard: DiplomaticFactGuardSummary
    ) {
        self.rung = rung
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.culturalRationale = culturalRationale
        self.etiquetteMarkers = etiquetteMarkers
        self.factGuard = factGuard
    }
}

/// Complete 4-rung diplomatic tone ladder report with landmine analysis and recommended rung.
public struct DiplomaticLadderReport: Codable, Sendable, Equatable {
    public let scenario: DiplomaticScenario
    public let profile: DiplomaticCulturalProfile
    public let backTranslationLanguage: TranslationTargetLanguage
    public let landmines: [CulturalLandmineFinding]
    public let rungs: [DiplomaticLadderRungDraft]
    public let recommendedRung: DiplomaticFirmnessRung
    public let glossaryAppliedCount: Int
    public let isDemoFallback: Bool

    public init(
        scenario: DiplomaticScenario,
        profile: DiplomaticCulturalProfile,
        backTranslationLanguage: TranslationTargetLanguage,
        landmines: [CulturalLandmineFinding],
        rungs: [DiplomaticLadderRungDraft],
        recommendedRung: DiplomaticFirmnessRung,
        glossaryAppliedCount: Int,
        isDemoFallback: Bool
    ) {
        self.scenario = scenario
        self.profile = profile
        self.backTranslationLanguage = backTranslationLanguage
        self.landmines = landmines
        self.rungs = rungs.sorted { $0.rung < $1.rung }
        self.recommendedRung = recommendedRung
        self.glossaryAppliedCount = glossaryAppliedCount
        self.isDemoFallback = isDemoFallback
    }

    public func draft(for rung: DiplomaticFirmnessRung) -> DiplomaticLadderRungDraft? {
        rungs.first { $0.rung == rung } ?? rungs.first
    }
}

/// Interactive demo preset for `--demo` mode exploration across cross-cultural pushback scenarios.
public struct DiplomaticLadderDemoPreset: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let to: String
    public let subject: String
    public let body: String
    public let userIntent: String
    public let scenario: DiplomaticScenario
    public let profile: DiplomaticCulturalProfile

    public init(
        id: String,
        title: String,
        to: String,
        subject: String,
        body: String,
        userIntent: String,
        scenario: DiplomaticScenario,
        profile: DiplomaticCulturalProfile
    ) {
        self.id = id
        self.title = title
        self.to = to
        self.subject = subject
        self.body = body
        self.userIntent = userIntent
        self.scenario = scenario
        self.profile = profile
    }
}
