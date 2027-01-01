import Foundation
import PlumeModels
@testable import PlumeProductivityKit
import Testing

private func makeTempHubStoreURL(name: String = UUID().uuidString) -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("plume-action-hub-tests-\(name)", isDirectory: true)
        .appendingPathComponent("action-tasks.json")
}

private func makeHubSummary(
    id: String,
    accountId: String = "work",
    folderPath: String = "INBOX",
    subject: String,
    fromName: String? = "Alice Chen",
    fromAddress: String = "alice@studio.example.com",
    dateTs: Int64,
    snippet: String,
    isDraft: Bool = false,
    otpCode: String? = nil,
    category: MailCategory = .primary
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: accountId,
        folderPath: folderPath,
        uid: 100,
        threadId: "thread-\(id)",
        subject: subject,
        from: EmailAddress(name: fromName, address: fromAddress),
        to: [EmailAddress(name: "Jiabin", address: "jiabin@studio.example.com")],
        dateTs: dateTs,
        snippet: snippet,
        isRead: false,
        isStarred: false,
        isDraft: isDraft,
        hasAttachments: false,
        needsReply: true,
        otpCode: otpCode,
        category: category
    )
}

private func fixedUtcCalendar() -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
}

private func utcTimestamp(year: Int, month: Int, day: Int, hour: Int = 12, minute: Int = 0) -> Int64 {
    let calendar = fixedUtcCalendar()
    let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: 0))!
    return Int64(date.timeIntervalSince1970)
}

// MARK: - Store Persistence

@Test("EmailActionTaskStore persists and returns all records sorted by updatedAtTs descending")
func storePersistsAndListsAllRecords() throws {
    let url = makeTempHubStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    let store = EmailActionTaskStore(storageURL: url)
    let firstTasks = store.addTask(
        messageId: "msg-1",
        title: "Review Q1 contract",
        currentTasks: []
    )
    #expect(firstTasks.count == 1)

    let secondTasks = store.addTask(
        messageId: "msg-2",
        title: "Confirm vendor timeline",
        currentTasks: []
    )
    #expect(secondTasks.count == 1)

    let reloaded = EmailActionTaskStore(storageURL: url)
    let records: [PersistedMessageTaskRecord] = reloaded.allPersistedRecords()
    #expect(records.count == 2)
    #expect(Set(records.map(\.messageId)) == Set(["msg-1", "msg-2"]))
    #expect(records[0].updatedAtTs >= records[1].updatedAtTs)
}

// MARK: - Bucket Boundaries

@Test("Bucket calculation respects calendar-day boundaries for overdue, today, week, no-due, and completed")
func bucketCalculationRespectsDayBoundaries() {
    let calendar = fixedUtcCalendar()
    // Now: 2027-01-10 14:00:00 UTC
    let nowTs = utcTimestamp(year: 2027, month: 1, day: 10, hour: 14, minute: 0)

    let yesterdayTask = EmailActionTask(
        id: "t-yesterday",
        title: "Send invoice",
        dueDateTs: utcTimestamp(year: 2027, month: 1, day: 9, hour: 23, minute: 59)
    )
    let earlierTodayTask = EmailActionTask(
        id: "t-early-today",
        title: "Morning standup notes",
        dueDateTs: utcTimestamp(year: 2027, month: 1, day: 10, hour: 9, minute: 0)
    )
    let laterTodayTask = EmailActionTask(
        id: "t-late-today",
        title: "Approve budget by 5pm",
        dueDateTs: utcTimestamp(year: 2027, month: 1, day: 10, hour: 17, minute: 0)
    )
    let threeDaysLaterTask = EmailActionTask(
        id: "t-3d",
        title: "Prepare board deck",
        dueDateTs: utcTimestamp(year: 2027, month: 1, day: 13, hour: 17, minute: 0)
    )
    let tenDaysLaterTask = EmailActionTask(
        id: "t-10d",
        title: "Quarterly audit",
        dueDateTs: utcTimestamp(year: 2027, month: 1, day: 20, hour: 17, minute: 0)
    )
    let noDueDateTask = EmailActionTask(
        id: "t-none",
        title: "Organize shared folder",
        dueDateTs: nil
    )
    let completedOverdueTask = EmailActionTask(
        id: "t-done",
        title: "Already done",
        dueDateTs: utcTimestamp(year: 2027, month: 1, day: 8, hour: 17, minute: 0),
        isCompleted: true
    )

    #expect(ActionItemsHubEngine.bucket(for: yesterdayTask, nowTs: nowTs, calendar: calendar) == .overdue)
    #expect(ActionItemsHubEngine.bucket(for: earlierTodayTask, nowTs: nowTs, calendar: calendar) == .dueToday)
    #expect(ActionItemsHubEngine.bucket(for: laterTodayTask, nowTs: nowTs, calendar: calendar) == .dueToday)
    #expect(ActionItemsHubEngine.bucket(for: threeDaysLaterTask, nowTs: nowTs, calendar: calendar) == .dueThisWeek)
    #expect(ActionItemsHubEngine.bucket(for: tenDaysLaterTask, nowTs: nowTs, calendar: calendar) == .noDueDate)
    #expect(ActionItemsHubEngine.bucket(for: noDueDateTask, nowTs: nowTs, calendar: calendar) == .noDueDate)
    #expect(ActionItemsHubEngine.bucket(for: completedOverdueTask, nowTs: nowTs, calendar: calendar) == .completed)
}

// MARK: - Merge, Dismissals, and Orphaned Persisted Records

@Test("Engine merges extracted tasks with persisted records, respects dismissals, and preserves orphaned records")
func mergesExtractedAndPersistedRecords() {
    let calendar = fixedUtcCalendar()
    let nowTs = utcTimestamp(year: 2027, month: 1, day: 10, hour: 14, minute: 0)
    let msgDateTs = utcTimestamp(year: 2027, month: 1, day: 10, hour: 9, minute: 0)

    let msg1 = makeHubSummary(
        id: "work:INBOX:101",
        subject: "Q1 Contract & Budget",
        fromName: "Alice Chen",
        fromAddress: "alice@studio.example.com",
        dateTs: msgDateTs,
        snippet: "Please review the attached contract before 5pm. Please approve the Q1 budget by tomorrow."
    )
    let automatedMsg = makeHubSummary(
        id: "work:INBOX:102",
        subject: "Automated Alert",
        fromName: "GitHub",
        fromAddress: "noreply@github.com",
        dateTs: msgDateTs,
        snippet: "Please verify your account before 5pm."
    )

    let extractedForMsg1 = EmailActionTaskExtractor.extract(
        subject: msg1.subject,
        textBody: msg1.snippet,
        referenceDate: Date(timeIntervalSince1970: TimeInterval(msgDateTs))
    )
    #expect(extractedForMsg1.count == 2)
    let keptExtracted = extractedForMsg1[0]
    let dismissedExtracted = extractedForMsg1[1]

    var completedKept = keptExtracted
    completedKept.isCompleted = true
    completedKept.exportedToReminders = true

    let customUserTask = EmailActionTask(
        id: "user-custom-1",
        title: "Call legal counsel",
        dueHint: "Today",
        dueDateTs: utcTimestamp(year: 2027, month: 1, day: 10, hour: 16, minute: 0),
        isCompleted: false,
        isUserCreated: true
    )

    let orphanPersonalTask = EmailActionTask(
        id: "user-personal-1",
        title: "Send weekly reflection",
        dueDateTs: utcTimestamp(year: 2027, month: 1, day: 9, hour: 17, minute: 0)
    )
    let orphanOtherFolderTask = EmailActionTask(
        id: "task-archive-1",
        title: "Archive signed NDA",
        dueDateTs: utcTimestamp(year: 2027, month: 1, day: 12, hour: 17, minute: 0)
    )

    let records = [
        PersistedMessageTaskRecord(
            messageId: msg1.id,
            tasks: [completedKept, customUserTask],
            dismissedExtractedIds: [dismissedExtracted.id],
            updatedAtTs: nowTs
        ),
        PersistedMessageTaskRecord(
            messageId: ActionItemsHubEngine.personalInboxMessageId,
            tasks: [orphanPersonalTask],
            dismissedExtractedIds: [],
            updatedAtTs: nowTs - 60
        ),
        PersistedMessageTaskRecord(
            messageId: "work:Archive:999",
            tasks: [orphanOtherFolderTask],
            dismissedExtractedIds: [],
            updatedAtTs: nowTs - 120
        ),
    ]

    let entries = ActionItemsHubEngine.buildEntries(
        records: records,
        messages: [msg1, automatedMsg],
        nowTs: nowTs,
        calendar: calendar,
        includeDemoFallback: true,
        localeCode: "en"
    )

    // Expect: completedKept + customUserTask (dismissed one excluded) + orphanPersonalTask + orphanOtherFolderTask
    #expect(entries.count == 4)
    #expect(!entries.contains(where: { $0.task.id == dismissedExtracted.id }))
    #expect(!entries.contains(where: { $0.messageId == automatedMsg.id }))
    #expect(entries.allSatisfy { !$0.isDemoEntry })

    let keptEntry = entries.first(where: { $0.task.id == keptExtracted.id })
    #expect(keptEntry?.bucket == .completed)
    #expect(keptEntry?.task.exportedToReminders == true)
    #expect(keptEntry?.messageSubject == "Q1 Contract & Budget")

    let personalEntry = entries.first(where: { $0.messageId == ActionItemsHubEngine.personalInboxMessageId })
    #expect(personalEntry?.bucket == .overdue)
    #expect(personalEntry?.canOpenMessage == false)

    let archivedEntry = entries.first(where: { $0.messageId == "work:Archive:999" })
    #expect(archivedEntry?.bucket == .dueThisWeek)
    #expect(archivedEntry?.canOpenMessage == true)
}

// MARK: - Demo Fallback

@Test("Engine provides 6 bilingual demo entries covering all 5 buckets when empty and fallback enabled")
func providesDemoEntriesWhenEmpty() {
    let calendar = fixedUtcCalendar()
    let nowTs = utcTimestamp(year: 2027, month: 1, day: 10, hour: 10, minute: 0)

    let empty = ActionItemsHubEngine.buildEntries(
        records: [],
        messages: [],
        nowTs: nowTs,
        calendar: calendar,
        includeDemoFallback: false,
        localeCode: "en"
    )
    #expect(empty.isEmpty)

    let demo = ActionItemsHubEngine.buildEntries(
        records: [],
        messages: [],
        nowTs: nowTs,
        calendar: calendar,
        includeDemoFallback: true,
        localeCode: "zh-Hans"
    )
    #expect(demo.count == 6)
    #expect(demo.allSatisfy { $0.isDemoEntry })

    let buckets = Set(demo.map(\.bucket))
    #expect(buckets == Set(ActionItemBucket.allCases))
}

// MARK: - Filtering, Sorting, KPI Summary, and Markdown Export

@Test("Engine filters, searches, sorts, summarizes KPIs, and exports Markdown with deep links")
func filterSortSummarizeAndExportMarkdown() {
    let nowTs = utcTimestamp(year: 2027, month: 1, day: 10, hour: 10, minute: 0)

    let entries: [ActionHubEntry] = [
        ActionHubEntry(
            messageId: "work:INBOX:10",
            accountId: "work",
            messageSubject: "Beta Launch Checklist",
            senderDisplay: "Lin Zhiyao",
            messageDateTs: nowTs - 100,
            task: EmailActionTask(
                id: "t-week",
                title: "Confirm App Store screenshots",
                dueHint: "Wednesday",
                dueDateTs: utcTimestamp(year: 2027, month: 1, day: 13, hour: 17),
                exportedToReminders: true
            ),
            bucket: .dueThisWeek,
            isDemoEntry: false
        ),
        ActionHubEntry(
            messageId: "work:INBOX:20",
            accountId: "work",
            messageSubject: "Alpha Security Audit",
            senderDisplay: "Marcus Vance",
            messageDateTs: nowTs - 500,
            task: EmailActionTask(
                id: "t-overdue",
                title: "Sign SOC2 attestation",
                dueHint: "Yesterday",
                dueDateTs: utcTimestamp(year: 2027, month: 1, day: 9, hour: 17)
            ),
            bucket: .overdue,
            isDemoEntry: false
        ),
        ActionHubEntry(
            messageId: "work:INBOX:30",
            accountId: "work",
            messageSubject: "Gamma Design Review",
            senderDisplay: "Chloe Park",
            messageDateTs: nowTs - 50,
            task: EmailActionTask(
                id: "t-done",
                title: "Approve color tokens",
                isCompleted: true,
                exportedToReminders: true
            ),
            bucket: .completed,
            isDemoEntry: false
        ),
    ]

    let summary = ActionItemsHubEngine.summarize(entries)
    #expect(summary.openCount == 2)
    #expect(summary.overdueCount == 1)
    #expect(summary.dueTodayCount == 0)
    #expect(summary.dueThisWeekCount == 1)
    #expect(summary.completedCount == 1)
    #expect(summary.exportedCount == 2)

    let byUrgency = ActionItemsHubEngine.filterAndSort(entries, filter: .all, query: "", sort: .urgency)
    #expect(byUrgency.map(\.task.id) == ["t-overdue", "t-week", "t-done"])

    let byNewest = ActionItemsHubEngine.filterAndSort(entries, filter: .all, query: "", sort: .newestMessage)
    #expect(byNewest.map(\.task.id) == ["t-done", "t-week", "t-overdue"])

    let bySubject = ActionItemsHubEngine.filterAndSort(entries, filter: .all, query: "", sort: .subject)
    #expect(bySubject.map(\.task.id) == ["t-overdue", "t-week", "t-done"])

    let openOnly = ActionItemsHubEngine.filterAndSort(entries, filter: .open, query: "", sort: .urgency)
    #expect(openOnly.map(\.task.id) == ["t-overdue", "t-week"])

    let searchedBySender = ActionItemsHubEngine.filterAndSort(entries, filter: .all, query: "zhiyao", sort: .urgency)
    #expect(searchedBySender.map(\.task.id) == ["t-week"])

    let markdown = ActionItemsHubEngine.exportMarkdown(entries: byUrgency, localeCode: "en")
    #expect(markdown.contains("## Overdue (1)"))
    #expect(markdown.contains("## This Week (1)"))
    #expect(markdown.contains("## Completed (1)"))
    #expect(markdown.contains("- [ ] Sign SOC2 attestation (Yesterday)"))
    #expect(markdown.contains("- [x] Approve color tokens"))
    #expect(markdown.contains("plume://message/work%3AINBOX%3A20?account=work"))
}

// MARK: - L10n Parity

@Test("ActionItemsHubL10n maintains 100% EN / ZH-Hans key parity")
func l10nKeyParity() {
    let enKeys = Set(ActionItemsHubL10n.enTable.keys)
    let zhKeys = Set(ActionItemsHubL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        #expect(!ActionItemsHubL10n.string(key, localeCode: "en").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!ActionItemsHubL10n.string(key, localeCode: "zh-Hans").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}
