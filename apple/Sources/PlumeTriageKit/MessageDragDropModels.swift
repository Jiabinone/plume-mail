import Foundation
import PlumeModels

/// Compact snapshot of a single message carried inside a native drag session.
public struct MessageDragItem: Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let accountId: String
    public let folderPath: String
    public let subject: String
    public let senderLabel: String
    public let isStarred: Bool
    public let needsReply: Bool
    public let labelIds: [String]

    enum CodingKeys: String, CodingKey {
        case id
        case accountId = "account_id"
        case folderPath = "folder_path"
        case subject
        case senderLabel = "sender_label"
        case isStarred = "is_starred"
        case needsReply = "needs_reply"
        case labelIds = "label_ids"
    }

    public init(
        id: String,
        accountId: String,
        folderPath: String,
        subject: String,
        senderLabel: String,
        isStarred: Bool,
        needsReply: Bool,
        labelIds: [String] = []
    ) {
        self.id = id
        self.accountId = accountId
        self.folderPath = folderPath
        self.subject = subject
        self.senderLabel = senderLabel
        self.isStarred = isStarred
        self.needsReply = needsReply
        self.labelIds = labelIds
    }

    public init(message: MessageSummary) {
        self.id = message.id
        self.accountId = message.accountId
        self.folderPath = message.folderPath
        self.subject = message.subject
        self.senderLabel = message.from.displayLabel
        self.isStarred = message.isStarred
        self.needsReply = message.needsReply
        self.labelIds = message.labels.map(\.id)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.accountId = try c.decode(String.self, forKey: .accountId)
        self.folderPath = try c.decode(String.self, forKey: .folderPath)
        self.subject = try c.decode(String.self, forKey: .subject)
        self.senderLabel = try c.decode(String.self, forKey: .senderLabel)
        self.isStarred = try c.decode(Bool.self, forKey: .isStarred)
        self.needsReply = try c.decode(Bool.self, forKey: .needsReply)
        self.labelIds = try c.decodeIfPresent([String].self, forKey: .labelIds) ?? []
    }
}

/// JSON-serializable drag payload representing one or more selected messages.
public struct MessageDragPayload: Codable, Sendable, Equatable {
    public static let currentVersion: Int = 1
    public static let utTypeIdentifier: String = "app.plume.mail.message-drag-payload"

    public let version: Int
    public let items: [MessageDragItem]

    public init(version: Int = Self.currentVersion, items: [MessageDragItem]) {
        self.version = version
        self.items = items
    }

    public var count: Int {
        items.count
    }

    public var isEmpty: Bool {
        items.isEmpty
    }

    public var primaryItem: MessageDragItem? {
        items.first
    }

    public func encodeJSON() -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(self) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeJSON(_ raw: String) -> MessageDragPayload? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else {
            return nil
        }
        guard let decoded = try? JSONDecoder().decode(MessageDragPayload.self, from: data) else {
            return nil
        }
        guard decoded.version == currentVersion else {
            return nil
        }
        return decoded
    }

    public func previewTitle(localeCode: String) -> String {
        guard !items.isEmpty else {
            return MessageDragDropL10n.string("drag.preview.empty", localeCode: localeCode)
        }
        if items.count == 1, let only = items.first {
            let sender = only.senderLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            let rawSubject = only.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            let subject = rawSubject.isEmpty
                ? MessageDragDropL10n.string("drag.preview.no_subject", localeCode: localeCode)
                : rawSubject
            if sender.isEmpty {
                return subject
            }
            return MessageDragDropL10n.format("drag.preview.single_format", localeCode: localeCode, sender, subject)
        }
        return MessageDragDropL10n.format("drag.preview.multi_count", localeCode: localeCode, Int64(items.count))
    }
}

/// Destination row in the sidebar that can receive dragged messages.
public enum SidebarDropTarget: Sendable, Equatable, Hashable {
    case smart(SmartFolder)
    case label(id: String, name: String)
    case folder(accountId: String, path: String, displayName: String)

    public static let supportedSmartFolders: Set<SmartFolder> = [
        .unifiedInbox,
        .needsReply,
        .followUp,
        .starred,
        .archive,
        .trash,
    ]

    public var isDropSupported: Bool {
        switch self {
        case .smart(let folder):
            return Self.supportedSmartFolders.contains(folder)
        case .label(let id, _):
            return !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .folder(let accountId, let path, _):
            return !accountId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    public var isDestructive: Bool {
        self == .smart(.trash)
    }

    public func displayTitle(localeCode: String) -> String {
        switch self {
        case .smart(let folder):
            return folder.localizedTitle(localeCode: localeCode)
        case .label(_, let name):
            return name
        case .folder(_, _, let displayName):
            return displayName
        }
    }
}

/// Reason a drop target rejects a drag payload.
public enum SidebarDropRejectReason: String, Sendable, Equatable, CaseIterable {
    case unsupportedTarget
    case emptyPayload
    case crossAccountMismatch
    case alreadyInTargetFolder
    case alreadyApplied
}

/// Outcome of validating a drag payload against a sidebar drop target.
public enum SidebarDropEligibility: Sendable, Equatable {
    case accept(eligibleCount: Int, skippedCount: Int)
    case reject(reason: SidebarDropRejectReason)

    public var isAccepted: Bool {
        if case .accept = self {
            return true
        }
        return false
    }
}

/// Pure validator determining whether dragged messages can be triaged onto a sidebar target
/// and which subset of items is eligible.
public enum MessageDragDropValidator {
    public static func evaluate(
        payload: MessageDragPayload,
        target: SidebarDropTarget
    ) -> SidebarDropEligibility {
        eligibleItems(in: payload, for: target).eligibility
    }

    public static func eligibleItems(
        in payload: MessageDragPayload,
        for target: SidebarDropTarget
    ) -> (eligible: [MessageDragItem], eligibility: SidebarDropEligibility) {
        guard target.isDropSupported else {
            return ([], .reject(reason: .unsupportedTarget))
        }

        let uniqueItems = deduplicatedItems(payload.items)
        guard !uniqueItems.isEmpty else {
            return ([], .reject(reason: .emptyPayload))
        }

        switch target {
        case .folder(let targetAccountId, let targetPath, _):
            let sameAccount = uniqueItems.filter { $0.accountId == targetAccountId }
            guard !sameAccount.isEmpty else {
                return ([], .reject(reason: .crossAccountMismatch))
            }
            let normalizedTarget = normalizedFolderPath(targetPath)
            let eligible = sameAccount.filter { normalizedFolderPath($0.folderPath) != normalizedTarget }
            guard !eligible.isEmpty else {
                return ([], .reject(reason: .alreadyInTargetFolder))
            }
            return (eligible, .accept(eligibleCount: eligible.count, skippedCount: uniqueItems.count - eligible.count))

        case .smart(let smartFolder):
            switch smartFolder {
            case .unifiedInbox:
                let eligible = uniqueItems.filter { !isInboxPath($0.folderPath) }
                guard !eligible.isEmpty else {
                    return ([], .reject(reason: .alreadyInTargetFolder))
                }
                return (eligible, .accept(eligibleCount: eligible.count, skippedCount: uniqueItems.count - eligible.count))

            case .archive:
                let eligible = uniqueItems.filter { !isArchivePath($0.folderPath) }
                guard !eligible.isEmpty else {
                    return ([], .reject(reason: .alreadyInTargetFolder))
                }
                return (eligible, .accept(eligibleCount: eligible.count, skippedCount: uniqueItems.count - eligible.count))

            case .trash, .followUp:
                return (uniqueItems, .accept(eligibleCount: uniqueItems.count, skippedCount: 0))

            case .starred:
                let eligible = uniqueItems.filter { !$0.isStarred }
                guard !eligible.isEmpty else {
                    return ([], .reject(reason: .alreadyApplied))
                }
                return (eligible, .accept(eligibleCount: eligible.count, skippedCount: uniqueItems.count - eligible.count))

            case .needsReply:
                let eligible = uniqueItems.filter { !$0.needsReply }
                guard !eligible.isEmpty else {
                    return ([], .reject(reason: .alreadyApplied))
                }
                return (eligible, .accept(eligibleCount: eligible.count, skippedCount: uniqueItems.count - eligible.count))

            case .snoozed, .verificationCodes, .scheduled, .drafts, .sent, .subscriptions, .attachments, .tempMail:
                return ([], .reject(reason: .unsupportedTarget))
            }

        case .label(let labelId, _):
            let eligible = uniqueItems.filter { !$0.labelIds.contains(labelId) }
            guard !eligible.isEmpty else {
                return ([], .reject(reason: .alreadyApplied))
            }
            return (eligible, .accept(eligibleCount: eligible.count, skippedCount: uniqueItems.count - eligible.count))
        }
    }

    public static func normalizedFolderPath(_ path: String) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.caseInsensitiveCompare("INBOX") == .orderedSame {
            return "INBOX"
        }
        return trimmed
    }

    private static func isInboxPath(_ path: String) -> Bool {
        normalizedFolderPath(path) == "INBOX"
    }

    private static func isArchivePath(_ path: String) -> Bool {
        let lower = path.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lower == "archive" || lower == "all mail" || lower == "[gmail]/all mail"
    }

    private static func deduplicatedItems(_ items: [MessageDragItem]) -> [MessageDragItem] {
        var seen = Set<String>()
        var result: [MessageDragItem] = []
        result.reserveCapacity(items.count)
        for item in items where seen.insert(item.id).inserted {
            result.append(item)
        }
        return result
    }
}
