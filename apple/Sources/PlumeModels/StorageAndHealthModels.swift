import Foundation

/// Live synchronization health state for an individual mail account.
public enum SyncHealthState: String, Codable, Sendable, Equatable, CaseIterable {
    case healthy
    case syncing
    case idle
    case backoff
    case error
    case disabled
}

/// Per-account sync health telemetry snapshot returned by `sync.health`.
public struct AccountSyncHealth: Codable, Sendable, Equatable, Identifiable {
    public let accountId: String
    public let displayName: String
    public let email: String
    public let protocolName: String
    public let state: SyncHealthState
    public let idleActive: Bool
    public let lastSyncTs: Int64?
    public let consecutiveErrors: UInt32
    public let backoffSecs: UInt64?
    public let nextRetryTs: Int64?
    public let lastError: String?

    public var id: String { accountId }

    enum CodingKeys: String, CodingKey {
        case accountId = "account_id"
        case displayName = "display_name"
        case email
        case protocolName = "protocol"
        case state
        case idleActive = "idle_active"
        case lastSyncTs = "last_sync_ts"
        case consecutiveErrors = "consecutive_errors"
        case backoffSecs = "backoff_secs"
        case nextRetryTs = "next_retry_ts"
        case lastError = "last_error"
    }

    public init(
        accountId: String,
        displayName: String,
        email: String,
        protocolName: String,
        state: SyncHealthState,
        idleActive: Bool,
        lastSyncTs: Int64?,
        consecutiveErrors: UInt32,
        backoffSecs: UInt64?,
        nextRetryTs: Int64?,
        lastError: String?
    ) {
        self.accountId = accountId
        self.displayName = displayName
        self.email = email
        self.protocolName = protocolName
        self.state = state
        self.idleActive = idleActive
        self.lastSyncTs = lastSyncTs
        self.consecutiveErrors = consecutiveErrors
        self.backoffSecs = backoffSecs
        self.nextRetryTs = nextRetryTs
        self.lastError = lastError
    }
}

/// Aggregated sync health report across all configured accounts.
public struct SyncHealthReport: Codable, Sendable, Equatable {
    public let generatedAtTs: Int64
    public let accounts: [AccountSyncHealth]

    enum CodingKeys: String, CodingKey {
        case generatedAtTs = "generated_at_ts"
        case accounts
    }

    public init(generatedAtTs: Int64, accounts: [AccountSyncHealth]) {
        self.generatedAtTs = generatedAtTs
        self.accounts = accounts
    }
}

/// Per-account local storage summary included in `StorageBreakdown`.
public struct AccountStorageSummary: Codable, Sendable, Equatable, Identifiable {
    public let accountId: String
    public let displayName: String
    public let email: String
    public let messageCount: UInt64
    public let bodyBytes: UInt64
    public let attachmentCount: UInt64
    public let attachmentBytes: UInt64

    public var id: String { accountId }
    public var totalBytes: UInt64 { bodyBytes &+ attachmentBytes }

    enum CodingKeys: String, CodingKey {
        case accountId = "account_id"
        case displayName = "display_name"
        case email
        case messageCount = "message_count"
        case bodyBytes = "body_bytes"
        case attachmentCount = "attachment_count"
        case attachmentBytes = "attachment_bytes"
    }

    public init(
        accountId: String,
        displayName: String,
        email: String,
        messageCount: UInt64,
        bodyBytes: UInt64,
        attachmentCount: UInt64,
        attachmentBytes: UInt64
    ) {
        self.accountId = accountId
        self.displayName = displayName
        self.email = email
        self.messageCount = messageCount
        self.bodyBytes = bodyBytes
        self.attachmentCount = attachmentCount
        self.attachmentBytes = attachmentBytes
    }
}

/// Category of local disk space displayed in the segmented storage bar.
public enum StorageSegmentKind: String, Sendable, Equatable, CaseIterable, Identifiable {
    case bodies
    case attachments
    case aiCache
    case metadata

    public var id: String { rawValue }
}

/// A normalized visual segment for the horizontal storage usage bar.
public struct StorageSegment: Sendable, Equatable, Identifiable {
    public let kind: StorageSegmentKind
    public let bytes: UInt64
    public let fraction: Double

    public var id: StorageSegmentKind { kind }

    public init(kind: StorageSegmentKind, bytes: UInt64, fraction: Double) {
        self.kind = kind
        self.bytes = bytes
        self.fraction = fraction
    }
}

/// Complete local disk & SQLite storage breakdown returned by `storage.stats`.
public struct StorageBreakdown: Codable, Sendable, Equatable {
    public let dbBytes: UInt64
    public let walBytes: UInt64
    public let totalDiskBytes: UInt64
    public let messageCount: UInt64
    public let cachedBodyCount: UInt64
    public let cachedBodyBytes: UInt64
    public let cachedAttachmentCount: UInt64
    public let cachedAttachmentBytes: UInt64
    public let aiCacheCount: UInt64
    public let aiCacheBytes: UInt64
    public let metadataAndIndexBytes: UInt64
    public let accounts: [AccountStorageSummary]

    enum CodingKeys: String, CodingKey {
        case dbBytes = "db_bytes"
        case walBytes = "wal_bytes"
        case totalDiskBytes = "total_disk_bytes"
        case messageCount = "message_count"
        case cachedBodyCount = "cached_body_count"
        case cachedBodyBytes = "cached_body_bytes"
        case cachedAttachmentCount = "cached_attachment_count"
        case cachedAttachmentBytes = "cached_attachment_bytes"
        case aiCacheCount = "ai_cache_count"
        case aiCacheBytes = "ai_cache_bytes"
        case metadataAndIndexBytes = "metadata_and_index_bytes"
        case accounts
    }

    public init(
        dbBytes: UInt64,
        walBytes: UInt64,
        totalDiskBytes: UInt64,
        messageCount: UInt64,
        cachedBodyCount: UInt64,
        cachedBodyBytes: UInt64,
        cachedAttachmentCount: UInt64,
        cachedAttachmentBytes: UInt64,
        aiCacheCount: UInt64,
        aiCacheBytes: UInt64,
        metadataAndIndexBytes: UInt64,
        accounts: [AccountStorageSummary]
    ) {
        self.dbBytes = dbBytes
        self.walBytes = walBytes
        self.totalDiskBytes = totalDiskBytes
        self.messageCount = messageCount
        self.cachedBodyCount = cachedBodyCount
        self.cachedBodyBytes = cachedBodyBytes
        self.cachedAttachmentCount = cachedAttachmentCount
        self.cachedAttachmentBytes = cachedAttachmentBytes
        self.aiCacheCount = aiCacheCount
        self.aiCacheBytes = aiCacheBytes
        self.metadataAndIndexBytes = metadataAndIndexBytes
        self.accounts = accounts
    }

    /// Sum of all categorized storage segments (`bodies + attachments + aiCache + metadata`),
    /// saturating on overflow.
    public var segmentTotalBytes: UInt64 {
        let raw: [UInt64] = [
            cachedBodyBytes,
            cachedAttachmentBytes,
            aiCacheBytes,
            metadataAndIndexBytes,
        ]
        return raw.reduce(UInt64(0)) { acc, next in
            let (sum, overflow) = acc.addingReportingOverflow(next)
            return overflow ? UInt64.max : sum
        }
    }

    /// Effective total bytes to display alongside the segmented bar.
    /// Falls back to `segmentTotalBytes` when `totalDiskBytes` is smaller (for example,
    /// in-memory demo databases where on-disk SQLite file size is 0 while cached bodies
    /// or AI cache entries are non-empty).
    public var effectiveTotalBytes: UInt64 {
        max(totalDiskBytes, segmentTotalBytes)
    }

    /// Computes normalized segments (sum of fractions == 1.0 when non-empty) for the segmented bar.
    public var segments: [StorageSegment] {
        let raw: [(StorageSegmentKind, UInt64)] = [
            (.bodies, cachedBodyBytes),
            (.attachments, cachedAttachmentBytes),
            (.aiCache, aiCacheBytes),
            (.metadata, metadataAndIndexBytes),
        ]
        let sum = raw.reduce(UInt64(0)) { $0 &+ $1.1 }
        guard sum > 0 else {
            return raw.map { StorageSegment(kind: $0.0, bytes: 0, fraction: 0) }
        }
        let denom = Double(sum)
        return raw.map { kind, bytes in
            StorageSegment(kind: kind, bytes: bytes, fraction: Double(bytes) / denom)
        }
    }

    /// Computes bar widths for active (> 0 byte) segments so tiny segments receive at least
    /// `minWidth` (when space permits) and the sum of segment widths plus inter-segment gaps
    /// never exceeds `totalWidth`.
    public func barWidths(
        totalWidth: Double,
        minWidth: Double = 4,
        gap: Double = 2
    ) -> [(kind: StorageSegmentKind, width: Double)] {
        let active = segments.filter { $0.bytes > 0 }
        guard !active.isEmpty else { return [] }

        let clampedTotal = max(totalWidth, 0)
        let totalGap = Double(max(active.count - 1, 0)) * max(gap, 0)
        let usableWidth = max(clampedTotal - totalGap, 0)
        guard usableWidth > 0 else {
            return active.map { ($0.kind, 0) }
        }

        let effectiveMin = min(max(minWidth, 0), usableWidth / Double(active.count))
        var widths = Array(repeating: 0.0, count: active.count)
        var locked = Array(repeating: false, count: active.count)
        var remainingWidth = usableWidth

        while true {
            let unlockedIndices = active.indices.filter { !locked[$0] }
            let unlockedWeight = unlockedIndices.reduce(0.0) { $0 + active[$1].fraction }
            if unlockedIndices.isEmpty || unlockedWeight <= 0 {
                break
            }

            var newlyLocked = false
            for idx in unlockedIndices {
                let share = remainingWidth * (active[idx].fraction / unlockedWeight)
                if share < effectiveMin {
                    widths[idx] = effectiveMin
                    locked[idx] = true
                    remainingWidth = max(0, remainingWidth - effectiveMin)
                    newlyLocked = true
                }
            }

            if !newlyLocked {
                for idx in unlockedIndices {
                    widths[idx] = remainingWidth * (active[idx].fraction / unlockedWeight)
                }
                break
            }
        }

        return zip(active, widths).map { ($0.kind, $1) }
    }
}

/// Result returned by `storage.prune_cache`.
public struct CachePruneResult: Codable, Sendable, Equatable {
    public let prunedAttachments: UInt64
    public let reclaimedAttachmentBytes: UInt64
    public let clearedAiEntries: UInt64
    public let reclaimedAiBytes: UInt64
    public let totalReclaimedBytes: UInt64

    enum CodingKeys: String, CodingKey {
        case prunedAttachments = "pruned_attachments"
        case reclaimedAttachmentBytes = "reclaimed_attachment_bytes"
        case clearedAiEntries = "cleared_ai_entries"
        case reclaimedAiBytes = "reclaimed_ai_bytes"
        case totalReclaimedBytes = "total_reclaimed_bytes"
    }

    public init(
        prunedAttachments: UInt64,
        reclaimedAttachmentBytes: UInt64,
        clearedAiEntries: UInt64,
        reclaimedAiBytes: UInt64,
        totalReclaimedBytes: UInt64
    ) {
        self.prunedAttachments = prunedAttachments
        self.reclaimedAttachmentBytes = reclaimedAttachmentBytes
        self.clearedAiEntries = clearedAiEntries
        self.reclaimedAiBytes = reclaimedAiBytes
        self.totalReclaimedBytes = totalReclaimedBytes
    }
}

/// Result returned by `storage.vacuum`.
public struct VacuumResult: Codable, Sendable, Equatable {
    public let beforeBytes: UInt64
    public let afterBytes: UInt64
    public let reclaimedBytes: UInt64

    enum CodingKeys: String, CodingKey {
        case beforeBytes = "before_bytes"
        case afterBytes = "after_bytes"
        case reclaimedBytes = "reclaimed_bytes"
    }

    public init(beforeBytes: UInt64, afterBytes: UInt64, reclaimedBytes: UInt64) {
        self.beforeBytes = beforeBytes
        self.afterBytes = afterBytes
        self.reclaimedBytes = reclaimedBytes
    }
}

/// `@MainActor` cache of `RelativeDateTimeFormatter` instances keyed by locale identifier and units style
/// to avoid per-render allocations while adapting immediately when the app locale changes.
@MainActor
public enum PlumeRelativeTimeFormatter {
    private struct CacheKey: Hashable {
        let localeCode: String
        let unitsStyleRawValue: Int
    }

    private static var cache: [CacheKey: RelativeDateTimeFormatter] = [:]

    public static func formatter(
        localeCode: String,
        unitsStyle: RelativeDateTimeFormatter.UnitsStyle = .abbreviated
    ) -> RelativeDateTimeFormatter {
        let trimmed = localeCode.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveLocale = trimmed.isEmpty ? "en" : trimmed
        let key = CacheKey(localeCode: effectiveLocale, unitsStyleRawValue: unitsStyle.rawValue)
        if let existing = cache[key] {
            return existing
        }
        let created = RelativeDateTimeFormatter()
        created.locale = Locale(identifier: effectiveLocale)
        created.unitsStyle = unitsStyle
        cache[key] = created
        return created
    }

    public static func string(
        for date: Date,
        relativeTo referenceDate: Date = Date(),
        localeCode: String,
        unitsStyle: RelativeDateTimeFormatter.UnitsStyle = .abbreviated
    ) -> String {
        formatter(localeCode: localeCode, unitsStyle: unitsStyle)
            .localizedString(for: date, relativeTo: referenceDate)
    }
}

/// Thread-safe helper for human-readable local storage byte counts.
public enum PlumeByteFormatter {
    public static func format(_ bytes: UInt64, localeCode: String = "en") -> String {
        let clamped = Int64(min(bytes, UInt64(Int64.max)))
        let style = ByteCountFormatStyle(
            style: .file,
            allowedUnits: [.bytes, .kb, .mb, .gb],
            locale: Locale(identifier: localeCode)
        )
        return style.format(clamped)
    }
}

/// Locale-aware formatting helpers for storage diagnostic metadata.
public enum PlumeStorageFormatter {
    public static func accountMeta(
        messageCount: UInt64,
        attachmentCount: UInt64,
        localeCode: String
    ) -> String {
        let msgKey = messageCount == 1
            ? "diagnostics.storage.message_count.one"
            : "diagnostics.storage.message_count.other"
        let attKey = attachmentCount == 1
            ? "diagnostics.storage.attachment_count.one"
            : "diagnostics.storage.attachment_count.other"
        let msgText = L10n.format(msgKey, localeCode: localeCode, Int(min(messageCount, UInt64(Int.max))))
        let attText = L10n.format(attKey, localeCode: localeCode, Int(min(attachmentCount, UInt64(Int.max))))
        return "\(msgText) · \(attText)"
    }
}

/// Pure presentation state for diagnostics cards so view state transitions are deterministic and unit-testable.
public enum DiagnosticsPanelState: Equatable, Sendable {
    case loading
    case loaded
    case empty
    case error(String?)
}

public enum DiagnosticsStateResolver {
    public static func resolveSyncHealth(
        report: SyncHealthReport?,
        isLoading: Bool,
        error: String?
    ) -> DiagnosticsPanelState {
        if let report {
            return report.accounts.isEmpty ? .empty : .loaded
        }
        if isLoading {
            return .loading
        }
        return .error(error)
    }

    public static func resolveStorage(
        breakdown: StorageBreakdown?,
        isLoading: Bool,
        error: String?
    ) -> DiagnosticsPanelState {
        if breakdown != nil {
            return .loaded
        }
        if isLoading {
            return .loading
        }
        return .error(error)
    }
}
