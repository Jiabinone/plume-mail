import Foundation
import PlumeModels

public enum TempAliasLifecycleState: String, Codable, Sendable, Equatable, Hashable {
    case active
    case expiringSoon
    case expired

    public var isExpired: Bool {
        self == .expired
    }
}

public enum TempAliasFilter: String, CaseIterable, Identifiable, Sendable, Hashable {
    case all
    case active
    case expiringSoon
    case expired

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .all:
            TempMailHubL10n.string("tempmail.hub.filter.all", localeCode: localeCode)
        case .active:
            TempMailHubL10n.string("tempmail.hub.filter.active", localeCode: localeCode)
        case .expiringSoon:
            TempMailHubL10n.string("tempmail.hub.filter.expiring", localeCode: localeCode)
        case .expired:
            TempMailHubL10n.string("tempmail.hub.filter.expired", localeCode: localeCode)
        }
    }
}

public struct TempAliasLifecycleCounts: Equatable, Sendable {
    public let total: Int
    public let active: Int
    public let expiringSoon: Int
    public let expired: Int

    public init(total: Int, active: Int, expiringSoon: Int, expired: Int) {
        self.total = total
        self.active = active
        self.expiringSoon = expiringSoon
        self.expired = expired
    }

    public func count(for filter: TempAliasFilter) -> Int {
        switch filter {
        case .all: total
        case .active: active
        case .expiringSoon: expiringSoon
        case .expired: expired
        }
    }
}

/// Pure, zero-dependency organizer for TempMail Hub lifecycle filtering, countdowns, and OTP extraction.
public enum TempMailHubOrganizer: Sendable {
    public static let expiringSoonThresholdSeconds: Int64 = 600

    public static func lifecycleState(
        for alias: TempAlias,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> TempAliasLifecycleState {
        lifecycleState(expiresAtTs: alias.expiresAtTs, nowTs: nowTs)
    }

    public static func lifecycleState(
        expiresAtTs: Int64,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> TempAliasLifecycleState {
        let remaining = expiresAtTs - nowTs
        if remaining <= 0 {
            return .expired
        }
        if remaining <= expiringSoonThresholdSeconds {
            return .expiringSoon
        }
        return .active
    }

    public static func filter(
        _ aliases: [TempAlias],
        query: String,
        filter: TempAliasFilter,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [TempAlias] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)

        let matching = aliases.filter { alias in
            let state = lifecycleState(for: alias, nowTs: nowTs)
            let matchesState: Bool = switch filter {
            case .all: true
            case .active: state == .active
            case .expiringSoon: state == .expiringSoon
            case .expired: state == .expired
            }
            guard matchesState else { return false }

            guard !needle.isEmpty else { return true }
            if alias.address.localizedCaseInsensitiveContains(needle) {
                return true
            }
            if let note = alias.note, note.localizedCaseInsensitiveContains(needle) {
                return true
            }
            return false
        }

        return matching.sorted { lhs, rhs in
            let lhsExpired = lifecycleState(for: lhs, nowTs: nowTs).isExpired
            let rhsExpired = lifecycleState(for: rhs, nowTs: nowTs).isExpired
            if lhsExpired != rhsExpired {
                return !lhsExpired
            }
            if lhs.createdAtTs != rhs.createdAtTs {
                return lhs.createdAtTs > rhs.createdAtTs
            }
            return lhs.id < rhs.id
        }
    }

    public static func expiredAliases(
        in aliases: [TempAlias],
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [TempAlias] {
        filter(aliases, query: "", filter: .expired, nowTs: nowTs)
    }

    public static func counts(
        for aliases: [TempAlias],
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> TempAliasLifecycleCounts {
        var active = 0
        var expiringSoon = 0
        var expired = 0
        for alias in aliases {
            switch lifecycleState(for: alias, nowTs: nowTs) {
            case .active:
                active += 1
            case .expiringSoon:
                expiringSoon += 1
            case .expired:
                expired += 1
            }
        }
        return TempAliasLifecycleCounts(
            total: aliases.count,
            active: active,
            expiringSoon: expiringSoon,
            expired: expired
        )
    }

    public static func normalizedOtpCode(for message: TempMessage) -> String? {
        guard let raw = message.otpCode else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public static func latestOtpMessage(in messages: [TempMessage]) -> TempMessage? {
        var best: TempMessage? = nil
        for message in messages {
            guard normalizedOtpCode(for: message) != nil else { continue }
            if let currentBest = best {
                if message.receivedAtTs > currentBest.receivedAtTs {
                    best = message
                }
            } else {
                best = message
            }
        }
        return best
    }

    public static func countdownText(
        expiresAtTs: Int64,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        localeCode: String
    ) -> String {
        let remaining = expiresAtTs - nowTs
        guard remaining > 0 else {
            return TempMailHubL10n.string("tempmail.hub.countdown.expired", localeCode: localeCode)
        }
        if remaining < 60 {
            return TempMailHubL10n.string("tempmail.hub.countdown.under_minute", localeCode: localeCode)
        }
        if remaining < 3600 {
            let minutes = Int64(remaining / 60)
            return TempMailHubL10n.format("tempmail.hub.countdown.minutes_left", localeCode: localeCode, minutes)
        }
        let totalHours = Int64(remaining / 3600)
        if totalHours < 24 {
            let remMinutes = Int64((remaining % 3600) / 60)
            if remMinutes > 0 {
                return TempMailHubL10n.format(
                    "tempmail.hub.countdown.hours_minutes_left",
                    localeCode: localeCode,
                    totalHours,
                    remMinutes
                )
            }
            return TempMailHubL10n.format("tempmail.hub.countdown.hours_left", localeCode: localeCode, totalHours)
        }
        let days = Int64(totalHours / 24)
        let remHours = Int64(totalHours % 24)
        if remHours > 0 {
            return TempMailHubL10n.format(
                "tempmail.hub.countdown.days_hours_left",
                localeCode: localeCode,
                days,
                remHours
            )
        }
        return TempMailHubL10n.format("tempmail.hub.countdown.days_left", localeCode: localeCode, days)
    }

    // MARK: - Demo Showcase Data

    public static let demoExpiringAliasId = "demo-alias-expiring"
    public static let demoExpiredAliasId = "demo-alias-expired"

    public static func demoShowcaseAliases(
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [TempAlias] {
        [
            TempAlias(
                id: demoExpiringAliasId,
                address: "beta-launch@temp.plume.local",
                domain: "temp.plume.local",
                note: "ProductHunt Beta",
                expiresAtTs: nowTs + 360,
                createdAtTs: nowTs - 1200,
                messageCount: 2
            ),
            TempAlias(
                id: demoExpiredAliasId,
                address: "newsletter-old@temp.plume.local",
                domain: "temp.plume.local",
                note: "Newsletter trial",
                expiresAtTs: nowTs - 900,
                createdAtTs: nowTs - 4500,
                messageCount: 0
            ),
        ]
    }

    public static func demoShowcaseMessages(
        for aliasId: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [TempMessage] {
        switch aliasId {
        case demoExpiringAliasId:
            return [
                TempMessage(
                    id: "demo-msg-expiring-otp",
                    aliasId: demoExpiringAliasId,
                    fromAddr: "security@producthunt.dev",
                    subject: "Confirm your beta launch invite",
                    textBody: "Use verification code 482910 within 6 minutes to activate your early-access workspace.",
                    htmlBody: nil,
                    otpCode: "482910",
                    receivedAtTs: nowTs - 90
                ),
                TempMessage(
                    id: "demo-msg-expiring-welcome",
                    aliasId: demoExpiringAliasId,
                    fromAddr: "hello@producthunt.dev",
                    subject: "Welcome to the Beta Queue",
                    textBody: "You are on the early access list. Your verification email will follow shortly.",
                    htmlBody: nil,
                    otpCode: nil,
                    receivedAtTs: nowTs - 600
                ),
            ]
        default:
            return []
        }
    }
}

/// Persistent preference store for TempMail Hub options (`autoCopyOnCreate`),
/// isolated in `--demo` mode so preview sessions never mutate real user defaults.
public final class TempMailHubPreferencesStore: @unchecked Sendable {
    public static let autoCopyStorageKey = "plume.tempmail.autoCopyOnCreate"

    private let defaults: UserDefaults
    private let demoMode: Bool
    private let lock = NSLock()
    private var demoAutoCopyOnCreate: Bool

    public init(defaults: UserDefaults = .standard, demoMode: Bool = false) {
        self.defaults = defaults
        self.demoMode = demoMode
        let initial = (defaults.object(forKey: Self.autoCopyStorageKey) as? Bool) ?? true
        self.demoAutoCopyOnCreate = initial
    }

    public var autoCopyOnCreate: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            if demoMode {
                return demoAutoCopyOnCreate
            }
            return (defaults.object(forKey: Self.autoCopyStorageKey) as? Bool) ?? true
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            if demoMode {
                demoAutoCopyOnCreate = newValue
            } else {
                defaults.set(newValue, forKey: Self.autoCopyStorageKey)
            }
        }
    }
}
