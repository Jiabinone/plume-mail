import AppKit
import Foundation
import Observation
import PlumeClient
import PlumeModels
import PlumeTriageKit

@MainActor
@Observable
package final class QuickActionMacroRuntime {
    package var macros: [QuickActionMacro] = []
    package var isRunningMacro: Bool = false
    package var runningMacroId: String? = nil
    package var revision: Int = 0

    @ObservationIgnored
    private var macroStore: QuickActionMacroStore?

    @ObservationIgnored
    private var configuredDemoMode: Bool?

    package func resolvedStore(isDemoMode: Bool, localeCode: String) -> QuickActionMacroStore {
        if let macroStore, configuredDemoMode == isDemoMode {
            return macroStore
        }
        let created = QuickActionMacroStore(
            defaults: .standard,
            isDemoMode: isDemoMode,
            localeCode: localeCode
        )
        self.macroStore = created
        self.configuredDemoMode = isDemoMode
        self.macros = created.allMacros()
        return created
    }
}

@MainActor
private enum QuickActionMacroRuntimeRegistry {
    static let table = NSMapTable<AppStore, QuickActionMacroRuntime>.weakToStrongObjects()

    static func runtime(for store: AppStore) -> QuickActionMacroRuntime {
        if let existing = table.object(forKey: store) {
            return existing
        }
        let created = QuickActionMacroRuntime()
        table.setObject(created, forKey: store)
        return created
    }
}

package extension AppStore {
    var isQuickMacroDemoActive: Bool {
        isDemoMode || launchDemoMode
    }

    var quickActionMacroRuntime: QuickActionMacroRuntime {
        QuickActionMacroRuntimeRegistry.runtime(for: self)
    }

    var quickActionMacros: [QuickActionMacro] {
        let runtime = quickActionMacroRuntime
        _ = runtime.revision
        let macroStore = runtime.resolvedStore(
            isDemoMode: isQuickMacroDemoActive,
            localeCode: effectiveLocaleCode
        )
        if runtime.macros.isEmpty {
            return macroStore.allMacros()
        }
        return runtime.macros
    }

    var isRunningQuickMacro: Bool {
        quickActionMacroRuntime.isRunningMacro
    }

    var quickMacroTargetMessages: [MessageSummary] {
        selectedMessages
    }

    @discardableResult
    func saveQuickMacro(_ macro: QuickActionMacro) -> QuickActionMacroValidationResult {
        let runtime = quickActionMacroRuntime
        let macroStore = runtime.resolvedStore(
            isDemoMode: isQuickMacroDemoActive,
            localeCode: effectiveLocaleCode
        )
        let result = macroStore.save(macro)
        if result.isValid {
            runtime.macros = macroStore.allMacros()
            runtime.revision &+= 1
            showActionToast(
                QuickActionMacroL10n.format(
                    "macro.toast.saved",
                    localeCode: effectiveLocaleCode,
                    macro.name.trimmingCharacters(in: .whitespacesAndNewlines)
                )
            )
        }
        return result
    }

    func deleteQuickMacro(id: String) {
        let runtime = quickActionMacroRuntime
        let macroStore = runtime.resolvedStore(
            isDemoMode: isQuickMacroDemoActive,
            localeCode: effectiveLocaleCode
        )
        if macroStore.delete(id: id) {
            runtime.macros = macroStore.allMacros()
            runtime.revision &+= 1
        }
    }

    @discardableResult
    func duplicateQuickMacro(id: String) -> QuickActionMacro? {
        let runtime = quickActionMacroRuntime
        let macroStore = runtime.resolvedStore(
            isDemoMode: isQuickMacroDemoActive,
            localeCode: effectiveLocaleCode
        )
        let copy = macroStore.duplicate(id: id, localeCode: effectiveLocaleCode)
        if copy != nil {
            runtime.macros = macroStore.allMacros()
            runtime.revision &+= 1
        }
        return copy
    }

    func moveQuickMacroStep(macroId: String, from index: Int, direction: Int) {
        let runtime = quickActionMacroRuntime
        let macroStore = runtime.resolvedStore(
            isDemoMode: isQuickMacroDemoActive,
            localeCode: effectiveLocaleCode
        )
        guard var macro = macroStore.allMacros().first(where: { $0.id == macroId }) else {
            return
        }
        let targetIndex = index + direction
        guard macro.steps.indices.contains(index),
              macro.steps.indices.contains(targetIndex) else {
            return
        }
        macro.steps.swapAt(index, targetIndex)
        let result = macroStore.save(macro)
        if result.isValid {
            runtime.macros = macroStore.allMacros()
            runtime.revision &+= 1
        }
    }

    func resetQuickMacrosToDefaults() {
        let runtime = quickActionMacroRuntime
        let macroStore = runtime.resolvedStore(
            isDemoMode: isQuickMacroDemoActive,
            localeCode: effectiveLocaleCode
        )
        runtime.macros = macroStore.resetToDefaults(localeCode: effectiveLocaleCode)
        runtime.revision &+= 1
        showActionToast(QuickActionMacroL10n.string("macro.toast.reset", localeCode: effectiveLocaleCode))
    }

    /// Executes `macro` deterministically and idempotently across `explicitTargets`
    /// (defaulting to `quickMacroTargetMessages`), running metadata/label steps
    /// before any move/snooze/hide/trash steps.
    func runQuickMacro(_ macro: QuickActionMacro, on explicitTargets: [MessageSummary]? = nil) async {
        let localeCode = effectiveLocaleCode
        let runtime = quickActionMacroRuntime
        guard !runtime.isRunningMacro else {
            showActionToast(QuickActionMacroL10n.string("macro.toast.already_running", localeCode: localeCode))
            return
        }
        let initialTargets = explicitTargets ?? quickMacroTargetMessages
        guard !initialTargets.isEmpty else {
            showActionToast(QuickActionMacroL10n.string("macro.toast.no_target", localeCode: localeCode))
            return
        }

        runtime.isRunningMacro = true
        runtime.runningMacroId = macro.id
        defer {
            runtime.isRunningMacro = false
            runtime.runningMacroId = nil
        }

        let orderedSteps = QuickActionMacroEngine.executionOrder(for: macro.steps)
        var skippedLabels: [String] = []

        for step in orderedSteps {
            let currentTargets = refreshedMacroTargets(from: initialTargets)
            switch step.kind {
            case .markRead:
                let unread = currentTargets.filter { !$0.isRead }
                if !unread.isEmpty {
                    _ = await setMessagesRead(unread, isRead: true)
                }

            case .markUnread:
                let read = currentTargets.filter(\.isRead)
                if !read.isEmpty {
                    _ = await setMessagesRead(read, isRead: false)
                }

            case .star:
                let unstarred = currentTargets.filter { !$0.isStarred }
                if !unstarred.isEmpty {
                    await toggleStar(unstarred)
                }

            case .pin:
                let unpinned = currentTargets.filter { !$0.isPinned }
                if !unpinned.isEmpty {
                    await togglePin(unpinned)
                }

            case .muteThread:
                var seenThreads = Set<String>()
                for msg in currentTargets where !msg.isMuted {
                    let tid = msg.threadId.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !tid.isEmpty, seenThreads.insert(tid).inserted {
                        await setThreadMuted(threadId: tid, muted: true)
                    }
                }

            case .applyLabel(let labelName):
                let trimmed = labelName.trimmingCharacters(in: .whitespacesAndNewlines)
                if let matched = labels.first(where: {
                    $0.name.compare(trimmed, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
                }) {
                    for msg in currentTargets where !msg.labels.contains(where: { $0.id == matched.id }) {
                        await toggleMessageLabel(messageId: msg.id, labelId: matched.id)
                    }
                } else if !trimmed.isEmpty, !skippedLabels.contains(where: {
                    $0.compare(trimmed, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
                }) {
                    skippedLabels.append(trimmed)
                }

            case .followUpDays(let days):
                for msg in currentTargets {
                    await setFollowUp(msg, days: days)
                }

            case .snoozeTomorrowMorning:
                let until = QuickActionMacroEngine.tomorrowMorningDate()
                for msg in currentTargets {
                    await snoozeMessage(msg, until: until)
                }

            case .snoozeHours(let hours):
                for msg in currentTargets {
                    await snoozeMessage(msg, hours: hours)
                }

            case .archive:
                _ = await archiveMessages(currentTargets)

            case .moveToInbox:
                await moveMessagesToInbox(currentTargets)

            case .moveToTrash:
                await deleteMessages(currentTargets)
            }
        }

        let stepCount = Int64(orderedSteps.count)
        let targetCount = Int64(initialTargets.count)
        var toastText = targetCount == 1
            ? QuickActionMacroL10n.format("macro.toast.executed_one", localeCode: localeCode, macro.name, stepCount)
            : QuickActionMacroL10n.format("macro.toast.executed_many", localeCode: localeCode, macro.name, stepCount, targetCount)

        if !skippedLabels.isEmpty {
            let missingList = skippedLabels.joined(separator: ", ")
            toastText += QuickActionMacroL10n.format("macro.toast.skipped_labels", localeCode: localeCode, missingList)
        }
        showActionToast(toastText)
    }

    private func refreshedMacroTargets(from baseline: [MessageSummary]) -> [MessageSummary] {
        baseline.map { original in
            if let live = messages.first(where: { $0.id == original.id }) {
                return live
            }
            if let detailSummary = selectedDetail?.summary, detailSummary.id == original.id {
                return detailSummary
            }
            return original
        }
    }
}
