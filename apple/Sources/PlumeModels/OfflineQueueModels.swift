import Foundation

/// Kind of remote message mutation queued for offline replay.
public enum OfflineMutationKind: String, Codable, Sendable, Equatable, CaseIterable {
    case setFlags = "set_flags"
    case moveMessage = "move_message"
    case deleteMessage = "delete_message"
    case setLabels = "set_labels"
}

/// Lifecycle state of a persisted offline mutation.
public enum OfflineMutationStatus: String, Codable, Sendable, Equatable, CaseIterable {
    case pending
    case retrying
    case failed
}

/// Typed payload describing the remote mutation to replay.
public enum OfflineMutationPayload: Codable, Sendable, Equatable {
    case setFlags(read: Bool?, starred: Bool?)
    case moveMessage(toFolder: String)
    case deleteMessage
    case setLabels(messageIdHeader: String?, added: [String], removed: [String])

    private enum CodingKeys: String, CodingKey {
        case type
        case read
        case starred
        case toFolder = "to_folder"
        case messageIdHeader = "message_id_header"
        case added
        case removed
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(String.self, forKey: .type)
        switch kind {
        case "set_flags":
            let read = try container.decodeIfPresent(Bool.self, forKey: .read)
            let starred = try container.decodeIfPresent(Bool.self, forKey: .starred)
            self = .setFlags(read: read, starred: starred)
        case "move_message":
            let toFolder = try container.decode(String.self, forKey: .toFolder)
            self = .moveMessage(toFolder: toFolder)
        case "delete_message":
            self = .deleteMessage
        case "set_labels":
            let mid = try container.decodeIfPresent(String.self, forKey: .messageIdHeader)
            let added = try container.decodeIfPresent([String].self, forKey: .added) ?? []
            let removed = try container.decodeIfPresent([String].self, forKey: .removed) ?? []
            self = .setLabels(messageIdHeader: mid, added: added, removed: removed)
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .type,
                in: container,
                debugDescription: "Unknown OfflineMutationPayload type: \(kind)"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .setFlags(let read, let starred):
            try container.encode("set_flags", forKey: .type)
            try container.encodeIfPresent(read, forKey: .read)
            try container.encodeIfPresent(starred, forKey: .starred)
        case .moveMessage(let toFolder):
            try container.encode("move_message", forKey: .type)
            try container.encode(toFolder, forKey: .toFolder)
        case .deleteMessage:
            try container.encode("delete_message", forKey: .type)
        case .setLabels(let messageIdHeader, let added, let removed):
            try container.encode("set_labels", forKey: .type)
            try container.encodeIfPresent(messageIdHeader, forKey: .messageIdHeader)
            try container.encode(added, forKey: .added)
            try container.encode(removed, forKey: .removed)
        }
    }
}

/// Single persisted offline mutation entry returned by `offline_queue.*` RPCs.
public struct OfflineMutationItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let accountId: String
    public let accountDisplayName: String?
    public let messageId: String
    public let folderPath: String
    public let uid: UInt32
    public let subject: String
    public let kind: OfflineMutationKind
    public let payload: OfflineMutationPayload
    public let status: OfflineMutationStatus
    public let attempts: UInt32
    public let maxAttempts: UInt32
    public let nextRetryTs: Int64?
    public let lastError: String?
    public let createdAtTs: Int64
    public let updatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case id
        case accountId = "account_id"
        case accountDisplayName = "account_display_name"
        case messageId = "message_id"
        case folderPath = "folder_path"
        case uid
        case subject
        case kind
        case payload
        case status
        case attempts
        case maxAttempts = "max_attempts"
        case nextRetryTs = "next_retry_ts"
        case lastError = "last_error"
        case createdAtTs = "created_at_ts"
        case updatedAtTs = "updated_at_ts"
    }

    public init(
        id: String,
        accountId: String,
        accountDisplayName: String?,
        messageId: String,
        folderPath: String,
        uid: UInt32,
        subject: String,
        kind: OfflineMutationKind,
        payload: OfflineMutationPayload,
        status: OfflineMutationStatus,
        attempts: UInt32,
        maxAttempts: UInt32,
        nextRetryTs: Int64?,
        lastError: String?,
        createdAtTs: Int64,
        updatedAtTs: Int64
    ) {
        self.id = id
        self.accountId = accountId
        self.accountDisplayName = accountDisplayName
        self.messageId = messageId
        self.folderPath = folderPath
        self.uid = uid
        self.subject = subject
        self.kind = kind
        self.payload = payload
        self.status = status
        self.attempts = attempts
        self.maxAttempts = maxAttempts
        self.nextRetryTs = nextRetryTs
        self.lastError = lastError
        self.createdAtTs = createdAtTs
        self.updatedAtTs = updatedAtTs
    }
}

/// Aggregated snapshot of the offline mutation queue.
public struct OfflineQueueSnapshot: Codable, Sendable, Equatable {
    public let items: [OfflineMutationItem]
    public let pendingCount: Int
    public let failedCount: Int
    public let totalCount: Int

    public static let empty = OfflineQueueSnapshot(
        items: [],
        pendingCount: 0,
        failedCount: 0,
        totalCount: 0
    )

    enum CodingKeys: String, CodingKey {
        case items
        case pendingCount = "pending_count"
        case failedCount = "failed_count"
        case totalCount = "total_count"
    }

    public init(
        items: [OfflineMutationItem],
        pendingCount: Int,
        failedCount: Int,
        totalCount: Int
    ) {
        self.items = items
        self.pendingCount = pendingCount
        self.failedCount = failedCount
        self.totalCount = totalCount
    }
}

/// Truncation-free presentation model for the compact sidebar offline queue indicator.
public struct OfflineQueueSidebarPresentation: Sendable, Equatable {
    public let primaryText: String
    public let secondaryText: String?
    public let fullSummary: String
    public let inspectLabel: String
    public let accessibilityLabel: String
    public let isMixed: Bool
    public let hasFailed: Bool

    public static func make(
        from snapshot: OfflineQueueSnapshot,
        localeCode: String
    ) -> OfflineQueueSidebarPresentation? {
        guard snapshot.totalCount > 0 else { return nil }

        let inspectLabel = L10n.string("offline_queue.sidebar.inspect", localeCode: localeCode)
        let hasPending = snapshot.pendingCount > 0
        let hasFailed = snapshot.failedCount > 0
        let isMixed = hasPending && hasFailed

        let primaryText: String
        let secondaryText: String?
        let fullSummary: String

        if isMixed {
            primaryText = L10n.format("offline_queue.summary.pending", localeCode: localeCode, snapshot.pendingCount)
            secondaryText = L10n.format("offline_queue.summary.failed", localeCode: localeCode, snapshot.failedCount)
            fullSummary = L10n.format(
                "offline_queue.sidebar.mixed",
                localeCode: localeCode,
                snapshot.pendingCount,
                snapshot.failedCount
            )
        } else if hasFailed {
            primaryText = L10n.format("offline_queue.sidebar.failed", localeCode: localeCode, snapshot.failedCount)
            secondaryText = nil
            fullSummary = primaryText
        } else {
            let effectivePending = snapshot.pendingCount > 0 ? snapshot.pendingCount : snapshot.totalCount
            primaryText = L10n.format("offline_queue.sidebar.pending", localeCode: localeCode, effectivePending)
            secondaryText = nil
            fullSummary = primaryText
        }

        return OfflineQueueSidebarPresentation(
            primaryText: primaryText,
            secondaryText: secondaryText,
            fullSummary: fullSummary,
            inspectLabel: inspectLabel,
            accessibilityLabel: "\(fullSummary), \(inspectLabel)",
            isMixed: isMixed,
            hasFailed: hasFailed
        )
    }
}
