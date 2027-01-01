import Foundation

public struct TempAlias: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var address: String
    public var domain: String
    public var note: String?
    public var expiresAtTs: Int64
    public var createdAtTs: Int64
    public var messageCount: UInt64

    public init(
        id: String,
        address: String,
        domain: String,
        note: String? = nil,
        expiresAtTs: Int64,
        createdAtTs: Int64,
        messageCount: UInt64 = 0
    ) {
        self.id = id
        self.address = address
        self.domain = domain
        self.note = note
        self.expiresAtTs = expiresAtTs
        self.createdAtTs = createdAtTs
        self.messageCount = messageCount
    }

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

    public init(
        id: String,
        aliasId: String,
        fromAddr: String,
        subject: String,
        textBody: String,
        htmlBody: String? = nil,
        otpCode: String? = nil,
        receivedAtTs: Int64
    ) {
        self.id = id
        self.aliasId = aliasId
        self.fromAddr = fromAddr
        self.subject = subject
        self.textBody = textBody
        self.htmlBody = htmlBody
        self.otpCode = otpCode
        self.receivedAtTs = receivedAtTs
    }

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
