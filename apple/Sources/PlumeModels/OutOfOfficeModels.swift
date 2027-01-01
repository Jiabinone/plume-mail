import Foundation

/// Structured RFC 3834 reason why an incoming message is skipped for an Out-of-Office reply.
public enum OutOfOfficeSkipReason: String, Codable, Hashable, CaseIterable, Sendable {
    case disabled = "disabled"
    case outsideSchedule = "outside_schedule"
    case selfSender = "self_sender"
    case automatedOrList = "automated_or_list"
    case excludedDomain = "excluded_domain"
    case cooldownActive = "cooldown_active"
    case notKnownSender = "not_known_sender"

    public func localizedLabel(localeCode: String) -> String {
        OutOfOfficeL10n.string("ooo.skip.\(rawValue)", localeCode: localeCode)
    }
}

/// High-level runtime status of an account's Out-of-Office responder at a given timestamp.
public enum OutOfOfficeScheduleStatus: String, Hashable, Sendable {
    case off
    case active
    case scheduled
    case expired

    public func localizedLabel(localeCode: String) -> String {
        OutOfOfficeL10n.string("ooo.status.\(rawValue)", localeCode: localeCode)
    }
}

/// Per-account Out-of-Office (Vacation Auto-Responder) configuration matching `plume_core::OutOfOfficeConfig`.
public struct OutOfOfficeConfig: Codable, Hashable, Sendable, Identifiable {
    public static let minCooldownDays = 1
    public static let maxCooldownDays = 30
    public static let defaultCooldownDays = 7
    public static let defaultSubjectPrefix = "Out of Office:"

    public var id: String { accountId }
    public var accountId: String
    public var enabled: Bool
    public var startTs: Int64?
    public var endTs: Int64?
    public var subjectPrefix: String
    public var bodyTemplate: String
    public var onlyKnownSenders: Bool
    public var replyOncePerSenderDays: Int
    public var excludedDomains: [String]
    public var updatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case accountId = "account_id"
        case enabled
        case startTs = "start_ts"
        case endTs = "end_ts"
        case subjectPrefix = "subject_prefix"
        case bodyTemplate = "body_template"
        case onlyKnownSenders = "only_known_senders"
        case replyOncePerSenderDays = "reply_once_per_sender_days"
        case excludedDomains = "excluded_domains"
        case updatedAtTs = "updated_at_ts"
    }

    public init(
        accountId: String,
        enabled: Bool = false,
        startTs: Int64? = nil,
        endTs: Int64? = nil,
        subjectPrefix: String = OutOfOfficeConfig.defaultSubjectPrefix,
        bodyTemplate: String = "",
        onlyKnownSenders: Bool = false,
        replyOncePerSenderDays: Int = OutOfOfficeConfig.defaultCooldownDays,
        excludedDomains: [String] = [],
        updatedAtTs: Int64 = 0
    ) {
        self.accountId = accountId
        self.enabled = enabled
        self.startTs = startTs
        self.endTs = endTs
        self.subjectPrefix = subjectPrefix
        self.bodyTemplate = bodyTemplate
        self.onlyKnownSenders = onlyKnownSenders
        self.replyOncePerSenderDays = min(max(replyOncePerSenderDays, Self.minCooldownDays), Self.maxCooldownDays)
        self.excludedDomains = excludedDomains
        self.updatedAtTs = updatedAtTs
    }

    public static func defaultConfig(accountId: String) -> OutOfOfficeConfig {
        OutOfOfficeConfig(accountId: accountId)
    }

    /// Returns `true` when both schedule bounds are set and `endTs < startTs`.
    public var hasInvertedSchedule: Bool {
        guard let startTs, let endTs else { return false }
        return endTs < startTs
    }

    /// Computes whether this responder is currently off, active, scheduled in the future, or expired.
    public func scheduleStatus(nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> OutOfOfficeScheduleStatus {
        guard enabled else { return .off }
        if let startTs, nowTs < startTs {
            return .scheduled
        }
        if let endTs, nowTs > endTs {
            return .expired
        }
        return .active
    }

    /// Normalizes a domain string for exclusion chips, matching Rust's `normalize_excluded_domain`.
    public static func normalizeExcludedDomain(_ raw: String) -> String? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while value.hasPrefix("*") || value.hasPrefix(".") || value.hasPrefix("@") {
            value.removeFirst()
        }
        while value.hasSuffix(".") {
            value.removeLast()
        }
        guard !value.isEmpty, value.contains("."), !value.contains(where: { $0.isWhitespace }) else {
            return nil
        }
        return value
    }
}

/// Single message evaluation entry returned by `accounts.preview_ooo`.
public struct OutOfOfficePreviewItem: Codable, Hashable, Sendable, Identifiable {
    public var id: String { messageId }
    public let messageId: String
    public let senderName: String?
    public let senderAddr: String
    public let subject: String
    public let dateTs: Int64
    public let eligible: Bool
    public let skipReason: OutOfOfficeSkipReason?

    enum CodingKeys: String, CodingKey {
        case messageId = "message_id"
        case senderName = "sender_name"
        case senderAddr = "sender_addr"
        case subject
        case dateTs = "date_ts"
        case eligible
        case skipReason = "skip_reason"
    }

    public init(
        messageId: String,
        senderName: String?,
        senderAddr: String,
        subject: String,
        dateTs: Int64,
        eligible: Bool,
        skipReason: OutOfOfficeSkipReason?
    ) {
        self.messageId = messageId
        self.senderName = senderName
        self.senderAddr = senderAddr
        self.subject = subject
        self.dateTs = dateTs
        self.eligible = eligible
        self.skipReason = skipReason
    }
}

/// Dry-run preview report returned by `accounts.preview_ooo`.
public struct OutOfOfficePreviewReport: Codable, Hashable, Sendable {
    public let accountId: String
    public let evaluatedAtTs: Int64
    public let eligibleCount: Int
    public let skippedCount: Int
    public let items: [OutOfOfficePreviewItem]

    enum CodingKeys: String, CodingKey {
        case accountId = "account_id"
        case evaluatedAtTs = "evaluated_at_ts"
        case eligibleCount = "eligible_count"
        case skippedCount = "skipped_count"
        case items
    }

    public init(
        accountId: String,
        evaluatedAtTs: Int64,
        eligibleCount: Int,
        skippedCount: Int,
        items: [OutOfOfficePreviewItem]
    ) {
        self.accountId = accountId
        self.evaluatedAtTs = evaluatedAtTs
        self.eligibleCount = eligibleCount
        self.skippedCount = skippedCount
        self.items = items
    }
}

/// Built-in bilingual Out-of-Office message presets.
public enum OutOfOfficePresetKind: String, CaseIterable, Identifiable, Sendable {
    case annualLeave = "annual_leave"
    case businessTravel = "business_travel"
    case nationalHoliday = "national_holiday"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .annualLeave: return "sun.max"
        case .businessTravel: return "airplane"
        case .nationalHoliday: return "calendar.badge.clock"
        }
    }

    public func title(localeCode: String) -> String {
        OutOfOfficeL10n.string("ooo.preset.\(rawValue).title", localeCode: localeCode)
    }

    public func subjectPrefix(localeCode: String) -> String {
        OutOfOfficeL10n.string("ooo.preset.\(rawValue).prefix", localeCode: localeCode)
    }

    public func bodyTemplate(localeCode: String) -> String {
        OutOfOfficeL10n.string("ooo.preset.\(rawValue).body", localeCode: localeCode)
    }
}

/// Persisted cooldown audit log entry matching `plume_core::OutOfOfficeReplyLogEntry`.
public struct OutOfOfficeReplyLogEntry: Codable, Hashable, Sendable, Identifiable {
    public var id: String { "\(accountId):\(senderAddr)" }
    public let accountId: String
    public let senderAddr: String
    public let lastRepliedTs: Int64

    enum CodingKeys: String, CodingKey {
        case accountId = "account_id"
        case senderAddr = "sender_addr"
        case lastRepliedTs = "last_replied_ts"
    }

    public init(accountId: String, senderAddr: String, lastRepliedTs: Int64) {
        self.accountId = accountId
        self.senderAddr = senderAddr
        self.lastRepliedTs = lastRepliedTs
    }
}
