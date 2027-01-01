import PlumeModels
import PlumeAppCore
import PlumeProductivityUI
import PlumeProductivityKit
import SwiftUI

extension MessageDetailView {
    struct CachedActionTasksState {
        let messageId: String
        var extracted: [EmailActionTask]
        var tasks: [EmailActionTask]
    }

    var isEffectiveDemoModeForActionTasks: Bool {
        store.isDemoMode || store.launchDemoMode
    }

    func activeActionTasksStore() -> EmailActionTaskStore {
        let expectedURL = EmailActionTaskStore.defaultStorageURL(isDemoMode: isEffectiveDemoModeForActionTasks)
        if let existing = actionTasksStore, existing.storageURL == expectedURL {
            return existing
        }
        return EmailActionTaskStore(storageURL: expectedURL)
    }

    func ensureActionTasksStoreInitialized() {
        let expectedURL = EmailActionTaskStore.defaultStorageURL(isDemoMode: isEffectiveDemoModeForActionTasks)
        if actionTasksStore?.storageURL != expectedURL {
            actionTasksStore = EmailActionTaskStore(storageURL: expectedURL)
            cachedActionTasks = nil
        }
    }

    func refreshActionTasks(for detail: MessageDetail?) {
        ensureActionTasksStoreInitialized()
        actionTaskExportFeedback = nil
        isExportingActionTasks = false

        guard let detail, !isDraftDetail(detail) else {
            cachedActionTasks = nil
            return
        }
        if cachedActionTasks?.messageId == detail.summary.id {
            return
        }
        let extracted = EmailActionTaskExtractor.extract(from: detail)
        let merged = activeActionTasksStore().tasks(for: detail.summary.id, extracted: extracted)
        cachedActionTasks = CachedActionTasksState(
            messageId: detail.summary.id,
            extracted: extracted,
            tasks: merged
        )
    }

    func resolvedActionTasksState(for detail: MessageDetail) -> CachedActionTasksState? {
        guard !isDraftDetail(detail),
              let cached = cachedActionTasks,
              cached.messageId == detail.summary.id else {
            return nil
        }
        return cached
    }

    func shouldShowActionTasksCard(for detail: MessageDetail) -> Bool {
        guard let state = resolvedActionTasksState(for: detail) else { return false }
        let hasDismissed = activeActionTasksStore().hasDismissedExtracted(for: detail.summary.id)
        return !state.tasks.isEmpty || hasDismissed
    }

    @ViewBuilder
    func actionTasksCardSection(_ detail: MessageDetail) -> some View {
        if let state = resolvedActionTasksState(for: detail), shouldShowActionTasksCard(for: detail) {
            let taskStore = activeActionTasksStore()
            let messageId = detail.summary.id
            let hasDismissed = taskStore.hasDismissedExtracted(for: messageId)

            EmailActionTasksCardView(
                store: store,
                messageId: messageId,
                tasks: state.tasks,
                hasDismissedExtracted: hasDismissed,
                isCollapsed: $actionTasksCollapsed,
                isExporting: isExportingActionTasks,
                exportFeedback: actionTaskExportFeedback,
                onToggleTask: { taskId in
                    let updated = taskStore.toggleCompleted(
                        messageId: messageId,
                        taskId: taskId,
                        currentTasks: state.tasks
                    )
                    updateCachedActionTasks(messageId: messageId, extracted: state.extracted, tasks: updated)
                },
                onAddTask: { title in
                    let updated = taskStore.addTask(
                        messageId: messageId,
                        title: title,
                        currentTasks: state.tasks
                    )
                    updateCachedActionTasks(messageId: messageId, extracted: state.extracted, tasks: updated)
                },
                onDeleteTask: { taskId in
                    let updated = taskStore.deleteTask(
                        messageId: messageId,
                        taskId: taskId,
                        currentTasks: state.tasks
                    )
                    updateCachedActionTasks(messageId: messageId, extracted: state.extracted, tasks: updated)
                },
                onRestoreExtracted: {
                    let restored = taskStore.resetExtracted(
                        messageId: messageId,
                        extracted: state.extracted
                    )
                    updateCachedActionTasks(messageId: messageId, extracted: state.extracted, tasks: restored)
                },
                onExportToReminders: {
                    exportActionTasksToReminders(detail: detail, state: state, taskStore: taskStore)
                },
                onCopyMarkdown: {
                    let markdown = EmailActionTaskExtractor.exportMarkdownChecklist(
                        subject: detail.summary.subject,
                        messageId: detail.summary.id,
                        accountId: detail.summary.accountId,
                        tasks: state.tasks
                    )
                    let toastLabel = EmailActionTaskL10n.string(
                        "action_tasks.toast.copied_markdown",
                        localeCode: store.effectiveLocaleCode
                    )
                    store.copyWithToast(value: markdown, label: toastLabel)
                },
                onDismissFeedback: {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        actionTaskExportFeedback = nil
                    }
                }
            )
            .padding(.horizontal, PlumeMetrics.space6)
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
        }
    }

    private func updateCachedActionTasks(
        messageId: String,
        extracted: [EmailActionTask],
        tasks: [EmailActionTask]
    ) {
        if cachedActionTasks?.messageId == messageId {
            cachedActionTasks = CachedActionTasksState(
                messageId: messageId,
                extracted: extracted,
                tasks: tasks
            )
        }
    }

    private func exportActionTasksToReminders(
        detail: MessageDetail,
        state: CachedActionTasksState,
        taskStore: EmailActionTaskStore
    ) {
        guard !isExportingActionTasks else { return }
        let targetIds = Set(
            state.tasks
                .filter { !$0.isCompleted && !$0.exportedToReminders }
                .map(\.id)
        )
        guard !targetIds.isEmpty else {
            actionTaskExportFeedback = .exported(count: 0)
            return
        }

        isExportingActionTasks = true
        let bridge = AppleRemindersBridge()
        let senderDisplay = detail.summary.from.displayLabel

        Task { @MainActor in
            let result = await bridge.exportTasks(
                state.tasks,
                subject: detail.summary.subject,
                senderDisplay: senderDisplay,
                messageId: detail.summary.id,
                accountId: detail.summary.accountId,
                isDemoMode: isEffectiveDemoModeForActionTasks
            )
            guard store.selectedDetail?.summary.id == detail.summary.id else {
                isExportingActionTasks = false
                return
            }

            switch result {
            case .exported(let count), .demoSimulated(let count):
                if count > 0 {
                    let current = cachedActionTasks?.tasks ?? state.tasks
                    let updated = taskStore.markExported(
                        messageId: detail.summary.id,
                        taskIds: targetIds,
                        currentTasks: current
                    )
                    updateCachedActionTasks(
                        messageId: detail.summary.id,
                        extracted: state.extracted,
                        tasks: updated
                    )
                }
            case .permissionDenied, .unavailable:
                break
            }

            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isExportingActionTasks = false
                actionTaskExportFeedback = result
            }
        }
    }
}
