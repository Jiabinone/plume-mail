import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

/// Tiered Focus Catch-Up & Batch Triage deck inside `FocusModePopoverView`.
/// Separates held notifications into Priority (VIP / Needs Reply / Starred) and Regular,
/// provides inline per-row actions (Mark Read, Archive, Snooze 1h, Open), AI bilingual briefing,
/// and one-click batch catch-up (Mark All Read, Archive Regular, Clear, or Studio Release Plan).
struct FocusHeldTriageSectionView: View {
    @Bindable var controller: FocusModeController
    @Bindable var store: AppStore
    let localeCode: String
    let onOpenMessage: (String) -> Void

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.openSettings) var openSettings

    @State var activeFilter: FocusCatchUpFilter = .all
    @State var isProcessingBatch: Bool = false
    @State var processingRowIds: Set<String> = []
    @State var feedbackMessage: String? = nil
    @State var feedbackClearTask: Task<Void, Never>? = nil

    @State var aiBrief: FocusAiCatchUpBrief? = nil
    @State var isLoadingAiBrief: Bool = false
    @State var aiBriefError: String? = nil
    @State var aiTargetLanguage: TranslationTargetLanguage
    @State var isAiDrawerExpanded: Bool = false
    @State var showAiTriageSheet: Bool = false
    @State var aiLoadTask: Task<Void, Never>? = nil

    init(
        controller: FocusModeController,
        store: AppStore,
        localeCode: String,
        onOpenMessage: @escaping (String) -> Void
    ) {
        self.controller = controller
        self.store = store
        self.localeCode = localeCode
        self.onOpenMessage = onOpenMessage
        _aiTargetLanguage = State(
            initialValue: FocusCatchUpAiEngine.defaultTargetLanguage(for: localeCode)
        )
    }

    func lc(_ key: String) -> String {
        FocusCatchUpL10n.string(key, localeCode: localeCode)
    }

    func lcf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = FocusCatchUpL10n.resolvedLocaleCode(from: localeCode)
        let template = FocusCatchUpL10n.string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }

    var vipAddresses: Set<String> {
        Set(
            store.senderPreferences
                .filter { $0.isVip == true }
                .map { SenderPreference.normalizedAddress($0.senderAddr) }
        )
    }

    var knownMessages: [MessageSummary] {
        var combined: [MessageSummary] = []
        var seen: Set<String> = []
        for msg in store.messages {
            if seen.insert(msg.id).inserted {
                combined.append(msg)
            }
        }
        for msg in store.recentUnreadMessages {
            if seen.insert(msg.id).inserted {
                combined.append(msg)
            }
        }
        if let detail = store.selectedDetail, seen.insert(detail.summary.id).inserted {
            combined.append(detail.summary)
        }
        return combined
    }

    var classifiedItems: [FocusCatchUpItem] {
        FocusCatchUpEngine.classify(
            records: controller.heldNotifications,
            messages: knownMessages,
            vipAddresses: vipAddresses
        )
    }

    var summary: FocusCatchUpSummary {
        FocusCatchUpEngine.summarize(classifiedItems)
    }

    var visibleItems: [FocusCatchUpItem] {
        FocusCatchUpEngine.filter(classifiedItems, by: activeFilter)
    }

    var cardFill: Color {
        palette.isDark ? palette.surfaceSubtle : palette.surfaceCard
    }

    var cardBorder: Color {
        palette.isDark ? palette.borderSubtle : palette.borderStrong
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
            sectionHeader

            if !summary.isEmpty {
                filterPillBar
                batchActionBar
                if isAiDrawerExpanded {
                    aiCatchUpDrawerSlot
                }
            }

            if summary.isEmpty {
                emptyStateCard
            } else if visibleItems.isEmpty {
                filteredEmptyCard
            } else {
                ScrollView {
                    VStack(spacing: PlumeMetrics.space1) {
                        ForEach(visibleItems) { item in
                            FocusHeldTriageRowView(
                                item: item,
                                bilingualGloss: aiBrief?.assessment(for: item.id)?.bilingualSubjectGloss,
                                localeCode: localeCode,
                                isBusy: isProcessingBatch || processingRowIds.contains(item.id),
                                onOpen: {
                                    controller.removeHeldNotification(id: item.id)
                                    onOpenMessage(item.id)
                                },
                                onMarkRead: {
                                    Task { await markSingleRead(item) }
                                },
                                onArchive: {
                                    Task { await archiveSingle(item) }
                                },
                                onSnoozeOneHour: {
                                    Task { await snoozeSingleOneHour(item) }
                                }
                            )
                        }
                    }
                }
                .frame(maxHeight: 204)
            }
        }
        .task(id: store.messages.count) {
            controller.seedDemoHeldIfNeeded(
                messages: knownMessages,
                isDemoMode: store.isDemoMode || store.launchDemoMode,
                localeCode: localeCode
            )
        }
        .sheet(isPresented: $showAiTriageSheet) {
            aiTriageStudioSheet
        }
        .onDisappear {
            aiLoadTask?.cancel()
        }
    }

    // MARK: - Subviews

    private var sectionHeader: some View {
        HStack(spacing: PlumeMetrics.space1 + 2) {
            Text(FocusModeL10n.format("focus.held.section", localeCode: localeCode, Int64(summary.totalCount)))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)

            if !summary.isEmpty {
                Text(summary.badgeText(localeCode: localeCode))
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(summary.priorityCount > 0 ? palette.accentPrimary : palette.inkSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(
                        Capsule().fill(summary.priorityCount > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle)
                    )
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space1)

            if let feedbackMessage {
                HStack(spacing: 3) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(feedbackMessage)
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.accentSuccess)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentSuccessSoft))
                .transition(.opacity)
            } else if !summary.isEmpty {
                HStack(spacing: 6) {
                    aiCatchUpHeaderButton

                    Button(lc("catchup.batch.clear")) {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            controller.clearHeldNotifications()
                            aiBrief = nil
                            isAiDrawerExpanded = false
                            showFeedback(lc("catchup.feedback.cleared"))
                        }
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)
                    .help(lc("catchup.batch.clear_help"))
                }
            }
        }
    }

    private var filterPillBar: some View {
        HStack(spacing: 3) {
            ForEach(FocusCatchUpFilter.allCases) { filter in
                let isSelected = activeFilter == filter
                let count = summary.count(for: filter)
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        activeFilter = filter
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(filter.localizedTitle(localeCode: localeCode))
                            .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                            .lineLimit(1)
                        Text("\(count)")
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(
                                filter == .priority && count > 0
                                    ? palette.accentStar
                                    : (isSelected ? palette.accentPrimary : palette.inkTertiary)
                            )
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(
                        Capsule().fill(isSelected ? palette.surfaceCardElevated : Color.clear)
                    )
                    .overlay(
                        Capsule().strokeBorder(
                            isSelected ? cardBorder : Color.clear,
                            lineWidth: 0.8
                        )
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
        }
        .padding(2.5)
        .background(Capsule().fill(palette.surfaceSubtle))
        .overlay(Capsule().strokeBorder(cardBorder, lineWidth: 1))
    }

    private var batchActionBar: some View {
        let readTargets = FocusCatchUpEngine.markAllReadTargets(in: classifiedItems, filter: activeFilter)
        let archiveTargets = FocusCatchUpEngine.archiveRegularTargets(in: classifiedItems)

        return HStack(spacing: PlumeMetrics.space1 + 2) {
            Button {
                Task { await markAllVisibleRead(readTargets) }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "envelope.open")
                        .font(.system(size: 10.5, weight: .medium))
                    Text(lc("catchup.batch.mark_all_read"))
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(readTargets.isEmpty || isProcessingBatch)

            Button {
                Task { await archiveRegular(archiveTargets) }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "archivebox")
                        .font(.system(size: 10.5, weight: .medium))
                    Text(lc("catchup.batch.archive_regular"))
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(archiveTargets.isEmpty || isProcessingBatch)
            .help(lc("catchup.batch.archive_regular_help"))
        }
    }

    private var emptyStateCard: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(lc("catchup.empty.title"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
            Text(lc("catchup.empty.hint"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(cardFill))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(cardBorder, lineWidth: 1))
    }

    private var filteredEmptyCard: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(lc(activeFilter == .priority ? "catchup.filtered_empty.priority" : "catchup.filtered_empty.regular"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
            Spacer(minLength: PlumeMetrics.space1)
            Button(lc("catchup.filtered_empty.show_all")) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    activeFilter = .all
                }
            }
            .buttonStyle(PlumePressButtonStyle())
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.semibold)
            .foregroundStyle(palette.accentPrimary)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(cardFill))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(cardBorder, lineWidth: 1))
    }

    // MARK: - Actions

    @MainActor
    func resolveSummary(for item: FocusCatchUpItem) async -> MessageSummary? {
        if let matched = item.matchedSummary {
            return matched
        }
        return try? await store.client.readMessage(id: item.id, allowRemote: false).summary
    }

    @MainActor
    func performRowTriage(
        _ item: FocusCatchUpItem,
        feedbackKey: String,
        mutation: ([MessageSummary]) async -> Bool
    ) async {
        guard !processingRowIds.contains(item.id) else { return }
        processingRowIds.insert(item.id)
        defer { processingRowIds.remove(item.id) }

        guard let summary = await resolveSummary(for: item) else {
            if item.id.hasPrefix("demo:held:") {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    controller.removeHeldNotification(id: item.id)
                    showFeedback(lc(feedbackKey))
                }
            } else {
                showFeedback(lc("catchup.feedback.unavailable"))
            }
            return
        }

        if await mutation([summary]) {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                controller.removeHeldNotification(id: item.id)
                showFeedback(lc(feedbackKey))
            }
        }
    }

    @MainActor
    func markSingleRead(_ item: FocusCatchUpItem) async {
        await performRowTriage(item, feedbackKey: "catchup.feedback.marked_read") { summaries in
            await store.setMessagesRead(summaries, isRead: true)
        }
    }

    @MainActor
    func archiveSingle(_ item: FocusCatchUpItem) async {
        await performRowTriage(item, feedbackKey: "catchup.feedback.archived") { summaries in
            await store.archiveMessages(summaries)
        }
    }

    @MainActor
    func snoozeSingleOneHour(_ item: FocusCatchUpItem) async {
        await performRowTriage(item, feedbackKey: "catchup.feedback.snoozed_1h") { summaries in
            guard let summary = summaries.first else { return false }
            await store.snoozeMessage(summary, hours: 1)
            return true
        }
    }

    @MainActor
    func performBatchTriage(
        _ targets: [FocusCatchUpItem],
        feedbackFormatKey: String,
        mutation: ([MessageSummary]) async -> Bool
    ) async {
        guard !targets.isEmpty, !isProcessingBatch else { return }
        isProcessingBatch = true
        defer { isProcessingBatch = false }

        var resolvedSummaries: [MessageSummary] = []
        var syntheticDemoIds: Set<String> = []
        for item in targets {
            if let summary = await resolveSummary(for: item) {
                resolvedSummaries.append(summary)
            } else if item.id.hasPrefix("demo:held:") {
                syntheticDemoIds.insert(item.id)
            }
        }

        var removedIds = syntheticDemoIds
        if !resolvedSummaries.isEmpty, await mutation(resolvedSummaries) {
            removedIds.formUnion(resolvedSummaries.map(\.id))
        }

        if !removedIds.isEmpty {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                controller.removeHeldNotifications(ids: removedIds)
                showFeedback(lcf(feedbackFormatKey, Int64(removedIds.count)))
            }
        } else {
            showFeedback(lc("catchup.feedback.unavailable"))
        }
    }

    @MainActor
    func markAllVisibleRead(_ targets: [FocusCatchUpItem]) async {
        await performBatchTriage(targets, feedbackFormatKey: "catchup.feedback.marked_all_read") { summaries in
            await store.setMessagesRead(summaries, isRead: true)
        }
    }

    @MainActor
    func archiveRegular(_ targets: [FocusCatchUpItem]) async {
        await performBatchTriage(targets, feedbackFormatKey: "catchup.feedback.archived_regular") { summaries in
            await store.archiveMessages(summaries)
        }
    }

    @MainActor
    func showFeedback(_ message: String) {
        feedbackClearTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            feedbackMessage = message
        }
        feedbackClearTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                feedbackMessage = nil
            }
        }
    }
}

private struct FocusHeldTriageRowView: View {
    let item: FocusCatchUpItem
    let bilingualGloss: String?
    let localeCode: String
    let isBusy: Bool
    let onOpen: () -> Void
    let onMarkRead: () -> Void
    let onArchive: () -> Void
    let onSnoozeOneHour: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    private func lc(_ key: String) -> String {
        FocusCatchUpL10n.string(key, localeCode: localeCode)
    }

    private var subjectText: String {
        item.record.subject.isEmpty
            ? L10n.string("common.no_subject", localeCode: localeCode)
            : item.record.subject
    }

    private var cardFill: Color {
        if isHovered { return palette.surfaceHover }
        return palette.isDark ? palette.surfaceSubtle : palette.surfaceCard
    }

    private var borderStroke: Color {
        if item.tier == .priority {
            return palette.accentStar.opacity(palette.isDark ? 0.32 : 0.38)
        }
        return palette.isDark ? palette.borderSubtle : palette.borderStrong
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 5) {
                        if item.tier == .priority {
                            priorityBadge
                        }
                        Text(item.record.senderName)
                            .plumeFont(PlumeTypography.rowSenderUnread)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Spacer(minLength: PlumeMetrics.space1)
                        if !isHovered {
                            Text(relativeTimeString(for: item.record.receivedAt, localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                        }
                    }

                    Text(subjectText)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)

                    if let bilingualGloss, !bilingualGloss.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "globe")
                                .font(.system(size: 8.5, weight: .semibold))
                            Text(bilingualGloss)
                                .font(.system(size: 10.5))
                                .lineLimit(1)
                        }
                        .foregroundStyle(palette.accentAi)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if isHovered {
                HStack(spacing: 2) {
                    PlumeIconButton(
                        systemImage: "envelope.open",
                        isDisabled: isBusy,
                        size: 24,
                        iconSize: 11,
                        helpText: lc("catchup.action.mark_read"),
                        action: onMarkRead
                    )
                    PlumeIconButton(
                        systemImage: "archivebox",
                        isDisabled: isBusy,
                        size: 24,
                        iconSize: 11,
                        helpText: lc("catchup.action.archive"),
                        action: onArchive
                    )
                    PlumeIconButton(
                        systemImage: "clock",
                        isDisabled: isBusy,
                        size: 24,
                        iconSize: 11,
                        helpText: lc("catchup.action.snooze_1h"),
                        action: onSnoozeOneHour
                    )
                    PlumeIconButton(
                        systemImage: "arrow.up.right",
                        isDisabled: isBusy,
                        size: 24,
                        iconSize: 10.5,
                        helpText: lc("catchup.action.open"),
                        action: onOpen
                    )
                }
                .transition(.opacity)
            } else {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, 6.5)
        .background(shape.fill(cardFill))
        .overlay(shape.strokeBorder(borderStroke, lineWidth: 1))
        .contentShape(shape)
        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        .onHover { isHovered = $0 }
        .help(FocusModeL10n.string("focus.held.open_help", localeCode: localeCode))
    }

    @ViewBuilder
    private var priorityBadge: some View {
        let icon: String = item.isVip ? "crown.fill" : (item.needsReply ? "arrowshape.turn.up.left.fill" : "star.fill")
        let labelKey: String = item.isVip ? "catchup.badge.vip" : (item.needsReply ? "catchup.badge.needs_reply" : "catchup.badge.starred")
        let tint: Color = item.isVip || item.isStarred ? palette.accentStar : palette.accentAi
        let softBg: Color = item.isVip || item.isStarred ? palette.accentStarSoft : palette.accentAiSoft

        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 8.5, weight: .semibold))
            Text(lc(labelKey))
                .font(.system(size: 9.5, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 5)
        .padding(.vertical, 1.5)
        .background(Capsule().fill(softBg))
    }
}
