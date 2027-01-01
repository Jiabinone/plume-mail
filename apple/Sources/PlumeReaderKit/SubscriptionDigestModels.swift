import Foundation
import PlumeModels

/// Time window covered by a compiled Subscription Digest Issue.
public enum DigestIssueWindow: String, CaseIterable, Identifiable, Sendable, Hashable {
    case day
    case week
    case month

    public var id: String { rawValue }

    /// Duration in seconds for filtering newsletter dispatches.
    public var durationSeconds: Int64 {
        switch self {
        case .day: 86_400
        case .week: 7 * 86_400
        case .month: 30 * 86_400
        }
    }

    public var l10nKey: String {
        "subs_digest.window.\(rawValue)"
    }

    public var issueTitleL10nKey: String {
        "subs_digest.issue_title.\(rawValue)"
    }

    public func localizedTitle(localeCode: String) -> String {
        SubscriptionDigestL10n.string(l10nKey, localeCode: localeCode)
    }

    public func localizedIssueTitle(localeCode: String) -> String {
        SubscriptionDigestL10n.string(issueTitleL10nKey, localeCode: localeCode)
    }
}

/// Grouping dimension for organizing articles inside a digest issue.
public enum DigestIssueGroupBy: String, CaseIterable, Identifiable, Sendable, Hashable {
    case sender
    case topic

    public var id: String { rawValue }

    public var l10nKey: String {
        "subs_digest.groupby.\(rawValue)"
    }

    public func localizedTitle(localeCode: String) -> String {
        SubscriptionDigestL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Tracking-free export formats supported by the Digest Issue Studio.
public enum DigestExportFormat: String, CaseIterable, Identifiable, Sendable, Hashable {
    case markdown
    case html

    public var id: String { rawValue }
}

/// Deterministic bilingual topic buckets for magazine section grouping.
public enum DigestTopicBucket: String, CaseIterable, Identifiable, Sendable, Hashable {
    case techEngineering = "tech_engineering"
    case productDesign = "product_design"
    case businessVenture = "business_venture"
    case financeMacro = "finance_macro"
    case generalBrief = "general_brief"

    public var id: String { rawValue }

    public var l10nKey: String {
        "subs_digest.topic.\(rawValue)"
    }

    public var sfSymbol: String {
        switch self {
        case .techEngineering: "cpu"
        case .productDesign: "swatchpalette"
        case .businessVenture: "chart.line.uptrend.xyaxis"
        case .financeMacro: "banknote"
        case .generalBrief: "newspaper"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SubscriptionDigestL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Single curated newsletter dispatch entry inside a digest issue.
public struct DigestArticleItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let messageId: String
    public let senderName: String
    public let senderAddr: String
    public let subject: String
    public let publishedTs: Int64
    public var isUnread: Bool
    public let readingMinutes: Int
    public let excerpt: String
    public let takeaways: [String]
    public let topicBucket: DigestTopicBucket
    public let accountId: String
    public let sourceSummary: MessageSummary?

    public var publishedDate: Date {
        Date(timeIntervalSince1970: TimeInterval(publishedTs))
    }

    public var monogram: String {
        let trimmed = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.first.map { String($0).uppercased() } ?? "@"
    }

    public init(
        id: String,
        messageId: String,
        senderName: String,
        senderAddr: String,
        subject: String,
        publishedTs: Int64,
        isUnread: Bool,
        readingMinutes: Int,
        excerpt: String,
        takeaways: [String],
        topicBucket: DigestTopicBucket,
        accountId: String,
        sourceSummary: MessageSummary? = nil
    ) {
        self.id = id
        self.messageId = messageId
        self.senderName = senderName
        self.senderAddr = senderAddr
        self.subject = subject
        self.publishedTs = publishedTs
        self.isUnread = isUnread
        self.readingMinutes = max(1, readingMinutes)
        self.excerpt = excerpt
        self.takeaways = takeaways
        self.topicBucket = topicBucket
        self.accountId = accountId
        self.sourceSummary = sourceSummary
    }
}

/// Magazine section grouping articles by either subscription source or deterministic topic.
public struct DigestIssueSection: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let articles: [DigestArticleItem]
    public let totalMinutes: Int
    public let unreadCount: Int

    public init(
        id: String,
        title: String,
        subtitle: String,
        articles: [DigestArticleItem],
        totalMinutes: Int,
        unreadCount: Int
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.articles = articles
        self.totalMinutes = max(0, totalMinutes)
        self.unreadCount = max(0, unreadCount)
    }
}

/// Complete compiled digest edition ready for magazine layout and tracking-free export.
public struct SubscriptionDigestIssue: Equatable, Hashable, Sendable {
    public let issueTitle: String
    public let generatedAt: Date
    public let window: DigestIssueWindow
    public let groupBy: DigestIssueGroupBy
    public let unreadOnly: Bool
    public let totalArticles: Int
    public let totalUnread: Int
    public let totalReadingMinutes: Int
    public let sections: [DigestIssueSection]

    public init(
        issueTitle: String,
        generatedAt: Date,
        window: DigestIssueWindow,
        groupBy: DigestIssueGroupBy,
        unreadOnly: Bool,
        totalArticles: Int,
        totalUnread: Int,
        totalReadingMinutes: Int,
        sections: [DigestIssueSection]
    ) {
        self.issueTitle = issueTitle
        self.generatedAt = generatedAt
        self.window = window
        self.groupBy = groupBy
        self.unreadOnly = unreadOnly
        self.totalArticles = max(0, totalArticles)
        self.totalUnread = max(0, totalUnread)
        self.totalReadingMinutes = max(0, totalReadingMinutes)
        self.sections = sections
    }
}
