import EventKit
import Foundation
import PlumeModels
import PlumeProductivityKit

package enum RemindersExportResult: Equatable, Sendable {
    case exported(count: Int)
    case demoSimulated(count: Int)
    case permissionDenied
    case unavailable(String)
}

@MainActor
package final class AppleRemindersBridge {
    package init() {}
    private static func hasRemindersUsageDescription() -> Bool {
        Bundle.main.object(forInfoDictionaryKey: "NSRemindersFullAccessUsageDescription") != nil
            || Bundle.main.object(forInfoDictionaryKey: "NSRemindersUsageDescription") != nil
    }

    package func exportTasks(
        _ tasks: [EmailActionTask],
        subject: String,
        senderDisplay: String,
        messageId: String,
        accountId: String?,
        isDemoMode: Bool
    ) async -> RemindersExportResult {
        let pending = tasks.filter { !$0.isCompleted && !$0.exportedToReminders }
        guard !pending.isEmpty else {
            return .exported(count: 0)
        }

        // Never trigger macOS TCC privacy prompts in --demo mode or Zero-Hijack headless verification.
        if isDemoMode || CommandLine.arguments.contains("--demo") {
            return .demoSimulated(count: pending.count)
        }

        // Guard against TCC SIGABRT if Info.plist lacks a Reminders usage description key.
        guard Self.hasRemindersUsageDescription() else {
            return .unavailable("NSRemindersFullAccessUsageDescription is not configured in Info.plist")
        }

        let eventStore = EKEventStore()
        let authStatus = EKEventStore.authorizationStatus(for: .reminder)

        switch authStatus {
        case .notDetermined:
            do {
                let granted = try await eventStore.requestFullAccessToReminders()
                guard granted else {
                    return .permissionDenied
                }
            } catch {
                return .unavailable(error.localizedDescription)
            }
        case .fullAccess, .writeOnly:
            break
        case .denied, .restricted:
            return .permissionDenied
        @unknown default:
            return .permissionDenied
        }

        guard let calendar = eventStore.defaultCalendarForNewReminders()
            ?? eventStore.calendars(for: .reminder).first else {
            return .unavailable("No default Reminders list available")
        }

        let deepLinkURL = PlumeDeepLinkBuilder.messageURL(id: messageId, accountId: accountId)
        let notes = Self.buildReminderNotes(
            senderDisplay: senderDisplay,
            subject: subject,
            deepLink: deepLinkURL?.absoluteString
        )

        do {
            for task in pending {
                let reminder = EKReminder(eventStore: eventStore)
                reminder.calendar = calendar
                reminder.title = task.title
                reminder.url = deepLinkURL
                reminder.notes = Self.notesWithDueHint(baseNotes: notes, dueHint: task.dueHint)
                if let dueTs = task.dueDateTs {
                    let dueDate = Date(timeIntervalSince1970: TimeInterval(dueTs))
                    reminder.dueDateComponents = Calendar.current.dateComponents(
                        [.year, .month, .day, .hour, .minute],
                        from: dueDate
                    )
                }
                try eventStore.save(reminder, commit: false)
            }
            try eventStore.commit()
            return .exported(count: pending.count)
        } catch {
            return .unavailable(error.localizedDescription)
        }
    }

    private static func buildReminderNotes(
        senderDisplay: String,
        subject: String,
        deepLink: String?
    ) -> String {
        var lines: [String] = []
        let cleanSender = senderDisplay.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanSender.isEmpty {
            lines.append("From: \(cleanSender)")
        }
        if !cleanSubject.isEmpty {
            lines.append("Subject: \(cleanSubject)")
        }
        if let deepLink, !deepLink.isEmpty {
            lines.append("Plume Link: \(deepLink)")
        }
        return lines.joined(separator: "\n")
    }

    private static func notesWithDueHint(baseNotes: String, dueHint: String?) -> String {
        guard let dueHint, !dueHint.isEmpty else { return baseNotes }
        if baseNotes.isEmpty {
            return "Due: \(dueHint)"
        }
        return "\(baseNotes)\nDue: \(dueHint)"
    }
}
