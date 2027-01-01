import Foundation
import PlumeModels

/// Filter bucket for the Needs Reply SLA & Triage Bar.
public enum NeedsReplySlaBucket: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case all
    case overdue24h
    case vip
    case today

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .all: "arrowshape.turn.up.left.circle"
        case .overdue24h: "exclamationmark.circle"
        case .vip: "crown"
        case .today: "clock"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .all: NeedsReplySlaL10n.string("needs_reply.sla.bucket.all", localeCode: localeCode)
        case .overdue24h: NeedsReplySlaL10n.string("needs_reply.sla.bucket.overdue_24h", localeCode: localeCode)
        case .vip: NeedsReplySlaL10n.string("needs_reply.sla.bucket.vip", localeCode: localeCode)
        case .today: NeedsReplySlaL10n.string("needs_reply.sla.bucket.today", localeCode: localeCode)
        }
    }
}

/// Sort mode for the Needs Reply smart folder.
public enum NeedsReplySlaSort: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case longestWaiting
    case newestFirst

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .longestWaiting:
            NeedsReplySlaL10n.string("needs_reply.sla.sort.longest_waiting", localeCode: localeCode)
        case .newestFirst:
            NeedsReplySlaL10n.string("needs_reply.sla.sort.newest_first", localeCode: localeCode)
        }
    }
}

/// Aggregated SLA counts and maximum waiting duration across pending replies.
public struct NeedsReplySlaSummary: Equatable, Sendable {
    public let totalCount: Int
    public let overdueCount: Int
    public let vipCount: Int
    public let todayCount: Int
    public let staleOver7DaysCount: Int
    public let maxWaitSeconds: TimeInterval

    public init(
        totalCount: Int,
        overdueCount: Int,
        vipCount: Int,
        todayCount: Int,
        staleOver7DaysCount: Int,
        maxWaitSeconds: TimeInterval
    ) {
        self.totalCount = totalCount
        self.overdueCount = overdueCount
        self.vipCount = vipCount
        self.todayCount = todayCount
        self.staleOver7DaysCount = staleOver7DaysCount
        self.maxWaitSeconds = maxWaitSeconds
    }

    public static let zero = NeedsReplySlaSummary(
        totalCount: 0,
        overdueCount: 0,
        vipCount: 0,
        todayCount: 0,
        staleOver7DaysCount: 0,
        maxWaitSeconds: 0
    )
}

/// Pure, deterministic engine for Needs Reply SLA bucketing, FIFO waiting-time sorting,
/// wait-age formatting, and stale-item identification.
public enum NeedsReplySlaEngine {
    public static let overdueThresholdSeconds: TimeInterval = 24 * 3_600
    public static let defaultStaleDays: Int = 7

    /// Summarizes bucket counts, stale >7d count, and longest wait duration for pending replies.
    public static func summarize(
        _ messages: [MessageSummary],
        vipAddresses: Set<String>,
        now: Date = Date()
    ) -> NeedsReplySlaSummary {
        guard !messages.isEmpty else { return .zero }

        let normalizedVips = normalizeVipAddresses(vipAddresses)
        let nowTs = now.timeIntervalSince1970
        let staleThreshold = TimeInterval(defaultStaleDays) * 86_400

        var overdueCount = 0
        var vipCount = 0
        var todayCount = 0
        var staleOver7DaysCount = 0
        var maxWaitSeconds: TimeInterval = 0

        for msg in messages {
            let elapsed = max(0, nowTs - TimeInterval(msg.dateTs))
            if elapsed > overdueThresholdSeconds {
                overdueCount += 1
            } else {
                todayCount += 1
            }
            if isVipSender(msg, normalizedVipAddresses: normalizedVips) {
                vipCount += 1
            }
            if elapsed > staleThreshold {
                staleOver7DaysCount += 1
            }
            if elapsed > maxWaitSeconds {
                maxWaitSeconds = elapsed
            }
        }

        return NeedsReplySlaSummary(
            totalCount: messages.count,
            overdueCount: overdueCount,
            vipCount: vipCount,
            todayCount: todayCount,
            staleOver7DaysCount: staleOver7DaysCount,
            maxWaitSeconds: maxWaitSeconds
        )
    }

    /// Returns the count corresponding to `bucket` from a precomputed `NeedsReplySlaSummary`.
    public static func bucketCount(
        _ bucket: NeedsReplySlaBucket,
        in summary: NeedsReplySlaSummary
    ) -> Int {
        switch bucket {
        case .all: summary.totalCount
        case .overdue24h: summary.overdueCount
        case .vip: summary.vipCount
        case .today: summary.todayCount
        }
    }

    /// Filters pending-reply messages by SLA bucket and sorts deterministically by wait age or recency.
    public static func filterAndSort(
        _ messages: [MessageSummary],
        vipAddresses: Set<String>,
        filter: NeedsReplySlaBucket,
        sort: NeedsReplySlaSort,
        now: Date = Date()
    ) -> [MessageSummary] {
        let normalizedVips = normalizeVipAddresses(vipAddresses)

        let filtered = messages.filter { msg in
            switch filter {
            case .all:
                return true
            case .overdue24h:
                return isOverdue(msg, now: now)
            case .vip:
                return isVipSender(msg, normalizedVipAddresses: normalizedVips)
            case .today:
                return !isOverdue(msg, now: now)
            }
        }

        return filtered.sorted { lhs, rhs in
            if lhs.dateTs != rhs.dateTs {
                switch sort {
                case .longestWaiting:
                    return lhs.dateTs < rhs.dateTs
                case .newestFirst:
                    return lhs.dateTs > rhs.dateTs
                }
            }
            return lhs.id < rhs.id
        }
    }

    /// Returns messages older than `olderThanDays` (default 7 days) for batch stale dismissal.
    public static func staleMessages(
        _ messages: [MessageSummary],
        olderThanDays: Int = 7,
        now: Date = Date()
    ) -> [MessageSummary] {
        let thresholdSeconds = TimeInterval(max(1, olderThanDays)) * 86_400
        let nowTs = now.timeIntervalSince1970
        return messages.filter { nowTs - TimeInterval($0.dateTs) > thresholdSeconds }
    }

    /// Formats a wait duration from a Unix timestamp relative to `now` in EN or ZH-Hans.
    public static func formatWaitAge(
        dateTs: Int64,
        now: Date = Date(),
        localeCode: String
    ) -> String {
        let seconds = max(0, now.timeIntervalSince1970 - TimeInterval(dateTs))
        return formatWaitDuration(seconds, localeCode: localeCode)
    }

    /// Formats an elapsed waiting duration in compact EN (`2d`, `18h`, `45m`) or ZH-Hans (`2天`, `18小时`, `45分钟`).
    public static func formatWaitDuration(
        _ seconds: TimeInterval,
        localeCode: String
    ) -> String {
        let elapsed = max(0, Int64(seconds))
        if elapsed >= 86_400 {
            return NeedsReplySlaL10n.format(
                "needs_reply.sla.age.days",
                localeCode: localeCode,
                elapsed / 86_400
            )
        }
        if elapsed >= 3_600 {
            return NeedsReplySlaL10n.format(
                "needs_reply.sla.age.hours",
                localeCode: localeCode,
                elapsed / 3_600
            )
        }
        return NeedsReplySlaL10n.format(
            "needs_reply.sla.age.minutes",
            localeCode: localeCode,
            max(1, elapsed / 60)
        )
    }

    /// Returns `true` when the message has been waiting strictly longer than 24 hours.
    public static func isOverdue(
        _ message: MessageSummary,
        now: Date = Date()
    ) -> Bool {
        now.timeIntervalSince1970 - TimeInterval(message.dateTs) > overdueThresholdSeconds
    }

    // MARK: - Private Helpers

    private static func normalizeVipAddresses(_ vipAddresses: Set<String>) -> Set<String> {
        Set(
            vipAddresses
                .map { SenderPreference.normalizedAddress($0) }
                .filter { !$0.isEmpty }
        )
    }

    private static func isVipSender(
        _ message: MessageSummary,
        normalizedVipAddresses: Set<String>
    ) -> Bool {
        if message.isVip {
            return true
        }
        let sender = SenderPreference.normalizedAddress(message.from.address)
        return !sender.isEmpty && normalizedVipAddresses.contains(sender)
    }
}
