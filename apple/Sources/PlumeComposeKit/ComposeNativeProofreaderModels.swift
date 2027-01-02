import Foundation
import PlumeModels

// MARK: - Proofreading Issue Category & Severity

/// Linguistic and pragmatic dimension audited by the Compose AI Native-Fluency Proofreader.
public enum ProofreadIssueCategory: String, CaseIterable, Codable, Sendable, Identifiable {
    case all
    case l1Calque = "l1_calque"
    case grammar
    case honorificRegister = "honorific_register"
    case falseFriend = "false_friend"
    case punctuationFlow = "punctuation_flow"

    public var id: String { rawValue }

    /// Concrete issue categories (excludes `.all`).
    public static var findingCategories: [ProofreadIssueCategory] {
        [.l1Calque, .grammar, .honorificRegister, .falseFriend, .punctuationFlow]
    }

    public var sfSymbol: String {
        switch self {
        case .all: "square.grid.2x2"
        case .l1Calque: "character.book.closed"
        case .grammar: "text.badge.checkmark"
        case .honorificRegister: "person.2.badge.gearshape"
        case .falseFriend: "arrow.left.arrow.right.circle"
        case .punctuationFlow: "text.alignleft"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeNativeProofreaderL10n.string("native_proof.category.\(rawValue)", localeCode: localeCode)
    }
}

/// Severity classification of a native-fluency or register finding.
public enum ProofreadSeverity: String, Codable, Sendable, CaseIterable, Comparable {
    case critical
    case moderate
    case polish

    public var sortRank: Int {
        switch self {
        case .critical: 0
        case .moderate: 1
        case .polish: 2
        }
    }

    public static func < (lhs: ProofreadSeverity, rhs: ProofreadSeverity) -> Bool {
        lhs.sortRank < rhs.sortRank
    }

    public var deductionWeight: Int {
        switch self {
        case .critical: 16
        case .moderate: 9
        case .polish: 4
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeNativeProofreaderL10n.string("native_proof.severity.\(rawValue)", localeCode: localeCode)
    }
}

// MARK: - Writer L1 Background & Target Register Profile

/// Writer's native language background used to target common L1-interference calques
/// and false-friend transfers.
public enum WriterNativeBackground: String, CaseIterable, Codable, Sendable, Identifiable {
    case auto
    case chinese
    case japanese
    case english
    case german
    case french
    case korean

    public var id: String { rawValue }

    public var promptLabel: String {
        switch self {
        case .auto: "Auto-detect writer L1 background from phrasing patterns"
        case .chinese: "Chinese (Mandarin/Cantonese — watch for Chinglish calques, missing articles, 'please kindly', 'according to your requirement')"
        case .japanese: "Japanese (watch for Japanglish, overly indirect hedging, upward vs downward keigo slips like ご苦労様)"
        case .english: "English (watch for Anglophone literal transfers into Japanese/German/French/Chinese)"
        case .german: "German (watch for Denglisch word order, 'actual/eventually/sensible' false friends, Sie/du drift)"
        case .french: "French (watch for Frenglish false friends like 'demand/actually/eventually', vous/tu drift)"
        case .korean: "Korean (watch for Konglish collocations, honorific verb endings, tense/article omission)"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeNativeProofreaderL10n.string("native_proof.l1.\(rawValue)", localeCode: localeCode)
    }
}

/// Target business register and honorific norm for the recipient audience.
public enum TargetRegisterProfile: String, CaseIterable, Codable, Sendable, Identifiable {
    case intlBusiness = "intl_business"
    case usExecutive = "us_executive"
    case ukFormal = "uk_formal"
    case japaneseKeigo = "japanese_keigo"
    case germanSie = "german_sie"
    case frenchVous = "french_vous"
    case chineseBusiness = "chinese_business"

    public var id: String { rawValue }

    public var targetLanguage: TranslationTargetLanguage {
        switch self {
        case .intlBusiness, .usExecutive, .ukFormal: .en
        case .japaneseKeigo: .ja
        case .germanSie: .de
        case .frenchVous: .fr
        case .chineseBusiness: .zhHans
        }
    }

    public var aiLanguageCode: String {
        switch self {
        case .intlBusiness: "en"
        case .usExecutive: "en-US"
        case .ukFormal: "en-GB"
        case .japaneseKeigo: "ja"
        case .germanSie: "de"
        case .frenchVous: "fr"
        case .chineseBusiness: "zh-CN"
        }
    }

    public var promptDescription: String {
        switch self {
        case .intlBusiness:
            "International Business English: crisp, natural, globally intelligible, polite yet direct without stiff colonial/bureaucratic calques."
        case .usExecutive:
            "US Executive English: concise, idiomatic, confident active voice, crisp action-oriented phrasing."
        case .ukFormal:
            "UK Formal Business English: measured, courteous, idiomatic British phrasing and understated diplomacy."
        case .japaneseKeigo:
            "Japanese Business Keigo (敬語): consistent Sonkeigo/Kenjougo/Teineigo, proper cushions (クッション言葉), never upward ご苦労様."
        case .germanSie:
            "German Formal Business (Sie-Form): strictly consistent Sie/Ihr/Ihnen capitalization and natural German syntax without du drift."
        case .frenchVous:
            "French Formal Business (Vouvoiement): consistent vous/votre/vos register, idiomatic connectors and courteous closings without tu drift."
        case .chineseBusiness:
            "Simplified Chinese Formal Business (商务敬辞): natural idiomatic phrasing, respectful honorifics (您/敬请/烦请), zero translationese."
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeNativeProofreaderL10n.string("native_proof.register.\(rawValue)", localeCode: localeCode)
    }
}

// MARK: - Fluency Scores, Span Findings, Fact Guard & Report

/// Four-axis native fluency evaluation scorecard (`0...100`).
public struct FluencyAxisScores: Codable, Sendable, Equatable {
    public let overall: Int
    public let grammar: Int
    public let idiomaticity: Int
    public let honorificConsistency: Int
    public let naturalFlow: Int

    public init(
        overall: Int,
        grammar: Int,
        idiomaticity: Int,
        honorificConsistency: Int,
        naturalFlow: Int
    ) {
        self.overall = Self.clamp(overall)
        self.grammar = Self.clamp(grammar)
        self.idiomaticity = Self.clamp(idiomaticity)
        self.honorificConsistency = Self.clamp(honorificConsistency)
        self.naturalFlow = Self.clamp(naturalFlow)
    }

    private static func clamp(_ value: Int) -> Int {
        max(0, min(100, value))
    }
}

/// Surgical span-level non-native pattern finding with native replacement and linguistic explanation.
public struct ProofreadSpanFinding: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let category: ProofreadIssueCategory
    public let severity: ProofreadSeverity
    public let originalText: String
    public let suggestedText: String
    public let whyNativeNotices: String
    public let nativeRuleTag: String
    public let isAppliedByDefault: Bool
    public let isFromAi: Bool

    public init(
        id: String,
        category: ProofreadIssueCategory,
        severity: ProofreadSeverity,
        originalText: String,
        suggestedText: String,
        whyNativeNotices: String,
        nativeRuleTag: String,
        isAppliedByDefault: Bool = true,
        isFromAi: Bool = false
    ) {
        self.id = id
        self.category = category
        self.severity = severity
        self.originalText = originalText
        self.suggestedText = suggestedText
        self.whyNativeNotices = whyNativeNotices
        self.nativeRuleTag = nativeRuleTag
        self.isAppliedByDefault = isAppliedByDefault
        self.isFromAi = isFromAi
    }
}

/// Verification result ensuring edits preserve all numbers, currencies, dates, URLs, and emails.
public struct ProofreadFactGuardResult: Sendable, Equatable {
    public let isSafe: Bool
    public let missingTokens: [String]
    public let addedTokens: [String]

    public init(isSafe: Bool, missingTokens: [String], addedTokens: [String]) {
        self.isSafe = isSafe
        self.missingTokens = missingTokens
        self.addedTokens = addedTokens
    }
}

/// Full native-fluency, L1-interference, and honorific proofreading report.
public struct ComposeNativeProofreadReport: Codable, Sendable, Equatable {
    public let scores: FluencyAxisScores
    public let detectedLanguage: String
    public let summaryVerdict: String
    public let findings: [ProofreadSpanFinding]
    public let fullNativeRewrite: String
    public let isAiAudited: Bool
    public let isDemoData: Bool

    public init(
        scores: FluencyAxisScores,
        detectedLanguage: String,
        summaryVerdict: String,
        findings: [ProofreadSpanFinding],
        fullNativeRewrite: String,
        isAiAudited: Bool,
        isDemoData: Bool = false
    ) {
        self.scores = scores
        self.detectedLanguage = detectedLanguage
        self.summaryVerdict = summaryVerdict
        self.findings = findings.sorted {
            if $0.severity != $1.severity {
                return $0.severity < $1.severity
            }
            return $0.id < $1.id
        }
        self.fullNativeRewrite = fullNativeRewrite
        self.isAiAudited = isAiAudited
        self.isDemoData = isDemoData
    }

    public func findings(in category: ProofreadIssueCategory) -> [ProofreadSpanFinding] {
        guard category != .all else { return findings }
        return findings.filter { $0.category == category }
    }

    public func count(in category: ProofreadIssueCategory) -> Int {
        findings(in: category).count
    }

    public var detectedLanguageDisplayName: String {
        TranslationTargetLanguage.from(code: detectedLanguage).nativeName
    }
}
