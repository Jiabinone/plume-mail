import Foundation
import PlumeModels

// MARK: - Target Languages & Studio Modes

public enum SearchHistoryAiTargetLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case en = "en"
    case zhHans = "zh-Hans"
    case ja = "ja"
    case de = "de"
    case fr = "fr"
    case ko = "ko"
    case es = "es"

    public var id: String { rawValue }

    public var badgeCode: String {
        switch self {
        case .en: "EN"
        case .zhHans: "ZH"
        case .ja: "JA"
        case .de: "DE"
        case .fr: "FR"
        case .ko: "KO"
        case .es: "ES"
        }
    }

    public var nativeName: String {
        switch self {
        case .en: "English"
        case .zhHans: "简体中文"
        case .ja: "日本語"
        case .de: "Deutsch"
        case .fr: "Français"
        case .ko: "한국어"
        case .es: "Español"
        }
    }

    public var promptDescription: String {
        switch self {
        case .en: "English"
        case .zhHans: "Simplified Chinese (简体中文)"
        case .ja: "Japanese (日本語)"
        case .de: "German (Deutsch)"
        case .fr: "French (Français)"
        case .ko: "Korean (한국어)"
        case .es: "Spanish (Español)"
        }
    }

    public var aiLanguageCode: String {
        rawValue
    }

    public func localizedName(localeCode: String) -> String {
        SearchHistoryAiL10n.string("search_ai.lang.\(rawValue)", localeCode: localeCode)
    }

    public static func from(code: String) -> SearchHistoryAiTargetLanguage {
        let lower = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower.hasPrefix("zh") { return .zhHans }
        if lower.hasPrefix("ja") { return .ja }
        if lower.hasPrefix("de") { return .de }
        if lower.hasPrefix("fr") { return .fr }
        if lower.hasPrefix("ko") { return .ko }
        if lower.hasPrefix("es") { return .es }
        return .en
    }

    /// Picks a complementary bilingual target based on the query's detected script and UI locale.
    public static func defaultTarget(for localeCode: String, query: String) -> SearchHistoryAiTargetLanguage {
        let tag = CrossLanguageSearchEngine.detectLanguageTag(for: query)
        if tag == "ZH" { return .en }
        if tag == "JA" { return localeCode.lowercased().hasPrefix("zh") ? .zhHans : .en }
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && tag == "EN" {
            return .zhHans
        }
        return localeCode.lowercased().hasPrefix("zh") ? .en : .zhHans
    }
}

public enum SearchHistoryAiMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case bilingualRewrite = "bilingual_rewrite"
    case zeroHitDoctor = "zero_hit_doctor"
    case topicClusters = "topic_clusters"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .bilingualRewrite: "globe.badge.chevron.backward"
        case .zeroHitDoctor: "stethoscope"
        case .topicClusters: "square.stack.3d.up"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .bilingualRewrite:
            SearchHistoryAiL10n.string("search_ai.tab.rewrites", localeCode: localeCode)
        case .zeroHitDoctor:
            SearchHistoryAiL10n.string("search_ai.tab.zero_hit", localeCode: localeCode)
        case .topicClusters:
            SearchHistoryAiL10n.string("search_ai.tab.clusters", localeCode: localeCode)
        }
    }
}

// MARK: - AI Rewrite, Zero-Hit Diagnosis & Topic Clusters

public struct SearchHistoryAiRewriteSuggestion: Codable, Sendable, Identifiable, Equatable {
    public var id: String
    public var title: String
    public var query: String
    public var languageBadge: String
    public var operatorsUsed: [String]
    public var rationale: String
    public var expectedRecallLabel: String

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case query
        case languageBadge = "language_badge"
        case operatorsUsed = "operators_used"
        case rationale
        case expectedRecallLabel = "expected_recall_label"
    }

    public init(
        id: String,
        title: String,
        query: String,
        languageBadge: String,
        operatorsUsed: [String],
        rationale: String,
        expectedRecallLabel: String
    ) {
        self.id = id
        self.title = title
        self.query = query
        self.languageBadge = languageBadge
        self.operatorsUsed = operatorsUsed
        self.rationale = rationale
        self.expectedRecallLabel = expectedRecallLabel
    }
}

public struct SearchHistoryAiZeroHitDiagnosis: Codable, Sendable, Equatable {
    public var issueSummary: String
    public var rootCauses: [String]
    public var recoveryQueries: [SearchHistoryAiRewriteSuggestion]

    enum CodingKeys: String, CodingKey {
        case issueSummary = "issue_summary"
        case rootCauses = "root_causes"
        case recoveryQueries = "recovery_queries"
    }

    public init(
        issueSummary: String,
        rootCauses: [String],
        recoveryQueries: [SearchHistoryAiRewriteSuggestion]
    ) {
        self.issueSummary = issueSummary
        self.rootCauses = rootCauses
        self.recoveryQueries = recoveryQueries
    }
}

public struct SearchHistoryAiTopicCluster: Codable, Sendable, Identifiable, Equatable {
    public var id: String
    public var topicTitle: String
    public var bilingualSubtitle: String
    public var sourceQueries: [String]
    public var combinedQuery: String
    public var suggestedSmartViewName: String
    public var suggestedSmartViewIcon: String
    public var suggestedSmartViewColor: String
    public var suggestedAskPrompt: String

    enum CodingKeys: String, CodingKey {
        case id
        case topicTitle = "topic_title"
        case bilingualSubtitle = "bilingual_subtitle"
        case sourceQueries = "source_queries"
        case combinedQuery = "combined_query"
        case suggestedSmartViewName = "suggested_smart_view_name"
        case suggestedSmartViewIcon = "suggested_smart_view_icon"
        case suggestedSmartViewColor = "suggested_smart_view_color"
        case suggestedAskPrompt = "suggested_ask_prompt"
    }

    public init(
        id: String,
        topicTitle: String,
        bilingualSubtitle: String,
        sourceQueries: [String],
        combinedQuery: String,
        suggestedSmartViewName: String,
        suggestedSmartViewIcon: String,
        suggestedSmartViewColor: String = "indigo",
        suggestedAskPrompt: String
    ) {
        self.id = id
        self.topicTitle = topicTitle
        self.bilingualSubtitle = bilingualSubtitle
        self.sourceQueries = sourceQueries
        self.combinedQuery = combinedQuery
        self.suggestedSmartViewName = suggestedSmartViewName
        self.suggestedSmartViewIcon = SavedSearch.presetIcons.contains(suggestedSmartViewIcon)
            ? suggestedSmartViewIcon
            : "bookmark.fill"
        self.suggestedSmartViewColor = SavedSearch.presetColors.contains(suggestedSmartViewColor)
            ? suggestedSmartViewColor
            : "indigo"
        self.suggestedAskPrompt = suggestedAskPrompt
    }
}

// MARK: - Complete AI Strategist Report

public struct SearchHistoryAiReport: Codable, Sendable, Equatable {
    public var focusQuery: String
    public var currentHitCount: Int
    public var targetLanguage: SearchHistoryAiTargetLanguage
    public var rewrites: [SearchHistoryAiRewriteSuggestion]
    public var zeroHitDiagnosis: SearchHistoryAiZeroHitDiagnosis?
    public var topicClusters: [SearchHistoryAiTopicCluster]
    public var usedLiveAi: Bool
    public var isDemo: Bool
    public var fromCache: Bool
    public var glossaryAppliedCount: Int
    public var generatedAt: Date

    public init(
        focusQuery: String,
        currentHitCount: Int,
        targetLanguage: SearchHistoryAiTargetLanguage,
        rewrites: [SearchHistoryAiRewriteSuggestion],
        zeroHitDiagnosis: SearchHistoryAiZeroHitDiagnosis?,
        topicClusters: [SearchHistoryAiTopicCluster],
        usedLiveAi: Bool,
        isDemo: Bool = false,
        fromCache: Bool = false,
        glossaryAppliedCount: Int = 0,
        generatedAt: Date = Date()
    ) {
        self.focusQuery = focusQuery
        self.currentHitCount = currentHitCount
        self.targetLanguage = targetLanguage
        self.rewrites = rewrites
        self.zeroHitDiagnosis = zeroHitDiagnosis
        self.topicClusters = topicClusters
        self.usedLiveAi = usedLiveAi
        self.isDemo = isDemo
        self.fromCache = fromCache
        self.glossaryAppliedCount = glossaryAppliedCount
        self.generatedAt = generatedAt
    }
}
