import PlumeModels
import PlumeAppCore
import PlumeProductivityUI
import PlumeProductivityKit
import PlumeReaderKit
import PlumeReaderUI
import SwiftUI

extension MessageDetailView {
    // MARK: - Inline AI Controls, Draft Reply & Result Card

    func inlineAiCapsule(_ detail: MessageDetail) -> InlineAiCapsuleView {
        InlineAiCapsuleView(
            store: store,
            detail: detail,
            expandedTopCapsule: $expandedTopCapsule,
            showDraftReplyPopover: $showDraftReplyPopover,
            draftReplyInstruction: $draftReplyInstruction
        )
    }

    var shouldShowAiResultCard: Bool {
        readerResultPresentation.showsCard
    }

    var readerResultPresentation: ReaderResultPresentation {
        // 自动摘要只把卡片排在信头前部，用户可以继续读当前位置。
        let loadingAutomatically = store.autoSummarizeTask != nil
        let msgId = store.selectedDetail?.summary.id ?? ""
        let hasFacts = AiStructuredFactsController.shared.hasVisibleContent(for: msgId)
        let hasReasoning = ReaderAiStreamReasoningHub.shared.hasVisibleTrace(for: msgId)
        return ReaderResultPresentation(
            isOpen: store.showAiPanel,
            loading: store.aiLoading ? (store.isStreamingSummary ? .summary : .todos) : nil,
            hasError: store.aiError != nil,
            hasSummary: store.aiSummary != nil || hasFacts || hasReasoning,
            hasTodos: !store.aiTodos.isEmpty,
            isAutomatic: loadingAutomatically
        )
    }

    func aiResultCard(_ detail: MessageDetail) -> some View {
        let sections = readerResultPresentation.sections(preferred: preferredReaderResult)
        let factsCtrl = AiStructuredFactsController.shared
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 12, trailing: 12),
            elevation: .card,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(store.l("ai.title"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.accentAi)
                        if store.isStreamingSummary {
                            HStack(spacing: 4) {
                                if reduceMotion {
                                    Circle()
                                        .fill(palette.accentAi)
                                        .frame(width: 5, height: 5)
                                } else {
                                    ProgressView()
                                        .controlSize(.mini)
                                        .scaleEffect(0.68)
                                        .frame(width: 12, height: 12)
                                }
                                Text(store.l("ai.stream.generating"))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            .padding(.leading, 4)
                        }
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    HStack(spacing: 4) {
                        if store.isStreamingSummary {
                            Button {
                                store.cancelActiveSummaryStream()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "stop.fill")
                                        .font(.system(size: 8.5, weight: .semibold))
                                    Text(store.l("ai.stream.stop"))
                                        .plumeFont(PlumeTypography.timestamp)
                                        .fontWeight(.medium)
                                }
                                .foregroundStyle(palette.accentAi)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.accentAiSoft)
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                            .help(store.l("ai.stream.stop_help"))
                            .accessibilityLabel(store.l("ai.stream.stop_help"))
                        }

                        if !store.aiLoading && (store.aiSummary != nil || !store.aiTodos.isEmpty) {
                            PlumeIconButton(
                                systemImage: "arrow.clockwise",
                                size: 22,
                                iconSize: 10.5,
                                helpText: store.l("ai.summarize"),
                                accessibilityLabelText: store.l("ai.summarize")
                            ) {
                                Task { await store.runAiSummarize() }
                            }
                        }

                        PlumeIconButton(
                            systemImage: "square.and.pencil",
                            isDisabled: store.aiLoading && !store.isStreamingSummary,
                            size: 22,
                            iconSize: 11,
                            helpText: "\(store.l("ai.draft_reply")) (⌥⌘R)",
                            accessibilityLabelText: store.l("ai.draft_reply")
                        ) {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                expandedTopCapsule = .ai
                            }
                            showDraftReplyPopover = true
                        }

                        PlumeIconButton(
                            systemImage: "xmark",
                            size: 22,
                            iconSize: 10,
                            helpText: store.l("compose.translate.preview.close"),
                            accessibilityLabelText: store.l("compose.translate.preview.close")
                        ) {
                            store.cancelActiveSummaryStream()
                            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                                store.showAiPanel = false
                            }
                        }
                    }
                }

                ReaderAiReasoningTraceView(
                    messageId: detail.summary.id,
                    localeCode: store.effectiveLocaleCode
                )

                if store.aiLoading && !store.isStreamingSummary {
                    HStack(spacing: PlumeMetrics.space2) {
                        if reduceMotion {
                            Circle()
                                .fill(palette.accentAi)
                                .frame(width: 6, height: 6)
                        } else {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.8)
                        }
                        Text(store.l("ai.analyzing"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                } else if store.isStreamingSummary && store.aiSummary == nil {
                    Text(store.l("ai.analyzing"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                }

                if let err = store.aiError {
                    HStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.accentDanger)
                        Text(err)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentDanger)
                            .lineLimit(3)
                        Spacer(minLength: PlumeMetrics.space2)
                        PlumeSubtlePillButton(title: store.l("translation.retry")) {
                            Task { await store.runAiSummarize() }
                        }
                        PlumeIconButton(
                            systemImage: "xmark",
                            size: 22,
                            iconSize: 10,
                            helpText: store.l("compose.translate.preview.close"),
                            accessibilityLabelText: store.l("compose.translate.preview.close")
                        ) {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                store.aiError = nil
                            }
                        }
                    }
                    .padding(.horizontal, PlumeMetrics.space3 - 2)
                    .padding(.vertical, PlumeMetrics.space2)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentDangerSoft)
                    )
                }

                ForEach(sections, id: \.self) { section in
                    if section != sections.first {
                        Rectangle()
                            .fill(palette.borderSubtle)
                            .frame(height: 1)
                    }
                    switch section {
                    case .summary:
                        if let summary = store.aiSummary {
                            aiSummarySection(summary, detail: detail)
                        }
                    case .todos:
                        aiTodoSection(detail)
                    }
                }

                if factsCtrl.hasVisibleContent(for: detail.summary.id) {
                    if store.aiSummary != nil || !store.aiTodos.isEmpty {
                        Rectangle().fill(palette.borderSubtle).frame(height: 1)
                    }
                    AiStructuredFactsCardView(
                        store: store,
                        detail: detail,
                        controller: factsCtrl,
                        onAddActionTask: { addStructuredFactTask(detail: detail, title: $0, dueHint: $1, dueDate: $2) },
                        onSnoozeDeadline: { date in Task { await store.snoozeMessage(detail.summary, until: date) } },
                        onCopy: { store.copyWithToast(value: $0, label: $1) }
                    )
                }
            }
        }
    }

    private func addStructuredFactTask(detail: MessageDetail, title: String, dueHint: String?, dueDate: Date?) {
        let taskStore = activeActionTasksStore()
        let messageId = detail.summary.id
        let extracted = cachedActionTasks?.messageId == messageId
            ? (cachedActionTasks?.extracted ?? EmailActionTaskExtractor.extract(from: detail))
            : EmailActionTaskExtractor.extract(from: detail)
        let baseline = cachedActionTasks?.messageId == messageId
            ? (cachedActionTasks?.tasks ?? []) : taskStore.tasks(for: messageId, extracted: extracted)
        let updated = taskStore.addTask(
            messageId: messageId, title: title, dueHint: dueHint,
            dueDateTs: dueDate.map { Int64($0.timeIntervalSince1970) }, currentTasks: baseline
        )
        cachedActionTasks = CachedActionTasksState(messageId: messageId, extracted: extracted, tasks: updated)
        actionTasksCollapsed = false
        store.presentToast(label: AiStructuredFactsL10n.string("facts.toast.added_task", localeCode: store.effectiveLocaleCode), value: title)
    }

    private func aiSummarySection(_ summary: AiSummaryResult, detail: MessageDetail) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(summary.tldr)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)

            if !summary.bulletPoints.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(summary.bulletPoints.enumerated()), id: \.offset) { _, bp in
                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                            Circle()
                                .fill(palette.accentAi.opacity(0.75))
                                .frame(width: 4, height: 4)
                                .offset(y: -2)
                            Text(bp)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .textSelection(.enabled)
                        }
                    }
                }
            }

            if !store.isStreamingSummary {
                ReaderAiSummaryBilingualBarView(
                    store: store,
                    detail: detail,
                    summary: summary
                )
            }
        }
    }

    private func aiTodoSection(_ detail: MessageDetail) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(store.l("ai.action_items"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)

            ForEach(store.aiTodos) { todo in
                HStack(alignment: .center, spacing: 7) {
                    Image(systemName: "checklist")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(todo.task)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    if let due = todo.dueHint, !due.isEmpty {
                        Text(due)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .fill(palette.accentAiSoft)
                            )
                            .fixedSize()
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 2) {
                        PlumeIconButton(
                            systemImage: "clock",
                            size: 20,
                            iconSize: 10,
                            helpText: store.l("ai.todo.snooze_help"),
                            accessibilityLabelText: store.l("ai.todo.snooze_help")
                        ) {
                            let snoozeUntil = AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: todo.dueHint)
                            Task { await store.snoozeMessage(detail.summary, until: snoozeUntil) }
                        }
                        PlumeIconButton(
                            systemImage: "doc.on.doc",
                            size: 20,
                            iconSize: 10,
                            helpText: store.l("ai.todo.copy_help"),
                            accessibilityLabelText: store.l("ai.todo.copy_help")
                        ) {
                            let copiedText = (todo.dueHint.map { !$0.isEmpty } == true)
                                ? "\(todo.task) (\(todo.dueHint!))"
                                : todo.task
                            store.copyWithToast(value: copiedText, label: store.l("toast.copied_todo"))
                        }
                    }
                }
            }
        }
    }
}
