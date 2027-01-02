import Foundation
import PlumeModels

/// Detected communication language for a single parsed compose recipient.
public struct ComposeAudienceRecipientLanguage: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let email: String
    public let displayName: String
    public let field: String
    public let detectedLanguage: TranslationTargetLanguage
    public let reasonTag: String
    public let confidence: Double

    public init(
        id: String? = nil,
        email: String,
        displayName: String,
        field: String,
        detectedLanguage: TranslationTargetLanguage,
        reasonTag: String,
        confidence: Double
    ) {
        self.id = id ?? "\(field.lowercased()):\(email.lowercased())"
        self.email = email
        self.displayName = displayName
        self.field = field
        self.detectedLanguage = detectedLanguage
        self.reasonTag = reasonTag
        self.confidence = confidence
    }

    public var shortLanguageCode: String {
        switch detectedLanguage {
        case .zhHans: "ZH"
        case .en: "EN"
        case .ja: "JA"
        case .ko: "KO"
        case .fr: "FR"
        case .de: "DE"
        case .es: "ES"
        }
    }
}

/// Aggregate multi-recipient language detection summary for the current compose fields.
public struct ComposeAudienceDetectionSummary: Sendable, Equatable {
    public let recipients: [ComposeAudienceRecipientLanguage]
    public let distinctLanguages: [TranslationTargetLanguage]
    public let suggestedPrimary: TranslationTargetLanguage
    public let suggestedSecondary: TranslationTargetLanguage?
    public let suggestedTertiary: TranslationTargetLanguage?

    public init(
        recipients: [ComposeAudienceRecipientLanguage],
        distinctLanguages: [TranslationTargetLanguage],
        suggestedPrimary: TranslationTargetLanguage,
        suggestedSecondary: TranslationTargetLanguage?,
        suggestedTertiary: TranslationTargetLanguage?
    ) {
        self.recipients = recipients
        self.distinctLanguages = distinctLanguages
        self.suggestedPrimary = suggestedPrimary
        self.suggestedSecondary = suggestedSecondary
        self.suggestedTertiary = suggestedTertiary
    }

    public var isMixedAudience: Bool {
        distinctLanguages.count >= 2
    }

    public var languageCount: Int {
        distinctLanguages.count
    }
}

/// Email formatting layout for synthesized multi-language output.
public enum ComposeDualLanguageLayout: String, Codable, Sendable, CaseIterable, Identifiable {
    case stackedBilingual = "stacked_bilingual"
    case executiveSummaryDual = "executive_summary_dual"
    case splitPerAudience = "split_per_audience"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ComposeDualLanguageAudienceL10n.string("dual_lang.layout.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeDualLanguageAudienceL10n.string("dual_lang.layout.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Cultural register & honorific control for synthesized sections.
public enum ComposeDualLanguageTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case executive = "executive"
    case warmBusiness = "warm_business"
    case formalHonorific = "formal_honorific"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ComposeDualLanguageAudienceL10n.string("dual_lang.tone.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeDualLanguageAudienceL10n.string("dual_lang.tone.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Single synthesized language version with culturally calibrated salutation and etiquette checks.
public struct ComposeDualLanguageSection: Identifiable, Codable, Sendable, Equatable {
    public var id: String { languageCode }
    public let languageCode: String
    public let languageLabel: String
    public let targetLanguage: TranslationTargetLanguage
    public let salutation: String
    public let body: String
    public let etiquetteNote: String
    public let culturalChecks: [String]

    public init(
        languageCode: String? = nil,
        languageLabel: String? = nil,
        targetLanguage: TranslationTargetLanguage,
        salutation: String,
        body: String,
        etiquetteNote: String,
        culturalChecks: [String]
    ) {
        self.languageCode = languageCode ?? targetLanguage.rawValue
        self.languageLabel = languageLabel ?? targetLanguage.nativeName
        self.targetLanguage = targetLanguage
        self.salutation = salutation
        self.body = body
        self.etiquetteNote = etiquetteNote
        self.culturalChecks = culturalChecks
    }

    /// Full standalone message text (salutation + body) suitable for single-audience copy/replace.
    public var standaloneMessageText: String {
        let trimmedSalutation = salutation.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedSalutation.isEmpty {
            return trimmedBody
        }
        if trimmedBody.isEmpty {
            return trimmedSalutation
        }
        if trimmedBody.hasPrefix(trimmedSalutation) {
            return trimmedBody
        }
        return "\(trimmedSalutation)\n\n\(trimmedBody)"
    }
}

/// Category of deterministic factual token guarded across generated languages.
public enum ComposeDualLanguageFactKind: String, Codable, Sendable, Equatable {
    case number
    case currency
    case date
    case percentage
    case url

    public func localizedTitle(localeCode: String) -> String {
        ComposeDualLanguageAudienceL10n.string("dual_lang.fact.kind.\(rawValue)", localeCode: localeCode)
    }
}

/// Single cross-language factual mismatch or omission detected by `FactParityAudit`.
public struct ComposeDualLanguageFactParityIssue: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let kind: ComposeDualLanguageFactKind
    public let token: String
    public let missingInLanguages: [String]
    public let explanation: String

    public init(
        id: String? = nil,
        kind: ComposeDualLanguageFactKind,
        token: String,
        missingInLanguages: [String],
        explanation: String
    ) {
        self.id = id ?? "\(kind.rawValue):\(token)"
        self.kind = kind
        self.token = token
        self.missingInLanguages = missingInLanguages
        self.explanation = explanation
    }
}

/// Result of deterministic cross-language fact-parity verification.
public struct ComposeDualLanguageFactParityReport: Codable, Sendable, Equatable {
    public let checkedTokenCount: Int
    public let issues: [ComposeDualLanguageFactParityIssue]

    public init(checkedTokenCount: Int, issues: [ComposeDualLanguageFactParityIssue]) {
        self.checkedTokenCount = checkedTokenCount
        self.issues = issues
    }

    public var isPassed: Bool {
        issues.isEmpty
    }
}

/// Complete multi-language synthesis output ready for preview, per-audience copy, or draft insertion.
public struct ComposeDualLanguageSynthesisResult: Codable, Sendable, Equatable {
    public let dualSubject: String
    public let executiveSummary: String?
    public let sections: [ComposeDualLanguageSection]
    public let combinedBody: String
    public let factParity: ComposeDualLanguageFactParityReport
    public let usedDemoFallback: Bool
    public let glossaryCount: Int
    public let layout: ComposeDualLanguageLayout

    public init(
        dualSubject: String,
        executiveSummary: String? = nil,
        sections: [ComposeDualLanguageSection],
        combinedBody: String,
        factParity: ComposeDualLanguageFactParityReport,
        usedDemoFallback: Bool,
        glossaryCount: Int,
        layout: ComposeDualLanguageLayout
    ) {
        self.dualSubject = dualSubject
        self.executiveSummary = executiveSummary
        self.sections = sections
        self.combinedBody = combinedBody
        self.factParity = factParity
        self.usedDemoFallback = usedDemoFallback
        self.glossaryCount = glossaryCount
        self.layout = layout
    }
}

/// Built-in cross-border scenario preset for quick testing or `--demo` showcase.
public struct ComposeDualLanguageDemoPreset: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let to: String
    public let cc: String
    public let subject: String
    public let body: String
    public let primary: TranslationTargetLanguage
    public let secondary: TranslationTargetLanguage
    public let tertiary: TranslationTargetLanguage?

    public init(
        id: String,
        title: String,
        to: String,
        cc: String,
        subject: String,
        body: String,
        primary: TranslationTargetLanguage,
        secondary: TranslationTargetLanguage,
        tertiary: TranslationTargetLanguage?
    ) {
        self.id = id
        self.title = title
        self.to = to
        self.cc = cc
        self.subject = subject
        self.body = body
        self.primary = primary
        self.secondary = secondary
        self.tertiary = tertiary
    }
}
