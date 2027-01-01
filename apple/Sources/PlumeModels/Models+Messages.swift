import Foundation

public struct AttachmentMeta: Codable, Sendable, Identifiable, Hashable {
    public var id: String { partId }
    public var partId: String
    public var filename: String
    public var contentType: String
    public var sizeBytes: UInt64
    public var contentId: String?
    public var isInline: Bool

    public init(
        partId: String,
        filename: String,
        contentType: String,
        sizeBytes: UInt64,
        contentId: String? = nil,
        isInline: Bool = false
    ) {
        self.partId = partId
        self.filename = filename
        self.contentType = contentType
        self.sizeBytes = sizeBytes
        self.contentId = contentId
        self.isInline = isInline
    }

    enum CodingKeys: String, CodingKey {
        case filename
        case partId = "part_id"
        case contentType = "content_type"
        case sizeBytes = "size_bytes"
        case contentId = "content_id"
        case isInline = "is_inline"
    }
}

public enum MailCategory: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case primary
    case promotions
    case newsletters
    case updates

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("triage.category.\(rawValue)", localeCode: localeCode)
    }

    public func shortBadgeTitle(localeCode: String) -> String {
        L10n.string("triage.badge.\(rawValue)", localeCode: localeCode)
    }
}

public enum InboxTriageFilter: String, Sendable, CaseIterable, Identifiable, Hashable {
    case primary
    case vip
    case updates
    case newsletters
    case promotions
    case all

    public var id: String { rawValue }

    public var rpcCategoryFilter: String? {
        switch self {
        case .primary: "primary"
        case .vip: "vip"
        case .updates: "updates"
        case .newsletters: "newsletters"
        case .promotions: "promotions"
        case .all: nil
        }
    }

    public var systemImage: String {
        switch self {
        case .primary: "person.2"
        case .vip: "crown"
        case .updates: "bell"
        case .newsletters: "newspaper"
        case .promotions: "megaphone"
        case .all: "tray.2"
        }
    }

    public var activeSystemImage: String {
        switch self {
        case .primary: "person.2.fill"
        case .vip: "crown.fill"
        case .updates: "bell.fill"
        case .newsletters: "newspaper.fill"
        case .promotions: "megaphone.fill"
        case .all: "tray.2.fill"
        }
    }

    public var shortcutIndex: Int {
        switch self {
        case .primary: 1
        case .vip: 2
        case .updates: 3
        case .newsletters: 4
        case .promotions: 5
        case .all: 6
        }
    }

    public func count(from counts: SmartFolderCounts) -> Int {
        switch self {
        case .primary: counts.inboxPrimary
        case .vip: counts.inboxVip
        case .updates: counts.inboxUpdates
        case .newsletters: counts.inboxNewsletters
        case .promotions: counts.inboxPromotions
        case .all: Int(counts.unifiedInbox)
        }
    }

    public static func from(raw: String) -> InboxTriageFilter? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "primary", "focused": return .primary
        case "vip": return .vip
        case "updates", "update", "notifications": return .updates
        case "newsletters", "newsletter", "digests", "digest": return .newsletters
        case "promotions", "promotion", "promos", "promo", "noise": return .promotions
        case "all": return .all
        default: return nil
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("triage.filter.\(rawValue)", localeCode: localeCode)
    }

    /// Returns promotional messages eligible for one-click non-destructive bulk archive
    /// when viewing Unified Inbox -> Promotions with no active search query or in-flight load.
    public static func noiseArchiveTargets(
        in messages: [MessageSummary],
        isUnifiedInbox: Bool,
        activeFilter: InboxTriageFilter,
        isLoading: Bool,
        searchText: String
    ) -> [MessageSummary] {
        guard isUnifiedInbox,
              activeFilter == .promotions,
              !isLoading,
              searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }
        return messages.filter { $0.category == .promotions }
    }

    /// Returns unread messages eligible for one-click "Mark All Read" on Updates or Digests tabs.
    public static func markAllReadTargets(
        in messages: [MessageSummary],
        isUnifiedInbox: Bool,
        activeFilter: InboxTriageFilter,
        isLoading: Bool,
        searchText: String
    ) -> [MessageSummary] {
        guard isUnifiedInbox,
              (activeFilter == .updates || activeFilter == .newsletters),
              !isLoading,
              searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }
        let targetCategory: MailCategory = activeFilter == .updates ? .updates : .newsletters
        return messages.filter { !$0.isRead && $0.category == targetCategory }
    }
}

public struct MessageSummary: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var accountId: String
    public var folderPath: String
    public var uid: UInt32
    public var messageIdHeader: String?
    public var threadId: String
    public var subject: String
    public var from: EmailAddress
    public var to: [EmailAddress]
    public var dateTs: Int64
    public var snippet: String
    public var isRead: Bool
    public var isStarred: Bool
    public var isDraft: Bool
    public var hasAttachments: Bool
    public var needsReply: Bool
    public var snoozeUntilTs: Int64?
    public var followUpAtTs: Int64?
    public var otpCode: String?
    public var otpService: String?
    public var category: MailCategory
    public var categorySource: String?
    public var unsubscribeUrl: String?
    public var unsubscribeMailto: String?
    public var unsubscribeOneClick: Bool
    public var isVip: Bool
    public var isPinned: Bool
    public var isMuted: Bool
    public var labels: [MailLabel]

    public var hasUnsubscribeAction: Bool {
        unsubscribeUrl != nil || unsubscribeMailto != nil
    }

    enum CodingKeys: String, CodingKey {
        case id, uid, subject, from, to, snippet, category, labels
        case accountId = "account_id"
        case folderPath = "folder_path"
        case messageIdHeader = "message_id_header"
        case threadId = "thread_id"
        case dateTs = "date_ts"
        case isRead = "is_read"
        case isStarred = "is_starred"
        case isDraft = "is_draft"
        case hasAttachments = "has_attachments"
        case needsReply = "needs_reply"
        case snoozeUntilTs = "snooze_until_ts"
        case followUpAtTs = "follow_up_at_ts"
        case otpCode = "otp_code"
        case otpService = "otp_service"
        case categorySource = "category_source"
        case unsubscribeUrl = "unsubscribe_url"
        case unsubscribeMailto = "unsubscribe_mailto"
        case unsubscribeOneClick = "unsubscribe_one_click"
        case isVip = "is_vip"
        case isPinned = "is_pinned"
        case isMuted = "is_muted"
    }

    public init(
        id: String,
        accountId: String,
        folderPath: String,
        uid: UInt32,
        messageIdHeader: String? = nil,
        threadId: String,
        subject: String,
        from: EmailAddress,
        to: [EmailAddress],
        dateTs: Int64,
        snippet: String,
        isRead: Bool,
        isStarred: Bool,
        isDraft: Bool,
        hasAttachments: Bool,
        needsReply: Bool,
        snoozeUntilTs: Int64? = nil,
        followUpAtTs: Int64? = nil,
        otpCode: String? = nil,
        otpService: String? = nil,
        category: MailCategory = .primary,
        categorySource: String? = nil,
        unsubscribeUrl: String? = nil,
        unsubscribeMailto: String? = nil,
        unsubscribeOneClick: Bool = false,
        isVip: Bool = false,
        isPinned: Bool = false,
        isMuted: Bool = false,
        labels: [MailLabel] = []
    ) {
        self.id = id
        self.accountId = accountId
        self.folderPath = folderPath
        self.uid = uid
        self.messageIdHeader = messageIdHeader
        self.threadId = threadId
        self.subject = subject
        self.from = from
        self.to = to
        self.dateTs = dateTs
        self.snippet = snippet
        self.isRead = isRead
        self.isStarred = isStarred
        self.isDraft = isDraft
        self.hasAttachments = hasAttachments
        self.needsReply = needsReply
        self.snoozeUntilTs = snoozeUntilTs
        self.followUpAtTs = followUpAtTs
        self.otpCode = otpCode
        self.otpService = otpService
        self.category = category
        self.categorySource = categorySource
        self.unsubscribeUrl = unsubscribeUrl
        self.unsubscribeMailto = unsubscribeMailto
        self.unsubscribeOneClick = unsubscribeOneClick
        self.isVip = isVip
        self.isPinned = isPinned
        self.isMuted = isMuted
        self.labels = labels
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.accountId = try c.decode(String.self, forKey: .accountId)
        self.folderPath = try c.decode(String.self, forKey: .folderPath)
        self.uid = try c.decode(UInt32.self, forKey: .uid)
        self.messageIdHeader = try c.decodeIfPresent(String.self, forKey: .messageIdHeader)
        self.threadId = try c.decode(String.self, forKey: .threadId)
        self.subject = try c.decode(String.self, forKey: .subject)
        self.from = try c.decode(EmailAddress.self, forKey: .from)
        self.to = try c.decode([EmailAddress].self, forKey: .to)
        self.dateTs = try c.decode(Int64.self, forKey: .dateTs)
        self.snippet = try c.decode(String.self, forKey: .snippet)
        self.isRead = try c.decode(Bool.self, forKey: .isRead)
        self.isStarred = try c.decode(Bool.self, forKey: .isStarred)
        self.isDraft = try c.decode(Bool.self, forKey: .isDraft)
        self.hasAttachments = try c.decode(Bool.self, forKey: .hasAttachments)
        self.needsReply = try c.decode(Bool.self, forKey: .needsReply)
        self.snoozeUntilTs = try c.decodeIfPresent(Int64.self, forKey: .snoozeUntilTs)
        self.followUpAtTs = try c.decodeIfPresent(Int64.self, forKey: .followUpAtTs)
        self.otpCode = try c.decodeIfPresent(String.self, forKey: .otpCode)
        self.otpService = try c.decodeIfPresent(String.self, forKey: .otpService)
        self.category = try c.decodeIfPresent(MailCategory.self, forKey: .category) ?? .primary
        self.categorySource = try c.decodeIfPresent(String.self, forKey: .categorySource)
        self.unsubscribeUrl = try c.decodeIfPresent(String.self, forKey: .unsubscribeUrl)
        self.unsubscribeMailto = try c.decodeIfPresent(String.self, forKey: .unsubscribeMailto)
        self.unsubscribeOneClick = try c.decodeIfPresent(Bool.self, forKey: .unsubscribeOneClick) ?? false
        self.isVip = try c.decodeIfPresent(Bool.self, forKey: .isVip) ?? false
        self.isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        self.isMuted = try c.decodeIfPresent(Bool.self, forKey: .isMuted) ?? false
        self.labels = try c.decodeIfPresent([MailLabel].self, forKey: .labels) ?? []
    }

    public var date: Date {
        Date(timeIntervalSince1970: TimeInterval(dateTs))
    }
}

public struct MessageDetail: Codable, Sendable, Identifiable {
    public var id: String { summary.id }
    public var summary: MessageSummary
    public var cc: [EmailAddress]
    public var inReplyTo: String?
    public var references: [String]
    public var textBody: String
    public var htmlBody: String?
    public var sanitizedHtml: String?
    public var blockedRemoteCount: Int
    public var remoteAllowed: Bool
    public var senderTrusted: Bool
    public var attachments: [AttachmentMeta]
    public var security: MessageSecurityReport
    public var calendarInvites: [CalendarInvite]

    enum CodingKeys: String, CodingKey {
        case summary, cc, references, attachments, security
        case inReplyTo = "in_reply_to"
        case textBody = "text_body"
        case htmlBody = "html_body"
        case sanitizedHtml = "sanitized_html"
        case blockedRemoteCount = "blocked_remote_count"
        case remoteAllowed = "remote_allowed"
        case senderTrusted = "sender_trusted"
        case calendarInvites = "calendar_invites"
    }

    public init(
        summary: MessageSummary,
        cc: [EmailAddress],
        inReplyTo: String? = nil,
        references: [String] = [],
        textBody: String,
        htmlBody: String? = nil,
        sanitizedHtml: String? = nil,
        blockedRemoteCount: Int = 0,
        remoteAllowed: Bool = false,
        senderTrusted: Bool = false,
        attachments: [AttachmentMeta] = [],
        security: MessageSecurityReport = .empty,
        calendarInvites: [CalendarInvite] = []
    ) {
        self.summary = summary
        self.cc = cc
        self.inReplyTo = inReplyTo
        self.references = references
        self.textBody = textBody
        self.htmlBody = htmlBody
        self.sanitizedHtml = sanitizedHtml
        self.blockedRemoteCount = blockedRemoteCount
        self.remoteAllowed = remoteAllowed
        self.senderTrusted = senderTrusted
        self.attachments = attachments
        self.security = security
        self.calendarInvites = calendarInvites
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.summary = try c.decode(MessageSummary.self, forKey: .summary)
        self.cc = try c.decode([EmailAddress].self, forKey: .cc)
        self.inReplyTo = try c.decodeIfPresent(String.self, forKey: .inReplyTo)
        self.references = try c.decode([String].self, forKey: .references)
        self.textBody = try c.decode(String.self, forKey: .textBody)
        self.htmlBody = try c.decodeIfPresent(String.self, forKey: .htmlBody)
        self.sanitizedHtml = try c.decodeIfPresent(String.self, forKey: .sanitizedHtml)
        self.blockedRemoteCount = try c.decode(Int.self, forKey: .blockedRemoteCount)
        self.remoteAllowed = try c.decode(Bool.self, forKey: .remoteAllowed)
        self.senderTrusted = try c.decode(Bool.self, forKey: .senderTrusted)
        self.attachments = try c.decode([AttachmentMeta].self, forKey: .attachments)
        self.security = try c.decodeIfPresent(MessageSecurityReport.self, forKey: .security) ?? .empty
        self.calendarInvites = try c.decodeIfPresent([CalendarInvite].self, forKey: .calendarInvites) ?? []
    }
}

public enum OutboxStatus: String, Codable, Sendable, CaseIterable {
    case undoWindow = "undo_window"
    case scheduled
    case queued
    case sending
    case sent
    case archivedInSent = "archived_in_sent"
    case canceled
    case failed

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("outbox.status.\(rawValue)", localeCode: localeCode)
    }
}

public struct OutboxItem: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var idempotencyKey: String
    public var accountId: String
    public var subject: String
    public var to: [EmailAddress]
    public var status: OutboxStatus
    public var undoUntilTs: Int64?
    public var sendAtTs: Int64?
    public var attempts: UInt32
    public var lastError: String?
    public var createdAtTs: Int64
    public var updatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case id, subject, to, status, attempts
        case idempotencyKey = "idempotency_key"
        case accountId = "account_id"
        case undoUntilTs = "undo_until_ts"
        case sendAtTs = "send_at_ts"
        case lastError = "last_error"
        case createdAtTs = "created_at_ts"
        case updatedAtTs = "updated_at_ts"
    }
}

public struct OtpRecord: Codable, Sendable, Identifiable, Hashable {
    public var id: String { "\(messageId):\(code)" }
    public var messageId: String
    public var accountId: String
    public var code: String
    public var service: String?
    public var from: EmailAddress
    public var subject: String
    public var dateTs: Int64

    enum CodingKeys: String, CodingKey {
        case code, service, from, subject
        case messageId = "message_id"
        case accountId = "account_id"
        case dateTs = "date_ts"
    }
}

public struct AttachmentDownloadResult: Codable, Sendable {
    public var filename: String
    public var contentType: String
    public var sizeBytes: UInt64
    public var dataBase64: String
    enum CodingKeys: String, CodingKey {
        case filename
        case contentType = "content_type"
        case sizeBytes = "size_bytes"
        case dataBase64 = "data_base64"
    }
}

public struct DraftSavedResult: Codable, Sendable {
    public var uid: UInt32
    public var messageId: String
    enum CodingKeys: String, CodingKey {
        case uid
        case messageId = "message_id"
    }
}
