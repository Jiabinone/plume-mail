import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

@Suite("Calendar Conflict Engine")
struct CalendarConflictEngineTests {
    private static let shanghaiTZ = TimeZone(identifier: "Asia/Shanghai")!
    private static let utcTZ = TimeZone(secondsFromGMT: 0)!

    private static func makeCalendar(timeZone: TimeZone = shanghaiTZ) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal
    }

    private static func date(
        year: Int = 2026,
        month: Int = 5,
        day: Int = 15,
        hour: Int,
        minute: Int = 0,
        timeZone: TimeZone = shanghaiTZ
    ) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let comps = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: 0)
        return cal.date(from: comps)!
    }

    private static func makeInvite(
        uid: String = "evt-1",
        summary: String = "Q1 Architecture Review",
        startRaw: String = "20260515T140000",
        endRaw: String? = "20260515T150000",
        startTs: Int64? = nil,
        endTs: Int64? = nil,
        timezone: String? = "Asia/Shanghai",
        isAllDay: Bool = false,
        status: String? = "CONFIRMED"
    ) -> CalendarInvite {
        CalendarInvite(
            uid: uid,
            summary: summary,
            startRaw: startRaw,
            endRaw: endRaw,
            startTs: startTs,
            endTs: endTs,
            timezone: timezone,
            isAllDay: isAllDay,
            status: status
        )
    }

    private static func makeSlot(
        id: String = UUID().uuidString,
        title: String,
        startHour: Int,
        startMinute: Int = 0,
        endHour: Int,
        endMinute: Int = 0,
        isAllDay: Bool = false,
        isBusy: Bool = true,
        timeZone: TimeZone = shanghaiTZ
    ) -> CalendarDayEventSlot {
        CalendarDayEventSlot(
            id: id,
            title: title,
            startDate: date(hour: startHour, minute: startMinute, timeZone: timeZone),
            endDate: date(hour: endHour, minute: endMinute, timeZone: timeZone),
            isAllDay: isAllDay,
            calendarName: "Work",
            isBusy: isBusy
        )
    }

    @Test("L10n EN and ZH-Hans tables have 100% key and format parity")
    func l10nKeyParity() {
        let enKeys = Set(CalendarConflictL10n.enTable.keys)
        let zhKeys = Set(CalendarConflictL10n.zhHansTable.keys)
        #expect(!enKeys.isEmpty)
        #expect(enKeys == zhKeys)

        for key in enKeys {
            let enVal = CalendarConflictL10n.string(key, localeCode: "en")
            let zhVal = CalendarConflictL10n.string(key, localeCode: "zh-Hans")
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(enVal != key)
            #expect(zhVal != key)

            #expect(enVal.components(separatedBy: "%@").count == zhVal.components(separatedBy: "%@").count)
            #expect(enVal.components(separatedBy: "%lld").count == zhVal.components(separatedBy: "%lld").count)
        }
    }

    @Test("Detects overlapping busy event and ignores free-availability events")
    func detectsOverlapConflict() {
        let cal = Self.makeCalendar()
        let invite = Self.makeInvite() // 14:00 - 15:00 Asia/Shanghai
        let freeEvent = Self.makeSlot(id: "free-1", title: "Optional Lunch", startHour: 13, endHour: 15, isBusy: false)
        let overlapEvent = Self.makeSlot(id: "busy-1", title: "Q4 Design Review", startHour: 13, startMinute: 30, endHour: 14, endMinute: 30)

        let assessment = CalendarConflictEngine.evaluate(
            invite: invite,
            dayEvents: [freeEvent, overlapEvent],
            calendar: cal
        )

        #expect(assessment != nil)
        if case .conflict(let overlapping) = assessment?.status {
            #expect(overlapping.map(\.id) == ["busy-1"])
        } else {
            Issue.record("Expected .conflict status, got \(String(describing: assessment?.status))")
        }
    }

    @Test("Detects overlap across UTC invite and Asia/Shanghai calendar")
    func detectsCrossTimezoneConflict() {
        let cal = Self.makeCalendar(timeZone: Self.shanghaiTZ)
        // 06:00Z - 07:00Z == 14:00 - 15:00 Asia/Shanghai
        let invite = Self.makeInvite(
            startRaw: "20260515T060000Z",
            endRaw: "20260515T070000Z",
            timezone: "UTC"
        )
        let overlapEvent = Self.makeSlot(
            id: "shanghai-busy",
            title: "Design Sync",
            startHour: 14,
            startMinute: 15,
            endHour: 15,
            endMinute: 15,
            timeZone: Self.shanghaiTZ
        )

        let assessment = CalendarConflictEngine.evaluate(
            invite: invite,
            dayEvents: [overlapEvent],
            calendar: cal
        )

        if case .conflict(let overlapping) = assessment?.status {
            #expect(overlapping.map(\.id) == ["shanghai-busy"])
        } else {
            Issue.record("Expected cross-timezone .conflict, got \(String(describing: assessment?.status))")
        }
    }

    @Test("Detects tight buffer <= 15 minutes and treats 16+ minutes as free")
    func detectsTightBufferBoundaries() {
        let cal = Self.makeCalendar()
        let invite = Self.makeInvite() // 14:00 - 15:00

        let tenMinBefore = Self.makeSlot(id: "tight-10", title: "Standup", startHour: 13, startMinute: 0, endHour: 13, endMinute: 50)
        let tightAssessment = CalendarConflictEngine.evaluate(invite: invite, dayEvents: [tenMinBefore], calendar: cal)
        if case .tightBuffer(let adjacent, let minGap) = tightAssessment?.status {
            #expect(adjacent.map(\.id) == ["tight-10"])
            #expect(minGap == 10)
        } else {
            Issue.record("Expected .tightBuffer(10m), got \(String(describing: tightAssessment?.status))")
        }

        let zeroMinAfter = Self.makeSlot(id: "tight-0", title: "Next Sync", startHour: 15, startMinute: 0, endHour: 15, endMinute: 30)
        let zeroAssessment = CalendarConflictEngine.evaluate(invite: invite, dayEvents: [zeroMinAfter], calendar: cal)
        if case .tightBuffer(_, let minGap) = zeroAssessment?.status {
            #expect(minGap == 0)
        } else {
            Issue.record("Expected .tightBuffer(0m), got \(String(describing: zeroAssessment?.status))")
        }

        let sixteenMinBefore = Self.makeSlot(id: "ok-16", title: "Earlier Call", startHour: 12, startMinute: 44, endHour: 13, endMinute: 44)
        let freeAssessment = CalendarConflictEngine.evaluate(invite: invite, dayEvents: [sixteenMinBefore], calendar: cal)
        #expect(freeAssessment?.status == .free)
        #expect(freeAssessment?.suggestions.isEmpty == true)
    }

    @Test("Handles all-day and cancelled invites cleanly")
    func handlesAllDayAndCancelled() {
        let cal = Self.makeCalendar()
        let busy1 = Self.makeSlot(id: "b1", title: "Standup", startHour: 10, endHour: 11)
        let busy2 = Self.makeSlot(id: "b2", title: "Sync", startHour: 15, endHour: 16)
        let allDayBusy = Self.makeSlot(id: "ad", title: "Company Holiday", startHour: 0, endHour: 24, isAllDay: true)

        let allDayInvite = Self.makeInvite(startRaw: "20260515", endRaw: "20260516", timezone: nil, isAllDay: true)
        let allDayAssessment = CalendarConflictEngine.evaluate(
            invite: allDayInvite,
            dayEvents: [busy1, busy2, allDayBusy],
            calendar: cal
        )
        #expect(allDayAssessment?.status == .allDay(timedEventsCount: 2))

        let cancelledInvite = Self.makeInvite(status: "CANCELLED")
        let cancelledAssessment = CalendarConflictEngine.evaluate(
            invite: cancelledInvite,
            dayEvents: [busy1, busy2],
            calendar: cal
        )
        #expect(cancelledAssessment?.status == .cancelled)
        #expect(cancelledAssessment?.suggestions.isEmpty == true)
    }

    @Test("Suggests up to 2 non-overlapping workday free slots matching invite duration")
    func suggestsValidNonOverlappingFreeSlots() {
        let cal = Self.makeCalendar()
        let inviteStart = Self.date(hour: 14, minute: 0)
        let inviteEnd = Self.date(hour: 15, minute: 0)
        let busyEvents = [
            Self.makeSlot(id: "e1", title: "Standup", startHour: 10, endHour: 11),
            Self.makeSlot(id: "e2", title: "Design", startHour: 13, startMinute: 30, endHour: 14, endMinute: 30),
            Self.makeSlot(id: "e3", title: "1:1", startHour: 16, startMinute: 30, endHour: 17, endMinute: 0),
        ]

        let suggestions = CalendarConflictEngine.suggestFreeSlots(
            inviteStart: inviteStart,
            inviteEnd: inviteEnd,
            dayEvents: busyEvents,
            calendar: cal,
            maxCount: 2
        )

        #expect(suggestions.count == 2)
        let workStart = Self.date(hour: 9, minute: 0)
        let workEnd = Self.date(hour: 18, minute: 0)

        for slot in suggestions {
            #expect(slot.durationMinutes == 60)
            #expect(slot.startDate >= workStart)
            #expect(slot.endDate <= workEnd)
            for busy in busyEvents {
                let overlaps = slot.startDate < busy.endDate && slot.endDate > busy.startDate
                #expect(!overlaps)
            }
        }
        #expect(suggestions[0].endDate <= suggestions[1].startDate)
    }

    @Test("Returns empty suggestions when workday is fully booked")
    func emptySuggestionsWhenWorkdayFull() {
        let cal = Self.makeCalendar()
        let inviteStart = Self.date(hour: 11, minute: 0)
        let inviteEnd = Self.date(hour: 12, minute: 0)
        let packed = [
            Self.makeSlot(id: "morning", title: "All Morning", startHour: 9, endHour: 13),
            Self.makeSlot(id: "afternoon", title: "All Afternoon", startHour: 13, endHour: 18),
        ]

        let suggestions = CalendarConflictEngine.suggestFreeSlots(
            inviteStart: inviteStart,
            inviteEnd: inviteEnd,
            dayEvents: packed,
            calendar: cal,
            maxCount: 2
        )
        #expect(suggestions.isEmpty)
    }

    @Test("Normalizes timeline blocks in 0...1 and expands window for late invites")
    func normalizesTimelineBlocks() {
        let cal = Self.makeCalendar()
        let lateInvite = Self.makeInvite(startRaw: "20260515T190000", endRaw: "20260515T200000")
        let morningBusy = Self.makeSlot(id: "m", title: "Standup", startHour: 9, endHour: 10)
        let lateOverlap = Self.makeSlot(id: "l", title: "Late Sync", startHour: 19, startMinute: 30, endHour: 20, endMinute: 30)

        let assessment = CalendarConflictEngine.evaluate(
            invite: lateInvite,
            dayEvents: [morningBusy, lateOverlap],
            calendar: cal
        )

        #expect(assessment != nil)
        if let assessment {
            #expect(assessment.timelineWindowEnd >= Self.date(hour: 20, minute: 0))
            if let inviteBlock = assessment.inviteBlock {
                #expect(inviteBlock.startFraction >= 0.0 && inviteBlock.endFraction <= 1.0)
                #expect(inviteBlock.endFraction > inviteBlock.startFraction)
            } else {
                Issue.record("Expected non-nil inviteBlock")
            }
            let overlapFlags = Dictionary(uniqueKeysWithValues: assessment.busyBlocks.map { ($0.id, $0.isOverlapping) })
            #expect(overlapFlags["m"] == false)
            #expect(overlapFlags["l"] == true)
        }
    }

    @Test("Generates polite EN and ZH-Hans reschedule draft bodies and sanitizes newlines")
    func generatesRescheduleReplyBodies() {
        let cal = Self.makeCalendar()
        let invite = Self.makeInvite(summary: "Q1 Review\r\nInjected: Header")
        let busy = Self.makeSlot(id: "b", title: "Q4 Design Review", startHour: 13, startMinute: 30, endHour: 14, endMinute: 30)

        guard let assessment = CalendarConflictEngine.evaluate(invite: invite, dayEvents: [busy], calendar: cal) else {
            Issue.record("Expected valid assessment")
            return
        }
        #expect(!assessment.suggestions.isEmpty)

        let chosen = assessment.suggestions[0]
        let enChosen = CalendarConflictEngine.rescheduleReplyBody(
            invite: invite,
            assessment: assessment,
            chosenSlot: chosen,
            localeCode: "en",
            calendar: cal
        )
        #expect(enChosen.contains("Q1 Review Injected: Header"))
        #expect(!enChosen.contains("\r"))
        #expect(enChosen.contains("scheduling conflict"))
        #expect(enChosen.contains("alternative time"))

        let zhMulti = CalendarConflictEngine.rescheduleReplyBody(
            invite: invite,
            assessment: assessment,
            chosenSlot: nil,
            localeCode: "zh-Hans",
            calendar: cal
        )
        #expect(zhMulti.contains("日程冲突"))
        #expect(zhMulti.contains("- "))
    }

    @Test("Demo day events produce immediate conflict and 2 free slots for demo 14:00-15:00 invite")
    func demoFixtureProducesConflictAndSuggestions() {
        let demoInvite = Self.makeInvite(
            uid: "demo-q1-arch-review-2026@studio.example.com",
            summary: "Q1 产品架构评审会 / Q1 Architecture Review",
            startRaw: "20260515T140000",
            endRaw: "20260515T150000",
            timezone: "Asia/Shanghai"
        )
        let utcCal = Self.makeCalendar(timeZone: Self.utcTZ)
        let displayCal = CalendarConflictEngine.preferredDisplayCalendar(for: demoInvite, fallback: utcCal)
        let demoEvents = CalendarConflictEngine.demoDayEvents(
            for: demoInvite,
            localeCode: "zh-Hans",
            calendar: displayCal
        )
        let assessment = CalendarConflictEngine.evaluate(
            invite: demoInvite,
            dayEvents: demoEvents,
            calendar: displayCal
        )

        #expect(demoEvents.count == 3)
        if case .conflict(let overlapping) = assessment?.status {
            #expect(overlapping.count == 1)
        } else {
            Issue.record("Expected demo invite to conflict with demo fixture")
        }
        #expect(assessment?.suggestions.count == 2)
    }
}
