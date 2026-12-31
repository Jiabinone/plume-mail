import Foundation

/// Supported rolling time windows for the local Inbox Insights dashboard.
public enum InboxInsightsWindow: Int, CaseIterable, Identifiable, Codable, Sendable {
    case days7 = 7
    case days30 = 30
    case days90 = 90

    public var id: Int { rawValue }

    public func shortLabel(localeCode: String) -> String {
        switch self {
        case .days7:
            return InboxInsightsL10n.string("insights.window.7d", localeCode: localeCode)
        case .days30:
            return InboxInsightsL10n.string("insights.window.30d", localeCode: localeCode)
        case .days90:
            return InboxInsightsL10n.string("insights.window.90d", localeCode: localeCode)
        }
    }
}

/// High-level KPI metrics for the selected time window.
public struct InboxInsightsOverview: Codable, Equatable, Sendable {
    public let windowDays: Int
    public let totalReceived: Int
    public let unreadCount: Int
    public let starredCount: Int
    public let needsReplyCount: Int
    public let readRatePct: Double
    public let avgPerDay: Double
    public let peakHourUtc: Int?

    public init(
        windowDays: Int,
        totalReceived: Int,
        unreadCount: Int,
        starredCount: Int,
        needsReplyCount: Int,
        readRatePct: Double,
        avgPerDay: Double,
        peakHourUtc: Int?
    ) {
        self.windowDays = windowDays
        self.totalReceived = totalReceived
        self.unreadCount = unreadCount
        self.starredCount = starredCount
        self.needsReplyCount = needsReplyCount
        self.readRatePct = readRatePct
        self.avgPerDay = avgPerDay
        self.peakHourUtc = peakHourUtc
    }

    enum CodingKeys: String, CodingKey {
        case windowDays = "window_days"
        case totalReceived = "total_received"
        case unreadCount = "unread_count"
        case starredCount = "starred_count"
        case needsReplyCount = "needs_reply_count"
        case readRatePct = "read_rate_pct"
        case avgPerDay = "avg_per_day"
        case peakHourUtc = "peak_hour_utc"
    }

    public var formattedReadRate: String {
        InboxInsightsReport.formatPercent(readRatePct)
    }

    public var formattedAvgPerDay: String {
        InboxInsightsReport.formatDecimal(avgPerDay)
    }

    public func formattedPeakHourLocal(timeZone: TimeZone = .current) -> String? {
        guard let utcHour = peakHourUtc, (0..<24).contains(utcHour) else { return nil }
        let localHour = InboxInsightsReport.localHour(fromUtcHour: utcHour, timeZone: timeZone)
        return String(format: "%02d:00", localHour)
    }
}

/// Daily arrival and unread counts for a single UTC calendar day (`YYYY-MM-DD`).
public struct DailyVolumePoint: Codable, Equatable, Identifiable, Sendable {
    public var id: String { dayKey }
    public let dayKey: String
    public let received: Int
    public let unread: Int

    public init(dayKey: String, received: Int, unread: Int) {
        self.dayKey = dayKey
        self.received = received
        self.unread = unread
    }

    enum CodingKeys: String, CodingKey {
        case dayKey = "day_key"
        case received
        case unread
    }

    /// Compact `MM-DD` label derived from `YYYY-MM-DD`.
    public var shortDateLabel: String {
        let parts = dayKey.split(separator: "-")
        guard parts.count == 3 else { return dayKey }
        return "\(parts[1])-\(parts[2])"
    }
}

/// Message volume and share percentage for a mail category.
public struct CategoryBreakdownItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String { category }
    public let category: String
    public let count: Int
    public let sharePct: Double

    public init(category: String, count: Int, sharePct: Double) {
        self.category = category
        self.count = count
        self.sharePct = sharePct
    }

    enum CodingKeys: String, CodingKey {
        case category
        case count
        case sharePct = "share_pct"
    }

    public var formattedSharePct: String {
        InboxInsightsReport.formatPercent(sharePct)
    }

    public func localizedName(localeCode: String) -> String {
        switch category.lowercased() {
        case "primary":
            return InboxInsightsL10n.string("insights.category.primary", localeCode: localeCode)
        case "updates":
            return InboxInsightsL10n.string("insights.category.updates", localeCode: localeCode)
        case "newsletters":
            return InboxInsightsL10n.string("insights.category.newsletters", localeCode: localeCode)
        case "promotions":
            return InboxInsightsL10n.string("insights.category.promotions", localeCode: localeCode)
        default:
            return category.capitalized
        }
    }
}

/// Hourly arrival count for a single hour bucket (`0..23`).
public struct HourlyBucket: Codable, Equatable, Identifiable, Sendable {
    public var id: Int { hour }
    public let hour: Int
    public let count: Int

    public init(hour: Int, count: Int) {
        self.hour = hour
        self.count = count
    }
}

/// Ranked sender activity and read-rate summary.
public struct TopSenderInsight: Codable, Equatable, Identifiable, Sendable {
    public var id: String { senderAddr }
    public let senderAddr: String
    public let senderName: String?
    public let totalCount: Int
    public let unreadCount: Int
    public let readRatePct: Double

    public init(
        senderAddr: String,
        senderName: String?,
        totalCount: Int,
        unreadCount: Int,
        readRatePct: Double
    ) {
        self.senderAddr = senderAddr
        self.senderName = senderName
        self.totalCount = totalCount
        self.unreadCount = unreadCount
        self.readRatePct = readRatePct
    }

    enum CodingKeys: String, CodingKey {
        case senderAddr = "sender_addr"
        case senderName = "sender_name"
        case totalCount = "total_count"
        case unreadCount = "unread_count"
        case readRatePct = "read_rate_pct"
    }

    public var displayTitle: String {
        if let name = senderName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            return name
        }
        return senderAddr
    }

    public var formattedReadRate: String {
        InboxInsightsReport.formatPercent(readRatePct)
    }

    public var searchFilterQuery: String {
        "from:\(senderAddr)"
    }
}

/// Complete local SQLite inbox activity and triage insights report.
public struct InboxInsightsReport: Codable, Equatable, Sendable {
    public let generatedAtTs: Int64
    public let accountId: String?
    public let overview: InboxInsightsOverview
    public let dailyVolume: [DailyVolumePoint]
    public let categories: [CategoryBreakdownItem]
    public let hourlyDistribution: [HourlyBucket]
    public let topSenders: [TopSenderInsight]

    public init(
        generatedAtTs: Int64,
        accountId: String?,
        overview: InboxInsightsOverview,
        dailyVolume: [DailyVolumePoint],
        categories: [CategoryBreakdownItem],
        hourlyDistribution: [HourlyBucket],
        topSenders: [TopSenderInsight]
    ) {
        self.generatedAtTs = generatedAtTs
        self.accountId = accountId
        self.overview = overview
        self.dailyVolume = dailyVolume
        self.categories = categories
        self.hourlyDistribution = hourlyDistribution
        self.topSenders = topSenders
    }

    enum CodingKeys: String, CodingKey {
        case generatedAtTs = "generated_at_ts"
        case accountId = "account_id"
        case overview
        case dailyVolume = "daily_volume"
        case categories
        case hourlyDistribution = "hourly_distribution"
        case topSenders = "top_senders"
    }

    public var isEmpty: Bool {
        overview.totalReceived == 0
    }

    public var maxDailyReceived: Int {
        dailyVolume.map(\.received).max() ?? 0
    }

    public var maxHourlyCount: Int {
        hourlyDistribution.map(\.count).max() ?? 0
    }

    /// Formats a percentage value cleanly (e.g., `85%` or `84.5%`), clamping to `0...100`.
    public static func formatPercent(_ value: Double) -> String {
        let clamped = min(max(value, 0.0), 100.0)
        let rounded = (clamped * 10.0).rounded() / 10.0
        if rounded.truncatingRemainder(dividingBy: 1.0) == 0 {
            return "\(Int(rounded))%"
        }
        return String(format: "%.1f%%", rounded)
    }

    /// Formats a non-negative decimal rate (e.g., `12.4` or `0`).
    public static func formatDecimal(_ value: Double) -> String {
        let clamped = max(value, 0.0)
        let rounded = (clamped * 10.0).rounded() / 10.0
        if rounded.truncatingRemainder(dividingBy: 1.0) == 0 {
            return "\(Int(rounded))"
        }
        return String(format: "%.1f", rounded)
    }

    /// Converts a UTC hour (`0..23`) into the corresponding local hour (`0..23`).
    public static func localHour(fromUtcHour utcHour: Int, timeZone: TimeZone = .current) -> Int {
        let offsetHours = Int((Double(timeZone.secondsFromGMT()) / 3600.0).rounded())
        let shifted = (utcHour + offsetHours) % 24
        return shifted >= 0 ? shifted : shifted + 24
    }

    /// Maps the 24 UTC hourly buckets into local-time 0..23 buckets for display.
    public func localHourlyDistribution(timeZone: TimeZone = .current) -> [HourlyBucket] {
        var counts = Array(repeating: 0, count: 24)
        for bucket in hourlyDistribution where (0..<24).contains(bucket.hour) {
            let local = Self.localHour(fromUtcHour: bucket.hour, timeZone: timeZone)
            counts[local] += bucket.count
        }
        return (0..<24).map { HourlyBucket(hour: $0, count: counts[$0]) }
    }
}
