import Foundation
import PlumeModels

/// Reply-tracking status bucket for a message in the Sent smart view.
public enum SentReplyStatus: String, Codable, Sendable, CaseIterable, Hashable {
    case awaitingOverdue
    case awaitingRecent
    case tracking
    case replied
}

/// Filter pills for the Sent Reply Radar triage bar.
public enum SentReplyRadarFilter: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case all
    case awaiting
    case tracking
    case replied

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .all: "paperplane"
        case .awaiting: "clock.badge.exclamationmark"
        case .tracking: "bell.badge"
        case .replied: "arrowshape.turn.up.left.2"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .all: SentReplyRadarL10n.string("sent.radar.filter.all", localeCode: localeCode)
        case .awaiting: SentReplyRadarL10n.string("sent.radar.filter.awaiting", localeCode: localeCode)
        case .tracking: SentReplyRadarL10n.string("sent.radar.filter.tracking", localeCode: localeCode)
        case .replied: SentReplyRadarL10n.string("sent.radar.filter.replied", localeCode: localeCode)
        }
    }
}

/// Sort modes for the Sent Reply Radar triage bar.
public enum SentReplyRadarSort: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case oldestUnanswered
    case newestSent

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .oldestUnanswered:
            SentReplyRadarL10n.string("sent.radar.sort.oldest_unanswered", localeCode: localeCode)
        case .newestSent:
            SentReplyRadarL10n.string("sent.radar.sort.newest_sent", localeCode: localeCode)
        }
    }
}

/// Aggregated reply-status counts across Sent messages.
public struct SentReplyRadarSummary: Equatable, Sendable {
    public let all: Int
    public let awaiting: Int
    public let overdue: Int
    public let tracking: Int
    public let replied: Int

    public init(all: Int, awaiting: Int, overdue: Int, tracking: Int, replied: Int) {
        self.all = all
        self.awaiting = awaiting
        self.overdue = overdue
        self.tracking = tracking
        self.replied = replied
    }

    public static let zero = SentReplyRadarSummary(
        all: 0,
        awaiting: 0,
        overdue: 0,
        tracking: 0,
        replied: 0
    )

    public func count(for filter: SentReplyRadarFilter) -> Int {
        switch filter {
        case .all: all
        case .awaiting: awaiting
        case .tracking: tracking
        case .replied: replied
        }
    }
}

/// Pre-filled polite follow-up nudge draft for an unanswered sent message.
public struct SentNudgeDraft: Equatable, Sendable {
    public let subject: String
    public let body: String
    public let recipientAddress: String
    public let recipientDisplayName: String
    public let inReplyTo: String?

    public init(
        subject: String,
        body: String,
        recipientAddress: String,
        recipientDisplayName: String,
        inReplyTo: String?
    ) {
        self.subject = subject
        self.body = body
        self.recipientAddress = recipientAddress
        self.recipientDisplayName = recipientDisplayName
        self.inReplyTo = inReplyTo
    }
}

/// Pure, deterministic engine for Sent mail reply-status classification,
/// filtering/sorting, relative wait badges, and bilingual nudge draft generation.
public enum SentReplyRadarEngine {
    public static let defaultOverdueThresholdHours: Int = 48

    /// Classifies a sent message into `.replied`, `.tracking`, `.awaitingOverdue`, or `.awaitingRecent`.
    public static func classify(
        _ message: MessageSummary,
        threadCount: Int = 1,
        now: Date = Date(),
        overdueThresholdHours: Int = defaultOverdueThresholdHours
    ) -> SentReplyStatus {
        if threadCount > 1 {
            return .replied
        }
        if message.followUpAtTs != nil {
            return .tracking
        }
        let nowTs = Int64(now.timeIntervalSince1970)
        let elapsedSeconds = max(0, nowTs - message.dateTs)
        let thresholdSeconds = Int64(max(1, overdueThresholdHours)) * 3_600
        if elapsedSeconds > thresholdSeconds {
            return .awaitingOverdue
        }
        return .awaitingRecent
    }

    /// Resolves the thread count for `message` using either `message.id` or `message.threadId`.
    public static func resolvedThreadCount(
        for message: MessageSummary,
        threadCounts: [String: Int]
    ) -> Int {
        threadCounts[message.id] ?? threadCounts[message.threadId] ?? 1
    }

    /// Aggregates reply-status counts across sent messages.
    public static func summarize(
        _ messages: [MessageSummary],
        threadCounts: [String: Int] = [:],
        now: Date = Date(),
        overdueThresholdHours: Int = defaultOverdueThresholdHours
    ) -> SentReplyRadarSummary {
        var awaiting = 0
        var overdue = 0
        var tracking = 0
        var replied = 0

        for msg in messages {
            let count = resolvedThreadCount(for: msg, threadCounts: threadCounts)
            switch classify(
                msg,
                threadCount: count,
                now: now,
                overdueThresholdHours: overdueThresholdHours
            ) {
            case .awaitingOverdue:
                awaiting += 1
                overdue += 1
            case .awaitingRecent:
                awaiting += 1
            case .tracking:
                tracking += 1
            case .replied:
                replied += 1
            }
        }

        return SentReplyRadarSummary(
            all: messages.count,
            awaiting: awaiting,
            overdue: overdue,
            tracking: tracking,
            replied: replied
        )
    }

    /// Filters sent messages by status bucket and sorts deterministically.
    public static func filterAndSort(
        _ messages: [MessageSummary],
        filter: SentReplyRadarFilter,
        sort: SentReplyRadarSort,
        threadCounts: [String: Int] = [:],
        now: Date = Date(),
        overdueThresholdHours: Int = defaultOverdueThresholdHours
    ) -> [MessageSummary] {
        let classified: [(msg: MessageSummary, status: SentReplyStatus)] = messages.compactMap { msg in
            let count = resolvedThreadCount(for: msg, threadCounts: threadCounts)
            let status = classify(
                msg,
                threadCount: count,
                now: now,
                overdueThresholdHours: overdueThresholdHours
            )
            let matches: Bool = switch filter {
            case .all:
                true
            case .awaiting:
                status == .awaitingOverdue || status == .awaitingRecent
            case .tracking:
                status == .tracking
            case .replied:
                status == .replied
            }
            return matches ? (msg, status) : nil
        }

        return classified.sorted { lhs, rhs in
            switch sort {
            case .oldestUnanswered:
                let lhsRank = statusRank(lhs.status)
                let rhsRank = statusRank(rhs.status)
                if lhsRank != rhsRank { return lhsRank < rhsRank }

                switch lhs.status {
                case .awaitingOverdue, .awaitingRecent:
                    if lhs.msg.dateTs != rhs.msg.dateTs { return lhs.msg.dateTs < rhs.msg.dateTs }
                case .tracking:
                    let lhsFollow = lhs.msg.followUpAtTs ?? Int64.max
                    let rhsFollow = rhs.msg.followUpAtTs ?? Int64.max
                    if lhsFollow != rhsFollow { return lhsFollow < rhsFollow }
                    if lhs.msg.dateTs != rhs.msg.dateTs { return lhs.msg.dateTs < rhs.msg.dateTs }
                case .replied:
                    if lhs.msg.dateTs != rhs.msg.dateTs { return lhs.msg.dateTs > rhs.msg.dateTs }
                }
                return lhs.msg.id < rhs.msg.id

            case .newestSent:
                if lhs.msg.dateTs != rhs.msg.dateTs { return lhs.msg.dateTs > rhs.msg.dateTs }
                return lhs.msg.id < rhs.msg.id
            }
        }
        .map(\.msg)
    }

    /// Formats a localized status badge label (e.g. `Awaiting · 3d`, `Tracked`, `Replied`).
    public static func statusBadgeLabel(
        for message: MessageSummary,
        threadCount: Int = 1,
        now: Date = Date(),
        overdueThresholdHours: Int = defaultOverdueThresholdHours,
        localeCode: String
    ) -> String {
        let status = classify(
            message,
            threadCount: threadCount,
            now: now,
            overdueThresholdHours: overdueThresholdHours
        )
        switch status {
        case .replied:
            return SentReplyRadarL10n.string("sent.radar.status.replied", localeCode: localeCode)
        case .tracking:
            return SentReplyRadarL10n.string("sent.radar.status.tracked", localeCode: localeCode)
        case .awaitingOverdue, .awaitingRecent:
            let nowTs = Int64(now.timeIntervalSince1970)
            let elapsed = max(0, nowTs - message.dateTs)
            if elapsed >= 86_400 {
                return SentReplyRadarL10n.format(
                    "sent.radar.status.awaiting_days",
                    localeCode: localeCode,
                    elapsed / 86_400
                )
            }
            if elapsed >= 3_600 {
                return SentReplyRadarL10n.format(
                    "sent.radar.status.awaiting_hours",
                    localeCode: localeCode,
                    elapsed / 3_600
                )
            }
            return SentReplyRadarL10n.string("sent.radar.status.awaiting_recent", localeCode: localeCode)
        }
    }

    /// Generates a zero-token bilingual polite follow-up nudge draft ready for Compose.
    public static func buildNudgeDraft(
        for message: MessageSummary,
        localeCode: String,
        now: Date = Date(),
        ownAddresses: Set<String> = []
    ) -> SentNudgeDraft {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let recipient = resolveRecipient(for: message, ownAddresses: ownAddresses)
        let greetingName = extractGreetingName(from: recipient)
        let cleanSubject = stripReplyPrefix(message.subject)
        let displaySubject = cleanSubject.isEmpty
            ? SentReplyRadarL10n.string("sent.radar.subject.fallback", localeCode: localeCode)
            : cleanSubject
        let replySubject = "Re: \(displaySubject)"
        let waitPhrase = elapsedWaitPhrase(from: message.dateTs, now: now, isZh: isZh)

        let body: String
        if isZh {
            body = """
            \(greetingName) 你好：

            打扰了，\(waitPhrase)发送的「\(displaySubject)」想礼貌确认一下进展。如果方便的话，期待你的回复；如需我补充任何细节，请随时告诉我。

            谢谢！
            """
        } else {
            body = """
            Hi \(greetingName),

            I hope you're doing well. I wanted to follow up on "\(displaySubject)" that I sent \(waitPhrase) and check if you had a chance to review it. Please let me know if you need anything else from my side.

            Best regards,
            """
        }

        return SentNudgeDraft(
            subject: replySubject,
            body: body,
            recipientAddress: recipient.address,
            recipientDisplayName: recipient.displayLabel,
            inReplyTo: message.messageIdHeader
        )
    }

    // MARK: - Private Helpers

    private static func statusRank(_ status: SentReplyStatus) -> Int {
        switch status {
        case .awaitingOverdue: 0
        case .awaitingRecent: 1
        case .tracking: 2
        case .replied: 3
        }
    }

    /// Probes thread lengths for sent messages while deduplicating by `threadId`
    /// and capping concurrent RPCs to `maxConcurrency`.
    public static func probeThreadCounts(
        for messages: [MessageSummary],
        maxConcurrency: Int = 6,
        fetchThreadCount: @Sendable @escaping (String) async -> Int
    ) async -> [String: Int] {
        guard !messages.isEmpty else { return [:] }

        struct ProbeTarget: Sendable {
            let probeMessageId: String
            let threadId: String
            let messageIds: [String]
        }

        var targets: [ProbeTarget] = []
        var indexByThreadId: [String: Int] = [:]

        for msg in messages {
            let trimmedThreadId = msg.threadId.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedThreadId.isEmpty, let existingIndex = indexByThreadId[trimmedThreadId] {
                let existing = targets[existingIndex]
                targets[existingIndex] = ProbeTarget(
                    probeMessageId: existing.probeMessageId,
                    threadId: existing.threadId,
                    messageIds: existing.messageIds + [msg.id]
                )
            } else {
                if !trimmedThreadId.isEmpty {
                    indexByThreadId[trimmedThreadId] = targets.count
                }
                targets.append(ProbeTarget(
                    probeMessageId: msg.id,
                    threadId: trimmedThreadId,
                    messageIds: [msg.id]
                ))
            }
        }

        let concurrencyLimit = max(1, min(maxConcurrency, targets.count))
        var counts: [String: Int] = [:]

        await withTaskGroup(of: (ProbeTarget, Int).self) { group in
            var nextIndex = 0

            while nextIndex < concurrencyLimit && !Task.isCancelled {
                let target = targets[nextIndex]
                nextIndex += 1
                group.addTask {
                    let rawCount = await fetchThreadCount(target.probeMessageId)
                    return (target, max(1, rawCount))
                }
            }

            while let (target, count) = await group.next() {
                for messageId in target.messageIds {
                    counts[messageId] = max(counts[messageId] ?? 1, count)
                }
                if !target.threadId.isEmpty {
                    counts[target.threadId] = max(counts[target.threadId] ?? 1, count)
                }
                if nextIndex < targets.count && !Task.isCancelled {
                    let nextTarget = targets[nextIndex]
                    nextIndex += 1
                    group.addTask {
                        let rawCount = await fetchThreadCount(nextTarget.probeMessageId)
                        return (nextTarget, max(1, rawCount))
                    }
                }
            }
        }

        return counts
    }

    private static func resolveRecipient(
        for message: MessageSummary,
        ownAddresses: Set<String>
    ) -> EmailAddress {
        let normalizedOwn = Set(
            ownAddresses.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        )
        if !message.to.isEmpty {
            if let external = message.to.first(where: {
                !normalizedOwn.contains($0.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
            }) {
                return external
            }
            return message.to[0]
        }
        return message.from
    }

    private static func extractGreetingName(from address: EmailAddress) -> String {
        if let rawName = address.name?.trimmingCharacters(in: .whitespacesAndNewlines), !rawName.isEmpty {
            let cleaned = rawName.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            if let firstToken = cleaned.split(whereSeparator: { $0.isWhitespace }).first,
               cleaned.unicodeScalars.allSatisfy({ $0.isASCII }) {
                return String(firstToken)
            }
            return cleaned
        }
        let localPart = address.address.split(separator: "@", maxSplits: 1).first.map(String.init) ?? address.address
        let firstSegment = localPart.split(whereSeparator: { $0 == "." || $0 == "_" || $0 == "-" }).first.map(String.init) ?? localPart
        guard let firstChar = firstSegment.first else { return localPart }
        return String(firstChar).uppercased() + firstSegment.dropFirst()
    }

    private static func stripReplyPrefix(_ subject: String) -> String {
        var current = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        while true {
            let lower = current.lowercased()
            if lower.hasPrefix("re:") || lower.hasPrefix("re：") {
                current = String(current.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                break
            }
        }
        return current
    }

    private static func elapsedWaitPhrase(from dateTs: Int64, now: Date, isZh: Bool) -> String {
        let nowTs = Int64(now.timeIntervalSince1970)
        let elapsedSeconds = max(0, nowTs - dateTs)
        let days = elapsedSeconds / 86_400
        if days >= 2 {
            return isZh ? "\(days) 天前" : "\(days) days ago"
        }
        if days == 1 {
            return isZh ? "昨天" : "yesterday"
        }
        return isZh ? "此前" : "earlier"
    }
}
