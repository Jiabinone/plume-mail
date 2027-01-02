import Foundation

/// Urgency tier assigned to a cross-language inbox topic cluster.
package enum TopicClusterUrgency: String, CaseIterable, Identifiable, Codable, Sendable {
    case critical
    case actionNeeded
    case fyi
    case noise

    package var id: String { rawValue }

    package var sortOrder: Int {
        switch self {
        case .critical: 0
        case .actionNeeded: 1
        case .fyi: 2
        case .noise: 3
        }
    }

    package var sfSymbol: String {
        switch self {
        case .critical: "exclamationmark.triangle.fill"
        case .actionNeeded: "bolt.circle.fill"
        case .fyi: "info.circle.fill"
        case .noise: "tray.and.arrow.down.fill"
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        InboxTopicClustersL10n.string("clusters.urgency.\(rawValue)", localeCode: localeCode)
    }

    /// Tolerant parser accepting AI JSON variants (`action_needed`, `high`, `urgent`, `low`, etc.).
    package static func from(raw: String) -> TopicClusterUrgency {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")

        switch normalized {
        case "critical", "urgent", "p0", "blocker", "emergency", "high":
            return .critical
        case "actionneeded", "action_needed", "action", "reply_needed", "needs_reply", "medium", "p1":
            return .actionNeeded
        case "noise", "promo", "promotions", "newsletter", "newsletters", "digest", "low", "bulk":
            return .noise
        default:
            return .fyi
        }
    }
}

/// Filter pill mode in the Topic Clusters Studio sheet.
package enum TopicClusterFilterMode: String, CaseIterable, Identifiable, Sendable {
    case all
    case crossLanguage
    case critical
    case actionNeeded
    case noise

    package var id: String { rawValue }

    package var sfSymbol: String {
        switch self {
        case .all: "square.grid.2x2"
        case .crossLanguage: "globe.asia.australia.fill"
        case .critical: "exclamationmark.triangle.fill"
        case .actionNeeded: "bolt.circle.fill"
        case .noise: "tray.and.arrow.down.fill"
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        InboxTopicClustersL10n.string("clusters.filter.\(rawValue)", localeCode: localeCode)
    }

    package func matches(_ cluster: InboxTopicCluster) -> Bool {
        switch self {
        case .all:
            return true
        case .crossLanguage:
            return cluster.isCrossLanguage
        case .critical:
            return cluster.urgency == .critical
        case .actionNeeded:
            return cluster.urgency == .actionNeeded
        case .noise:
            return cluster.urgency == .noise
        }
    }
}

/// Validated reference to an actual message inside `store.messages`.
package struct TopicClusterCitedMessage: Identifiable, Equatable, Codable, Sendable {
    package let id: String
    package let subject: String
    package let senderLabel: String
    package let snippet: String
    package let languageBadge: String
    package var isUnread: Bool
    package let date: Date

    package init(
        id: String,
        subject: String,
        senderLabel: String,
        snippet: String,
        languageBadge: String,
        isUnread: Bool,
        date: Date
    ) {
        self.id = id
        self.subject = subject
        self.senderLabel = senderLabel
        self.snippet = snippet
        self.languageBadge = languageBadge
        self.isUnread = isUnread
        self.date = date
    }
}

/// A cross-language semantic topic cluster synthesizing related inbox threads.
package struct InboxTopicCluster: Identifiable, Equatable, Codable, Sendable {
    package let id: String
    package let title: String
    package let secondaryTag: String
    package let urgency: TopicClusterUrgency
    package let languageBadges: [String]
    package let isCrossLanguage: Bool
    package let executiveSummary: String
    package let recommendedAction: String
    package let stakeholders: [String]
    package var citedMessages: [TopicClusterCitedMessage]
    package var unreadCount: Int

    package init(
        id: String,
        title: String,
        secondaryTag: String,
        urgency: TopicClusterUrgency,
        languageBadges: [String],
        isCrossLanguage: Bool,
        executiveSummary: String,
        recommendedAction: String,
        stakeholders: [String],
        citedMessages: [TopicClusterCitedMessage],
        unreadCount: Int
    ) {
        self.id = id
        self.title = title
        self.secondaryTag = secondaryTag
        self.urgency = urgency
        self.languageBadges = languageBadges
        self.isCrossLanguage = isCrossLanguage
        self.executiveSummary = executiveSummary
        self.recommendedAction = recommendedAction
        self.stakeholders = stakeholders
        self.citedMessages = citedMessages
        self.unreadCount = unreadCount
    }

    package mutating func markAllCitedRead() {
        for index in citedMessages.indices {
            citedMessages[index].isUnread = false
        }
        unreadCount = 0
    }
}

/// Complete clustering report rendered by the Bilingual Topic Clusters Studio.
package struct InboxTopicClustersReport: Equatable, Codable, Sendable {
    package var headline: String
    package var totalMessagesAnalyzed: Int
    package var crossLanguageClusterCount: Int
    package var clusters: [InboxTopicCluster]
    package var isAiEnriched: Bool
    package var generatedAt: Date

    package init(
        headline: String,
        totalMessagesAnalyzed: Int,
        crossLanguageClusterCount: Int,
        clusters: [InboxTopicCluster],
        isAiEnriched: Bool,
        generatedAt: Date = Date()
    ) {
        self.headline = headline
        self.totalMessagesAnalyzed = totalMessagesAnalyzed
        self.crossLanguageClusterCount = crossLanguageClusterCount
        self.clusters = clusters
        self.isAiEnriched = isAiEnriched
        self.generatedAt = generatedAt
    }

    package mutating func recomputeCounts() {
        crossLanguageClusterCount = clusters.filter(\.isCrossLanguage).count
    }
}
