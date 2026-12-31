import Foundation

public enum ScreenerDecision: String, Codable, Sendable, Hashable, CaseIterable {
    case approvedPrimary = "approved_primary"
    case approvedFeed = "approved_feed"
    case screenedOut = "screened_out"

    public var systemImage: String {
        switch self {
        case .approvedPrimary:
            return "tray.and.arrow.down.fill"
        case .approvedFeed:
            return "newspaper.fill"
        case .screenedOut:
            return "hand.raised.slash.fill"
        }
    }

    public var shortcutKey: String {
        switch self {
        case .approvedPrimary: return "Y"
        case .approvedFeed: return "F"
        case .screenedOut: return "N"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .approvedPrimary:
            return ScreenerL10n.string("screener.decision.approved_primary", localeCode: localeCode)
        case .approvedFeed:
            return ScreenerL10n.string("screener.decision.approved_feed", localeCode: localeCode)
        case .screenedOut:
            return ScreenerL10n.string("screener.decision.screened_out", localeCode: localeCode)
        }
    }

    public func localizedActionLabel(localeCode: String) -> String {
        switch self {
        case .approvedPrimary:
            return ScreenerL10n.string("screener.action.primary", localeCode: localeCode)
        case .approvedFeed:
            return ScreenerL10n.string("screener.action.feed", localeCode: localeCode)
        case .screenedOut:
            return ScreenerL10n.string("screener.action.screen_out", localeCode: localeCode)
        }
    }
}

public enum ScreenerSheetTab: String, Sendable, CaseIterable, Identifiable {
    case pending
    case reviewed

    public var id: String { rawValue }
}

public struct ScreenerCandidate: Codable, Sendable, Equatable, Identifiable {
    public var id: String { senderAddress }

    public let senderAddress: String
    public let displayName: String
    public let domain: String
    public let messageCount: UInt64
    public let latestMessageId: String
    public let latestSubject: String
    public let latestSnippet: String
    public let latestReceivedAt: Int64

    enum CodingKeys: String, CodingKey {
        case senderAddress = "sender_address"
        case displayName = "display_name"
        case domain
        case messageCount = "message_count"
        case latestMessageId = "latest_message_id"
        case latestSubject = "latest_subject"
        case latestSnippet = "latest_snippet"
        case latestReceivedAt = "latest_received_at"
    }

    public init(
        senderAddress: String,
        displayName: String,
        domain: String,
        messageCount: UInt64,
        latestMessageId: String,
        latestSubject: String,
        latestSnippet: String,
        latestReceivedAt: Int64
    ) {
        self.senderAddress = senderAddress
        self.displayName = displayName
        self.domain = domain
        self.messageCount = messageCount
        self.latestMessageId = latestMessageId
        self.latestSubject = latestSubject
        self.latestSnippet = latestSnippet
        self.latestReceivedAt = latestReceivedAt
    }

    public var resolvedDisplayName: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return senderAddress.split(separator: "@").first.map(String.init) ?? senderAddress
    }

    public var avatarInitials: String {
        let parts = resolvedDisplayName
            .split(whereSeparator: { $0.isWhitespace || $0 == "." || $0 == "_" || $0 == "-" })
            .prefix(2)
        let letters = parts.compactMap { $0.first.map { String($0).uppercased() } }.joined()
        return letters.isEmpty ? "?" : letters
    }
}

public struct ScreenerDecisionRecord: Codable, Sendable, Equatable, Identifiable {
    public var id: String { senderAddress }

    public let senderAddress: String
    public let displayName: String
    public let decision: ScreenerDecision
    public let decidedAt: Int64

    enum CodingKeys: String, CodingKey {
        case senderAddress = "sender_address"
        case displayName = "display_name"
        case decision
        case decidedAt = "decided_at"
    }

    public init(
        senderAddress: String,
        displayName: String,
        decision: ScreenerDecision,
        decidedAt: Int64
    ) {
        self.senderAddress = senderAddress
        self.displayName = displayName
        self.decision = decision
        self.decidedAt = decidedAt
    }

    public var resolvedDisplayName: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return senderAddress.split(separator: "@").first.map(String.init) ?? senderAddress
    }
}

public struct ScreenerSummary: Codable, Sendable, Equatable {
    public let pendingCount: UInt64
    public let approvedPrimaryCount: UInt64
    public let approvedFeedCount: UInt64
    public let screenedOutCount: UInt64

    enum CodingKeys: String, CodingKey {
        case pendingCount = "pending_count"
        case approvedPrimaryCount = "approved_primary_count"
        case approvedFeedCount = "approved_feed_count"
        case screenedOutCount = "screened_out_count"
    }

    public init(
        pendingCount: UInt64,
        approvedPrimaryCount: UInt64,
        approvedFeedCount: UInt64,
        screenedOutCount: UInt64
    ) {
        self.pendingCount = pendingCount
        self.approvedPrimaryCount = approvedPrimaryCount
        self.approvedFeedCount = approvedFeedCount
        self.screenedOutCount = screenedOutCount
    }

    public static let zero = ScreenerSummary(
        pendingCount: 0,
        approvedPrimaryCount: 0,
        approvedFeedCount: 0,
        screenedOutCount: 0
    )

    public var totalReviewedCount: UInt64 {
        approvedPrimaryCount + approvedFeedCount + screenedOutCount
    }
}

public struct ScreenerListPendingResult: Codable, Sendable, Equatable {
    public let candidates: [ScreenerCandidate]
    public let summary: ScreenerSummary

    public init(candidates: [ScreenerCandidate], summary: ScreenerSummary) {
        self.candidates = candidates
        self.summary = summary
    }
}

public struct ScreenerListDecisionsResult: Codable, Sendable, Equatable {
    public let decisions: [ScreenerDecisionRecord]
    public let summary: ScreenerSummary

    public init(decisions: [ScreenerDecisionRecord], summary: ScreenerSummary) {
        self.decisions = decisions
        self.summary = summary
    }
}

public struct ScreenerDecideResult: Codable, Sendable, Equatable {
    public let record: ScreenerDecisionRecord
    public let affectedMessages: UInt64
    public let summary: ScreenerSummary

    enum CodingKeys: String, CodingKey {
        case record
        case affectedMessages = "affected_messages"
        case summary
    }

    public init(
        record: ScreenerDecisionRecord,
        affectedMessages: UInt64,
        summary: ScreenerSummary
    ) {
        self.record = record
        self.affectedMessages = affectedMessages
        self.summary = summary
    }
}

public struct ScreenerResetResult: Codable, Sendable, Equatable {
    public let removed: Bool
    public let summary: ScreenerSummary

    public init(removed: Bool, summary: ScreenerSummary) {
        self.removed = removed
        self.summary = summary
    }
}
