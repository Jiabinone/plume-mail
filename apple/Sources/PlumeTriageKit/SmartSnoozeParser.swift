import Foundation
import PlumeModels

public enum SmartSnoozeMatchKind: String, Sendable, Equatable, Codable {
    case relativeDuration
    case namedPeriod
    case weekdayTime
    case explicitTime
    case explicitDateTime

    public var l10nKey: String {
        switch self {
        case .relativeDuration: "snooze.kind.relative"
        case .namedPeriod: "snooze.kind.period"
        case .weekdayTime: "snooze.kind.weekday"
        case .explicitTime: "snooze.kind.time"
        case .explicitDateTime: "snooze.kind.datetime"
        }
    }
}

public struct SmartSnoozeResolution: Sendable, Equatable {
    public let targetDate: Date
    public let matchedExpression: String
    public let kind: SmartSnoozeMatchKind

    public init(targetDate: Date, matchedExpression: String, kind: SmartSnoozeMatchKind) {
        self.targetDate = targetDate
        self.matchedExpression = matchedExpression
        self.kind = kind
    }
}

/// Deterministic, zero-dependency bilingual (EN + ZH-Hans) natural-language time parser.
public enum SmartSnoozeParser {
    private struct ClockTime: Equatable {
        let hour: Int
        let minute: Int
    }

    private enum DayPart {
        case morning, afternoon, evening
    }

    private struct Context {
        let original: String
        let now: Date
        let calendar: Calendar
        let prefs: SmartSnoozeSchedulePrefs
    }

    private static let englishMonths: [String: Int] = [
        "jan": 1, "january": 1, "feb": 2, "february": 2, "mar": 3, "march": 3,
        "apr": 4, "april": 4, "may": 5, "jun": 6, "june": 6,
        "jul": 7, "july": 7, "aug": 8, "august": 8, "sep": 9, "sept": 9, "september": 9,
        "oct": 10, "october": 10, "nov": 11, "november": 11, "dec": 12, "december": 12,
    ]

    private static let englishWeekdays: [String: Int] = [
        "sun": 1, "sunday": 1, "mon": 2, "monday": 2, "tue": 3, "tues": 3, "tuesday": 3,
        "wed": 4, "wednesday": 4, "thu": 5, "thur": 5, "thurs": 5, "thursday": 5,
        "fri": 6, "friday": 6, "sat": 7, "saturday": 7,
    ]

    private static let chineseWeekdayDigit: [Character: Int] = [
        "日": 1, "天": 1, "七": 1, "一": 2, "二": 3, "三": 4, "四": 5, "五": 6, "六": 7,
    ]

    public static func parse(
        _ rawInput: String,
        now: Date = Date(),
        calendar: Calendar = .current,
        prefs: SmartSnoozeSchedulePrefs = SmartSnoozeSchedulePrefs()
    ) -> SmartSnoozeResolution? {
        let trimmed = rawInput
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "：", with: ":")
            .replacingOccurrences(of: "　", with: " ")
        guard !trimmed.isEmpty, trimmed.count <= 80 else { return nil }

        let normalized = collapseSpaces(trimmed).lowercased()
        let ctx = Context(original: trimmed, now: now, calendar: calendar, prefs: prefs)

        return parseRelativeDuration(normalized, ctx: ctx)
            ?? parseNamedPeriod(normalized, ctx: ctx)
            ?? parseWeekdayTime(normalized, ctx: ctx)
            ?? parseExplicitDateTime(normalized, ctx: ctx)
            ?? parseExplicitTimeOnly(normalized, ctx: ctx)
    }

    // MARK: - 1. Relative Durations

    private static func parseRelativeDuration(_ input: String, ctx: Context) -> SmartSnoozeResolution? {
        if ["半小时后", "半小时", "半个小时后", "半个小时",
            "half hour", "half an hour", "in half an hour", "in half hour"].contains(input) {
            guard let date = ctx.calendar.date(byAdding: .minute, value: 30, to: ctx.now), date > ctx.now else { return nil }
            return SmartSnoozeResolution(targetDate: date, matchedExpression: ctx.original, kind: .relativeDuration)
        }
        if let (amount, unit) = matchEnglishRelative(input) ?? matchChineseRelative(input) {
            guard let target = ctx.calendar.date(byAdding: unit, value: amount, to: ctx.now), target > ctx.now else {
                return nil
            }
            return SmartSnoozeResolution(targetDate: target, matchedExpression: ctx.original, kind: .relativeDuration)
        }
        return nil
    }

    private static func matchEnglishRelative(_ input: String) -> (Int, Calendar.Component)? {
        let pattern = #"^(?:in\s+)?(\d{1,5})\s*(m|min|mins|minute|minutes|h|hr|hrs|hour|hours|d|day|days|w|wk|wks|week|weeks|mo|month|months)$"#
        guard let groups = firstRegexGroups(pattern: pattern, in: input),
              let amount = Int(groups[1]), amount > 0 else { return nil }
        switch groups[2] {
        case "m", "min", "mins", "minute", "minutes": return amount <= 60_000 ? (amount, .minute) : nil
        case "h", "hr", "hrs", "hour", "hours": return amount <= 2_000 ? (amount, .hour) : nil
        case "d", "day", "days": return amount <= 365 ? (amount, .day) : nil
        case "w", "wk", "wks", "week", "weeks": return amount <= 52 ? (amount, .weekOfYear) : nil
        case "mo", "month", "months": return amount <= 24 ? (amount, .month) : nil
        default: return nil
        }
    }

    private static func matchChineseRelative(_ input: String) -> (Int, Calendar.Component)? {
        let pattern = #"^([0-9]+|[一两二三四五六七八九十]+)\s*(?:(个)?(分钟|分|小时|钟头|天|日|周|星期|礼拜|月))(后|以后|之后)?$"#
        guard let groups = firstRegexGroups(pattern: pattern, in: input),
              let amount = parseNumberToken(groups[1]), amount > 0 else { return nil }
        let hasGe = !groups[2].isEmpty
        let unit = groups[3]
        let hasSuffix = !groups[4].isEmpty
        if unit == "月" && !hasGe && !hasSuffix { return nil }
        switch unit {
        case "分钟", "分": return amount <= 60_000 ? (amount, .minute) : nil
        case "小时", "钟头": return amount <= 2_000 ? (amount, .hour) : nil
        case "天", "日": return amount <= 365 ? (amount, .day) : nil
        case "周", "星期", "礼拜": return amount <= 52 ? (amount, .weekOfYear) : nil
        case "月": return amount <= 24 ? (amount, .month) : nil
        default: return nil
        }
    }

    // MARK: - 2. Named Periods

    private static func parseNamedPeriod(_ input: String, ctx: Context) -> SmartSnoozeResolution? {
        let startOfToday = ctx.calendar.startOfDay(for: ctx.now)

        if ["later today", "later", "稍后", "今天稍后", "晚些时候", "晚点"].contains(input) {
            let target = ctx.calendar.date(byAdding: .hour, value: ctx.prefs.laterTodayOffsetHours, to: ctx.now)
                ?? ctx.now.addingTimeInterval(TimeInterval(ctx.prefs.laterTodayOffsetHours * 3600))
            return SmartSnoozeResolution(targetDate: target, matchedExpression: ctx.original, kind: .namedPeriod)
        }
        if ["this afternoon", "今天下午", "下午"].contains(input) {
            let target = makeDate(on: startOfToday, hour: ctx.prefs.afternoonHour, minute: ctx.prefs.afternoonMinute, calendar: ctx.calendar)
            return target > ctx.now ? SmartSnoozeResolution(targetDate: target, matchedExpression: ctx.original, kind: .namedPeriod) : nil
        }
        if ["tonight", "this evening", "今晚", "今天晚上", "今天晚间"].contains(input) {
            let target = makeDate(on: startOfToday, hour: ctx.prefs.eveningHour, minute: ctx.prefs.eveningMinute, calendar: ctx.calendar)
            return target > ctx.now ? SmartSnoozeResolution(targetDate: target, matchedExpression: ctx.original, kind: .namedPeriod) : nil
        }
        if ["this weekend", "weekend", "本周末", "周末", "这周末"].contains(input) {
            let target = SmartSnoozePresetBuilder.targetDate(for: .thisWeekend, prefs: ctx.prefs, now: ctx.now, calendar: ctx.calendar)
            return SmartSnoozeResolution(targetDate: target, matchedExpression: ctx.original, kind: .namedPeriod)
        }
        if ["next week", "下周", "下星期", "下礼拜"].contains(input) {
            let target = SmartSnoozePresetBuilder.targetDate(for: .nextWeek, prefs: ctx.prefs, now: ctx.now, calendar: ctx.calendar)
            return SmartSnoozeResolution(targetDate: target, matchedExpression: ctx.original, kind: .namedPeriod)
        }
        if ["next month", "下个月", "下月"].contains(input) {
            let target = SmartSnoozePresetBuilder.targetDate(for: .nextMonth, prefs: ctx.prefs, now: ctx.now, calendar: ctx.calendar)
            return SmartSnoozeResolution(targetDate: target, matchedExpression: ctx.original, kind: .namedPeriod)
        }
        if let remainder = stripPrefix(input, prefixes: ["today", "今天"]), !remainder.isEmpty,
           let clock = parseClockTime(remainder, prefs: ctx.prefs) {
            let target = makeDate(on: startOfToday, hour: clock.hour, minute: clock.minute, calendar: ctx.calendar)
            return target > ctx.now ? SmartSnoozeResolution(targetDate: target, matchedExpression: ctx.original, kind: .namedPeriod) : nil
        }
        if let tomorrowDate = parseDayOffsetPeriod(input, prefixes: ["tomorrow", "tom", "tmr", "明天", "明"], dayOffset: 1, startOfToday: startOfToday, ctx: ctx) {
            return SmartSnoozeResolution(targetDate: tomorrowDate, matchedExpression: ctx.original, kind: .namedPeriod)
        }
        if let afterTomorrowDate = parseDayOffsetPeriod(input, prefixes: ["day after tomorrow", "后天", "后"], dayOffset: 2, startOfToday: startOfToday, ctx: ctx) {
            return SmartSnoozeResolution(targetDate: afterTomorrowDate, matchedExpression: ctx.original, kind: .namedPeriod)
        }
        return nil
    }

    private static func parseDayOffsetPeriod(
        _ input: String,
        prefixes: [String],
        dayOffset: Int,
        startOfToday: Date,
        ctx: Context
    ) -> Date? {
        guard let targetDay = ctx.calendar.date(byAdding: .day, value: dayOffset, to: startOfToday) else { return nil }

        if prefixes.contains("明") {
            if input == "明早" {
                let d = makeDate(on: targetDay, hour: ctx.prefs.morningHour, minute: ctx.prefs.morningMinute, calendar: ctx.calendar)
                return d > ctx.now ? d : nil
            }
            if input == "明晚" {
                let d = makeDate(on: targetDay, hour: ctx.prefs.eveningHour, minute: ctx.prefs.eveningMinute, calendar: ctx.calendar)
                return d > ctx.now ? d : nil
            }
            if input.hasPrefix("明晚") || input.hasPrefix("明早") {
                let periodPrefix = input.hasPrefix("明晚") ? "晚上" : "早上"
                let rest = String(input.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                if let clock = parseClockTime(periodPrefix + rest, prefs: ctx.prefs) {
                    let d = makeDate(on: targetDay, hour: clock.hour, minute: clock.minute, calendar: ctx.calendar)
                    return d > ctx.now ? d : nil
                }
            }
        }

        let fullPrefixes = prefixes.filter { $0 != "明" && $0 != "后" }
        guard let remainder = stripPrefix(input, prefixes: fullPrefixes) else { return nil }
        if remainder.isEmpty {
            let d = makeDate(on: targetDay, hour: ctx.prefs.morningHour, minute: ctx.prefs.morningMinute, calendar: ctx.calendar)
            return d > ctx.now ? d : nil
        }
        if let dayPart = parseDayPartOnly(remainder) {
            let (h, m) = timeForDayPart(dayPart, prefs: ctx.prefs)
            let d = makeDate(on: targetDay, hour: h, minute: m, calendar: ctx.calendar)
            return d > ctx.now ? d : nil
        }
        if let clock = parseClockTime(remainder, prefs: ctx.prefs) {
            let d = makeDate(on: targetDay, hour: clock.hour, minute: clock.minute, calendar: ctx.calendar)
            return d > ctx.now ? d : nil
        }
        return nil
    }

    // MARK: - 3. Weekday + Optional Time

    private static func parseWeekdayTime(_ input: String, ctx: Context) -> SmartSnoozeResolution? {
        var working = input
        var isNextWeek = false

        if let rest = stripPrefix(working, prefixes: ["next "]) {
            isNextWeek = true
            working = rest
        } else if working.hasPrefix("下周") || working.hasPrefix("下星期") || working.hasPrefix("下礼拜") {
            isNextWeek = true
            working = String(working.dropFirst(1))
        } else if let rest = stripPrefix(working, prefixes: ["this "]) {
            working = rest
        } else if working.hasPrefix("本周") || working.hasPrefix("这周")
            || working.hasPrefix("本星期") || working.hasPrefix("这星期")
            || working.hasPrefix("本礼拜") || working.hasPrefix("这礼拜")
        {
            working = String(working.dropFirst(1))
        }

        guard let (weekday, remainder) = matchEnglishWeekdayPrefix(working) ?? matchChineseWeekdayPrefix(working) else {
            return nil
        }

        let clock: ClockTime
        if remainder.isEmpty {
            clock = ClockTime(hour: ctx.prefs.morningHour, minute: ctx.prefs.morningMinute)
        } else if let dayPart = parseDayPartOnly(remainder) {
            let (h, m) = timeForDayPart(dayPart, prefs: ctx.prefs)
            clock = ClockTime(hour: h, minute: m)
        } else if let parsedClock = parseClockTime(remainder, prefs: ctx.prefs) {
            clock = parsedClock
        } else {
            return nil
        }

        let startOfToday = ctx.calendar.startOfDay(for: ctx.now)
        let todayWeekday = ctx.calendar.component(.weekday, from: startOfToday)
        let targetDay: Date

        if isNextWeek {
            let todayIsoOffset = (todayWeekday + 5) % 7
            let targetIsoOffset = (weekday + 5) % 7
            let totalDays = (7 - todayIsoOffset) + targetIsoOffset
            guard let day = ctx.calendar.date(byAdding: .day, value: totalDays, to: startOfToday) else { return nil }
            targetDay = day
        } else {
            let daysUntil = (weekday - todayWeekday + 7) % 7
            guard let firstCandidateDay = ctx.calendar.date(byAdding: .day, value: daysUntil, to: startOfToday) else {
                return nil
            }
            let firstCandidate = makeDate(on: firstCandidateDay, hour: clock.hour, minute: clock.minute, calendar: ctx.calendar)
            if firstCandidate > ctx.now {
                return SmartSnoozeResolution(targetDate: firstCandidate, matchedExpression: ctx.original, kind: .weekdayTime)
            }
            guard let nextOccurrenceDay = ctx.calendar.date(byAdding: .day, value: 7, to: firstCandidateDay) else {
                return nil
            }
            targetDay = nextOccurrenceDay
        }

        let finalDate = makeDate(on: targetDay, hour: clock.hour, minute: clock.minute, calendar: ctx.calendar)
        return finalDate > ctx.now ? SmartSnoozeResolution(targetDate: finalDate, matchedExpression: ctx.original, kind: .weekdayTime) : nil
    }

    private static func matchEnglishWeekdayPrefix(_ input: String) -> (weekday: Int, remainder: String)? {
        let parts = input.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard let first = parts.first, let weekday = englishWeekdays[String(first)] else { return nil }
        let rest = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespaces) : ""
        return (weekday, rest)
    }

    private static func matchChineseWeekdayPrefix(_ input: String) -> (weekday: Int, remainder: String)? {
        for prefix in ["星期", "礼拜", "周"] where input.hasPrefix(prefix) {
            let afterPrefix = input.dropFirst(prefix.count)
            guard let digitChar = afterPrefix.first, let weekday = chineseWeekdayDigit[digitChar] else { continue }
            let rest = String(afterPrefix.dropFirst()).trimmingCharacters(in: .whitespaces)
            return (weekday, rest)
        }
        return nil
    }

    // MARK: - 4. Explicit Date + Optional Time

    private static func parseExplicitDateTime(_ input: String, ctx: Context) -> SmartSnoozeResolution? {
        if let g = firstRegexGroups(pattern: #"^(\d{4})[-/](\d{1,2})[-/](\d{1,2})(?:\s+(.+))?$"#, in: input),
           let y = Int(g[1]), let m = Int(g[2]), let d = Int(g[3]) {
            return resolveExplicitDate(year: y, month: m, day: d, yearWasExplicit: true, timePart: g[4], ctx: ctx)
        }
        if let g = firstRegexGroups(pattern: #"^(?:(\d{4})\s*年\s*)?(\d{1,2})\s*月\s*(\d{1,2})\s*[日号](?:\s*(.+))?$"#, in: input),
           let m = Int(g[2]), let d = Int(g[3]) {
            let explicitYear = Int(g[1])
            let year = explicitYear ?? ctx.calendar.component(.year, from: ctx.now)
            return resolveExplicitDate(year: year, month: m, day: d, yearWasExplicit: explicitYear != nil, timePart: g[4], ctx: ctx)
        }
        if let g = firstRegexGroups(pattern: #"^([a-z]+)\s+(\d{1,2})(?:st|nd|rd|th)?(?:\s+(.+))?$"#, in: input),
           let m = englishMonths[g[1]], let d = Int(g[2]) {
            let year = ctx.calendar.component(.year, from: ctx.now)
            return resolveExplicitDate(year: year, month: m, day: d, yearWasExplicit: false, timePart: g[3], ctx: ctx)
        }
        return nil
    }

    private static func resolveExplicitDate(
        year: Int,
        month: Int,
        day: Int,
        yearWasExplicit: Bool,
        timePart: String,
        ctx: Context
    ) -> SmartSnoozeResolution? {
        let trimmedTime = timePart.trimmingCharacters(in: .whitespaces)
        let clock: ClockTime
        if trimmedTime.isEmpty {
            clock = ClockTime(hour: ctx.prefs.morningHour, minute: ctx.prefs.morningMinute)
        } else if let dayPart = parseDayPartOnly(trimmedTime) {
            let (h, m) = timeForDayPart(dayPart, prefs: ctx.prefs)
            clock = ClockTime(hour: h, minute: m)
        } else if let parsed = parseClockTime(trimmedTime, prefs: ctx.prefs) {
            clock = parsed
        } else {
            return nil
        }

        if let candidate = validatedDate(year: year, month: month, day: day, hour: clock.hour, minute: clock.minute, calendar: ctx.calendar) {
            if candidate > ctx.now {
                return SmartSnoozeResolution(targetDate: candidate, matchedExpression: ctx.original, kind: .explicitDateTime)
            }
            if !yearWasExplicit,
               let nextYear = validatedDate(year: year + 1, month: month, day: day, hour: clock.hour, minute: clock.minute, calendar: ctx.calendar),
               nextYear > ctx.now {
                return SmartSnoozeResolution(targetDate: nextYear, matchedExpression: ctx.original, kind: .explicitDateTime)
            }
        }
        return nil
    }

    // MARK: - 5. Explicit Time Only (Rolls to Tomorrow if Already Passed)

    private static func parseExplicitTimeOnly(_ input: String, ctx: Context) -> SmartSnoozeResolution? {
        guard let clock = parseClockTime(input, prefs: nil) else { return nil }
        let startOfToday = ctx.calendar.startOfDay(for: ctx.now)
        let todayCandidate = makeDate(on: startOfToday, hour: clock.hour, minute: clock.minute, calendar: ctx.calendar)
        if todayCandidate > ctx.now {
            return SmartSnoozeResolution(targetDate: todayCandidate, matchedExpression: ctx.original, kind: .explicitTime)
        }
        guard let tomorrow = ctx.calendar.date(byAdding: .day, value: 1, to: startOfToday) else { return nil }
        let tomorrowCandidate = makeDate(on: tomorrow, hour: clock.hour, minute: clock.minute, calendar: ctx.calendar)
        return tomorrowCandidate > ctx.now
            ? SmartSnoozeResolution(targetDate: tomorrowCandidate, matchedExpression: ctx.original, kind: .explicitTime)
            : nil
    }

    // MARK: - Clock & Period Helpers

    private static func parseDayPartOnly(_ input: String) -> DayPart? {
        switch input {
        case "morning", "am", "早上", "上午", "早", "清晨": .morning
        case "afternoon", "下午", "午后": .afternoon
        case "evening", "night", "pm", "晚上", "晚", "傍晚", "晚间": .evening
        default: nil
        }
    }

    private static func timeForDayPart(_ part: DayPart, prefs: SmartSnoozeSchedulePrefs) -> (Int, Int) {
        switch part {
        case .morning: (prefs.morningHour, prefs.morningMinute)
        case .afternoon: (prefs.afternoonHour, prefs.afternoonMinute)
        case .evening: (prefs.eveningHour, prefs.eveningMinute)
        }
    }

    private static func parseClockTime(_ raw: String, prefs: SmartSnoozeSchedulePrefs?) -> ClockTime? {
        let input = raw.trimmingCharacters(in: .whitespaces)
        guard !input.isEmpty else { return nil }

        let periodPrefixes: [(String, String)] = [
            ("凌晨", "dawn"), ("清晨", "am"), ("早上", "am"), ("上午", "am"),
            ("中午", "noon"), ("下午", "pm"), ("傍晚", "pm"), ("晚上", "pm"), ("晚", "pm"), ("早", "am"),
        ]
        var zhPeriod: String?
        var rest = input
        for (prefix, kind) in periodPrefixes where rest.hasPrefix(prefix) {
            zhPeriod = kind
            rest = String(rest.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            break
        }

        if rest.isEmpty, let prefs, let zhPeriod {
            switch zhPeriod {
            case "am", "dawn": return ClockTime(hour: prefs.morningHour, minute: prefs.morningMinute)
            case "noon": return ClockTime(hour: 12, minute: 0)
            case "pm":
                let isEvening = input.hasPrefix("晚") || input.hasPrefix("傍晚")
                return isEvening
                    ? ClockTime(hour: prefs.eveningHour, minute: prefs.eveningMinute)
                    : ClockTime(hour: prefs.afternoonHour, minute: prefs.afternoonMinute)
            default: break
            }
        }

        if let g = firstRegexGroups(pattern: #"^(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$"#, in: rest),
           var hour = Int(g[1]) {
            let hasMinutes = !g[2].isEmpty
            let minute = hasMinutes ? (Int(g[2]) ?? -1) : 0
            let meridiem = g[3]
            if !hasMinutes && meridiem.isEmpty && zhPeriod == nil { return nil }
            guard (0...59).contains(minute) else { return nil }

            if !meridiem.isEmpty {
                guard (1...12).contains(hour) else { return nil }
                hour = meridiem == "am" ? (hour == 12 ? 0 : hour) : (hour == 12 ? 12 : hour + 12)
            } else if let zhPeriod {
                guard (0...23).contains(hour) else { return nil }
                hour = adjustHourForChinesePeriod(hour, period: zhPeriod)
            } else {
                guard (0...23).contains(hour) else { return nil }
            }
            return ClockTime(hour: hour, minute: minute)
        }

        if let g = firstRegexGroups(
            pattern: #"^([0-9]+|[一两二三四五六七八九十零]+)\s*[点時时](?:\s*(半)|(?:\s*([0-9]+|[一二三四五六七八九十]+)\s*分?))?$"#,
            in: rest
        ), var hour = parseChineseHour(g[1]) {
            var minute = 0
            if g[2] == "半" {
                minute = 30
            } else if !g[3].isEmpty {
                guard let parsedMin = parseNumberToken(g[3]), (0...59).contains(parsedMin) else { return nil }
                minute = parsedMin
            }
            if let zhPeriod { hour = adjustHourForChinesePeriod(hour, period: zhPeriod) }
            guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
            return ClockTime(hour: hour, minute: minute)
        }
        return nil
    }

    private static func adjustHourForChinesePeriod(_ hour: Int, period: String) -> Int {
        switch period {
        case "dawn", "am": hour == 12 ? 0 : hour
        case "noon": (1...6).contains(hour) ? hour + 12 : hour
        case "pm": (1...11).contains(hour) ? hour + 12 : hour
        default: hour
        }
    }

    // MARK: - Low-level Utilities

    private static func makeDate(on dayStart: Date, hour: Int, minute: Int, calendar: Calendar) -> Date {
        var comps = calendar.dateComponents([.year, .month, .day], from: dayStart)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return calendar.date(from: comps) ?? dayStart
    }

    private static func validatedDate(
        year: Int, month: Int, day: Int, hour: Int, minute: Int, calendar: Calendar
    ) -> Date? {
        guard (1...12).contains(month), (1...31).contains(day), (0...23).contains(hour), (0...59).contains(minute) else {
            return nil
        }
        var comps = DateComponents()
        comps.calendar = calendar
        comps.timeZone = calendar.timeZone
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        guard let date = calendar.date(from: comps) else { return nil }
        let check = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return (check.year == year && check.month == month && check.day == day && check.hour == hour && check.minute == minute)
            ? date
            : nil
    }

    private static func stripPrefix(_ input: String, prefixes: [String]) -> String? {
        for prefix in prefixes.sorted(by: { $0.count > $1.count }) where input.hasPrefix(prefix) {
            let rest = String(input.dropFirst(prefix.count))
            if let last = prefix.last, last.isASCII, last.isLetter,
               let nextChar = rest.first, nextChar.isASCII, nextChar.isLetter {
                continue
            }
            return rest.trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    private static func collapseSpaces(_ s: String) -> String {
        s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func firstRegexGroups(pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range) else { return nil }
        return (0..<match.numberOfRanges).map { idx in
            let r = match.range(at: idx)
            guard r.location != NSNotFound, let swiftRange = Range(r, in: text) else { return "" }
            return String(text[swiftRange])
        }
    }

    private static func parseChineseHour(_ token: String) -> Int? {
        token == "零" ? 0 : parseNumberToken(token)
    }

    private static func parseNumberToken(_ token: String) -> Int? {
        if let n = Int(token) { return n }
        let singleMap: [String: Int] = [
            "一": 1, "两": 2, "二": 2, "三": 3, "四": 4, "五": 5,
            "六": 6, "七": 7, "八": 8, "九": 9, "十": 10,
        ]
        if let direct = singleMap[token] { return direct }
        if token.hasPrefix("十"), let ones = singleMap[String(token.dropFirst())], (1...9).contains(ones) {
            return 10 + ones
        }
        if token.hasSuffix("十"), token.count == 2, let tens = singleMap[String(token.prefix(1))], (2...5).contains(tens) {
            return tens * 10
        }
        if token.count == 3 {
            let chars = Array(token)
            if chars[1] == "十", let tens = singleMap[String(chars[0])], let ones = singleMap[String(chars[2])],
               (2...5).contains(tens), (1...9).contains(ones) {
                return tens * 10 + ones
            }
        }
        return nil
    }
}
