import Foundation
import PlumeModels

// MARK: - Menu Bar Filter Tabs & Preferences

public enum MenuBarFilterTab: String, Codable, Sendable, CaseIterable, Identifiable {
    case unread = "unread"
    case vip = "vip"
    case needsReply = "needs_reply"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .unread: "envelope.badge"
        case .vip: "crown"
        case .needsReply: "arrowshape.turn.up.left"
        }
    }

    public var activeSystemImage: String {
        switch self {
        case .unread: "envelope.badge.fill"
        case .vip: "crown.fill"
        case .needsReply: "arrowshape.turn.up.left.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        MenuBarNotificationL10n.string("menubar.tab.\(rawValue)", localeCode: localeCode)
    }

    public func emptyTitle(localeCode: String) -> String {
        MenuBarNotificationL10n.string("menubar.empty.\(rawValue).title", localeCode: localeCode)
    }

    public func emptySubtitle(localeCode: String) -> String {
        MenuBarNotificationL10n.string("menubar.empty.\(rawValue).subtitle", localeCode: localeCode)
    }

    public static func parseStrict(_ raw: String) -> MenuBarFilterTab? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "unread": .unread
        case "vip": .vip
        case "needs_reply": .needsReply
        default: nil
        }
    }

    public static func resolve(_ raw: String?) -> MenuBarFilterTab {
        guard let raw, let parsed = parseStrict(raw) else {
            return .unread
        }
        return parsed
    }
}

public enum MenuBarTriagePreferences {
    public static let selectedTabKey: String = "plume.menuBar.selectedTab"

    public static func loadSelectedTab(defaults: UserDefaults = .standard) -> MenuBarFilterTab {
        MenuBarFilterTab.resolve(defaults.string(forKey: selectedTabKey))
    }

    public static func saveSelectedTab(_ tab: MenuBarFilterTab, defaults: UserDefaults = .standard) {
        defaults.set(tab.rawValue, forKey: selectedTabKey)
    }
}

public struct MenuBarSnapshotRefreshTrigger: Equatable, Hashable, Sendable {
    public let isConnected: Bool
    public let totalUnread: UInt64

    public init(isConnected: Bool, totalUnread: UInt64) {
        self.isConnected = isConnected
        self.totalUnread = totalUnread
    }

    public static func shouldRefreshOnTabSwitch(
        inboxSnapshotIsEmpty: Bool,
        isConnected: Bool
    ) -> Bool {
        inboxSnapshotIsEmpty && isConnected
    }
}

// MARK: - Menu Bar Triage Filter

public struct MenuBarTriageCounts: Sendable, Equatable {
    public let unread: Int
    public let vip: Int
    public let needsReply: Int

    public init(unread: Int, vip: Int, needsReply: Int) {
        self.unread = unread
        self.vip = vip
        self.needsReply = needsReply
    }

    public func count(for tab: MenuBarFilterTab) -> Int {
        switch tab {
        case .unread: unread
        case .vip: vip
        case .needsReply: needsReply
        }
    }
}

public enum MenuBarTriageFilter {
    public static let defaultLimit: Int = 5

    private static func normalizedEmail(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Merges `recentUnread` and `messages` without duplicates, preferring `messages`
    /// when the same message ID exists in both so optimistic UI mutations (read/star)
    /// are reflected immediately.
    private static func mergedPool(
        messages: [MessageSummary],
        recentUnread: [MessageSummary]
    ) -> [MessageSummary] {
        var byId: [String: MessageSummary] = [:]
        var orderedIds: [String] = []

        for msg in recentUnread {
            if byId[msg.id] == nil {
                orderedIds.append(msg.id)
            }
            byId[msg.id] = msg
        }
        for msg in messages {
            if byId[msg.id] == nil {
                orderedIds.append(msg.id)
            }
            byId[msg.id] = msg
        }

        return orderedIds.compactMap { byId[$0] }
    }

    private static func matchingMessages(
        messages: [MessageSummary],
        recentUnread: [MessageSummary],
        tab: MenuBarFilterTab,
        vipAddresses: Set<String>
    ) -> [MessageSummary] {
        let normalizedVips = Set(vipAddresses.map(normalizedEmail).filter { !$0.isEmpty })

        switch tab {
        case .unread:
            let pool = mergedPool(messages: messages, recentUnread: recentUnread)
            return pool
                .filter { !$0.isRead && !$0.isDraft }
                .sorted(by: triageSort)

        case .vip:
            let pool = mergedPool(messages: messages, recentUnread: recentUnread)
            return pool
                .filter { msg in
                    guard !msg.isDraft else { return false }
                    return msg.isVip || normalizedVips.contains(normalizedEmail(msg.from.address))
                }
                .sorted(by: triageSort)

        case .needsReply:
            let pool = mergedPool(messages: messages, recentUnread: recentUnread)
            return pool
                .filter { !$0.isDraft && $0.needsReply }
                .sorted(by: triageSort)
        }
    }

    private static func triageSort(_ lhs: MessageSummary, _ rhs: MessageSummary) -> Bool {
        if lhs.isRead != rhs.isRead {
            return !lhs.isRead
        }
        if lhs.dateTs != rhs.dateTs {
            return lhs.dateTs > rhs.dateTs
        }
        return lhs.id < rhs.id
    }

    public static func filter(
        messages: [MessageSummary],
        recentUnread: [MessageSummary],
        tab: MenuBarFilterTab,
        limit: Int = defaultLimit,
        vipAddresses: Set<String> = []
    ) -> [MessageSummary] {
        guard limit > 0 else { return [] }
        let matched = matchingMessages(
            messages: messages,
            recentUnread: recentUnread,
            tab: tab,
            vipAddresses: vipAddresses
        )
        return Array(matched.prefix(limit))
    }

    public static func counts(
        messages: [MessageSummary],
        recentUnread: [MessageSummary],
        vipAddresses: Set<String> = []
    ) -> MenuBarTriageCounts {
        MenuBarTriageCounts(
            unread: matchingMessages(messages: messages, recentUnread: recentUnread, tab: .unread, vipAddresses: vipAddresses).count,
            vip: matchingMessages(messages: messages, recentUnread: recentUnread, tab: .vip, vipAddresses: vipAddresses).count,
            needsReply: matchingMessages(messages: messages, recentUnread: recentUnread, tab: .needsReply, vipAddresses: vipAddresses).count
        )
    }
}

// MARK: - Interactive Notification Center Routing

public enum NotificationCategoryIdentifier {
    public static let otp = "PLUME_OTP"
    public static let mail = "PLUME_MAIL"
    public static let reminder = "PLUME_REMINDER"
}

public enum NotificationActionIdentifier {
    public static let pasteOtp = "PASTE_OTP"
    public static let copyOtp = "COPY_OTP"
    public static let mailMarkRead = "MAIL_MARK_READ"
    public static let mailArchive = "MAIL_ARCHIVE"
    public static let mailStar = "MAIL_STAR"
    public static let reminderSnooze1h = "REMINDER_SNOOZE_1H"
    public static let defaultOpen = "com.apple.UNNotificationDefaultActionIdentifier"
    public static let dismiss = "com.apple.UNNotificationDismissActionIdentifier"
}

public enum MailNotificationAction: String, Codable, Sendable, Equatable, CaseIterable {
    case markRead
    case archive
    case star
    case snoozeOneHour
    case open

    public var activatesApplication: Bool {
        self == .open
    }
}

public enum NotificationRouteResult: Sendable, Equatable {
    case otpPaste(code: String)
    case otpCopy(code: String)
    case mail(messageId: String, action: MailNotificationAction)
    case none
}

public enum NotificationActionRouter {
    private static func nonEmptyString(_ raw: Any?) -> String? {
        guard let str = raw as? String else { return nil }
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public static func resolve(
        actionIdentifier: String,
        userInfo: [AnyHashable: Any]
    ) -> NotificationRouteResult {
        switch actionIdentifier {
        case NotificationActionIdentifier.dismiss:
            return .none

        case NotificationActionIdentifier.pasteOtp:
            guard let code = nonEmptyString(userInfo["otp_code"]) else { return .none }
            return .otpPaste(code: code)

        case NotificationActionIdentifier.copyOtp:
            guard let code = nonEmptyString(userInfo["otp_code"]) else { return .none }
            return .otpCopy(code: code)

        case NotificationActionIdentifier.mailMarkRead:
            guard let messageId = nonEmptyString(userInfo["message_id"]) else { return .none }
            return .mail(messageId: messageId, action: .markRead)

        case NotificationActionIdentifier.mailArchive:
            guard let messageId = nonEmptyString(userInfo["message_id"]) else { return .none }
            return .mail(messageId: messageId, action: .archive)

        case NotificationActionIdentifier.mailStar:
            guard let messageId = nonEmptyString(userInfo["message_id"]) else { return .none }
            return .mail(messageId: messageId, action: .star)

        case NotificationActionIdentifier.reminderSnooze1h:
            guard let messageId = nonEmptyString(userInfo["message_id"]) else { return .none }
            return .mail(messageId: messageId, action: .snoozeOneHour)

        case NotificationActionIdentifier.defaultOpen:
            guard let messageId = nonEmptyString(userInfo["message_id"]) else { return .none }
            return .mail(messageId: messageId, action: .open)

        default:
            return .none
        }
    }
}
