import Foundation
import PlumeModels

/// Actionable urgency tier for a notification held during Focus Mode or Quiet Hours.
public enum FocusCatchUpTier: String, Codable, Equatable, Hashable, Sendable, CaseIterable, Identifiable {
    case priority
    case regular

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        FocusCatchUpL10n.string("catchup.tier.\(rawValue)", localeCode: localeCode)
    }
}

/// Filter pills for the Focus Catch-Up & Batch Triage deck.
public enum FocusCatchUpFilter: String, Codable, Equatable, Hashable, Sendable, CaseIterable, Identifiable {
    case all
    case priority
    case regular

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        FocusCatchUpL10n.string("catchup.filter.\(rawValue)", localeCode: localeCode)
    }
}

/// Enriched catch-up item pairing a `HeldNotificationRecord` with deterministic priority signals.
public struct FocusCatchUpItem: Identifiable, Equatable, Sendable {
    public var id: String { record.id }
    public let record: HeldNotificationRecord
    public let tier: FocusCatchUpTier
    public let isVip: Bool
    public let needsReply: Bool
    public let isStarred: Bool
    public let matchedSummary: MessageSummary?

    public init(
        record: HeldNotificationRecord,
        tier: FocusCatchUpTier,
        isVip: Bool,
        needsReply: Bool,
        isStarred: Bool,
        matchedSummary: MessageSummary?
    ) {
        self.record = record
        self.tier = tier
        self.isVip = isVip
        self.needsReply = needsReply
        self.isStarred = isStarred
        self.matchedSummary = matchedSummary
    }
}

/// Live counts across held notification tiers.
public struct FocusCatchUpSummary: Equatable, Sendable {
    public let totalCount: Int
    public let priorityCount: Int
    public let regularCount: Int

    public var isEmpty: Bool {
        totalCount == 0
    }

    public init(totalCount: Int, priorityCount: Int, regularCount: Int) {
        self.totalCount = totalCount
        self.priorityCount = priorityCount
        self.regularCount = regularCount
    }

    public func count(for filter: FocusCatchUpFilter) -> Int {
        switch filter {
        case .all:
            return totalCount
        case .priority:
            return priorityCount
        case .regular:
            return regularCount
        }
    }

    public func badgeText(localeCode: String) -> String {
        if priorityCount > 0 {
            return FocusCatchUpL10n.format(
                "catchup.summary.held_and_priority",
                localeCode: localeCode,
                Int64(totalCount),
                Int64(priorityCount)
            )
        }
        return FocusCatchUpL10n.format(
            "catchup.summary.held_only",
            localeCode: localeCode,
            Int64(totalCount)
        )
    }
}

/// Pure, deterministic classification, filtering, batch target selection, and `--demo` seeding
/// for notifications deferred during Focus Mode or Quiet Hours.
public enum FocusCatchUpEngine: Sendable {
    public static func classify(
        records: [HeldNotificationRecord],
        messages: [MessageSummary],
        vipAddresses: Set<String> = []
    ) -> [FocusCatchUpItem] {
        guard !records.isEmpty else { return [] }

        let normalizedVips = Set(
            vipAddresses
                .map { SenderPreference.normalizedAddress($0) }
                .filter { !$0.isEmpty }
        )
        let messagesById = Dictionary(
            messages.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        let items = records.map { record -> FocusCatchUpItem in
            let summary = messagesById[record.id]
            let senderAddr = summary.map { SenderPreference.normalizedAddress($0.from.address) } ?? ""
            let isVip = (summary?.isVip == true) || (!senderAddr.isEmpty && normalizedVips.contains(senderAddr))
            let needsReply = summary?.needsReply == true
            let isStarred = summary?.isStarred == true
            let tier: FocusCatchUpTier = (isVip || needsReply || isStarred) ? .priority : .regular
            return FocusCatchUpItem(
                record: record,
                tier: tier,
                isVip: isVip,
                needsReply: needsReply,
                isStarred: isStarred,
                matchedSummary: summary
            )
        }

        return items.sorted { lhs, rhs in
            if lhs.tier != rhs.tier {
                return lhs.tier == .priority
            }
            if lhs.record.receivedAt != rhs.record.receivedAt {
                return lhs.record.receivedAt > rhs.record.receivedAt
            }
            return lhs.record.id < rhs.record.id
        }
    }

    public static func filter(
        _ items: [FocusCatchUpItem],
        by filter: FocusCatchUpFilter
    ) -> [FocusCatchUpItem] {
        switch filter {
        case .all:
            return items
        case .priority:
            return items.filter { $0.tier == .priority }
        case .regular:
            return items.filter { $0.tier == .regular }
        }
    }

    public static func summarize(_ items: [FocusCatchUpItem]) -> FocusCatchUpSummary {
        var priorityCount = 0
        var regularCount = 0
        for item in items {
            switch item.tier {
            case .priority:
                priorityCount += 1
            case .regular:
                regularCount += 1
            }
        }
        return FocusCatchUpSummary(
            totalCount: items.count,
            priorityCount: priorityCount,
            regularCount: regularCount
        )
    }

    public static func markAllReadTargets(
        in items: [FocusCatchUpItem],
        filter: FocusCatchUpFilter
    ) -> [FocusCatchUpItem] {
        Self.filter(items, by: filter)
    }

    public static func archiveRegularTargets(
        in items: [FocusCatchUpItem]
    ) -> [FocusCatchUpItem] {
        items.filter { $0.tier == .regular }
    }

    /// Generates 4 deterministic `--demo` held notifications, binding to real `MessageSummary`
    /// records when available so inline triage actions mutate live demo state end-to-end.
    public static func demoHeldNotifications(
        messages: [MessageSummary],
        now: Date = Date(),
        localeCode: String = "en"
    ) -> [HeldNotificationRecord] {
        var usedIds: Set<String> = []

        func pickMessage(matching predicate: (MessageSummary) -> Bool) -> MessageSummary? {
            if let unread = messages.first(where: { !usedIds.contains($0.id) && !$0.isRead && predicate($0) }) {
                usedIds.insert(unread.id)
                return unread
            }
            if let any = messages.first(where: { !usedIds.contains($0.id) && predicate($0) }) {
                usedIds.insert(any.id)
                return any
            }
            return nil
        }

        func recordFromMessage(_ msg: MessageSummary, offsetMinutes: TimeInterval) -> HeldNotificationRecord {
            let sender = msg.from.displayLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            return HeldNotificationRecord(
                id: msg.id,
                senderName: sender.isEmpty ? msg.from.address : sender,
                subject: msg.subject,
                receivedAt: now.addingTimeInterval(-offsetMinutes * 60)
            )
        }

        func fallbackRecord(
            id: String,
            senderKey: String,
            subjectKey: String,
            offsetMinutes: TimeInterval
        ) -> HeldNotificationRecord {
            HeldNotificationRecord(
                id: id,
                senderName: FocusCatchUpL10n.string(senderKey, localeCode: localeCode),
                subject: FocusCatchUpL10n.string(subjectKey, localeCode: localeCode),
                receivedAt: now.addingTimeInterval(-offsetMinutes * 60)
            )
        }

        let vipPick = pickMessage { $0.isVip }
        let replyPick = pickMessage { $0.needsReply || $0.isStarred }
        let updatePick = pickMessage {
            !$0.isVip && !$0.needsReply && !$0.isStarred
                && ($0.category == .updates || $0.category == .newsletters)
        } ?? pickMessage { !$0.isVip && !$0.needsReply && !$0.isStarred }
        let digestPick = pickMessage {
            !$0.isVip && !$0.needsReply && !$0.isStarred
        } ?? pickMessage { _ in true }

        let slot1 = vipPick.map { recordFromMessage($0, offsetMinutes: 4) }
            ?? fallbackRecord(
                id: "demo:held:vip",
                senderKey: "catchup.demo.vip_sender",
                subjectKey: "catchup.demo.vip_subject",
                offsetMinutes: 4
            )
        let slot2 = replyPick.map { recordFromMessage($0, offsetMinutes: 11) }
            ?? fallbackRecord(
                id: "demo:held:reply",
                senderKey: "catchup.demo.reply_sender",
                subjectKey: "catchup.demo.reply_subject",
                offsetMinutes: 11
            )
        let slot3 = updatePick.map { recordFromMessage($0, offsetMinutes: 18) }
            ?? fallbackRecord(
                id: "demo:held:update",
                senderKey: "catchup.demo.update_sender",
                subjectKey: "catchup.demo.update_subject",
                offsetMinutes: 18
            )
        let slot4 = digestPick.map { recordFromMessage($0, offsetMinutes: 27) }
            ?? fallbackRecord(
                id: "demo:held:digest",
                senderKey: "catchup.demo.digest_sender",
                subjectKey: "catchup.demo.digest_subject",
                offsetMinutes: 27
            )

        return [slot4, slot3, slot2, slot1]
    }
}
