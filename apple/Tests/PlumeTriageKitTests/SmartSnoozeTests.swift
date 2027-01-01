import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

private func makeSnoozeUtcCalendar() -> Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    return cal
}

private func makeSnoozeDate(
    year: Int,
    month: Int,
    day: Int,
    hour: Int,
    minute: Int,
    second: Int = 0
) -> Date {
    var comps = DateComponents()
    comps.calendar = makeSnoozeUtcCalendar()
    comps.timeZone = TimeZone(secondsFromGMT: 0)!
    comps.year = year
    comps.month = month
    comps.day = day
    comps.hour = hour
    comps.minute = minute
    comps.second = second
    return comps.date!
}

@Suite("Smart Snooze Tests")
struct SmartSnoozeTests {
    // 2026-12-30 is Wednesday
    private let baseNow = makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 10, minute: 0)
    private let cal = makeSnoozeUtcCalendar()

    @Test func parsesEnglishAndChineseRelativeDurations() {
        let cases: [(String, Date)] = [
            ("in 30m", makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 10, minute: 30)),
            ("30m", makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 10, minute: 30)),
            ("in 2h", makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 12, minute: 0)),
            ("2h", makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 12, minute: 0)),
            ("in 3d", makeSnoozeDate(year: 2027, month: 1, day: 2, hour: 10, minute: 0)),
            ("3d", makeSnoozeDate(year: 2027, month: 1, day: 2, hour: 10, minute: 0)),
            ("in 1w", makeSnoozeDate(year: 2027, month: 1, day: 6, hour: 10, minute: 0)),
            ("30分钟后", makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 10, minute: 30)),
            ("半小时后", makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 10, minute: 30)),
            ("2小时后", makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 12, minute: 0)),
            ("两小时后", makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 12, minute: 0)),
            ("3天后", makeSnoozeDate(year: 2027, month: 1, day: 2, hour: 10, minute: 0)),
            ("1周后", makeSnoozeDate(year: 2027, month: 1, day: 6, hour: 10, minute: 0)),
        ]

        for (expr, expected) in cases {
            let res = SmartSnoozeParser.parse(expr, now: baseNow, calendar: cal)
            #expect(res != nil, "Expected '\(expr)' to parse")
            #expect(res?.kind == .relativeDuration, "Unexpected kind for '\(expr)'")
            #expect(res?.targetDate == expected, "Mismatch for '\(expr)'")
        }
    }

    @Test func parsesNamedPeriodsWithDefaultAndCustomSchedulePrefs() {
        let customPrefs = SmartSnoozeSchedulePrefs(
            laterTodayOffsetHours: 4,
            morningHour: 9,
            morningMinute: 15,
            afternoonHour: 15,
            afternoonMinute: 30,
            eveningHour: 20,
            eveningMinute: 45,
            weekendHour: 11,
            weekendMinute: 0,
            nextWeekHour: 7,
            nextWeekMinute: 45
        )

        let cases: [(String, Date)] = [
            ("later today", makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 14, minute: 0)),
            ("稍后", makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 14, minute: 0)),
            ("今天下午", makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 15, minute: 30)),
            ("tonight", makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 20, minute: 45)),
            ("今晚", makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 20, minute: 45)),
            ("tomorrow", makeSnoozeDate(year: 2026, month: 12, day: 31, hour: 9, minute: 15)),
            ("明天", makeSnoozeDate(year: 2026, month: 12, day: 31, hour: 9, minute: 15)),
            ("明早", makeSnoozeDate(year: 2026, month: 12, day: 31, hour: 9, minute: 15)),
            ("tomorrow morning", makeSnoozeDate(year: 2026, month: 12, day: 31, hour: 9, minute: 15)),
            ("明天上午", makeSnoozeDate(year: 2026, month: 12, day: 31, hour: 9, minute: 15)),
            ("tomorrow afternoon", makeSnoozeDate(year: 2026, month: 12, day: 31, hour: 15, minute: 30)),
            ("明天下午", makeSnoozeDate(year: 2026, month: 12, day: 31, hour: 15, minute: 30)),
            ("tomorrow evening", makeSnoozeDate(year: 2026, month: 12, day: 31, hour: 20, minute: 45)),
            ("明晚", makeSnoozeDate(year: 2026, month: 12, day: 31, hour: 20, minute: 45)),
            ("后天", makeSnoozeDate(year: 2027, month: 1, day: 1, hour: 9, minute: 15)),
            ("this weekend", makeSnoozeDate(year: 2027, month: 1, day: 2, hour: 11, minute: 0)),
            ("本周末", makeSnoozeDate(year: 2027, month: 1, day: 2, hour: 11, minute: 0)),
            ("next week", makeSnoozeDate(year: 2027, month: 1, day: 4, hour: 7, minute: 45)),
            ("下周", makeSnoozeDate(year: 2027, month: 1, day: 4, hour: 7, minute: 45)),
            ("next month", makeSnoozeDate(year: 2027, month: 1, day: 30, hour: 9, minute: 15)),
            ("下个月", makeSnoozeDate(year: 2027, month: 1, day: 30, hour: 9, minute: 15)),
            ("tomorrow 9am", makeSnoozeDate(year: 2026, month: 12, day: 31, hour: 9, minute: 0)),
            ("明天上午9点", makeSnoozeDate(year: 2026, month: 12, day: 31, hour: 9, minute: 0)),
        ]

        for (expr, expected) in cases {
            let res = SmartSnoozeParser.parse(expr, now: baseNow, calendar: cal, prefs: customPrefs)
            #expect(res != nil, "Expected '\(expr)' to parse")
            #expect(res?.kind == .namedPeriod, "Unexpected kind for '\(expr)'")
            #expect(res?.targetDate == expected, "Mismatch for '\(expr)'")
        }
    }

    @Test func parsesWeekdayAndOptionalTimeExpressions() {
        // 2026-12-30 is Wednesday 10:00; default morning is 08:30
        let cases: [(String, Date)] = [
            ("mon", makeSnoozeDate(year: 2027, month: 1, day: 4, hour: 8, minute: 30)),
            ("fri 2pm", makeSnoozeDate(year: 2027, month: 1, day: 1, hour: 14, minute: 0)),
            ("next tue 9:30", makeSnoozeDate(year: 2027, month: 1, day: 5, hour: 9, minute: 30)),
            ("thu 14:00", makeSnoozeDate(year: 2026, month: 12, day: 31, hour: 14, minute: 0)),
            ("周一", makeSnoozeDate(year: 2027, month: 1, day: 4, hour: 8, minute: 30)),
            ("下周一", makeSnoozeDate(year: 2027, month: 1, day: 4, hour: 8, minute: 30)),
            ("周五下午3点", makeSnoozeDate(year: 2027, month: 1, day: 1, hour: 15, minute: 0)),
            ("下周三上午9点半", makeSnoozeDate(year: 2027, month: 1, day: 6, hour: 9, minute: 30)),
            ("星期四 16:00", makeSnoozeDate(year: 2026, month: 12, day: 31, hour: 16, minute: 0)),
        ]

        for (expr, expected) in cases {
            let res = SmartSnoozeParser.parse(expr, now: baseNow, calendar: cal)
            #expect(res != nil, "Expected '\(expr)' to parse")
            #expect(res?.kind == .weekdayTime, "Unexpected kind for '\(expr)'")
            #expect(res?.targetDate == expected, "Mismatch for '\(expr)'")
        }

        // Same-day weekday rollover: on Wed 10:00, "wed" (08:30 already passed) rolls +7 days,
        // while "wed 18:00" stays today at 18:00.
        let wedDefault = SmartSnoozeParser.parse("wed", now: baseNow, calendar: cal)
        #expect(wedDefault?.targetDate == makeSnoozeDate(year: 2027, month: 1, day: 6, hour: 8, minute: 30))

        let wedEvening = SmartSnoozeParser.parse("wed 18:00", now: baseNow, calendar: cal)
        #expect(wedEvening?.targetDate == makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 18, minute: 0))
    }

    @Test func parsesExplicitTimeWithPastRolloverAndExplicitDates() {
        // Same-day future times
        #expect(
            SmartSnoozeParser.parse("18:30", now: baseNow, calendar: cal)?.targetDate
                == makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 18, minute: 30)
        )
        #expect(
            SmartSnoozeParser.parse("8pm", now: baseNow, calendar: cal)?.targetDate
                == makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 20, minute: 0)
        )
        #expect(
            SmartSnoozeParser.parse("晚上8点", now: baseNow, calendar: cal)?.targetDate
                == makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 20, minute: 0)
        )

        // Past time-only rolls cleanly to tomorrow
        #expect(
            SmartSnoozeParser.parse("9:30am", now: baseNow, calendar: cal)?.targetDate
                == makeSnoozeDate(year: 2026, month: 12, day: 31, hour: 9, minute: 30)
        )
        #expect(
            SmartSnoozeParser.parse("08:15", now: baseNow, calendar: cal)?.targetDate
                == makeSnoozeDate(year: 2026, month: 12, day: 31, hour: 8, minute: 15)
        )

        // Explicit dates
        #expect(
            SmartSnoozeParser.parse("2027-01-15", now: baseNow, calendar: cal)?.targetDate
                == makeSnoozeDate(year: 2027, month: 1, day: 15, hour: 8, minute: 30)
        )
        #expect(
            SmartSnoozeParser.parse("2027-01-15 09:00", now: baseNow, calendar: cal)?.targetDate
                == makeSnoozeDate(year: 2027, month: 1, day: 15, hour: 9, minute: 0)
        )
        #expect(
            SmartSnoozeParser.parse("1月15日 14:30", now: baseNow, calendar: cal)?.targetDate
                == makeSnoozeDate(year: 2027, month: 1, day: 15, hour: 14, minute: 30)
        )
        #expect(
            SmartSnoozeParser.parse("jan 15 2pm", now: baseNow, calendar: cal)?.targetDate
                == makeSnoozeDate(year: 2027, month: 1, day: 15, hour: 14, minute: 0)
        )
    }

    @Test func rejectsInvalidOrPastExplicitDatesAndGibberish() {
        let invalidInputs = [
            "",
            "   ",
            "asdfgh",
            "999999",
            "0m",
            "-2h",
            "2026-01-15", // explicit year in the past relative to 2026-12-30
            "2026-12-30 09:00", // explicit date+time in the past
            "2027-02-30", // impossible calendar date
            "25:00",
            "13pm",
            "1月",
        ]

        for expr in invalidInputs {
            #expect(
                SmartSnoozeParser.parse(expr, now: baseNow, calendar: cal) == nil,
                "Expected '\(expr)' to return nil"
            )
        }
    }

    @Test func presetBuilderAndDemoPrefsIsolationWorkDeterministically() throws {
        let suiteName = "plume.tests.smartSnooze.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let custom = SmartSnoozeSchedulePrefs(
            laterTodayOffsetHours: 2,
            morningHour: 7,
            morningMinute: 45,
            afternoonHour: 13,
            afternoonMinute: 30,
            eveningHour: 20,
            eveningMinute: 0,
            weekendHour: 9,
            weekendMinute: 30,
            nextWeekHour: 8,
            nextWeekMinute: 0
        )

        // Demo mode never writes to or reads from UserDefaults
        SmartSnoozeSchedulePrefs.save(custom, to: defaults, isDemoMode: true)
        #expect(SmartSnoozeSchedulePrefs.load(from: defaults, isDemoMode: false) == SmartSnoozeSchedulePrefs())

        // Non-demo persists and reloads cleanly
        SmartSnoozeSchedulePrefs.save(custom, to: defaults, isDemoMode: false)
        #expect(SmartSnoozeSchedulePrefs.load(from: defaults, isDemoMode: false) == custom)
        #expect(SmartSnoozeSchedulePrefs.load(from: defaults, isDemoMode: true) == SmartSnoozeSchedulePrefs())

        // Preset builder produces 6 quick-indexed presets with future dates
        let presets = SmartSnoozePresetBuilder.presets(
            prefs: custom,
            now: baseNow,
            calendar: cal,
            localeCode: "en"
        )
        #expect(presets.count == 6)
        #expect(presets.map(\.quickIndex) == [1, 2, 3, 4, 5, 6])
        #expect(presets.allSatisfy { $0.targetDate > baseNow })
        #expect(presets[0].targetDate == makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 12, minute: 0))
        #expect(presets[1].targetDate == makeSnoozeDate(year: 2026, month: 12, day: 30, hour: 20, minute: 0))
        #expect(presets[2].targetDate == makeSnoozeDate(year: 2026, month: 12, day: 31, hour: 7, minute: 45))
        #expect(presets[3].targetDate == makeSnoozeDate(year: 2027, month: 1, day: 2, hour: 9, minute: 30))
        #expect(presets[4].targetDate == makeSnoozeDate(year: 2027, month: 1, day: 4, hour: 8, minute: 0))
        #expect(presets[5].targetDate == makeSnoozeDate(year: 2027, month: 1, day: 30, hour: 7, minute: 45))
    }

    @Test func smartSnoozeL10nHasCompleteEnZhKeyAndFormatSpecifierParity() throws {
        let en = SmartSnoozeL10n.en
        let zh = SmartSnoozeL10n.zhHans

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

        #expect(SmartSnoozeL10n.string("snooze.palette.title", localeCode: "en") == "Smart Snooze")
        #expect(SmartSnoozeL10n.string("snooze.palette.title", localeCode: "zh-CN") == "智能稍后提醒")
        #expect(SmartSnoozeL10n.format("snooze.palette.batch_title", localeCode: "en", Int64(3)) == "Snooze 3 Messages")
        #expect(SmartSnoozeL10n.format("snooze.palette.batch_title", localeCode: "zh-Hans", Int64(3)) == "稍后提醒 3 封邮件")
        #expect(SmartSnoozeL10n.string("snooze.palette.footer_hint", localeCode: "en").contains("⌘1–⌘6"))
        #expect(SmartSnoozeL10n.string("snooze.palette.footer_hint", localeCode: "zh-Hans").contains("⌘1–⌘6"))
    }
}
