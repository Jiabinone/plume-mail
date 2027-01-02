import AppKit
import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Distraction-free, keyboard-first Inbox Zero Speed-Triage Deck (`⇧⌘I`).
package struct TriageSprintSheetView: View {
    @Bindable package var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var session: TriageSprintSession
    @State var candidatePool: [MessageSummary] = []
    @State var previewBodyById: [String: String] = [:]
    @State private var cachedDetailById: [String: MessageDetail] = [:]
    @State private var isLoadingPool: Bool = false
    @State var isApplyingAction: Bool = false
    @State private var showSnoozePicker: Bool = false
    @State private var inlineFeedback: String? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil
    @State private var keyMonitor: Any? = nil
    @State var aiCopilotEnabled: Bool
    @State var sortMode: TriageSprintSortMode = .chronological
    @State var aiStatesByMessageId: [String: TriageSprintAiLoadState] = [:]
    @State var aiPrefetchTasks: [String: Task<Void, Never>] = [:]

    package init(store: AppStore) {
        self.store = store
        let initialPool = Self.mergeCandidateMessages(
            primary: store.messages,
            secondary: store.recentUnreadMessages
        )
        let vip = Self.vipAddressSet(from: store)
        let scope = TriageSprintEngine.recommendedInitialScope(messages: initialPool, vipAddresses: vip)
        _candidatePool = State(initialValue: initialPool)
        _session = State(initialValue: TriageSprintSession(messages: initialPool, scope: scope, vipAddresses: vip))
        _aiCopilotEnabled = State(initialValue: store.settings.ai.enabled || store.isDemoMode || store.launchDemoMode)
    }

    var localeCode: String { store.effectiveLocaleCode }
    var vipAddresses: Set<String> { Self.vipAddressSet(from: store) }
    private var currentCardTaskKey: String {
        "\(session.currentMessage?.id ?? "none")|\(aiCopilotEnabled)|\(localeCode)"
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            if !session.isComplete && !session.queue.isEmpty {
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                copilotControlBar
            }
            progressTrack
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            Group {
                if session.queue.isEmpty {
                    emptyScopeView
                } else if session.isComplete {
                    completionSummaryView
                } else if let current = session.currentMessage {
                    activeDeckView(for: current)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasDetail)

            if !session.isComplete, !session.queue.isEmpty {
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                actionBar
            }
        }
        .frame(width: 780, height: 620)
        .background(palette.canvasDetail)
        .task { await loadExpandedCandidatePool() }
        .task(id: currentCardTaskKey) {
            if let current = session.currentMessage {
                await loadPreviewDetailIfNeeded(for: current)
                if aiCopilotEnabled {
                    await ensureAiAdvice(for: current, forceRefresh: false)
                    scheduleNextCardPrefetch()
                }
            }
        }
        .onAppear { installKeyMonitor() }
        .onDisappear {
            feedbackTask?.cancel()
            aiPrefetchTasks.values.forEach { $0.cancel() }
            aiPrefetchTasks.removeAll()
            removeKeyMonitor()
        }
    }

    // MARK: - Header & Progress Track

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1))
                Image(systemName: "bolt.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 1) {
                Text(l("sprint.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1).truncationMode(.tail)
                Text(l("sprint.subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1).truncationMode(.tail)
            }
            .layoutPriority(0)

            Spacer(minLength: PlumeMetrics.space2)
            scopeSegmentedControl
            if !session.queue.isEmpty { progressAndPacePills }

            if !session.isComplete && !session.queue.isEmpty {
                compactPillButton(title: l("sprint.finish"), isPrimary: false, verticalPadding: 5, horizontalPadding: 9) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        showSnoozePicker = false
                        session.finishEarly()
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
            }

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("sprint.close"),
                accessibilityLabelText: l("sprint.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var scopeSegmentedControl: some View {
        HStack(spacing: 2) {
            ForEach(TriageSprintScope.allCases) { scope in
                let isSelected = session.scope == scope
                Button { switchScope(to: scope) } label: {
                    Text(scope.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.surfaceCardElevated : .clear))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.borderSubtle : .clear, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
        }
        .padding(2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
        .fixedSize(horizontal: true, vertical: false)
    }

    private var progressAndPacePills: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let metrics = session.summary(now: context.date)
            let paceText = TriageSprintEngine.formatPace(seconds: metrics.averageSecondsPerEmail)
            HStack(spacing: PlumeMetrics.space1 + 2) {
                Text(TriageSprintL10n.format("sprint.progress", localeCode: localeCode, Int64(session.displayCardPosition), Int64(session.totalCount)))
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(palette.accentPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.accentPrimarySoft))

                if metrics.processedCount > 0 {
                    Text(TriageSprintL10n.format("sprint.pace_pill", localeCode: localeCode, paceText))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(palette.surfaceSubtle))
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var progressTrack: some View {
        GeometryReader { geo in
            let fraction = session.queue.isEmpty ? 0 : (session.isComplete ? 1.0 : session.progressFraction)
            ZStack(alignment: .leading) {
                Rectangle().fill(palette.surfaceSubtle)
                Rectangle()
                    .fill(session.isComplete ? palette.accentSuccess : palette.accentPrimary)
                    .frame(width: max(0, geo.size.width * fraction))
                    .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: fraction)
            }
        }
        .frame(height: 3)
    }

    // MARK: - Active Deck Card & Bottom Action Bar

    private func activeDeckView(for msg: MessageSummary) -> some View {
        let isVip = isMessageVip(msg)
        let accountName = store.accounts.first(where: { $0.id == msg.accountId })?.displayName
        let bodyText = TriageSprintEngine.sanitizedPreviewBody(textBody: previewBodyById[msg.id], snippet: msg.snippet)

        return TriageSprintDeckCardView(
            message: msg,
            nextMessage: session.nextMessage,
            accountName: accountName,
            isVip: isVip,
            bodyText: bodyText,
            inlineFeedback: inlineFeedback,
            remainingCount: session.remainingCount,
            localeCode: localeCode,
            aiCopilotEnabled: aiCopilotEnabled,
            aiState: aiStatesByMessageId[msg.id] ?? .idle,
            availableLabels: store.labels,
            onToggleStar: { Task { await handleToggleStar() } },
            onAcceptAiAction: { advice in Task { await handleAcceptAiRecommendation(advice) } },
            onApplySuggestedLabel: { name in Task { await handleApplySuggestedLabel(name) } },
            onRefreshAi: { Task { await ensureAiAdvice(for: msg, forceRefresh: true) } }
        )
    }

    private var actionBar: some View {
        TriageSprintActionBarView(
            isStarred: session.currentMessage?.isStarred == true,
            canUndo: session.canUndo,
            isApplyingAction: isApplyingAction,
            localeCode: localeCode,
            showSnoozePicker: $showSnoozePicker,
            onAction: { kind in Task { await handleActionKind(kind) } },
            onSnoozePreset: { preset in Task { await performSnooze(preset: preset) } }
        )
    }

    // MARK: - Empty Scope & Completion Scorecard

    private var emptyScopeView: some View {
        let (titleKey, subtitleKey): (String, String) = switch session.scope {
        case .unread: ("sprint.empty.unread.title", "sprint.empty.unread.subtitle")
        case .needsReply: ("sprint.empty.needs_reply.title", "sprint.empty.needs_reply.subtitle")
        case .recent: ("sprint.empty.recent.title", "sprint.empty.recent.subtitle")
        }
        let recentExists = !TriageSprintEngine.buildQueue(messages: candidatePool, scope: .recent, vipAddresses: vipAddresses).isEmpty

        return VStack(spacing: PlumeMetrics.space4) {
            Spacer()
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusLg).fill(palette.accentSuccessSoft).frame(width: 54, height: 54)
                Image(systemName: session.scope == .recent ? "tray" : "checkmark.seal.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(session.scope == .recent ? palette.inkSecondary : palette.accentSuccess)
            }
            VStack(spacing: 6) {
                Text(l(titleKey)).plumeFont(PlumeTypography.windowTitle).foregroundStyle(palette.inkPrimary)
                Text(l(subtitleKey)).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 380)
            }
            HStack(spacing: PlumeMetrics.space2) {
                if session.scope != .recent && recentExists {
                    compactPillButton(title: l("sprint.empty.switch_recent"), isPrimary: true) { switchScope(to: .recent) }
                }
                compactPillButton(title: l("sprint.summary.done"), isPrimary: false) { dismiss() }
            }
            Spacer()
        }
        .padding(PlumeMetrics.space5)
    }

    private var completionSummaryView: some View {
        let metrics = session.summary()
        let clearedAll = !session.isFinishedEarly
        let paceString = TriageSprintEngine.formatPace(seconds: metrics.averageSecondsPerEmail)
        let durationString = TriageSprintEngine.formatDuration(seconds: metrics.elapsedSeconds, localeCode: localeCode)

        return VStack(spacing: PlumeMetrics.space4) {
            Spacer()
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusLg).fill(palette.accentSuccessSoft).frame(width: 56, height: 56)
                Image(systemName: clearedAll ? "checkmark.seal.fill" : "flag.checkered")
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
            }
            VStack(spacing: 4) {
                Text(l(clearedAll ? "sprint.summary.title_cleared" : "sprint.summary.title_finished")).plumeFont(PlumeTypography.detailSubject).foregroundStyle(palette.inkPrimary)
                Text(l(clearedAll ? "sprint.summary.subtitle_cleared" : "sprint.summary.subtitle_finished")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
            }
            HStack(spacing: PlumeMetrics.space3) {
                heroMetricCard(title: l("sprint.summary.stat.processed"), value: "\(metrics.processedCount)", tint: palette.accentPrimary)
                heroMetricCard(title: l("sprint.summary.stat.duration"), value: durationString, tint: palette.accentAi)
                heroMetricCard(title: l("sprint.summary.stat.pace"), value: paceString, tint: palette.accentSuccess)
            }
            .frame(maxWidth: 500)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: PlumeMetrics.space2) {
                breakdownChip(label: l("sprint.summary.stat.archived"), count: metrics.archivedCount, icon: "archivebox")
                breakdownChip(label: l("sprint.summary.stat.marked_read"), count: metrics.markedReadCount, icon: "envelope.open")
                breakdownChip(label: l("sprint.summary.stat.snoozed"), count: metrics.snoozedCount, icon: "clock")
                breakdownChip(label: l("sprint.summary.stat.deleted"), count: metrics.deletedCount, icon: "trash")
                breakdownChip(label: l("sprint.summary.stat.starred"), count: metrics.starredCount, icon: "star.fill")
                breakdownChip(label: l("sprint.summary.stat.skipped"), count: metrics.skippedCount, icon: "forward.frame")
            }
            .frame(maxWidth: 500)

            HStack(spacing: PlumeMetrics.space3) {
                compactPillButton(title: l("sprint.summary.restart"), isPrimary: false) { restartSprint() }
                compactPillButton(title: l("sprint.summary.done"), isPrimary: true, horizontalPadding: PlumeMetrics.space5) { dismiss() }
            }
            .padding(.top, PlumeMetrics.space1)
            Spacer()
        }
        .padding(PlumeMetrics.space5)
    }

    private func heroMetricCard(title: String, value: String, tint: Color) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space3, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space3),
            elevation: .card
        ) {
            VStack(spacing: 4) {
                Text(value).font(.system(size: 20, weight: .bold).monospacedDigit()).foregroundStyle(tint)
                Text(title).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func breakdownChip(label: String, count: Int, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11, weight: .medium)).foregroundStyle(palette.inkTertiary)
            Text(label).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            Spacer(minLength: 4)
            Text("\(count)").plumeFont(PlumeTypography.badgeCount).foregroundStyle(palette.inkPrimary)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func compactPillButton(
        title: String,
        isPrimary: Bool,
        verticalPadding: CGFloat = 8,
        horizontalPadding: CGFloat = PlumeMetrics.space4,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .plumeFont(verticalPadding <= 6 ? PlumeTypography.caption : PlumeTypography.callout)
                .fontWeight(isPrimary ? .semibold : .medium)
                .lineLimit(1)
                .foregroundStyle(isPrimary ? palette.inkOnAccent : palette.inkPrimary)
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, verticalPadding)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(isPrimary ? palette.accentPrimary : palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(isPrimary ? .clear : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Actions & Data Loading

    private func l(_ key: String) -> String { TriageSprintL10n.string(key, localeCode: localeCode) }
    func isMessageVip(_ msg: MessageSummary) -> Bool {
        msg.isVip || vipAddresses.contains(msg.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    private func handleActionKind(_ kind: TriageSprintActionKind) async {
        switch kind {
        case .archive: await performDeckAction(.archive)
        case .markRead: await performDeckAction(.markRead)
        case .snooze: showSnoozePicker.toggle()
        case .toggleStar: await handleToggleStar()
        case .reply: await handleReplyAndExit()
        case .delete: await performDeckAction(.delete)
        case .skip: await performDeckAction(.skip)
        case .undo: await handleUndo()
        }
    }

    private func switchScope(to scope: TriageSprintScope) {
        showSnoozePicker = false
        inlineFeedback = nil
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            session = TriageSprintSession(messages: candidatePool, scope: scope, vipAddresses: vipAddresses)
            applySortOrderIfNeeded(pinCurrent: false)
        }
    }

    private func restartSprint() {
        showSnoozePicker = false
        inlineFeedback = nil
        let refreshedPool = Self.mergeCandidateMessages(primary: store.messages, secondary: candidatePool + store.recentUnreadMessages)
        candidatePool = refreshedPool
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            session = TriageSprintSession(messages: refreshedPool, scope: session.scope, vipAddresses: vipAddresses)
            applySortOrderIfNeeded(pinCurrent: false)
        }
    }

    func showFeedback(_ message: String) {
        feedbackTask?.cancel()
        inlineFeedback = message
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            inlineFeedback = nil
        }
    }

    func performDeckAction(_ action: TriageSprintAction) async {
        guard !isApplyingAction, let current = session.currentMessage else { return }
        showSnoozePicker = false
        isApplyingAction = true
        defer { isApplyingAction = false }

        switch action {
        case .archive:
            guard await store.archiveMessage(current) else { return }
        case .delete:
            await store.deleteMessage(current)
        case .markRead:
            if !current.isRead {
                guard await store.setMessagesRead([current], isRead: true) else { return }
            }
        case .snooze:
            await store.snoozeMessage(current, hours: 1)
        case .skip:
            break
        }

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            _ = session.apply(action: action)
        }
    }

    func performSnooze(preset: TriageSprintSnoozePreset) async {
        guard !isApplyingAction, let current = session.currentMessage else { return }
        isApplyingAction = true
        defer { isApplyingAction = false }
        await store.snoozeMessage(current, until: preset.targetDate())
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            _ = session.apply(action: .snooze)
        }
    }

    func handleToggleStar() async {
        guard !isApplyingAction, let current = session.currentMessage else { return }
        isApplyingAction = true
        defer { isApplyingAction = false }
        guard await store.toggleStar(current) else { return }
        if let updated = session.toggleStarOnCurrent() {
            showFeedback(l(updated.isStarred ? "sprint.feedback.starred" : "sprint.feedback.unstarred"))
        }
    }

    private func handleUndo() async {
        guard !isApplyingAction, session.canUndo else { return }
        showSnoozePicker = false
        isApplyingAction = true
        defer { isApplyingAction = false }

        guard let undone = session.undo() else { return }
        switch undone.action {
        case .archive, .delete, .markRead:
            if store.canUndoTriage {
                await store.performTriageUndo()
            }
        case .snooze:
            await store.unsnoozeMessage(undone.message)
        case .skip:
            break
        }
        showFeedback(l("sprint.feedback.undone"))
    }

    private func handleReplyAndExit() async {
        guard !isApplyingAction, let current = session.currentMessage else { return }
        await openReplyCompose(for: current, aiInstruction: nil, useAiStream: false)
    }

    func openReplyCompose(for message: MessageSummary, aiInstruction: String?, useAiStream: Bool) async {
        showSnoozePicker = false
        isApplyingAction = true
        defer { isApplyingAction = false }

        var detail = cachedDetailById[message.id]
        if detail == nil {
            detail = try? await store.client.readMessage(id: message.id, allowRemote: false)
        }
        guard let detail else {
            store.openMessageInInbox(id: message.id)
            dismiss()
            return
        }
        dismiss()
        openWindow(id: "compose")
        if useAiStream, store.settings.ai.enabled {
            await store.startAiDraftReplyStream(detail: detail, instruction: aiInstruction)
        } else {
            store.prepareReply(detail: detail, replyAll: false)
            if useAiStream {
                seedReplyIntentStarterIfNeeded(instruction: aiInstruction)
            }
        }
    }

    private func loadExpandedCandidatePool() async {
        guard !isLoadingPool else { return }
        isLoadingPool = true
        defer { isLoadingPool = false }

        async let inboxFetch = try? store.client.listMessages(smartFolder: .unifiedInbox, unreadOnly: false, categoryFilter: nil, limit: 80)
        async let replyFetch = try? store.client.listMessages(smartFolder: .needsReply, unreadOnly: false, categoryFilter: nil, limit: 40)

        let merged = Self.mergeCandidateMessages(
            primary: (await inboxFetch ?? []) + (await replyFetch ?? []),
            secondary: store.messages + store.recentUnreadMessages
        )
        guard !merged.isEmpty else { return }
        candidatePool = merged

        if session.processedCount == 0 && session.skippedCount == 0 && session.undoStack.isEmpty {
            let vip = vipAddresses
            let scope = TriageSprintEngine.recommendedInitialScope(messages: merged, vipAddresses: vip)
            session = TriageSprintSession(messages: merged, scope: scope, vipAddresses: vip)
            applySortOrderIfNeeded(pinCurrent: false)
        }
    }

    func loadPreviewDetailIfNeeded(for msg: MessageSummary) async {
        if previewBodyById[msg.id] != nil { return }
        guard let detail = try? await store.client.readMessage(id: msg.id, allowRemote: false) else { return }
        cachedDetailById[msg.id] = detail
        previewBodyById[msg.id] = TriageSprintEngine.sanitizedPreviewBody(textBody: detail.textBody, snippet: msg.snippet)
    }

    // MARK: - Scoped Keyboard Monitor

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let keyWindow = NSApp.keyWindow, keyWindow.sheetParent != nil else { return event }
            if let responder = keyWindow.firstResponder, responder is NSText || responder is NSTextView || responder is NSTextField { return event }
            guard event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return event }

            if event.keyCode == 53 {
                if showSnoozePicker { showSnoozePicker = false } else { dismiss() }
                return nil
            }
            if showSnoozePicker {
                if session.isComplete || session.queue.isEmpty {
                    showSnoozePicker = false
                    return event
                }
                if let ch = event.charactersIgnoringModifiers, let idx = Int(ch), (1...TriageSprintSnoozePreset.allCases.count).contains(idx) {
                    showSnoozePicker = false
                    Task { await performSnooze(preset: TriageSprintSnoozePreset.allCases[idx - 1]) }
                    return nil
                }
                return event
            }
            guard !session.isComplete, !session.queue.isEmpty else { return event }
            if event.keyCode == 124 || event.keyCode == 49 {
                Task { await performDeckAction(.skip) }
                return nil
            }
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "e": Task { await performDeckAction(.archive) }; return nil
            case "d": Task { await performDeckAction(.delete) }; return nil
            case "u": Task { await performDeckAction(.markRead) }; return nil
            case "s": Task { await handleToggleStar() }; return nil
            case "h": showSnoozePicker.toggle(); return nil
            case "r": Task { await handleReplyAndExit() }; return nil
            case "z": Task { await handleUndo() }; return nil
            case "g":
                if aiCopilotEnabled,
                   let current = session.currentMessage,
                   let advice = aiStatesByMessageId[current.id]?.advice {
                    Task { await handleAcceptAiRecommendation(advice) }
                    return nil
                }
                return event
            default: return event
            }
        }
    }

    private func removeKeyMonitor() {
        if let monitor = keyMonitor { NSEvent.removeMonitor(monitor); keyMonitor = nil }
    }

    private static func vipAddressSet(from store: AppStore) -> Set<String> {
        Set(store.senderPreferences.filter { $0.isVip == true }.map { $0.senderAddr.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.filter { !$0.isEmpty })
    }

    private static func mergeCandidateMessages(primary: [MessageSummary], secondary: [MessageSummary]) -> [MessageSummary] {
        var seen = Set<String>()
        return (primary + secondary).filter { seen.insert($0.id).inserted }
    }
}
