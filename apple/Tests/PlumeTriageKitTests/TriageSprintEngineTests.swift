import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

private func makeSprintMessage(
    id: String,
    fromAddress: String = "sender@example.com",
    fromName: String? = "Sender",
    subject: String = "Subject",
    snippet: String? = nil,
    dateTs: Int64 = 1_767_100_000,
    isRead: Bool = false,
    isStarred: Bool = false,
    isDraft: Bool = false,
    needsReply: Bool = false,
    isVip: Bool = false,
    folderPath: String = "INBOX"
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "acct-1",
        folderPath: folderPath,
        uid: 1,
        threadId: "thread-\(id)",
        subject: subject,
        from: EmailAddress(name: fromName, address: fromAddress),
        to: [EmailAddress(name: "Me", address: "me@example.com")],
        dateTs: dateTs,
        snippet: snippet ?? "Preview snippet for \(id)",
        isRead: isRead,
        isStarred: isStarred,
        isDraft: isDraft,
        hasAttachments: false,
        needsReply: needsReply,
        isVip: isVip
    )
}

private func makeUtcCalendar() -> Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    return cal
}

private func makeUtcDate(year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int = 0) -> Date {
    var comps = DateComponents()
    comps.calendar = makeUtcCalendar()
    comps.timeZone = TimeZone(secondsFromGMT: 0)!
    comps.year = year
    comps.month = month
    comps.day = day
    comps.hour = hour
    comps.minute = minute
    comps.second = second
    return comps.date!
}

@Test func sprintQueueFiltersByScopeAndPrioritizesVipThenUnreadDeterministically() {
    let messages = [
        makeSprintMessage(id: "m-read-old", dateTs: 100, isRead: true),
        makeSprintMessage(id: "m-unread-mid", dateTs: 200, isRead: false),
        makeSprintMessage(id: "m-unread-new", dateTs: 300, isRead: false),
        makeSprintMessage(id: "m-vip-addr", fromAddress: "VIP@Partner.COM", dateTs: 150, isRead: true, needsReply: true),
        makeSprintMessage(id: "m-vip-unread", dateTs: 120, isRead: false, isVip: true),
        makeSprintMessage(id: "m-draft", dateTs: 999, isRead: false, isDraft: true),
        makeSprintMessage(id: "m-trash", dateTs: 998, isRead: false, folderPath: "Trash"),
        makeSprintMessage(id: "m-unread-mid", dateTs: 200, isRead: false), // duplicate id ignored
    ]

    let unreadQueue = TriageSprintEngine.buildQueue(
        messages: messages,
        scope: .unread,
        vipAddresses: ["vip@partner.com"]
    )
    #expect(unreadQueue.map(\.id) == ["m-vip-unread", "m-unread-new", "m-unread-mid"])

    let needsReplyQueue = TriageSprintEngine.buildQueue(
        messages: messages,
        scope: .needsReply,
        vipAddresses: ["vip@partner.com"]
    )
    #expect(needsReplyQueue.map(\.id) == ["m-vip-addr"])

    let recentQueue = TriageSprintEngine.buildQueue(
        messages: messages,
        scope: .recent,
        vipAddresses: ["vip@partner.com"]
    )
    #expect(recentQueue.map(\.id) == ["m-vip-unread", "m-vip-addr", "m-unread-new", "m-unread-mid", "m-read-old"])
}

@Test func recommendedInitialScopeFallsBackFromUnreadToNeedsReplyToRecent() {
    let unreadMsg = makeSprintMessage(id: "u1", isRead: false)
    let replyMsg = makeSprintMessage(id: "r1", isRead: true, needsReply: true)
    let readMsg = makeSprintMessage(id: "o1", isRead: true, needsReply: false)

    #expect(TriageSprintEngine.recommendedInitialScope(messages: [readMsg, replyMsg, unreadMsg]) == .unread)
    #expect(TriageSprintEngine.recommendedInitialScope(messages: [readMsg, replyMsg]) == .needsReply)
    #expect(TriageSprintEngine.recommendedInitialScope(messages: [readMsg]) == .recent)
    #expect(TriageSprintEngine.recommendedInitialScope(messages: []) == .recent)
}

@Test func sprintSessionActionTransitionsProgressAndCompletion() {
    let start = Date(timeIntervalSince1970: 1_767_100_000)
    let msgs = [
        makeSprintMessage(id: "m1", dateTs: 500),
        makeSprintMessage(id: "m2", dateTs: 400),
        makeSprintMessage(id: "m3", dateTs: 300),
        makeSprintMessage(id: "m4", dateTs: 200),
        makeSprintMessage(id: "m5", dateTs: 100),
    ]
    var session = TriageSprintSession(messages: msgs, scope: .unread, startedAt: start)

    #expect(session.totalCount == 5)
    #expect(session.remainingCount == 5)
    #expect(session.displayCardPosition == 1)
    #expect(session.progressFraction == 0.0)
    #expect(session.currentMessage?.id == "m1")
    #expect(session.nextMessage?.id == "m2")
    #expect(session.isComplete == false)
    #expect(session.canUndo == false)

    // Star in-place without advancing
    let starred = session.toggleStarOnCurrent()
    #expect(starred?.isStarred == true)
    #expect(session.currentMessage?.id == "m1")
    #expect(session.currentMessage?.isStarred == true)
    #expect(session.starredCount == 1)

    // Unstar in-place decrements starredCount cleanly
    let unstarred = session.toggleStarOnCurrent()
    #expect(unstarred?.isStarred == false)
    #expect(session.starredCount == 0)

    // Re-star m1 before archiving
    _ = session.toggleStarOnCurrent()
    #expect(session.starredCount == 1)

    let e1 = session.apply(action: .archive, now: start.addingTimeInterval(3))
    #expect(e1?.action == .archive)
    #expect(session.currentMessage?.id == "m2")
    #expect(session.remainingCount == 4)
    #expect(session.displayCardPosition == 2)
    #expect(session.progressFraction == 0.2)

    _ = session.apply(action: .markRead, now: start.addingTimeInterval(6))
    _ = session.apply(action: .snooze, now: start.addingTimeInterval(9))
    _ = session.apply(action: .skip, now: start.addingTimeInterval(11))
    #expect(session.currentMessage?.id == "m5")
    #expect(session.isComplete == false)

    _ = session.apply(action: .delete, now: start.addingTimeInterval(16))
    #expect(session.isComplete == true)
    #expect(session.currentMessage == nil)
    #expect(session.remainingCount == 0)
    #expect(session.progressFraction == 1.0)
    #expect(session.completedAt == start.addingTimeInterval(16))

    // Further actions on completed deck are safe no-ops
    #expect(session.apply(action: .archive, now: start.addingTimeInterval(20)) == nil)
    #expect(session.toggleStarOnCurrent() == nil)

    // Summary freezes at completion timestamp (16s), excluding skip from processedCount (4 processed)
    let metrics = session.summary(now: start.addingTimeInterval(100))
    #expect(metrics.totalQueued == 5)
    #expect(metrics.processedCount == 4)
    #expect(metrics.archivedCount == 1)
    #expect(metrics.markedReadCount == 1)
    #expect(metrics.snoozedCount == 1)
    #expect(metrics.skippedCount == 1)
    #expect(metrics.deletedCount == 1)
    #expect(metrics.starredCount == 1)
    #expect(metrics.elapsedSeconds == 16)
    #expect(metrics.averageSecondsPerEmail == 4.0)
}

@Test func sprintSessionMultiStepUndoRestoresOrderCountersAndHandlesEmptyStack() {
    let start = Date(timeIntervalSince1970: 1_767_100_000)
    let msgs = [
        makeSprintMessage(id: "m1", dateTs: 200),
        makeSprintMessage(id: "m2", dateTs: 100),
    ]
    var session = TriageSprintSession(messages: msgs, scope: .unread, startedAt: start)

    #expect(session.undo() == nil)

    _ = session.apply(action: .archive, now: start.addingTimeInterval(2))
    _ = session.apply(action: .snooze, now: start.addingTimeInterval(5))
    #expect(session.isComplete == true)
    #expect(session.archivedCount == 1)
    #expect(session.snoozedCount == 1)

    // Undo snooze re-opens deck at m2
    let undone1 = session.undo()
    #expect(undone1?.action == .snooze)
    #expect(undone1?.message.id == "m2")
    #expect(session.isComplete == false)
    #expect(session.completedAt == nil)
    #expect(session.currentMessage?.id == "m2")
    #expect(session.snoozedCount == 0)
    #expect(session.archivedCount == 1)

    // Undo archive restores m1
    let undone2 = session.undo()
    #expect(undone2?.action == .archive)
    #expect(undone2?.message.id == "m1")
    #expect(session.currentMessage?.id == "m1")
    #expect(session.archivedCount == 0)
    #expect(session.canUndo == false)

    // Extra undo on empty stack returns nil safely
    #expect(session.undo() == nil)
}

@Test func sprintSessionFinishEarlyStopsSessionAndFreezesSummary() {
    let start = Date(timeIntervalSince1970: 1_767_100_000)
    let msgs = [
        makeSprintMessage(id: "m1", dateTs: 200),
        makeSprintMessage(id: "m2", dateTs: 100),
    ]
    var session = TriageSprintSession(messages: msgs, scope: .recent, startedAt: start)
    _ = session.apply(action: .skip, now: start.addingTimeInterval(5))

    session.finishEarly(now: start.addingTimeInterval(10))
    #expect(session.isComplete == true)
    #expect(session.currentMessage == nil)

    let metrics = session.summary(now: start.addingTimeInterval(50))
    #expect(metrics.processedCount == 0)
    #expect(metrics.skippedCount == 1)
    #expect(metrics.elapsedSeconds == 10)
    #expect(metrics.averageSecondsPerEmail == 0)
}

@Test func sprintPaceAndDurationFormattingHandlesZeroSubSecondAndMultiMinuteEdgeCases() {
    #expect(TriageSprintEngine.formatPace(seconds: 0) == "--")
    #expect(TriageSprintEngine.formatPace(seconds: -2) == "--")
    #expect(TriageSprintEngine.formatPace(seconds: .nan) == "--")
    #expect(TriageSprintEngine.formatPace(seconds: 0.44) == "0.4s")
    #expect(TriageSprintEngine.formatPace(seconds: 4.24) == "4.2s")
    #expect(TriageSprintEngine.formatPace(seconds: 75.0) == "1m 15s")

    #expect(TriageSprintEngine.formatDuration(seconds: 0, localeCode: "en") == "0s")
    #expect(TriageSprintEngine.formatDuration(seconds: 14.6, localeCode: "en") == "15s")
    #expect(TriageSprintEngine.formatDuration(seconds: 125, localeCode: "en") == "2m 5s")
    #expect(TriageSprintEngine.formatDuration(seconds: 125, localeCode: "zh-Hans") == "2 分 5 秒")
    #expect(TriageSprintEngine.formatDuration(seconds: 12, localeCode: "zh-CN") == "12 秒")
}

@Test func sprintSnoozePresetsComputeExpectedFutureDates() {
    let cal = makeUtcCalendar()
    // 2026-12-30 is Wednesday, 14:30 UTC
    let wednesday = makeUtcDate(year: 2026, month: 12, day: 30, hour: 14, minute: 30)

    let oneHour = TriageSprintSnoozePreset.oneHour.targetDate(from: wednesday, calendar: cal)
    #expect(oneHour == makeUtcDate(year: 2026, month: 12, day: 30, hour: 15, minute: 30))

    let tomorrow = TriageSprintSnoozePreset.tomorrowNineAm.targetDate(from: wednesday, calendar: cal)
    #expect(tomorrow == makeUtcDate(year: 2026, month: 12, day: 31, hour: 9, minute: 0))

    // Next Monday after Wednesday Dec 30, 2026 is Monday Jan 4, 2027 09:00
    let nextMonday = TriageSprintSnoozePreset.nextMondayNineAm.targetDate(from: wednesday, calendar: cal)
    #expect(nextMonday == makeUtcDate(year: 2027, month: 1, day: 4, hour: 9, minute: 0))
}

@Test func sanitizedPreviewBodyNormalizesWhitespaceAndFallsBackToSnippet() {
    #expect(
        TriageSprintEngine.sanitizedPreviewBody(
            textBody: "  Hello\n\n\n\nWorld  ",
            snippet: "Fallback"
        ) == "Hello\n\nWorld"
    )
    #expect(
        TriageSprintEngine.sanitizedPreviewBody(
            textBody: "   \n  ",
            snippet: "  Snippet text  "
        ) == "Snippet text"
    )
    #expect(
        TriageSprintEngine.sanitizedPreviewBody(
            textBody: nil,
            snippet: ""
        ) == ""
    )
}

@Test func triageSprintL10nHasCompleteEnZhKeyAndFormatPlaceholderParity() throws {
    let en = TriageSprintL10n.enTable
    let zh = TriageSprintL10n.zhHansTable

    #expect(!en.isEmpty)
    #expect(Set(en.keys) == Set(zh.keys))

    let placeholderRegex = try NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|ld|d|@|f)")
    for key in en.keys.sorted() {
        let enVal = en[key] ?? ""
        let zhVal = zh[key] ?? ""
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty en value for \(key)")
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty zh-Hans value for \(key)")

        let enMatches = placeholderRegex.numberOfMatches(in: enVal, range: NSRange(enVal.startIndex..., in: enVal))
        let zhMatches = placeholderRegex.numberOfMatches(in: zhVal, range: NSRange(zhVal.startIndex..., in: zhVal))
        #expect(enMatches == zhMatches, "Placeholder count mismatch for \(key)")
    }

    #expect(TriageSprintL10n.string("sprint.title", localeCode: "en") == "Inbox Zero Sprint")
    #expect(TriageSprintL10n.string("sprint.title", localeCode: "zh-Hans") == "收件箱清零冲刺")
    #expect(TriageSprintL10n.format("sprint.progress", localeCode: "en", Int64(3), Int64(12)) == "3 / 12")
    #expect(TriageSprintL10n.format("sprint.remaining_many", localeCode: "zh-CN", Int64(5)) == "剩余 5 封")
}
