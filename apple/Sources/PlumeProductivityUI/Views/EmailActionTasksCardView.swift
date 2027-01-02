import AppKit
import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

package struct EmailActionTasksCardView: View {
    @Bindable package var store: AppStore
    package let messageId: String
    package let tasks: [EmailActionTask]
    package let hasDismissedExtracted: Bool
    @Binding package var isCollapsed: Bool
    package let isExporting: Bool
    package let exportFeedback: RemindersExportResult?
    package let onToggleTask: (String) -> Void
    package let onAddTask: (String) -> Void
    package let onDeleteTask: (String) -> Void
    package let onRestoreExtracted: () -> Void
    package let onExportToReminders: () -> Void
    package let onCopyMarkdown: () -> Void
    package let onDismissFeedback: () -> Void

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) var openSettings

    @State private var newTaskTitle: String = ""
    @State private var justCopiedMarkdown: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil
    @State private var hoveredTaskId: String? = nil

    @State var aiAnalysis: EmailTaskAiAnalysis? = nil
    @State var isAnalyzingAi: Bool = false
    @State var showAiDrawer: Bool = false
    @State var showActionTasksAiStudio: Bool = false
    @State var aiTitleFormat: EmailTaskAiTitleFormat = .bilingualPair
    @State var aiStatusMessage: String? = nil
    @State var aiErrorMessage: String? = nil
    @State var aiReplyDraft: EmailTaskAiReplyDraft? = nil
    @State var isGeneratingAiReply: Bool = false

    var localeCode: String {
        store.effectiveLocaleCode
    }

    private var completedCount: Int {
        tasks.filter(\.isCompleted).count
    }

    private var pendingExportCount: Int {
        tasks.filter { !$0.isCompleted && !$0.exportedToReminders }.count
    }

    private var allCompleted: Bool {
        !tasks.isEmpty && completedCount == tasks.count
    }

    private var cardAccent: Color {
        allCompleted ? palette.accentSuccess : palette.accentPrimary
    }


    package init(
        store: AppStore,
        messageId: String,
        tasks: [EmailActionTask],
        hasDismissedExtracted: Bool,
        isCollapsed: Binding<Bool>,
        isExporting: Bool,
        exportFeedback: RemindersExportResult?,
        onToggleTask: @escaping (String) -> Void,
        onAddTask: @escaping (String) -> Void,
        onDeleteTask: @escaping (String) -> Void,
        onRestoreExtracted: @escaping () -> Void,
        onExportToReminders: @escaping () -> Void,
        onCopyMarkdown: @escaping () -> Void,
        onDismissFeedback: @escaping () -> Void
    ) {
        self.store = store
        self.messageId = messageId
        self.tasks = tasks
        self.hasDismissedExtracted = hasDismissedExtracted
        self._isCollapsed = isCollapsed
        self.isExporting = isExporting
        self.exportFeedback = exportFeedback
        self.onToggleTask = onToggleTask
        self.onAddTask = onAddTask
        self.onDeleteTask = onDeleteTask
        self.onRestoreExtracted = onRestoreExtracted
        self.onExportToReminders = onExportToReminders
        self.onCopyMarkdown = onCopyMarkdown
        self.onDismissFeedback = onDismissFeedback
    }

    package var body: some View {
        if isCollapsed {
            collapsedSummary
        } else {
            expandedCard
        }
    }

    // 收起时整行都能展开，避免窄窗里导出按钮和任务文字争抢空间。
    private var collapsedSummary: some View {
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isCollapsed = false
            }
        } label: {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: allCompleted ? "checkmark.circle.fill" : "checklist")
                    .foregroundStyle(cardAccent)
                    .accessibilityHidden(true)
                Text(EmailActionTaskL10n.string("action_tasks.card.title", localeCode: localeCode))
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize()
                if !tasks.isEmpty {
                    Text(EmailActionTaskL10n.format(
                        "action_tasks.progress.badge", localeCode: localeCode,
                        Int64(completedCount), Int64(tasks.count)
                    ))
                    .monospacedDigit()
                    .foregroundStyle(cardAccent)
                    .fixedSize()
                }
                if let task = tasks.first(where: { !$0.isCompleted }) {
                    Text(task.title)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .accessibilityHidden(true)
            }
            .plumeFont(PlumeTypography.caption)
            .padding(.horizontal, PlumeMetrics.space3)
            .frame(minHeight: 32)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(EmailActionTaskL10n.string("action_tasks.action.expand", localeCode: localeCode))
        .accessibilityHint(EmailActionTaskL10n.string("action_tasks.action.expand", localeCode: localeCode))
    }

    private var expandedCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 11, trailing: 14),
            elevation: .card,
            accentBarColor: cardAccent,
            tint: cardAccent
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                headerRow

                if !tasks.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(tasks) { task in
                            taskRow(task)
                        }
                    }
                }

                inlineAddRow

                aiActionTasksDrawerSection

                if let exportFeedback {
                    feedbackBanner(exportFeedback)
                        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                }
            }
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
            justCopiedMarkdown = false
        }
        .sheet(isPresented: $showActionTasksAiStudio) {
            aiStudioSheetContent
        }
        .onChange(of: messageId) { _, _ in
            resetAiStateForMessageChange()
        }
        .onChange(of: tasks) { _, newTasks in
            syncAiChecklistMembership(with: newTasks)
        }
    }

    // MARK: - Header Row

    private var headerRow: some View {
        HStack(spacing: 7) {
            HStack(spacing: 4.5) {
                Image(systemName: "checklist")
                    .font(.system(size: 10, weight: .semibold))
                Text(EmailActionTaskL10n.string("action_tasks.card.title", localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .foregroundStyle(cardAccent)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(cardAccent.opacity(palette.isDark ? 0.20 : 0.12)))
            .fixedSize(horizontal: true, vertical: false)

            if !tasks.isEmpty {
                let badgeText = EmailActionTaskL10n.format(
                    "action_tasks.progress.badge",
                    localeCode: localeCode,
                    Int64(completedCount),
                    Int64(tasks.count)
                )
                Text(badgeText)
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(allCompleted ? palette.accentSuccess : palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule().fill(allCompleted ? palette.accentSuccessSoft : palette.surfaceSubtle)
                    )
                    .fixedSize(horizontal: true, vertical: false)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 4) {
                aiHeaderButton

                let exportTitle = EmailActionTaskL10n.string(
                    isExporting ? "action_tasks.action.exporting" : "action_tasks.action.export_reminders",
                    localeCode: localeCode
                )
                ViewThatFits(in: .horizontal) {
                    PlumeSubtlePillButton(
                        title: exportTitle,
                        systemImage: "bell.badge",
                        prominentTint: pendingExportCount > 0 ? palette.accentPrimary : nil,
                        horizontalPadding: 8,
                        isLoading: isExporting,
                        isDisabled: pendingExportCount == 0,
                        action: onExportToReminders
                    )
                    .fixedSize(horizontal: true, vertical: false)

                    PlumeIconButton(
                        systemImage: isExporting ? "hourglass" : "bell.badge",
                        isDisabled: isExporting || pendingExportCount == 0,
                        size: 22,
                        iconSize: 11,
                        helpText: exportTitle,
                        accessibilityLabelText: exportTitle,
                        action: onExportToReminders
                    )
                }

                PlumeIconButton(
                    systemImage: justCopiedMarkdown ? "checkmark" : "doc.on.doc",
                    isActive: justCopiedMarkdown,
                    activeTint: palette.accentSuccess,
                    size: 22,
                    iconSize: 10,
                    helpText: EmailActionTaskL10n.string("action_tasks.action.copy_markdown", localeCode: localeCode),
                    accessibilityLabelText: EmailActionTaskL10n.string("action_tasks.action.copy_markdown", localeCode: localeCode)
                ) {
                    triggerCopyMarkdown()
                }

                if hasDismissedExtracted {
                    PlumeIconButton(
                        systemImage: "arrow.counterclockwise",
                        size: 22,
                        iconSize: 10,
                        helpText: EmailActionTaskL10n.string("action_tasks.action.restore_suggestions", localeCode: localeCode),
                        accessibilityLabelText: EmailActionTaskL10n.string("action_tasks.action.restore_suggestions", localeCode: localeCode)
                    ) {
                        onRestoreExtracted()
                    }
                }

                PlumeIconButton(
                    systemImage: "chevron.up",
                    size: 22,
                    iconSize: 10,
                    helpText: EmailActionTaskL10n.string(
                        "action_tasks.action.collapse",
                        localeCode: localeCode
                    ),
                    accessibilityLabelText: EmailActionTaskL10n.string(
                        "action_tasks.action.collapse",
                        localeCode: localeCode
                    )
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isCollapsed = true
                    }
                }
            }
        }
    }

    // MARK: - Task Row

    private func taskRow(_ task: EmailActionTask) -> some View {
        let isHovered = hoveredTaskId == task.id
        return HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    onToggleTask(task.id)
                }
            } label: {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(task.isCompleted ? palette.accentSuccess : palette.inkSecondary)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.92))
            .focusEffectDisabled()
            .accessibilityLabel("\(EmailActionTaskL10n.string("action_tasks.action.toggle_task", localeCode: localeCode)): \(task.title)")

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .plumeFont(PlumeTypography.callout)
                    .strikethrough(task.isCompleted, color: palette.inkTertiary)
                    .foregroundStyle(task.isCompleted ? palette.inkTertiary : palette.inkPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                let hasDueHint = task.dueHint.map { !$0.isEmpty } ?? false
                if hasDueHint || task.exportedToReminders {
                    HStack(spacing: 5) {
                        if let dueHint = task.dueHint, !dueHint.isEmpty {
                            HStack(spacing: 3.5) {
                                Image(systemName: "clock")
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text(dueHint)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(task.isCompleted ? palette.inkTertiary : palette.accentWarning)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(
                                Capsule().fill(task.isCompleted ? palette.surfaceSubtle : palette.accentWarningSoft)
                            )
                            .fixedSize(horizontal: true, vertical: false)
                        }

                        if task.exportedToReminders {
                            HStack(spacing: 3) {
                                Image(systemName: "bell.fill")
                                    .font(.system(size: 9, weight: .semibold))
                                Text(EmailActionTaskL10n.string("action_tasks.badge.in_reminders", localeCode: localeCode))
                                    .font(.system(size: 10, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(palette.accentSuccess)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentSuccessSoft))
                            .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                }
            }

            PlumeIconButton(
                systemImage: "xmark",
                size: 20,
                iconSize: 9.5,
                helpText: EmailActionTaskL10n.string("action_tasks.action.delete_task", localeCode: localeCode),
                accessibilityLabelText: "\(EmailActionTaskL10n.string("action_tasks.action.delete_task", localeCode: localeCode)): \(task.title)"
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    onDeleteTask(task.id)
                }
            }
            .opacity(isHovered ? 1.0 : 0.45)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4.5)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(isHovered ? palette.surfaceHover : palette.surfaceSubtle.opacity(0.65))
        )
        .onHover { hovering in
            hoveredTaskId = hovering ? task.id : (hoveredTaskId == task.id ? nil : hoveredTaskId)
        }
    }

    // MARK: - Inline Quick-Add

    private var inlineAddRow: some View {
        let trimmed = newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(palette.accentPrimary)

            TextField(
                EmailActionTaskL10n.string("action_tasks.add.placeholder", localeCode: localeCode),
                text: $newTaskTitle
            )
            .textFieldStyle(.plain)
            .plumeFont(PlumeTypography.callout)
            .foregroundStyle(palette.inkPrimary)
            .onSubmit {
                submitNewTask()
            }

            if !trimmed.isEmpty {
                PlumeSubtlePillButton(
                    title: EmailActionTaskL10n.string("action_tasks.action.add_submit", localeCode: localeCode),
                    prominentTint: palette.accentPrimary,
                    horizontalPadding: 8
                ) {
                    submitNewTask()
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Feedback Banner

    private func feedbackBanner(_ result: RemindersExportResult) -> some View {
        let info = feedbackDisplay(for: result)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Image(systemName: info.icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(info.tint)
                .padding(.top, 1.5)

            Text(info.message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: PlumeMetrics.space2)

            if info.showMarkdownFallback {
                PlumeSubtlePillButton(
                    title: EmailActionTaskL10n.string("action_tasks.reminders.fallback_copy", localeCode: localeCode),
                    systemImage: "doc.on.doc",
                    horizontalPadding: 7
                ) {
                    triggerCopyMarkdown()
                }
                .fixedSize(horizontal: true, vertical: false)
            }

            PlumeIconButton(
                systemImage: "xmark",
                size: 18,
                iconSize: 9,
                accessibilityLabelText: store.l("action.close")
            ) {
                onDismissFeedback()
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(shape.fill(info.softFill))
        .overlay(shape.strokeBorder(info.tint.opacity(0.24), lineWidth: 1))
    }

    private func feedbackDisplay(
        for result: RemindersExportResult
    ) -> (icon: String, message: String, tint: Color, softFill: Color, showMarkdownFallback: Bool) {
        switch result {
        case .exported(let count):
            if count == 0 {
                return (
                    "checkmark.circle.fill",
                    EmailActionTaskL10n.string("action_tasks.reminders.none_pending", localeCode: localeCode),
                    palette.accentPrimary,
                    palette.accentPrimarySoft,
                    false
                )
            }
            return (
                "checkmark.circle.fill",
                EmailActionTaskL10n.format("action_tasks.reminders.exported", localeCode: localeCode, Int64(count)),
                palette.accentSuccess,
                palette.accentSuccessSoft,
                false
            )
        case .demoSimulated(let count):
            return (
                "sparkles",
                EmailActionTaskL10n.format("action_tasks.reminders.demo_simulated", localeCode: localeCode, Int64(count)),
                palette.accentPrimary,
                palette.accentPrimarySoft,
                false
            )
        case .permissionDenied:
            return (
                "exclamationmark.triangle.fill",
                EmailActionTaskL10n.string("action_tasks.reminders.permission_denied", localeCode: localeCode),
                palette.accentWarning,
                palette.accentWarningSoft,
                true
            )
        case .unavailable:
            return (
                "info.circle.fill",
                EmailActionTaskL10n.string("action_tasks.reminders.unavailable", localeCode: localeCode),
                palette.accentWarning,
                palette.accentWarningSoft,
                true
            )
        }
    }

    // MARK: - Actions

    private func submitNewTask() {
        let trimmed = newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            onAddTask(trimmed)
            newTaskTitle = ""
        }
    }

    private func triggerCopyMarkdown() {
        onCopyMarkdown()
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            justCopiedMarkdown = true
        }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                justCopiedMarkdown = false
            }
        }
    }
}
