import Foundation
import PlumeModels

/// Urgency bucket for an active follow-up reminder.
public enum FollowUpUrgency: String, Codable, Sendable, CaseIterable, Hashable {
    case overdue
    case dueToday
    case upcoming
}

/// Filter options for the Follow-Up Radar triage bar.
public enum FollowUpRadarFilter: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case all
    case overdue
    case dueToday
    case upcoming

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .all: "bell.badge"
        case .overdue: "exclamationmark.circle"
        case .dueToday: "clock.badge.exclamationmark"
        case .upcoming: "calendar"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .all: FollowUpRadarL10n.string("followup.radar.filter.all", localeCode: localeCode)
        case .overdue: FollowUpRadarL10n.string("followup.radar.filter.overdue", localeCode: localeCode)
        case .dueToday: FollowUpRadarL10n.string("followup.radar.filter.due_today", localeCode: localeCode)
        case .upcoming: FollowUpRadarL10n.string("followup.radar.filter.upcoming", localeCode: localeCode)
        }
    }
}

/// Sort modes for the Follow-Up smart folder.
public enum FollowUpRadarSort: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case mostUrgent
    case newest

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .mostUrgent: FollowUpRadarL10n.string("followup.radar.sort.most_urgent", localeCode: localeCode)
        case .newest: FollowUpRadarL10n.string("followup.radar.sort.newest", localeCode: localeCode)
        }
    }
}

/// Tone presets for zero-token bilingual polite follow-up drafts.
public enum FollowUpNudgeTone: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case gentle
    case direct
    case checkin

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        FollowUpRadarL10n.string("followup.radar.tone.\(rawValue)", localeCode: localeCode)
    }
}

/// Aggregated urgency counts across active follow-up messages.
public struct FollowUpRadarSummary: Equatable, Sendable {
    public let total: Int
    public let overdue: Int
    public let dueToday: Int
    public let upcoming: Int

    public init(total: Int, overdue: Int, dueToday: Int, upcoming: Int) {
        self.total = total
        self.overdue = overdue
        self.dueToday = dueToday
        self.upcoming = upcoming
    }

    public static let zero = FollowUpRadarSummary(total: 0, overdue: 0, dueToday: 0, upcoming: 0)

    public func count(for filter: FollowUpRadarFilter) -> Int {
        switch filter {
        case .all: total
        case .overdue: overdue
        case .dueToday: dueToday
        case .upcoming: upcoming
        }
    }
}

/// Pre-filled polite follow-up draft ready to open in the Compose window.
public struct FollowUpNudgeDraft: Equatable, Sendable {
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

/// Pure, deterministic engine for follow-up urgency classification, sorting, relative
/// urgency labels, deadline extension timestamps, and polite nudge draft generation.
public enum FollowUpRadarEngine {
    /// Classifies a follow-up reminder timestamp into `.overdue`, `.dueToday`, or `.upcoming`.
    public static func classify(
        followUpAtTs: Int64,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> FollowUpUrgency {
        let nowTs = Int64(now.timeIntervalSince1970)
        if followUpAtTs <= nowTs {
            return .overdue
        }
        let targetDate = Date(timeIntervalSince1970: TimeInterval(followUpAtTs))
        if calendar.isDate(targetDate, inSameDayAs: now) {
            return .dueToday
        }
        return .upcoming
    }

    /// Counts active follow-ups by urgency bucket, ignoring messages without `followUpAtTs`.
    public static func summarize(
        _ messages: [MessageSummary],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> FollowUpRadarSummary {
        var total = 0
        var overdue = 0
        var dueToday = 0
        var upcoming = 0

        for msg in messages {
            guard let ts = msg.followUpAtTs else { continue }
            total += 1
            switch classify(followUpAtTs: ts, now: now, calendar: calendar) {
            case .overdue: overdue += 1
            case .dueToday: dueToday += 1
            case .upcoming: upcoming += 1
            }
        }
        return FollowUpRadarSummary(
            total: total,
            overdue: overdue,
            dueToday: dueToday,
            upcoming: upcoming
        )
    }

    /// Filters active follow-up messages by urgency bucket and sorts deterministically.
    public static func filterAndSort(
        _ messages: [MessageSummary],
        filter: FollowUpRadarFilter,
        sort: FollowUpRadarSort,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [MessageSummary] {
        let filtered = messages.filter { msg in
            guard let ts = msg.followUpAtTs else { return false }
            switch filter {
            case .all:
                return true
            case .overdue:
                return classify(followUpAtTs: ts, now: now, calendar: calendar) == .overdue
            case .dueToday:
                return classify(followUpAtTs: ts, now: now, calendar: calendar) == .dueToday
            case .upcoming:
                return classify(followUpAtTs: ts, now: now, calendar: calendar) == .upcoming
            }
        }

        return filtered.sorted { lhs, rhs in
            let lhsTs = lhs.followUpAtTs ?? Int64.max
            let rhsTs = rhs.followUpAtTs ?? Int64.max
            switch sort {
            case .mostUrgent:
                if lhsTs != rhsTs { return lhsTs < rhsTs }
                if lhs.dateTs != rhs.dateTs { return lhs.dateTs > rhs.dateTs }
                return lhs.id < rhs.id
            case .newest:
                if lhs.dateTs != rhs.dateTs { return lhs.dateTs > rhs.dateTs }
                if lhsTs != rhsTs { return lhsTs < rhsTs }
                return lhs.id < rhs.id
            }
        }
    }

    /// Selects the highest-priority follow-up message when no selection is active:
    /// `.overdue` > `.dueToday` > `.upcoming`, ordered by earliest `followUpAtTs` within each tier.
    public static func preferredInitialSelection(
        in messages: [MessageSummary],
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        calendar: Calendar = .current
    ) -> MessageSummary? {
        let now = Date(timeIntervalSince1970: TimeInterval(nowTs))
        let candidates = messages.compactMap { msg -> (msg: MessageSummary, rank: Int, followUpTs: Int64)? in
            guard let ts = msg.followUpAtTs else { return nil }
            let rank: Int = switch classify(followUpAtTs: ts, now: now, calendar: calendar) {
            case .overdue: 0
            case .dueToday: 1
            case .upcoming: 2
            }
            return (msg, rank, ts)
        }

        return candidates.min { lhs, rhs in
            if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
            if lhs.followUpTs != rhs.followUpTs { return lhs.followUpTs < rhs.followUpTs }
            if lhs.msg.dateTs != rhs.msg.dateTs { return lhs.msg.dateTs > rhs.msg.dateTs }
            return lhs.msg.id < rhs.msg.id
        }?.msg
    }

    /// Formats a localized relative urgency string (e.g. `Overdue 2d`, `Due in 3h`, `In 2d`).
    public static func relativeUrgencyLabel(
        followUpAtTs: Int64,
        now: Date = Date(),
        localeCode: String,
        calendar: Calendar = .current
    ) -> String {
        let nowTs = Int64(now.timeIntervalSince1970)
        switch classify(followUpAtTs: followUpAtTs, now: now, calendar: calendar) {
        case .overdue:
            let elapsed = max(0, nowTs - followUpAtTs)
            if elapsed >= 86_400 {
                return FollowUpRadarL10n.format(
                    "followup.radar.label.overdue_days",
                    localeCode: localeCode,
                    elapsed / 86_400
                )
            }
            if elapsed >= 3_600 {
                return FollowUpRadarL10n.format(
                    "followup.radar.label.overdue_hours",
                    localeCode: localeCode,
                    elapsed / 3_600
                )
            }
            if elapsed >= 60 {
                return FollowUpRadarL10n.format(
                    "followup.radar.label.overdue_minutes",
                    localeCode: localeCode,
                    elapsed / 60
                )
            }
            return FollowUpRadarL10n.string("followup.radar.label.due_now", localeCode: localeCode)

        case .dueToday:
            let remaining = max(0, followUpAtTs - nowTs)
            if remaining >= 3_540 {
                let hours = max(1, (remaining + 60) / 3_600)
                return FollowUpRadarL10n.format(
                    "followup.radar.label.due_in_hours",
                    localeCode: localeCode,
                    hours
                )
            }
            let mins = max(1, (remaining + 30) / 60)
            return FollowUpRadarL10n.format(
                "followup.radar.label.due_in_minutes",
                localeCode: localeCode,
                mins
            )

        case .upcoming:
            let startOfNow = calendar.startOfDay(for: now)
            let targetDate = Date(timeIntervalSince1970: TimeInterval(followUpAtTs))
            let startOfTarget = calendar.startOfDay(for: targetDate)
            let dayDiff = max(1, Int64(calendar.dateComponents([.day], from: startOfNow, to: startOfTarget).day ?? 1))
            return FollowUpRadarL10n.format(
                "followup.radar.label.in_days",
                localeCode: localeCode,
                dayDiff
            )
        }
    }

    /// Generates a zero-token bilingual polite follow-up reply draft ready for Compose.
    public static func buildNudgeDraft(
        for message: MessageSummary,
        tone: FollowUpNudgeTone,
        localeCode: String,
        now: Date = Date(),
        ownAddresses: Set<String> = []
    ) -> FollowUpNudgeDraft {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let recipient = resolveNudgeRecipient(for: message, ownAddresses: ownAddresses)
        let greetingName = extractGreetingName(from: recipient)
        let cleanSubject = stripReplyPrefix(message.subject)
        let displaySubject = cleanSubject.isEmpty
            ? FollowUpRadarL10n.string("followup.radar.subject.fallback", localeCode: localeCode)
            : cleanSubject
        let replySubject = normalizedReplySubject(message.subject, fallbackSubject: displaySubject)
        let waitPhrase = elapsedWaitPhrase(from: message.dateTs, now: now, isZh: isZh)

        let body: String
        if isZh {
            switch tone {
            case .gentle:
                body = """
                \(greetingName) 你好：

                打扰了，\(waitPhrase)关于「\(displaySubject)」的邮件想礼貌跟进一下进展。如果方便的话，期待你的回复；如需要我补充任何信息，请随时告知。

                谢谢！
                """
            case .direct:
                body = """
                \(greetingName) 你好：

                跟进确认一下「\(displaySubject)」的当前状态与下一步安排。不知本周内是否方便给我一个简要答复？感谢！
                """
            case .checkin:
                body = """
                \(greetingName) 你好：

                想顺便确认一下「\(displaySubject)」这边是否还有需要我配合或澄清的地方。有时间的话欢迎随时回复交流。

                祝好！
                """
            }
        } else {
            switch tone {
            case .gentle:
                body = """
                Hi \(greetingName),

                I hope you're doing well. I wanted to gently follow up on "\(displaySubject)" from \(waitPhrase) when you have a moment. Please let me know if you need any additional context from my side.

                Best regards,
                """
            case .direct:
                body = """
                Hi \(greetingName),

                Following up on "\(displaySubject)" to check on the current status and next steps. Could you share a quick update when you get a chance?

                Thanks,
                """
            case .checkin:
                body = """
                Hi \(greetingName),

                Just checking in on "\(displaySubject)" to see if there's anything you need from me to keep this moving forward. Happy to hop on a quick call if helpful.

                Best,
                """
            }
        }

        return FollowUpNudgeDraft(
            subject: replySubject,
            body: body,
            recipientAddress: recipient.address,
            recipientDisplayName: recipient.displayLabel,
            inReplyTo: message.messageIdHeader
        )
    }

    /// Computes a snooze-extended follow-up Unix timestamp normalized to 09:00:00 local time.
    public static func extendedFollowUpTimestamp(
        from now: Date = Date(),
        addDays: Int,
        calendar: Calendar = .current
    ) -> Int64 {
        let clampedDays = max(1, addDays)
        let targetDay = calendar.date(byAdding: .day, value: clampedDays, to: now)
            ?? now.addingTimeInterval(TimeInterval(clampedDays * 86_400))
        let normalized = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: targetDay) ?? targetDay
        return Int64(normalized.timeIntervalSince1970)
    }

    // MARK: - Private Helpers

    private static func resolveNudgeRecipient(
        for message: MessageSummary,
        ownAddresses: Set<String>
    ) -> EmailAddress {
        let lowerFolder = message.folderPath.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isSentFolder = lowerFolder == "sent"
            || lowerFolder.hasSuffix("/sent")
            || lowerFolder.contains("sent mail")
            || lowerFolder.contains("sent items")
            || lowerFolder.contains("sent messages")
            || lowerFolder.contains("已发送")
        let lowerFrom = message.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isFromOwn = ownAddresses.contains(lowerFrom)

        if (isSentFolder || isFromOwn), !message.to.isEmpty {
            if let external = message.to.first(where: {
                !ownAddresses.contains($0.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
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
            if lower.hasPrefix("re:") {
                current = String(current.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
            } else if lower.hasPrefix("re：") {
                current = String(current.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                break
            }
        }
        return current
    }

    private static func normalizedReplySubject(_ rawSubject: String, fallbackSubject: String) -> String {
        let trimmed = rawSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return "Re: \(fallbackSubject)"
        }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("re:") || lower.hasPrefix("re：") {
            return "Re: \(fallbackSubject)"
        }
        return "Re: \(trimmed)"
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
