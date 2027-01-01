import AppKit
import EventKit
import Foundation
import Observation
import PlumeModels
import PlumeComposeKit

package enum CalendarAvailabilityStatus: Equatable, Sendable {
    case loading
    case demo(busyCount: Int)
    case authorized(busyCount: Int)
    case notDetermined
    case denied
    case unavailable(String)
}

@MainActor
@Observable
package final class CalendarAvailabilityService {
    package init() {}
    package private(set) var status: CalendarAvailabilityStatus = .loading
    package private(set) var busyIntervals: [MeetingBusyInterval] = []

    private var loadGeneration: Int = 0

    private static func hasCalendarsUsageDescription() -> Bool {
        Bundle.main.object(forInfoDictionaryKey: "NSCalendarsFullAccessUsageDescription") != nil
            || Bundle.main.object(forInfoDictionaryKey: "NSCalendarsUsageDescription") != nil
    }

    package func loadAvailability(
        anchorDate: Date = Date(),
        daysAhead: Int = 5,
        isDemoMode: Bool
    ) async {
        loadGeneration += 1
        let currentGen = loadGeneration

        if isDemoMode || CommandLine.arguments.contains("--demo") {
            let demoBlocks = Self.demoBusyIntervals(from: anchorDate, daysAhead: daysAhead)
            guard currentGen == loadGeneration else { return }
            busyIntervals = demoBlocks
            status = .demo(busyCount: demoBlocks.count)
            return
        }

        let authStatus = EKEventStore.authorizationStatus(for: .event)
        switch authStatus {
        case .notDetermined:
            busyIntervals = []
            status = .notDetermined
        case .denied, .restricted, .writeOnly:
            busyIntervals = []
            status = .denied
        case .fullAccess:
            guard Self.hasCalendarsUsageDescription() else {
                busyIntervals = []
                status = .unavailable("NSCalendarsFullAccessUsageDescription is not configured in Info.plist")
                return
            }

            status = .loading
            let windowDays = max(daysAhead * 2 + 7, 14)
            let fetched = await Self.fetchEventKitBusyIntervals(
                from: anchorDate,
                calendarDays: windowDays
            )
            guard currentGen == loadGeneration else { return }
            busyIntervals = fetched
            status = .authorized(busyCount: fetched.count)
        @unknown default:
            busyIntervals = []
            status = .denied
        }
    }

    package func requestAccessAndReload(
        anchorDate: Date = Date(),
        daysAhead: Int = 5,
        isDemoMode: Bool
    ) async {
        if isDemoMode || CommandLine.arguments.contains("--demo") {
            await loadAvailability(anchorDate: anchorDate, daysAhead: daysAhead, isDemoMode: true)
            return
        }

        guard Self.hasCalendarsUsageDescription() else {
            busyIntervals = []
            status = .unavailable("NSCalendarsFullAccessUsageDescription is not configured in Info.plist")
            return
        }

        let store = EKEventStore()
        do {
            let granted = try await store.requestFullAccessToEvents()
            if granted {
                await loadAvailability(anchorDate: anchorDate, daysAhead: daysAhead, isDemoMode: false)
            } else {
                busyIntervals = []
                status = .denied
            }
        } catch {
            busyIntervals = []
            status = .unavailable(error.localizedDescription)
        }
    }

    package func openSystemCalendarPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    // MARK: - Demo & EventKit Fetch Helpers

    package static func demoBusyIntervals(
        from anchorDate: Date,
        daysAhead: Int,
        calendar: Calendar = .current
    ) -> [MeetingBusyInterval] {
        let cal = calendar
        let anchorDayStart = cal.startOfDay(for: anchorDate)
        let totalScanDays = max(daysAhead * 2 + 4, 10)

        // Deterministic daily busy templates (hourStart, minuteStart, durationMinutes)
        let templates: [[(Int, Int, Int)]] = [
            [(10, 0, 60), (14, 0, 60), (16, 30, 30)],
            [(9, 30, 60), (13, 0, 90), (16, 0, 60)],
            [(11, 0, 60), (15, 0, 60)],
            [(10, 0, 90), (14, 30, 60)],
            [(9, 0, 60), (13, 30, 60), (17, 0, 45)],
        ]

        var intervals: [MeetingBusyInterval] = []
        var templateIdx = 0

        for offset in 0..<totalScanDays {
            guard let dayStart = cal.date(byAdding: .day, value: offset, to: anchorDayStart) else {
                continue
            }
            if cal.isDateInWeekend(dayStart) {
                continue
            }
            let pattern = templates[templateIdx % templates.count]
            templateIdx += 1

            for (hour, minute, durationMinutes) in pattern {
                if let start = cal.date(bySettingHour: hour, minute: minute, second: 0, of: dayStart),
                   let end = cal.date(byAdding: .minute, value: durationMinutes, to: start) {
                    intervals.append(MeetingBusyInterval(start: start, end: end))
                }
            }
        }

        return intervals
    }

    private nonisolated static func fetchEventKitBusyIntervals(
        from anchorDate: Date,
        calendarDays: Int
    ) async -> [MeetingBusyInterval] {
        await Task.detached(priority: .userInitiated) {
            let cal = Calendar.current
            let startOfToday = cal.startOfDay(for: anchorDate)
            let rangeEnd = cal.date(byAdding: .day, value: calendarDays, to: startOfToday)
                ?? anchorDate.addingTimeInterval(TimeInterval(calendarDays * 86_400))

            let store = EKEventStore()
            let predicate = store.predicateForEvents(
                withStart: startOfToday,
                end: rangeEnd,
                calendars: nil
            )
            let events = store.events(matching: predicate)
            return events.compactMap { event -> MeetingBusyInterval? in
                guard !event.isAllDay,
                      event.availability != .free,
                      event.status != .canceled,
                      event.endDate > event.startDate else {
                    return nil
                }
                return MeetingBusyInterval(start: event.startDate, end: event.endDate)
            }
        }.value
    }
}
