import Foundation

/// Active tab for the Storage Space Hogs card in Settings → Connection.
public enum StorageSpaceHogsTab: String, CaseIterable, Identifiable, Sendable {
    case largestEmails
    case heaviestSenders

    public var id: String { rawValue }

    public func label(localeCode: String) -> String {
        switch self {
        case .largestEmails:
            return StorageSpaceHogsL10n.string("storage_hogs.tab.largest_emails", localeCode: localeCode)
        case .heaviestSenders:
            return StorageSpaceHogsL10n.string("storage_hogs.tab.heaviest_senders", localeCode: localeCode)
        }
    }
}

/// A single locally cached email ranked by local body + attachment footprint.
public struct StorageHeavyMessage: Codable, Sendable, Equatable, Identifiable {
    public let messageId: String
    public let accountId: String
    public let subject: String
    public let fromAddress: String
    public let fromName: String?
    public let dateTs: Int64
    public let bodyBytes: UInt64
    public let attachmentBytes: UInt64
    public let attachmentCount: UInt64
    public let totalBytes: UInt64

    public var id: String { messageId }

    public var displaySender: String {
        if let name = fromName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            return name
        }
        return fromAddress
    }

    public var hasAttachments: Bool { attachmentCount > 0 }

    public var canEvictBody: Bool { bodyBytes > 0 || attachmentBytes > 0 }

    enum CodingKeys: String, CodingKey {
        case messageId = "message_id"
        case accountId = "account_id"
        case subject
        case fromAddress = "from_address"
        case fromName = "from_name"
        case dateTs = "date_ts"
        case bodyBytes = "body_bytes"
        case attachmentBytes = "attachment_bytes"
        case attachmentCount = "attachment_count"
        case totalBytes = "total_bytes"
    }

    public init(
        messageId: String,
        accountId: String,
        subject: String,
        fromAddress: String,
        fromName: String?,
        dateTs: Int64,
        bodyBytes: UInt64,
        attachmentBytes: UInt64,
        attachmentCount: UInt64,
        totalBytes: UInt64
    ) {
        self.messageId = messageId
        self.accountId = accountId
        self.subject = subject
        self.fromAddress = fromAddress
        self.fromName = fromName
        self.dateTs = dateTs
        self.bodyBytes = bodyBytes
        self.attachmentBytes = attachmentBytes
        self.attachmentCount = attachmentCount
        self.totalBytes = totalBytes
    }
}

/// Aggregated local storage footprint for a single sender address.
public struct StorageHeavySender: Codable, Sendable, Equatable, Identifiable {
    public let senderAddress: String
    public let senderName: String?
    public let messageCount: UInt64
    public let attachmentCount: UInt64
    public let totalBytes: UInt64

    public var id: String { senderAddress }

    public var displayName: String {
        if let name = senderName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            return name
        }
        return senderAddress
    }

    enum CodingKeys: String, CodingKey {
        case senderAddress = "sender_address"
        case senderName = "sender_name"
        case messageCount = "message_count"
        case attachmentCount = "attachment_count"
        case totalBytes = "total_bytes"
    }

    public init(
        senderAddress: String,
        senderName: String?,
        messageCount: UInt64,
        attachmentCount: UInt64,
        totalBytes: UInt64
    ) {
        self.senderAddress = senderAddress
        self.senderName = senderName
        self.messageCount = messageCount
        self.attachmentCount = attachmentCount
        self.totalBytes = totalBytes
    }
}

/// Report returned by `storage.space_hogs`.
public struct StorageSpaceHogsReport: Codable, Sendable, Equatable {
    public let topMessages: [StorageHeavyMessage]
    public let topSenders: [StorageHeavySender]
    public let totalReclaimableBytes: UInt64

    public var isEmpty: Bool {
        topMessages.isEmpty && topSenders.isEmpty
    }

    public var maxMessageBytes: UInt64 {
        topMessages.map(\.totalBytes).max() ?? 0
    }

    public var maxSenderBytes: UInt64 {
        topSenders.map(\.totalBytes).max() ?? 0
    }

    enum CodingKeys: String, CodingKey {
        case topMessages = "top_messages"
        case topSenders = "top_senders"
        case totalReclaimableBytes = "total_reclaimable_bytes"
    }

    public init(
        topMessages: [StorageHeavyMessage],
        topSenders: [StorageHeavySender],
        totalReclaimableBytes: UInt64
    ) {
        self.topMessages = topMessages
        self.topSenders = topSenders
        self.totalReclaimableBytes = totalReclaimableBytes
    }

    /// Pure proportional bar ratio clamped into `0.0...1.0`.
    public static func ratio(for bytes: UInt64, maxBytes: UInt64) -> Double {
        guard maxBytes > 0, bytes > 0 else { return 0.0 }
        return min(max(Double(bytes) / Double(maxBytes), 0.0), 1.0)
    }

    /// Locale-aware human byte formatting helper.
    public static func formattedBytes(_ bytes: UInt64, localeCode: String = "en") -> String {
        PlumeByteFormatter.format(bytes, localeCode: localeCode)
    }
}

/// Result returned by `storage.evict_message_cache`.
public struct EvictMessageCacheResult: Codable, Sendable, Equatable {
    public let evictedMessages: UInt64
    public let reclaimedBodyBytes: UInt64
    public let reclaimedAttachmentBytes: UInt64

    public var totalReclaimedBytes: UInt64 {
        reclaimedBodyBytes &+ reclaimedAttachmentBytes
    }

    enum CodingKeys: String, CodingKey {
        case evictedMessages = "evicted_messages"
        case reclaimedBodyBytes = "reclaimed_body_bytes"
        case reclaimedAttachmentBytes = "reclaimed_attachment_bytes"
    }

    public init(
        evictedMessages: UInt64,
        reclaimedBodyBytes: UInt64,
        reclaimedAttachmentBytes: UInt64
    ) {
        self.evictedMessages = evictedMessages
        self.reclaimedBodyBytes = reclaimedBodyBytes
        self.reclaimedAttachmentBytes = reclaimedAttachmentBytes
    }
}
