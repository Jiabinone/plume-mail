import EventKit
import Foundation
import PlumeModels
import PlumeProductivityKit

/// Outcome of loading same-day events from Apple Calendar (or `--demo` fixtures).
package enum CalendarScheduleLoadResult: Equatable, Sendable {
    case loaded([CalendarDayEventSlot])
    case needsPermission
    case denied
    case unavailable
}

/// Read-only EventKit schedule provider with zero unsolicited TCC prompts and
/// deterministic `--demo` day fixtures.
@MainActor
package final class CalendarScheduleService {
    package static let shared = CalendarScheduleService()

    private let eventStore = EKEventStore()

    private init() {}

    private static func hasCalendarsUsageDescription() -> Bool {
        Bundle.main.object(forInfoDictionaryKey: "NSCalendarsFullAccessUsageDescription") != nil
            || Bundle.main.object(forInfoDictionaryKey: "NSCalendarsUsageDescription") != nil
    }

    package func loadDaySchedule(
        for invite: CalendarInvite,
        calendar: Calendar = .current,
        isDemoMode: Bool,
        localeCode: String = "en"
    ) async -> CalendarScheduleLoadResult {
        if isDemoMode || CommandLine.arguments.contains("--demo") {
            let demoSlots = CalendarConflictEngine.demoDayEvents(
                for: invite,
                localeCode: localeCode,
                calendar: calendar
            )
            return .loaded(demoSlots)
        }

        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .fullAccess:
            return fetchEvents(for: invite, calendar: calendar)
        case .notDetermined:
            return .needsPermission
        case .denied, .restricted, .writeOnly:
            return .denied
        @unknown default:
            return .denied
        }
    }

    package func requestAccessAndLoad(
        for invite: CalendarInvite,
        calendar: Calendar = .current,
        isDemoMode: Bool,
        localeCode: String = "en"
    ) async -> CalendarScheduleLoadResult {
        if isDemoMode || CommandLine.arguments.contains("--demo") {
            let demoSlots = CalendarConflictEngine.demoDayEvents(
                for: invite,
                localeCode: localeCode,
                calendar: calendar
            )
            return .loaded(demoSlots)
        }

        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .fullAccess:
            return fetchEvents(for: invite, calendar: calendar)
        case .denied, .restricted, .writeOnly:
            return .denied
        case .notDetermined:
            guard Self.hasCalendarsUsageDescription() else {
                return .unavailable
            }
            do {
                let granted = try await eventStore.requestFullAccessToEvents()
                guard granted else {
                    return .denied
                }
                return fetchEvents(for: invite, calendar: calendar)
            } catch {
                return .unavailable
            }
        @unknown default:
            return .denied
        }
    }

    private func fetchEvents(
        for invite: CalendarInvite,
        calendar: Calendar
    ) -> CalendarScheduleLoadResult {
        guard let interval = CalendarConflictEngine.resolveEventInterval(for: invite, calendar: calendar) else {
            return .loaded([])
        }
        let dayStart = calendar.startOfDay(for: interval.start)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart)
            ?? dayStart.addingTimeInterval(86_400)

        let predicate = eventStore.predicateForEvents(withStart: dayStart, end: dayEnd, calendars: nil)
        let ekEvents = eventStore.events(matching: predicate)

        let slots = ekEvents.enumerated().map { idx, event in
            let trimmedTitle = event.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let identifier = event.eventIdentifier ?? "ek-\(idx)-\(Int64(event.startDate.timeIntervalSince1970))"
            return CalendarDayEventSlot(
                id: identifier,
                title: trimmedTitle.isEmpty ? "Busy" : trimmedTitle,
                startDate: event.startDate,
                endDate: event.endDate,
                isAllDay: event.isAllDay,
                calendarName: event.calendar?.title ?? "",
                isBusy: event.availability != .free
            )
        }
        return .loaded(slots)
    }
}
