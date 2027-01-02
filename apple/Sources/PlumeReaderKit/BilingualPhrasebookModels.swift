import Foundation

/// Pragmatic register / social stance for a mined or saved business expression.
package enum PhrasebookRegister: String, CaseIterable, Identifiable, Codable, Sendable {
    case executive
    case diplomatic
    case negotiation
    case technical
    case warmFollowUp = "warm_follow_up"
    case legalCaution = "legal_caution"

    package var id: String { rawValue }

    package var sfSymbol: String {
        switch self {
        case .executive: "briefcase.fill"
        case .diplomatic: "hand.raised.fill"
        case .negotiation: "scale.3d"
        case .technical: "wrench.and.screwdriver.fill"
        case .warmFollowUp: "sun.max.fill"
        case .legalCaution: "exclamationmark.shield.fill"
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        BilingualPhrasebookL10n.string("phrasebook.register.\(rawValue)", localeCode: localeCode)
    }

    /// Parses AI-supplied or legacy snake_case/camelCase register labels cleanly.
    package static func parse(_ raw: String?) -> PhrasebookRegister {
        let normalized = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch normalized {
        case "executive", "exec", "leadership":
            return .executive
        case "diplomatic", "polite", "softening", "pushback":
            return .diplomatic
        case "negotiation", "commercial", "deal", "pricing":
            return .negotiation
        case "technical", "engineering", "product", "architecture":
            return .technical
        case "warm_follow_up", "warmfollowup", "follow_up", "followup", "warm":
            return .warmFollowUp
        case "legal_caution", "legalcaution", "legal", "compliance", "caution":
            return .legalCaution
        default:
            return .diplomatic
        }
    }
}

/// Reusable bilingual business expression, idiom, cultural nuance card, and slot template.
package struct BilingualPhraseEntry: Identifiable, Codable, Equatable, Sendable {
    package var id: String
    package var expression: String
    package var sourceLanguage: String
    package var nativeTranslation: String
    package var nuanceExplanation: String
    package var usageGuidance: String
    package var avoidWhen: String
    package var reusableTemplate: String
    package var exampleSentence: String
    package var exampleTranslation: String
    package var register: PhrasebookRegister
    package var sourceSubject: String
    package var sourceSender: String
    package var savedAtTs: Int64
    package var isFavorite: Bool

    package init(
        id: String = UUID().uuidString,
        expression: String,
        sourceLanguage: String,
        nativeTranslation: String,
        nuanceExplanation: String,
        usageGuidance: String,
        avoidWhen: String,
        reusableTemplate: String,
        exampleSentence: String,
        exampleTranslation: String,
        register: PhrasebookRegister,
        sourceSubject: String,
        sourceSender: String,
        savedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        isFavorite: Bool = false
    ) {
        self.id = id
        self.expression = expression
        self.sourceLanguage = sourceLanguage
        self.nativeTranslation = nativeTranslation
        self.nuanceExplanation = nuanceExplanation
        self.usageGuidance = usageGuidance
        self.avoidWhen = avoidWhen
        self.reusableTemplate = reusableTemplate
        self.exampleSentence = exampleSentence
        self.exampleTranslation = exampleTranslation
        self.register = register
        self.sourceSubject = sourceSubject
        self.sourceSender = sourceSender
        self.savedAtTs = savedAtTs
        self.isFavorite = isFavorite
    }
}

/// Result of mining reusable idioms and pragmatic expressions from a single message.
package struct PhrasebookExtractionResult: Equatable, Sendable {
    package let messageId: String
    package let detectedLanguage: String
    package let toneSummary: String
    package let entries: [BilingualPhraseEntry]
    package let usedDemoFallback: Bool

    package init(
        messageId: String,
        detectedLanguage: String,
        toneSummary: String,
        entries: [BilingualPhraseEntry],
        usedDemoFallback: Bool
    ) {
        self.messageId = messageId
        self.detectedLanguage = detectedLanguage
        self.toneSummary = toneSummary
        self.entries = entries
        self.usedDemoFallback = usedDemoFallback
    }
}

/// Active tab inside the 2-tab Bilingual Phrasebook & Expression Vault Studio.
package enum PhrasebookStudioTab: String, CaseIterable, Identifiable, Sendable {
    case mineEmail = "mine"
    case vault = "vault"

    package var id: String { rawValue }

    package var sfSymbol: String {
        switch self {
        case .mineEmail: "sparkles.rectangle.stack"
        case .vault: "books.vertical.fill"
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        BilingualPhrasebookL10n.string("phrasebook.tab.\(rawValue)", localeCode: localeCode)
    }
}
