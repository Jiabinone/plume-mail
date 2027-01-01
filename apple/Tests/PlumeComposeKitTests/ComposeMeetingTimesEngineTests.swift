import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

private func makeUTCDate(
    year: Int,
    month: Int,
    day: Int,
    hour: Int,
    minute: Int = 0,
    second: Int = 0,
    timeZone: TimeZone = TimeZone(identifier: "UTC")!
) -> Date {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = timeZone
    let comps = DateComponents(
        timeZone: timeZone,
        year: year,
        month: month,
        day: day,
        hour: hour,
        minute: minute,
        second: second
    )
    return cal.date(from: comps)!
}

@Test("Generates open slots with anchor ceiling rounding, working hours, and busy+buffer subtraction")
func generatesOpenSlotsWithBufferAndRounding() {
    let tz = TimeZone(identifier: "Asia/Shanghai")!
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = tz

    // Monday, Jan 5, 2026 at 09:07:20 -> rounds up to 09:15
    let anchor = makeUTCDate(year: 2026, month: 1, day: 5, hour: 9, minute: 7, second: 20, timeZone: tz)
    let busy = [
        // 10:00-11:00 -> with 15m buffer blocks 09:45-11:15
        MeetingBusyInterval(
            start: makeUTCDate(year: 2026, month: 1, day: 5, hour: 10, minute: 0, timeZone: tz),
            end: makeUTCDate(year: 2026, month: 1, day: 5, hour: 11, minute: 0, timeZone: tz)
        ),
        // Odd-ending meeting 11:30-12:10 -> with 15m buffer blocks 11:15-12:25 -> next 15m boundary is 12:30
        MeetingBusyInterval(
            start: makeUTCDate(year: 2026, month: 1, day: 5, hour: 11, minute: 30, timeZone: tz),
            end: makeUTCDate(year: 2026, month: 1, day: 5, hour: 12, minute: 10, timeZone: tz)
        ),
    ]

    let config = MeetingAvailabilityConfig(
        workStartHour: 9,
        workEndHour: 13,
        bufferMinutes: 15,
        skipWeekends: true,
        duration: .min30,
        daysAhead: 1
    )

    let slots = ComposeMeetingTimesEngine.generateOpenSlots(
        from: anchor,
        busyIntervals: busy,
        config: config,
        calendar: cal,
        timeZone: tz
    )

    // Expected:
    // 09:15-09:45 (free; ends exactly when buffered busy 09:45 starts)
    // 09:45-10:15 overlaps buffered 09:45-11:15 -> jump to 11:15
    // 11:15-11:45 overlaps buffered 11:15-12:25 -> jump to 12:30
    // 12:30-13:00 (free)
    #expect(slots.count == 2)
    #expect(slots[0].start == makeUTCDate(year: 2026, month: 1, day: 5, hour: 9, minute: 15, timeZone: tz))
    #expect(slots[0].end == makeUTCDate(year: 2026, month: 1, day: 5, hour: 9, minute: 45, timeZone: tz))
    #expect(slots[1].start == makeUTCDate(year: 2026, month: 1, day: 5, hour: 12, minute: 30, timeZone: tz))
    #expect(slots[1].end == makeUTCDate(year: 2026, month: 1, day: 5, hour: 13, minute: 0, timeZone: tz))
}

@Test("Exact 15-minute boundary anchor is preserved and non-overlapping slots emit cleanly")
func exactBoundaryAnchorAndNoOverlap() {
    let tz = TimeZone(identifier: "UTC")!
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = tz

    let anchor = makeUTCDate(year: 2026, month: 1, day: 5, hour: 14, minute: 0, second: 0, timeZone: tz)
    let config = MeetingAvailabilityConfig(
        workStartHour: 9,
        workEndHour: 16,
        bufferMinutes: 0,
        skipWeekends: true,
        duration: .min60,
        daysAhead: 1
    )

    let slots = ComposeMeetingTimesEngine.generateOpenSlots(
        from: anchor,
        busyIntervals: [],
        config: config,
        calendar: cal,
        timeZone: tz
    )

    #expect(slots.count == 2)
    #expect(slots[0].start == anchor)
    #expect(slots[0].end == makeUTCDate(year: 2026, month: 1, day: 5, hour: 15, minute: 0, timeZone: tz))
    #expect(slots[1].start == makeUTCDate(year: 2026, month: 1, day: 5, hour: 15, minute: 0, timeZone: tz))
    #expect(slots[1].end == makeUTCDate(year: 2026, month: 1, day: 5, hour: 16, minute: 0, timeZone: tz))
}

@Test("Skips weekends when enabled and includes them when disabled")
func weekendSkippingBehavior() {
    let tz = TimeZone(identifier: "UTC")!
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = tz

    // Saturday, Jan 10, 2026
    let saturday = makeUTCDate(year: 2026, month: 1, day: 10, hour: 8, minute: 0, timeZone: tz)

    let weekdayOnlyConfig = MeetingAvailabilityConfig(
        workStartHour: 9,
        workEndHour: 10,
        skipWeekends: true,
        duration: .min60,
        daysAhead: 2
    )
    let weekdaySlots = ComposeMeetingTimesEngine.generateOpenSlots(
        from: saturday,
        busyIntervals: [],
        config: weekdayOnlyConfig,
        calendar: cal,
        timeZone: tz
    )
    // Should skip Sat Jan 10 & Sun Jan 11 -> Monday Jan 12 & Tuesday Jan 13
    #expect(weekdaySlots.count == 2)
    #expect(cal.component(.day, from: weekdaySlots[0].start) == 12)
    #expect(cal.component(.day, from: weekdaySlots[1].start) == 13)

    let includeWeekendConfig = MeetingAvailabilityConfig(
        workStartHour: 9,
        workEndHour: 10,
        skipWeekends: false,
        duration: .min60,
        daysAhead: 2
    )
    let weekendSlots = ComposeMeetingTimesEngine.generateOpenSlots(
        from: saturday,
        busyIntervals: [],
        config: includeWeekendConfig,
        calendar: cal,
        timeZone: tz
    )
    #expect(weekendSlots.count == 2)
    #expect(cal.component(.day, from: weekendSlots[0].start) == 10)
    #expect(cal.component(.day, from: weekendSlots[1].start) == 11)
}

@Test("Auto-Pick 3 spreads selections across distinct days and handles small inputs")
func autoPickDiversityAndEdgeCases() {
    let tz = TimeZone(identifier: "UTC")!
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = tz

    #expect(ComposeMeetingTimesEngine.autoPickSlots(from: [], maxCount: 3, calendar: cal, timeZone: tz).isEmpty)

    // Monday Jan 5 at 09:00 across 4 days
    let anchor = makeUTCDate(year: 2026, month: 1, day: 5, hour: 9, minute: 0, timeZone: tz)
    let config = MeetingAvailabilityConfig(
        workStartHour: 9,
        workEndHour: 17,
        skipWeekends: true,
        duration: .min60,
        daysAhead: 4
    )
    let allSlots = ComposeMeetingTimesEngine.generateOpenSlots(
        from: anchor,
        busyIntervals: [],
        config: config,
        calendar: cal,
        timeZone: tz
    )

    let picked = ComposeMeetingTimesEngine.autoPickSlots(
        from: allSlots,
        maxCount: 3,
        calendar: cal,
        timeZone: tz
    )
    #expect(picked.count == 3)
    let distinctDays = Set(picked.map { cal.component(.day, from: $0.start) })
    #expect(distinctDays.count == 3)
    #expect(picked[0].start < picked[1].start && picked[1].start < picked[2].start)

    // Single-day fallback still picks up to 3 well-spaced slots
    let oneDayConfig = MeetingAvailabilityConfig(
        workStartHour: 9,
        workEndHour: 17,
        skipWeekends: true,
        duration: .min60,
        daysAhead: 1
    )
    let oneDaySlots = ComposeMeetingTimesEngine.generateOpenSlots(
        from: anchor,
        busyIntervals: [],
        config: oneDayConfig,
        calendar: cal,
        timeZone: tz
    )
    let oneDayPicked = ComposeMeetingTimesEngine.autoPickSlots(
        from: oneDaySlots,
        maxCount: 3,
        calendar: cal,
        timeZone: tz
    )
    #expect(oneDayPicked.count == 3)
    #expect(Set(oneDayPicked.map(\.id)).count == 3)
    #expect(ComposeMeetingTimesEngine.autoPickSlots(from: oneDaySlots, maxCount: 0).isEmpty)
}

@Test("Formats bilingual single and dual-timezone blocks including midnight date crossing")
func formatsDualTimezoneAcrossDateBoundary() {
    let shanghai = TimeZone(identifier: "Asia/Shanghai")!
    let losAngeles = TimeZone(identifier: "America/Los_Angeles")!
    let tokyo = TimeZone(identifier: "Asia/Tokyo")!

    // 2026-01-06 09:30-10:00 Asia/Shanghai == 2026-01-05 17:30-18:00 America/Los_Angeles (PST, UTC-8)
    let slotCrossDay = MeetingCandidateSlot(
        start: makeUTCDate(year: 2026, month: 1, day: 6, hour: 9, minute: 30, timeZone: shanghai),
        end: makeUTCDate(year: 2026, month: 1, day: 6, hour: 10, minute: 0, timeZone: shanghai)
    )

    let mdDualEn = ComposeMeetingTimesEngine.formatProposalBlock(
        slots: [slotCrossDay],
        primaryTimeZone: shanghai,
        secondaryTimeZone: losAngeles,
        localeCode: "en",
        isMarkdown: true
    )
    #expect(mdDualEn.contains("- "))
    #expect(mdDualEn.contains("Jan 6"))
    #expect(mdDualEn.contains("09:30–10:00"))
    // Must explicitly include secondary date Jan 5 because PST is previous day
    #expect(mdDualEn.contains("Jan 5"))
    #expect(mdDualEn.contains("17:30–18:00"))
    #expect(mdDualEn.contains("PST"))

    let plainDualZh = ComposeMeetingTimesEngine.formatProposalBlock(
        slots: [slotCrossDay],
        primaryTimeZone: shanghai,
        secondaryTimeZone: losAngeles,
        localeCode: "zh-Hans",
        isMarkdown: false
    )
    #expect(plainDualZh.contains("• "))
    #expect(plainDualZh.contains("1月6日"))
    #expect(plainDualZh.contains("1月5日"))
    #expect(plainDualZh.contains("17:30–18:00"))

    // Same calendar day dual timezone (Shanghai 09:30 == Tokyo 10:30 on Jan 6)
    let sameDayEn = ComposeMeetingTimesEngine.formatProposalBlock(
        slots: [slotCrossDay],
        primaryTimeZone: shanghai,
        secondaryTimeZone: tokyo,
        localeCode: "en",
        isMarkdown: true
    )
    #expect(sameDayEn.contains("10:30–11:00"))
    #expect(!sameDayEn.contains("Jan 5"))

    #expect(
        ComposeMeetingTimesEngine.formatProposalBlock(
            slots: [],
            primaryTimeZone: shanghai,
            secondaryTimeZone: losAngeles,
            localeCode: "en",
            isMarkdown: true
        ).isEmpty
    )
}

@Test("Inserts formatted proposal block cleanly above signature and quoted replies")
func insertsProposalBlockPreservingSignatureAndQuotes() {
    let block = "Here are a few times I'm available (UTC):\n- Mon, Jan 5, 10:00–10:30"

    let emptyInserted = ComposeMeetingTimesEngine.insertProposalBlock(block, into: "")
    #expect(emptyInserted == block)

    let withDraft = ComposeMeetingTimesEngine.insertProposalBlock(block, into: "Hi Alex,")
    #expect(withDraft == "Hi Alex,\n\n\(block)")

    let withSignature = "Hi Alex,\n\n-- \nJiabin"
    let insertedWithSig = ComposeMeetingTimesEngine.insertProposalBlock(block, into: withSignature)
    #expect(insertedWithSig.hasPrefix("Hi Alex,\n\n\(block)"))
    #expect(insertedWithSig.hasSuffix("\n\n-- \nJiabin"))
}

@Test("Preferences store persists in isolated UserDefaults and isolates demo mode")
func preferencesStorePersistenceAndDemoIsolation() {
    let suiteName = "plume.meetingTimes.test.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let liveStore = ComposeMeetingTimesPreferencesStore(
        userDefaults: defaults,
        isDemoMode: false,
        commandLineArguments: []
    )
    #expect(liveStore.loadConfig() == MeetingAvailabilityConfig())

    let custom = MeetingAvailabilityConfig(
        workStartHour: 10,
        workEndHour: 17,
        bufferMinutes: 15,
        skipWeekends: false,
        duration: .min45,
        secondaryTimeZoneId: "America/Los_Angeles",
        daysAhead: 7
    )
    liveStore.saveConfig(custom)
    #expect(liveStore.loadConfig() == custom)

    // Demo store must neither read nor overwrite real UserDefaults
    let demoStore = ComposeMeetingTimesPreferencesStore(
        userDefaults: defaults,
        isDemoMode: true,
        commandLineArguments: []
    )
    #expect(demoStore.loadConfig() == MeetingAvailabilityConfig())
    var demoUpdated = MeetingAvailabilityConfig()
    demoUpdated.duration = .min60
    demoUpdated.secondaryTimeZoneId = "UTC"
    demoStore.saveConfig(demoUpdated)
    #expect(demoStore.loadConfig().duration == .min60)
    #expect(liveStore.loadConfig() == custom)
}

@Test("ComposeMeetingTimesL10n has 100% EN and ZH-Hans key and specifier parity")
func localizationKeyAndSpecifierParity() {
    let enKeys = Set(ComposeMeetingTimesL10n.enTable.keys)
    let zhKeys = Set(ComposeMeetingTimesL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let specifierRegex = try! NSRegularExpression(pattern: "%(?:lld|d|@|f)")
    for key in enKeys.sorted() {
        let en = ComposeMeetingTimesL10n.enTable[key]!
        let zh = ComposeMeetingTimesL10n.zhHansTable[key]!
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enSpecs = specifierRegex.matches(in: en, range: NSRange(en.startIndex..., in: en))
            .map { (en as NSString).substring(with: $0.range) }
        let zhSpecs = specifierRegex.matches(in: zh, range: NSRange(zh.startIndex..., in: zh))
            .map { (zh as NSString).substring(with: $0.range) }
        #expect(enSpecs == zhSpecs)
    }

    #expect(ComposeMeetingTimesL10n.string("meeting.popover.title", localeCode: "en") == "Propose Meeting Times")
    #expect(ComposeMeetingTimesL10n.string("meeting.popover.title", localeCode: "zh-Hans") == "提议会议时段")
}
