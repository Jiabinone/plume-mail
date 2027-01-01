import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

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

@Test func focusModeConfigDefaultsClampingAndCodableRoundTrip() throws {
    let defaults = FocusModeConfig()
    #expect(defaults.quietHoursEnabled == false)
    #expect(defaults.quietStartMinute == 1320)
    #expect(defaults.quietEndMinute == 480)
    #expect(defaults.quietWeekendsAllDay == false)
    #expect(defaults.allowVipBreakthrough == true)
    #expect(defaults.allowOtpBreakthrough == true)
    #expect(defaults.hideUnreadBadgesInFocus == true)

    let clamped = FocusModeConfig(
        quietHoursEnabled: true,
        quietStartMinute: -15,
        quietEndMinute: 2000,
        quietWeekendsAllDay: true,
        allowVipBreakthrough: false,
        allowOtpBreakthrough: false,
        hideUnreadBadgesInFocus: false
    )
    #expect(clamped.quietStartMinute == 0)
    #expect(clamped.quietEndMinute == 1439)

    let data = try JSONEncoder().encode(clamped)
    let decoded = try JSONDecoder().decode(FocusModeConfig.self, from: data)
    #expect(decoded == clamped)

    // Partial JSON falls back to sensible defaults
    let partialJson = Data("{\"quietHoursEnabled\":true}".utf8)
    let partial = try JSONDecoder().decode(FocusModeConfig.self, from: partialJson)
    #expect(partial.quietHoursEnabled == true)
    #expect(partial.quietStartMinute == 1320)
    #expect(partial.quietEndMinute == 480)
    #expect(partial.allowVipBreakthrough == true)
    #expect(partial.allowOtpBreakthrough == true)
}

@Test func quietHoursHandlesMidnightWrappingSameDayAndEqualBounds() {
    let cal = makeUtcCalendar()

    // 2026-12-30 is Wednesday
    let configMidnightWrap = FocusModeConfig(
        quietHoursEnabled: true,
        quietStartMinute: 22 * 60, // 22:00
        quietEndMinute: 8 * 60     // 08:00
    )

    #expect(FocusModeEvaluator.isQuietHoursActive(
        at: makeUtcDate(year: 2026, month: 12, day: 30, hour: 21, minute: 59),
        config: configMidnightWrap,
        calendar: cal
    ) == false)
    #expect(FocusModeEvaluator.isQuietHoursActive(
        at: makeUtcDate(year: 2026, month: 12, day: 30, hour: 22, minute: 0),
        config: configMidnightWrap,
        calendar: cal
    ) == true)
    #expect(FocusModeEvaluator.isQuietHoursActive(
        at: makeUtcDate(year: 2026, month: 12, day: 30, hour: 23, minute: 59),
        config: configMidnightWrap,
        calendar: cal
    ) == true)
    #expect(FocusModeEvaluator.isQuietHoursActive(
        at: makeUtcDate(year: 2026, month: 12, day: 31, hour: 0, minute: 0),
        config: configMidnightWrap,
        calendar: cal
    ) == true)
    #expect(FocusModeEvaluator.isQuietHoursActive(
        at: makeUtcDate(year: 2026, month: 12, day: 31, hour: 7, minute: 59),
        config: configMidnightWrap,
        calendar: cal
    ) == true)
    #expect(FocusModeEvaluator.isQuietHoursActive(
        at: makeUtcDate(year: 2026, month: 12, day: 31, hour: 8, minute: 0),
        config: configMidnightWrap,
        calendar: cal
    ) == false)

    // Same-day window: 13:00 -> 15:00
    let configSameDay = FocusModeConfig(
        quietHoursEnabled: true,
        quietStartMinute: 13 * 60,
        quietEndMinute: 15 * 60
    )
    #expect(FocusModeEvaluator.isQuietHoursActive(
        at: makeUtcDate(year: 2026, month: 12, day: 30, hour: 12, minute: 59),
        config: configSameDay,
        calendar: cal
    ) == false)
    #expect(FocusModeEvaluator.isQuietHoursActive(
        at: makeUtcDate(year: 2026, month: 12, day: 30, hour: 13, minute: 0),
        config: configSameDay,
        calendar: cal
    ) == true)
    #expect(FocusModeEvaluator.isQuietHoursActive(
        at: makeUtcDate(year: 2026, month: 12, day: 30, hour: 14, minute: 59),
        config: configSameDay,
        calendar: cal
    ) == true)
    #expect(FocusModeEvaluator.isQuietHoursActive(
        at: makeUtcDate(year: 2026, month: 12, day: 30, hour: 15, minute: 0),
        config: configSameDay,
        calendar: cal
    ) == false)

    // Equal start == end yields inactive
    let zeroWidth = FocusModeConfig(quietHoursEnabled: true, quietStartMinute: 600, quietEndMinute: 600)
    #expect(FocusModeEvaluator.isQuietHoursActive(
        at: makeUtcDate(year: 2026, month: 12, day: 30, hour: 10, minute: 0),
        config: zeroWidth,
        calendar: cal
    ) == false)
}

@Test func weekendAllDayQuietActivatesOnlyOnWeekends() {
    let cal = makeUtcCalendar()
    let config = FocusModeConfig(
        quietHoursEnabled: false,
        quietWeekendsAllDay: true
    )

    // 2027-01-01 is Friday, 2027-01-02 is Saturday, 2027-01-03 is Sunday, 2027-01-04 is Monday
    let friday = makeUtcDate(year: 2027, month: 1, day: 1, hour: 14, minute: 0)
    let saturday = makeUtcDate(year: 2027, month: 1, day: 2, hour: 14, minute: 0)
    let sunday = makeUtcDate(year: 2027, month: 1, day: 3, hour: 9, minute: 15)
    let monday = makeUtcDate(year: 2027, month: 1, day: 4, hour: 9, minute: 15)

    #expect(FocusModeEvaluator.isQuietHoursActive(at: friday, config: config, calendar: cal) == false)
    #expect(FocusModeEvaluator.isQuietHoursActive(at: saturday, config: config, calendar: cal) == true)
    #expect(FocusModeEvaluator.isQuietHoursActive(at: sunday, config: config, calendar: cal) == true)
    #expect(FocusModeEvaluator.isQuietHoursActive(at: monday, config: config, calendar: cal) == false)

    #expect(FocusModeEvaluator.isFocusActive(at: saturday, config: config, session: nil, calendar: cal) == .weekendQuiet)
    #expect(FocusModeEvaluator.isFocusActive(at: friday, config: config, session: nil, calendar: cal) == nil)
}

@Test func focusSessionPresetsExpirationAndCodableRoundTrip() throws {
    let cal = makeUtcCalendar()
    let start = makeUtcDate(year: 2026, month: 12, day: 30, hour: 23, minute: 10)

    #expect(FocusSessionPreset.minutes25.endDate(from: start, calendar: cal) == start.addingTimeInterval(25 * 60))
    #expect(FocusSessionPreset.minutes50.endDate(from: start, calendar: cal) == start.addingTimeInterval(50 * 60))
    #expect(FocusSessionPreset.minutes90.endDate(from: start, calendar: cal) == start.addingTimeInterval(90 * 60))

    let tomorrow8am = makeUtcDate(year: 2026, month: 12, day: 31, hour: 8, minute: 0)
    #expect(FocusSessionPreset.untilTomorrowMorning.endDate(from: start, calendar: cal) == tomorrow8am)

    let session = FocusSession(
        startedAt: start,
        endsAt: FocusSessionPreset.minutes25.endDate(from: start, calendar: cal),
        preset: .minutes25
    )
    #expect(session.isActive(at: start) == true)
    #expect(session.remainingMinutes(at: start) == 25)
    #expect(session.isActive(at: start.addingTimeInterval(24 * 60 + 1)) == true)
    #expect(session.remainingMinutes(at: start.addingTimeInterval(24 * 60 + 1)) == 1)
    #expect(session.isActive(at: start.addingTimeInterval(25 * 60)) == false)
    #expect(session.remainingMinutes(at: start.addingTimeInterval(25 * 60)) == 0)

    let encoded = try JSONEncoder().encode(session)
    let decoded = try JSONDecoder().decode(FocusSession.self, from: encoded)
    #expect(decoded == session)
}

@Test func notificationDeliveryAppliesVipAndOtpBreakthroughRules() {
    let cal = makeUtcCalendar()
    let now = makeUtcDate(year: 2026, month: 12, day: 30, hour: 14, minute: 0)
    let session = FocusSession(
        startedAt: now,
        endsAt: now.addingTimeInterval(25 * 60),
        preset: .minutes25
    )

    // Inactive focus -> always deliver
    let inactiveConfig = FocusModeConfig()
    #expect(
        FocusModeEvaluator.shouldDeliverNotification(
            at: now,
            config: inactiveConfig,
            session: nil,
            isVip: false,
            isOtp: false,
            calendar: cal
        ) == .deliver
    )

    // Active focus with both breakthroughs enabled
    let bothAllowed = FocusModeConfig(allowVipBreakthrough: true, allowOtpBreakthrough: true)
    #expect(
        FocusModeEvaluator.shouldDeliverNotification(
            at: now,
            config: bothAllowed,
            session: session,
            isVip: false,
            isOtp: false,
            calendar: cal
        ) == .hold(.session(remainingMinutes: 25))
    )
    #expect(
        FocusModeEvaluator.shouldDeliverNotification(
            at: now,
            config: bothAllowed,
            session: session,
            isVip: true,
            isOtp: false,
            calendar: cal
        ) == .deliverBreakthrough(.vip)
    )
    #expect(
        FocusModeEvaluator.shouldDeliverNotification(
            at: now,
            config: bothAllowed,
            session: session,
            isVip: false,
            isOtp: true,
            calendar: cal
        ) == .deliverBreakthrough(.otp)
    )
    #expect(
        FocusModeEvaluator.shouldDeliverNotification(
            at: now,
            config: bothAllowed,
            session: session,
            isVip: true,
            isOtp: true,
            calendar: cal
        ) == .deliverBreakthrough(.otp)
    )

    // Active focus with breakthroughs disabled
    let noneAllowed = FocusModeConfig(allowVipBreakthrough: false, allowOtpBreakthrough: false)
    #expect(
        FocusModeEvaluator.shouldDeliverNotification(
            at: now,
            config: noneAllowed,
            session: session,
            isVip: true,
            isOtp: false,
            calendar: cal
        ) == .hold(.session(remainingMinutes: 25))
    )
    #expect(
        FocusModeEvaluator.shouldDeliverNotification(
            at: now,
            config: noneAllowed,
            session: session,
            isVip: false,
            isOtp: true,
            calendar: cal
        ) == .hold(.session(remainingMinutes: 25))
    )

    // Expired session falls back to quiet hours if enabled
    let quietEnabled = FocusModeConfig(
        quietHoursEnabled: true,
        quietStartMinute: 13 * 60,
        quietEndMinute: 15 * 60,
        allowVipBreakthrough: false,
        allowOtpBreakthrough: true
    )
    let expiredSession = FocusSession(
        startedAt: now.addingTimeInterval(-3600),
        endsAt: now.addingTimeInterval(-60),
        preset: .minutes25
    )
    #expect(
        FocusModeEvaluator.shouldDeliverNotification(
            at: now,
            config: quietEnabled,
            session: expiredSession,
            isVip: true,
            isOtp: false,
            calendar: cal
        ) == .hold(.quietHours)
    )
}

@Test func heldNotificationQueueEnforcesFifoCapOfFiftyAndCodable() throws {
    var queue: [HeldNotificationRecord] = []
    let base = Date(timeIntervalSince1970: 1_767_100_000)

    for i in 1...55 {
        let record = HeldNotificationRecord(
            id: "msg-\(i)",
            senderName: "Sender \(i)",
            subject: "Subject \(i)",
            receivedAt: base.addingTimeInterval(TimeInterval(i))
        )
        queue = HeldNotificationQueue.append(record, to: queue)
    }

    #expect(queue.count == HeldNotificationQueue.maxCount)
    #expect(queue.count == 50)
    #expect(queue.first?.id == "msg-6")
    #expect(queue.last?.id == "msg-55")

    // Re-recording an existing id moves updated item to newest without exceeding cap
    let updated = HeldNotificationRecord(
        id: "msg-10",
        senderName: "Sender 10 Updated",
        subject: "Updated Subject",
        receivedAt: base.addingTimeInterval(999)
    )
    queue = HeldNotificationQueue.append(updated, to: queue)
    #expect(queue.count == 50)
    #expect(queue.last?.id == "msg-10")
    #expect(queue.filter { $0.id == "msg-10" }.count == 1)

    let data = try JSONEncoder().encode(queue)
    let decoded = try JSONDecoder().decode([HeldNotificationRecord].self, from: data)
    #expect(decoded == queue)
}

@Test func focusModeL10nHasCompleteEnZhKeyAndFormatSpecifierParity() throws {
    let en = FocusModeL10n.en
    let zh = FocusModeL10n.zhHans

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

    #expect(FocusModeL10n.string("focus.title", localeCode: "en") == "Focus Mode")
    #expect(FocusModeL10n.string("focus.title", localeCode: "zh-CN") == "专注模式")
    #expect(FocusModeL10n.format("focus.status.session_remaining", localeCode: "en", Int64(25)) == "Focus Active · 25m left")
    #expect(FocusModeL10n.format("focus.status.session_remaining", localeCode: "zh-Hans", Int64(25)) == "专注中 · 剩余 25 分钟")
}
