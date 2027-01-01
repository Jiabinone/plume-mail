import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

private func makeSnoozedMessage(
    id: String,
    dateTs: Int64,
    snoozeUntilTs: Int64?
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "work",
        folderPath: "INBOX",
        uid: 1,
        messageIdHeader: "<\(id)@studio.example.com>",
        threadId: "thread-\(id)",
        subject: "Snoozed Test \(id)",
        from: EmailAddress(name: "Sender", address: "sender@example.com"),
        to: [EmailAddress(name: "Jiabin", address: "jiabin@studio.example.com")],
        dateTs: dateTs,
        snippet: "Snoozed queue test snippet",
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false,
        snoozeUntilTs: snoozeUntilTs
    )
}

private func fixedCalendar() -> Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
    return cal
}

private func makeDate(
    year: Int,
    month: Int,
    day: Int,
    hour: Int,
    minute: Int = 0,
    second: Int = 0,
    calendar: Calendar
) -> Date {
    var comps = DateComponents()
    comps.year = year
    comps.month = month
    comps.day = day
    comps.hour = hour
    comps.minute = minute
    comps.second = second
    comps.timeZone = calendar.timeZone
    return calendar.date(from: comps)!
}

@Test func snoozedQueueL10nEnAndZhParity() {
    let enKeys = Set(SnoozedQueueL10n.enTable.keys)
    let zhKeys = Set(SnoozedQueueL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = SnoozedQueueL10n.enTable[key]!
        let zhVal = SnoozedQueueL10n.zhHansTable[key]!
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enMatches = placeholderRegex.matches(
            in: enVal,
            range: NSRange(enVal.startIndex..., in: enVal)
        ).map { String(enVal[Range($0.range, in: enVal)!]) }
        let zhMatches = placeholderRegex.matches(
            in: zhVal,
            range: NSRange(zhVal.startIndex..., in: zhVal)
        ).map { String(zhVal[Range($0.range, in: zhVal)!]) }
        #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
    }
}

@Test func classifySnoozeBucketsAndDayBoundaries() {
    let cal = fixedCalendar()
    let now = makeDate(year: 2026, month: 12, day: 31, hour: 23, minute: 50, calendar: cal)
    let nowTs = Int64(now.timeIntervalSince1970)

    // Past-due and exact-now land in wakingToday
    #expect(SnoozedQueueEngine.classify(snoozeUntilTs: nowTs - 600, now: now, calendar: cal) == .wakingToday)
    #expect(SnoozedQueueEngine.classify(snoozeUntilTs: nowTs, now: now, calendar: cal) == .wakingToday)

    // Same calendar day before midnight
    let sameDayLate = makeDate(year: 2026, month: 12, day: 31, hour: 23, minute: 59, second: 59, calendar: cal)
    #expect(
        SnoozedQueueEngine.classify(
            snoozeUntilTs: Int64(sameDayLate.timeIntervalSince1970),
            now: now,
            calendar: cal
        ) == .wakingToday
    )

    // Tomorrow (00:05 and 23:59)
    let tomorrowEarly = makeDate(year: 2027, month: 1, day: 1, hour: 0, minute: 5, calendar: cal)
    let tomorrowLate = makeDate(year: 2027, month: 1, day: 1, hour: 23, minute: 59, calendar: cal)
    #expect(
        SnoozedQueueEngine.classify(
            snoozeUntilTs: Int64(tomorrowEarly.timeIntervalSince1970),
            now: now,
            calendar: cal
        ) == .tomorrow
    )
    #expect(
        SnoozedQueueEngine.classify(
            snoozeUntilTs: Int64(tomorrowLate.timeIntervalSince1970),
            now: now,
            calendar: cal
        ) == .tomorrow
    )

    // This Week (+2d .. +6d from startOfToday)
    let dayAfterTomorrow = makeDate(year: 2027, month: 1, day: 2, hour: 0, minute: 0, calendar: cal)
    let sixDaysOut = makeDate(year: 2027, month: 1, day: 6, hour: 23, minute: 59, calendar: cal)
    #expect(
        SnoozedQueueEngine.classify(
            snoozeUntilTs: Int64(dayAfterTomorrow.timeIntervalSince1970),
            now: now,
            calendar: cal
        ) == .thisWeek
    )
    #expect(
        SnoozedQueueEngine.classify(
            snoozeUntilTs: Int64(sixDaysOut.timeIntervalSince1970),
            now: now,
            calendar: cal
        ) == .thisWeek
    )

    // Later (+7d and beyond)
    let sevenDaysOut = makeDate(year: 2027, month: 1, day: 7, hour: 0, minute: 0, calendar: cal)
    let thirtyDaysOut = makeDate(year: 2027, month: 1, day: 30, hour: 9, minute: 0, calendar: cal)
    #expect(
        SnoozedQueueEngine.classify(
            snoozeUntilTs: Int64(sevenDaysOut.timeIntervalSince1970),
            now: now,
            calendar: cal
        ) == .later
    )
    #expect(
        SnoozedQueueEngine.classify(
            snoozeUntilTs: Int64(thirtyDaysOut.timeIntervalSince1970),
            now: now,
            calendar: cal
        ) == .later
    )
}

@Test func countsIgnoresUnsnoozedMessages() {
    let cal = fixedCalendar()
    let now = makeDate(year: 2026, month: 12, day: 31, hour: 10, minute: 0, calendar: cal)
    let nowTs = Int64(now.timeIntervalSince1970)

    let messages = [
        makeSnoozedMessage(id: "past", dateTs: nowTs - 10_000, snoozeUntilTs: nowTs - 600),
        makeSnoozedMessage(id: "today", dateTs: nowTs - 9_000, snoozeUntilTs: nowTs + 2 * 3_600),
        makeSnoozedMessage(id: "tmrw", dateTs: nowTs - 8_000, snoozeUntilTs: nowTs + 26 * 3_600),
        makeSnoozedMessage(id: "week-1", dateTs: nowTs - 7_000, snoozeUntilTs: nowTs + 3 * 86_400),
        makeSnoozedMessage(id: "week-2", dateTs: nowTs - 6_000, snoozeUntilTs: nowTs + 5 * 86_400),
        makeSnoozedMessage(id: "later", dateTs: nowTs - 5_000, snoozeUntilTs: nowTs + 10 * 86_400),
        makeSnoozedMessage(id: "none", dateTs: nowTs - 1_000, snoozeUntilTs: nil),
    ]

    let counts = SnoozedQueueEngine.counts(messages, now: now, calendar: cal)
    #expect(counts == SnoozedQueueCounts(total: 6, wakingToday: 2, tomorrow: 1, thisWeek: 2, later: 1))
    #expect(counts.count(for: .all) == 6)
    #expect(counts.count(for: .wakingToday) == 2)
    #expect(counts.count(for: .tomorrow) == 1)
    #expect(counts.count(for: .thisWeek) == 2)
    #expect(counts.count(for: .later) == 1)
}

@Test func filterAndSortSoonestWakeAndNewestWithDeterministicTieBreak() {
    let cal = fixedCalendar()
    let now = makeDate(year: 2026, month: 12, day: 31, hour: 10, minute: 0, calendar: cal)
    let nowTs = Int64(now.timeIntervalSince1970)

    let todaySoonest = makeSnoozedMessage(id: "m1", dateTs: nowTs - 20_000, snoozeUntilTs: nowTs + 3_600)
    let tieOlderDate = makeSnoozedMessage(id: "m-old", dateTs: nowTs - 9_000, snoozeUntilTs: nowTs + 26 * 3_600)
    let tieNewerDate = makeSnoozedMessage(id: "m-new", dateTs: nowTs - 2_000, snoozeUntilTs: nowTs + 26 * 3_600)
    let thisWeek = makeSnoozedMessage(id: "m4", dateTs: nowTs - 1_000, snoozeUntilTs: nowTs + 4 * 86_400)
    let later = makeSnoozedMessage(id: "m5", dateTs: nowTs - 500, snoozeUntilTs: nowTs + 9 * 86_400)
    let unsnoozed = makeSnoozedMessage(id: "m-nil", dateTs: nowTs - 100, snoozeUntilTs: nil)

    let input = [later, tieOlderDate, unsnoozed, todaySoonest, thisWeek, tieNewerDate]

    let soonestAll = SnoozedQueueEngine.filterAndSort(
        input,
        filter: .all,
        sort: .soonestWake,
        now: now,
        calendar: cal
    )
    #expect(soonestAll.map(\.id) == ["m1", "m-new", "m-old", "m4", "m5"])

    let tomorrowOnly = SnoozedQueueEngine.filterAndSort(
        input,
        filter: .tomorrow,
        sort: .soonestWake,
        now: now,
        calendar: cal
    )
    #expect(tomorrowOnly.map(\.id) == ["m-new", "m-old"])

    let newestAll = SnoozedQueueEngine.filterAndSort(
        input,
        filter: .all,
        sort: .newestReceived,
        now: now,
        calendar: cal
    )
    #expect(newestAll.map(\.id) == ["m5", "m4", "m-new", "m-old", "m1"])
}

@Test func nextPushTimestampComputesCleanNineAmFromMaxOfExistingAndNow() {
    let cal = fixedCalendar()
    let now = makeDate(year: 2026, month: 12, day: 31, hour: 14, minute: 30, calendar: cal)
    let nowTs = Int64(now.timeIntervalSince1970)

    // Future existing wake: push from existingWake (+2d -> Jan 2 15:30, +1d -> Jan 3 09:00)
    let futureExisting = makeDate(year: 2027, month: 1, day: 2, hour: 15, minute: 30, calendar: cal)
    let futureTs = Int64(futureExisting.timeIntervalSince1970)
    let pushedFromFuture1d = SnoozedQueueEngine.nextPushTimestamp(from: futureTs, days: 1, now: now, calendar: cal)
    let pushedFromFuture1dComps = cal.dateComponents(
        [.year, .month, .day, .hour, .minute, .second],
        from: Date(timeIntervalSince1970: TimeInterval(pushedFromFuture1d))
    )
    #expect(pushedFromFuture1dComps.year == 2027)
    #expect(pushedFromFuture1dComps.month == 1)
    #expect(pushedFromFuture1dComps.day == 3)
    #expect(pushedFromFuture1dComps.hour == 9)
    #expect(pushedFromFuture1dComps.minute == 0)
    #expect(pushedFromFuture1dComps.second == 0)
    #expect(pushedFromFuture1d > nowTs)

    let pushedFromFuture1w = SnoozedQueueEngine.nextPushTimestamp(from: futureTs, days: 7, now: now, calendar: cal)
    let pushedFromFuture1wComps = cal.dateComponents(
        [.year, .month, .day, .hour, .minute, .second],
        from: Date(timeIntervalSince1970: TimeInterval(pushedFromFuture1w))
    )
    #expect(pushedFromFuture1wComps.year == 2027)
    #expect(pushedFromFuture1wComps.month == 1)
    #expect(pushedFromFuture1wComps.day == 9)
    #expect(pushedFromFuture1wComps.hour == 9)
    #expect(pushedFromFuture1wComps.minute == 0)
    #expect(pushedFromFuture1w > nowTs)

    // Past existing wake: base falls back to now (Dec 31 14:30 -> +1d Jan 1 09:00)
    let pastExisting = makeDate(year: 2026, month: 12, day: 29, hour: 9, minute: 0, calendar: cal)
    let pushedFromPast = SnoozedQueueEngine.nextPushTimestamp(
        from: Int64(pastExisting.timeIntervalSince1970),
        days: 1,
        now: now,
        calendar: cal
    )
    let pushedFromPastComps = cal.dateComponents(
        [.year, .month, .day, .hour, .minute],
        from: Date(timeIntervalSince1970: TimeInterval(pushedFromPast))
    )
    #expect(pushedFromPastComps.year == 2027)
    #expect(pushedFromPastComps.month == 1)
    #expect(pushedFromPastComps.day == 1)
    #expect(pushedFromPastComps.hour == 9)
    #expect(pushedFromPastComps.minute == 0)
    #expect(pushedFromPast > nowTs)

    // Nil existing wake: uses now
    let pushedFromNil = SnoozedQueueEngine.nextPushTimestamp(from: nil, days: 7, now: now, calendar: cal)
    let pushedFromNilComps = cal.dateComponents(
        [.year, .month, .day, .hour, .minute],
        from: Date(timeIntervalSince1970: TimeInterval(pushedFromNil))
    )
    #expect(pushedFromNilComps.year == 2027)
    #expect(pushedFromNilComps.month == 1)
    #expect(pushedFromNilComps.day == 7)
    #expect(pushedFromNilComps.hour == 9)
    #expect(pushedFromNil > nowTs)
}

@Test func wakeCountdownLabelsEnAndZh() {
    let cal = fixedCalendar()
    let now = makeDate(year: 2026, month: 12, day: 31, hour: 10, minute: 0, calendar: cal)
    let nowTs = Int64(now.timeIntervalSince1970)

    // Past due
    #expect(
        SnoozedQueueEngine.wakeCountdownLabel(
            snoozeUntilTs: nowTs - 120,
            now: now,
            localeCode: "en",
            calendar: cal
        ) == "Waking now"
    )
    #expect(
        SnoozedQueueEngine.wakeCountdownLabel(
            snoozeUntilTs: nowTs - 120,
            now: now,
            localeCode: "zh-Hans",
            calendar: cal
        ) == "即将唤醒"
    )

    // Today in 2h
    #expect(
        SnoozedQueueEngine.wakeCountdownLabel(
            snoozeUntilTs: nowTs + 2 * 3_600,
            now: now,
            localeCode: "en",
            calendar: cal
        ) == "Wakes in 2h"
    )
    #expect(
        SnoozedQueueEngine.wakeCountdownLabel(
            snoozeUntilTs: nowTs + 2 * 3_600,
            now: now,
            localeCode: "zh-Hans",
            calendar: cal
        ) == "2小时后唤醒"
    )

    // Today in 25m
    #expect(
        SnoozedQueueEngine.wakeCountdownLabel(
            snoozeUntilTs: nowTs + 25 * 60,
            now: now,
            localeCode: "en",
            calendar: cal
        ) == "Wakes in 25m"
    )
    #expect(
        SnoozedQueueEngine.wakeCountdownLabel(
            snoozeUntilTs: nowTs + 25 * 60,
            now: now,
            localeCode: "zh-Hans",
            calendar: cal
        ) == "25分钟后唤醒"
    )

    // Tomorrow 09:00
    let tomorrowNine = makeDate(year: 2027, month: 1, day: 1, hour: 9, minute: 0, calendar: cal)
    let tomorrowNineTs = Int64(tomorrowNine.timeIntervalSince1970)
    #expect(
        SnoozedQueueEngine.wakeCountdownLabel(
            snoozeUntilTs: tomorrowNineTs,
            now: now,
            localeCode: "en",
            calendar: cal
        ) == "Tomorrow 09:00"
    )
    #expect(
        SnoozedQueueEngine.wakeCountdownLabel(
            snoozeUntilTs: tomorrowNineTs,
            now: now,
            localeCode: "zh-Hans",
            calendar: cal
        ) == "明天 09:00"
    )

    // This Week (+4d)
    let fourDaysOut = makeDate(year: 2027, month: 1, day: 4, hour: 10, minute: 0, calendar: cal)
    #expect(
        SnoozedQueueEngine.wakeCountdownLabel(
            snoozeUntilTs: Int64(fourDaysOut.timeIntervalSince1970),
            now: now,
            localeCode: "en",
            calendar: cal
        ) == "Wakes in 4d"
    )
    #expect(
        SnoozedQueueEngine.wakeCountdownLabel(
            snoozeUntilTs: Int64(fourDaysOut.timeIntervalSince1970),
            now: now,
            localeCode: "zh-Hans",
            calendar: cal
        ) == "4天后唤醒"
    )

    // Later (+10d)
    let tenDaysOut = makeDate(year: 2027, month: 1, day: 10, hour: 9, minute: 0, calendar: cal)
    #expect(
        SnoozedQueueEngine.wakeCountdownLabel(
            snoozeUntilTs: Int64(tenDaysOut.timeIntervalSince1970),
            now: now,
            localeCode: "en",
            calendar: cal
        ) == "Wakes in 10d"
    )
    #expect(
        SnoozedQueueEngine.wakeCountdownLabel(
            snoozeUntilTs: Int64(tenDaysOut.timeIntervalSince1970),
            now: now,
            localeCode: "zh-Hans",
            calendar: cal
        ) == "10天后唤醒"
    )
}
