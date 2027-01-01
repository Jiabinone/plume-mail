import Foundation
import Observation
import PlumeModels
import PlumeProductivityKit

@MainActor
@Observable
final class AskInboxScopeController {
    static let shared = AskInboxScopeController()

    private let defaults: UserDefaults
    private(set) var isDemoMode: Bool
    private var hasMutatedDemoHistory: Bool = false

    var scope: AskInboxScopeFilter = AskInboxScopeFilter()
    var lastAppliedScope: AskInboxScopeFilter? = nil
    private(set) var recentQuestions: [AskInboxHistoryEntry]

    init(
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

    func configureDemoModeIfNeeded(isDemo: Bool, localeCode: String) {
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

    func setTimeWindow(_ window: AskInboxTimeWindow) {
        scope.timeWindow = window
    }

    func toggleVipOnly() {
        scope.vipOnly.toggle()
    }

    func toggleHasAttachment() {
        scope.hasAttachment.toggle()
    }

    func setSender(_ sender: String) {
        scope.sender = sender.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func clearSender() {
        scope.sender = ""
    }

    func resetScope() {
        scope = AskInboxScopeFilter()
    }

    func applyHistoryEntry(_ entry: AskInboxHistoryEntry) {
        scope = entry.scope.canonicalized
    }

    func recordQuery(question: String, scope: AskInboxScopeFilter, now: Date = Date()) {
        recentQuestions = AskInboxHistoryStore.record(
            question: question,
            scope: scope,
            into: recentQuestions,
            now: now
        )
        persistIfNeeded()
    }

    func removeHistoryEntry(id: String) {
        recentQuestions = AskInboxHistoryStore.remove(id: id, from: recentQuestions)
        persistIfNeeded()
    }

    func clearHistory() {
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
