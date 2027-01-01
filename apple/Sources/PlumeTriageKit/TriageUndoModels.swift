import Foundation
import PlumeModels

// MARK: - Triage Action Undo Models

/// Reversible mail triage actions captured on the session undo stack (`⌘Z`).
public enum TriageUndoActionKind: Sendable, Equatable {
    case archive
    case delete
    case setRead(Bool)
    case setStarred(Bool)
    case setMuted(Bool)
    case move(toFolder: String)

    /// Returns `true` when performing this action resolves an inbox item and contributes
    /// to today's Inbox Zero triage progress counter.
    public var countsTowardDailyTriage: Bool {
        switch self {
        case .archive, .delete:
            return true
        case .setMuted(let muted):
            return muted
        case .move(let folder):
            return folder.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() != "INBOX"
        case .setRead, .setStarred:
            return false
        }
    }
}

/// Exact prior per-message state captured before a single or batch triage mutation.
public struct TriageUndoItemSnapshot: Sendable, Equatable {
    public let messageId: String
    public let accountId: String
    public let previousFolder: String
    public let wasRead: Bool
    public let wasStarred: Bool
    public let wasMuted: Bool
    public let threadId: String
    public let wasNeedsReply: Bool

    public init(
        messageId: String,
        accountId: String,
        previousFolder: String,
        wasRead: Bool,
        wasStarred: Bool,
        wasMuted: Bool,
        threadId: String = "",
        wasNeedsReply: Bool = false
    ) {
        self.messageId = messageId
        self.accountId = accountId
        self.previousFolder = previousFolder
        self.wasRead = wasRead
        self.wasStarred = wasStarred
        self.wasMuted = wasMuted
        self.threadId = threadId
        self.wasNeedsReply = wasNeedsReply
    }
}

/// One reversible triage entry on the undo stack, representing 1 or more messages.
public struct TriageUndoEntry: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let kind: TriageUndoActionKind
    public let items: [TriageUndoItemSnapshot]
    public let createdAt: Date

    public var count: Int { items.count }

    /// Counts how many items in this undo entry belong to the given normalized thread ID.
    /// Used when reverting thread-level actions (e.g. `.setMuted`) so multi-message threads
    /// accurately decrement `todayTriagedCount` by the exact number of restored messages.
    public func itemCount(forThreadId threadId: String) -> Int {
        let target = threadId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { return 0 }
        return items.reduce(into: 0) { acc, item in
            if item.threadId.trimmingCharacters(in: .whitespacesAndNewlines) == target {
                acc += 1
            }
        }
    }

    /// Returns the message IDs (preserving entry order) whose `needsReply` flag must be
    /// restored after moving messages back to their previous folders during undo.
    public func needsReplyRestorationIds(forRestoredMessageIds restoredIds: Set<String>) -> [String] {
        items.compactMap { item in
            item.wasNeedsReply && restoredIds.contains(item.messageId) ? item.messageId : nil
        }
    }

    /// Returns the message IDs (preserving entry order) whose unread (`!wasRead`) flag must be
    /// restored after unmuting threads during undo, scoped strictly to `restoredThreadIds`.
    public func unreadRestorationIds(forRestoredThreadIds restoredThreadIds: Set<String>) -> [String] {
        guard !restoredThreadIds.isEmpty else { return [] }
        let normalizedThreads = Set(
            restoredThreadIds
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        )
        guard !normalizedThreads.isEmpty else { return [] }
        return items.compactMap { item in
            let tid = item.threadId.trimmingCharacters(in: .whitespacesAndNewlines)
            return !item.wasRead && !tid.isEmpty && normalizedThreads.contains(tid) ? item.messageId : nil
        }
    }

    /// Returns the message IDs (preserving entry order) whose `needsReply` flag must be
    /// restored after unmuting threads during undo, scoped strictly to `restoredThreadIds`.
    public func needsReplyRestorationIds(forRestoredThreadIds restoredThreadIds: Set<String>) -> [String] {
        guard !restoredThreadIds.isEmpty else { return [] }
        let normalizedThreads = Set(
            restoredThreadIds
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        )
        guard !normalizedThreads.isEmpty else { return [] }
        return items.compactMap { item in
            let tid = item.threadId.trimmingCharacters(in: .whitespacesAndNewlines)
            return item.wasNeedsReply && !tid.isEmpty && normalizedThreads.contains(tid) ? item.messageId : nil
        }
    }

    public init(
        id: UUID = UUID(),
        kind: TriageUndoActionKind,
        items: [TriageUndoItemSnapshot],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.items = items
        self.createdAt = createdAt
    }

    /// Returns a copy with all snapshots belonging to `accountId` removed, or `nil` if none remain.
    public func filteringOutAccount(_ accountId: String) -> TriageUndoEntry? {
        let remaining = items.filter { $0.accountId != accountId }
        guard !remaining.isEmpty else { return nil }
        if remaining.count == items.count { return self }
        return TriageUndoEntry(id: id, kind: kind, items: remaining, createdAt: createdAt)
    }

    /// Localized human-readable summary for the floating Undo toast.
    public func localizedSummary(localeCode: String) -> String {
        let n = Int64(items.count)
        switch kind {
        case .archive:
            return n == 1
                ? L10n.string("toast.archived", localeCode: localeCode)
                : L10n.format("toast.batch_archived", localeCode: localeCode, n)
        case .delete:
            return n == 1
                ? L10n.string("toast.moved_to_trash", localeCode: localeCode)
                : L10n.format("toast.batch_deleted", localeCode: localeCode, n)
        case .setRead(let read):
            if n == 1 {
                return L10n.string(read ? "toast.marked_read" : "toast.marked_unread", localeCode: localeCode)
            }
            return TriageFlowL10n.format(
                read ? "undo.action.marked_read_many" : "undo.action.marked_unread_many",
                localeCode: localeCode,
                n
            )
        case .setStarred(let starred):
            if n == 1 {
                return L10n.string(starred ? "toast.starred" : "toast.unstarred", localeCode: localeCode)
            }
            return TriageFlowL10n.format(
                starred ? "undo.action.starred_many" : "undo.action.unstarred_many",
                localeCode: localeCode,
                n
            )
        case .setMuted(let muted):
            return TriageFlowL10n.string(
                muted ? "undo.action.muted" : "undo.action.unmuted",
                localeCode: localeCode
            )
        case .move(let folder):
            if folder.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "INBOX" {
                return n == 1
                    ? L10n.string("toast.moved_to_inbox", localeCode: localeCode)
                    : L10n.format("toast.batch_moved_to_inbox", localeCode: localeCode, n)
            }
            return n == 1
                ? TriageFlowL10n.format("undo.action.moved_one", localeCode: localeCode, folder)
                : TriageFlowL10n.format("undo.action.moved_many", localeCode: localeCode, n, folder)
        }
    }
}

/// Bounded LIFO value-type stack for session-scoped triage action undo (`maxCapacity = 25`).
public struct TriageUndoStack: Sendable, Equatable {
    public static let defaultMaxCapacity = 25

    public let maxCapacity: Int
    private var entries: [TriageUndoEntry] = []

    public init(maxCapacity: Int = defaultMaxCapacity) {
        self.maxCapacity = max(1, maxCapacity)
    }

    public var isEmpty: Bool { entries.isEmpty }
    public var count: Int { entries.count }
    public var peek: TriageUndoEntry? { entries.last }

    public mutating func push(_ entry: TriageUndoEntry) {
        guard !entry.items.isEmpty else { return }
        entries.append(entry)
        if entries.count > maxCapacity {
            entries.removeFirst(entries.count - maxCapacity)
        }
    }

    public mutating func pop() -> TriageUndoEntry? {
        entries.popLast()
    }

    public mutating func clear() {
        entries.removeAll()
    }

    /// Prunes all snapshots belonging to `accountId`, dropping any entries that become empty.
    public mutating func removeAccount(_ accountId: String) {
        entries = entries.compactMap { $0.filteringOutAccount(accountId) }
    }
}

// MARK: - Inbox Zero Daily Progress Store

/// Persistent local counter tracking how many messages were triaged on the current local calendar day.
public final class InboxZeroProgressStore: @unchecked Sendable {
    private static let dayKeyStorageKey = "plume.inboxZero.dayKey"
    private static let countStorageKey = "plume.inboxZero.triagedCount"

    private let defaults: UserDefaults
    private let calendar: Calendar
    private let lock = NSLock()

    public init(defaults: UserDefaults = .standard, calendar: Calendar = .current) {
        self.defaults = defaults
        self.calendar = calendar
    }

    public func dayKey(for date: Date) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 1970
        let month = components.month ?? 1
        let day = components.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    private func todayCountLocked(for key: String) -> Int {
        guard defaults.string(forKey: Self.dayKeyStorageKey) == key else {
            return 0
        }
        return max(0, defaults.integer(forKey: Self.countStorageKey))
    }

    public func todayCount(for date: Date = Date()) -> Int {
        let key = dayKey(for: date)
        lock.lock()
        defer { lock.unlock() }
        return todayCountLocked(for: key)
    }

    @discardableResult
    public func recordTriaged(count: Int, on date: Date = Date()) -> Int {
        let key = dayKey(for: date)
        lock.lock()
        defer { lock.unlock() }
        let current = todayCountLocked(for: key)
        guard count > 0 else { return current }
        let updated = current + count
        defaults.set(key, forKey: Self.dayKeyStorageKey)
        defaults.set(updated, forKey: Self.countStorageKey)
        return updated
    }

    @discardableResult
    public func revertTriaged(count: Int, on date: Date = Date()) -> Int {
        let key = dayKey(for: date)
        lock.lock()
        defer { lock.unlock() }
        let current = todayCountLocked(for: key)
        guard count > 0 else { return current }
        let updated = max(0, current - count)
        defaults.set(key, forKey: Self.dayKeyStorageKey)
        defaults.set(updated, forKey: Self.countStorageKey)
        return updated
    }
}

// MARK: - Command Palette MRU Recents Store

/// Persistent bounded most-recently-used store for `⌘K` Command Palette commands.
public final class CommandPaletteRecentsStore: @unchecked Sendable {
    public static let defaultMaxCapacity = 10
    private static let storageKey = "plume.commandPalette.recentIds"

    private let defaults: UserDefaults
    private let lock = NSLock()
    public let maxCapacity: Int

    public init(defaults: UserDefaults = .standard, maxCapacity: Int = defaultMaxCapacity) {
        self.defaults = defaults
        self.maxCapacity = max(1, maxCapacity)
    }

    private func recentCommandIdsLocked() -> [String] {
        defaults.stringArray(forKey: Self.storageKey) ?? []
    }

    public func recentCommandIds() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return recentCommandIdsLocked()
    }

    public func recordUse(commandId: String) {
        let trimmed = commandId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        var ids = recentCommandIdsLocked().filter { $0 != trimmed }
        ids.insert(trimmed, at: 0)
        if ids.count > maxCapacity {
            ids = Array(ids.prefix(maxCapacity))
        }
        defaults.set(ids, forKey: Self.storageKey)
    }

    public func recencyRank(for commandId: String) -> Int? {
        lock.lock()
        defer { lock.unlock() }
        return recentCommandIdsLocked().firstIndex(of: commandId)
    }

    public func clear() {
        lock.lock()
        defer { lock.unlock() }
        defaults.removeObject(forKey: Self.storageKey)
    }
}

// MARK: - Command Palette Recency Ranking

public struct CommandPaletteRankCandidate: Sendable, Equatable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let keywords: String

    public init(id: String, title: String, subtitle: String, keywords: String) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.keywords = keywords
    }
}

public enum CommandPaletteRanking {
    /// Filters and ranks candidate command indices using query match strength and MRU recency.
    /// - When `query` is empty: returns all indices sorted by MRU rank first, then original order.
    /// - When `query` is non-empty: matches against title/subtitle/keywords, ordering title prefix
    ///   matches > title substring matches > subtitle/keyword matches, breaking ties by MRU rank.
    public static func rankedIndices(
        candidates: [CommandPaletteRankCandidate],
        query: String,
        recents: CommandPaletteRecentsStore
    ) -> [Int] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let recentIds = recents.recentCommandIds()
        var rankById: [String: Int] = [:]
        for (idx, id) in recentIds.enumerated() {
            rankById[id] = idx
        }

        if trimmed.isEmpty {
            return candidates.indices.sorted { lhs, rhs in
                let lRank = rankById[candidates[lhs].id] ?? Int.max
                let rRank = rankById[candidates[rhs].id] ?? Int.max
                if lRank != rRank { return lRank < rRank }
                return lhs < rhs
            }
        }

        let q = trimmed.lowercased()
        struct ScoredIndex {
            let index: Int
            let tier: Int
            let mruRank: Int
        }

        var matches: [ScoredIndex] = []
        matches.reserveCapacity(candidates.count)
        for (idx, candidate) in candidates.enumerated() {
            let titleLower = candidate.title.lowercased()
            let subtitleLower = candidate.subtitle.lowercased()
            let keywordsLower = candidate.keywords.lowercased()

            let tier: Int?
            if titleLower.hasPrefix(q) {
                tier = 0
            } else if titleLower.contains(q) {
                tier = 1
            } else if subtitleLower.contains(q) || keywordsLower.contains(q) {
                tier = 2
            } else {
                tier = nil
            }

            if let tier {
                matches.append(ScoredIndex(
                    index: idx,
                    tier: tier,
                    mruRank: rankById[candidate.id] ?? Int.max
                ))
            }
        }

        return matches.sorted { lhs, rhs in
            if lhs.tier != rhs.tier { return lhs.tier < rhs.tier }
            if lhs.mruRank != rhs.mruRank { return lhs.mruRank < rhs.mruRank }
            return lhs.index < rhs.index
        }.map(\.index)
    }
}

// MARK: - Inbox Zero State Eligibility

public enum InboxZeroEligibility {
    public static func shouldShowInboxZero(
        isUnifiedInbox: Bool,
        searchText: String,
        unreadOnly: Bool,
        isLoading: Bool,
        messageCount: Int
    ) -> Bool {
        guard isUnifiedInbox, !isLoading, messageCount == 0, !unreadOnly else {
            return false
        }
        return searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

