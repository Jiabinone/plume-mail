import Foundation

public enum RetentionScopeKind: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
    case otp = "otp"
    case promotions = "promotions"
    case newsletters = "newsletters"
    case notifications = "notifications"
    case senderDomain = "sender_domain"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .otp: return "key.fill"
        case .promotions: return "tag.fill"
        case .newsletters: return "newspaper.fill"
        case .notifications: return "bell.fill"
        case .senderDomain: return "globe"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .otp:
            return RetentionL10n.string("retention.scope.otp", localeCode: localeCode)
        case .promotions:
            return RetentionL10n.string("retention.scope.promotions", localeCode: localeCode)
        case .newsletters:
            return RetentionL10n.string("retention.scope.newsletters", localeCode: localeCode)
        case .notifications:
            return RetentionL10n.string("retention.scope.notifications", localeCode: localeCode)
        case .senderDomain:
            return RetentionL10n.string("retention.scope.sender_domain", localeCode: localeCode)
        }
    }
}

public enum RetentionScope: Codable, Sendable, Equatable, Hashable {
    case otp
    case promotions
    case newsletters
    case notifications
    case senderDomain(domain: String)

    private enum CodingKeys: String, CodingKey {
        case kind
        case domain
    }

    public var kind: RetentionScopeKind {
        switch self {
        case .otp: return .otp
        case .promotions: return .promotions
        case .newsletters: return .newsletters
        case .notifications: return .notifications
        case .senderDomain: return .senderDomain
        }
    }

    public var domainValue: String {
        if case .senderDomain(let domain) = self {
            return domain
        }
        return ""
    }

    public func localizedSummary(localeCode: String) -> String {
        switch self {
        case .senderDomain(let domain):
            return RetentionL10n.format(
                "retention.scope.sender_domain_value",
                localeCode: localeCode,
                domain
            )
        default:
            return kind.localizedTitle(localeCode: localeCode)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(RetentionScopeKind.self, forKey: .kind)
        switch kind {
        case .otp:
            self = .otp
        case .promotions:
            self = .promotions
        case .newsletters:
            self = .newsletters
        case .notifications:
            self = .notifications
        case .senderDomain:
            let domain = try container.decode(String.self, forKey: .domain)
            self = .senderDomain(domain: domain)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        if case .senderDomain(let domain) = self {
            try container.encode(domain, forKey: .domain)
        }
    }
}

public enum RetentionAction: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
    case archive = "archive"
    case trash = "trash"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .archive: return "archivebox.fill"
        case .trash: return "trash.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .archive:
            return RetentionL10n.string("retention.action.archive", localeCode: localeCode)
        case .trash:
            return RetentionL10n.string("retention.action.trash", localeCode: localeCode)
        }
    }
}

public struct RetentionPolicy: Codable, Sendable, Equatable, Identifiable {
    public static let minDays: UInt32 = 1
    public static let maxDays: UInt32 = 365

    public var id: String
    public var name: String
    public var enabled: Bool
    public var scope: RetentionScope
    public var olderThanDays: UInt32
    public var onlyIfRead: Bool
    public var excludeStarred: Bool
    public var excludePinned: Bool
    public var excludeVip: Bool
    public var action: RetentionAction
    public var lastRunTs: Int64?
    public var lastMatchedCount: UInt64
    public var createdAtTs: Int64
    public var updatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case id, name, enabled, scope, action
        case olderThanDays = "older_than_days"
        case onlyIfRead = "only_if_read"
        case excludeStarred = "exclude_starred"
        case excludePinned = "exclude_pinned"
        case excludeVip = "exclude_vip"
        case lastRunTs = "last_run_ts"
        case lastMatchedCount = "last_matched_count"
        case createdAtTs = "created_at_ts"
        case updatedAtTs = "updated_at_ts"
    }

    public init(
        id: String = "",
        name: String,
        enabled: Bool = true,
        scope: RetentionScope,
        olderThanDays: UInt32,
        onlyIfRead: Bool = true,
        excludeStarred: Bool = true,
        excludePinned: Bool = true,
        excludeVip: Bool = true,
        action: RetentionAction = .archive,
        lastRunTs: Int64? = nil,
        lastMatchedCount: UInt64 = 0,
        createdAtTs: Int64 = 0,
        updatedAtTs: Int64 = 0
    ) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.scope = scope
        self.olderThanDays = Self.clampDays(olderThanDays)
        self.onlyIfRead = onlyIfRead
        self.excludeStarred = excludeStarred
        self.excludePinned = excludePinned
        self.excludeVip = excludeVip
        self.action = action
        self.lastRunTs = lastRunTs
        self.lastMatchedCount = lastMatchedCount
        self.createdAtTs = createdAtTs
        self.updatedAtTs = updatedAtTs
    }

    public static func clampDays(_ days: UInt32) -> UInt32 {
        min(max(days, minDays), maxDays)
    }

    public static func normalizeDomain(_ raw: String) -> String? {
        var candidate = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !candidate.isEmpty else { return nil }

        if let atIdx = candidate.lastIndex(of: "@") {
            candidate = String(candidate[candidate.index(after: atIdx)...])
        }
        if let schemeRange = candidate.range(of: "://") {
            candidate = String(candidate[schemeRange.upperBound...])
        }
        if let slashIdx = candidate.firstIndex(of: "/") {
            candidate = String(candidate[..<slashIdx])
        }
        if let colonIdx = candidate.firstIndex(of: ":") {
            candidate = String(candidate[..<colonIdx])
        }
        while candidate.hasPrefix("*.") {
            candidate.removeFirst(2)
        }
        candidate = candidate.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !candidate.isEmpty,
              candidate.contains("."),
              !candidate.contains(".."),
              candidate.count <= 253
        else {
            return nil
        }

        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-")
        for label in candidate.split(separator: ".", omittingEmptySubsequences: false) {
            guard !label.isEmpty,
                  label.count <= 63,
                  !label.hasPrefix("-"),
                  !label.hasSuffix("-"),
                  label.unicodeScalars.allSatisfy({ allowed.contains($0) })
            else {
                return nil
            }
        }
        return candidate
    }

    public var isValidDraft: Bool {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if case .senderDomain(let domain) = scope {
            return Self.normalizeDomain(domain) != nil
        }
        return true
    }

    public func protectedGuardrails(localeCode: String) -> [String] {
        var items: [String] = []
        if excludeStarred {
            items.append(RetentionL10n.string("retention.guardrail.starred", localeCode: localeCode))
        }
        if excludePinned {
            items.append(RetentionL10n.string("retention.guardrail.pinned", localeCode: localeCode))
        }
        if excludeVip {
            items.append(RetentionL10n.string("retention.guardrail.vip", localeCode: localeCode))
        }
        return items
    }

    /// Returns a locale-appropriate display name for built-in demo policies while preserving
    /// any user-customized policy names verbatim.
    public func localizedDisplayName(localeCode: String) -> String {
        switch id {
        case "demo-retention-otp":
            if name == "Expired OTP & Verification Codes" {
                return RetentionL10n.string("retention.preset.otp.name", localeCode: localeCode)
            }
        case "demo-retention-promotions":
            if name == "Read Promotions" {
                return RetentionL10n.string("retention.preset.promotions.name", localeCode: localeCode)
            }
        case "demo-retention-newsletters":
            if name == "Read Newsletters" {
                return RetentionL10n.string("retention.preset.newsletters.name", localeCode: localeCode)
            }
        default:
            break
        }
        return name
    }

    public static func presets(localeCode: String) -> [RetentionPolicy] {
        [
            RetentionPolicy(
                name: RetentionL10n.string("retention.preset.otp.name", localeCode: localeCode),
                enabled: true,
                scope: .otp,
                olderThanDays: 1,
                onlyIfRead: false,
                excludeStarred: true,
                excludePinned: true,
                excludeVip: true,
                action: .trash
            ),
            RetentionPolicy(
                name: RetentionL10n.string("retention.preset.promotions.name", localeCode: localeCode),
                enabled: true,
                scope: .promotions,
                olderThanDays: 7,
                onlyIfRead: true,
                excludeStarred: true,
                excludePinned: true,
                excludeVip: true,
                action: .archive
            ),
            RetentionPolicy(
                name: RetentionL10n.string("retention.preset.newsletters.name", localeCode: localeCode),
                enabled: true,
                scope: .newsletters,
                olderThanDays: 14,
                onlyIfRead: true,
                excludeStarred: true,
                excludePinned: true,
                excludeVip: true,
                action: .archive
            ),
            RetentionPolicy(
                name: RetentionL10n.string("retention.preset.notifications.name", localeCode: localeCode),
                enabled: true,
                scope: .notifications,
                olderThanDays: 30,
                onlyIfRead: true,
                excludeStarred: true,
                excludePinned: true,
                excludeVip: true,
                action: .archive
            ),
        ]
    }
}

public struct RetentionPreview: Codable, Sendable, Equatable {
    public let policyId: String
    public let matchedCount: UInt64
    public let sampleMessages: [MessageSummary]

    enum CodingKeys: String, CodingKey {
        case policyId = "policy_id"
        case matchedCount = "matched_count"
        case sampleMessages = "sample_messages"
    }

    public init(policyId: String, matchedCount: UInt64, sampleMessages: [MessageSummary]) {
        self.policyId = policyId
        self.matchedCount = matchedCount
        self.sampleMessages = sampleMessages
    }
}

public struct RetentionRunResult: Codable, Sendable, Equatable {
    public let policyId: String
    public let affectedCount: UInt64
    public let action: RetentionAction
    public let ranAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case policyId = "policy_id"
        case affectedCount = "affected_count"
        case action
        case ranAtTs = "ran_at_ts"
    }

    public init(policyId: String, affectedCount: UInt64, action: RetentionAction, ranAtTs: Int64) {
        self.policyId = policyId
        self.affectedCount = affectedCount
        self.action = action
        self.ranAtTs = ranAtTs
    }
}

public struct RetentionListResult: Codable, Sendable, Equatable {
    public let policies: [RetentionPolicy]

    public init(policies: [RetentionPolicy]) {
        self.policies = policies
    }
}

public struct RetentionDeleteResult: Codable, Sendable, Equatable {
    public let deleted: Bool

    public init(deleted: Bool) {
        self.deleted = deleted
    }
}
