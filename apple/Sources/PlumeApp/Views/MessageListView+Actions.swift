import PlumeModels
import PlumeAppCore
import PlumeTriageUI
import PlumeTriageKit
import SwiftUI

// MARK: - Message List, Context Menus & Bulk-Action Bar

extension MessageListView {
    nonisolated static func shouldUseUrgencyFlatList(
        isFollowUpView: Bool,
        followUpSort: FollowUpRadarSort,
        isSnoozedView: Bool,
        snoozedSort: SnoozedQueueSort,
        isSentView: Bool,
        sentSort: SentReplyRadarSort,
        isNeedsReplyView: Bool = false,
        needsReplySort: NeedsReplySlaSort = .longestWaiting,
        isDraftsView: Bool = false,
        draftsSort: DraftsTriageSort = .newestEdited
    ) -> Bool {
        (isFollowUpView && followUpSort == .mostUrgent)
            || (isSnoozedView && snoozedSort == .soonestWake)
            || (isSentView && sentSort == .oldestUnanswered)
            || (isNeedsReplyView && needsReplySort == .longestWaiting)
            || (isDraftsView && draftsSort != .newestEdited)
    }

    var usesUrgencyFlatList: Bool {
        Self.shouldUseUrgencyFlatList(
            isFollowUpView: isFollowUpView,
            followUpSort: followUpSort,
            isSnoozedView: isSnoozedView,
            snoozedSort: snoozedSort,
            isSentView: isSentView,
            sentSort: sentSort,
            isNeedsReplyView: isNeedsReplyView,
            needsReplySort: needsReplySort,
            isDraftsView: isDraftsView,
            draftsSort: draftsSort
        )
    }

    var selectionRevealScope: ReplyQueueReveal.Scope? {
        if isNeedsReplyView { return .needsReply(needsReplyFilter, needsReplySort) }
        if usesUrgencyFlatList { return .urgency(store.selection) }
        return ReplyQueueReveal.Scope.ordinaryMailbox(store.selection)
    }

    private var isRoutingSelectionReveal: Bool {
        guard case .mailbox = selectionRevealScope else { return false }
        return !store.hasCompletedLaunchRouting
            && (store.launchSelectMessageId != nil || store.launchSelectSubjectContains != nil)
    }

    func selectionRevealSnapshot(displayedIds: [String]) -> ReplyQueueReveal.Snapshot {
        .init(
            scope: selectionRevealScope,
            selectedMessageId: store.selectedMessageId,
            selectedMessageIds: store.selectedMessageIds,
            displayedIds: displayedIds,
            isLoading: store.isLoadingMessages,
            isRouting: isRoutingSelectionReveal
        )
    }

    func canRunReveal(_ snapshot: ReplyQueueReveal.Snapshot) -> Bool {
        guard snapshot.scope != nil, snapshot.scope == selectionRevealScope,
              snapshot.containsSelection, !snapshot.isLoading,
              !store.isLoadingMessages, !isRoutingSelectionReveal,
              let id = snapshot.selectedId else { return false }
        return store.selectedMessageId == id && store.selectedMessageIds == [id]
    }

    func messageList(
        _ flatItems: [MessageSummary],
        sections: [MessageDateSection<MessageSummary>]?
    ) -> some View {
        let density = store.effectiveListDensity
        let bulkMode = isBulkSelecting

        let selection = Binding(
            get: { store.selectedMessageIds },
            set: { ids in
                // 先用原始多选计算交集，避免 List 提前把多选缩成单选。
                guard !isApplyingLocalFilterSelection else { return }
                store.selectedMessageIds = ids
            }
        )

        return SwipeTriageListContainer(isDemoMode: store.isDemoMode || store.launchDemoMode) { swipeConfig in
            List(selection: selection) {
            if sections == nil {
                ForEach(flatItems) { msg in
                    messageRowView(
                        for: msg,
                        isLastInSection: flatItems.last?.id == msg.id,
                        density: density,
                        bulkMode: bulkMode,
                        swipeConfig: swipeConfig
                    )
                }
            } else if let sections {
                ForEach(sections) { section in
                    PlumeDateDivider(
                        group: section.group,
                        localeCode: store.effectiveLocaleCode,
                        count: section.items.count
                    )
                    .selectionDisabled(true)
                    .listRowSeparator(.hidden)
                    .listRowBackground(palette.canvasList)
                    .listRowInsets(EdgeInsets(
                        top: section.group == sections.first?.group ? 6 : 12,
                        leading: PlumeMetrics.space3,
                        bottom: 2,
                        trailing: PlumeMetrics.space3
                    ))

                    ForEach(section.items) { msg in
                        messageRowView(
                            for: msg,
                            isLastInSection: section.items.last?.id == msg.id,
                            density: density,
                            bulkMode: bulkMode,
                            swipeConfig: swipeConfig
                        )
                    }
                }
            }

            if bulkMode || store.activeTriageUndoEntry != nil {
                Color.clear
                    .frame(height: bulkMode && store.activeTriageUndoEntry != nil ? 104 : 58)
                    .selectionDisabled(true)
                    .listRowSeparator(.hidden)
                    .listRowBackground(palette.canvasList)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(palette.canvasList)
        .onDeleteCommand {
            let targets = store.selectedMessages
            if !targets.isEmpty {
                Task { await store.deleteMessages(targets) }
            }
        }
        .onChange(of: store.selectedMessageIds) { _, newIds in
            guard !isApplyingLocalFilterSelection, store.selectedMessageIds == newIds else { return }
            store.syncSelectionFromMultiSelect(newIds)
        }
        }
    }

    @ViewBuilder
    private func messageRowView(
        for msg: MessageSummary,
        isLastInSection: Bool,
        density: ListDensity,
        bulkMode: Bool,
        swipeConfig: SwipeTriageConfiguration
    ) -> some View {
        let isSelected = store.selectedMessageIds.contains(msg.id)
        let msgInTrash = store.isMessageInTrash(msg)
        let msgInTrashOrArchive = msgInTrash || store.isMessageInArchive(msg)
        let contextTargets: [MessageSummary] =
            (isSelected && store.selectedMessageIds.count > 1)
            ? store.selectedMessages
            : [msg]
        let contextAllInTrash = contextTargets.allSatisfy { store.isMessageInTrash($0) }
        let contextAllInTrashOrArchive = contextTargets.allSatisfy {
            store.isMessageInTrash($0) || store.isMessageInArchive($0)
        }
        let contextShouldMarkRead = contextTargets.contains { !$0.isRead }
        let trailingActions = swipeActions(for: .trailing, message: msg, config: swipeConfig)
        let leadingActions = swipeActions(for: .leading, message: msg, config: swipeConfig)

        MessageRowView(
            message: msg,
            isSelected: isSelected,
            isBulkSelecting: bulkMode,
            isLastInSection: isLastInSection,
            density: density,
            accountColor: accountColor(for: msg.accountId),
            showAccountBar: store.isMultiAccountUnifiedView,
            isInTrashOrArchive: msgInTrashOrArchive,
            isInTrash: msgInTrash,
            localeCode: store.effectiveLocaleCode,
            isOtpView: isOtpView,
            isOutgoingView: MessageRowCorrespondent.isOutgoingView(
                selection: store.selection,
                folders: store.folders
            ),
            onCopyOtp: { code in store.copyOtp(code) },
            onArchiveOrRestore: {
                Task {
                    if msgInTrashOrArchive {
                        await store.moveToInbox(msg)
                    } else {
                        await store.archiveMessage(msg)
                    }
                }
            },
            onDelete: {
                Task { await store.deleteMessage(msg) }
            },
            onToggleStar: {
                Task { await store.toggleStar(msg) }
            },
            onToggleRead: {
                Task { await store.toggleRead(msg) }
            }
        )
        .background {
            if isSelected, !bulkMode, let scope = selectionRevealScope {
                // macOS List 行有独立的宿主视图，只与外层列表共享窗口坐标。
                SelectionRevealRowMeasurement { frame, source in
                    if frame == nil || (scope == selectionRevealScope && store.selectedMessageIds == [msg.id]) {
                        replyQueueReveal.measure(msg.id, frame: frame, source: source)
                    }
                }
            }
        }
        .tag(msg.id)
        .listRowSeparator(.hidden)
        .listRowBackground(palette.canvasList)
        .listRowInsets(EdgeInsets(top: 1, leading: 6, bottom: 1, trailing: 6))
        .swipeActions(edge: .trailing, allowsFullSwipe: swipeConfig.allowsFullSwipe) {
            ForEach(trailingActions) { action in
                swipeActionButton(
                    action,
                    message: msg,
                    isInTrash: msgInTrash,
                    isInTrashOrArchive: msgInTrashOrArchive
                )
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: swipeConfig.allowsFullSwipe) {
            ForEach(leadingActions) { action in
                swipeActionButton(
                    action,
                    message: msg,
                    isInTrash: msgInTrash,
                    isInTrashOrArchive: msgInTrashOrArchive
                )
            }
        }
        .contextMenu {
            if contextTargets.count == 1 {
                if msg.isDraft {
                    Button {
                        Task { await editDraft(for: msg) }
                    } label: {
                        Label(store.l("action.edit_draft"), systemImage: "square.and.pencil")
                    }
                    Divider()
                } else {
                    Button {
                        Task { await forwardMessage(for: msg) }
                    } label: {
                        Label(store.l("action.forward"), systemImage: "arrowshape.turn.up.right")
                    }
                    Divider()
                }
            }
            Button {
                Task { await store.setMessagesRead(contextTargets, isRead: contextShouldMarkRead) }
            } label: {
                Label(
                    store.l(contextShouldMarkRead ? "action.mark_read" : "action.mark_unread"),
                    systemImage: "envelope"
                )
            }
            Button {
                Task { await store.toggleStar(contextTargets) }
            } label: {
                Label(
                    store.l(contextTargets.allSatisfy(\.isStarred) ? "action.remove_star" : "action.star"),
                    systemImage: "star"
                )
            }
            let allPinned = contextTargets.allSatisfy(\.isPinned)
            Button {
                Task { await store.togglePin(contextTargets) }
            } label: {
                Label(
                    store.l(allPinned ? "action.unpin" : "action.pin"),
                    systemImage: allPinned ? "pin.slash" : "pin"
                )
            }
            let allNeedsReply = contextTargets.allSatisfy(\.needsReply)
            Button {
                Task { await store.setMessagesNeedsReply(contextTargets, needsReply: !allNeedsReply) }
            } label: {
                Label(
                    allNeedsReply
                        ? NeedsReplySlaL10n.string("needs_reply.sla.action.no_reply_needed", localeCode: store.effectiveLocaleCode)
                        : store.l("action.mark_needs_reply"),
                    systemImage: allNeedsReply ? "checkmark.circle" : "arrowshape.turn.up.left.circle"
                )
            }
            if contextTargets.count == 1 {
                Button {
                    Task { await store.toggleThreadMute(for: msg) }
                } label: {
                    Label(
                        store.l(msg.isMuted ? "action.unmute_thread" : "action.mute_thread"),
                        systemImage: msg.isMuted ? "bell" : "bell.slash"
                    )
                }
                let isVip = msg.isVip || store.isSenderVip(address: msg.from.address)
                Button {
                    Task {
                        await store.toggleSenderVip(
                            senderAddr: msg.from.address,
                            displayName: msg.from.displayLabel
                        )
                    }
                } label: {
                    Label(
                        store.l(isVip ? "vip.action.remove" : "vip.action.add"),
                        systemImage: isVip ? "crown.fill" : "crown"
                    )
                }
                if !store.labels.isEmpty {
                    Menu {
                        ForEach(store.labels) { label in
                            let hasLabel = msg.labels.contains(where: { $0.id == label.id })
                            Button {
                                Task {
                                    await store.toggleMessageLabel(messageId: msg.id, labelId: label.id)
                                }
                            } label: {
                                if hasLabel {
                                    Label(label.name, systemImage: "checkmark")
                                } else {
                                    Text(label.name)
                                }
                            }
                        }
                    } label: {
                        Label(store.l("labels.context_menu"), systemImage: "tag")
                    }
                }
                if !msg.isDraft {
                    Menu {
                        ForEach(MailCategory.allCases) { category in
                            Button {
                                Task {
                                    await store.setMessageCategory(
                                        messageId: msg.id,
                                        category: category,
                                        applyToSender: true
                                    )
                                }
                            } label: {
                                if msg.category == category {
                                    Label(
                                        category.localizedTitle(localeCode: store.effectiveLocaleCode),
                                        systemImage: "checkmark"
                                    )
                                } else {
                                    Text(category.localizedTitle(localeCode: store.effectiveLocaleCode))
                                }
                            }
                        }
                    } label: {
                        Label(store.l("triage.context.move_to"), systemImage: "tray.2")
                    }
                }
                if msg.snoozeUntilTs != nil {
                    Button {
                        Task { await store.unsnoozeMessage(msg) }
                    } label: {
                        Label(
                            SnoozedQueueL10n.string("snoozed.queue.action.wake_now", localeCode: store.effectiveLocaleCode),
                            systemImage: "bell.slash"
                        )
                    }
                    Button {
                        pushSnooze(msg, days: 1)
                    } label: {
                        Label(
                            SnoozedQueueL10n.string("snoozed.queue.action.push_1d_full", localeCode: store.effectiveLocaleCode),
                            systemImage: "clock.arrow.2.circlepath"
                        )
                    }
                    Button {
                        pushSnooze(msg, days: 7)
                    } label: {
                        Label(
                            SnoozedQueueL10n.string("snoozed.queue.action.push_1w_full", localeCode: store.effectiveLocaleCode),
                            systemImage: "calendar.badge.plus"
                        )
                    }
                    Button {
                        SmartSnoozeController.shared.open(for: [msg])
                    } label: {
                        Label(
                            SnoozedQueueL10n.string("snoozed.queue.action.reschedule", localeCode: store.effectiveLocaleCode),
                            systemImage: "calendar.badge.clock"
                        )
                    }
                }
                Menu {
                    Button(store.l("snooze.1h")) { Task { await store.snoozeMessage(msg, hours: 1) } }
                    Button(store.l("snooze.4h")) { Task { await store.snoozeMessage(msg, hours: 4) } }
                    Button(store.l("snooze.tomorrow")) { Task { await store.snoozeMessage(msg, until: tomorrowNineAm()) } }
                    Button(store.l("snooze.next_week")) { Task { await store.snoozeMessage(msg, hours: 168) } }
                } label: {
                    Label(store.l("action.snooze"), systemImage: "clock")
                }
                if !msg.isDraft {
                    if msg.followUpAtTs != nil {
                        Menu {
                            ForEach(FollowUpNudgeTone.allCases) { tone in
                                Button(tone.localizedTitle(localeCode: store.effectiveLocaleCode)) {
                                    nudgeFollowUp(msg, tone: tone)
                                }
                            }
                        } label: {
                            Label(
                                FollowUpRadarL10n.string("followup.radar.action.nudge", localeCode: store.effectiveLocaleCode),
                                systemImage: "paperplane"
                            )
                        }
                    }
                    Menu {
                        Button(store.l("followup.1d")) { Task { await store.setFollowUp(msg, days: 1) } }
                        Button(store.l("followup.3d")) { Task { await store.setFollowUp(msg, days: 3) } }
                        Button(store.l("followup.7d")) { Task { await store.setFollowUp(msg, days: 7) } }
                        if msg.followUpAtTs != nil {
                            Divider()
                            Button(FollowUpRadarL10n.string("followup.radar.action.extend_2d_full", localeCode: store.effectiveLocaleCode)) {
                                extendFollowUp(msg, addDays: 2)
                            }
                            Button(FollowUpRadarL10n.string("followup.radar.action.extend_1w_full", localeCode: store.effectiveLocaleCode)) {
                                extendFollowUp(msg, addDays: 7)
                            }
                            Divider()
                            Button(store.l("action.cancel_follow_up")) {
                                Task { await store.dismissFollowUp(msg) }
                            }
                        }
                    } label: {
                        Label(store.l("action.follow_up"), systemImage: "bell.badge")
                    }
                }
            }
            Divider()
            if contextAllInTrashOrArchive {
                Button { Task { await store.moveMessagesToInbox(contextTargets) } } label: {
                    Label(store.l("action.move_to_inbox"), systemImage: "tray.and.arrow.down")
                }
            } else {
                Button { Task { await store.archiveMessages(contextTargets) } } label: {
                    Label(store.l("action.archive"), systemImage: "archivebox")
                }
            }
            Button(role: .destructive) {
                Task { await store.deleteMessages(contextTargets) }
            } label: {
                Label(
                    store.l(contextAllInTrash ? "action.delete_permanently" : "action.delete"),
                    systemImage: "trash"
                )
            }
        }
        .messageRowDraggable(msg, store: store)
    }

    // MARK: - Dynamic Swipe Action Helpers

    private func swipeActions(
        for edge: SwipeTriageEdge,
        message: MessageSummary,
        config: SwipeTriageConfiguration
    ) -> [SwipeTriageAction] {
        config.resolvedActions(for: edge).filter { action in
            !(action == .snooze && message.isDraft)
        }
    }

    @ViewBuilder
    private func swipeActionButton(
        _ action: SwipeTriageAction,
        message: MessageSummary,
        isInTrash: Bool,
        isInTrashOrArchive: Bool
    ) -> some View {
        switch action {
        case .archive:
            if isInTrashOrArchive {
                Button {
                    Task { await store.moveToInbox(message) }
                } label: {
                    Label(store.l("action.move_to_inbox"), systemImage: "tray.and.arrow.down")
                }
                .tint(palette.accentPrimary)
            } else {
                Button {
                    Task { await store.archiveMessage(message) }
                } label: {
                    Label(store.l("action.archive"), systemImage: "archivebox")
                }
                .tint(palette.accentAi)
            }
        case .delete:
            Button(role: .destructive) {
                Task { await store.deleteMessage(message) }
            } label: {
                Label(
                    store.l(isInTrash ? "action.delete_permanently" : "action.delete"),
                    systemImage: "trash"
                )
            }
        case .toggleRead:
            Button {
                Task { await store.toggleRead(message) }
            } label: {
                Label(
                    message.isRead ? store.l("action.unread") : store.l("action.read"),
                    systemImage: message.isRead ? "envelope.badge" : "envelope.open"
                )
            }
            .tint(palette.accentPrimary)
        case .toggleStar:
            Button {
                Task { await store.toggleStar(message) }
            } label: {
                Label(
                    store.l(message.isStarred ? "action.remove_star" : "action.star"),
                    systemImage: message.isStarred ? "star.slash" : "star.fill"
                )
            }
            .tint(palette.accentStar)
        case .togglePin:
            Button {
                Task { await store.togglePin(message) }
            } label: {
                Label(
                    store.l(message.isPinned ? "action.unpin" : "action.pin"),
                    systemImage: message.isPinned ? "pin.slash" : "pin.fill"
                )
            }
            .tint(palette.accentPrimary)
        case .snooze:
            Button {
                guard !message.isDraft else { return }
                SmartSnoozeController.shared.open(for: [message])
            } label: {
                Label(store.l("action.snooze"), systemImage: "clock")
            }
            .tint(palette.accentWarning)
        case .toggleNeedsReply:
            Button {
                Task { await store.toggleNeedsReply(message) }
            } label: {
                Label(
                    store.l(message.needsReply ? "action.clear_needs_reply" : "action.mark_needs_reply"),
                    systemImage: message.needsReply ? "checkmark.circle" : "arrowshape.turn.up.left.circle"
                )
            }
            .tint(palette.accentWarning)
        case .muteThread:
            Button {
                Task { await store.toggleThreadMute(for: message) }
            } label: {
                Label(
                    store.l(message.isMuted ? "action.unmute_thread" : "action.mute_thread"),
                    systemImage: message.isMuted ? "bell" : "bell.slash"
                )
            }
            .tint(palette.inkSecondary)
        case .none:
            EmptyView()
        }
    }

    // MARK: - Needs Reply SLA Bar Wiring

    var needsReplySlaBar: some View {
        NeedsReplySlaBarView(
            summary: NeedsReplySlaEngine.summarize(store.messages, vipAddresses: vipAddressSet),
            filter: $needsReplyFilter,
            sort: $needsReplySort,
            selectedMessage: store.selectedMessages.first(where: \.needsReply),
            localeCode: store.effectiveLocaleCode,
            onDismissSelected: { msg in
                Task { await store.setMessagesNeedsReply([msg], needsReply: false) }
            },
            onClearStale: {
                let stale = NeedsReplySlaEngine.staleMessages(store.messages)
                guard !stale.isEmpty else { return }
                Task { await store.setMessagesNeedsReply(stale, needsReply: false) }
            }
        )
    }

    // MARK: - Floating Multi-Select Bulk-Action Bar

    var bulkActionBar: some View {
        let targets = store.selectedMessages
        let shouldMarkRead = targets.contains { !$0.isRead }
        let allStarred = !targets.isEmpty && targets.allSatisfy(\.isStarred)
        let allInTrashOrArchive = !targets.isEmpty && targets.allSatisfy {
            store.isMessageInTrash($0) || store.isMessageInArchive($0)
        }
        let allInTrash = !targets.isEmpty && targets.allSatisfy { store.isMessageInTrash($0) }

        return PlumeFloatingBar(
            shape: .capsule,
            horizontalPadding: 10,
            verticalPadding: 6
        ) {
            HStack(spacing: 4) {
                Text(store.lf("list.bulk.selected_count", Int64(store.selectedMessageIds.count)))
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                    .lineLimit(1)

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(width: 1, height: 16)
                    .padding(.horizontal, 2)

                PlumeIconButton(
                    systemImage: shouldMarkRead ? "envelope.open" : "envelope.badge",
                    size: 26,
                    iconSize: 12.5,
                    helpText: store.l(shouldMarkRead ? "action.mark_read" : "action.mark_unread")
                ) {
                    Task { await store.setMessagesRead(targets, isRead: shouldMarkRead) }
                }

                PlumeIconButton(
                    systemImage: allStarred ? "star.fill" : "star",
                    isActive: allStarred,
                    activeTint: palette.accentStar,
                    size: 26,
                    iconSize: 12.5,
                    helpText: store.l(allStarred ? "action.remove_star" : "action.star")
                ) {
                    Task { await store.toggleStar(targets) }
                }

                PlumeIconButton(
                    systemImage: "tag",
                    isActive: showBulkLabelPopover,
                    activeTint: palette.accentPrimary,
                    size: 26,
                    iconSize: 12.5,
                    helpText: store.lf("labels.picker.bulk_title", Int64(store.selectedMessageIds.count))
                ) {
                    showBulkLabelPopover.toggle()
                }
                .popover(isPresented: $showBulkLabelPopover, arrowEdge: .top) {
                    LabelPickerPopover(
                        store: store,
                        messageIds: Array(store.selectedMessageIds),
                        currentLabelIds: [],
                        isBulkMode: true,
                        onDismiss: { showBulkLabelPopover = false }
                    )
                }

                PlumeIconButton(
                    systemImage: allInTrashOrArchive ? "tray.and.arrow.down" : "archivebox",
                    size: 26,
                    iconSize: 12.5,
                    helpText: store.l(allInTrashOrArchive ? "action.move_to_inbox" : "action.archive")
                ) {
                    Task {
                        if allInTrashOrArchive {
                            await store.moveMessagesToInbox(targets)
                        } else {
                            await store.archiveMessages(targets)
                        }
                    }
                }

                PlumeIconButton(
                    systemImage: "trash",
                    isDestructive: true,
                    size: 26,
                    iconSize: 12.5,
                    helpText: store.l(allInTrash ? "action.delete_permanently" : "action.delete")
                ) {
                    Task { await store.deleteMessages(targets) }
                }

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(width: 1, height: 16)
                    .padding(.horizontal, 2)

                PlumeIconButton(
                    systemImage: "xmark",
                    size: 24,
                    iconSize: 11,
                    helpText: store.l("action.clear_selection"),
                    accessibilityLabelText: store.l("action.clear_selection")
                ) {
                    store.selectSingleMessage(nil)
                }
            }
        }
    }
}

private struct SwipeTriageListContainer<Content: View>: View {
    let isDemoMode: Bool
    @ViewBuilder var content: (SwipeTriageConfiguration) -> Content

    @State private var config: SwipeTriageConfiguration

    init(
        isDemoMode: Bool,
        @ViewBuilder content: @escaping (SwipeTriageConfiguration) -> Content
    ) {
        self.isDemoMode = isDemoMode
        self.content = content
        self._config = State(initialValue: SwipeTriagePreferences.load(isDemoMode: isDemoMode))
    }

    var body: some View {
        content(config)
            .onAppear {
                config = SwipeTriagePreferences.load(isDemoMode: isDemoMode)
            }
            .onChange(of: isDemoMode) { _, newValue in
                config = SwipeTriagePreferences.load(isDemoMode: newValue)
            }
            .onReceive(NotificationCenter.default.publisher(for: .plumeSwipeTriageConfigDidChange)) { _ in
                config = SwipeTriagePreferences.load(isDemoMode: isDemoMode)
            }
    }
}


private struct SelectionRevealRowMeasurement: View {
    @State private var source = UUID()
    let onMeasure: (CGRect?, UUID) -> Void

    var body: some View {
        Color.clear
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                onMeasure($0, source)
            }
            .onDisappear { onMeasure(nil, source) }
    }
}
