import Foundation

/// Metadata for a single copy inside a duplicate message group.
public struct DuplicateCopyInfo: Codable, Sendable, Equatable, Identifiable {
    public let messageId: String
    public let accountId: String
    public let folderPath: String
    public let subject: String
    public let fromAddr: String
    public let dateTs: Int64
    public let rawSize: UInt64
    public let isStarred: Bool
    public let isRead: Bool
    public let isCanonicalKeep: Bool

    public var id: String { messageId }

    enum CodingKeys: String, CodingKey {
        case messageId = "message_id"
        case accountId = "account_id"
        case folderPath = "folder_path"
        case subject
        case fromAddr = "from_addr"
        case dateTs = "date_ts"
        case rawSize = "raw_size"
        case isStarred = "is_starred"
        case isRead = "is_read"
        case isCanonicalKeep = "is_canonical_keep"
    }

    public init(
        messageId: String,
        accountId: String,
        folderPath: String,
        subject: String,
        fromAddr: String,
        dateTs: Int64,
        rawSize: UInt64,
        isStarred: Bool,
        isRead: Bool,
        isCanonicalKeep: Bool
    ) {
        self.messageId = messageId
        self.accountId = accountId
        self.folderPath = folderPath
        self.subject = subject
        self.fromAddr = fromAddr
        self.dateTs = dateTs
        self.rawSize = rawSize
        self.isStarred = isStarred
        self.isRead = isRead
        self.isCanonicalKeep = isCanonicalKeep
    }
}

/// A group of duplicate local email rows sharing the same canonical deduplication key.
public struct DuplicateMessageGroup: Codable, Sendable, Equatable, Identifiable {
    public let dedupKey: String
    public let subject: String
    public let fromAddr: String
    public let dateTs: Int64
    public let keepCopy: DuplicateCopyInfo
    public let redundantCopies: [DuplicateCopyInfo]
    public let reclaimableBytes: UInt64

    public var id: String { dedupKey }

    public var redundantMessageIds: [String] {
        redundantCopies.map(\.messageId)
    }

    public var totalCopyCount: Int {
        1 + redundantCopies.count
    }

    enum CodingKeys: String, CodingKey {
        case dedupKey = "dedup_key"
        case subject
        case fromAddr = "from_addr"
        case dateTs = "date_ts"
        case keepCopy = "keep_copy"
        case redundantCopies = "redundant_copies"
        case reclaimableBytes = "reclaimable_bytes"
    }

    public init(
        dedupKey: String,
        subject: String,
        fromAddr: String,
        dateTs: Int64,
        keepCopy: DuplicateCopyInfo,
        redundantCopies: [DuplicateCopyInfo],
        reclaimableBytes: UInt64
    ) {
        self.dedupKey = dedupKey
        self.subject = subject
        self.fromAddr = fromAddr
        self.dateTs = dateTs
        self.keepCopy = keepCopy
        self.redundantCopies = redundantCopies
        self.reclaimableBytes = reclaimableBytes
    }
}

/// Report returned by `storage.scan_duplicates`.
public struct DuplicateScanReport: Codable, Sendable, Equatable {
    public let totalGroups: Int
    public let totalRedundantCopies: Int
    public let totalReclaimableBytes: UInt64
    public let groups: [DuplicateMessageGroup]

    public var isEmpty: Bool {
        totalGroups == 0 || groups.isEmpty
    }

    /// Collects every redundant (non-canonical) message ID across all groups in deterministic order.
    public var allRedundantMessageIds: [String] {
        groups.flatMap(\.redundantMessageIds)
    }

    enum CodingKeys: String, CodingKey {
        case totalGroups = "total_groups"
        case totalRedundantCopies = "total_redundant_copies"
        case totalReclaimableBytes = "total_reclaimable_bytes"
        case groups
    }

    public init(
        totalGroups: Int,
        totalRedundantCopies: Int,
        totalReclaimableBytes: UInt64,
        groups: [DuplicateMessageGroup]
    ) {
        self.totalGroups = totalGroups
        self.totalRedundantCopies = totalRedundantCopies
        self.totalReclaimableBytes = totalReclaimableBytes
        self.groups = groups
    }

    /// Locale-aware human byte formatting helper.
    public static func formattedBytes(_ bytes: UInt64, localeCode: String = "en") -> String {
        PlumeByteFormatter.format(bytes, localeCode: localeCode)
    }
}

/// Result returned by `storage.cleanup_duplicates`.
public struct DuplicateCleanupResult: Codable, Sendable, Equatable {
    public let removedCount: Int
    public let skippedLastCopyCount: Int
    public let reclaimedBytes: UInt64

    enum CodingKeys: String, CodingKey {
        case removedCount = "removed_count"
        case skippedLastCopyCount = "skipped_last_copy_count"
        case reclaimedBytes = "reclaimed_bytes"
    }

    public init(
        removedCount: Int,
        skippedLastCopyCount: Int,
        reclaimedBytes: UInt64
    ) {
        self.removedCount = removedCount
        self.skippedLastCopyCount = skippedLastCopyCount
        self.reclaimedBytes = reclaimedBytes
    }
}
