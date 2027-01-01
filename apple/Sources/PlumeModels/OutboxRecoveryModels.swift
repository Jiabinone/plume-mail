import Foundation

public enum OutboxFailureSeverity: String, Sendable, Equatable, CaseIterable {
    case danger
    case warning
    case neutral
}

public enum OutboxFailureCategory: String, Sendable, Equatable, CaseIterable, Identifiable {
    case authentication
    case networkTimeout = "network_timeout"
    case recipientRejected = "recipient_rejected"
    case messageTooLarge = "message_too_large"
    case rateLimited = "rate_limited"
    case serverTemporary = "server_temporary"
    case unknown

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .authentication:
            return "key.slash.fill"
        case .networkTimeout:
            return "wifi.exclamationmark"
        case .recipientRejected:
            return "person.crop.circle.badge.xmark"
        case .messageTooLarge:
            return "externaldrive.badge.exclamationmark"
        case .rateLimited:
            return "gauge.with.dots.needle.100percent"
        case .serverTemporary:
            return "server.rack"
        case .unknown:
            return "exclamationmark.triangle.fill"
        }
    }

    public var severity: OutboxFailureSeverity {
        switch self {
        case .authentication, .recipientRejected, .messageTooLarge:
            return .danger
        case .networkTimeout, .rateLimited, .serverTemporary:
            return .warning
        case .unknown:
            return .neutral
        }
    }

    public var isRetryRecommended: Bool {
        switch self {
        case .networkTimeout, .rateLimited, .serverTemporary:
            return true
        case .authentication, .recipientRejected, .messageTooLarge, .unknown:
            return false
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        OutboxRecoveryL10n.string("outbox.recovery.category.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedHint(localeCode: String) -> String {
        OutboxRecoveryL10n.string("outbox.recovery.category.\(rawValue).hint", localeCode: localeCode)
    }

    public static func classify(_ rawError: String?) -> OutboxFailureCategory {
        guard let trimmed = rawError?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return .unknown
        }
        let lower = trimmed.lowercased()

        if containsAny(lower, [
            "535", "534", "530",
            "authentication", "auth failed", "credential",
            "token expired", "invalid login", "unauthorized",
            "app password", "oauth", "access denied", "login rejected",
        ]) {
            return .authentication
        }

        if containsAny(lower, [
            "552", "too large", "size limit", "exceeds maximum",
            "message size", "attachment exceeds", "payload too large",
        ]) {
            return .messageTooLarge
        }

        if containsAny(lower, [
            "454", "429", "rate limit", "too many",
            "throttl", "quota exceeded", "daily limit", "sending limit",
        ]) {
            return .rateLimited
        }

        if containsAny(lower, [
            "550", "551", "553", "554", "511",
            "user unknown", "no such user", "mailbox unavailable",
            "recipient", "does not exist", "rejected", "invalid address",
            "domain not found", "relay denied",
        ]) {
            return .recipientRejected
        }

        if containsAny(lower, [
            "421", "timed out", "timeout", "connection reset",
            "connection refused", "unreachable", "network",
            "broken pipe", "unexpected eof", "dns", "tls handshake",
            "could not connect", "socket",
        ]) {
            return .networkTimeout
        }

        if containsAny(lower, [
            "450", "451", "452", "temporarily", "temporary",
            "service unavailable", "try again", "greylist", "server busy",
        ]) {
            return .serverTemporary
        }

        return .unknown
    }

    private static func containsAny(_ text: String, _ needles: [String]) -> Bool {
        needles.contains { text.contains($0) }
    }
}

public struct OutboxSendRequestPayload: Codable, Sendable, Equatable {
    public var accountId: String
    public var idempotencyKey: String
    public var to: [EmailAddress]
    public var cc: [EmailAddress]
    public var bcc: [EmailAddress]
    public var subject: String
    public var textBody: String
    public var htmlBody: String?
    public var inReplyTo: String?
    public var references: [String]
    public var attachments: [OutboxAttachmentRef]
    public var undoWindowSecs: UInt64?
    public var sendAtTs: Int64?
    public var followUpAfterSecs: UInt64?
    public var draftUid: UInt32?
    public var autoSubmitted: String?

    enum CodingKeys: String, CodingKey {
        case to, cc, bcc, subject, references, attachments
        case accountId = "account_id"
        case idempotencyKey = "idempotency_key"
        case textBody = "text_body"
        case htmlBody = "html_body"
        case inReplyTo = "in_reply_to"
        case undoWindowSecs = "undo_window_secs"
        case sendAtTs = "send_at_ts"
        case followUpAfterSecs = "follow_up_after_secs"
        case draftUid = "draft_uid"
        case autoSubmitted = "auto_submitted"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.accountId = try c.decode(String.self, forKey: .accountId)
        self.idempotencyKey = try c.decode(String.self, forKey: .idempotencyKey)
        self.to = try c.decodeIfPresent([EmailAddress].self, forKey: .to) ?? []
        self.cc = try c.decodeIfPresent([EmailAddress].self, forKey: .cc) ?? []
        self.bcc = try c.decodeIfPresent([EmailAddress].self, forKey: .bcc) ?? []
        self.subject = try c.decodeIfPresent(String.self, forKey: .subject) ?? ""
        self.textBody = try c.decodeIfPresent(String.self, forKey: .textBody) ?? ""
        self.htmlBody = try c.decodeIfPresent(String.self, forKey: .htmlBody)
        self.inReplyTo = try c.decodeIfPresent(String.self, forKey: .inReplyTo)
        self.references = try c.decodeIfPresent([String].self, forKey: .references) ?? []
        self.attachments = try c.decodeIfPresent([OutboxAttachmentRef].self, forKey: .attachments) ?? []
        self.undoWindowSecs = try c.decodeIfPresent(UInt64.self, forKey: .undoWindowSecs)
        self.sendAtTs = try c.decodeIfPresent(Int64.self, forKey: .sendAtTs)
        self.followUpAfterSecs = try c.decodeIfPresent(UInt64.self, forKey: .followUpAfterSecs)
        self.draftUid = try c.decodeIfPresent(UInt32.self, forKey: .draftUid)
        self.autoSubmitted = try c.decodeIfPresent(String.self, forKey: .autoSubmitted)
    }
}

public struct OutboxRequestResponse: Codable, Sendable, Equatable {
    public var item: OutboxItem
    public var request: OutboxSendRequestPayload

    public init(item: OutboxItem, request: OutboxSendRequestPayload) {
        self.item = item
        self.request = request
    }
}

public struct OutboxQueuePartition: Sendable, Equatable {
    public let failed: [OutboxItem]
    public let activePending: [OutboxItem]

    public var allVisible: [OutboxItem] {
        failed + activePending
    }

    public static func isVisibleStatus(_ status: OutboxStatus) -> Bool {
        switch status {
        case .failed, .undoWindow, .scheduled, .queued, .sending, .sent:
            return true
        case .archivedInSent, .canceled:
            return false
        }
    }

    public static func partition(_ items: [OutboxItem]) -> OutboxQueuePartition {
        let failed = items
            .filter { $0.status == .failed }
            .sorted { lhs, rhs in
                if lhs.updatedAtTs != rhs.updatedAtTs {
                    return lhs.updatedAtTs > rhs.updatedAtTs
                }
                if lhs.createdAtTs != rhs.createdAtTs {
                    return lhs.createdAtTs > rhs.createdAtTs
                }
                return lhs.id < rhs.id
            }

        let activePending = items
            .filter { $0.status != .failed && isVisibleStatus($0.status) }
            .sorted { lhs, rhs in
                let lhsTs = lhs.sendAtTs ?? lhs.undoUntilTs ?? lhs.createdAtTs
                let rhsTs = rhs.sendAtTs ?? rhs.undoUntilTs ?? rhs.createdAtTs
                if lhsTs != rhsTs {
                    return lhsTs < rhsTs
                }
                return lhs.id < rhs.id
            }

        return OutboxQueuePartition(failed: failed, activePending: activePending)
    }
}
