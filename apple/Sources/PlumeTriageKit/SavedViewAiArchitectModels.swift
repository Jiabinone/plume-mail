import Foundation

/// Curated one-click cross-language natural-language starter prompt for the Saved View AI Architect.
public struct SavedViewAiStarterIdea: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let titleKey: String
    public let promptKey: String
    public let icon: String
    public let color: String

    public init(
        id: String,
        titleKey: String,
        promptKey: String,
        icon: String,
        color: String
    ) {
        self.id = id
        self.titleKey = titleKey
        self.promptKey = promptKey
        self.icon = icon
        self.color = color
    }

    public func localizedTitle(localeCode: String) -> String {
        SavedViewAiArchitectL10n.string(titleKey, localeCode: localeCode)
    }

    public func localizedPrompt(localeCode: String) -> String {
        SavedViewAiArchitectL10n.string(promptKey, localeCode: localeCode)
    }

    /// Four curated cross-language smart view ideas showcasing EN/ZH/JA search compilation.
    public static let curatedIdeas: [SavedViewAiStarterIdea] = [
        SavedViewAiStarterIdea(
            id: "cross_border_invoices",
            titleKey: "saved_view_ai.starter.invoices.title",
            promptKey: "saved_view_ai.starter.invoices.prompt",
            icon: "doc.text.fill",
            color: "teal"
        ),
        SavedViewAiStarterIdea(
            id: "unread_vip_contracts",
            titleKey: "saved_view_ai.starter.contracts.title",
            promptKey: "saved_view_ai.starter.contracts.prompt",
            icon: "crown.fill",
            color: "amber"
        ),
        SavedViewAiStarterIdea(
            id: "travel_shipments",
            titleKey: "saved_view_ai.starter.travel.title",
            promptKey: "saved_view_ai.starter.travel.prompt",
            icon: "paperclip",
            color: "blue"
        ),
        SavedViewAiStarterIdea(
            id: "security_alerts",
            titleKey: "saved_view_ai.starter.security.title",
            promptKey: "saved_view_ai.starter.security.prompt",
            icon: "bolt.fill",
            color: "purple"
        ),
    ]
}

/// Interactive cross-language synonym pill attached to an AI Saved View proposal.
public struct SavedViewAiSynonymCandidate: Identifiable, Codable, Sendable, Equatable {
    public var id: String
    public var term: String
    public var languageTag: String
    public var isSelected: Bool

    public init(
        id: String? = nil,
        term: String,
        languageTag: String,
        isSelected: Bool = true
    ) {
        let normalizedTag = languageTag.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let cleanTerm = term.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id ?? "\(normalizedTag):\(cleanTerm.lowercased())"
        self.term = cleanTerm
        self.languageTag = normalizedTag.isEmpty ? "EN" : normalizedTag
        self.isSelected = isSelected
    }
}

/// Compiled Smart View proposal returned by either Live AI (`ai.parse_search`) or deterministic NL fallback.
public struct SavedViewAiProposal: Codable, Sendable, Equatable {
    public var suggestedName: String
    public var structuredQuery: String
    public var baseQuery: String
    public var primaryKeyword: String?
    public var suggestedIcon: String
    public var suggestedColor: String
    public var aiExplanation: String
    public var synonymCandidates: [SavedViewAiSynonymCandidate]
    public var usedLiveAi: Bool
    public var fromCache: Bool

    public init(
        suggestedName: String,
        structuredQuery: String,
        baseQuery: String,
        primaryKeyword: String? = nil,
        suggestedIcon: String,
        suggestedColor: String,
        aiExplanation: String,
        synonymCandidates: [SavedViewAiSynonymCandidate] = [],
        usedLiveAi: Bool = false,
        fromCache: Bool = false
    ) {
        self.suggestedName = suggestedName
        self.structuredQuery = structuredQuery
        self.baseQuery = baseQuery
        self.primaryKeyword = primaryKeyword
        self.suggestedIcon = suggestedIcon
        self.suggestedColor = suggestedColor
        self.aiExplanation = aiExplanation
        self.synonymCandidates = synonymCandidates
        self.usedLiveAi = usedLiveAi
        self.fromCache = fromCache
    }
}

/// Single plain-language bullet explaining one active filter or OR-group in `draft.query`.
public struct SavedViewAiExplanationBullet: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let icon: String
    public let text: String
    public let isWarning: Bool

    public init(
        id: String,
        icon: String,
        text: String,
        isWarning: Bool = false
    ) {
        self.id = id
        self.icon = icon
        self.text = text
        self.isWarning = isWarning
    }
}

/// Human-readable bilingual explanation of a Search 2.0 query plus optional zero-match relaxation action.
public struct SavedViewAiQueryExplanation: Codable, Sendable, Equatable {
    public var summarySentence: String
    public var bullets: [SavedViewAiExplanationBullet]
    public var broadeningTip: String?
    public var broadenedQuery: String?

    public init(
        summarySentence: String,
        bullets: [SavedViewAiExplanationBullet] = [],
        broadeningTip: String? = nil,
        broadenedQuery: String? = nil
    ) {
        self.summarySentence = summarySentence
        self.bullets = bullets
        self.broadeningTip = broadeningTip
        self.broadenedQuery = broadenedQuery
    }
}
