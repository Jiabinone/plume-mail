import Foundation

/// Thread-safe, bounded LRU pool of configured `DateFormatter` instances.
///
/// Formatters are keyed by locale, timezone, optional calendar traits, and format/style
/// specification. All cache lookups, LRU promotions, formatter creations, and formatting
/// calls execute under an `NSLock` so `DateFormatter` instances never cross threads
/// unprotected or grow unboundedly over multi-day desktop sessions.
public final class PlumeDateFormatterPool: @unchecked Sendable {
    public static let shared = PlumeDateFormatterPool(maxEntries: 128)

    private struct CalendarKey: Hashable {
        let identifier: Calendar.Identifier
        let firstWeekday: Int
        let minimumDaysInFirstWeek: Int

        init(_ calendar: Calendar) {
            self.identifier = calendar.identifier
            self.firstWeekday = calendar.firstWeekday
            self.minimumDaysInFirstWeek = calendar.minimumDaysInFirstWeek
        }
    }

    private enum FormatKind: Hashable {
        case dateFormat(String)
        case localizedTemplate(String)
        case styles(dateStyleRaw: UInt, timeStyleRaw: UInt)
    }

    private struct FormatterKey: Hashable {
        let localeIdentifier: String
        let timeZoneIdentifier: String
        let timeZoneSecondsFromGMT: Int
        let calendar: CalendarKey?
        let format: FormatKind
    }

    public let maxEntries: Int

    private let lock = NSLock()
    private var cache: BoundedCache<FormatterKey, DateFormatter>

    public init(maxEntries: Int = 128) {
        let bounded = max(0, maxEntries)
        self.maxEntries = bounded
        self.cache = BoundedCache(capacity: bounded)
    }

    public var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return cache.count
    }

    public func removeAll() {
        lock.lock()
        defer { lock.unlock() }
        cache.removeAll()
    }

    public func string(
        from date: Date,
        dateFormat: String,
        locale: Locale = Locale(identifier: "en_US_POSIX"),
        timeZone: TimeZone = .current,
        calendar: Calendar? = nil
    ) -> String {
        withFormatter(
            format: .dateFormat(dateFormat),
            locale: locale,
            timeZone: timeZone,
            calendar: calendar
        ) { formatter in
            formatter.string(from: date)
        }
    }

    public func string(
        from date: Date,
        localizedTemplate: String,
        locale: Locale = Locale(identifier: "en_US_POSIX"),
        timeZone: TimeZone = .current,
        calendar: Calendar? = nil
    ) -> String {
        withFormatter(
            format: .localizedTemplate(localizedTemplate),
            locale: locale,
            timeZone: timeZone,
            calendar: calendar
        ) { formatter in
            formatter.string(from: date)
        }
    }

    public func string(
        from date: Date,
        dateStyle: DateFormatter.Style,
        timeStyle: DateFormatter.Style,
        locale: Locale = .current,
        timeZone: TimeZone = .current,
        calendar: Calendar? = nil
    ) -> String {
        withFormatter(
            format: .styles(dateStyleRaw: dateStyle.rawValue, timeStyleRaw: timeStyle.rawValue),
            locale: locale,
            timeZone: timeZone,
            calendar: calendar
        ) { formatter in
            formatter.string(from: date)
        }
    }

    public func date(
        from string: String,
        dateFormat: String,
        locale: Locale = Locale(identifier: "en_US_POSIX"),
        timeZone: TimeZone = .current,
        calendar: Calendar? = nil
    ) -> Date? {
        withFormatter(
            format: .dateFormat(dateFormat),
            locale: locale,
            timeZone: timeZone,
            calendar: calendar
        ) { formatter in
            formatter.date(from: string)
        }
    }

    // MARK: - Private Helpers

    private func withFormatter<Result>(
        format: FormatKind,
        locale: Locale,
        timeZone: TimeZone,
        calendar: Calendar?,
        _ body: (DateFormatter) -> Result
    ) -> Result {
        let key = FormatterKey(
            localeIdentifier: locale.identifier,
            timeZoneIdentifier: timeZone.identifier,
            timeZoneSecondsFromGMT: timeZone.secondsFromGMT(),
            calendar: calendar.map(CalendarKey.init),
            format: format
        )

        lock.lock()
        defer { lock.unlock() }

        if let existing = cache.value(forKey: key) {
            return body(existing)
        }

        let created = DateFormatter()
        created.locale = locale
        if let calendar {
            created.calendar = calendar
        }
        created.timeZone = timeZone

        switch format {
        case .dateFormat(let pattern):
            created.dateFormat = pattern
        case .localizedTemplate(let template):
            created.setLocalizedDateFormatFromTemplate(template)
        case .styles(let dateStyleRaw, let timeStyleRaw):
            created.dateStyle = DateFormatter.Style(rawValue: dateStyleRaw) ?? .none
            created.timeStyle = DateFormatter.Style(rawValue: timeStyleRaw) ?? .none
        }

        cache.setValue(created, forKey: key)
        return body(created)
    }
}
