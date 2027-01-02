import Foundation
import PlumeModels

// MARK: - Audience Relationship, Cultural Style & Draft Brevity

/// Target recipient relationship tier used to calibrate hierarchy, deference, and CTA framing.
public enum ComposeAudienceRelationship: String, Codable, Sendable, CaseIterable, Identifiable {
    case executive = "executive"
    case client = "client"
    case peer = "peer"
    case vendor = "vendor"
    case coldOutreach = "cold_outreach"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executive: "crown"
        case .client: "briefcase"
        case .peer: "person.2"
        case .vendor: "shippingbox"
        case .coldOutreach: "paperplane"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeBulletsArchitectL10n.string("bullets_arch.rel.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeBulletsArchitectL10n.string("bullets_arch.rel.\(rawValue).sub", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .executive:
            "Executive / Investor: lead with decision-ready bottom line, respect time, keep status and asks crisp."
        case .client:
            "Client / Partner: attentive, appreciative, service-minded, clear mutual milestones without over-promising."
        case .peer:
            "Cross-Border Colleague: collaborative, warm, transparent about blockers, clear owner and timing."
        case .vendor:
            "Vendor / Counterparty Negotiation: polite yet unambiguous commercial boundaries, firm terms, clear fallback."
        case .coldOutreach:
            "Cold Outreach: concise credibility hook, clear value to recipient, low-friction ask."
        }
    }
}

/// Cross-cultural business etiquette preset that governs salutations, hedging, and sign-off conventions.
public enum ComposeCulturalStyle: String, Codable, Sendable, CaseIterable, Identifiable {
    case usDirect = "us_direct"
    case ukDiplomatic = "uk_diplomatic"
    case japaneseKeigo = "japanese_keigo"
    case germanFormalSie = "german_formal_sie"
    case chineseFormal = "chinese_formal"
    case neutralGlobal = "neutral_global"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .usDirect: "bolt.fill"
        case .ukDiplomatic: "cup.and.saucer"
        case .japaneseKeigo: "sparkles"
        case .germanFormalSie: "building.columns"
        case .chineseFormal: "doc.richtext"
        case .neutralGlobal: "globe"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeBulletsArchitectL10n.string("bullets_arch.culture.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeBulletsArchitectL10n.string("bullets_arch.culture.\(rawValue).sub", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .usDirect:
            "US Direct Business: brisk, action-oriented, clear upfront thesis, friendly but economical phrasing."
        case .ukDiplomatic:
            "UK Diplomatic Business: tactful hedging, understated politeness, courteous transitions, refined sign-off."
        case .japaneseKeigo:
            "Japanese Business Keigo (敬語・丁寧語): proper opening greeting (お世話になっております / 初めてご連絡いたします), respectful honorifics/humble forms, cushioned requests, formal closing."
        case .germanFormalSie:
            "German Formal Sie: structured logic, formal 'Sie' address, exact dates/numbers, standard formal salutation and 'Mit freundlichen Grüßen'."
        case .chineseFormal:
            "Chinese Formal Correspondence (正式商务公函): respectful opening ('您好'), well-ordered logical paragraphs, courteous closing ('顺颂商祺' / '此致敬礼')."
        case .neutralGlobal:
            "Neutral Global Business: clear, idiomatic international phrasing with zero regional slang and universally polite structure."
        }
    }

    public static func recommendedDefault(for targetLanguage: TranslationTargetLanguage) -> ComposeCulturalStyle {
        switch targetLanguage {
        case .ja: .japaneseKeigo
        case .de: .germanFormalSie
        case .zhHans: .chineseFormal
        case .en: .usDirect
        case .fr, .ko, .es: .neutralGlobal
        }
    }
}

/// Pacing and boundary strength for the generated foreign-language email.
public enum ComposeDraftBrevity: String, Codable, Sendable, CaseIterable, Identifiable {
    case crispExecutive = "crisp_executive"
    case warmConsultative = "warm_consultative"
    case firmBoundary = "firm_boundary"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .crispExecutive: "scissors"
        case .warmConsultative: "hand.wave"
        case .firmBoundary: "shield.lefthalf.filled"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeBulletsArchitectL10n.string("bullets_arch.brevity.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeBulletsArchitectL10n.string("bullets_arch.brevity.\(rawValue).sub", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .crispExecutive:
            "Crisp Executive: ultra-scannable short paragraphs, zero filler, immediate ask."
        case .warmConsultative:
            "Warm Consultative: empathetic bridge sentences, collaborative options, relationship-preserving cadence."
        case .firmBoundary:
            "Firm Boundary: polite yet non-negotiable constraints on scope, budget, or schedule, leaving a graceful exit."
        }
    }
}

// MARK: - Presets, Coverage, Paragraph Pairs & Fact Guard

/// Quick-start bilingual scenario preset for one-click architecting and `--demo` walkthroughs.
public struct ComposeBulletPreset: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let systemImage: String
    public let targetLanguage: TranslationTargetLanguage
    public let relationship: ComposeAudienceRelationship
    public let culturalStyle: ComposeCulturalStyle
    public let brevity: ComposeDraftBrevity
    public let recipientContextHint: String
    public let bulletsText: String

    public init(
        id: String,
        title: String,
        subtitle: String,
        systemImage: String,
        targetLanguage: TranslationTargetLanguage,
        relationship: ComposeAudienceRelationship,
        culturalStyle: ComposeCulturalStyle,
        brevity: ComposeDraftBrevity,
        recipientContextHint: String,
        bulletsText: String
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.targetLanguage = targetLanguage
        self.relationship = relationship
        self.culturalStyle = culturalStyle
        self.brevity = brevity
        self.recipientContextHint = recipientContextHint
        self.bulletsText = bulletsText
    }
}

/// Verifies whether an individual user bullet was faithfully covered in the generated email.
public struct ComposeBulletCoverageItem: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let bulletIndex: Int
    public let originalBullet: String
    public let covered: Bool
    public let mappedParagraphIndex: Int?
    public let noteEn: String
    public let noteZh: String

    public init(
        id: String? = nil,
        bulletIndex: Int,
        originalBullet: String,
        covered: Bool,
        mappedParagraphIndex: Int? = nil,
        noteEn: String,
        noteZh: String
    ) {
        self.id = id ?? "bullet-\(bulletIndex)"
        self.bulletIndex = bulletIndex
        self.originalBullet = originalBullet
        self.covered = covered
        self.mappedParagraphIndex = mappedParagraphIndex
        self.noteEn = noteEn
        self.noteZh = noteZh
    }

    public func localizedNote(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? noteZh : noteEn
    }
}

/// Aligned target-language paragraph and faithful native-language back-translation pair.
public struct ComposeBilingualParagraphPair: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let index: Int
    public var targetLanguageText: String
    public var backTranslationText: String

    public init(
        id: String? = nil,
        index: Int,
        targetLanguageText: String,
        backTranslationText: String
    ) {
        self.id = id ?? "para-\(index)"
        self.index = index
        self.targetLanguageText = targetLanguageText
        self.backTranslationText = backTranslationText
    }
}

/// Bidirectional numeric, currency, percentage, date, and time fact-guard entry.
public struct ComposeNumericFactCheckItem: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let token: String
    public let presentInGenerated: Bool
    public let isHallucinatedInGenerated: Bool

    public init(
        id: String? = nil,
        token: String,
        presentInGenerated: Bool,
        isHallucinatedInGenerated: Bool
    ) {
        self.id = id ?? "\(token)|\(presentInGenerated)|\(isHallucinatedInGenerated)"
        self.token = token
        self.presentInGenerated = presentInGenerated
        self.isHallucinatedInGenerated = isHallucinatedInGenerated
    }
}

/// Provenance of the generated architect response.
public enum ComposeBulletsArchitectSource: String, Codable, Sendable, Equatable {
    case liveAi = "live_ai"
    case localFallback = "local_fallback"
    case demo = "demo"
}

/// Complete structured output from the Native-Notes-to-Foreign-Email Architect.
public struct ComposeBulletsArchitectResult: Codable, Sendable, Equatable {
    public let targetLanguage: TranslationTargetLanguage
    public let relationship: ComposeAudienceRelationship
    public let culturalStyle: ComposeCulturalStyle
    public let brevity: ComposeDraftBrevity
    public var generatedSubject: String
    public var subjectBackTranslation: String
    public var paragraphs: [ComposeBilingualParagraphPair]
    public var bulletCoverage: [ComposeBulletCoverageItem]
    public var factChecks: [ComposeNumericFactCheckItem]
    public let appliedGlossaryTerms: [String]
    public let etiquetteNoteEn: String
    public let etiquetteNoteZh: String
    public let source: ComposeBulletsArchitectSource
    public let latencyMs: Int

    public init(
        targetLanguage: TranslationTargetLanguage,
        relationship: ComposeAudienceRelationship,
        culturalStyle: ComposeCulturalStyle,
        brevity: ComposeDraftBrevity,
        generatedSubject: String,
        subjectBackTranslation: String,
        paragraphs: [ComposeBilingualParagraphPair],
        bulletCoverage: [ComposeBulletCoverageItem],
        factChecks: [ComposeNumericFactCheckItem],
        appliedGlossaryTerms: [String],
        etiquetteNoteEn: String,
        etiquetteNoteZh: String,
        source: ComposeBulletsArchitectSource,
        latencyMs: Int
    ) {
        self.targetLanguage = targetLanguage
        self.relationship = relationship
        self.culturalStyle = culturalStyle
        self.brevity = brevity
        self.generatedSubject = generatedSubject
        self.subjectBackTranslation = subjectBackTranslation
        self.paragraphs = paragraphs
        self.bulletCoverage = bulletCoverage
        self.factChecks = factChecks
        self.appliedGlossaryTerms = appliedGlossaryTerms
        self.etiquetteNoteEn = etiquetteNoteEn
        self.etiquetteNoteZh = etiquetteNoteZh
        self.source = source
        self.latencyMs = max(0, latencyMs)
    }

    public func localizedEtiquetteNote(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? etiquetteNoteZh : etiquetteNoteEn
    }
}
