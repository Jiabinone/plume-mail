import Foundation
import PlumeModels

/// Aggregated sender breakdown for a multi-message selection.
public struct MultiSelectSenderGroup: Sendable, Equatable, Hashable, Identifiable {
    public let normalizedAddress: String
    public let displayName: String
    public let address: String
    public let count: Int
    public let unreadCount: Int

    public var id: String { normalizedAddress }

    public init(
        normalizedAddress: String,
        displayName: String,
        address: String,
        count: Int,
        unreadCount: Int
    ) {
        self.normalizedAddress = normalizedAddress
        self.displayName = displayName
        self.address = address
        self.count = count
        self.unreadCount = unreadCount
    }
}

/// Summary metrics and top-sender breakdown computed from selected messages.
public struct MultiSelectBatchSummary: Sendable, Equatable {
    public let totalCount: Int
    public let unreadCount: Int
    public let starredCount: Int
    public let attachmentCount: Int
    public let earliestDateTs: Int64?
    public let latestDateTs: Int64?
    public let distinctAccountCount: Int
    public let topSenders: [MultiSelectSenderGroup]

    public init(
        totalCount: Int,
        unreadCount: Int,
        starredCount: Int,
        attachmentCount: Int,
        earliestDateTs: Int64?,
        latestDateTs: Int64?,
        distinctAccountCount: Int,
        topSenders: [MultiSelectSenderGroup]
    ) {
        self.totalCount = totalCount
        self.unreadCount = unreadCount
        self.starredCount = starredCount
        self.attachmentCount = attachmentCount
        self.earliestDateTs = earliestDateTs
        self.latestDateTs = latestDateTs
        self.distinctAccountCount = distinctAccountCount
        self.topSenders = topSenders
    }

    public static let empty = MultiSelectBatchSummary(
        totalCount: 0,
        unreadCount: 0,
        starredCount: 0,
        attachmentCount: 0,
        earliestDateTs: nil,
        latestDateTs: nil,
        distinctAccountCount: 0,
        topSenders: []
    )
}

/// Built-in snooze presets offered by the Multi-Selection Batch Workbench.
public enum MultiSelectSnoozePreset: String, CaseIterable, Identifiable, Sendable, Hashable {
    case laterToday = "later_today"
    case tomorrowMorning = "tomorrow_morning"
    case nextMonday = "next_monday"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .laterToday: "clock"
        case .tomorrowMorning: "sunrise"
        case .nextMonday: "calendar"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .laterToday:
            MultiSelectBatchL10n.string("batch.workbench.snooze.later_today", localeCode: localeCode)
        case .tomorrowMorning:
            MultiSelectBatchL10n.string("batch.workbench.snooze.tomorrow_morning", localeCode: localeCode)
        case .nextMonday:
            MultiSelectBatchL10n.string("batch.workbench.snooze.next_monday", localeCode: localeCode)
        }
    }
}

/// Pure, deterministic analytics, selection-refinement, snooze-date, and Markdown digest
/// engine backing `MultiSelectBatchWorkbenchView`.
public enum MultiSelectBatchEngine {
    /// Computes aggregate counts, timestamp span, account diversity, and sorted top senders.
    public static func summarize(
        _ messages: [MessageSummary],
        maxTopSenders: Int = 8
    ) -> MultiSelectBatchSummary {
        guard !messages.isEmpty else { return .empty }

        var unreadCount = 0
        var starredCount = 0
        var attachmentCount = 0
        var earliestTs = messages[0].dateTs
        var latestTs = messages[0].dateTs
        var accountIds: Set<String> = []

        struct SenderBucket {
            var displayName: String
            var hasExplicitName: Bool
            var address: String
            var count: Int
            var unreadCount: Int
        }
        var senderBuckets: [String: SenderBucket] = [:]

        for msg in messages {
            if !msg.isRead { unreadCount += 1 }
            if msg.isStarred { starredCount += 1 }
            if msg.hasAttachments { attachmentCount += 1 }
            if msg.dateTs < earliestTs { earliestTs = msg.dateTs }
            if msg.dateTs > latestTs { latestTs = msg.dateTs }
            accountIds.insert(msg.accountId)

            let trimmedAddr = msg.from.address.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalized = trimmedAddr.lowercased()
            let trimmedName = msg.from.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let hasExplicitName = !trimmedName.isEmpty
            let candidateDisplay = hasExplicitName ? trimmedName : trimmedAddr

            if var existing = senderBuckets[normalized] {
                existing.count += 1
                if !msg.isRead { existing.unreadCount += 1 }
                if !existing.hasExplicitName && hasExplicitName {
                    existing.displayName = candidateDisplay
                    existing.hasExplicitName = true
                }
                if existing.address.isEmpty && !trimmedAddr.isEmpty {
                    existing.address = trimmedAddr
                }
                senderBuckets[normalized] = existing
            } else {
                senderBuckets[normalized] = SenderBucket(
                    displayName: candidateDisplay,
                    hasExplicitName: hasExplicitName,
                    address: trimmedAddr,
                    count: 1,
                    unreadCount: msg.isRead ? 0 : 1
                )
            }
        }

        let sortedSenders = senderBuckets.map { key, bucket in
            MultiSelectSenderGroup(
                normalizedAddress: key,
                displayName: bucket.displayName.isEmpty ? key : bucket.displayName,
                address: bucket.address,
                count: bucket.count,
                unreadCount: bucket.unreadCount
            )
        }
        .sorted { lhs, rhs in
            if lhs.count != rhs.count {
                return lhs.count > rhs.count
            }
            let nameOrder = lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName)
            if nameOrder != .orderedSame {
                return nameOrder == .orderedAscending
            }
            return lhs.normalizedAddress < rhs.normalizedAddress
        }

        let cappedLimit = max(0, maxTopSenders)
        let topSenders = Array(sortedSenders.prefix(cappedLimit))

        return MultiSelectBatchSummary(
            totalCount: messages.count,
            unreadCount: unreadCount,
            starredCount: starredCount,
            attachmentCount: attachmentCount,
            earliestDateTs: earliestTs,
            latestDateTs: latestTs,
            distinctAccountCount: accountIds.count,
            topSenders: topSenders
        )
    }

    /// Returns only messages sent by the given email address (case-insensitive, trimmed).
    public static func filteringBySender(
        _ address: String,
        in messages: [MessageSummary]
    ) -> [MessageSummary] {
        let target = normalizeAddress(address)
        return messages.filter { normalizeAddress($0.from.address) == target }
    }

    /// Returns messages excluding those sent by the given email address (case-insensitive, trimmed).
    public static func excludingSender(
        _ address: String,
        in messages: [MessageSummary]
    ) -> [MessageSummary] {
        let target = normalizeAddress(address)
        return messages.filter { normalizeAddress($0.from.address) != target }
    }

    /// Returns only unread messages in the selection.
    public static func filteringUnread(in messages: [MessageSummary]) -> [MessageSummary] {
        messages.filter { !$0.isRead }
    }

    /// Returns only starred messages in the selection.
    public static func filteringStarred(in messages: [MessageSummary]) -> [MessageSummary] {
        messages.filter(\.isStarred)
    }

    /// Computes a deterministic wake-up `Date` for the requested snooze preset.
    /// - `.laterToday`: adds 3 hours and rounds to the nearest top of the hour.
    /// - `.tomorrowMorning`: next calendar day at 09:00.
    /// - `.nextMonday`: upcoming Monday at 09:00 (advancing 7 days if today is Monday).
    public static func snoozeDate(
        for preset: MultiSelectSnoozePreset,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Date {
        switch preset {
        case .laterToday:
            let shifted = calendar.date(byAdding: .hour, value: 3, to: now)
                ?? now.addingTimeInterval(3 * 3600)
            let minute = calendar.component(.minute, from: shifted)
            var hourComps = calendar.dateComponents([.year, .month, .day, .hour], from: shifted)
            hourComps.minute = 0
            hourComps.second = 0
            let floored = calendar.date(from: hourComps) ?? shifted
            if minute >= 30 {
                return calendar.date(byAdding: .hour, value: 1, to: floored)
                    ?? floored.addingTimeInterval(3600)
            }
            return floored

        case .tomorrowMorning:
            let startOfToday = calendar.startOfDay(for: now)
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday)
                ?? startOfToday.addingTimeInterval(86_400)
            return dateOnDay(tomorrow, hour: 9, minute: 0, calendar: calendar)

        case .nextMonday:
            let startOfToday = calendar.startOfDay(for: now)
            let weekday = calendar.component(.weekday, from: startOfToday) // 1 = Sun ... 7 = Sat
            let rawDelta = (2 - weekday + 7) % 7
            let daysUntilNextMonday = rawDelta == 0 ? 7 : rawDelta
            let nextMonday = calendar.date(byAdding: .day, value: daysUntilNextMonday, to: startOfToday)
                ?? startOfToday.addingTimeInterval(TimeInterval(daysUntilNextMonday * 86_400))
            return dateOnDay(nextMonday, hour: 9, minute: 0, calendar: calendar)
        }
    }

    /// Generates a structured, copy-ready Markdown digest with `plume://message/<id>` deep links.
    public static func buildMarkdownDigest(
        messages: [MessageSummary],
        localeCode: String = "en",
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        guard !messages.isEmpty else {
            return MultiSelectBatchL10n.string("batch.workbench.md.empty", localeCode: localeCode)
        }

        let summary = summarize(messages)
        let locale = Locale(identifier: localeCode)
        let dateFormatter = DateFormatter()
        dateFormatter.locale = locale
        dateFormatter.timeZone = calendar.timeZone
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .short

        let heading = MultiSelectBatchL10n.format(
            "batch.workbench.md.heading",
            localeCode: localeCode,
            Int64(summary.totalCount)
        )
        let exportedAt = MultiSelectBatchL10n.format(
            "batch.workbench.md.exported_at",
            localeCode: localeCode,
            dateFormatter.string(from: now)
        )
        let statsLine = MultiSelectBatchL10n.format(
            "batch.workbench.md.summary_line",
            localeCode: localeCode,
            Int64(summary.unreadCount),
            Int64(summary.starredCount),
            Int64(summary.attachmentCount)
        )
        let noSubject = MultiSelectBatchL10n.string("batch.workbench.preview.no_subject", localeCode: localeCode)
        let openLinkLabel = MultiSelectBatchL10n.string("batch.workbench.md.open_link", localeCode: localeCode)

        var lines: [String] = [
            heading,
            "",
            exportedAt,
            statsLine,
            "",
        ]

        for msg in messages {
            let sender = sanitizeSingleLine(msg.from.displayLabel)
            let rawSubject = sanitizeSingleLine(msg.subject)
            let subject = rawSubject.isEmpty ? noSubject : rawSubject
            let msgDate = Date(timeIntervalSince1970: TimeInterval(msg.dateTs))
            let formattedDate = dateFormatter.string(from: msgDate)
            let deepLink = PlumeDeepLinkBuilder.messageURLString(id: msg.id)

            lines.append("- **\(sender)** · \(subject) (\(formattedDate)) — [\(openLinkLabel)](\(deepLink))")

            let cleanSnippet = sanitizeSingleLine(msg.snippet)
            if !cleanSnippet.isEmpty {
                lines.append("  > \(cleanSnippet)")
            }
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Helpers

    private static func normalizeAddress(_ address: String) -> String {
        address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func dateOnDay(
        _ day: Date,
        hour: Int,
        minute: Int,
        calendar: Calendar
    ) -> Date {
        var comps = calendar.dateComponents([.year, .month, .day], from: day)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return calendar.date(from: comps) ?? day
    }

    private static func sanitizeSingleLine(_ text: String) -> String {
        text
            .components(separatedBy: .newlines)
            .joined(separator: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }
}
