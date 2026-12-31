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

public struct AccountTestResult: Codable, Sendable {
    public var ok: Bool
    public var message: String
    public var foldersFound: Int
    enum CodingKeys: String, CodingKey {
        case ok, message
        case foldersFound = "folders_found"
    }
}
