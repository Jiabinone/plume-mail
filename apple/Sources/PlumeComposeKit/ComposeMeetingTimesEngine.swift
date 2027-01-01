import Foundation
import PlumeModels

/// Supported meeting slot durations in minutes.
public enum MeetingSlotDuration: Int, CaseIterable, Codable, Sendable, Identifiable {
    case min15 = 15
    case min30 = 30
    case min45 = 45
    case min60 = 60

    public var id: Int { rawValue }
    public var minutes: Int { rawValue }
    public var timeInterval: TimeInterval { TimeInterval(rawValue * 60) }

    public func shortLabel(localeCode: String) -> String {
        ComposeMeetingTimesL10n.format("meeting.controls.duration_min_fmt", localeCode: localeCode, Int64(rawValue))
    }
}

/// A busy interval from a calendar or demo schedule.
public struct MeetingBusyInterval: Codable, Sendable, Equatable, Hashable {
    public let start: Date
    public let end: Date

    public init(start: Date, end: Date) {
        self.start = start
        self.end = end
    }
}

/// An open, selectable meeting slot.
public struct MeetingCandidateSlot: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let start: Date
    public let end: Date

    public var id: String {
        "\(Int64(start.timeIntervalSince1970))-\(Int64(end.timeIntervalSince1970))"
    }

    public init(start: Date, end: Date) {
        self.start = start
        self.end = end
    }
}

/// Common secondary timezone presets for international meeting coordination.
public enum MeetingTimezonePreset: String, CaseIterable, Codable, Sendable, Identifiable {
    case none = "none"
    case americaLosAngeles = "America/Los_Angeles"
    case americaNewYork = "America/New_York"
    case europeLondon = "Europe/London"
    case asiaTokyo = "Asia/Tokyo"
    case asiaShanghai = "Asia/Shanghai"
    case utc = "UTC"

    public var id: String { rawValue }

    public var timeZoneId: String? {
        self == .none ? nil : rawValue
    }

    public var timeZone: TimeZone? {
        guard let timeZoneId else { return nil }
        return TimeZone(identifier: timeZoneId)
    }

    public static func from(timeZoneId: String?) -> MeetingTimezonePreset {
        guard let timeZoneId, !timeZoneId.isEmpty else { return .none }
        return MeetingTimezonePreset(rawValue: timeZoneId) ?? .none
    }

    public static func resolveTimeZone(id: String?) -> TimeZone? {
        guard let id, !id.isEmpty, id != Self.none.rawValue else { return nil }
        return TimeZone(identifier: id)
    }

    public func displayLabel(localeCode: String, referenceDate: Date = Date()) -> String {
        let cityKey: String
        switch self {
        case .none:
            return ComposeMeetingTimesL10n.string("meeting.controls.tz_none", localeCode: localeCode)
        case .americaLosAngeles:
            cityKey = "meeting.tz.america_los_angeles"
        case .americaNewYork:
            cityKey = "meeting.tz.america_new_york"
        case .europeLondon:
            cityKey = "meeting.tz.europe_london"
        case .asiaTokyo:
            cityKey = "meeting.tz.asia_tokyo"
        case .asiaShanghai:
            cityKey = "meeting.tz.asia_shanghai"
        case .utc:
            cityKey = "meeting.tz.utc"
        }
        let city = ComposeMeetingTimesL10n.string(cityKey, localeCode: localeCode)
        if let tz = timeZone {
            let abbr = ComposeMeetingTimesEngine.shortTimeZoneLabel(for: tz, at: referenceDate)
            if self == .utc {
                return abbr
            }
            return "\(city) (\(abbr))"
        }
        return city
    }
}

/// Configuration controlling working-hours slot generation and formatting.
public struct MeetingAvailabilityConfig: Codable, Sendable, Equatable {
    public static let maxSelectedSlots: Int = 6

    public var workStartHour: Int
    public var workEndHour: Int
    public var bufferMinutes: Int
    public var skipWeekends: Bool
    public var duration: MeetingSlotDuration
    public var secondaryTimeZoneId: String?
    public var daysAhead: Int

    public init(
        workStartHour: Int = 9,
        workEndHour: Int = 18,
        bufferMinutes: Int = 0,
        skipWeekends: Bool = true,
        duration: MeetingSlotDuration = .min30,
        secondaryTimeZoneId: String? = nil,
        daysAhead: Int = 5
    ) {
        let clampedStart = min(max(workStartHour, 0), 23)
        let clampedEnd = min(max(workEndHour, clampedStart + 1), 24)
        self.workStartHour = clampedStart
        self.workEndHour = clampedEnd
        self.bufferMinutes = max(0, bufferMinutes)
        self.skipWeekends = skipWeekends
        self.duration = duration
        self.secondaryTimeZoneId = (secondaryTimeZoneId?.isEmpty == true) ? nil : secondaryTimeZoneId
        self.daysAhead = min(max(daysAhead, 1), 14)
    }
}

/// Pure, deterministic scheduling & dual-timezone formatting engine for Compose Propose Meeting Times.
public enum ComposeMeetingTimesEngine: Sendable {
    /// Generates non-overlapping open slots across the upcoming `config.daysAhead` days
    /// (business days when `config.skipWeekends` is true, or calendar days otherwise).
    public static func generateOpenSlots(
        from anchorDate: Date,
        busyIntervals: [MeetingBusyInterval],
        config: MeetingAvailabilityConfig,
        calendar: Calendar = .current,
        timeZone: TimeZone = .current
    ) -> [MeetingCandidateSlot] {
        var cal = calendar
        cal.timeZone = timeZone

        let startHour = min(max(config.workStartHour, 0), 23)
        let endHour = min(max(config.workEndHour, startHour + 1), 24)
        let slotDuration = config.duration.timeInterval
        let bufferSeconds = TimeInterval(max(0, config.bufferMinutes) * 60)
        let targetDays = min(max(config.daysAhead, 1), 14)

        let roundedAnchor = ceilTo15Minutes(anchorDate, calendar: cal)
        let mergedBusy = mergeBusyIntervals(busyIntervals, bufferSeconds: bufferSeconds)

        var results: [MeetingCandidateSlot] = []
        var collectedDays = 0
        var calendarOffset = 0
        let maxCalendarScan = targetDays * 2 + 7

        let anchorDayStart = cal.startOfDay(for: anchorDate)

        while collectedDays < targetDays && calendarOffset < maxCalendarScan {
            guard let dayStart = cal.date(byAdding: .day, value: calendarOffset, to: anchorDayStart) else {
                break
            }
            calendarOffset += 1

            if config.skipWeekends && cal.isDateInWeekend(dayStart) {
                continue
            }
            collectedDays += 1

            guard let windowStart = dateAtHour(startHour, onDayStart: dayStart, calendar: cal),
                  let windowEnd = dateAtHour(endHour, onDayStart: dayStart, calendar: cal),
                  windowEnd > windowStart else {
                continue
            }

            var cursor = max(windowStart, roundedAnchor)
            if cursor > windowStart {
                cursor = ceilTo15Minutes(cursor, calendar: cal)
            }

            while cursor.addingTimeInterval(slotDuration) <= windowEnd {
                let candidateEnd = cursor.addingTimeInterval(slotDuration)
                if let blocking = firstOverlappingBusy(
                    start: cursor,
                    end: candidateEnd,
                    in: mergedBusy
                ) {
                    let jumped = ceilTo15Minutes(blocking.end, calendar: cal)
                    cursor = max(jumped, cursor.addingTimeInterval(15 * 60))
                } else {
                    results.append(MeetingCandidateSlot(start: cursor, end: candidateEnd))
                    cursor = candidateEnd
                }
            }
        }

        return results
    }

    /// Selects up to `maxCount` well-spaced slots, prioritizing distinct days and comfortable
    /// mid-morning / early-afternoon hours.
    public static func autoPickSlots(
        from slots: [MeetingCandidateSlot],
        maxCount: Int = 3,
        calendar: Calendar = .current,
        timeZone: TimeZone = .current
    ) -> [MeetingCandidateSlot] {
        guard maxCount > 0, !slots.isEmpty else { return [] }
        let sorted = slots.sorted { $0.start < $1.start }
        if sorted.count <= maxCount {
            return sorted
        }

        var cal = calendar
        cal.timeZone = timeZone

        // Group chronologically by local day.
        var dayOrder: [Date] = []
        var grouped: [Date: [MeetingCandidateSlot]] = [:]
        for slot in sorted {
            let day = cal.startOfDay(for: slot.start)
            if grouped[day] == nil {
                dayOrder.append(day)
                grouped[day] = []
            }
            grouped[day]?.append(slot)
        }

        var picked: [MeetingCandidateSlot] = []
        var pickedIds = Set<String>()

        // Pass 1: take the highest-comfort slot from up to `maxCount` distinct days.
        for day in dayOrder {
            guard picked.count < maxCount, let daySlots = grouped[day] else { continue }
            if let best = daySlots.max(by: { comfortScore($0, calendar: cal) < comfortScore($1, calendar: cal) }) {
                picked.append(best)
                pickedIds.insert(best.id)
            }
        }

        // Pass 2: if fewer than `maxCount` days had slots, pick additional well-spaced slots (>= 2h apart first).
        if picked.count < maxCount {
            let remaining = sorted.filter { !pickedIds.contains($0.id) }
            let prioritized = remaining.sorted { lhs, rhs in
                let lhsScore = comfortScore(lhs, calendar: cal)
                let rhsScore = comfortScore(rhs, calendar: cal)
                if lhsScore == rhsScore {
                    return lhs.start < rhs.start
                }
                return lhsScore > rhsScore
            }

            for candidate in prioritized {
                guard picked.count < maxCount else { break }
                let minGap = picked.map { abs($0.start.timeIntervalSince(candidate.start)) }.min() ?? .infinity
                if minGap >= 2 * 3600 {
                    picked.append(candidate)
                    pickedIds.insert(candidate.id)
                }
            }

            if picked.count < maxCount {
                for candidate in prioritized where !pickedIds.contains(candidate.id) {
                    guard picked.count < maxCount else { break }
                    picked.append(candidate)
                    pickedIds.insert(candidate.id)
                }
            }
        }

        return picked.sorted { $0.start < $1.start }
    }

    /// Formats selected slots into a clean bilingual Markdown or Plain Text availability block,
    /// showing dual timezones and explicit secondary dates when crossing midnight.
    public static func formatProposalBlock(
        slots: [MeetingCandidateSlot],
        primaryTimeZone: TimeZone = .current,
        secondaryTimeZone: TimeZone? = nil,
        localeCode: String = "en",
        isMarkdown: Bool = false
    ) -> String {
        let ordered = deduplicatedSorted(slots)
        guard let first = ordered.first else { return "" }

        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let effectiveSecondary: TimeZone? = {
            guard let sec = secondaryTimeZone, sec != primaryTimeZone else { return nil }
            return sec
        }()

        let primaryTzLabel = shortTimeZoneLabel(for: primaryTimeZone, at: first.start)
        let header: String
        if let secTz = effectiveSecondary {
            let secondaryTzLabel = shortTimeZoneLabel(for: secTz, at: first.start)
            header = ComposeMeetingTimesL10n.format(
                "meeting.proposal.intro_dual",
                localeCode: localeCode,
                primaryTzLabel,
                secondaryTzLabel
            )
        } else {
            header = ComposeMeetingTimesL10n.format(
                "meeting.proposal.intro_single",
                localeCode: localeCode,
                primaryTzLabel
            )
        }

        let bullet = isMarkdown ? "- " : "• "
        var lines: [String] = [header]

        for slot in ordered {
            let primaryDateText = formatDayLabel(slot.start, timeZone: primaryTimeZone, isZh: isZh)
            let primaryTimeText = formatTimeRange(slot, timeZone: primaryTimeZone)

            if let secTz = effectiveSecondary {
                let slotPrimaryTzLabel = shortTimeZoneLabel(for: primaryTimeZone, at: slot.start)
                let slotSecondaryTzLabel = shortTimeZoneLabel(for: secTz, at: slot.start)
                let secondaryTimeText = formatTimeRange(slot, timeZone: secTz)

                let crossesDay = !isSameCalendarDay(
                    slot.start,
                    in: primaryTimeZone,
                    as: slot.start,
                    in: secTz
                )

                let secondaryDetail: String
                if crossesDay {
                    let secondaryDateText = formatDayLabel(slot.start, timeZone: secTz, isZh: isZh)
                    secondaryDetail = isZh
                        ? "\(secondaryDateText) \(secondaryTimeText) \(slotSecondaryTzLabel)"
                        : "\(secondaryDateText), \(secondaryTimeText) \(slotSecondaryTzLabel)"
                } else {
                    secondaryDetail = "\(secondaryTimeText) \(slotSecondaryTzLabel)"
                }

                let line = isZh
                    ? "\(bullet)\(primaryDateText) \(primaryTimeText) \(slotPrimaryTzLabel)（\(secondaryDetail)）"
                    : "\(bullet)\(primaryDateText), \(primaryTimeText) \(slotPrimaryTzLabel) (\(secondaryDetail))"
                lines.append(line)
            } else {
                let line = isZh
                    ? "\(bullet)\(primaryDateText) \(primaryTimeText)"
                    : "\(bullet)\(primaryDateText), \(primaryTimeText)"
                lines.append(line)
            }
        }

        return lines.joined(separator: "\n")
    }

    /// Inserts a formatted proposal block cleanly into the compose body above any `-- ` signature
    /// or quoted reply thread.
    public static func insertProposalBlock(_ block: String, into currentBody: String) -> String {
        let trimmed = block.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return currentBody }
        return ReplyTemplateRenderer.insertRendered(trimmed, into: currentBody)
    }

    /// Formats a compact day header for UI grouping and email bullets.
    public static func formatDayLabel(_ date: Date, timeZone: TimeZone, isZh: Bool) -> String {
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en_US_POSIX")
        let format = isZh ? "M月d日 EEE" : "EEE, MMM d"
        return PlumeDateFormatterPool.shared.string(
            from: date,
            dateFormat: format,
            locale: locale,
            timeZone: timeZone
        )
    }

    /// Formats a `HH:mm–HH:mm` time range in the given timezone.
    public static func formatTimeRange(_ slot: MeetingCandidateSlot, timeZone: TimeZone) -> String {
        let locale = Locale(identifier: "en_US_POSIX")
        let startStr = PlumeDateFormatterPool.shared.string(
            from: slot.start,
            dateFormat: "HH:mm",
            locale: locale,
            timeZone: timeZone
        )
        let endStr = PlumeDateFormatterPool.shared.string(
            from: slot.end,
            dateFormat: "HH:mm",
            locale: locale,
            timeZone: timeZone
        )
        return "\(startStr)–\(endStr)"
    }

    /// Formats a compact secondary-timezone hint for UI slot pills.
    public static func formatCompactSlotSecondaryHint(
        _ slot: MeetingCandidateSlot,
        primaryTimeZone: TimeZone,
        secondaryTimeZone: TimeZone,
        isZh: Bool
    ) -> String {
        let locale = Locale(identifier: "en_US_POSIX")
        let startStr = PlumeDateFormatterPool.shared.string(
            from: slot.start,
            dateFormat: "HH:mm",
            locale: locale,
            timeZone: secondaryTimeZone
        )
        let tzLabel = shortTimeZoneLabel(for: secondaryTimeZone, at: slot.start)
        let crossesDay = !isSameCalendarDay(slot.start, in: primaryTimeZone, as: slot.start, in: secondaryTimeZone)
        if crossesDay {
            let shortDay = PlumeDateFormatterPool.shared.string(
                from: slot.start,
                dateFormat: isZh ? "M/d" : "EEE",
                locale: Locale(identifier: isZh ? "zh_Hans" : "en_US_POSIX"),
                timeZone: secondaryTimeZone
            )
            return "\(shortDay) \(startStr) \(tzLabel)"
        }
        return "\(startStr) \(tzLabel)"
    }

    public static func shortTimeZoneLabel(for timeZone: TimeZone, at date: Date) -> String {
        if timeZone.identifier == "UTC" || timeZone.identifier == "GMT" {
            return "UTC"
        }
        let abbr = PlumeDateFormatterPool.shared.string(
            from: date,
            dateFormat: "zzz",
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: timeZone
        )
        return abbr.isEmpty ? timeZone.identifier : abbr
    }

    // MARK: - Private Helpers

    private static func ceilTo15Minutes(_ date: Date, calendar: Calendar) -> Date {
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second, .nanosecond], from: date)
        let minute = comps.minute ?? 0
        let second = comps.second ?? 0
        let nanosecond = comps.nanosecond ?? 0

        let remainder = minute % 15
        let isExactBoundary = remainder == 0 && second == 0 && nanosecond == 0
        if isExactBoundary {
            return date
        }

        let minutesToAdd = remainder == 0 ? 15 : (15 - remainder)
        var baseComps = DateComponents()
        baseComps.year = comps.year
        baseComps.month = comps.month
        baseComps.day = comps.day
        baseComps.hour = comps.hour
        baseComps.minute = minute
        baseComps.second = 0
        baseComps.nanosecond = 0

        let flooredMinute = calendar.date(from: baseComps) ?? date
        return calendar.date(byAdding: .minute, value: minutesToAdd, to: flooredMinute) ?? date
    }

    private static func dateAtHour(_ hour: Int, onDayStart dayStart: Date, calendar: Calendar) -> Date? {
        if hour == 24 {
            return calendar.date(byAdding: .day, value: 1, to: dayStart)
        }
        return calendar.date(byAdding: .hour, value: hour, to: dayStart)
    }

    private static func mergeBusyIntervals(
        _ intervals: [MeetingBusyInterval],
        bufferSeconds: TimeInterval
    ) -> [MeetingBusyInterval] {
        let expanded = intervals.compactMap { item -> MeetingBusyInterval? in
            guard item.end > item.start else { return nil }
            return MeetingBusyInterval(
                start: item.start.addingTimeInterval(-bufferSeconds),
                end: item.end.addingTimeInterval(bufferSeconds)
            )
        }.sorted { lhs, rhs in
            lhs.start == rhs.start ? lhs.end < rhs.end : lhs.start < rhs.start
        }

        var merged: [MeetingBusyInterval] = []
        for interval in expanded {
            if let last = merged.last, interval.start <= last.end {
                merged[merged.count - 1] = MeetingBusyInterval(
                    start: last.start,
                    end: max(last.end, interval.end)
                )
            } else {
                merged.append(interval)
            }
        }
        return merged
    }

    private static func firstOverlappingBusy(
        start: Date,
        end: Date,
        in mergedBusy: [MeetingBusyInterval]
    ) -> MeetingBusyInterval? {
        for busy in mergedBusy {
            if busy.start >= end {
                break
            }
            if busy.end > start && busy.start < end {
                return busy
            }
        }
        return nil
    }

    private static func comfortScore(_ slot: MeetingCandidateSlot, calendar: Calendar) -> Double {
        let comps = calendar.dateComponents([.hour, .minute], from: slot.start)
        let hourFloat = Double(comps.hour ?? 9) + Double(comps.minute ?? 0) / 60.0
        // Prefer mid-morning (~10:30) and early afternoon (~14:30) over very early/late edges.
        let morningDist = abs(hourFloat - 10.5)
        let afternoonDist = abs(hourFloat - 14.5)
        return 10.0 - min(morningDist, afternoonDist)
    }

    private static func isSameCalendarDay(
        _ lhs: Date,
        in lhsTimeZone: TimeZone,
        as rhs: Date,
        in rhsTimeZone: TimeZone
    ) -> Bool {
        var lhsCal = Calendar(identifier: .gregorian)
        lhsCal.timeZone = lhsTimeZone
        var rhsCal = Calendar(identifier: .gregorian)
        rhsCal.timeZone = rhsTimeZone

        let c1 = lhsCal.dateComponents([.year, .month, .day], from: lhs)
        let c2 = rhsCal.dateComponents([.year, .month, .day], from: rhs)
        return c1.year == c2.year && c1.month == c2.month && c1.day == c2.day
    }

    private static func deduplicatedSorted(_ slots: [MeetingCandidateSlot]) -> [MeetingCandidateSlot] {
        var seen = Set<String>()
        return slots
            .sorted { $0.start < $1.start }
            .filter { seen.insert($0.id).inserted }
    }
}

/// Persists meeting-availability preferences in `UserDefaults`, completely isolated in `--demo` mode.
public final class ComposeMeetingTimesPreferencesStore: @unchecked Sendable {
    private enum Keys {
        static let durationMinutes = "plume.compose.meetingTimes.durationMinutes"
        static let workStartHour = "plume.compose.meetingTimes.workStartHour"
        static let workEndHour = "plume.compose.meetingTimes.workEndHour"
        static let bufferMinutes = "plume.compose.meetingTimes.bufferMinutes"
        static let skipWeekends = "plume.compose.meetingTimes.skipWeekends"
        static let secondaryTimeZoneId = "plume.compose.meetingTimes.secondaryTimeZoneId"
        static let daysAhead = "plume.compose.meetingTimes.daysAhead"
    }

    private let userDefaults: UserDefaults
    private let isDemoMode: Bool
    private let lock = NSLock()
    private var inMemoryDemoConfig: MeetingAvailabilityConfig

    public init(
        userDefaults: UserDefaults = .standard,
        isDemoMode: Bool = false,
        commandLineArguments: [String] = CommandLine.arguments
    ) {
        self.userDefaults = userDefaults
        self.isDemoMode = isDemoMode || commandLineArguments.contains("--demo")
        self.inMemoryDemoConfig = MeetingAvailabilityConfig()
    }

    public func loadConfig() -> MeetingAvailabilityConfig {
        if isDemoMode {
            lock.lock()
            defer { lock.unlock() }
            return inMemoryDemoConfig
        }

        let defaults = MeetingAvailabilityConfig()
        let rawDuration = userDefaults.object(forKey: Keys.durationMinutes) as? Int
        let duration = rawDuration.flatMap(MeetingSlotDuration.init(rawValue:)) ?? defaults.duration
        let workStart = (userDefaults.object(forKey: Keys.workStartHour) as? Int) ?? defaults.workStartHour
        let workEnd = (userDefaults.object(forKey: Keys.workEndHour) as? Int) ?? defaults.workEndHour
        let buffer = (userDefaults.object(forKey: Keys.bufferMinutes) as? Int) ?? defaults.bufferMinutes
        let skipWeekends = (userDefaults.object(forKey: Keys.skipWeekends) as? Bool) ?? defaults.skipWeekends
        let secondaryTz = userDefaults.string(forKey: Keys.secondaryTimeZoneId)
        let daysAhead = (userDefaults.object(forKey: Keys.daysAhead) as? Int) ?? defaults.daysAhead

        return MeetingAvailabilityConfig(
            workStartHour: workStart,
            workEndHour: workEnd,
            bufferMinutes: buffer,
            skipWeekends: skipWeekends,
            duration: duration,
            secondaryTimeZoneId: secondaryTz,
            daysAhead: daysAhead
        )
    }

    public func saveConfig(_ config: MeetingAvailabilityConfig) {
        if isDemoMode {
            lock.lock()
            inMemoryDemoConfig = config
            lock.unlock()
            return
        }

        userDefaults.set(config.duration.rawValue, forKey: Keys.durationMinutes)
        userDefaults.set(config.workStartHour, forKey: Keys.workStartHour)
        userDefaults.set(config.workEndHour, forKey: Keys.workEndHour)
        userDefaults.set(config.bufferMinutes, forKey: Keys.bufferMinutes)
        userDefaults.set(config.skipWeekends, forKey: Keys.skipWeekends)
        if let tzId = config.secondaryTimeZoneId, !tzId.isEmpty {
            userDefaults.set(tzId, forKey: Keys.secondaryTimeZoneId)
        } else {
            userDefaults.removeObject(forKey: Keys.secondaryTimeZoneId)
        }
        userDefaults.set(config.daysAhead, forKey: Keys.daysAhead)
    }
}
