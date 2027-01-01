import AppKit
import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

package struct DailyBriefingHeroProgressBar: View {
    package let progress: DailyBriefingProgress
    package let localeCode: String
    @Binding package var hideHandled: Bool
    package let copiedMarkdown: Bool
    package let onCopyMarkdown: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    package init(
        progress: DailyBriefingProgress,
        localeCode: String,
        hideHandled: Binding<Bool>,
        copiedMarkdown: Bool,
        onCopyMarkdown: @escaping () -> Void
    ) {
        self.progress = progress
        self.localeCode = localeCode
        self._hideHandled = hideHandled
        self.copiedMarkdown = copiedMarkdown
        self.onCopyMarkdown = onCopyMarkdown
    }
    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 5) {
                    Image(systemName: progress.isComplete && progress.totalCount > 0 ? "checkmark.circle.fill" : "checklist")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(progress.isComplete && progress.totalCount > 0 ? palette.accentSuccess : palette.accentAi)

                    Text(progressSummaryText)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(progress.isComplete && progress.totalCount > 0 ? palette.accentSuccess : palette.inkPrimary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(DailyBriefingActionL10n.string("briefing.deck.a11y.progress", localeCode: localeCode))
                .accessibilityValue(progressSummaryText)

                Spacer(minLength: PlumeMetrics.space2)

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        hideHandled.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: hideHandled ? "eye.slash" : "eye")
                            .font(.system(size: 10, weight: .semibold))
                        Text(DailyBriefingActionL10n.string("briefing.deck.hide_handled", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(hideHandled ? palette.inkPrimary : palette.inkSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule().fill(hideHandled ? palette.accentPrimarySoft : palette.surfaceSubtle)
                    )
                    .overlay(
                        Capsule().strokeBorder(
                            hideHandled ? palette.surfaceSelectionBorder : palette.borderSubtle,
                            lineWidth: 1
                        )
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .help(DailyBriefingActionL10n.string("briefing.deck.hide_handled_help", localeCode: localeCode))
                .fixedSize(horizontal: true, vertical: false)

                Button(action: onCopyMarkdown) {
                    HStack(spacing: 4) {
                        Image(systemName: copiedMarkdown ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(copiedMarkdown ? palette.accentSuccess : palette.inkSecondary)
                        Text(
                            DailyBriefingActionL10n.string(
                                copiedMarkdown ? "briefing.deck.copied_markdown" : "briefing.deck.copy_markdown",
                                localeCode: localeCode
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(copiedMarkdown ? palette.accentSuccess : palette.inkPrimary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule().fill(copiedMarkdown ? palette.accentSuccessSoft : palette.surfaceSubtle)
                    )
                    .overlay(
                        Capsule().strokeBorder(
                            copiedMarkdown ? palette.accentSuccess.opacity(0.45) : palette.borderSubtle,
                            lineWidth: 1
                        )
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .help(DailyBriefingActionL10n.string("briefing.deck.copy_markdown_help", localeCode: localeCode))
                .fixedSize(horizontal: true, vertical: false)
            }

            GeometryReader { proxy in
                let width = max(0, proxy.size.width)
                let fillWidth = progress.totalCount > 0 ? width * CGFloat(progress.fraction) : width
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.surfaceSubtle)
                        .frame(height: 4)
                    Capsule()
                        .fill(progress.isComplete && progress.totalCount > 0 ? palette.accentSuccess : palette.accentAi)
                        .frame(width: max(progress.handledCount > 0 ? 6 : 0, fillWidth), height: 4)
                        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: progress.handledCount)
                }
            }
            .frame(height: 4)
        }
        .padding(.top, 2)
    }

    private var progressSummaryText: String {
        if progress.isComplete && progress.totalCount > 0 {
            return DailyBriefingActionL10n.string("briefing.deck.progress_complete", localeCode: localeCode)
        }
        return DailyBriefingActionL10n.format(
            "briefing.deck.progress_count",
            localeCode: localeCode,
            Int64(progress.handledCount),
            Int64(progress.totalCount)
        )
    }
}

package struct DailyBriefingSectionBatchBar: View {
    package let section: BriefingSection
    package let handledIds: Set<String>
    package let isBatchInFlight: Bool
    package let localeCode: String
    package let onBatchAction: (DailyBriefingSectionBatchAction) -> Void

    @Environment(\.plumePalette) private var palette


    package init(
        section: BriefingSection,
        handledIds: Set<String>,
        isBatchInFlight: Bool,
        localeCode: String,
        onBatchAction: @escaping (DailyBriefingSectionBatchAction) -> Void
    ) {
        self.section = section
        self.handledIds = handledIds
        self.isBatchInFlight = isBatchInFlight
        self.localeCode = localeCode
        self.onBatchAction = onBatchAction
    }
    package var body: some View {
        let actions = DailyBriefingActionEngine.availableBatchActions(
            for: section,
            handledIds: handledIds
        )
        if actions.isEmpty {
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text(
                    DailyBriefingActionL10n.format(
                        "briefing.deck.section_cleared",
                        localeCode: localeCode,
                        Int64(section.items.count)
                    )
                )
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
            }
            .foregroundStyle(palette.accentSuccess)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(palette.accentSuccessSoft))
            .fixedSize(horizontal: true, vertical: false)
        } else {
            HStack(spacing: 5) {
                if isBatchInFlight {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.65)
                        .frame(width: 12, height: 12)
                }

                ForEach(actions, id: \.self) { action in
                    batchButton(for: action)
                }
            }
        }
    }

    private func batchButton(for action: DailyBriefingSectionBatchAction) -> some View {
        let iconName: String = switch action {
        case .markRead: "envelope.open"
        case .archive: "archivebox"
        }
        let titleKey: String = switch action {
        case .markRead: "briefing.deck.batch.mark_read"
        case .archive: "briefing.deck.batch.archive"
        }
        let helpKey: String = switch action {
        case .markRead: "briefing.deck.batch.mark_read_help"
        case .archive: "briefing.deck.batch.archive_help"
        }

        return Button {
            onBatchAction(action)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: iconName)
                    .font(.system(size: 9.5, weight: .semibold))
                Text(DailyBriefingActionL10n.string(titleKey, localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                Capsule().fill(palette.surfaceSubtle)
            )
            .overlay(
                Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(isBatchInFlight)
        .help(DailyBriefingActionL10n.string(helpKey, localeCode: localeCode))
        .fixedSize(horizontal: true, vertical: false)
    }
}

package struct DailyBriefingActionRowView: View {
    package let item: BriefingItem
    package let outcome: DailyBriefingTriageAction?
    package let isInFlight: Bool
    package let localeCode: String
    package let effectiveLocale: Locale
    package let noSubjectLabel: String
    package let urgentLabel: String
    package let onTriageAction: (DailyBriefingTriageAction) -> Void
    package let onOpenEmail: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var isHovered: Bool = false

    private var isHandled: Bool {
        outcome != nil
    }


    package init(
        item: BriefingItem,
        outcome: DailyBriefingTriageAction?,
        isInFlight: Bool,
        localeCode: String,
        effectiveLocale: Locale,
        noSubjectLabel: String,
        urgentLabel: String,
        onTriageAction: @escaping (DailyBriefingTriageAction) -> Void,
        onOpenEmail: @escaping () -> Void
    ) {
        self.item = item
        self.outcome = outcome
        self.isInFlight = isInFlight
        self.localeCode = localeCode
        self.effectiveLocale = effectiveLocale
        self.noSubjectLabel = noSubjectLabel
        self.urgentLabel = urgentLabel
        self.onTriageAction = onTriageAction
        self.onOpenEmail = onOpenEmail
    }
    package var body: some View {
        let presentation = BriefingRowPresentation(
            item: item,
            noSubjectLabel: noSubjectLabel,
            locale: effectiveLocale
        )
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2) {
                Text(item.senderName)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(isHandled ? palette.inkSecondary : palette.inkPrimary)
                    .lineLimit(1)

                Spacer(minLength: 0)

                if item.urgency == .high {
                    Text(urgentLabel)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.accentDangerSoft))
                        .overlay(
                            Capsule().strokeBorder(
                                palette.accentDanger.opacity(palette.isDark ? 0.55 : 0.45),
                                lineWidth: 1
                            )
                        )
                        .fixedSize(horizontal: true, vertical: false)
                }

                if let date = presentation.date {
                    Text(verbatim: date.compact)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: true, vertical: false)
                        .help(Text(verbatim: date.full))
                        .accessibilityLabel(Text(verbatim: date.full))
                }
            }

            Text(verbatim: presentation.subject)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(isHandled ? palette.inkSecondary : palette.inkPrimary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .help(Text(verbatim: presentation.subject))
                .accessibilityLabel(Text(verbatim: presentation.subject))

            Text(item.summary)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(isHandled ? palette.inkTertiary : palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 6) {
                if let outcome {
                    outcomeBadge(outcome)
                }

                Spacer(minLength: 4)

                if isInFlight {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.65)
                        .frame(width: 12, height: 12)
                }

                HStack(spacing: 4) {
                    quickActionIconButton(
                        action: .markRead,
                        systemImage: "envelope.open",
                        labelKey: "briefing.deck.action.mark_read",
                        isActive: outcome == .markRead
                    )
                    quickActionIconButton(
                        action: .archive,
                        systemImage: "archivebox",
                        labelKey: "briefing.deck.action.archive",
                        isActive: outcome == .archive
                    )
                    quickActionIconButton(
                        action: .star,
                        systemImage: outcome == .star ? "star.fill" : "star",
                        labelKey: "briefing.deck.action.star",
                        isActive: outcome == .star,
                        activeTint: palette.accentStar
                    )
                    quickActionIconButton(
                        action: .snoozeTomorrow,
                        systemImage: "clock",
                        labelKey: "briefing.deck.action.snooze_tomorrow",
                        isActive: outcome == .snoozeTomorrow
                    )
                }
                .opacity(isHovered || isInFlight || isHandled ? 1.0 : 0.84)

                openButton
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(isHovered ? palette.surfaceHover : palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(
                    isHandled ? palette.borderSubtle.opacity(0.6) : (isHovered ? palette.borderStrong : Color.clear),
                    lineWidth: 1
                )
        )
        .onHover { hovering in
            isHovered = hovering
        }
    }

    private func outcomeBadge(_ outcome: DailyBriefingTriageAction) -> some View {
        let tint: Color = outcome == .star ? palette.accentStar : palette.accentSuccess
        let softTint: Color = outcome == .star ? palette.accentStarSoft : palette.accentSuccessSoft
        return HStack(spacing: 4) {
            Image(systemName: outcome == .star ? "star.fill" : "checkmark")
                .font(.system(size: 9, weight: .bold))
            Text(outcome.localizedOutcome(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(softTint))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func quickActionIconButton(
        action: DailyBriefingTriageAction,
        systemImage: String,
        labelKey: String,
        isActive: Bool,
        activeTint: Color? = nil
    ) -> some View {
        let label = DailyBriefingActionL10n.string(labelKey, localeCode: localeCode)
        let resolvedTint = activeTint ?? palette.accentPrimary
        return Button {
            onTriageAction(action)
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(isActive ? resolvedTint : palette.inkSecondary)
                .frame(width: 24, height: 22)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                        .fill(isActive ? resolvedTint.opacity(palette.isDark ? 0.22 : 0.14) : palette.surfaceCard)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                        .strokeBorder(
                            isActive ? resolvedTint.opacity(0.45) : palette.borderSubtle,
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(isInFlight)
        .help(label)
        .accessibilityLabel(label)
    }

    private var openButton: some View {
        Button(action: onOpenEmail) {
            HStack(spacing: 3) {
                Text(DailyBriefingActionL10n.string("briefing.deck.action.open", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                    .fill(palette.accentPrimarySoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                    .strokeBorder(palette.surfaceSelectionBorder, lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }
}

@MainActor
package enum DailyBriefingDeckDispatch {
    package static func copyMarkdown(
        briefing: AiDailyBriefingResult,
        windowHours: Int,
        handledIds: Set<String>,
        localeCode: String,
        reduceMotion: Bool,
        copiedMarkdown: Binding<Bool>,
        copyFeedbackTask: Binding<Task<Void, Never>?>
    ) {
        let markdown = DailyBriefingActionEngine.renderMarkdownBriefing(
            briefing: briefing,
            windowHours: windowHours,
            handledIds: handledIds,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)

        copyFeedbackTask.wrappedValue?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedMarkdown.wrappedValue = true
        }
        copyFeedbackTask.wrappedValue = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                copiedMarkdown.wrappedValue = false
            }
        }
    }

    package static func performItemAction(
        _ action: DailyBriefingTriageAction,
        item: BriefingItem,
        store: AppStore,
        reduceMotion: Bool,
        handledOutcomes: Binding<[String: DailyBriefingTriageAction]>,
        inFlightIds: Binding<Set<String>>
    ) async {
        let messageId = item.messageId
        guard !messageId.isEmpty, !inFlightIds.wrappedValue.contains(messageId) else { return }
        inFlightIds.wrappedValue.insert(messageId)
        defer { inFlightIds.wrappedValue.remove(messageId) }

        let loaded = loadedSummary(for: messageId, in: store)

        switch action {
        case .markRead:
            if let loaded {
                if await store.setMessagesRead([loaded], isRead: true) {
                    markHandled(messageId, outcome: .markRead, reduceMotion: reduceMotion, handledOutcomes: handledOutcomes)
                    store.showActionToast(store.l("toast.marked_read"))
                }
            } else {
                do {
                    let updated = try await store.client.setFlags(messageId: messageId, read: true)
                    store.replaceMessage(updated)
                    store.recentUnreadMessages.removeAll { $0.id == messageId }
                    await store.refreshCounts()
                    markHandled(messageId, outcome: .markRead, reduceMotion: reduceMotion, handledOutcomes: handledOutcomes)
                    store.showActionToast(store.l("toast.marked_read"))
                } catch {
                    store.showError(error.localizedDescription)
                }
            }

        case .archive:
            if let loaded {
                if await store.archiveMessages([loaded]) {
                    markHandled(messageId, outcome: .archive, reduceMotion: reduceMotion, handledOutcomes: handledOutcomes)
                    store.showActionToast(store.l("toast.archived"))
                }
            } else {
                do {
                    _ = try await store.client.batchMoveMessages(messageIds: [messageId], toFolder: "Archive")
                    store.todayTriagedCount = store.inboxZeroProgressStore.recordTriaged(count: 1)
                    await store.refreshCounts()
                    markHandled(messageId, outcome: .archive, reduceMotion: reduceMotion, handledOutcomes: handledOutcomes)
                    store.showActionToast(store.l("toast.archived"))
                } catch {
                    store.showError(error.localizedDescription)
                }
            }

        case .star:
            do {
                let updated = try await store.client.setFlags(messageId: messageId, starred: true)
                store.replaceMessage(updated)
                await store.refreshCounts()
                markHandled(messageId, outcome: .star, reduceMotion: reduceMotion, handledOutcomes: handledOutcomes)
                store.showActionToast(
                    DailyBriefingActionL10n.string("briefing.deck.outcome.starred", localeCode: store.effectiveLocaleCode)
                )
            } catch {
                store.showError(error.localizedDescription)
            }

        case .snoozeTomorrow:
            let until = DailyBriefingActionEngine.tomorrowMorningDate()
            let untilTs = Int64(until.timeIntervalSince1970)
            let removed = store.optimisticallyRemove(ids: [messageId])
            do {
                let updated = try await store.client.snoozeMessage(messageId: messageId, untilTs: untilTs)
                if store.selection == .smart(.snoozed) {
                    store.replaceMessage(updated)
                }
                store.todayTriagedCount = store.inboxZeroProgressStore.recordTriaged(count: 1)
                await store.refreshCounts()
                markHandled(messageId, outcome: .snoozeTomorrow, reduceMotion: reduceMotion, handledOutcomes: handledOutcomes)
                store.showActionToast(store.l("toast.snoozed"))
            } catch {
                store.rollbackRemoved(removed)
                store.showError(error.localizedDescription)
            }
        }
    }

    package static func performSectionBatch(
        _ batchAction: DailyBriefingSectionBatchAction,
        section: BriefingSection,
        store: AppStore,
        reduceMotion: Bool,
        handledOutcomes: Binding<[String: DailyBriefingTriageAction]>,
        inFlightIds: Binding<Set<String>>
    ) async {
        let handledIds = Set(handledOutcomes.wrappedValue.keys)
        let candidates: [String] = switch batchAction {
        case .markRead:
            DailyBriefingActionEngine.unhandledMessageIds(in: section, handledIds: handledIds)
        case .archive:
            DailyBriefingActionEngine.archivableMessageIds(in: section, handledIds: handledIds)
        }
        let targetIds = candidates.filter { !inFlightIds.wrappedValue.contains($0) }
        guard !targetIds.isEmpty else { return }

        inFlightIds.wrappedValue.formUnion(targetIds)
        defer { inFlightIds.wrappedValue.subtract(targetIds) }

        let targetSet = Set(targetIds)

        switch batchAction {
        case .markRead:
            do {
                _ = try await store.client.batchSetFlags(messageIds: targetIds, read: true)
                for id in targetIds {
                    if var msg = loadedSummary(for: id, in: store) {
                        msg.isRead = true
                        store.replaceMessage(msg)
                    }
                }
                store.recentUnreadMessages.removeAll { targetSet.contains($0.id) }
                await store.refreshCounts()
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    for id in targetIds {
                        handledOutcomes.wrappedValue[id] = .markRead
                    }
                }
                store.showActionToast(store.l("toast.marked_read"))
            } catch {
                store.showError(error.localizedDescription)
            }

        case .archive:
            let removed = store.optimisticallyRemove(ids: targetSet)
            do {
                _ = try await store.client.batchMoveMessages(messageIds: targetIds, toFolder: "Archive")
                store.todayTriagedCount = store.inboxZeroProgressStore.recordTriaged(count: targetIds.count)
                await store.refreshCounts()
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    for id in targetIds {
                        handledOutcomes.wrappedValue[id] = .archive
                    }
                }
                store.showActionToast(store.l("toast.archived"))
            } catch {
                store.rollbackRemoved(removed)
                store.showError(error.localizedDescription)
            }
        }
    }

    private static func loadedSummary(for messageId: String, in store: AppStore) -> MessageSummary? {
        if let match = store.messages.first(where: { $0.id == messageId }) {
            return match
        }
        if store.selectedDetail?.summary.id == messageId {
            return store.selectedDetail?.summary
        }
        return nil
    }

    private static func markHandled(
        _ messageId: String,
        outcome: DailyBriefingTriageAction,
        reduceMotion: Bool,
        handledOutcomes: Binding<[String: DailyBriefingTriageAction]>
    ) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            handledOutcomes.wrappedValue[messageId] = outcome
        }
    }
}
