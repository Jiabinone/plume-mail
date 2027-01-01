import Foundation
import PlumeModels

/// A single event slot from the user's calendar used to evaluate scheduling conflicts.
public struct CalendarDayEventSlot: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let isAllDay: Bool
    public let calendarName: String
    public let isBusy: Bool

    public init(
        id: String,
        title: String,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false,
        calendarName: String = "",
        isBusy: Bool = true
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.calendarName = calendarName
        self.isBusy = isBusy
    }
}

/// Overall conflict classification for an incoming calendar invite.
public enum CalendarConflictStatus: Equatable, Sendable {
    case cancelled
    case allDay(timedEventsCount: Int)
    case free
    case tightBuffer(adjacent: [CalendarDayEventSlot], minGapMinutes: Int)
    case conflict(overlapping: [CalendarDayEventSlot])
}

/// A suggested alternative free window on the same local workday.
public struct CalendarFreeSlotSuggestion: Identifiable, Equatable, Sendable {
    public var id: String {
        "\(Int64(startDate.timeIntervalSince1970))-\(Int64(endDate.timeIntervalSince1970))"
    }
    public let startDate: Date
    public let endDate: Date
    public let durationMinutes: Int

    public init(startDate: Date, endDate: Date, durationMinutes: Int) {
        self.startDate = startDate
        self.endDate = endDate
        self.durationMinutes = durationMinutes
    }
}

/// Normalized fractional block (`0.0...1.0`) for rendering a mini horizontal day-timeline.
public struct CalendarDayTimelineBlock: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let startFraction: Double
    public let endFraction: Double
    public let isInvite: Bool
    public let isOverlapping: Bool

    public init(
        id: String,
        title: String,
        startDate: Date,
        endDate: Date,
        startFraction: Double,
        endFraction: Double,
        isInvite: Bool,
        isOverlapping: Bool
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.startFraction = startFraction
        self.endFraction = endFraction
        self.isInvite = isInvite
        self.isOverlapping = isOverlapping
    }
}

/// Complete conflict evaluation, timeline layout, and free-slot suggestions for an invite.
public struct CalendarConflictAssessment: Equatable, Sendable {
    public let status: CalendarConflictStatus
    public let inviteStartDate: Date
    public let inviteEndDate: Date
    public let suggestions: [CalendarFreeSlotSuggestion]
    public let timelineWindowStart: Date
    public let timelineWindowEnd: Date
    public let busyBlocks: [CalendarDayTimelineBlock]
    public let inviteBlock: CalendarDayTimelineBlock?

    public init(
        status: CalendarConflictStatus,
        inviteStartDate: Date,
        inviteEndDate: Date,
        suggestions: [CalendarFreeSlotSuggestion],
        timelineWindowStart: Date,
        timelineWindowEnd: Date,
        busyBlocks: [CalendarDayTimelineBlock],
        inviteBlock: CalendarDayTimelineBlock?
    ) {
        self.status = status
        self.inviteStartDate = inviteStartDate
        self.inviteEndDate = inviteEndDate
        self.suggestions = suggestions
        self.timelineWindowStart = timelineWindowStart
        self.timelineWindowEnd = timelineWindowEnd
        self.busyBlocks = busyBlocks
        self.inviteBlock = inviteBlock
    }
}

/// Pure-Swift scheduling conflict detector, mini timeline normalizer, free-slot finder,
/// and EN/ZH conflict-reschedule reply drafter.
public enum CalendarConflictEngine: Sendable {
    public static let tightBufferThresholdMinutes = 15
    private static let workdayStartHour = 9
    private static let workdayEndHour = 18
    private static let defaultTimedDurationSeconds: TimeInterval = 1_800
    private static let defaultAllDayDurationSeconds: TimeInterval = 86_400

    /// Returns a calendar configured with the invite's explicit timezone when valid,
    /// or falls back to `fallback` (typically `.current`).
    public static func preferredDisplayCalendar(
        for invite: CalendarInvite,
        fallback: Calendar = .current
    ) -> Calendar {
        guard !invite.isAllDay, let tz = resolveTimeZone(identifier: invite.timezone) else {
            return fallback
        }
        var cal = fallback
        cal.timeZone = tz
        return cal
    }

    /// Resolves the absolute `[start, end)` interval of an invite, returning `nil` if unparseable.
    public static func resolveEventInterval(
        for invite: CalendarInvite,
        calendar: Calendar = .current
    ) -> (start: Date, end: Date)? {
        let startDate: Date? = if let ts = invite.startTs {
            Date(timeIntervalSince1970: TimeInterval(ts))
        } else {
            parseIcsDate(invite.startRaw, isAllDay: invite.isAllDay, timezone: invite.timezone, fallbackTimeZone: calendar.timeZone)
        }
        guard let start = startDate else { return nil }

        let parsedEnd: Date? = if let ts = invite.endTs {
            Date(timeIntervalSince1970: TimeInterval(ts))
        } else if let endRaw = invite.endRaw {
            parseIcsDate(endRaw, isAllDay: invite.isAllDay, timezone: invite.timezone, fallbackTimeZone: calendar.timeZone)
        } else {
            nil
        }

        let fallbackSeconds = invite.isAllDay ? defaultAllDayDurationSeconds : defaultTimedDurationSeconds
        let end = (parsedEnd.flatMap { $0 > start ? $0 : nil }) ?? start.addingTimeInterval(fallbackSeconds)
        return (start, end)
    }

    /// Evaluates an incoming `CalendarInvite` against day events in `calendar`.
    public static func evaluate(
        invite: CalendarInvite,
        dayEvents: [CalendarDayEventSlot],
        calendar: Calendar = .current
    ) -> CalendarConflictAssessment? {
        guard let (inviteStart, inviteEnd) = resolveEventInterval(for: invite, calendar: calendar) else {
            return nil
        }

        let normalizedStatus = invite.status?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() ?? ""
        let isCancelled = normalizedStatus == "CANCELLED"
        let busyTimedEvents = dayEvents
            .filter { !$0.isAllDay && $0.isBusy && $0.endDate > $0.startDate }
            .sorted { $0.startDate < $1.startDate }

        let window = computeTimelineWindow(
            inviteStart: inviteStart,
            inviteEnd: inviteEnd,
            isAllDay: invite.isAllDay,
            calendar: calendar
        )
        let windowDuration = max(60, window.end.timeIntervalSince(window.start))

        let busyBlocks = busyTimedEvents.compactMap { event -> CalendarDayTimelineBlock? in
            makeTimelineBlock(
                id: event.id,
                title: event.title,
                start: event.startDate,
                end: event.endDate,
                windowStart: window.start,
                windowEnd: window.end,
                windowDuration: windowDuration,
                isInvite: false,
                isOverlapping: !isCancelled && !invite.isAllDay && event.startDate < inviteEnd && event.endDate > inviteStart
            )
        }

        let inviteBlock: CalendarDayTimelineBlock? = invite.isAllDay ? nil : makeTimelineBlock(
            id: "invite-\(invite.id)",
            title: invite.summary,
            start: inviteStart,
            end: inviteEnd,
            windowStart: window.start,
            windowEnd: window.end,
            windowDuration: windowDuration,
            isInvite: true,
            isOverlapping: false
        )

        let status: CalendarConflictStatus
        var suggestions: [CalendarFreeSlotSuggestion] = []

        if isCancelled {
            status = .cancelled
        } else if invite.isAllDay {
            let dayStart = calendar.startOfDay(for: inviteStart)
            let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart.addingTimeInterval(86_400)
            let dayTimedCount = busyTimedEvents.filter { $0.startDate < dayEnd && $0.endDate > dayStart }.count
            status = .allDay(timedEventsCount: dayTimedCount)
        } else {
            let overlapping = busyTimedEvents.filter { $0.startDate < inviteEnd && $0.endDate > inviteStart }
            if !overlapping.isEmpty {
                status = .conflict(overlapping: overlapping)
                suggestions = suggestFreeSlots(inviteStart: inviteStart, inviteEnd: inviteEnd, dayEvents: dayEvents, calendar: calendar, maxCount: 2)
            } else {
                let thresholdSeconds = TimeInterval(tightBufferThresholdMinutes * 60)
                let adjacentPairs: [(CalendarDayEventSlot, Int)] = busyTimedEvents.compactMap { event in
                    if event.endDate <= inviteStart {
                        let gap = inviteStart.timeIntervalSince(event.endDate)
                        return gap <= thresholdSeconds ? (event, Int(gap / 60)) : nil
                    } else if event.startDate >= inviteEnd {
                        let gap = event.startDate.timeIntervalSince(inviteEnd)
                        return gap <= thresholdSeconds ? (event, Int(gap / 60)) : nil
                    }
                    return nil
                }
                if let minGap = adjacentPairs.map(\.1).min() {
                    status = .tightBuffer(adjacent: adjacentPairs.map(\.0), minGapMinutes: minGap)
                    suggestions = suggestFreeSlots(inviteStart: inviteStart, inviteEnd: inviteEnd, dayEvents: dayEvents, calendar: calendar, maxCount: 2)
                } else {
                    status = .free
                }
            }
        }

        return CalendarConflictAssessment(
            status: status,
            inviteStartDate: inviteStart,
            inviteEndDate: inviteEnd,
            suggestions: suggestions,
            timelineWindowStart: window.start,
            timelineWindowEnd: window.end,
            busyBlocks: busyBlocks,
            inviteBlock: inviteBlock
        )
    }

    /// Finds up to `maxCount` non-overlapping same-day free slots within 09:00–18:00 matching
    /// the invite duration, preferring buffered slots close to `inviteStart`.
    public static func suggestFreeSlots(
        inviteStart: Date,
        inviteEnd: Date,
        dayEvents: [CalendarDayEventSlot],
        calendar: Calendar = .current,
        maxCount: Int = 2
    ) -> [CalendarFreeSlotSuggestion] {
        guard maxCount > 0, inviteEnd > inviteStart else { return [] }

        let duration = inviteEnd.timeIntervalSince(inviteStart)
        let durationMinutes = max(1, Int(round(duration / 60)))
        let dayStart = calendar.startOfDay(for: inviteStart)
        guard let workStart = calendar.date(bySettingHour: workdayStartHour, minute: 0, second: 0, of: dayStart),
              let workEnd = calendar.date(bySettingHour: workdayEndHour, minute: 0, second: 0, of: dayStart),
              workEnd > workStart else { return [] }

        let busyIntervals = mergeIntervals(
            dayEvents
                .filter { !$0.isAllDay && $0.isBusy && $0.endDate > $0.startDate }
                .compactMap { event in
                    let s = max(event.startDate, workStart)
                    let e = min(event.endDate, workEnd)
                    return e > s ? (s, e) : nil
                }
        )

        var freeGaps: [(start: Date, end: Date)] = []
        var cursor = workStart
        for busy in busyIntervals {
            if busy.start > cursor { freeGaps.append((cursor, busy.start)) }
            cursor = max(cursor, busy.end)
        }
        if cursor < workEnd { freeGaps.append((cursor, workEnd)) }

        let bufferSeconds = TimeInterval(tightBufferThresholdMinutes * 60)
        let stepSeconds: TimeInterval = 30 * 60
        var candidates: [(start: Date, end: Date, score: Double)] = []

        for gap in freeGaps where gap.end.timeIntervalSince(gap.start) >= duration {
            var starts = [gap.start]
            var probe = nextHalfHourMark(atOrAfter: gap.start, calendar: calendar) ?? gap.start.addingTimeInterval(stepSeconds)
            while probe.addingTimeInterval(duration) <= gap.end {
                starts.append(probe)
                probe = probe.addingTimeInterval(stepSeconds)
            }

            var seen = Set<Int64>()
            for candStart in starts where seen.insert(Int64(candStart.timeIntervalSince1970)).inserted {
                let candEnd = candStart.addingTimeInterval(duration)
                guard candEnd <= gap.end else { continue }
                if abs(candStart.timeIntervalSince(inviteStart)) < 60 && abs(candEnd.timeIntervalSince(inviteEnd)) < 60 {
                    continue
                }
                let hasStartBuf = candStart == workStart
                    || busyIntervals.allSatisfy { $0.end <= candStart.addingTimeInterval(-bufferSeconds) || $0.start >= candEnd }
                let hasEndBuf = candEnd == workEnd
                    || busyIntervals.allSatisfy { $0.start >= candEnd.addingTimeInterval(bufferSeconds) || $0.end <= candStart }

                var score = abs(candStart.timeIntervalSince(inviteStart))
                if hasStartBuf && hasEndBuf { score -= 2_700 } else if hasStartBuf || hasEndBuf { score -= 900 }
                if calendar.component(.minute, from: candStart) == 0 { score -= 300 }
                candidates.append((candStart, candEnd, score))
            }
        }

        candidates.sort { $0.score != $1.score ? $0.score < $1.score : $0.start < $1.start }

        var chosen: [CalendarFreeSlotSuggestion] = []
        for cand in candidates {
            guard chosen.count < maxCount else { break }
            if !chosen.contains(where: { $0.startDate < cand.end && $0.endDate > cand.start }) {
                chosen.append(CalendarFreeSlotSuggestion(startDate: cand.start, endDate: cand.end, durationMinutes: durationMinutes))
            }
        }
        return chosen.sorted { $0.startDate < $1.startDate }
    }

    /// Generates a polite EN/ZH-Hans reschedule reply draft referencing either a chosen
    /// alternative slot or all detected free slots.
    public static func rescheduleReplyBody(
        invite: CalendarInvite,
        assessment: CalendarConflictAssessment,
        chosenSlot: CalendarFreeSlotSuggestion?,
        localeCode: String,
        calendar: Calendar = .current
    ) -> String {
        let isZh = localeCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("zh")
        let cleanSummary = sanitizeSingleLine(invite.summary)
        let title = cleanSummary.isEmpty ? (isZh ? "本次会议" : "this meeting") : cleanSummary
        let originalRange = formattedDateTimeRange(start: assessment.inviteStartDate, end: assessment.inviteEndDate, localeCode: localeCode, calendar: calendar)
        let isTightBuffer: Bool = if case .tightBuffer = assessment.status { true } else { false }

        var lines: [String] = []
        if isZh {
            lines.append(isTightBuffer
                ? "感谢邀请「\(title)」（原定 \(originalRange)）。该时段前后我的日程安排比较紧凑，担心无法准时衔接。"
                : "感谢邀请「\(title)」，不过原定时间（\(originalRange)）我已有日程冲突，暂时无法参加。")
            if let chosenSlot {
                let slotText = formattedDateTimeRange(start: chosenSlot.startDate, end: chosenSlot.endDate, localeCode: localeCode, calendar: calendar)
                lines.append("请问方便将会议改期至 \(slotText) 吗？")
            } else if !assessment.suggestions.isEmpty {
                lines.append("我当日以下时段目前空闲，您看哪一个更方便？")
                for slot in assessment.suggestions {
                    lines.append("- \(formattedDateTimeRange(start: slot.startDate, end: slot.endDate, localeCode: localeCode, calendar: calendar))")
                }
            } else {
                lines.append("请问方便另约一个大家都合适的时间吗？")
            }
        } else {
            lines.append(isTightBuffer
                ? "Thanks for the invite to \"\(title)\" (\(originalRange)). I have a back-to-back schedule right around that time and want to make sure we have enough buffer."
                : "Thanks for sending the invite for \"\(title)\". Unfortunately, I have a scheduling conflict during \(originalRange).")
            if let chosenSlot {
                let slotText = formattedDateTimeRange(start: chosenSlot.startDate, end: chosenSlot.endDate, localeCode: localeCode, calendar: calendar)
                lines.append("Would \(slotText) work as an alternative time?")
            } else if !assessment.suggestions.isEmpty {
                lines.append("I am currently open at the following times on that day — let me know if either works:")
                for slot in assessment.suggestions {
                    lines.append("- \(formattedDateTimeRange(start: slot.startDate, end: slot.endDate, localeCode: localeCode, calendar: calendar))")
                }
            } else {
                lines.append("Could we find another time that works for everyone?")
            }
        }
        return lines.joined(separator: "\n\n") + "\n"
    }

    /// Formats a short `HH:mm–HH:mm` label for free-slot pill chips.
    public static func formattedShortTimeRange(
        start: Date,
        end: Date,
        localeCode: String,
        calendar: Calendar = .current
    ) -> String {
        "\(formattedTimelineTick(start, localeCode: localeCode, calendar: calendar))–\(formattedTimelineTick(end, localeCode: localeCode, calendar: calendar))"
    }

    /// Formats a `HH:mm` timeline axis tick label.
    public static func formattedTimelineTick(
        _ date: Date,
        localeCode: String,
        calendar: Calendar = .current
    ) -> String {
        let locale = Locale(identifier: localeCode.lowercased().hasPrefix("zh") ? "zh_Hans" : "en_US")
        return PlumeDateFormatterPool.shared.string(from: date, dateFormat: "HH:mm", locale: locale, timeZone: calendar.timeZone, calendar: calendar)
    }

    /// Synthesizes deterministic realistic day events anchored to the invite's local day
    /// for `--demo` mode (zero macOS TCC calls, immediate conflict + free gaps).
    public static func demoDayEvents(
        for invite: CalendarInvite,
        localeCode: String = "en",
        calendar: Calendar = .current
    ) -> [CalendarDayEventSlot] {
        let displayCalendar = preferredDisplayCalendar(for: invite, fallback: calendar)
        guard let interval = resolveEventInterval(for: invite, calendar: displayCalendar) else { return [] }

        let isZh = localeCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("zh")
        let dayStart = displayCalendar.startOfDay(for: interval.start)
        let fixtures: [(String, String, String, Int, Int, Int, Int)] = [
            ("demo-standup", "Product Standup", "产品每日站会", 10, 0, 11, 0),
            ("demo-q4-design", "Q4 Design Review", "Q4 设计评审会", 13, 30, 14, 30),
            ("demo-1on1", "1:1 Sync", "1:1 周会", 16, 30, 17, 0),
        ]

        return fixtures.compactMap { id, enTitle, zhTitle, sh, sm, eh, em in
            guard let s = displayCalendar.date(bySettingHour: sh, minute: sm, second: 0, of: dayStart),
                  let e = displayCalendar.date(bySettingHour: eh, minute: em, second: 0, of: dayStart) else { return nil }
            return CalendarDayEventSlot(
                id: id,
                title: isZh ? zhTitle : enTitle,
                startDate: s,
                endDate: e,
                isAllDay: false,
                calendarName: isZh ? "工作日程" : "Work",
                isBusy: true
            )
        }
    }

    // MARK: - Private Helpers

    private static func makeTimelineBlock(
        id: String,
        title: String,
        start: Date,
        end: Date,
        windowStart: Date,
        windowEnd: Date,
        windowDuration: TimeInterval,
        isInvite: Bool,
        isOverlapping: Bool
    ) -> CalendarDayTimelineBlock? {
        let clippedStart = max(start, windowStart)
        let clippedEnd = min(end, windowEnd)
        guard clippedEnd > clippedStart else { return nil }
        let startFrac = clampFraction(clippedStart.timeIntervalSince(windowStart) / windowDuration)
        let endFrac = max(startFrac, clampFraction(clippedEnd.timeIntervalSince(windowStart) / windowDuration))
        return CalendarDayTimelineBlock(
            id: id,
            title: title,
            startDate: start,
            endDate: end,
            startFraction: startFrac,
            endFraction: endFrac,
            isInvite: isInvite,
            isOverlapping: isOverlapping
        )
    }

    private static func formattedDateTimeRange(start: Date, end: Date, localeCode: String, calendar: Calendar) -> String {
        let isZh = localeCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en_US")
        let dateText = PlumeDateFormatterPool.shared.string(from: start, dateStyle: .medium, timeStyle: .none, locale: locale, timeZone: calendar.timeZone, calendar: calendar)
        let timeText = formattedShortTimeRange(start: start, end: end, localeCode: localeCode, calendar: calendar)
        if let tzAbbr = calendar.timeZone.abbreviation(for: start), !tzAbbr.isEmpty {
            return "\(dateText) \(timeText) (\(tzAbbr))"
        }
        return "\(dateText) \(timeText)"
    }

    private static func computeTimelineWindow(inviteStart: Date, inviteEnd: Date, isAllDay: Bool, calendar: Calendar) -> (start: Date, end: Date) {
        let dayStart = calendar.startOfDay(for: inviteStart)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart.addingTimeInterval(86_400)
        let defaultStart = calendar.date(bySettingHour: workdayStartHour, minute: 0, second: 0, of: dayStart) ?? dayStart
        let defaultEnd = calendar.date(bySettingHour: workdayEndHour, minute: 0, second: 0, of: dayStart) ?? dayEnd
        if isAllDay { return (defaultStart, defaultEnd) }

        let startHour = calendar.component(.hour, from: inviteStart)
        let endHour = calendar.component(.hour, from: inviteEnd)
        let endMin = calendar.component(.minute, from: inviteEnd)
        let expandedStart = startHour < workdayStartHour
            ? (calendar.date(bySettingHour: max(0, startHour), minute: 0, second: 0, of: dayStart) ?? dayStart)
            : defaultStart

        let desiredEndHour = min(24, max(workdayEndHour, endMin > 0 ? endHour + 1 : endHour))
        let expandedEnd: Date
        if desiredEndHour >= 24 {
            expandedEnd = dayEnd
        } else if calendar.isDate(inviteEnd, inSameDayAs: inviteStart) {
            expandedEnd = calendar.date(bySettingHour: desiredEndHour, minute: 0, second: 0, of: dayStart) ?? dayEnd
        } else {
            expandedEnd = dayEnd
        }
        return (expandedStart, max(expandedStart.addingTimeInterval(3_600), expandedEnd))
    }

    private static func mergeIntervals(_ intervals: [(start: Date, end: Date)]) -> [(start: Date, end: Date)] {
        var merged: [(start: Date, end: Date)] = []
        for item in intervals.sorted(by: { $0.start < $1.start }) {
            if let last = merged.last, item.start <= last.end {
                merged[merged.count - 1] = (last.start, max(last.end, item.end))
            } else {
                merged.append(item)
            }
        }
        return merged
    }

    private static func nextHalfHourMark(atOrAfter date: Date, calendar: Calendar) -> Date? {
        let minute = calendar.component(.minute, from: date)
        let second = calendar.component(.second, from: date)
        if (minute == 0 || minute == 30) && second == 0 { return date }
        let remainder = (30 - (minute % 30)) % 30
        let addMinutes = (remainder == 0 && second > 0) ? 30 : remainder
        guard let shifted = calendar.date(byAdding: .minute, value: addMinutes, to: date) else { return nil }
        return calendar.date(bySetting: .second, value: 0, of: shifted)
    }

    private static func clampFraction(_ value: Double) -> Double { min(1.0, max(0.0, value)) }

    private static func sanitizeSingleLine(_ raw: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in raw.unicodeScalars {
            if scalar == "\r" || scalar == "\n" || scalar.value == 0 || CharacterSet.controlCharacters.contains(scalar) {
                scalars.append(" ")
            } else {
                scalars.append(scalar)
            }
        }
        return String(scalars).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let windowsTimeZoneMap: [String: String] = [
        "utc": "UTC", "gmt": "UTC", "coordinated universal time": "UTC",
        "gmt standard time": "Europe/London", "pacific standard time": "America/Los_Angeles",
        "mountain standard time": "America/Denver", "central standard time": "America/Chicago",
        "eastern standard time": "America/New_York", "atlantic standard time": "America/Halifax",
        "alaskan standard time": "America/Anchorage", "hawaiian standard time": "Pacific/Honolulu",
        "w. europe standard time": "Europe/Berlin", "romance standard time": "Europe/Paris",
        "central european standard time": "Europe/Warsaw", "central europe standard time": "Europe/Budapest",
        "e. europe standard time": "Europe/Bucharest", "russian standard time": "Europe/Moscow",
        "china standard time": "Asia/Shanghai", "taipei standard time": "Asia/Taipei",
        "tokyo standard time": "Asia/Tokyo", "korea standard time": "Asia/Seoul",
        "singapore standard time": "Asia/Singapore", "india standard time": "Asia/Kolkata",
        "se asia standard time": "Asia/Bangkok", "aus eastern standard time": "Australia/Sydney",
        "new zealand standard time": "Pacific/Auckland", "arabian standard time": "Asia/Dubai",
        "israel standard time": "Asia/Jerusalem", "e. south america standard time": "America/Sao_Paulo",
    ]

    private static func resolveTimeZone(identifier: String?) -> TimeZone? {
        guard let raw = identifier?.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\""))),
              !raw.isEmpty else { return nil }
        if let tz = TimeZone(identifier: raw) { return tz }
        if let iana = windowsTimeZoneMap[raw.lowercased()], let tz = TimeZone(identifier: iana) { return tz }
        return nil
    }

    private static func parseIcsDate(_ raw: String, isAllDay: Bool, timezone: String?, fallbackTimeZone: TimeZone) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let posixLocale = Locale(identifier: "en_US_POSIX")
        let gregorian = Calendar(identifier: .gregorian)
        let utc = TimeZone(secondsFromGMT: 0) ?? .gmt

        if trimmed.count == 8 && trimmed.allSatisfy(\.isNumber) {
            let tz = isAllDay ? fallbackTimeZone : (resolveTimeZone(identifier: timezone) ?? fallbackTimeZone)
            return PlumeDateFormatterPool.shared.date(from: trimmed, dateFormat: "yyyyMMdd", locale: posixLocale, timeZone: tz, calendar: gregorian)
        }
        if trimmed.count == 16 && (trimmed.hasSuffix("Z") || trimmed.hasSuffix("z")) {
            return PlumeDateFormatterPool.shared.date(from: String(trimmed.dropLast()), dateFormat: "yyyyMMdd'T'HHmmss", locale: posixLocale, timeZone: utc, calendar: gregorian)
        }
        if trimmed.count == 15 && trimmed.contains("T") {
            let tz = resolveTimeZone(identifier: timezone) ?? fallbackTimeZone
            return PlumeDateFormatterPool.shared.date(from: trimmed, dateFormat: "yyyyMMdd'T'HHmmss", locale: posixLocale, timeZone: tz, calendar: gregorian)
        }
        return nil
    }
}
