import Foundation

public enum AppAppearance: String, Codable, Sendable, CaseIterable, Identifiable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    public var id: String { rawValue }

    public static func from(code: String) -> AppAppearance {
        switch code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "light": .light
        case "dark": .dark
        default: .system
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("appearance.\(rawValue)", localeCode: localeCode)
    }
}

public struct PlumeLaunchOptions: Sendable, Equatable {
    public var language: AppLanguage?
    public var appearance: AppAppearance?
    public var smartFolder: SmartFolder?
    public var openSettingsTab: String?
    public var demoMode: Bool
    public var demoSyncing: Bool
    public var openCompose: Bool
    public var openPalette: Bool
    public var openTranslation: Bool
    public var openAi: Bool
    public var listDensity: ListDensity?
    public var initialSearchQuery: String?
    public var demoTriggerAiSearch: Bool
    public var snapshotOutPath: String?
    public var selectMessageId: String?
    public var openBriefing: Bool
    public var briefingTab: String?
    public var demoAskQuestion: String?
    public var inboxTab: InboxTriageFilter?
    public var expandThread: Bool
    public var openDossier: Bool
    public var readerZoom: Double?
    public var readerWidth: ReaderWidthMode?
    public var markReadDelay: MarkAsReadDelay?
    public var openQuickReply: Bool
    public var selectSubjectContains: String?
    public var openShortcuts: Bool

    public init(
        language: AppLanguage? = nil,
        appearance: AppAppearance? = nil,
        smartFolder: SmartFolder? = nil,
        openSettingsTab: String? = nil,
        demoMode: Bool = false,
        demoSyncing: Bool = false,
        openCompose: Bool = false,
        openPalette: Bool = false,
        openTranslation: Bool = false,
        openAi: Bool = false,
        listDensity: ListDensity? = nil,
        initialSearchQuery: String? = nil,
        demoTriggerAiSearch: Bool = false,
        snapshotOutPath: String? = nil,
        selectMessageId: String? = nil,
        openBriefing: Bool = false,
        briefingTab: String? = nil,
        demoAskQuestion: String? = nil,
        inboxTab: InboxTriageFilter? = nil,
        expandThread: Bool = false,
        openDossier: Bool = false,
        readerZoom: Double? = nil,
        readerWidth: ReaderWidthMode? = nil,
        markReadDelay: MarkAsReadDelay? = nil,
        openQuickReply: Bool = false,
        selectSubjectContains: String? = nil,
        openShortcuts: Bool = false
    ) {
        self.language = language
        self.appearance = appearance
        self.smartFolder = smartFolder
        self.openSettingsTab = openSettingsTab
        self.demoMode = demoMode
        self.demoSyncing = demoSyncing
        self.openCompose = openCompose
        self.openPalette = openPalette
        self.openTranslation = openTranslation
        self.openAi = openAi
        self.listDensity = listDensity
        self.initialSearchQuery = initialSearchQuery
        self.demoTriggerAiSearch = demoTriggerAiSearch
        self.snapshotOutPath = snapshotOutPath
        self.selectMessageId = selectMessageId
        self.openBriefing = openBriefing
        self.briefingTab = briefingTab
        self.demoAskQuestion = demoAskQuestion
        self.inboxTab = inboxTab
        self.expandThread = expandThread
        self.openDossier = openDossier
        self.readerZoom = readerZoom
        self.readerWidth = readerWidth
        self.markReadDelay = markReadDelay
        self.openQuickReply = openQuickReply
        self.selectSubjectContains = selectSubjectContains
        self.openShortcuts = openShortcuts
    }

    public static func parse(arguments: [String], environment: [String: String]) -> PlumeLaunchOptions {
        func value(flag: String, envKey: String) -> String? {
            if let idx = arguments.firstIndex(of: flag), idx + 1 < arguments.count {
                let raw = arguments[idx + 1].trimmingCharacters(in: .whitespacesAndNewlines)
                if !raw.isEmpty { return raw }
            }
            if let raw = environment[envKey]?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
                return raw
            }
            return nil
        }

        func boolFlag(_ flag: String, envKey: String) -> Bool {
            if arguments.contains(flag) { return true }
            if let raw = environment[envKey]?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
                return raw == "1" || raw == "true" || raw == "yes"
            }
            return false
        }

        let lang = value(flag: "--lang", envKey: "PLUME_LANG").map { AppLanguage.from(code: $0) }
        let appearance = value(flag: "--appearance", envKey: "PLUME_APPEARANCE").map { AppAppearance.from(code: $0) }

        let smartFolder: SmartFolder? = value(flag: "--view", envKey: "PLUME_VIEW").flatMap { raw in
            let norm = raw.lowercased().replacingOccurrences(of: "-", with: "_")
            if let direct = SmartFolder(rawValue: norm) { return direct }
            switch norm {
            case "inbox": return .unifiedInbox
            case "otp", "codes": return .verificationCodes
            case "tempmail", "temp": return .tempMail
            case "subs", "subscription": return .subscriptions
            case "attachment", "receipts": return .attachments
            case "followup", "followups": return .followUp
            case "needsreply", "reply": return .needsReply
            default: return nil
            }
        }

        let validTabs: Set<String> = ["general", "accounts", "rules", "connection", "privacy", "ai"]
        let openSettingsTab: String? = value(flag: "--open-settings", envKey: "PLUME_OPEN_SETTINGS").flatMap { raw in
            let norm = raw.lowercased()
            return validTabs.contains(norm) ? norm : nil
        }

        let demoMode = boolFlag("--demo", envKey: "PLUME_DEMO")
        let demoSyncing = boolFlag("--demo-syncing", envKey: "PLUME_DEMO_SYNCING")
        let openCompose = boolFlag("--open-compose", envKey: "PLUME_OPEN_COMPOSE")
        let openPalette = boolFlag("--open-palette", envKey: "PLUME_OPEN_PALETTE")
        let openTranslation = boolFlag("--open-translation", envKey: "PLUME_OPEN_TRANSLATION")
        let openAi = boolFlag("--open-ai", envKey: "PLUME_OPEN_AI")
        let listDensity = value(flag: "--density", envKey: "PLUME_DENSITY").flatMap { ListDensity.parseStrict(code: $0) }
        let initialSearchQuery = value(flag: "--search", envKey: "PLUME_SEARCH")
        let demoTriggerAiSearch = boolFlag("--demo-ai-search", envKey: "PLUME_DEMO_AI_SEARCH")
        let snapshotOutPath = value(flag: "--snapshot-out", envKey: "PLUME_SNAPSHOT_OUT")
        let selectMessageId = value(flag: "--select-message", envKey: "PLUME_SELECT_MESSAGE")
        let openBriefing = boolFlag("--open-briefing", envKey: "PLUME_OPEN_BRIEFING")
        let briefingTab: String? = value(flag: "--briefing-tab", envKey: "PLUME_BRIEFING_TAB").flatMap { raw in
            BriefingDrawerMode.from(raw: raw)?.rawValue
        }
        let demoAskQuestion = value(flag: "--demo-ask", envKey: "PLUME_DEMO_ASK")
        let inboxTab = value(flag: "--inbox-tab", envKey: "PLUME_INBOX_TAB").flatMap { InboxTriageFilter.from(raw: $0) }
        let expandThread = boolFlag("--expand-thread", envKey: "PLUME_EXPAND_THREAD")
        let openDossier = boolFlag("--open-dossier", envKey: "PLUME_OPEN_DOSSIER")
        let readerZoom = value(flag: "--reader-zoom", envKey: "PLUME_READER_ZOOM").flatMap { ReaderZoom.parseStrict(code: $0) }
        let readerWidth = value(flag: "--reader-width", envKey: "PLUME_READER_WIDTH").flatMap { ReaderWidthMode.parseStrict(code: $0) }
        let markReadDelay = value(flag: "--mark-read-delay", envKey: "PLUME_MARK_READ_DELAY").flatMap { MarkAsReadDelay.parseStrict(code: $0) }
        let openQuickReply = boolFlag("--open-quick-reply", envKey: "PLUME_OPEN_QUICK_REPLY")
        let selectSubjectContains = value(flag: "--select-subject-contains", envKey: "PLUME_SELECT_SUBJECT_CONTAINS")
        let openShortcuts = boolFlag("--open-shortcuts", envKey: "PLUME_OPEN_SHORTCUTS")

        return PlumeLaunchOptions(
            language: lang,
            appearance: appearance,
            smartFolder: smartFolder,
            openSettingsTab: openSettingsTab,
            demoMode: demoMode,
            demoSyncing: demoSyncing,
            openCompose: openCompose,
            openPalette: openPalette,
            openTranslation: openTranslation,
            openAi: openAi,
            listDensity: listDensity,
            initialSearchQuery: initialSearchQuery,
            demoTriggerAiSearch: demoTriggerAiSearch,
            snapshotOutPath: snapshotOutPath,
            selectMessageId: selectMessageId,
            openBriefing: openBriefing,
            briefingTab: briefingTab,
            demoAskQuestion: demoAskQuestion,
            inboxTab: inboxTab,
            expandThread: expandThread,
            openDossier: openDossier,
            readerZoom: readerZoom,
            readerWidth: readerWidth,
            markReadDelay: markReadDelay,
            openQuickReply: openQuickReply,
            selectSubjectContains: selectSubjectContains,
            openShortcuts: openShortcuts
        )
    }
}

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
    case subscriptions = "subscriptions"
    case attachments = "attachments"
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
        case .unifiedInbox: "tray.full"
        case .needsReply: "arrowshape.turn.up.left"
        case .followUp: "bell.badge"
        case .snoozed: "clock"
        case .verificationCodes: "key"
        case .starred: "star"
        case .scheduled: "calendar.badge.clock"
        case .drafts: "doc.text"
        case .sent: "paperplane"
        case .subscriptions: "newspaper"
        case .attachments: "paperclip"
        case .tempMail: "envelope.badge.shield.half.filled"
        case .archive: "archivebox"
        case .trash: "trash"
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

public struct OAuthAccountConfig: Codable, Sendable, Equatable {
    public var provider: String
    public var clientId: String
    public var clientSecretKey: String?
    public var tokenFile: String

    enum CodingKeys: String, CodingKey {
        case provider
        case clientId = "client_id"
        case clientSecretKey = "client_secret_key"
        case tokenFile = "token_file"
    }

    public init(provider: String, clientId: String, clientSecretKey: String? = nil, tokenFile: String) {
        self.provider = provider
        self.clientId = clientId
        self.clientSecretKey = clientSecretKey
        self.tokenFile = tokenFile
    }
}

public struct OAuthStartResult: Decodable, Sendable {
    public var sessionId: String
    public var authorizeUrl: String
    public var redirectUri: String
    public var userCode: String?
    public var verificationUri: String?
    public var expiresIn: UInt64?

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case authorizeUrl = "authorize_url"
        case redirectUri = "redirect_uri"
        case userCode = "user_code"
        case verificationUri = "verification_uri"
        case expiresIn = "expires_in"
    }
}

public struct OAuthSessionStatus: Decodable, Sendable {
    public var status: String
    public var tokenFile: String?
    public var expiresAtTs: Int64?
    public var error: String?

    enum CodingKeys: String, CodingKey {
        case status, error
        case tokenFile = "token_file"
        case expiresAtTs = "expires_at_ts"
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
    public var oauth: OAuthAccountConfig?
    public var signature: String?

    enum CodingKeys: String, CodingKey {
        case id, email, color, enabled, proxy, imap, smtp, oauth, signature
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
        jmapSessionUrl: String? = nil,
        oauth: OAuthAccountConfig? = nil,
        signature: String? = nil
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
        self.oauth = oauth
        self.signature = signature
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.displayName = try c.decode(String.self, forKey: .displayName)
        self.email = try c.decode(EmailAddress.self, forKey: .email)
        self.color = try c.decodeIfPresent(AccountColor.self, forKey: .color) ?? .blue
        self.protocolType = try c.decodeIfPresent(AccountProtocol.self, forKey: .protocolType) ?? .imapSmtp
        self.enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        self.proxy = try c.decodeIfPresent(String.self, forKey: .proxy)
        self.syncOnStart = try c.decodeIfPresent(Bool.self, forKey: .syncOnStart) ?? true
        self.imap = try c.decodeIfPresent(ImapConfig.self, forKey: .imap)
        self.smtp = try c.decodeIfPresent(SmtpConfig.self, forKey: .smtp)
        self.jmapSessionUrl = try c.decodeIfPresent(String.self, forKey: .jmapSessionUrl)
        self.oauth = try c.decodeIfPresent(OAuthAccountConfig.self, forKey: .oauth)
        self.signature = try c.decodeIfPresent(String.self, forKey: .signature)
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
    public var signature: String?
    public var state: AccountSyncState
    public var unreadCount: UInt64
    public var lastSyncTs: Int64?
    public var lastError: String?

    enum CodingKeys: String, CodingKey {
        case id, email, color, enabled, proxy, signature, state
        case displayName = "display_name"
        case protocolType = "protocol"
        case unreadCount = "unread_count"
        case lastSyncTs = "last_sync_ts"
        case lastError = "last_error"
    }

    public init(
        id: String,
        displayName: String,
        email: EmailAddress,
        color: AccountColor,
        protocolType: AccountProtocol,
        enabled: Bool,
        proxy: String? = nil,
        signature: String? = nil,
        state: AccountSyncState,
        unreadCount: UInt64,
        lastSyncTs: Int64? = nil,
        lastError: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.email = email
        self.color = color
        self.protocolType = protocolType
        self.enabled = enabled
        self.proxy = proxy
        self.signature = signature
        self.state = state
        self.unreadCount = unreadCount
        self.lastSyncTs = lastSyncTs
        self.lastError = lastError
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.displayName = try c.decode(String.self, forKey: .displayName)
        self.email = try c.decode(EmailAddress.self, forKey: .email)
        self.color = try c.decode(AccountColor.self, forKey: .color)
        self.protocolType = try c.decode(AccountProtocol.self, forKey: .protocolType)
        self.enabled = try c.decode(Bool.self, forKey: .enabled)
        self.proxy = try c.decodeIfPresent(String.self, forKey: .proxy)
        self.signature = try c.decodeIfPresent(String.self, forKey: .signature)
        self.state = try c.decode(AccountSyncState.self, forKey: .state)
        self.unreadCount = try c.decode(UInt64.self, forKey: .unreadCount)
        self.lastSyncTs = try c.decodeIfPresent(Int64.self, forKey: .lastSyncTs)
        self.lastError = try c.decodeIfPresent(String.self, forKey: .lastError)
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

public enum AiBackend: String, Codable, Sendable, CaseIterable, Identifiable {
    case api = "api"
    case cli = "cli"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("settings.ai.backend.\(rawValue)", localeCode: localeCode)
    }
}

public enum OpenAiProtocol: String, Codable, Sendable, CaseIterable, Identifiable {
    case auto = "auto"
    case chatCompletions = "chat_completions"
    case responses = "responses"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("settings.ai.protocol.\(rawValue)", localeCode: localeCode)
    }
}

public enum ReasoningEffort: String, Codable, Sendable, CaseIterable, Identifiable {
    case defaultValue = "default"
    case none = "none"
    case low = "low"
    case medium = "medium"
    case high = "high"
    case xhigh = "xhigh"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("settings.ai.reasoning.\(rawValue)", localeCode: localeCode)
    }
}

public enum AiCliPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case agy = "agy"
    case codex = "codex"
    case custom = "custom"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("settings.ai.cli_preset.\(rawValue)", localeCode: localeCode)
    }
}

public enum AiCliProtocol: String, Codable, Sendable, CaseIterable, Identifiable {
    case acpFirst = "acp_first"
    case acp = "acp"
    case headless = "headless"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("settings.ai.cli_protocol.\(rawValue)", localeCode: localeCode)
    }
}

public enum AiOutputLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case followTarget = "follow_target"
    case auto = "auto"
    case zhHans = "zh-CN"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case fr = "fr"
    case de = "de"
    case es = "es"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .followTarget:
            return L10n.string("settings.ai.output_language.follow_target", localeCode: localeCode)
        case .auto:
            return L10n.string("settings.ai.output_language.auto", localeCode: localeCode)
        case .zhHans: return "简体中文"
        case .en: return "English"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .fr: return "Français"
        case .de: return "Deutsch"
        case .es: return "Español"
        }
    }

    public static func from(code: String) -> AiOutputLanguage {
        let norm = code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if norm.isEmpty || norm == "follow-target" || norm == "follow_target" {
            return .followTarget
        }
        if norm == "auto" {
            return .auto
        }
        if norm == "zh" || norm.hasPrefix("zh-cn") || norm.hasPrefix("zh-hans") {
            return .zhHans
        }
        if norm == "en" || norm.hasPrefix("en-") {
            return .en
        }
        if norm == "ja" || norm.hasPrefix("ja-") {
            return .ja
        }
        if norm == "ko" || norm.hasPrefix("ko-") {
            return .ko
        }
        if norm == "fr" || norm.hasPrefix("fr-") {
            return .fr
        }
        if norm == "de" || norm.hasPrefix("de-") {
            return .de
        }
        if norm == "es" || norm.hasPrefix("es-") {
            return .es
        }
        return .followTarget
    }
}

public struct AiModelInfo: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let ownedBy: String?

    enum CodingKeys: String, CodingKey {
        case id
        case ownedBy = "owned_by"
    }

    public init(id: String, ownedBy: String? = nil) {
        self.id = id
        self.ownedBy = ownedBy
    }
}

public struct AiListModelsResult: Codable, Sendable, Equatable {
    public let models: [AiModelInfo]
}

public struct AiCliInfo: Codable, Sendable, Equatable, Identifiable {
    public let preset: AiCliPreset
    public let name: String
    public let binaryName: String
    public let path: String?
    public let available: Bool
    public let acpAvailable: Bool
    public let acpPath: String?

    public var id: String { preset.rawValue }

    enum CodingKeys: String, CodingKey {
        case preset, name, path, available
        case binaryName = "binary_name"
        case acpAvailable = "acp_available"
        case acpPath = "acp_path"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.preset = try c.decode(AiCliPreset.self, forKey: .preset)
        self.name = try c.decode(String.self, forKey: .name)
        self.binaryName = try c.decode(String.self, forKey: .binaryName)
        self.path = try c.decodeIfPresent(String.self, forKey: .path)
        self.available = try c.decode(Bool.self, forKey: .available)
        self.acpAvailable = try c.decodeIfPresent(Bool.self, forKey: .acpAvailable) ?? false
        self.acpPath = try c.decodeIfPresent(String.self, forKey: .acpPath)
    }
}

public struct AiTestResult: Codable, Sendable, Equatable {
    public let ok: Bool
    public let message: String
    public let protocolUsed: String?
    public let latencyMs: UInt64

    enum CodingKeys: String, CodingKey {
        case ok, message
        case protocolUsed = "protocol_used"
        case latencyMs = "latency_ms"
    }
}

public struct AiConfig: Codable, Sendable, Equatable {
    public var enabled: Bool
    public var backend: AiBackend
    public var apiProtocol: OpenAiProtocol
    public var reasoningEffort: ReasoningEffort
    public var baseUrl: String
    public var model: String
    public var apiKeyVaultId: String?
    public var cliPreset: AiCliPreset
    public var cliProtocol: AiCliProtocol
    public var cliCommand: String
    public var cliModel: String
    public var cliTimeoutSecs: UInt64
    public var targetLanguage: String
    public var outputLanguage: String
    public var autoSummarize: Bool
    public var proxy: String?

    enum CodingKeys: String, CodingKey {
        case enabled, backend, model, proxy
        case apiProtocol = "api_protocol"
        case reasoningEffort = "reasoning_effort"
        case baseUrl = "base_url"
        case apiKeyVaultId = "api_key_vault_id"
        case cliPreset = "cli_preset"
        case cliProtocol = "cli_protocol"
        case cliCommand = "cli_command"
        case cliModel = "cli_model"
        case cliTimeoutSecs = "cli_timeout_secs"
        case targetLanguage = "target_language"
        case outputLanguage = "output_language"
        case autoSummarize = "auto_summarize"
    }

    public init(
        enabled: Bool = false,
        backend: AiBackend = .api,
        apiProtocol: OpenAiProtocol = .auto,
        reasoningEffort: ReasoningEffort = .defaultValue,
        baseUrl: String = "https://api.openai.com/v1",
        model: String = "gpt-4o-mini",
        apiKeyVaultId: String? = nil,
        cliPreset: AiCliPreset = .agy,
        cliProtocol: AiCliProtocol = .acpFirst,
        cliCommand: String = "",
        cliModel: String = "",
        cliTimeoutSecs: UInt64 = 90,
        targetLanguage: String = "zh-CN",
        outputLanguage: String = "follow_target",
        autoSummarize: Bool = false,
        proxy: String? = nil
    ) {
        self.enabled = enabled
        self.backend = backend
        self.apiProtocol = apiProtocol
        self.reasoningEffort = reasoningEffort
        self.baseUrl = baseUrl
        self.model = model
        self.apiKeyVaultId = apiKeyVaultId
        self.cliPreset = cliPreset
        self.cliProtocol = cliProtocol
        self.cliCommand = cliCommand
        self.cliModel = cliModel
        self.cliTimeoutSecs = cliTimeoutSecs
        self.targetLanguage = targetLanguage
        self.outputLanguage = outputLanguage
        self.autoSummarize = autoSummarize
        self.proxy = proxy
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        self.backend = try c.decodeIfPresent(AiBackend.self, forKey: .backend) ?? .api
        self.apiProtocol = try c.decodeIfPresent(OpenAiProtocol.self, forKey: .apiProtocol) ?? .auto
        self.reasoningEffort = try c.decodeIfPresent(ReasoningEffort.self, forKey: .reasoningEffort) ?? .defaultValue
        self.baseUrl = try c.decodeIfPresent(String.self, forKey: .baseUrl) ?? "https://api.openai.com/v1"
        self.model = try c.decodeIfPresent(String.self, forKey: .model) ?? "gpt-4o-mini"
        self.apiKeyVaultId = try c.decodeIfPresent(String.self, forKey: .apiKeyVaultId)
        self.cliPreset = try c.decodeIfPresent(AiCliPreset.self, forKey: .cliPreset) ?? .agy
        self.cliProtocol = try c.decodeIfPresent(AiCliProtocol.self, forKey: .cliProtocol) ?? .acpFirst
        self.cliCommand = try c.decodeIfPresent(String.self, forKey: .cliCommand) ?? ""
        self.cliModel = try c.decodeIfPresent(String.self, forKey: .cliModel) ?? ""
        self.cliTimeoutSecs = try c.decodeIfPresent(UInt64.self, forKey: .cliTimeoutSecs) ?? 90
        self.targetLanguage = try c.decodeIfPresent(String.self, forKey: .targetLanguage) ?? "zh-CN"
        self.outputLanguage = try c.decodeIfPresent(String.self, forKey: .outputLanguage) ?? "follow_target"
        self.autoSummarize = try c.decodeIfPresent(Bool.self, forKey: .autoSummarize) ?? false
        self.proxy = try c.decodeIfPresent(String.self, forKey: .proxy)
    }
}

public struct AppSettings: Codable, Sendable, Equatable {
    public var language: String
    public var blockRemoteImages: Bool
    public var defaultUndoWindowSecs: UInt64
    public var autoCopyOtp: Bool
    public var notificationsEnabled: Bool
    public var imapIdleEnabled: Bool
    public var backgroundSyncIntervalSecs: UInt64
    public var tempMailDomain: String
    public var ai: AiConfig

    enum CodingKeys: String, CodingKey {
        case language, ai
        case blockRemoteImages = "block_remote_images"
        case defaultUndoWindowSecs = "default_undo_window_secs"
        case autoCopyOtp = "auto_copy_otp"
        case notificationsEnabled = "notifications_enabled"
        case imapIdleEnabled = "imap_idle_enabled"
        case backgroundSyncIntervalSecs = "background_sync_interval_secs"
        case tempMailDomain = "temp_mail_domain"
    }

    public init(
        language: String = "system",
        blockRemoteImages: Bool = true,
        defaultUndoWindowSecs: UInt64 = 5,
        autoCopyOtp: Bool = false,
        notificationsEnabled: Bool = true,
        imapIdleEnabled: Bool = true,
        backgroundSyncIntervalSecs: UInt64 = 60,
        tempMailDomain: String = "temp.plume.local",
        ai: AiConfig = AiConfig()
    ) {
        self.language = language
        self.blockRemoteImages = blockRemoteImages
        self.defaultUndoWindowSecs = defaultUndoWindowSecs
        self.autoCopyOtp = autoCopyOtp
        self.notificationsEnabled = notificationsEnabled
        self.imapIdleEnabled = imapIdleEnabled
        self.backgroundSyncIntervalSecs = backgroundSyncIntervalSecs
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
        self.imapIdleEnabled = try c.decodeIfPresent(Bool.self, forKey: .imapIdleEnabled) ?? true
        self.backgroundSyncIntervalSecs = try c.decodeIfPresent(UInt64.self, forKey: .backgroundSyncIntervalSecs) ?? 60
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
    public var subscriptions: Int
    public var attachments: UInt64
    public var inboxPrimary: Int
    public var inboxVip: Int
    public var inboxUpdates: Int
    public var inboxPromotions: Int
    public var inboxNewsletters: Int

    public var inboxNoiseCount: Int {
        inboxPromotions + inboxNewsletters
    }

    enum CodingKeys: String, CodingKey {
        case snoozed, starred, scheduled, drafts, subscriptions, attachments
        case unifiedInbox = "unified_inbox"
        case needsReply = "needs_reply"
        case followUp = "follow_up"
        case verificationCodes = "verification_codes"
        case tempMail = "temp_mail"
        case inboxPrimary = "inbox_primary"
        case inboxVip = "inbox_vip"
        case inboxUpdates = "inbox_updates"
        case inboxPromotions = "inbox_promotions"
        case inboxNewsletters = "inbox_newsletters"
    }

    public init(
        unifiedInbox: UInt64,
        needsReply: UInt64,
        followUp: UInt64,
        snoozed: UInt64,
        verificationCodes: UInt64,
        starred: UInt64,
        scheduled: UInt64,
        drafts: UInt64,
        tempMail: UInt64,
        subscriptions: Int = 0,
        attachments: UInt64 = 0,
        inboxPrimary: Int = 0,
        inboxVip: Int = 0,
        inboxUpdates: Int = 0,
        inboxPromotions: Int = 0,
        inboxNewsletters: Int = 0
    ) {
        self.unifiedInbox = unifiedInbox
        self.needsReply = needsReply
        self.followUp = followUp
        self.snoozed = snoozed
        self.verificationCodes = verificationCodes
        self.starred = starred
        self.scheduled = scheduled
        self.drafts = drafts
        self.tempMail = tempMail
        self.subscriptions = subscriptions
        self.attachments = attachments
        self.inboxPrimary = inboxPrimary
        self.inboxVip = inboxVip
        self.inboxUpdates = inboxUpdates
        self.inboxPromotions = inboxPromotions
        self.inboxNewsletters = inboxNewsletters
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.unifiedInbox = try c.decode(UInt64.self, forKey: .unifiedInbox)
        self.needsReply = try c.decode(UInt64.self, forKey: .needsReply)
        self.followUp = try c.decode(UInt64.self, forKey: .followUp)
        self.snoozed = try c.decode(UInt64.self, forKey: .snoozed)
        self.verificationCodes = try c.decode(UInt64.self, forKey: .verificationCodes)
        self.starred = try c.decode(UInt64.self, forKey: .starred)
        self.scheduled = try c.decode(UInt64.self, forKey: .scheduled)
        self.drafts = try c.decode(UInt64.self, forKey: .drafts)
        self.tempMail = try c.decode(UInt64.self, forKey: .tempMail)
        self.subscriptions = try c.decodeIfPresent(Int.self, forKey: .subscriptions) ?? 0
        self.attachments = try c.decodeIfPresent(UInt64.self, forKey: .attachments) ?? 0
        self.inboxPrimary = try c.decodeIfPresent(Int.self, forKey: .inboxPrimary) ?? 0
        self.inboxVip = try c.decodeIfPresent(Int.self, forKey: .inboxVip) ?? 0
        self.inboxUpdates = try c.decodeIfPresent(Int.self, forKey: .inboxUpdates) ?? 0
        self.inboxPromotions = try c.decodeIfPresent(Int.self, forKey: .inboxPromotions) ?? 0
        self.inboxNewsletters = try c.decodeIfPresent(Int.self, forKey: .inboxNewsletters) ?? 0
    }

    public static let zero = SmartFolderCounts(
        unifiedInbox: 0, needsReply: 0, followUp: 0, snoozed: 0,
        verificationCodes: 0, starred: 0, scheduled: 0, drafts: 0, tempMail: 0,
        subscriptions: 0, attachments: 0, inboxPrimary: 0, inboxVip: 0, inboxUpdates: 0,
        inboxPromotions: 0, inboxNewsletters: 0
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

public struct AiSummaryResult: Codable, Sendable, Equatable {
    public var tldr: String
    public var bulletPoints: [String]
    enum CodingKeys: String, CodingKey {
        case tldr
        case bulletPoints = "bullet_points"
    }

    public init(tldr: String, bulletPoints: [String]) {
        self.tldr = tldr
        self.bulletPoints = bulletPoints
    }
}

public struct AiSummarizeStreamResult: Codable, Sendable, Equatable {
    public var streamId: String
    public var cached: AiSummaryResult?

    enum CodingKeys: String, CodingKey {
        case streamId = "stream_id"
        case cached
    }

    public init(streamId: String, cached: AiSummaryResult? = nil) {
        self.streamId = streamId
        self.cached = cached
    }
}

public struct AiDraftReplyStreamResult: Codable, Sendable, Equatable {
    public var streamId: String
    public var subject: String

    enum CodingKeys: String, CodingKey {
        case streamId = "stream_id"
        case subject
    }

    public init(streamId: String, subject: String) {
        self.streamId = streamId
        self.subject = subject
    }
}

public enum ComposePolishStyle: String, Codable, Sendable, CaseIterable, Identifiable {
    case clarity
    case professional
    case concise
    case polite

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .clarity: "sparkles"
        case .professional: "briefcase"
        case .concise: "text.alignleft"
        case .polite: "heart.text.square"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("compose.polish.style.\(rawValue)", localeCode: localeCode)
    }
}

public struct AiPolishTextStreamResult: Codable, Sendable, Equatable {
    public var streamId: String

    enum CodingKeys: String, CodingKey {
        case streamId = "stream_id"
    }

    public init(streamId: String) {
        self.streamId = streamId
    }
}

/// Incrementally parses optional `SUBJECT: ...\n---\n<body>` formatting while streaming polish output.
public enum ComposePolishStreamParser {
    public static func parse(_ raw: String, includeSubject: Bool) -> (subject: String?, body: String) {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: nl)...])
            }
            if text.hasSuffix("```") {
                text = String(text.dropLast(3))
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard includeSubject else {
            return (nil, text)
        }

        let lines = text.components(separatedBy: "\n")
        guard let first = lines.first else {
            return (nil, text)
        }
        let trimmedFirst = first.trimmingCharacters(in: .whitespaces)
        let prefixes = ["SUBJECT:", "Subject:", "主题：", "主题:"]
        if let matched = prefixes.first(where: { trimmedFirst.hasPrefix($0) }) {
            let subj = trimmedFirst.dropFirst(matched.count).trimmingCharacters(in: .whitespaces)
            let rest = Array(lines.dropFirst())
            if let sepIdx = rest.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) {
                let body = rest[(sepIdx + 1)...].joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return (subj.isEmpty ? nil : subj, body)
            }
            // Still streaming the subject/separator header before body starts
            let trailing = rest.filter { $0.trimmingCharacters(in: .whitespaces) != "---" }
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (subj.isEmpty ? nil : subj, trailing)
        }
        // Avoid flashing a partial "SUBJ" prefix while the very first token streams in
        if lines.count == 1 && "SUBJECT:".hasPrefix(trimmedFirst.uppercased()) {
            return (nil, "")
        }
        return (nil, text)
    }
}

public struct AiCancelStreamResult: Codable, Sendable, Equatable {
    public var canceled: Bool

    public init(canceled: Bool) {
        self.canceled = canceled
    }
}

public enum AiStreamingSummaryParser {
    public static func parse(_ raw: String) -> AiSummaryResult {
        let cleaned = stripCodeFences(raw)
        if cleaned.hasPrefix("{"),
           let data = cleaned.data(using: .utf8),
           let parsed = try? JSONDecoder().decode(AiSummaryResult.self, from: data) {
            return parsed
        }

        let lines = cleaned
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard let firstLine = lines.first else {
            return AiSummaryResult(tldr: "", bulletPoints: [])
        }

        let tldr = stripTldrPrefix(firstLine)
        var bullets: [String] = []
        for line in lines.dropFirst() {
            let candidate = (stripBulletPrefix(line) ?? line).trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidate.isEmpty {
                bullets.append(candidate)
            }
        }
        return AiSummaryResult(tldr: tldr, bulletPoints: bullets)
    }

    private static func stripCodeFences(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let inner: String
        if trimmed.hasPrefix("```json") {
            inner = String(trimmed.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if trimmed.hasPrefix("```") {
            inner = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            return trimmed
        }
        if inner.hasSuffix("```") {
            return String(inner.dropLast(3)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return inner
    }

    private static func stripTldrPrefix(_ line: String) -> String {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["摘要：", "摘要:"] {
            if trimmed.hasPrefix(prefix) {
                return String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        let lower = trimmed.lowercased()
        for prefix in ["tl;dr:", "tl;dr：", "tldr:", "tldr："] {
            if lower.hasPrefix(prefix) {
                return String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return trimmed
    }

    private static func stripBulletPrefix(_ line: String) -> String? {
        if line.hasPrefix("- ") {
            return String(line.dropFirst(2))
        }
        if line.hasPrefix("* ") {
            return String(line.dropFirst(2))
        }
        if line.hasPrefix("• ") {
            return String(line.dropFirst(2))
        }
        if line == "-" || line == "*" || line == "•" {
            return ""
        }
        // Numbered list prefixes: `1. `, `2) `, `1、` (or partial marker-only `1.` / `2)` / `1、`)
        var idx = line.startIndex
        var digitCount = 0
        while idx < line.endIndex, let ascii = line[idx].asciiValue, ascii >= 48 && ascii <= 57 {
            idx = line.index(after: idx)
            digitCount += 1
        }
        if digitCount > 0 && digitCount <= 3 {
            let afterDigits = line[idx...]
            if afterDigits.hasPrefix(". ") {
                return String(afterDigits.dropFirst(2))
            }
            if afterDigits.hasPrefix(") ") {
                return String(afterDigits.dropFirst(2))
            }
            if afterDigits.hasPrefix("、") {
                return String(afterDigits.dropFirst(1))
            }
            if afterDigits == "." || afterDigits == ")" {
                return ""
            }
        }
        return nil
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

    public init(targetLanguage: String, translatedSubject: String, translatedBody: String) {
        self.targetLanguage = targetLanguage
        self.translatedSubject = translatedSubject
        self.translatedBody = translatedBody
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

    public init(task: String, dueHint: String? = nil) {
        self.task = task
        self.dueHint = dueHint
    }
}

public struct AiDraftReplyResult: Codable, Sendable, Equatable {
    public var subject: String
    public var body: String

    public init(subject: String, body: String) {
        self.subject = subject
        self.body = body
    }
}

public struct AiClassifyMessageResult: Codable, Sendable, Equatable {
    public var message: MessageSummary
    public var category: MailCategory
    public var reason: String

    public init(message: MessageSummary, category: MailCategory, reason: String) {
        self.message = message
        self.category = category
        self.reason = reason
    }
}

public enum SubscriptionFilter: String, CaseIterable, Identifiable, Sendable, Hashable {
    case all
    case inactive
    case unsubscribed

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("subscriptions.filter.\(rawValue)", localeCode: localeCode)
    }
}

public struct SubscriptionSenderSummary: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: String { senderAddr }
    public var senderAddr: String
    public var senderName: String?
    public var accountId: String
    public var category: MailCategory
    public var totalCount: UInt64
    public var recent30dCount: UInt64
    public var unreadCount: UInt64
    public var readRatePct: UInt8
    public var isInactive: Bool
    public var latestMessageId: String
    public var latestSubject: String
    public var latestDateTs: Int64
    public var unsubscribeUrl: String?
    public var unsubscribeMailto: String?
    public var unsubscribeOneClick: Bool
    public var unsubscribedAtTs: Int64?

    public var displayName: String {
        if let name = senderName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            return name
        }
        return senderAddr
    }

    public var isUnsubscribed: Bool {
        unsubscribedAtTs != nil
    }

    public var hasUnsubscribeAction: Bool {
        unsubscribeUrl != nil || unsubscribeMailto != nil
    }

    public var latestDate: Date {
        Date(timeIntervalSince1970: TimeInterval(latestDateTs))
    }

    enum CodingKeys: String, CodingKey {
        case category
        case senderAddr = "sender_addr"
        case senderName = "sender_name"
        case accountId = "account_id"
        case totalCount = "total_count"
        case recent30dCount = "recent_30d_count"
        case unreadCount = "unread_count"
        case readRatePct = "read_rate_pct"
        case isInactive = "is_inactive"
        case latestMessageId = "latest_message_id"
        case latestSubject = "latest_subject"
        case latestDateTs = "latest_date_ts"
        case unsubscribeUrl = "unsubscribe_url"
        case unsubscribeMailto = "unsubscribe_mailto"
        case unsubscribeOneClick = "unsubscribe_one_click"
        case unsubscribedAtTs = "unsubscribed_at_ts"
    }

    public init(
        senderAddr: String,
        senderName: String? = nil,
        accountId: String,
        category: MailCategory = .newsletters,
        totalCount: UInt64,
        recent30dCount: UInt64,
        unreadCount: UInt64,
        readRatePct: UInt8,
        isInactive: Bool,
        latestMessageId: String,
        latestSubject: String,
        latestDateTs: Int64,
        unsubscribeUrl: String? = nil,
        unsubscribeMailto: String? = nil,
        unsubscribeOneClick: Bool = false,
        unsubscribedAtTs: Int64? = nil
    ) {
        self.senderAddr = senderAddr
        self.senderName = senderName
        self.accountId = accountId
        self.category = category
        self.totalCount = totalCount
        self.recent30dCount = recent30dCount
        self.unreadCount = unreadCount
        self.readRatePct = readRatePct
        self.isInactive = isInactive
        self.latestMessageId = latestMessageId
        self.latestSubject = latestSubject
        self.latestDateTs = latestDateTs
        self.unsubscribeUrl = unsubscribeUrl
        self.unsubscribeMailto = unsubscribeMailto
        self.unsubscribeOneClick = unsubscribeOneClick
        self.unsubscribedAtTs = unsubscribedAtTs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.senderAddr = try c.decode(String.self, forKey: .senderAddr)
        self.senderName = try c.decodeIfPresent(String.self, forKey: .senderName)
        self.accountId = try c.decode(String.self, forKey: .accountId)
        self.category = try c.decodeIfPresent(MailCategory.self, forKey: .category) ?? .newsletters
        self.totalCount = try c.decode(UInt64.self, forKey: .totalCount)
        self.recent30dCount = try c.decode(UInt64.self, forKey: .recent30dCount)
        self.unreadCount = try c.decode(UInt64.self, forKey: .unreadCount)
        self.readRatePct = try c.decode(UInt8.self, forKey: .readRatePct)
        self.isInactive = try c.decode(Bool.self, forKey: .isInactive)
        self.latestMessageId = try c.decode(String.self, forKey: .latestMessageId)
        self.latestSubject = try c.decode(String.self, forKey: .latestSubject)
        self.latestDateTs = try c.decode(Int64.self, forKey: .latestDateTs)
        self.unsubscribeUrl = try c.decodeIfPresent(String.self, forKey: .unsubscribeUrl)
        self.unsubscribeMailto = try c.decodeIfPresent(String.self, forKey: .unsubscribeMailto)
        self.unsubscribeOneClick = try c.decodeIfPresent(Bool.self, forKey: .unsubscribeOneClick) ?? false
        self.unsubscribedAtTs = try c.decodeIfPresent(Int64.self, forKey: .unsubscribedAtTs)
    }
}

public struct SubscriptionUnsubscribeResult: Codable, Sendable, Equatable {
    public var status: String
    public var senderAddr: String
    public var targetUrl: String?
    public var targetMailto: String?
    public var archivedCount: UInt64
    public var unsubscribedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case status
        case senderAddr = "sender_addr"
        case targetUrl = "target_url"
        case targetMailto = "target_mailto"
        case archivedCount = "archived_count"
        case unsubscribedAtTs = "unsubscribed_at_ts"
    }

    public init(
        status: String,
        senderAddr: String,
        targetUrl: String? = nil,
        targetMailto: String? = nil,
        archivedCount: UInt64 = 0,
        unsubscribedAtTs: Int64
    ) {
        self.status = status
        self.senderAddr = senderAddr
        self.targetUrl = targetUrl
        self.targetMailto = targetMailto
        self.archivedCount = archivedCount
        self.unsubscribedAtTs = unsubscribedAtTs
    }

    public func validatedHttpsOpenUrl() -> URL? {
        guard let raw = targetUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              !raw.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F })
        else { return nil }
        guard let components = URLComponents(string: raw),
              components.scheme?.lowercased() == "https",
              components.user == nil,
              components.password == nil,
              let rawHost = components.host
        else { return nil }
        let host = rawHost.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !host.isEmpty,
              host != "localhost",
              !host.hasSuffix(".localhost"),
              !host.hasSuffix(".local"),
              !host.hasSuffix(".internal")
        else { return nil }
        return components.url ?? URL(string: raw)
    }

    public func validatedMailtoRecipient() -> String? {
        guard let raw = targetMailto,
              !raw.isEmpty,
              !raw.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F })
        else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let afterScheme: String
        if trimmed.lowercased().hasPrefix("mailto:") {
            afterScheme = String(trimmed.dropFirst("mailto:".count))
        } else {
            afterScheme = trimmed
        }
        let rawPath = afterScheme.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        guard let decoded = rawPath.removingPercentEncoding else { return nil }
        guard !decoded.isEmpty,
              !decoded.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }),
              !decoded.contains(where: { $0.isWhitespace || $0 == "," || $0 == ";" })
        else { return nil }
        guard AccountOnboardingHelper.isValidEmail(decoded) else { return nil }
        return decoded
    }
}

public struct SubscriptionArchiveSenderResult: Codable, Sendable, Equatable {
    public var senderAddr: String
    public var archivedCount: UInt64

    enum CodingKeys: String, CodingKey {
        case senderAddr = "sender_addr"
        case archivedCount = "archived_count"
    }

    public init(senderAddr: String, archivedCount: UInt64) {
        self.senderAddr = senderAddr
        self.archivedCount = archivedCount
    }
}

public struct AiSubscriptionDigestItem: Codable, Sendable, Identifiable, Equatable {
    public var id: String { messageId }
    public var messageId: String
    public var senderName: String
    public var subject: String
    public var takeaway: String

    enum CodingKeys: String, CodingKey {
        case subject, takeaway
        case messageId = "message_id"
        case senderName = "sender_name"
    }

    public init(messageId: String, senderName: String, subject: String, takeaway: String) {
        self.messageId = messageId
        self.senderName = senderName
        self.subject = subject
        self.takeaway = takeaway
    }
}

public struct AiDigestSubscriptionsResult: Codable, Sendable, Equatable {
    public var headline: String
    public var items: [AiSubscriptionDigestItem]
    public var generatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case headline, items
        case generatedAtTs = "generated_at_ts"
    }

    public init(headline: String, items: [AiSubscriptionDigestItem], generatedAtTs: Int64) {
        self.headline = headline
        self.items = items
        self.generatedAtTs = generatedAtTs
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
    case syncProgress(
        accountId: String,
        folder: String,
        synced: Int,
        folderDisplayName: String?,
        completedFolders: Int?,
        totalFolders: Int?,
        phase: String?
    )
    case newMessage(MessageSummary)
    case verificationCodeDetected(OtpRecord)
    case messageUpdated(messageId: String, accountId: String)
    case outboxUpdated(OutboxItem)
    case offlineQueueUpdated(OfflineQueueSnapshot)
    case snoozeExpired(messageId: String, accountId: String, subject: String?)
    case followUpDue(messageId: String, accountId: String, subject: String)
    case tempMailReceived(aliasId: String, message: TempMessage)
    case countsUpdated(totalUnread: UInt64, smartCounts: SmartFolderCounts)
    case aiStreamDelta(streamId: String, messageId: String, kind: String, delta: String)
    case aiStreamCompleted(
        streamId: String,
        messageId: String,
        kind: String,
        summaryResult: AiSummaryResult?,
        draftResult: AiDraftReplyResult?
    )
    case aiStreamError(streamId: String, messageId: String, kind: String, error: String, canceled: Bool)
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
        case "sync_progress":
            struct P: Decodable {
                let account_id: String
                let folder: String
                let synced: Int
                let folder_display_name: String?
                let completed_folders: Int?
                let total_folders: Int?
                let phase: String?
            }
            if let p = try? decoder.decode(P.self, from: data) {
                return .syncProgress(
                    accountId: p.account_id,
                    folder: p.folder,
                    synced: p.synced,
                    folderDisplayName: p.folder_display_name,
                    completedFolders: p.completed_folders,
                    totalFolders: p.total_folders,
                    phase: p.phase
                )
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
        case "offline_queue_updated":
            struct P: Decodable { let snapshot: OfflineQueueSnapshot }
            if let p = try? decoder.decode(P.self, from: data) {
                return .offlineQueueUpdated(p.snapshot)
            }
        case "snooze_expired":
            struct P: Decodable { let message_id: String; let account_id: String; let subject: String? }
            if let p = try? decoder.decode(P.self, from: data) {
                return .snoozeExpired(messageId: p.message_id, accountId: p.account_id, subject: p.subject)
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
        case "ai_stream_delta":
            struct P: Decodable {
                let stream_id: String
                let message_id: String
                let kind: String
                let delta: String
            }
            if let p = try? decoder.decode(P.self, from: data) {
                return .aiStreamDelta(
                    streamId: p.stream_id,
                    messageId: p.message_id,
                    kind: p.kind,
                    delta: p.delta
                )
            }
        case "ai_stream_completed":
            struct Meta: Decodable {
                let stream_id: String
                let message_id: String
                let kind: String
            }
            if let meta = try? decoder.decode(Meta.self, from: data) {
                if meta.kind == "summarize" {
                    struct SummaryPayload: Decodable { let result: AiSummaryResult? }
                    let summary = (try? decoder.decode(SummaryPayload.self, from: data))?.result
                    return .aiStreamCompleted(
                        streamId: meta.stream_id,
                        messageId: meta.message_id,
                        kind: meta.kind,
                        summaryResult: summary,
                        draftResult: nil
                    )
                } else if meta.kind == "draft_reply" || meta.kind == "polish_text" {
                    struct DraftPayload: Decodable { let result: AiDraftReplyResult? }
                    let draft = (try? decoder.decode(DraftPayload.self, from: data))?.result
                    return .aiStreamCompleted(
                        streamId: meta.stream_id,
                        messageId: meta.message_id,
                        kind: meta.kind,
                        summaryResult: nil,
                        draftResult: draft
                    )
                } else {
                    return .aiStreamCompleted(
                        streamId: meta.stream_id,
                        messageId: meta.message_id,
                        kind: meta.kind,
                        summaryResult: nil,
                        draftResult: nil
                    )
                }
            }
        case "ai_stream_error":
            struct P: Decodable {
                let stream_id: String
                let message_id: String
                let kind: String
                let error: String
                let canceled: Bool
            }
            if let p = try? decoder.decode(P.self, from: data) {
                return .aiStreamError(
                    streamId: p.stream_id,
                    messageId: p.message_id,
                    kind: p.kind,
                    error: p.error,
                    canceled: p.canceled
                )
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
