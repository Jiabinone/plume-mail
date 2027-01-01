import Foundation
import Observation
import PlumeModels
import PlumeProductivityKit

@MainActor
@Observable
package final class AskInboxScopeController {
    package static let shared = AskInboxScopeController()

    private let defaults: UserDefaults
    package private(set) var isDemoMode: Bool
    private var hasMutatedDemoHistory: Bool = false

    package var scope: AskInboxScopeFilter = AskInboxScopeFilter()
    package var lastAppliedScope: AskInboxScopeFilter? = nil
    package private(set) var recentQuestions: [AskInboxHistoryEntry]

    package init(
        defaults: UserDefaults = .standard,
        isDemoMode: Bool = ProcessInfo.processInfo.arguments.contains("--demo"),
        localeCode: String = AppLanguage.system.resolveLocaleCode()
    ) {
        self.defaults = defaults
        self.isDemoMode = isDemoMode
        if isDemoMode {
            self.recentQuestions = AskInboxHistoryStore.demoSeedEntries(localeCode: localeCode)
        } else {
            self.recentQuestions = AskInboxHistoryStore.loadPersisted(
                userDefaults: defaults,
                isDemoMode: false
            )
        }
    }

    package func configureDemoModeIfNeeded(isDemo: Bool, localeCode: String) {
        guard isDemo else { return }
        if !isDemoMode {
            isDemoMode = true
            hasMutatedDemoHistory = false
            scope = AskInboxScopeFilter()
            lastAppliedScope = nil
            recentQuestions = AskInboxHistoryStore.demoSeedEntries(localeCode: localeCode)
            return
        }
        if !hasMutatedDemoHistory {
            recentQuestions = AskInboxHistoryStore.demoSeedEntries(localeCode: localeCode)
        }
    }

    package func setTimeWindow(_ window: AskInboxTimeWindow) {
        scope.timeWindow = window
    }

    package func toggleVipOnly() {
        scope.vipOnly.toggle()
    }

    package func toggleHasAttachment() {
        scope.hasAttachment.toggle()
    }

    package func setSender(_ sender: String) {
        scope.sender = sender.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    package func clearSender() {
        scope.sender = ""
    }

    package func resetScope() {
        scope = AskInboxScopeFilter()
    }

    package func applyHistoryEntry(_ entry: AskInboxHistoryEntry) {
        scope = entry.scope.canonicalized
    }

    package func recordQuery(question: String, scope: AskInboxScopeFilter, now: Date = Date()) {
        recentQuestions = AskInboxHistoryStore.record(
            question: question,
            scope: scope,
            into: recentQuestions,
            now: now
        )
        persistIfNeeded()
    }

    package func removeHistoryEntry(id: String) {
        recentQuestions = AskInboxHistoryStore.remove(id: id, from: recentQuestions)
        persistIfNeeded()
    }

    package func clearHistory() {
        recentQuestions = []
        persistIfNeeded()
    }

    private func persistIfNeeded() {
        if isDemoMode {
            hasMutatedDemoHistory = true
            return
        }
        AskInboxHistoryStore.savePersisted(
            recentQuestions,
            userDefaults: defaults,
            isDemoMode: false
        )
    }
}
