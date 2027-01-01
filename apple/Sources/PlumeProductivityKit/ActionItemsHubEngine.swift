import Foundation
import PlumeModels

// MARK: - Hub Domain Models

public enum ActionItemBucket: String, CaseIterable, Codable, Sendable, Equatable, Hashable, Identifiable {
    case overdue
    case dueToday
    case dueThisWeek
    case noDueDate
    case completed

    public var id: String { rawValue }

    public var sortOrder: Int {
        switch self {
        case .overdue: 0
        case .dueToday: 1
        case .dueThisWeek: 2
        case .noDueDate: 3
        case .completed: 4
        }
    }

    public var systemImage: String {
        switch self {
        case .overdue: "exclamationmark.circle.fill"
        case .dueToday: "sun.max.fill"
        case .dueThisWeek: "calendar"
        case .noDueDate: "tray.full"
        case .completed: "checkmark.circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .overdue: ActionItemsHubL10n.string("hub.bucket.overdue", localeCode: localeCode)
        case .dueToday: ActionItemsHubL10n.string("hub.bucket.due_today", localeCode: localeCode)
        case .dueThisWeek: ActionItemsHubL10n.string("hub.bucket.due_this_week", localeCode: localeCode)
        case .noDueDate: ActionItemsHubL10n.string("hub.bucket.no_due_date", localeCode: localeCode)
        case .completed: ActionItemsHubL10n.string("hub.bucket.completed", localeCode: localeCode)
        }
    }
}

public enum ActionItemFilter: String, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case all
    case open
    case overdue
    case dueToday
    case dueThisWeek
    case completed

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .all: ActionItemsHubL10n.string("hub.filter.all", localeCode: localeCode)
        case .open: ActionItemsHubL10n.string("hub.filter.open", localeCode: localeCode)
        case .overdue: ActionItemsHubL10n.string("hub.filter.overdue", localeCode: localeCode)
        case .dueToday: ActionItemsHubL10n.string("hub.filter.due_today", localeCode: localeCode)
        case .dueThisWeek: ActionItemsHubL10n.string("hub.filter.due_this_week", localeCode: localeCode)
        case .completed: ActionItemsHubL10n.string("hub.filter.completed", localeCode: localeCode)
        }
    }

    public func matches(_ entry: ActionHubEntry) -> Bool {
        switch self {
        case .all: true
        case .open: !entry.task.isCompleted
        case .overdue: entry.bucket == .overdue
        case .dueToday: entry.bucket == .dueToday
        case .dueThisWeek: entry.bucket == .dueThisWeek
        case .completed: entry.bucket == .completed
        }
    }
}

public enum ActionItemSort: String, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case urgency
    case newestMessage
    case subject

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .urgency: ActionItemsHubL10n.string("hub.sort.urgency", localeCode: localeCode)
        case .newestMessage: ActionItemsHubL10n.string("hub.sort.newest_message", localeCode: localeCode)
        case .subject: ActionItemsHubL10n.string("hub.sort.subject", localeCode: localeCode)
        }
    }
}

public struct ActionHubEntry: Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let messageId: String
    public let accountId: String?
    public let messageSubject: String
    public let senderDisplay: String
    public let messageDateTs: Int64
    public var task: EmailActionTask
    public var bucket: ActionItemBucket
    public let isDemoEntry: Bool

    public init(
        messageId: String,
        accountId: String?,
        messageSubject: String,
        senderDisplay: String,
        messageDateTs: Int64,
        task: EmailActionTask,
        bucket: ActionItemBucket,
        isDemoEntry: Bool = false
    ) {
        self.id = "\(messageId)::\(task.id)"
        self.messageId = messageId
        self.accountId = accountId
        self.messageSubject = messageSubject
        self.senderDisplay = senderDisplay
        self.messageDateTs = messageDateTs
        self.task = task
        self.bucket = bucket
        self.isDemoEntry = isDemoEntry
    }

    public var canOpenMessage: Bool {
        let trimmed = messageId.trimmingCharacters(in: .whitespacesAndNewlines)
        return !isDemoEntry
            && !trimmed.isEmpty
            && trimmed != ActionItemsHubEngine.personalInboxMessageId
    }
}

public struct ActionHubSummary: Sendable, Equatable {
    public let openCount: Int
    public let overdueCount: Int
    public let dueTodayCount: Int
    public let dueThisWeekCount: Int
    public let noDueDateCount: Int
    public let completedCount: Int
    public let exportedCount: Int

    public var totalCount: Int {
        openCount + completedCount
    }

    public init(
        openCount: Int,
        overdueCount: Int,
        dueTodayCount: Int,
        dueThisWeekCount: Int,
        noDueDateCount: Int = 0,
        completedCount: Int,
        exportedCount: Int
    ) {
        self.openCount = openCount
        self.overdueCount = overdueCount
        self.dueTodayCount = dueTodayCount
        self.dueThisWeekCount = dueThisWeekCount
        self.noDueDateCount = noDueDateCount
        self.completedCount = completedCount
        self.exportedCount = exportedCount
    }
}

// MARK: - Aggregation Engine

public enum ActionItemsHubEngine: Sendable {
    public static let personalInboxMessageId = "plume-personal-inbox"

    private static let automatedLocalPartSubstrings = [
        "noreply", "no-reply", "no_reply", "donotreply", "do-not-reply", "do_not_reply", "mailer-daemon",
    ]
    private static let automatedLocalPartExact: Set<String> = [
        "notifications", "notification", "automated", "autoreply", "auto-reply", "postmaster", "bounce", "bounces",
    ]
    private static let suppressedFolderTokens: Set<String> = [
        "trash", "deleted", "deleted items", "deleted messages", "bin", "draft", "drafts", "已删除", "废纸篓", "草稿箱",
    ]

    public static func bucket(
        for task: EmailActionTask,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        calendar: Calendar = .current
    ) -> ActionItemBucket {
        if task.isCompleted {
            return .completed
        }
        guard let dueTs = task.dueDateTs else {
            return .noDueDate
        }
        let nowDate = Date(timeIntervalSince1970: TimeInterval(nowTs))
        let startOfToday = calendar.startOfDay(for: nowDate)
        let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday)
            ?? startOfToday.addingTimeInterval(86_400)
        let endOfWeek = calendar.date(byAdding: .day, value: 8, to: startOfToday)
            ?? startOfToday.addingTimeInterval(8 * 86_400)
        let dueDate = Date(timeIntervalSince1970: TimeInterval(dueTs))

        if dueDate < startOfToday {
            return .overdue
        }
        if dueDate < startOfTomorrow {
            return .dueToday
        }
        if dueDate < endOfWeek {
            return .dueThisWeek
        }
        return .noDueDate
    }

    public static func buildEntries(
        records: [PersistedMessageTaskRecord],
        messages: [MessageSummary],
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        calendar: Calendar = .current,
        includeDemoFallback: Bool = false,
        localeCode: String = "en"
    ) -> [ActionHubEntry] {
        let recordsById = Dictionary(uniqueKeysWithValues: records.map { ($0.messageId, $0) })
        var processedIds: Set<String> = []
        var entries: [ActionHubEntry] = []

        for msg in messages {
            guard processedIds.insert(msg.id).inserted else { continue }
            let tasks = resolvedTasks(for: msg, record: recordsById[msg.id])
            guard !tasks.isEmpty else { continue }

            let subject = msg.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            let displaySubject = subject.isEmpty ? "(No Subject)" : subject
            let sender = msg.from.displayLabel

            for task in tasks {
                entries.append(
                    ActionHubEntry(
                        messageId: msg.id,
                        accountId: msg.accountId,
                        messageSubject: displaySubject,
                        senderDisplay: sender,
                        messageDateTs: msg.dateTs,
                        task: task,
                        bucket: bucket(for: task, nowTs: nowTs, calendar: calendar),
                        isDemoEntry: false
                    )
                )
            }
        }

        for record in records where !processedIds.contains(record.messageId) {
            let isPersonal = record.messageId == personalInboxMessageId
            let subject = ActionItemsHubL10n.string(
                isPersonal ? "hub.personal_inbox.subject" : "hub.unknown_message.subject",
                localeCode: localeCode
            )
            let sender = ActionItemsHubL10n.string(
                isPersonal ? "hub.personal_inbox.sender" : "hub.unknown_message.sender",
                localeCode: localeCode
            )

            for task in record.tasks {
                entries.append(
                    ActionHubEntry(
                        messageId: record.messageId,
                        accountId: nil,
                        messageSubject: subject,
                        senderDisplay: sender,
                        messageDateTs: record.updatedAtTs,
                        task: task,
                        bucket: bucket(for: task, nowTs: nowTs, calendar: calendar),
                        isDemoEntry: false
                    )
                )
            }
        }

        if entries.isEmpty && includeDemoFallback {
            return demoEntries(nowTs: nowTs, calendar: calendar)
        }
        return entries
    }

    public static func filterAndSort(
        _ entries: [ActionHubEntry],
        filter: ActionItemFilter,
        query: String,
        sort: ActionItemSort
    ) -> [ActionHubEntry] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = entries.filter { entry in
            guard filter.matches(entry) else { return false }
            guard !trimmedQuery.isEmpty else { return true }
            return entry.task.title.localizedCaseInsensitiveContains(trimmedQuery)
                || entry.messageSubject.localizedCaseInsensitiveContains(trimmedQuery)
                || entry.senderDisplay.localizedCaseInsensitiveContains(trimmedQuery)
                || (entry.task.dueHint?.localizedCaseInsensitiveContains(trimmedQuery) ?? false)
        }

        return filtered.sorted { lhs, rhs in
            switch sort {
            case .urgency:
                if lhs.bucket.sortOrder != rhs.bucket.sortOrder {
                    return lhs.bucket.sortOrder < rhs.bucket.sortOrder
                }
                switch (lhs.task.dueDateTs, rhs.task.dueDateTs) {
                case let (lDue?, rDue?) where lDue != rDue:
                    return lDue < rDue
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                default:
                    break
                }
                if lhs.messageDateTs != rhs.messageDateTs {
                    return lhs.messageDateTs > rhs.messageDateTs
                }
                return lhs.id < rhs.id

            case .newestMessage:
                if lhs.messageDateTs != rhs.messageDateTs {
                    return lhs.messageDateTs > rhs.messageDateTs
                }
                if lhs.bucket.sortOrder != rhs.bucket.sortOrder {
                    return lhs.bucket.sortOrder < rhs.bucket.sortOrder
                }
                return lhs.id < rhs.id

            case .subject:
                let cmp = lhs.messageSubject.localizedCaseInsensitiveCompare(rhs.messageSubject)
                if cmp != .orderedSame {
                    return cmp == .orderedAscending
                }
                if lhs.bucket.sortOrder != rhs.bucket.sortOrder {
                    return lhs.bucket.sortOrder < rhs.bucket.sortOrder
                }
                return lhs.id < rhs.id
            }
        }
    }

    public static func summarize(_ entries: [ActionHubEntry]) -> ActionHubSummary {
        var overdue = 0
        var dueToday = 0
        var dueThisWeek = 0
        var noDueDate = 0
        var completed = 0
        var exported = 0

        for entry in entries {
            switch entry.bucket {
            case .overdue: overdue += 1
            case .dueToday: dueToday += 1
            case .dueThisWeek: dueThisWeek += 1
            case .noDueDate: noDueDate += 1
            case .completed: completed += 1
            }
            if entry.task.exportedToReminders {
                exported += 1
            }
        }

        return ActionHubSummary(
            openCount: entries.count - completed,
            overdueCount: overdue,
            dueTodayCount: dueToday,
            dueThisWeekCount: dueThisWeek,
            noDueDateCount: noDueDate,
            completedCount: completed,
            exportedCount: exported
        )
    }

    public static func exportMarkdown(entries: [ActionHubEntry], localeCode: String = "en") -> String {
        var lines: [String] = [ActionItemsHubL10n.string("hub.markdown.header", localeCode: localeCode)]
        let openLabel = ActionItemsHubL10n.string("hub.markdown.open_link", localeCode: localeCode)

        for bucket in ActionItemBucket.allCases {
            let bucketEntries = entries.filter { $0.bucket == bucket }
            guard !bucketEntries.isEmpty else { continue }
            lines.append("")
            lines.append("## \(bucket.localizedTitle(localeCode: localeCode)) (\(bucketEntries.count))")
            for entry in bucketEntries {
                let box = entry.task.isCompleted ? "[x]" : "[ ]"
                let duePart: String
                if let due = entry.task.dueHint, !due.isEmpty {
                    duePart = " (\(due))"
                } else {
                    duePart = ""
                }

                let sourcePart: String
                if entry.canOpenMessage {
                    let deepLink = PlumeDeepLinkBuilder.messageURLString(id: entry.messageId, accountId: entry.accountId)
                    sourcePart = " — \(entry.messageSubject) ([\(openLabel)](\(deepLink)))"
                } else if !entry.messageSubject.isEmpty {
                    sourcePart = " — \(entry.messageSubject)"
                } else {
                    sourcePart = ""
                }
                lines.append("- \(box) \(entry.task.title)\(duePart)\(sourcePart)")
            }
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Helpers

    private static func resolvedTasks(
        for summary: MessageSummary,
        record: PersistedMessageTaskRecord?
    ) -> [EmailActionTask] {
        let suppressed = shouldSuppress(summary: summary)
        let extracted: [EmailActionTask]
        if suppressed {
            extracted = []
        } else {
            extracted = EmailActionTaskExtractor.extract(
                subject: summary.subject,
                textBody: summary.snippet,
                htmlBody: nil,
                referenceDate: Date(timeIntervalSince1970: TimeInterval(summary.dateTs))
            )
        }

        guard let record else { return extracted }

        let extractedById = Dictionary(uniqueKeysWithValues: extracted.map { ($0.id, $0) })
        var merged: [EmailActionTask] = []
        var seenIds: Set<String> = []

        for var saved in record.tasks {
            if !saved.isUserCreated && record.dismissedExtractedIds.contains(saved.id) {
                continue
            }
            if let fresh = extractedById[saved.id] {
                saved.dueHint = saved.dueHint ?? fresh.dueHint
                saved.dueDateTs = saved.dueDateTs ?? fresh.dueDateTs
            }
            merged.append(saved)
            seenIds.insert(saved.id)
        }

        for item in extracted where !seenIds.contains(item.id) && !record.dismissedExtractedIds.contains(item.id) {
            merged.append(item)
            seenIds.insert(item.id)
        }
        return merged
    }

    private static func shouldSuppress(summary: MessageSummary) -> Bool {
        if summary.isDraft || summary.otpCode?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
            return true
        }
        if summary.category == .promotions || summary.category == .newsletters {
            return true
        }
        let lowerFolder = summary.folderPath.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if suppressedFolderTokens.contains(lowerFolder)
            || suppressedFolderTokens.contains(where: { lowerFolder.hasSuffix("/\($0)") || lowerFolder.hasSuffix(":\($0)") }) {
            return true
        }
        let fromAddr = summary.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let parts = fromAddr.split(separator: "@", omittingEmptySubsequences: false)
        if parts.count == 2 {
            let localPart = String(parts[0])
            if automatedLocalPartExact.contains(localPart)
                || automatedLocalPartSubstrings.contains(where: { localPart.contains($0) }) {
                return true
            }
        }
        return false
    }

    private static func demoEntries(nowTs: Int64, calendar: Calendar) -> [ActionHubEntry] {
        let nowDate = Date(timeIntervalSince1970: TimeInterval(nowTs))
        let startOfToday = calendar.startOfDay(for: nowDate)

        func ts(daysOffset: Int, hour: Int) -> Int64 {
            let day = calendar.date(byAdding: .day, value: daysOffset, to: startOfToday) ?? startOfToday
            let date = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
            return Int64(date.timeIntervalSince1970)
        }

        let samples: [(id: String, msgId: String, subject: String, sender: String, msgTs: Int64, title: String, hint: String?, dueTs: Int64?, done: Bool, exported: Bool)] = [
            (
                "demo-overdue-1",
                "demo:INBOX:101",
                "Re: Q1 Enterprise MSA Addendum",
                "Marcus Vance",
                nowTs - 95_000,
                "Sign Q1 MSA addendum and return to legal",
                "Yesterday 5pm",
                ts(daysOffset: -1, hour: 17),
                false,
                false
            ),
            (
                "demo-today-1",
                "demo:INBOX:102",
                "Re: Plume macOS 原生客户端视觉与交互定稿评审",
                "林知遥",
                nowTs - 18_000,
                "今天下午 4 点前回复确认快捷键对照表与毛玻璃定稿",
                "今天下午 4 点前",
                ts(daysOffset: 0, hour: 16),
                false,
                false
            ),
            (
                "demo-today-2",
                "demo:INBOX:103",
                "Q2 Cloud Infrastructure Budget",
                "Elena Rostova",
                nowTs - 10_800,
                "Approve Q2 cloud infrastructure budget before EOD",
                "Before EOD",
                ts(daysOffset: 0, hour: 18),
                false,
                true
            ),
            (
                "demo-week-1",
                "demo:INBOX:104",
                "架构周报：本地引擎并发优化与发布节奏",
                "周明远",
                nowTs - 120_000,
                "本周内完成并发模型评审并同步压测报告",
                "3 days",
                ts(daysOffset: 3, hour: 17),
                false,
                false
            ),
            (
                "demo-nodue-1",
                "demo:INBOX:105",
                "Team Onboarding Checklist Refresh",
                "Chloe Park",
                nowTs - 200_000,
                "Share updated macOS onboarding guide with new hires",
                nil,
                nil,
                false,
                false
            ),
            (
                "demo-done-1",
                "demo:INBOX:106",
                "3 月供应商对账与发票归档",
                "财务部",
                nowTs - 260_000,
                "核对 3 月供应商发票并归档付款凭证",
                "Completed",
                ts(daysOffset: -2, hour: 15),
                true,
                true
            ),
        ]

        return samples.map { item in
            let task = EmailActionTask(
                id: item.id,
                title: item.title,
                dueHint: item.hint,
                dueDateTs: item.dueTs,
                isCompleted: item.done,
                isUserCreated: false,
                exportedToReminders: item.exported
            )
            return ActionHubEntry(
                messageId: item.msgId,
                accountId: "demo",
                messageSubject: item.subject,
                senderDisplay: item.sender,
                messageDateTs: item.msgTs,
                task: task,
                bucket: bucket(for: task, nowTs: nowTs, calendar: calendar),
                isDemoEntry: true
            )
        }
    }
}
