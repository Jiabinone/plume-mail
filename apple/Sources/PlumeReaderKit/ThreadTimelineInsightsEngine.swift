import Foundation
import PlumeModels

public enum ThreadTimelineFilterMode: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case all
    case unread
    case withAttachments

    public var id: String { rawValue }
}

public struct ThreadTimelineFilterState: Sendable, Equatable, Hashable {
    public var mode: ThreadTimelineFilterMode
    public var participantAddress: String?
    public var query: String

    public static let `default` = ThreadTimelineFilterState()

    public init(
        mode: ThreadTimelineFilterMode = .all,
        participantAddress: String? = nil,
        query: String = ""
    ) {
        self.mode = mode
        let trimmedParticipant = participantAddress?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.participantAddress = (trimmedParticipant?.isEmpty == false) ? trimmedParticipant : nil
        self.query = query
    }

    public var normalizedParticipantAddress: String? {
        guard let participantAddress else { return nil }
        let norm = SenderPreference.normalizedAddress(participantAddress)
        return norm.isEmpty ? nil : norm
    }

    public var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var isActive: Bool {
        mode != .all || normalizedParticipantAddress != nil || !trimmedQuery.isEmpty
    }

    public mutating func reset() {
        self = .default
    }
}

public struct ThreadParticipantSummary: Sendable, Equatable, Identifiable, Hashable {
    public var id: String { normalizedEmail }
    public let normalizedEmail: String
    public let displayName: String
    public let messageCount: Int
    public let unreadCount: Int
    public let latestDateTs: Int64
    public let isVip: Bool

    public init(
        normalizedEmail: String,
        displayName: String,
        messageCount: Int,
        unreadCount: Int,
        latestDateTs: Int64,
        isVip: Bool
    ) {
        self.normalizedEmail = normalizedEmail
        self.displayName = displayName
        self.messageCount = messageCount
        self.unreadCount = unreadCount
        self.latestDateTs = latestDateTs
        self.isVip = isVip
    }
}

public struct ThreadSnapshotMetrics: Sendable, Equatable {
    public let totalCount: Int
    public let unreadCount: Int
    public let attachmentMessageCount: Int
    public let participants: [ThreadParticipantSummary]
    public let earliestDateTs: Int64?
    public let latestDateTs: Int64?

    public var spanDurationSeconds: Int64 {
        guard let earliestDateTs, let latestDateTs, latestDateTs > earliestDateTs else {
            return 0
        }
        return latestDateTs - earliestDateTs
    }

    public init(
        totalCount: Int,
        unreadCount: Int,
        attachmentMessageCount: Int,
        participants: [ThreadParticipantSummary],
        earliestDateTs: Int64?,
        latestDateTs: Int64?
    ) {
        self.totalCount = totalCount
        self.unreadCount = unreadCount
        self.attachmentMessageCount = attachmentMessageCount
        self.participants = participants
        self.earliestDateTs = earliestDateTs
        self.latestDateTs = latestDateTs
    }
}

public enum ThreadTimelineInsightsEngine: Sendable {
    public static func metrics(
        for messages: [MessageSummary],
        vipAddresses: Set<String> = []
    ) -> ThreadSnapshotMetrics {
        let ordered = ThreadTimelineHelper.orderedChronologically(messages)
        guard !ordered.isEmpty else {
            return ThreadSnapshotMetrics(
                totalCount: 0,
                unreadCount: 0,
                attachmentMessageCount: 0,
                participants: [],
                earliestDateTs: nil,
                latestDateTs: nil
            )
        }

        let normalizedVips = Set(vipAddresses.map { SenderPreference.normalizedAddress($0) })
        var unreadCount = 0
        var attachmentMessageCount = 0

        struct Bucket {
            var displayName: String
            var messageCount: Int
            var unreadCount: Int
            var latestDateTs: Int64
            var isVip: Bool
        }

        var buckets: [String: Bucket] = [:]

        for msg in ordered {
            if !msg.isRead {
                unreadCount += 1
            }
            if msg.hasAttachments {
                attachmentMessageCount += 1
            }

            let normEmail = normalizedParticipantKey(for: msg.from)
            let trimmedName = msg.from.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let candidateName = trimmedName.isEmpty ? msg.from.displayLabel : trimmedName
            let msgVip = msg.isVip || normalizedVips.contains(normEmail)

            if var existing = buckets[normEmail] {
                existing.messageCount += 1
                if !msg.isRead {
                    existing.unreadCount += 1
                }
                if msg.dateTs >= existing.latestDateTs {
                    existing.latestDateTs = msg.dateTs
                    if !trimmedName.isEmpty {
                        existing.displayName = trimmedName
                    }
                } else if existing.displayName == normEmail, !trimmedName.isEmpty {
                    existing.displayName = trimmedName
                }
                existing.isVip = existing.isVip || msgVip
                buckets[normEmail] = existing
            } else {
                buckets[normEmail] = Bucket(
                    displayName: candidateName,
                    messageCount: 1,
                    unreadCount: msg.isRead ? 0 : 1,
                    latestDateTs: msg.dateTs,
                    isVip: msgVip
                )
            }
        }

        let participants = buckets.map { key, bucket in
            ThreadParticipantSummary(
                normalizedEmail: key,
                displayName: bucket.displayName,
                messageCount: bucket.messageCount,
                unreadCount: bucket.unreadCount,
                latestDateTs: bucket.latestDateTs,
                isVip: bucket.isVip
            )
        }
        .sorted { lhs, rhs in
            if lhs.messageCount != rhs.messageCount {
                return lhs.messageCount > rhs.messageCount
            }
            if lhs.latestDateTs != rhs.latestDateTs {
                return lhs.latestDateTs > rhs.latestDateTs
            }
            return lhs.normalizedEmail < rhs.normalizedEmail
        }

        return ThreadSnapshotMetrics(
            totalCount: ordered.count,
            unreadCount: unreadCount,
            attachmentMessageCount: attachmentMessageCount,
            participants: participants,
            earliestDateTs: ordered.first?.dateTs,
            latestDateTs: ordered.last?.dateTs
        )
    }

    private static func normalizedParticipantKey(for address: EmailAddress) -> String {
        let norm = SenderPreference.normalizedAddress(address.address)
        if !norm.isEmpty {
            return norm
        }
        return SenderPreference.normalizedAddress(address.displayLabel)
    }

    public static func filter(
        _ messages: [MessageSummary],
        state: ThreadTimelineFilterState
    ) -> [MessageSummary] {
        let ordered = ThreadTimelineHelper.orderedChronologically(messages)
        guard state.isActive else { return ordered }

        let targetParticipant = state.normalizedParticipantAddress
        let searchQuery = state.trimmedQuery

        return ordered.filter { msg in
            switch state.mode {
            case .all:
                break
            case .unread:
                if msg.isRead { return false }
            case .withAttachments:
                if !msg.hasAttachments { return false }
            }

            if let targetParticipant {
                if normalizedParticipantKey(for: msg.from) != targetParticipant {
                    return false
                }
            }

            if !searchQuery.isEmpty {
                let matchesSenderName = msg.from.displayLabel.localizedCaseInsensitiveContains(searchQuery)
                let matchesSenderEmail = msg.from.address.localizedCaseInsensitiveContains(searchQuery)
                let matchesSubject = msg.subject.localizedCaseInsensitiveContains(searchQuery)
                let matchesSnippet = msg.snippet.localizedCaseInsensitiveContains(searchQuery)
                if !(matchesSenderName || matchesSenderEmail || matchesSubject || matchesSnippet) {
                    return false
                }
            }

            return true
        }
    }

    public static func exportMarkdownDigest(
        messages: [MessageSummary],
        localeCode: String,
        timeZone: TimeZone = .current
    ) -> String {
        let ordered = ThreadTimelineHelper.orderedChronologically(messages)
        guard !ordered.isEmpty else { return "" }

        let summary = metrics(for: ordered)
        let rawSubject = ordered
            .map { $0.subject.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        let title = rawSubject ?? ThreadTimelineInsightsL10n.string("thread.timeline.digest.untitled", localeCode: localeCode)

        let digestLabel = ThreadTimelineInsightsL10n.string("thread.timeline.digest.header_label", localeCode: localeCode)
        let msgCountLabel = ThreadTimelineInsightsL10n.formatted(
            "thread.timeline.digest.messages_count",
            localeCode: localeCode,
            Int64(summary.totalCount)
        )
        let participantCountLabel = ThreadTimelineInsightsL10n.formatted(
            "thread.timeline.digest.participants_count",
            localeCode: localeCode,
            Int64(summary.participants.count)
        )
        let attachmentMarker = ThreadTimelineInsightsL10n.string(
            "thread.timeline.digest.attachment_marker",
            localeCode: localeCode
        )

        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"

        var lines: [String] = [
            "# \(title)",
            "**\(digestLabel)** · \(msgCountLabel) · \(participantCountLabel)",
            "",
        ]

        for msg in ordered {
            let timestamp = formatter.string(from: msg.date)
            let senderName = msg.from.displayLabel
            let trimmedAddress = msg.from.address.trimmingCharacters(in: .whitespacesAndNewlines)
            let addressSuffix: String = {
                guard !trimmedAddress.isEmpty,
                      senderName.caseInsensitiveCompare(trimmedAddress) != .orderedSame else {
                    return ""
                }
                return " (`\(trimmedAddress)`)"
            }()
            let attachmentSuffix = msg.hasAttachments ? " \(attachmentMarker)" : ""
            let collapsedSnippet = collapseInlineWhitespace(msg.snippet)
            let bodyPreview = collapsedSnippet.isEmpty ? collapseInlineWhitespace(msg.subject) : collapsedSnippet

            if bodyPreview.isEmpty {
                lines.append("- **\(timestamp)** · **\(senderName)**\(addressSuffix)\(attachmentSuffix)")
            } else {
                lines.append("- **\(timestamp)** · **\(senderName)**\(addressSuffix)\(attachmentSuffix): \(bodyPreview)")
            }
        }

        return lines.joined(separator: "\n")
    }

    private static func collapseInlineWhitespace(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
