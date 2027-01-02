import Foundation
import PlumeModels

/// Target cultural & linguistic etiquette framework for cross-language business correspondence.
public enum ComposeEtiquetteCulture: String, CaseIterable, Identifiable, Sendable, Codable {
    case ja
    case ko
    case de
    case fr
    case zhHans = "zh_hans"
    case zhHant = "zh_hant"
    case enUS = "en_us"
    case enGB = "en_gb"
    case es

    public var id: String { rawValue }

    public var nativeTitle: String {
        switch self {
        case .ja: "日本語 · 敬語"
        case .ko: "한국어 · 존댓말"
        case .de: "Deutsch · Sie / du"
        case .fr: "Français · vous / tu"
        case .zhHans: "简体中文 · 商务敬语"
        case .zhHant: "繁體中文 · 商務敬語"
        case .enUS: "English (US)"
        case .enGB: "English (UK)"
        case .es: "Español · usted / tú"
        }
    }

    public var honorificSystemLabel: String {
        switch self {
        case .ja: "敬語 / Keigo"
        case .ko: "합쇼체 / 해요체"
        case .de: "Sie / du"
        case .fr: "vous / tu"
        case .zhHans: "您 · 商祺 / 敬礼"
        case .zhHant: "臺端 · 敬啟 / 鈞鑒"
        case .enUS: "US Executive"
        case .enGB: "UK Formal"
        case .es: "usted / tú"
        }
    }

    public var targetLanguageCode: String {
        switch self {
        case .ja: "ja"
        case .ko: "ko"
        case .de: "de"
        case .fr: "fr"
        case .zhHans: "zh-CN"
        case .zhHant: "zh-TW"
        case .enUS: "en-US"
        case .enGB: "en-GB"
        case .es: "es"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .ja: "character.ja"
        case .ko: "character.ko"
        case .de, .fr, .enUS, .enGB, .es: "globe"
        case .zhHans, .zhHant: "character.zh"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeHonorificsL10n.string("honorifics.culture.\(rawValue)", localeCode: localeCode)
    }
}

/// Relationship & seniority posture between sender and recipient.
public enum ComposeRecipientHierarchy: String, CaseIterable, Identifiable, Sendable, Codable {
    case executiveClient = "executive_client"
    case firstContact = "first_contact"
    case seniorInternal = "senior_internal"
    case peerColleague = "peer_colleague"
    case vendorSupport = "vendor_support"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .executiveClient: "building.2"
        case .firstContact: "person.badge.plus"
        case .seniorInternal: "person.crop.circle.badge.checkmark"
        case .peerColleague: "person.2"
        case .vendorSupport: "briefcase"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeHonorificsL10n.string("honorifics.hierarchy.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeHonorificsL10n.string("honorifics.hierarchy.\(rawValue).subtitle", localeCode: localeCode)
    }

    public var promptGuidance: String {
        switch self {
        case .executiveClient:
            "External C-suite, board member, VIP client, or government/enterprise stakeholder. Use highest appropriate deference."
        case .firstContact:
            "Initial outreach or cold/warm introduction with no prior rapport. Maintain respectful formality and clear self-positioning."
        case .seniorInternal:
            "Internal leadership, director, VP, or mentor. Respectful, concise, and collegially deferential."
        case .peerColleague:
            "Cross-team peer or regular collaborator. Courteous, natural, avoiding stiff archaic phrasing unless culturally expected."
        case .vendorSupport:
            "Supplier, partner operations, or external support team. Polite, clear, cooperative, and appreciative."
        }
    }
}

/// Three curated etiquette register tiers produced per studio run.
public enum ComposeHonorificPackageTier: String, CaseIterable, Identifiable, Sendable, Codable {
    case ceremonialFormal = "ceremonial_formal"
    case standardBusiness = "standard_business"
    case warmProfessional = "warm_professional"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .ceremonialFormal: "crown"
        case .standardBusiness: "checkmark.seal"
        case .warmProfessional: "hand.wave"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeHonorificsL10n.string("honorifics.tier.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeHonorificsL10n.string("honorifics.tier.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Severity level for deterministic or AI-detected cultural etiquette issues.
public enum ComposeHonorificIssueSeverity: String, Codable, Sendable, Equatable, Hashable {
    case warning
    case caution
    case info
}

/// Single pronoun-register, salutation, or cultural etiquette finding.
public struct ComposeHonorificIssue: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let severity: ComposeHonorificIssueSeverity
    public let title: String
    public let detail: String
    public let bilingualTip: String

    public init(
        id: String,
        severity: ComposeHonorificIssueSeverity,
        title: String,
        detail: String,
        bilingualTip: String
    ) {
        self.id = id
        self.severity = severity
        self.title = title
        self.detail = detail
        self.bilingualTip = bilingualTip
    }
}

/// Deterministic local audit of greeting/closing presence and pronoun/honorific consistency.
public struct ComposeHonorificDiagnostic: Codable, Sendable, Equatable {
    public let score: Int
    public let hasGreeting: Bool
    public let hasClosing: Bool
    public let detectedRecipientName: String
    public let detectedDomainHint: String
    public let pronounRegisterSummary: String
    public let issues: [ComposeHonorificIssue]

    public init(
        score: Int,
        hasGreeting: Bool,
        hasClosing: Bool,
        detectedRecipientName: String,
        detectedDomainHint: String,
        pronounRegisterSummary: String,
        issues: [ComposeHonorificIssue]
    ) {
        self.score = max(0, min(100, score))
        self.hasGreeting = hasGreeting
        self.hasClosing = hasClosing
        self.detectedRecipientName = detectedRecipientName
        self.detectedDomainHint = detectedDomainHint
        self.pronounRegisterSummary = pronounRegisterSummary
        self.issues = issues
    }
}

/// Curated salutation, cultural opener, closing line, and sign-off package.
public struct ComposeHonorificPackage: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let tier: ComposeHonorificPackageTier
    public let salutation: String
    public let culturalOpener: String
    public let closingLine: String
    public let signOff: String
    public let honorificSystemBadge: String
    public let bilingualBackTranslation: String
    public let culturalRationale: String

    public init(
        id: String? = nil,
        tier: ComposeHonorificPackageTier,
        salutation: String,
        culturalOpener: String,
        closingLine: String,
        signOff: String,
        honorificSystemBadge: String,
        bilingualBackTranslation: String,
        culturalRationale: String
    ) {
        self.id = id ?? tier.rawValue
        self.tier = tier
        self.salutation = salutation
        self.culturalOpener = culturalOpener
        self.closingLine = closingLine
        self.signOff = signOff
        self.honorificSystemBadge = honorificSystemBadge
        self.bilingualBackTranslation = bilingualBackTranslation
        self.culturalRationale = culturalRationale
    }
}

/// Numeric, currency, date, and contact Fact-Guard audit for full draft harmonization.
public struct ComposeHonorificFactGuard: Codable, Sendable, Equatable {
    public let preservedFactCount: Int
    public let totalFactCount: Int
    public let missingFacts: [String]
    public var isClean: Bool { missingFacts.isEmpty }

    public init(preservedFactCount: Int, totalFactCount: Int, missingFacts: [String]) {
        self.preservedFactCount = max(0, preservedFactCount)
        self.totalFactCount = max(preservedFactCount, totalFactCount)
        self.missingFacts = missingFacts
    }
}

/// Complete Cultural Honorifics, Salutation & Closing Etiquette Studio report.
public struct ComposeHonorificsReport: Codable, Sendable, Equatable {
    public let culture: ComposeEtiquetteCulture
    public let hierarchy: ComposeRecipientHierarchy
    public let diagnostic: ComposeHonorificDiagnostic
    public let packages: [ComposeHonorificPackage]
    public let fullHarmonizedBody: String
    public let fullDraftBackTranslation: String
    public let factGuard: ComposeHonorificFactGuard
    public let isDemoFallback: Bool
    public let usedLocalAi: Bool
    public let endpointHost: String
    public let elapsedMs: Int
    public let generatedAt: Date

    public init(
        culture: ComposeEtiquetteCulture,
        hierarchy: ComposeRecipientHierarchy,
        diagnostic: ComposeHonorificDiagnostic,
        packages: [ComposeHonorificPackage],
        fullHarmonizedBody: String,
        fullDraftBackTranslation: String,
        factGuard: ComposeHonorificFactGuard,
        isDemoFallback: Bool,
        usedLocalAi: Bool,
        endpointHost: String,
        elapsedMs: Int,
        generatedAt: Date = Date()
    ) {
        self.culture = culture
        self.hierarchy = hierarchy
        self.diagnostic = diagnostic
        self.packages = packages
        self.fullHarmonizedBody = fullHarmonizedBody
        self.fullDraftBackTranslation = fullDraftBackTranslation
        self.factGuard = factGuard
        self.isDemoFallback = isDemoFallback
        self.usedLocalAi = usedLocalAi
        self.endpointHost = endpointHost
        self.elapsedMs = max(0, elapsedMs)
        self.generatedAt = generatedAt
    }
}
