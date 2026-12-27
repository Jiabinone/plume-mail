import Foundation

public enum AccountColor: String, Codable, Sendable, CaseIterable, Identifiable {
    case blue, indigo, purple, pink, orange, amber, green, teal
    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("color.\(rawValue)", localeCode: localeCode)
    }
}

public enum AccountProtocol: String, Codable, Sendable, CaseIterable, Identifiable {
    case imapSmtp = "imap_smtp"
    case gmailApi = "gmail_api"
    case microsoftGraph = "microsoft_graph"
    case jmap = "jmap"
    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("protocol.\(rawValue)", localeCode: localeCode)
    }
}

public enum AccountSyncState: String, Codable, Sendable {
    case idle, syncing, connected, reconnecting, error, disabled
}

public enum SpecialUse: String, Codable, Sendable {
    case inbox, sent, drafts, archive, trash, junk, all, flagged, custom

    public func localizedTitle(localeCode: String) -> String? {
        guard self != .custom else { return nil }
        return L10n.string("folder.special.\(rawValue)", localeCode: localeCode)
    }
}

public enum SmartFolder: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case unifiedInbox = "unified_inbox"
    case needsReply = "needs_reply"
    case followUp = "follow_up"
    case snoozed = "snoozed"
    case verificationCodes = "verification_codes"
    case starred = "starred"
    case scheduled = "scheduled"
    case drafts = "drafts"
    case sent = "sent"
    case tempMail = "temp_mail"
    case archive = "archive"
    case trash = "trash"

    public var id: String { rawValue }

    public var title: String {
        localizedTitle(localeCode: "en")
    }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("smart_folder.\(rawValue)", localeCode: localeCode)
    }

    public var systemImage: String {
        switch self {
        case .unifiedInbox: "tray.full.fill"
        case .needsReply: "arrowshape.turn.up.left.fill"
        case .followUp: "bell.badge.fill"
        case .snoozed: "clock.fill"
        case .verificationCodes: "key.fill"
        case .starred: "star.fill"
        case .scheduled: "calendar.badge.clock"
        case .drafts: "doc.text.fill"
        case .sent: "paperplane.fill"
        case .tempMail: "theatermask.and.paintbrush.fill"
        case .archive: "archivebox.fill"
        case .trash: "trash.fill"
        }
    }
}

public struct EmailAddress: Codable, Sendable, Hashable {
    public var name: String?
    public var address: String

    public init(name: String? = nil, address: String) {
        self.name = name
        self.address = address
    }

    public var displayLabel: String {
        if let n = name, !n.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return n
        }
        return address
    }
}

public struct ImapConfig: Codable, Sendable {
    public var host: String
    public var port: UInt16
    public var tls: Bool
    public var starttls: Bool
    public var username: String?
    public var useXoauth2: Bool

    enum CodingKeys: String, CodingKey {
        case host, port, tls, starttls, username
        case useXoauth2 = "use_xoauth2"
    }

    public init(host: String, port: UInt16 = 993, tls: Bool = true, starttls: Bool = false, username: String? = nil, useXoauth2: Bool = false) {
        self.host = host
        self.port = port
        self.tls = tls
        self.starttls = starttls
        self.username = username
        self.useXoauth2 = useXoauth2
    }
}

public struct SmtpConfig: Codable, Sendable {
    public var host: String
    public var port: UInt16
    public var tls: Bool
    public var starttls: Bool
    public var username: String?
    public var useXoauth2: Bool

    enum CodingKeys: String, CodingKey {
        case host, port, tls, starttls, username
        case useXoauth2 = "use_xoauth2"
    }

    public init(host: String, port: UInt16 = 465, tls: Bool = true, starttls: Bool = false, username: String? = nil, useXoauth2: Bool = false) {
        self.host = host
        self.port = port
        self.tls = tls
        self.starttls = starttls
        self.username = username
        self.useXoauth2 = useXoauth2
    }
}

public struct AccountConfig: Codable, Sendable {
    public var id: String
    public var displayName: String
    public var email: EmailAddress
    public var color: AccountColor
    public var protocolType: AccountProtocol
    public var enabled: Bool
    public var proxy: String?
    public var syncOnStart: Bool
    public var imap: ImapConfig?
    public var smtp: SmtpConfig?
    public var jmapSessionUrl: String?

    enum CodingKeys: String, CodingKey {
        case id, email, color, enabled, proxy, imap, smtp
        case displayName = "display_name"
        case protocolType = "protocol"
        case syncOnStart = "sync_on_start"
        case jmapSessionUrl = "jmap_session_url"
    }

    public init(
        id: String,
        displayName: String,
        email: EmailAddress,
        color: AccountColor = .blue,
        protocolType: AccountProtocol = .imapSmtp,
        enabled: Bool = true,
        proxy: String? = nil,
        syncOnStart: Bool = true,
        imap: ImapConfig? = nil,
        smtp: SmtpConfig? = nil,
        jmapSessionUrl: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.email = email
        self.color = color
        self.protocolType = protocolType
        self.enabled = enabled
        self.proxy = proxy
        self.syncOnStart = syncOnStart
        self.imap = imap
        self.smtp = smtp
        self.jmapSessionUrl = jmapSessionUrl
    }
}

public struct AccountInfo: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var displayName: String
    public var email: EmailAddress
    public var color: AccountColor
    public var protocolType: AccountProtocol
    public var enabled: Bool
    public var proxy: String?
    public var state: AccountSyncState
    public var unreadCount: UInt64
    public var lastSyncTs: Int64?
    public var lastError: String?

    enum CodingKeys: String, CodingKey {
        case id, email, color, enabled, proxy, state
        case displayName = "display_name"
        case protocolType = "protocol"
        case unreadCount = "unread_count"
        case lastSyncTs = "last_sync_ts"
        case lastError = "last_error"
    }
}

public struct FolderInfo: Codable, Sendable, Identifiable, Hashable {
    public var id: String { "\(accountId):\(path)" }
    public var accountId: String
    public var path: String
    public var displayName: String
    public var specialUse: SpecialUse
    public var unreadCount: UInt64
    public var totalCount: UInt64

    enum CodingKeys: String, CodingKey {
        case path
        case accountId = "account_id"
        case displayName = "display_name"
        case specialUse = "special_use"
        case unreadCount = "unread_count"
        case totalCount = "total_count"
    }
}

public struct AttachmentMeta: Codable, Sendable, Identifiable, Hashable {
    public var id: String { partId }
    public var partId: String
    public var filename: String
    public var contentType: String
    public var sizeBytes: UInt64
    public var contentId: String?
    public var isInline: Bool

    enum CodingKeys: String, CodingKey {
        case filename
        case partId = "part_id"
        case contentType = "content_type"
        case sizeBytes = "size_bytes"
        case contentId = "content_id"
        case isInline = "is_inline"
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

    enum CodingKeys: String, CodingKey {
        case id, uid, subject, from, to, snippet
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

    enum CodingKeys: String, CodingKey {
        case summary, cc, references, attachments
        case inReplyTo = "in_reply_to"
        case textBody = "text_body"
        case htmlBody = "html_body"
        case sanitizedHtml = "sanitized_html"
        case blockedRemoteCount = "blocked_remote_count"
        case remoteAllowed = "remote_allowed"
        case senderTrusted = "sender_trusted"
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

public struct TempAlias: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var address: String
    public var domain: String
    public var note: String?
    public var expiresAtTs: Int64
    public var createdAtTs: Int64
    public var messageCount: UInt64

    enum CodingKeys: String, CodingKey {
        case id, address, domain, note
        case expiresAtTs = "expires_at_ts"
        case createdAtTs = "created_at_ts"
        case messageCount = "message_count"
    }
}

public struct TempMessage: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var aliasId: String
    public var fromAddr: String
    public var subject: String
    public var textBody: String
    public var htmlBody: String?
    public var otpCode: String?
    public var receivedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case id, subject
        case aliasId = "alias_id"
        case fromAddr = "from_addr"
        case textBody = "text_body"
        case htmlBody = "html_body"
        case otpCode = "otp_code"
        case receivedAtTs = "received_at_ts"
    }
}

public struct ProviderPreset: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var name: String
    public var domains: [String]
    public var protocolType: AccountProtocol
    public var imapHost: String?
    public var imapPort: UInt16?
    public var imapTls: Bool
    public var smtpHost: String?
    public var smtpPort: UInt16?
    public var smtpTls: Bool
    public var smtpStarttls: Bool
    public var supportsOauth2: Bool
    public var oauthProvider: String?
    public var authHint: String
    public var suggestedColor: AccountColor

    enum CodingKeys: String, CodingKey {
        case id, name, domains
        case protocolType = "protocol"
        case imapHost = "imap_host"
        case imapPort = "imap_port"
        case imapTls = "imap_tls"
        case smtpHost = "smtp_host"
        case smtpPort = "smtp_port"
        case smtpTls = "smtp_tls"
        case smtpStarttls = "smtp_starttls"
        case supportsOauth2 = "supports_oauth2"
        case oauthProvider = "oauth_provider"
        case authHint = "auth_hint"
        case suggestedColor = "suggested_color"
    }

    public init(
        id: String,
        name: String,
        domains: [String],
        protocolType: AccountProtocol,
        imapHost: String?,
        imapPort: UInt16?,
        imapTls: Bool,
        smtpHost: String?,
        smtpPort: UInt16?,
        smtpTls: Bool,
        smtpStarttls: Bool,
        supportsOauth2: Bool,
        oauthProvider: String?,
        authHint: String,
        suggestedColor: AccountColor
    ) {
        self.id = id
        self.name = name
        self.domains = domains
        self.protocolType = protocolType
        self.imapHost = imapHost
        self.imapPort = imapPort
        self.imapTls = imapTls
        self.smtpHost = smtpHost
        self.smtpPort = smtpPort
        self.smtpTls = smtpTls
        self.smtpStarttls = smtpStarttls
        self.supportsOauth2 = supportsOauth2
        self.oauthProvider = oauthProvider
        self.authHint = authHint
        self.suggestedColor = suggestedColor
    }

    public func localizedName(localeCode: String) -> String {
        let key = "preset.\(id).name"
        let value = L10n.string(key, localeCode: localeCode)
        return value == key ? name : value
    }

    public func localizedAuthHint(localeCode: String) -> String {
        let key = "preset.\(id).hint"
        let value = L10n.string(key, localeCode: localeCode)
        return value == key ? authHint : value
    }
}

public struct AiConfig: Codable, Sendable, Equatable {
    public var enabled: Bool
    public var baseUrl: String
    public var model: String
    public var apiKeyVaultId: String?
    public var targetLanguage: String
    public var proxy: String?

    enum CodingKeys: String, CodingKey {
        case enabled, model, proxy
        case baseUrl = "base_url"
        case apiKeyVaultId = "api_key_vault_id"
        case targetLanguage = "target_language"
    }

    public init(
        enabled: Bool = false,
        baseUrl: String = "https://api.openai.com/v1",
        model: String = "gpt-4o-mini",
        apiKeyVaultId: String? = nil,
        targetLanguage: String = "zh-CN",
        proxy: String? = nil
    ) {
        self.enabled = enabled
        self.baseUrl = baseUrl
        self.model = model
        self.apiKeyVaultId = apiKeyVaultId
        self.targetLanguage = targetLanguage
        self.proxy = proxy
    }
}

public struct AppSettings: Codable, Sendable, Equatable {
    public var language: String
    public var blockRemoteImages: Bool
    public var defaultUndoWindowSecs: UInt64
    public var autoCopyOtp: Bool
    public var notificationsEnabled: Bool
    public var tempMailDomain: String
    public var ai: AiConfig

    enum CodingKeys: String, CodingKey {
        case language, ai
        case blockRemoteImages = "block_remote_images"
        case defaultUndoWindowSecs = "default_undo_window_secs"
        case autoCopyOtp = "auto_copy_otp"
        case notificationsEnabled = "notifications_enabled"
        case tempMailDomain = "temp_mail_domain"
    }

    public init(
        language: String = "system",
        blockRemoteImages: Bool = true,
        defaultUndoWindowSecs: UInt64 = 5,
        autoCopyOtp: Bool = false,
        notificationsEnabled: Bool = true,
        tempMailDomain: String = "temp.plume.local",
        ai: AiConfig = AiConfig()
    ) {
        self.language = language
        self.blockRemoteImages = blockRemoteImages
        self.defaultUndoWindowSecs = defaultUndoWindowSecs
        self.autoCopyOtp = autoCopyOtp
        self.notificationsEnabled = notificationsEnabled
        self.tempMailDomain = tempMailDomain
        self.ai = ai
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.language = try c.decodeIfPresent(String.self, forKey: .language) ?? "system"
        self.blockRemoteImages = try c.decodeIfPresent(Bool.self, forKey: .blockRemoteImages) ?? true
        self.defaultUndoWindowSecs = try c.decodeIfPresent(UInt64.self, forKey: .defaultUndoWindowSecs) ?? 5
        self.autoCopyOtp = try c.decodeIfPresent(Bool.self, forKey: .autoCopyOtp) ?? false
        self.notificationsEnabled = try c.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? true
        self.tempMailDomain = try c.decodeIfPresent(String.self, forKey: .tempMailDomain) ?? "temp.plume.local"
        self.ai = try c.decodeIfPresent(AiConfig.self, forKey: .ai) ?? AiConfig()
    }
}

public struct SmartFolderCounts: Codable, Sendable, Equatable {
    public var unifiedInbox: UInt64
    public var needsReply: UInt64
    public var followUp: UInt64
    public var snoozed: UInt64
    public var verificationCodes: UInt64
    public var starred: UInt64
    public var scheduled: UInt64
    public var drafts: UInt64
    public var tempMail: UInt64

    enum CodingKeys: String, CodingKey {
        case snoozed, starred, scheduled, drafts
        case unifiedInbox = "unified_inbox"
        case needsReply = "needs_reply"
        case followUp = "follow_up"
        case verificationCodes = "verification_codes"
        case tempMail = "temp_mail"
    }

    public static let zero = SmartFolderCounts(
        unifiedInbox: 0, needsReply: 0, followUp: 0, snoozed: 0,
        verificationCodes: 0, starred: 0, scheduled: 0, drafts: 0, tempMail: 0
    )
}

public struct DaemonStatus: Codable, Sendable {
    public var version: String
    public var pid: UInt32
    public var uptimeSecs: UInt64
    public var demoMode: Bool
    public var socketPath: String?
    public var httpListen: String?
    public var accountCount: Int
    public var totalUnread: UInt64
    public var smartCounts: SmartFolderCounts

    enum CodingKeys: String, CodingKey {
        case version, pid
        case uptimeSecs = "uptime_secs"
        case demoMode = "demo_mode"
        case socketPath = "socket_path"
        case httpListen = "http_listen"
        case accountCount = "account_count"
        case totalUnread = "total_unread"
        case smartCounts = "smart_counts"
    }
}

public struct AiSummaryResult: Codable, Sendable {
    public var tldr: String
    public var bulletPoints: [String]
    enum CodingKeys: String, CodingKey {
        case tldr
        case bulletPoints = "bullet_points"
    }
}

public struct AiTranslateResult: Codable, Sendable {
    public var targetLanguage: String
    public var translatedSubject: String
    public var translatedBody: String
    enum CodingKeys: String, CodingKey {
        case targetLanguage = "target_language"
        case translatedSubject = "translated_subject"
        case translatedBody = "translated_body"
    }
}

public struct AiTodoItem: Codable, Sendable, Identifiable {
    public var id: String { task }
    public var task: String
    public var dueHint: String?
    enum CodingKeys: String, CodingKey {
        case task
        case dueHint = "due_hint"
    }
}

public struct AiDraftReplyResult: Codable, Sendable {
    public var subject: String
    public var body: String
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

public struct AccountTestResult: Codable, Sendable {
    public var ok: Bool
    public var message: String
    public var foldersFound: Int
    enum CodingKeys: String, CodingKey {
        case ok, message
        case foldersFound = "folders_found"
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

public struct RpcError: Codable, Sendable, Error, LocalizedError {
    public var code: Int
    public var message: String
    public var errorDescription: String? { message }
}

public enum DaemonEvent: Sendable {
    case accountStateChanged(accountId: String, state: AccountSyncState, error: String?)
    case newMessage(MessageSummary)
    case verificationCodeDetected(OtpRecord)
    case messageUpdated(messageId: String, accountId: String)
    case outboxUpdated(OutboxItem)
    case snoozeExpired(messageId: String, accountId: String)
    case followUpDue(messageId: String, accountId: String, subject: String)
    case tempMailReceived(aliasId: String, message: TempMessage)
    case countsUpdated(totalUnread: UInt64, smartCounts: SmartFolderCounts)
    case heartbeat(Int64)
    case unknown

    public static func decode(from data: Data) -> DaemonEvent {
        struct TagOnly: Decodable { let type: String }
        guard let tag = try? JSONDecoder().decode(TagOnly.self, from: data) else {
            return .unknown
        }
        let decoder = JSONDecoder()
        switch tag.type {
        case "account_state_changed":
            struct P: Decodable { let account_id: String; let state: AccountSyncState; let error: String? }
            if let p = try? decoder.decode(P.self, from: data) {
                return .accountStateChanged(accountId: p.account_id, state: p.state, error: p.error)
            }
        case "new_message":
            struct P: Decodable { let message: MessageSummary }
            if let p = try? decoder.decode(P.self, from: data) { return .newMessage(p.message) }
        case "verification_code_detected":
            struct P: Decodable { let record: OtpRecord }
            if let p = try? decoder.decode(P.self, from: data) { return .verificationCodeDetected(p.record) }
        case "message_updated":
            struct P: Decodable { let message_id: String; let account_id: String }
            if let p = try? decoder.decode(P.self, from: data) {
                return .messageUpdated(messageId: p.message_id, accountId: p.account_id)
            }
        case "outbox_updated":
            struct P: Decodable { let item: OutboxItem }
            if let p = try? decoder.decode(P.self, from: data) { return .outboxUpdated(p.item) }
        case "snooze_expired":
            struct P: Decodable { let message_id: String; let account_id: String }
            if let p = try? decoder.decode(P.self, from: data) {
                return .snoozeExpired(messageId: p.message_id, accountId: p.account_id)
            }
        case "follow_up_due":
            struct P: Decodable { let message_id: String; let account_id: String; let subject: String }
            if let p = try? decoder.decode(P.self, from: data) {
                return .followUpDue(messageId: p.message_id, accountId: p.account_id, subject: p.subject)
            }
        case "temp_mail_received":
            struct P: Decodable { let alias_id: String; let message: TempMessage }
            if let p = try? decoder.decode(P.self, from: data) {
                return .tempMailReceived(aliasId: p.alias_id, message: p.message)
            }
        case "counts_updated":
            struct P: Decodable { let total_unread: UInt64; let smart_counts: SmartFolderCounts }
            if let p = try? decoder.decode(P.self, from: data) {
                return .countsUpdated(totalUnread: p.total_unread, smartCounts: p.smart_counts)
            }
        case "heartbeat":
            struct P: Decodable { let ts: Int64 }
            if let p = try? decoder.decode(P.self, from: data) { return .heartbeat(p.ts) }
        default:
            break
        }
        return .unknown
    }
}
