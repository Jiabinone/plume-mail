import Foundation

/// Supported Out-of-Office scenario presets for AI bilingual generation.
public enum OutOfOfficeAiScenario: String, Codable, CaseIterable, Identifiable, Sendable {
    case vacation
    case businessTravel = "business_travel"
    case conference
    case leave
    case holiday
    case custom

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .vacation: return "sun.max"
        case .businessTravel: return "airplane"
        case .conference: return "person.2.wave.2"
        case .leave: return "heart.text.square"
        case .holiday: return "calendar.badge.clock"
        case .custom: return "square.and.pencil"
        }
    }

    public func title(localeCode: String) -> String {
        OutOfOfficeAiL10n.string("ooo.ai.scenario.\(rawValue)", localeCode: localeCode)
    }

    public var promptDescription: String {
        switch self {
        case .vacation: return "Personal annual leave / vacation with limited email access"
        case .businessTravel: return "Business travel across time zones with intermittent connectivity"
        case .conference: return "Attending an industry conference or offsite summit with delayed replies"
        case .leave: return "Extended parental or medical leave with full delegation"
        case .holiday: return "Public or national holiday closure"
        case .custom: return "Custom Out-of-Office notice tailored to the user's extra instructions"
        }
    }
}

/// Supported cultural register and audience tone presets.
public enum OutOfOfficeAiTone: String, Codable, CaseIterable, Identifiable, Sendable {
    case clientProfessional = "client_professional"
    case executiveConcise = "executive_concise"
    case warmFriendly = "warm_friendly"
    case formalCompliance = "formal_compliance"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .clientProfessional: return "briefcase"
        case .executiveConcise: return "bolt.horizontal"
        case .warmFriendly: return "hand.wave"
        case .formalCompliance: return "checkmark.shield"
        }
    }

    public func title(localeCode: String) -> String {
        OutOfOfficeAiL10n.string("ooo.ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptDescription: String {
        switch self {
        case .clientProfessional:
            return "Polished, client-facing, reassuring, and respectful"
        case .executiveConcise:
            return "Crisp, high-signal, executive brevity with clear escalation"
        case .warmFriendly:
            return "Approachable, warm, collaborative colleague-friendly register"
        case .formalCompliance:
            return "Strict formal, legal/compliance-safe wording with explicit coverage boundaries"
        }
    }
}

/// Supported languages for primary and secondary Out-of-Office sections.
public enum OutOfOfficeAiLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case zhCN = "zh-CN"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"

    public var id: String { rawValue }

    public var badgeCode: String {
        switch self {
        case .zhCN: return "ZH"
        case .en: return "EN"
        case .ja: return "JA"
        case .ko: return "KO"
        case .de: return "DE"
        case .fr: return "FR"
        case .es: return "ES"
        }
    }

    public var nativeName: String {
        switch self {
        case .zhCN: return "简体中文"
        case .en: return "English"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .de: return "Deutsch"
        case .fr: return "Français"
        case .es: return "Español"
        }
    }

    public var promptLanguageName: String {
        switch self {
        case .zhCN: return "Simplified Chinese (zh-CN)"
        case .en: return "English (en)"
        case .ja: return "Japanese (ja)"
        case .ko: return "Korean (ko)"
        case .de: return "German (de)"
        case .fr: return "French (fr)"
        case .es: return "Spanish (es)"
        }
    }

    public func localizedName(localeCode: String) -> String {
        OutOfOfficeAiL10n.string("ooo.ai.lang.\(rawValue)", localeCode: localeCode)
    }

    public static func defaultPrimary(localeCode: String) -> OutOfOfficeAiLanguage {
        localeCode.lowercased().hasPrefix("zh") ? .zhCN : .en
    }

    public static func defaultSecondary(for primary: OutOfOfficeAiLanguage) -> OutOfOfficeAiLanguage {
        switch primary {
        case .zhCN: return .en
        case .en: return .zhCN
        case .ja, .ko, .de, .fr, .es: return .en
        }
    }
}

/// Output assembly layout for the generated Out-of-Office notice.
public enum OutOfOfficeAiLayoutMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case stackedBilingual = "stacked_bilingual"
    case primaryOnly = "primary_only"

    public var id: String { rawValue }

    public func title(localeCode: String) -> String {
        OutOfOfficeAiL10n.string("ooo.ai.layout.\(rawValue)", localeCode: localeCode)
    }
}

/// Structured input request passed to `OutOfOfficeAiEngine`.
public struct OutOfOfficeAiRequest: Codable, Hashable, Sendable {
    public var scenario: OutOfOfficeAiScenario
    public var tone: OutOfOfficeAiTone
    public var primaryLanguage: OutOfOfficeAiLanguage
    public var secondaryLanguage: OutOfOfficeAiLanguage?
    public var layoutMode: OutOfOfficeAiLayoutMode
    public var senderName: String
    public var startDate: Date?
    public var endDate: Date?
    public var delegateName: String
    public var delegateEmail: String
    public var emergencyContact: String
    public var extraNote: String

    public init(
        scenario: OutOfOfficeAiScenario = .vacation,
        tone: OutOfOfficeAiTone = .clientProfessional,
        primaryLanguage: OutOfOfficeAiLanguage = .en,
        secondaryLanguage: OutOfOfficeAiLanguage? = .zhCN,
        layoutMode: OutOfOfficeAiLayoutMode = .stackedBilingual,
        senderName: String = "",
        startDate: Date? = nil,
        endDate: Date? = nil,
        delegateName: String = "",
        delegateEmail: String = "",
        emergencyContact: String = "",
        extraNote: String = ""
    ) {
        self.scenario = scenario
        self.tone = tone
        self.primaryLanguage = primaryLanguage
        self.secondaryLanguage = secondaryLanguage
        self.layoutMode = layoutMode
        self.senderName = senderName
        self.startDate = startDate
        self.endDate = endDate
        self.delegateName = delegateName
        self.delegateEmail = delegateEmail
        self.emergencyContact = emergencyContact
        self.extraNote = extraNote
    }

    /// Secondary language effectively requested when bilingual layout is enabled and distinct from primary.
    public var effectiveSecondaryLanguage: OutOfOfficeAiLanguage? {
        guard layoutMode == .stackedBilingual,
              let secondaryLanguage,
              secondaryLanguage != primaryLanguage else {
            return nil
        }
        return secondaryLanguage
    }
}

/// Single factual token preservation audit entry across primary and secondary drafts.
public struct OutOfOfficeAiFactCheckItem: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let label: String
    public let token: String
    public let inPrimary: Bool
    public let inSecondary: Bool

    public init(
        id: String,
        label: String,
        token: String,
        inPrimary: Bool,
        inSecondary: Bool
    ) {
        self.id = id
        self.label = label
        self.token = token
        self.inPrimary = inPrimary
        self.inSecondary = inSecondary
    }

    public func isFullyPreserved(hasSecondary: Bool) -> Bool {
        inPrimary && (!hasSecondary || inSecondary)
    }
}

/// Generated or translated Out-of-Office result ready for preview and one-click application.
public struct OutOfOfficeAiDraftResult: Codable, Hashable, Sendable {
    public var primaryLanguage: OutOfOfficeAiLanguage
    public var secondaryLanguage: OutOfOfficeAiLanguage?
    public var primarySubjectPrefix: String
    public var secondarySubjectPrefix: String?
    public var combinedSubjectPrefix: String
    public var primaryBody: String
    public var secondaryBody: String?
    public var combinedBody: String
    public var etiquetteNote: String
    public var factChecks: [OutOfOfficeAiFactCheckItem]
    public var isDemoFallback: Bool
    public var generatedAt: Date

    public init(
        primaryLanguage: OutOfOfficeAiLanguage,
        secondaryLanguage: OutOfOfficeAiLanguage?,
        primarySubjectPrefix: String,
        secondarySubjectPrefix: String?,
        combinedSubjectPrefix: String,
        primaryBody: String,
        secondaryBody: String?,
        combinedBody: String,
        etiquetteNote: String,
        factChecks: [OutOfOfficeAiFactCheckItem],
        isDemoFallback: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.primaryLanguage = primaryLanguage
        self.secondaryLanguage = secondaryLanguage
        self.primarySubjectPrefix = primarySubjectPrefix
        self.secondarySubjectPrefix = secondarySubjectPrefix
        self.combinedSubjectPrefix = combinedSubjectPrefix
        self.primaryBody = primaryBody
        self.secondaryBody = secondaryBody
        self.combinedBody = combinedBody
        self.etiquetteNote = etiquetteNote
        self.factChecks = factChecks
        self.isDemoFallback = isDemoFallback
        self.generatedAt = generatedAt
    }

    public var hasSecondaryPane: Bool {
        guard secondaryLanguage != nil, let secondaryBody else { return false }
        return !secondaryBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var allFactsPreserved: Bool {
        factChecks.allSatisfy { $0.isFullyPreserved(hasSecondary: hasSecondaryPane) }
    }
}
