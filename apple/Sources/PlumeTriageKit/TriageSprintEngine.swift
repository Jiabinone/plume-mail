import Foundation
import PlumeModels

public extension Notification.Name {
    static let plumeOpenTriageSprint = Notification.Name("plume.openTriageSprint")
}

/// Queue filtering scope for the Inbox Zero Speed-Triage Deck.
public enum TriageSprintScope: String, CaseIterable, Identifiable, Sendable, Hashable {
    case unread
    case needsReply = "needs_reply"
    case recent

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .unread: "sprint.scope.unread"
        case .needsReply: "sprint.scope.needs_reply"
        case .recent: "sprint.scope.recent"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TriageSprintL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Single-key triage actions that advance the Speed-Triage Deck.
public enum TriageSprintAction: String, CaseIterable, Sendable, Hashable {
    case archive
    case delete
    case markRead = "mark_read"
    case snooze
    case skip

    public var countsAsProcessed: Bool {
        self != .skip
    }
}

/// Quick snooze presets offered inline (`H`) during a triage sprint.
public enum TriageSprintSnoozePreset: String, Codable, CaseIterable, Identifiable, Sendable, Hashable {
    case oneHour = "1h"
    case tomorrowNineAm = "tomorrow_9am"
    case nextMondayNineAm = "next_monday_9am"

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .oneHour: "sprint.snooze.one_hour"
        case .tomorrowNineAm: "sprint.snooze.tomorrow_9am"
        case .nextMondayNineAm: "sprint.snooze.next_monday_9am"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TriageSprintL10n.string(l10nKey, localeCode: localeCode)
    }

    /// Computes a deterministic future snooze timestamp relative to `now`.
    public func targetDate(from now: Date = Date(), calendar: Calendar = .current) -> Date {
        switch self {
        case .oneHour:
            return now.addingTimeInterval(3600)
        case .tomorrowNineAm:
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
            return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
        case .nextMondayNineAm:
            // Weekday 2 == Monday in Gregorian calendars.
            let components = DateComponents(hour: 9, minute: 0, second: 0, weekday: 2)
            if let next = calendar.nextDate(
                after: now,
                matching: components,
                matchingPolicy: .nextTime,
                direction: .forward
            ) {
                return next
            }
            let weekAhead = calendar.date(byAdding: .day, value: 7, to: now) ?? now.addingTimeInterval(7 * 86_400)
            return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: weekAhead) ?? weekAhead
        }
    }
}

/// Reversible step recorded when advancing through the sprint deck.
public struct TriageSprintUndoEntry: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let previousIndex: Int
    public let message: MessageSummary
    public let action: TriageSprintAction
    public let performedAt: Date

    public init(
        id: UUID = UUID(),
        previousIndex: Int,
        message: MessageSummary,
        action: TriageSprintAction,
        performedAt: Date = Date()
    ) {
        self.id = id
        self.previousIndex = previousIndex
        self.message = message
        self.action = action
        self.performedAt = performedAt
    }
}

/// Scorecard summary computed for an active or completed triage sprint.
public struct TriageSprintMetrics: Sendable, Equatable {
    public let totalQueued: Int
    public let processedCount: Int
    public let archivedCount: Int
    public let deletedCount: Int
    public let markedReadCount: Int
    public let snoozedCount: Int
    public let starredCount: Int
    public let skippedCount: Int
    public let elapsedSeconds: TimeInterval
    public let averageSecondsPerEmail: Double

    public init(
        totalQueued: Int,
        processedCount: Int,
        archivedCount: Int,
        deletedCount: Int,
        markedReadCount: Int,
        snoozedCount: Int,
        starredCount: Int,
        skippedCount: Int,
        elapsedSeconds: TimeInterval,
        averageSecondsPerEmail: Double
    ) {
        self.totalQueued = totalQueued
        self.processedCount = processedCount
        self.archivedCount = archivedCount
        self.deletedCount = deletedCount
        self.markedReadCount = markedReadCount
        self.snoozedCount = snoozedCount
        self.starredCount = starredCount
        self.skippedCount = skippedCount
        self.elapsedSeconds = elapsedSeconds
        self.averageSecondsPerEmail = averageSecondsPerEmail
    }
}

/// Pure-Swift value-type state machine backing the Inbox Zero Speed-Triage Deck.
public struct TriageSprintSession: Sendable, Equatable {
    public let scope: TriageSprintScope
    public private(set) var queue: [MessageSummary]
    public private(set) var currentIndex: Int
    public let startedAt: Date
    public private(set) var completedAt: Date?
    public private(set) var isFinishedEarly: Bool
    public private(set) var undoStack: [TriageSprintUndoEntry]
    public private(set) var archivedCount: Int
    public private(set) var deletedCount: Int
    public private(set) var markedReadCount: Int
    public private(set) var snoozedCount: Int
    public private(set) var skippedCount: Int
    public private(set) var starredMessageIds: Set<String>

    public init(
        queue: [MessageSummary],
        scope: TriageSprintScope,
        startedAt: Date = Date()
    ) {
        self.scope = scope
        self.queue = queue
        self.currentIndex = 0
        self.startedAt = startedAt
        self.completedAt = nil
        self.isFinishedEarly = false
        self.undoStack = []
        self.archivedCount = 0
        self.deletedCount = 0
        self.markedReadCount = 0
        self.snoozedCount = 0
        self.skippedCount = 0
        self.starredMessageIds = []
    }

    public init(
        messages: [MessageSummary],
        scope: TriageSprintScope,
        vipAddresses: Set<String> = [],
        startedAt: Date = Date()
    ) {
        let built = TriageSprintEngine.buildQueue(
            messages: messages,
            scope: scope,
            vipAddresses: vipAddresses
        )
        self.init(queue: built, scope: scope, startedAt: startedAt)
    }

    public var totalCount: Int { queue.count }

    public var remainingCount: Int {
        max(0, queue.count - currentIndex)
    }

    public var currentMessage: MessageSummary? {
        guard !isFinishedEarly, queue.indices.contains(currentIndex) else { return nil }
        return queue[currentIndex]
    }

    public var nextMessage: MessageSummary? {
        guard !isFinishedEarly, queue.indices.contains(currentIndex + 1) else { return nil }
        return queue[currentIndex + 1]
    }

    public var isComplete: Bool {
        isFinishedEarly || currentIndex >= queue.count
    }

    public var canUndo: Bool {
        !undoStack.isEmpty
    }

    public var displayCardPosition: Int {
        guard !queue.isEmpty else { return 0 }
        return min(currentIndex + 1, queue.count)
    }

    public var progressFraction: Double {
        guard !queue.isEmpty else { return 0.0 }
        return min(1.0, max(0.0, Double(currentIndex) / Double(queue.count)))
    }

    public var processedCount: Int {
        archivedCount + deletedCount + markedReadCount + snoozedCount
    }

    public var starredCount: Int {
        starredMessageIds.count
    }

    /// Applies `action` to the current card, records an undo entry, and advances to the next card.
    @discardableResult
    public mutating func apply(action: TriageSprintAction, now: Date = Date()) -> TriageSprintUndoEntry? {
        guard !isFinishedEarly, queue.indices.contains(currentIndex) else { return nil }
        let message = queue[currentIndex]
        let entry = TriageSprintUndoEntry(
            previousIndex: currentIndex,
            message: message,
            action: action,
            performedAt: now
        )
        undoStack.append(entry)

        switch action {
        case .archive:
            archivedCount += 1
        case .delete:
            deletedCount += 1
        case .markRead:
            markedReadCount += 1
        case .snooze:
            snoozedCount += 1
        case .skip:
            skippedCount += 1
        }

        currentIndex += 1
        if currentIndex >= queue.count {
            completedAt = now
        }
        return entry
    }

    /// Toggles the starred state on the current card in-place without advancing the deck.
    @discardableResult
    public mutating func toggleStarOnCurrent() -> MessageSummary? {
        guard !isFinishedEarly, queue.indices.contains(currentIndex) else { return nil }
        queue[currentIndex].isStarred.toggle()
        let updated = queue[currentIndex]
        if updated.isStarred {
            starredMessageIds.insert(updated.id)
        } else {
            starredMessageIds.remove(updated.id)
        }
        return updated
    }

    /// Updates the current card in-place (for example after toggling labels or needs-reply)
    /// without advancing the deck.
    @discardableResult
    public mutating func updateCurrentMessage(_ transform: (inout MessageSummary) -> Void) -> MessageSummary? {
        guard !isFinishedEarly, queue.indices.contains(currentIndex) else { return nil }
        transform(&queue[currentIndex])
        return queue[currentIndex]
    }

    /// Re-orders only the remaining unprocessed cards (`currentIndex...`) by descending score
    /// (tie-breaking by `dateTs` descending, then `id`), leaving earlier cards untouched.
    public mutating func reorderRemaining(by scores: [String: Int]) {
        guard !isFinishedEarly, currentIndex < queue.count else { return }
        let prefix = Array(queue[..<currentIndex])
        let remaining = queue[currentIndex...].sorted { lhs, rhs in
            let lhsScore = scores[lhs.id] ?? 0
            let rhsScore = scores[rhs.id] ?? 0
            if lhsScore != rhsScore {
                return lhsScore > rhsScore
            }
            if lhs.dateTs != rhs.dateTs {
                return lhs.dateTs > rhs.dateTs
            }
            return lhs.id < rhs.id
        }
        queue = prefix + remaining
    }

    /// Restores the most recently triaged or skipped card to the front of the deck.
    @discardableResult
    public mutating func undo() -> TriageSprintUndoEntry? {
        guard let entry = undoStack.popLast() else { return nil }
        guard queue.indices.contains(entry.previousIndex) else { return nil }
        isFinishedEarly = false
        completedAt = nil
        currentIndex = entry.previousIndex
        queue[currentIndex] = entry.message

        switch entry.action {
        case .archive:
            archivedCount = max(0, archivedCount - 1)
        case .delete:
            deletedCount = max(0, deletedCount - 1)
        case .markRead:
            markedReadCount = max(0, markedReadCount - 1)
        case .snooze:
            snoozedCount = max(0, snoozedCount - 1)
        case .skip:
            skippedCount = max(0, skippedCount - 1)
        }
        return entry
    }

    /// Marks an active sprint as finished early so the user can inspect the scorecard.
    public mutating func finishEarly(now: Date = Date()) {
        guard !isComplete else { return }
        isFinishedEarly = true
        if completedAt == nil {
            completedAt = now
        }
    }

    /// Computes live or final scorecard metrics as of `now`.
    public func summary(now: Date = Date()) -> TriageSprintMetrics {
        let end = completedAt ?? now
        let elapsed = max(0, end.timeIntervalSince(startedAt))
        let processed = processedCount
        let avg = processed > 0 ? elapsed / Double(processed) : 0
        return TriageSprintMetrics(
            totalQueued: queue.count,
            processedCount: processed,
            archivedCount: archivedCount,
            deletedCount: deletedCount,
            markedReadCount: markedReadCount,
            snoozedCount: snoozedCount,
            starredCount: starredCount,
            skippedCount: skippedCount,
            elapsedSeconds: elapsed,
            averageSecondsPerEmail: avg
        )
    }
}

/// Deterministic queue builder and formatting utilities for Speed-Triage Sprint.
public enum TriageSprintEngine {
    /// Builds a deduplicated, scope-filtered, VIP-and-unread-prioritized sprint queue.
    public static func buildQueue(
        messages: [MessageSummary],
        scope: TriageSprintScope,
        vipAddresses: Set<String> = []
    ) -> [MessageSummary] {
        let normalizedVip = Set(
            vipAddresses
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
        )

        var seenIds = Set<String>()
        let eligible = messages.filter { msg in
            guard !msg.isDraft else { return false }
            let lowerFolder = msg.folderPath.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if lowerFolder.contains("trash") || lowerFolder.contains("deleted") || lowerFolder.contains("bin") {
                return false
            }
            guard seenIds.insert(msg.id).inserted else { return false }
            switch scope {
            case .unread:
                return !msg.isRead
            case .needsReply:
                return msg.needsReply
            case .recent:
                return true
            }
        }

        return eligible.sorted { lhs, rhs in
            let lhsVip = lhs.isVip || normalizedVip.contains(lhs.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
            let rhsVip = rhs.isVip || normalizedVip.contains(rhs.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
            if lhsVip != rhsVip {
                return lhsVip && !rhsVip
            }
            if lhs.isRead != rhs.isRead {
                return !lhs.isRead && rhs.isRead
            }
            if lhs.needsReply != rhs.needsReply {
                return lhs.needsReply && !rhs.needsReply
            }
            if lhs.dateTs != rhs.dateTs {
                return lhs.dateTs > rhs.dateTs
            }
            return lhs.id < rhs.id
        }
    }

    /// Selects `.unread` when non-empty, falling back to `.needsReply` or `.recent`
    /// so `--demo` and zero-unread inboxes always launch cleanly.
    public static func recommendedInitialScope(
        messages: [MessageSummary],
        vipAddresses: Set<String> = []
    ) -> TriageSprintScope {
        if !buildQueue(messages: messages, scope: .unread, vipAddresses: vipAddresses).isEmpty {
            return .unread
        }
        if !buildQueue(messages: messages, scope: .needsReply, vipAddresses: vipAddresses).isEmpty {
            return .needsReply
        }
        return .recent
    }

    /// Formats average seconds per email (`"--"` when `seconds <= 0`, `"4.2s"`, or `"1m 12s"`).
    public static func formatPace(seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else {
            return "--"
        }
        if seconds < 60 {
            return String(format: "%.1fs", locale: Locale(identifier: "en_US_POSIX"), seconds)
        }
        let whole = Int(seconds.rounded())
        let mins = whole / 60
        let secs = whole % 60
        return "\(mins)m \(secs)s"
    }

    /// Formats total elapsed session duration for EN / ZH-Hans display.
    public static func formatDuration(seconds: Double, localeCode: String = "en") -> String {
        let clamped = (seconds.isFinite && seconds > 0) ? Int(seconds.rounded()) : 0
        let mins = clamped / 60
        let secs = clamped % 60
        let isZh = TriageSprintL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        if mins == 0 {
            return isZh ? "\(secs) 秒" : "\(secs)s"
        }
        return isZh ? "\(mins) 分 \(secs) 秒" : "\(mins)m \(secs)s"
    }

    /// Normalizes plain-text preview bodies and falls back cleanly to the message snippet.
    public static func sanitizedPreviewBody(textBody: String?, snippet: String) -> String {
        let candidate = (textBody ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let raw = candidate.isEmpty ? snippet.trimmingCharacters(in: .whitespacesAndNewlines) : candidate
        guard !raw.isEmpty else { return "" }
        let collapsedNewlines = raw.replacingOccurrences(
            of: #"\n{3,}"#,
            with: "\n\n",
            options: .regularExpression
        )
        return collapsedNewlines
    }
}
