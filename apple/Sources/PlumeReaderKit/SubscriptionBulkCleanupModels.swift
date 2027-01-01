import Foundation
import PlumeModels

/// Sort orderings available in the Subscription Management Hub.
public enum SubscriptionSortOption: String, CaseIterable, Identifiable, Sendable, Hashable {
    case recent
    case volumeDesc
    case lowestReadRate
    case unreadDesc
    case nameAsc

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .recent: "subs_bulk.sort.recent"
        case .volumeDesc: "subs_bulk.sort.volume_desc"
        case .lowestReadRate: "subs_bulk.sort.lowest_read_rate"
        case .unreadDesc: "subs_bulk.sort.unread_desc"
        case .nameAsc: "subs_bulk.sort.name_asc"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SubscriptionBulkCleanupL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Deterministic engagement & noise classification for a subscription sender.
public enum SubscriptionEngagementTier: String, Sendable, Equatable, CaseIterable, Hashable {
    case unsubscribed
    case noisy
    case moderate
    case engaged

    public var l10nKey: String {
        "subs_bulk.tier.\(rawValue)"
    }

    public func localizedTitle(localeCode: String) -> String {
        SubscriptionBulkCleanupL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Aggregate selection counters displayed in the Subscription Hub bulk action bar.
public struct SubscriptionBulkSelectionStats: Equatable, Sendable {
    public var selectedCount: Int
    public var totalMessageCount: UInt64
    public var unreadMessageCount: UInt64
    public var oneClickUnsubscribeCount: Int

    public init(
        selectedCount: Int,
        totalMessageCount: UInt64,
        unreadMessageCount: UInt64,
        oneClickUnsubscribeCount: Int
    ) {
        self.selectedCount = selectedCount
        self.totalMessageCount = totalMessageCount
        self.unreadMessageCount = unreadMessageCount
        self.oneClickUnsubscribeCount = oneClickUnsubscribeCount
    }
}

/// Summary counters returned by batch archive / unsubscribe operations.
public struct SubscriptionBulkActionResult: Equatable, Sendable {
    public var processedCount: Int
    public var failedCount: Int
    public var archivedMessagesTotal: UInt64
    public var silentUnsubscribedCount: Int
    public var manualActionCount: Int

    public init(
        processedCount: Int,
        failedCount: Int,
        archivedMessagesTotal: UInt64,
        silentUnsubscribedCount: Int = 0,
        manualActionCount: Int = 0
    ) {
        self.processedCount = processedCount
        self.failedCount = failedCount
        self.archivedMessagesTotal = archivedMessagesTotal
        self.silentUnsubscribedCount = silentUnsubscribedCount
        self.manualActionCount = manualActionCount
    }
}

/// Pure deterministic filtering, sorting, noise classification, and rule helper for Subscription Hub.
public enum SubscriptionHubFilterEngine {
    public static func engagementTier(for sender: SubscriptionSenderSummary) -> SubscriptionEngagementTier {
        if sender.isUnsubscribed {
            return .unsubscribed
        }
        if sender.isInactive || (sender.readRatePct < 20 && sender.recent30dCount >= 4) {
            return .noisy
        }
        if sender.readRatePct < 60 {
            return .moderate
        }
        return .engaged
    }

    public static func filterAndSort(
        _ senders: [SubscriptionSenderSummary],
        filter: SubscriptionFilter,
        query: String,
        sort: SubscriptionSortOption
    ) -> [SubscriptionSenderSummary] {
        let byFilter: [SubscriptionSenderSummary]
        switch filter {
        case .all:
            byFilter = senders
        case .inactive:
            byFilter = senders.filter { $0.isInactive && !$0.isUnsubscribed }
        case .unsubscribed:
            byFilter = senders.filter { $0.isUnsubscribed }
        }

        let tokens = query
            .components(separatedBy: .whitespacesAndNewlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let matched: [SubscriptionSenderSummary]
        if tokens.isEmpty {
            matched = byFilter
        } else {
            matched = byFilter.filter { sender in
                tokens.allSatisfy { token in
                    sender.displayName.localizedCaseInsensitiveContains(token)
                        || sender.senderAddr.localizedCaseInsensitiveContains(token)
                        || sender.latestSubject.localizedCaseInsensitiveContains(token)
                }
            }
        }

        return matched.sorted { lhs, rhs in
            compare(lhs, rhs, sort: sort)
        }
    }

    public static func inactiveSelectableAddresses(in senders: [SubscriptionSenderSummary]) -> Set<String> {
        Set(
            senders
                .filter { $0.isInactive && !$0.isUnsubscribed }
                .map(\.senderAddr)
        )
    }

    public static func selectionStats(
        for senders: [SubscriptionSenderSummary],
        selectedAddresses: Set<String>
    ) -> SubscriptionBulkSelectionStats {
        guard !selectedAddresses.isEmpty else {
            return SubscriptionBulkSelectionStats(
                selectedCount: 0,
                totalMessageCount: 0,
                unreadMessageCount: 0,
                oneClickUnsubscribeCount: 0
            )
        }

        var selectedCount = 0
        var totalMessages: UInt64 = 0
        var unreadMessages: UInt64 = 0
        var oneClickCount = 0

        for sender in senders where selectedAddresses.contains(sender.senderAddr) {
            selectedCount += 1
            totalMessages &+= sender.totalCount
            unreadMessages &+= sender.unreadCount
            if !sender.isUnsubscribed && sender.unsubscribeOneClick {
                oneClickCount += 1
            }
        }

        return SubscriptionBulkSelectionStats(
            selectedCount: selectedCount,
            totalMessageCount: totalMessages,
            unreadMessageCount: unreadMessages,
            oneClickUnsubscribeCount: oneClickCount
        )
    }

    public static func existingAutoArchiveRule(
        for senderAddr: String,
        in rules: [MailRule]
    ) -> MailRule? {
        let normalized = senderAddr.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return nil }
        return rules.first { rule in
            let matchesSender = rule.conditions.contains { cond in
                cond.field == .from
                    && (cond.op == .contains || cond.op == .equals)
                    && cond.value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized
            }
            let archivesMessage = rule.actions.contains { $0.kind == .archive }
            return matchesSender && archivesMessage
        }
    }

    public static func makeAutoArchiveRule(
        for sender: SubscriptionSenderSummary,
        priority: Int = 100,
        localeCode: String
    ) -> MailRule {
        let normalizedAddr = sender.senderAddr.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let label = sender.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let ruleTitle = SubscriptionBulkCleanupL10n.formatted(
            "subs_bulk.rule.name_format",
            localeCode: localeCode,
            label.isEmpty ? normalizedAddr : label
        )
        return MailRule(
            id: "",
            name: ruleTitle,
            enabled: true,
            accountId: sender.accountId,
            matchMode: .all,
            conditions: [
                RuleCondition(field: .from, op: .contains, value: normalizedAddr),
            ],
            actions: [
                RuleAction(kind: .archive),
                RuleAction(kind: .markRead),
            ],
            stopProcessing: false,
            priority: priority
        )
    }

    private static func compare(
        _ lhs: SubscriptionSenderSummary,
        _ rhs: SubscriptionSenderSummary,
        sort: SubscriptionSortOption
    ) -> Bool {
        switch sort {
        case .recent:
            if lhs.latestDateTs != rhs.latestDateTs {
                return lhs.latestDateTs > rhs.latestDateTs
            }
        case .volumeDesc:
            if lhs.recent30dCount != rhs.recent30dCount {
                return lhs.recent30dCount > rhs.recent30dCount
            }
            if lhs.totalCount != rhs.totalCount {
                return lhs.totalCount > rhs.totalCount
            }
            if lhs.latestDateTs != rhs.latestDateTs {
                return lhs.latestDateTs > rhs.latestDateTs
            }
        case .lowestReadRate:
            if lhs.readRatePct != rhs.readRatePct {
                return lhs.readRatePct < rhs.readRatePct
            }
            if lhs.totalCount != rhs.totalCount {
                return lhs.totalCount > rhs.totalCount
            }
            if lhs.latestDateTs != rhs.latestDateTs {
                return lhs.latestDateTs > rhs.latestDateTs
            }
        case .unreadDesc:
            if lhs.unreadCount != rhs.unreadCount {
                return lhs.unreadCount > rhs.unreadCount
            }
            if lhs.totalCount != rhs.totalCount {
                return lhs.totalCount > rhs.totalCount
            }
            if lhs.latestDateTs != rhs.latestDateTs {
                return lhs.latestDateTs > rhs.latestDateTs
            }
        case .nameAsc:
            let order = lhs.displayName.localizedStandardCompare(rhs.displayName)
            if order != .orderedSame {
                return order == .orderedAscending
            }
        }
        return lhs.senderAddr.localizedCaseInsensitiveCompare(rhs.senderAddr) == .orderedAscending
    }
}
