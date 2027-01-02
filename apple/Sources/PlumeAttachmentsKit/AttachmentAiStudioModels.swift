import Foundation
import PlumeModels

public enum AttachmentAiStudioTab: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case brief
    case bilingual
    case ask

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .brief: "sparkles.rectangle.stack"
        case .bilingual: "character.book.closed"
        case .ask: "bubble.left.and.text.bubble.right"
        }
    }

    public var l10nKey: String {
        switch self {
        case .brief: "att_ai.tab.brief"
        case .bilingual: "att_ai.tab.bilingual"
        case .ask: "att_ai.tab.ask"
        }
    }
}

public enum AttachmentTranslationDisplayMode: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case bilingual
    case translatedOnly
    case originalOnly

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .bilingual: "att_ai.bilingual.mode.bilingual"
        case .translatedOnly: "att_ai.bilingual.mode.translated"
        case .originalOnly: "att_ai.bilingual.mode.original"
        }
    }
}

public enum AttachmentAiLanguageOption: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case zhCN = "zh-CN"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case fr = "fr"
    case de = "de"
    case es = "es"

    public var id: String { rawValue }

    public var nativeTitle: String {
        switch self {
        case .zhCN: "简体中文"
        case .en: "English"
        case .ja: "日本語"
        case .ko: "한국어"
        case .fr: "Français"
        case .de: "Deutsch"
        case .es: "Español"
        }
    }

    public var promptDescription: String {
        switch self {
        case .zhCN: "Simplified Chinese (简体中文)"
        case .en: "English"
        case .ja: "Japanese (日本語)"
        case .ko: "Korean (한국어)"
        case .fr: "French (Français)"
        case .de: "German (Deutsch)"
        case .es: "Spanish (Español)"
        }
    }

    public static func from(code: String) -> AttachmentAiLanguageOption {
        let norm = code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if norm.hasPrefix("zh") { return .zhCN }
        if norm.hasPrefix("ja") { return .ja }
        if norm.hasPrefix("ko") { return .ko }
        if norm.hasPrefix("fr") { return .fr }
        if norm.hasPrefix("de") { return .de }
        if norm.hasPrefix("es") { return .es }
        return .en
    }

    public static func defaultFor(settingsTarget: String, localeCode: String) -> AttachmentAiLanguageOption {
        let trimmed = settingsTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return from(code: trimmed)
        }
        return from(code: localeCode)
    }
}

public enum AttachmentAiFactKind: String, Codable, Sendable, CaseIterable, Hashable {
    case amount
    case date
    case party
    case clause
    case risk
    case metric
    case reference
    case other

    public var systemImage: String {
        switch self {
        case .amount: "dollarsign.circle"
        case .date: "calendar"
        case .party: "person.2"
        case .clause: "doc.plaintext"
        case .risk: "exclamationmark.triangle"
        case .metric: "chart.bar"
        case .reference: "number"
        case .other: "info.circle"
        }
    }

    public var l10nKey: String {
        "att_ai.fact_kind.\(rawValue)"
    }

    public static func parse(_ raw: String?) -> AttachmentAiFactKind {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch norm {
        case "amount", "price", "cost", "total", "currency", "payment", "money":
            return .amount
        case "date", "deadline", "time", "schedule", "period", "term":
            return .date
        case "party", "person", "vendor", "customer", "sender", "organization", "company":
            return .party
        case "clause", "legal", "policy", "condition", "rule", "terms":
            return .clause
        case "risk", "warning", "alert", "penalty", "issue":
            return .risk
        case "metric", "kpi", "count", "number", "stat", "specs":
            return .metric
        case "reference", "ref", "id", "invoice", "code":
            return .reference
        default:
            return .other
        }
    }
}

public struct AttachmentAiFact: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public var kind: AttachmentAiFactKind
    public var label: String
    public var value: String

    public init(
        id: String = UUID().uuidString,
        kind: AttachmentAiFactKind,
        label: String,
        value: String
    ) {
        self.id = id
        self.kind = kind
        self.label = label
        self.value = value
    }
}

public struct AttachmentAiBrief: Codable, Sendable, Equatable, Hashable {
    public var tldr: String
    public var documentType: String
    public var keyFacts: [AttachmentAiFact]
    public var riskHighlights: [String]
    public var suggestedActions: [String]
    public var outputLanguage: String
    public var cachedAtTs: Int64
    public var isDemoFallback: Bool

    public init(
        tldr: String,
        documentType: String = "",
        keyFacts: [AttachmentAiFact] = [],
        riskHighlights: [String] = [],
        suggestedActions: [String] = [],
        outputLanguage: String,
        cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        isDemoFallback: Bool = false
    ) {
        self.tldr = tldr
        self.documentType = documentType
        self.keyFacts = keyFacts
        self.riskHighlights = riskHighlights
        self.suggestedActions = suggestedActions
        self.outputLanguage = outputLanguage
        self.cachedAtTs = cachedAtTs
        self.isDemoFallback = isDemoFallback
    }
}

public struct AttachmentBilingualParagraph: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: Int { index }
    public let index: Int
    public let originalText: String
    public let translatedText: String

    public init(index: Int, originalText: String, translatedText: String) {
        self.index = index
        self.originalText = originalText
        self.translatedText = translatedText
    }
}

public struct AttachmentBilingualDocument: Codable, Sendable, Equatable, Hashable {
    public var targetLanguage: String
    public var translatedTitle: String
    public var paragraphs: [AttachmentBilingualParagraph]
    public var cachedAtTs: Int64
    public var isDemoFallback: Bool

    public init(
        targetLanguage: String,
        translatedTitle: String,
        paragraphs: [AttachmentBilingualParagraph],
        cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        isDemoFallback: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.translatedTitle = translatedTitle
        self.paragraphs = paragraphs
        self.cachedAtTs = cachedAtTs
        self.isDemoFallback = isDemoFallback
    }
}

public struct AttachmentQaTurn: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public let question: String
    public let answer: String
    public let evidenceQuote: String?
    public let createdAtTs: Int64
    public let isDemoFallback: Bool

    public init(
        id: String = UUID().uuidString,
        question: String,
        answer: String,
        evidenceQuote: String? = nil,
        createdAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        isDemoFallback: Bool = false
    ) {
        self.id = id
        self.question = question
        self.answer = answer
        self.evidenceQuote = evidenceQuote
        self.createdAtTs = createdAtTs
        self.isDemoFallback = isDemoFallback
    }
}

public struct AttachmentAiStudioLaunchTarget: Identifiable, Sendable, Equatable {
    public var id: String { "\(item.id)::\(initialTab.rawValue)" }
    public let item: IndexedAttachmentItem
    public let initialTab: AttachmentAiStudioTab
    public let autoTriggerOnOpen: Bool

    public init(
        item: IndexedAttachmentItem,
        initialTab: AttachmentAiStudioTab = .brief,
        autoTriggerOnOpen: Bool = false
    ) {
        self.item = item
        self.initialTab = initialTab
        self.autoTriggerOnOpen = autoTriggerOnOpen
    }
}
