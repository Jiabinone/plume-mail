import Foundation
import PlumeModels
import os

/// Freshness bucket for a verification code message.
public enum OtpFreshnessBucket: String, Codable, Sendable, CaseIterable, Hashable {
    case fresh
    case recent
    case expired

    var sortRank: Int {
        switch self {
        case .fresh: 0
        case .recent: 1
        case .expired: 2
        }
    }
}

/// Filter options for the OTP Vault Command Bar.
public enum OtpVaultFilter: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case all
    case active
    case expired

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .all: "key"
        case .active: "bolt.shield"
        case .expired: "clock.badge.xmark"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .all: OtpVaultL10n.string("otp.vault.filter.all", localeCode: localeCode)
        case .active: OtpVaultL10n.string("otp.vault.filter.active", localeCode: localeCode)
        case .expired: OtpVaultL10n.string("otp.vault.filter.expired", localeCode: localeCode)
        }
    }
}

/// Sort modes for the OTP Vault smart folder.
public enum OtpVaultSort: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case activeFirst
    case newest

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .activeFirst: OtpVaultL10n.string("otp.vault.sort.active_first", localeCode: localeCode)
        case .newest: OtpVaultL10n.string("otp.vault.sort.newest", localeCode: localeCode)
        }
    }
}

/// Aggregated OTP freshness counts across messages in the Verification Codes smart folder.
public struct OtpBucketCounts: Equatable, Sendable {
    public let total: Int
    public let fresh: Int
    public let recent: Int
    public let expired: Int

    public var active: Int { fresh + recent }

    public init(total: Int, fresh: Int, recent: Int, expired: Int) {
        self.total = total
        self.fresh = fresh
        self.recent = recent
        self.expired = expired
    }

    public static let zero = OtpBucketCounts(total: 0, fresh: 0, recent: 0, expired: 0)

    public func count(for filter: OtpVaultFilter) -> Int {
        switch filter {
        case .all: total
        case .active: active
        case .expired: expired
        }
    }
}

/// Highest-priority active verification code candidate surfaced in the Hero card.
public struct OtpHeroItem: Equatable, Sendable {
    public let message: MessageSummary
    public let code: String
    public let formattedCode: String
    public let serviceName: String
    public let bucket: OtpFreshnessBucket
    public let freshnessProgress: Double

    public init(
        message: MessageSummary,
        code: String,
        formattedCode: String,
        serviceName: String,
        bucket: OtpFreshnessBucket,
        freshnessProgress: Double
    ) {
        self.message = message
        self.code = code
        self.formattedCode = formattedCode
        self.serviceName = serviceName
        self.bucket = bucket
        self.freshnessProgress = freshnessProgress
    }
}

/// Pure, deterministic engine for OTP freshness classification, filtering/sorting,
/// hero code formatting, live countdown metadata, and expired cleanup targets.
public enum OtpVaultEngine {
    public static let freshWindowSeconds: TimeInterval = 15 * 60
    public static let recentWindowSeconds: TimeInterval = 60 * 60

    /// Classifies an OTP message into `.fresh`, `.recent`, or `.expired`.
    /// - `.fresh`: unread and received within `<= 15 minutes` (900s) of `now`.
    /// - `.recent`: unread within `<= 60 minutes` (3600s), or read within `<= 15 minutes` (900s).
    /// - `.expired`: older than `60 minutes`, or read and older than `15 minutes`.
    public static func classify(
        dateTs: Int64,
        isRead: Bool,
        now: Date = Date()
    ) -> OtpFreshnessBucket {
        let clampedAge = max(0, now.timeIntervalSince1970 - TimeInterval(dateTs))
        if !isRead && clampedAge <= freshWindowSeconds {
            return .fresh
        }
        if clampedAge <= recentWindowSeconds && (!isRead || clampedAge <= freshWindowSeconds) {
            return .recent
        }
        return .expired
    }

    /// Convenience overload classifying a `MessageSummary`.
    public static func classify(
        _ message: MessageSummary,
        now: Date = Date()
    ) -> OtpFreshnessBucket {
        classify(dateTs: message.dateTs, isRead: message.isRead, now: now)
    }

    /// Computes freshness counts across the provided OTP messages.
    public static func counts(
        _ messages: [MessageSummary],
        now: Date = Date()
    ) -> OtpBucketCounts {
        var fresh = 0
        var recent = 0
        var expired = 0

        for msg in messages {
            switch classify(msg, now: now) {
            case .fresh: fresh += 1
            case .recent: recent += 1
            case .expired: expired += 1
            }
        }

        return OtpBucketCounts(
            total: messages.count,
            fresh: fresh,
            recent: recent,
            expired: expired
        )
    }

    /// Filters OTP messages by bucket and sorts deterministically.
    public static func filterAndSort(
        _ messages: [MessageSummary],
        filter: OtpVaultFilter,
        sort: OtpVaultSort,
        now: Date = Date()
    ) -> [MessageSummary] {
        let filtered = messages.filter { msg in
            let bucket = classify(msg, now: now)
            switch filter {
            case .all:
                return true
            case .active:
                return bucket == .fresh || bucket == .recent
            case .expired:
                return bucket == .expired
            }
        }

        return filtered.sorted { lhs, rhs in
            switch sort {
            case .activeFirst:
                let lhsRank = classify(lhs, now: now).sortRank
                let rhsRank = classify(rhs, now: now).sortRank
                if lhsRank != rhsRank { return lhsRank < rhsRank }
                if lhs.dateTs != rhs.dateTs { return lhs.dateTs > rhs.dateTs }
                return lhs.id < rhs.id
            case .newest:
                if lhs.dateTs != rhs.dateTs { return lhs.dateTs > rhs.dateTs }
                return lhs.id < rhs.id
            }
        }
    }

    /// Formats an OTP code for legible display (6-digit `482 910`, 8-digit `1234 5678`,
    /// other lengths or alphanumeric codes preserved intact).
    public static func formatCodeForDisplay(_ code: String) -> String {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let isAsciiDigits = trimmed.allSatisfy { $0.isASCII && $0.isNumber }
        guard isAsciiDigits else { return trimmed }

        if trimmed.count == 6 {
            let splitIndex = trimmed.index(trimmed.startIndex, offsetBy: 3)
            return "\(trimmed[..<splitIndex]) \(trimmed[splitIndex...])"
        }
        if trimmed.count == 8 {
            let splitIndex = trimmed.index(trimmed.startIndex, offsetBy: 4)
            return "\(trimmed[..<splitIndex]) \(trimmed[splitIndex...])"
        }
        return trimmed
    }

    /// Computes remaining progress `0.0...1.0` over the 15-minute fresh window.
    /// Returns `0.0` when the message is no longer `.fresh`.
    public static func remainingFreshProgress(
        dateTs: Int64,
        isRead: Bool,
        now: Date = Date()
    ) -> Double {
        guard classify(dateTs: dateTs, isRead: isRead, now: now) == .fresh else {
            return 0
        }
        let clampedAge = max(0, now.timeIntervalSince1970 - TimeInterval(dateTs))
        let remaining = max(0, freshWindowSeconds - clampedAge)
        return min(1.0, max(0.0, remaining / freshWindowSeconds))
    }

    /// Convenience overload for `remainingFreshProgress` on a `MessageSummary`.
    public static func remainingFreshProgress(
        for message: MessageSummary,
        now: Date = Date()
    ) -> Double {
        remainingFreshProgress(dateTs: message.dateTs, isRead: message.isRead, now: now)
    }

    /// Picks the highest-priority active OTP message (`.fresh` before `.recent`, newest first)
    /// that carries a non-empty `otpCode`.
    public static func heroItem(
        in messages: [MessageSummary],
        now: Date = Date()
    ) -> OtpHeroItem? {
        let candidates = messages.compactMap { msg -> (MessageSummary, String, OtpFreshnessBucket)? in
            guard let rawCode = msg.otpCode?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !rawCode.isEmpty else {
                return nil
            }
            let bucket = classify(msg, now: now)
            guard bucket == .fresh || bucket == .recent else {
                return nil
            }
            return (msg, rawCode, bucket)
        }

        guard let best = candidates.min(by: { lhs, rhs in
            if lhs.2.sortRank != rhs.2.sortRank {
                return lhs.2.sortRank < rhs.2.sortRank
            }
            if lhs.0.dateTs != rhs.0.dateTs {
                return lhs.0.dateTs > rhs.0.dateTs
            }
            return lhs.0.id < rhs.0.id
        }) else {
            return nil
        }

        let service = best.0.otpService?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
            ?? best.0.from.displayLabel

        return OtpHeroItem(
            message: best.0,
            code: best.1,
            formattedCode: formatCodeForDisplay(best.1),
            serviceName: service,
            bucket: best.2,
            freshnessProgress: remainingFreshProgress(for: best.0, now: now)
        )
    }

    /// Returns IDs of all messages classified as `.expired` for batch mark-read & archive.
    public static func expiredSweepMessageIds(
        in messages: [MessageSummary],
        now: Date = Date()
    ) -> [String] {
        expiredSweepMessages(in: messages, now: now).map(\.id)
    }

    /// Alias matching ticket terminology for expired cleanup IDs.
    public static func expiredSweepIds(
        in messages: [MessageSummary],
        now: Date = Date()
    ) -> [String] {
        expiredSweepMessageIds(in: messages, now: now)
    }

    /// Returns all messages classified as `.expired` for batch mark-read & archive.
    public static func expiredSweepMessages(
        in messages: [MessageSummary],
        now: Date = Date()
    ) -> [MessageSummary] {
        messages.filter { classify($0, now: now) == .expired }
    }

    /// Formats a localized countdown or age badge for an OTP message.
    public static func freshnessBadgeLabel(
        dateTs: Int64,
        isRead: Bool,
        now: Date = Date(),
        localeCode: String
    ) -> String {
        let clampedAge = max(0, now.timeIntervalSince1970 - TimeInterval(dateTs))
        switch classify(dateTs: dateTs, isRead: isRead, now: now) {
        case .fresh:
            let remainingSeconds = max(0, freshWindowSeconds - clampedAge)
            if remainingSeconds < 60 {
                return OtpVaultL10n.string("otp.vault.fresh.expiring_soon", localeCode: localeCode)
            }
            let minutesLeft = max(1, Int64((remainingSeconds / 60.0).rounded(.down)))
            return OtpVaultL10n.format("otp.vault.fresh.minutes_left", localeCode: localeCode, minutesLeft)
        case .recent:
            if clampedAge < 60 {
                return OtpVaultL10n.string("otp.vault.recent.just_now", localeCode: localeCode)
            }
            let minutesAgo = max(1, Int64((clampedAge / 60.0).rounded(.down)))
            return OtpVaultL10n.format("otp.vault.recent.minutes_ago", localeCode: localeCode, minutesAgo)
        case .expired:
            return OtpVaultL10n.string("otp.vault.expired.badge", localeCode: localeCode)
        }
    }

    /// Convenience overload for `freshnessBadgeLabel` on a `MessageSummary`.
    public static func freshnessBadgeLabel(
        for message: MessageSummary,
        now: Date = Date(),
        localeCode: String
    ) -> String {
        freshnessBadgeLabel(
            dateTs: message.dateTs,
            isRead: message.isRead,
            now: now,
            localeCode: localeCode
        )
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

/// Persists OTP Vault preferences (`autoArchiveAfterCopy`) in `UserDefaults`,
/// using an isolated in-memory dictionary when `isDemoMode == true`.
public final class OtpVaultPreferencesStore: @unchecked Sendable {
    public static let autoArchiveAfterCopyKey = "plume.otpVault.autoArchiveAfterCopy.v1"

    private static let demoStorage = OSAllocatedUnfairLock<[String: [String: Bool]]>(
        initialState: [:]
    )

    private let defaults: UserDefaults
    private let isDemoMode: Bool
    private let demoScope: String

    public init(
        defaults: UserDefaults = .standard,
        isDemoMode: Bool = false,
        demoScope: String = "default"
    ) {
        self.defaults = defaults
        self.isDemoMode = isDemoMode
        self.demoScope = demoScope
    }

    public var autoArchiveAfterCopy: Bool {
        get {
            if isDemoMode {
                return Self.demoStorage.withLock {
                    $0[demoScope]?[Self.autoArchiveAfterCopyKey] ?? false
                }
            }
            return defaults.bool(forKey: Self.autoArchiveAfterCopyKey)
        }
        set {
            if isDemoMode {
                Self.demoStorage.withLock { state in
                    var scoped = state[demoScope] ?? [:]
                    scoped[Self.autoArchiveAfterCopyKey] = newValue
                    state[demoScope] = scoped
                }
            } else {
                defaults.set(newValue, forKey: Self.autoArchiveAfterCopyKey)
            }
        }
    }

    public func reset() {
        if isDemoMode {
            Self.demoStorage.withLock { state in
                _ = state[demoScope]?.removeValue(forKey: Self.autoArchiveAfterCopyKey)
            }
        } else {
            defaults.removeObject(forKey: Self.autoArchiveAfterCopyKey)
        }
    }
}
