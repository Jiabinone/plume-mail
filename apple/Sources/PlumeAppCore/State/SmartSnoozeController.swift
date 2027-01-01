import Foundation
import Observation
import PlumeModels
import PlumeTriageKit

@MainActor
@Observable
package final class SmartSnoozeController {
    package static let shared = SmartSnoozeController()

    private let defaults: UserDefaults
    private let calendar: Calendar
    package private(set) var isDemoMode: Bool

    package var isPresented: Bool = false
    package var targetMessages: [MessageSummary] = []
    package var query: String = ""

    package var schedulePrefs: SmartSnoozeSchedulePrefs {
        didSet {
            guard oldValue != schedulePrefs else { return }
            SmartSnoozeSchedulePrefs.save(schedulePrefs, to: defaults, isDemoMode: isDemoMode)
        }
    }

    package init(
        defaults: UserDefaults = .standard,
        isDemoMode: Bool = ProcessInfo.processInfo.arguments.contains("--demo"),
        calendar: Calendar = .current
    ) {
        self.defaults = defaults
        self.isDemoMode = isDemoMode
        self.calendar = calendar
        self.schedulePrefs = SmartSnoozeSchedulePrefs.load(from: defaults, isDemoMode: isDemoMode)
    }

    package func configureDemoModeIfNeeded(isDemo: Bool) {
        guard isDemo, !isDemoMode else { return }
        isDemoMode = true
        schedulePrefs = SmartSnoozeSchedulePrefs()
    }

    package var canUnsnoozeSingleTarget: Bool {
        targetMessages.count == 1 && targetMessages[0].snoozeUntilTs != nil
    }

    package func open(for messages: [MessageSummary]) {
        let eligible = messages.filter { !$0.isDraft }
        guard !eligible.isEmpty else { return }
        targetMessages = eligible
        query = ""
        isPresented = true
    }

    package func dismiss() {
        isPresented = false
        query = ""
        targetMessages = []
    }

    package func resetSchedulePrefs() {
        schedulePrefs = SmartSnoozeSchedulePrefs()
    }

    package func parseQuery(now: Date = Date()) -> SmartSnoozeResolution? {
        SmartSnoozeParser.parse(query, now: now, calendar: calendar, prefs: schedulePrefs)
    }

    package func presets(now: Date = Date(), localeCode: String) -> [SmartSnoozePreset] {
        SmartSnoozePresetBuilder.presets(
            prefs: schedulePrefs,
            now: now,
            calendar: calendar,
            localeCode: localeCode
        )
    }

    package func applySnooze(until date: Date, store: AppStore) {
        let targets = targetMessages
        guard !targets.isEmpty else {
            dismiss()
            return
        }
        let localeCode = store.effectiveLocaleCode
        PlumeMotion.perform(PlumeMotion.keyboard, reduceMotion: store.shouldReduceMotion) {
            dismiss()
        }
        Task { @MainActor in
            for msg in targets {
                await store.snoozeMessage(msg, until: date)
            }
            if targets.count > 1 {
                store.showActionToast(
                    SmartSnoozeL10n.format("snooze.toast.batch", localeCode: localeCode, Int64(targets.count))
                )
            }
        }
    }

    package func unsnoozeSingleTarget(store: AppStore) {
        guard targetMessages.count == 1 else { return }
        let target = targetMessages[0]
        PlumeMotion.perform(PlumeMotion.keyboard, reduceMotion: store.shouldReduceMotion) {
            dismiss()
        }
        Task { @MainActor in
            await store.unsnoozeMessage(target)
        }
    }
}
