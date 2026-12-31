import AppKit
import PlumeModels
import SwiftUI

@MainActor
private enum DemoMenuBarTabMemory {
    static var selectedTab: MenuBarFilterTab = .unread
}

struct MenuBarView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedTab: MenuBarFilterTab
    @State private var hoveredTab: MenuBarFilterTab? = nil
    @State private var inboxSnapshot: [MessageSummary] = []
    @State private var copiedOtpId: String? = nil
    @State private var syncHovered: Bool = false
    @State private var markAllReadHovered: Bool = false
    @State private var isMarkingAllRead: Bool = false
    @State private var inFlightActionIds: Set<String> = []
    @State private var feedbackMessage: String? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil
    @Namespace private var filterTabNamespace

    init(store: AppStore) {
        self.store = store
        let initialTab = store.isDemoMode
            ? DemoMenuBarTabMemory.selectedTab
            : MenuBarTriagePreferences.loadSelectedTab()
        self._selectedTab = State(initialValue: initialTab)
    }

    private var localeCode: String {
        store.effectiveLocaleCode
    }

    private var vipAddresses: Set<String> {
        Set(
            store.senderPreferences
                .filter { $0.isVip == true }
                .map { SenderPreference.normalizedAddress($0.senderAddr) }
        )
    }

    private var sourceMessages: [MessageSummary] {
        if store.selection == .smart(.unifiedInbox),
           !store.unreadOnly,
           store.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           store.inboxTriageFilter == .all,
           !store.messages.isEmpty {
            return store.messages
        }
        return inboxSnapshot
    }

    private var tabCounts: MenuBarTriageCounts {
        MenuBarTriageFilter.counts(
            messages: sourceMessages,
            recentUnread: store.recentUnreadMessages,
            vipAddresses: vipAddresses
        )
    }

    private var filteredMessages: [MessageSummary] {
        MenuBarTriageFilter.filter(
            messages: sourceMessages,
            recentUnread: store.recentUnreadMessages,
            tab: selectedTab,
            limit: MenuBarTriageFilter.defaultLimit,
            vipAddresses: vipAddresses
        )
    }

    private var visibleUnreadTargets: [MessageSummary] {
        filteredMessages.filter { !$0.isRead }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            // Header
            HStack(spacing: PlumeMetrics.space2) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(palette.accentPrimarySoft)
                    Image(systemName: store.totalUnread > 0 ? "envelope.badge.fill" : "envelope.fill")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                        .symbolRenderingMode(.hierarchical)
                }
                .frame(width: 26, height: 26)
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(palette.accentPrimary.opacity(0.24), lineWidth: 1)
                )

                Text(store.l("menubar.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                Spacer()

                if store.totalUnread > 0 {
                    Text(store.lf("menubar.unread_count", Int64(store.totalUnread)))
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(palette.accentPrimarySoft)
                        .clipShape(Capsule())
                }

                Button {
                    Task {
                        await store.syncAllAccounts()
                        await refreshInboxSnapshot()
                    }
                } label: {
                    SyncSpinningIcon(isSpinning: store.isSyncing, size: 12, weight: .semibold)
                        .foregroundStyle(
                            store.isSyncing
                                ? palette.accentPrimary
                                : (syncHovered ? palette.inkPrimary : palette.inkSecondary)
                        )
                        .frame(width: 26, height: 26)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(
                                    store.isSyncing
                                        ? palette.accentPrimarySoft
                                        : (syncHovered ? palette.surfaceHover : Color.clear)
                                )
                        )
                        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: syncHovered)
                }
                .buttonStyle(PlumePressButtonStyle())
                .disabled(store.isSyncing)
                .onHover { syncHovered = $0 }
                .help(store.isSyncing ? store.l("sidebar.account.syncing") : store.l("menubar.sync"))
                .accessibilityLabel(store.isSyncing ? store.l("sidebar.account.syncing") : store.l("menubar.sync"))
            }
            .padding(.horizontal, 2)

            // Recent Verification Codes
            if !store.otpRecords.isEmpty {
                hairlineDivider
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 - 2) {
                    Text(store.l("menubar.recent_otps"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 2)

                    ForEach(store.otpRecords.prefix(3)) { rec in
                        otpCard(rec)
                    }
                }
            }

            // Quick Triage Filter Tabs + List
            hairlineDivider
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 - 2) {
                filterTabStrip

                subheaderRow

                if !filteredMessages.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(filteredMessages) { msg in
                            let isVip = msg.isVip || vipAddresses.contains(SenderPreference.normalizedAddress(msg.from.address))
                            MenuBarTriageRow(
                                message: msg,
                                isVip: isVip,
                                time: relativeTimeString(for: msg.date, localeCode: localeCode),
                                localeCode: localeCode,
                                isBusy: inFlightActionIds.contains(msg.id),
                                onOpen: {
                                    store.openMessageInInbox(id: msg.id)
                                    NSApplication.shared.activate(ignoringOtherApps: true)
                                    openWindow(id: "main")
                                    dismiss()
                                },
                                onToggleRead: {
                                    Task { await performToggleRead(msg) }
                                },
                                onArchive: {
                                    Task { await performArchive(msg) }
                                },
                                onToggleStar: {
                                    Task { await performToggleStar(msg) }
                                }
                            )
                        }
                    }
                } else {
                    emptyStateCard
                }
            }

            hairlineDivider

            // Translucent Footer Bar & Quick Actions
            VStack(spacing: 2) {
                MenuBarActionRow(
                    title: store.l("menubar.open"),
                    systemImage: "macwindow"
                ) {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                    dismiss()
                }

                MenuBarActionRow(
                    title: store.l("toolbar.compose"),
                    systemImage: "square.and.pencil",
                    shortcut: "⌘N"
                ) {
                    store.prepareNewCompose()
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openWindow(id: "compose")
                    dismiss()
                }

                MenuBarActionRow(
                    title: store.l("menubar.sync"),
                    systemImage: "arrow.clockwise",
                    shortcut: "⇧⌘N",
                    isDisabled: store.isSyncing
                ) {
                    Task {
                        await store.syncAllAccounts()
                        await refreshInboxSnapshot()
                    }
                }

                MenuBarActionRow(
                    title: store.l("menubar.settings"),
                    systemImage: "gearshape",
                    shortcut: "⌘,"
                ) {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openSettings()
                    dismiss()
                }
            }

            hairlineDivider

            MenuBarActionRow(
                title: store.l("menubar.quit"),
                systemImage: "power",
                shortcut: "⌘Q",
                isSubtle: true
            ) {
                store.launcher.terminateIfOwned()
                NSApplication.shared.terminate(nil)
            }
        }
        .padding(PlumeMetrics.space3)
        .frame(width: 344)
        .task(id: MenuBarSnapshotRefreshTrigger(isConnected: store.isConnected, totalUnread: store.totalUnread)) {
            await refreshInboxSnapshot()
        }
        .onDisappear {
            feedbackTask?.cancel()
            feedbackTask = nil
        }
    }

    // MARK: - Subviews

    private var hairlineDivider: some View {
        Rectangle()
            .fill(palette.borderSubtle)
            .frame(height: 1)
    }

    private func tabAccentColor(for tab: MenuBarFilterTab) -> Color {
        switch tab {
        case .unread: palette.accentPrimary
        case .vip: palette.accentStar
        case .needsReply: palette.accentAi
        }
    }

    private var filterTabStrip: some View {
        HStack(spacing: 3) {
            ForEach(MenuBarFilterTab.allCases) { tab in
                let isActive = selectedTab == tab
                let isHovered = hoveredTab == tab
                let count = tabCounts.count(for: tab)
                let tint = tabAccentColor(for: tab)
                let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

                Button {
                    selectTab(tab)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isActive ? tab.activeSystemImage : tab.systemImage)
                            .font(.system(size: 10, weight: isActive ? .semibold : .medium))
                            .foregroundStyle(isActive ? tint : (isHovered ? palette.inkPrimary : palette.inkSecondary))

                        Text(tab.localizedTitle(localeCode: localeCode))
                            .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                            .foregroundStyle(isActive ? palette.inkPrimary : (isHovered ? palette.inkPrimary : palette.inkSecondary))
                            .lineLimit(1)

                        if count > 0 {
                            Text("\(count)")
                                .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(isActive ? tint : palette.inkTertiary)
                                .padding(.horizontal, 4.5)
                                .padding(.vertical, 1)
                                .background(
                                    Capsule()
                                        .fill(isActive ? tint.opacity(palette.isDark ? 0.20 : 0.12) : palette.surfaceSubtle)
                                )
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 5)
                    .background {
                        if isActive {
                            pillShape
                                .fill(palette.isDark ? palette.surfaceCardElevated : palette.surfaceCardElevated)
                                .overlay(
                                    pillShape.strokeBorder(
                                        palette.isDark ? palette.borderStrong : palette.borderSubtle,
                                        lineWidth: 1
                                    )
                                )
                                .plumeShadow(palette.shadowContact)
                                .matchedGeometryEffect(id: "activeMenuBarTab", in: filterTabNamespace)
                        } else if isHovered {
                            pillShape.fill(palette.surfaceHover)
                        }
                    }
                    .contentShape(pillShape)
                    .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
                .focusEffectDisabled()
                .onHover { hovering in
                    hoveredTab = hovering ? tab : (hoveredTab == tab ? nil : hoveredTab)
                }
            }
        }
        .padding(3)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    private var subheaderRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let feedbackMessage {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentSuccess)
                    Text(feedbackMessage)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentSuccess)
                        .lineLimit(1)
                }
                .transition(.opacity)
            } else {
                Text(
                    selectedTab == .unread
                        ? store.l("menubar.recent_unread")
                        : selectedTab.localizedTitle(localeCode: localeCode)
                )
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
            }

            Spacer()

            if selectedTab == .unread && !visibleUnreadTargets.isEmpty {
                let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                Button {
                    Task { await performMarkAllRead() }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle")
                            .font(.system(size: 10, weight: .semibold))
                        Text(MenuBarNotificationL10n.string("menubar.action.mark_all_read", localeCode: localeCode))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(markAllReadHovered ? palette.accentPrimary : palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        pillShape.fill(markAllReadHovered ? palette.accentPrimarySoft : palette.surfaceSubtle)
                    )
                    .overlay(
                        pillShape.strokeBorder(
                            markAllReadHovered ? palette.accentPrimary.opacity(0.28) : palette.borderSubtle,
                            lineWidth: 1
                        )
                    )
                    .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: markAllReadHovered)
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
                .disabled(isMarkingAllRead)
                .onHover { markAllReadHovered = $0 }
                .help(MenuBarNotificationL10n.string("menubar.action.mark_all_read_help", localeCode: localeCode))
            }
        }
        .padding(.horizontal, 2)
        .padding(.top, 2)
    }

    private var emptyStateCard: some View {
        let iconColor: Color = switch selectedTab {
        case .unread: palette.accentSuccess
        case .vip: palette.accentStar
        case .needsReply: palette.accentAi
        }
        let iconName: String = switch selectedTab {
        case .unread: "checkmark.seal.fill"
        case .vip: "crown.fill"
        case .needsReply: "arrowshape.turn.up.left.fill"
        }

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat
        ) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                Image(systemName: iconName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(iconColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text(
                        selectedTab == .unread
                            ? store.l("menubar.all_caught_up")
                            : selectedTab.emptyTitle(localeCode: localeCode)
                    )
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                    Text(selectedTab.emptySubtitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private func otpCard(_ rec: OtpRecord) -> some View {
        let isCopied = copiedOtpId == rec.id

        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10),
            elevation: .card,
            accentBarColor: isCopied ? palette.accentSuccess : palette.accentOtp,
            tint: isCopied ? palette.accentSuccess : palette.accentOtp
        ) {
            HStack(spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(rec.service ?? rec.from.displayLabel)
                            .plumeFont(PlumeTypography.rowSubjectUnread)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Text(
                            relativeTimeString(
                                for: Date(timeIntervalSince1970: TimeInterval(rec.dateTs)),
                                localeCode: localeCode
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                    }
                    Text(rec.code)
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .tracking(1.6)
                        .foregroundStyle(isCopied ? palette.accentSuccess : palette.accentOtp)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button {
                    store.copyOtp(rec.code)
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        copiedOtpId = rec.id
                    }
                    let targetId = rec.id
                    Task {
                        try? await Task.sleep(nanoseconds: 1_600_000_000)
                        if copiedOtpId == targetId {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                copiedOtpId = nil
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10, weight: .bold))
                        Text(isCopied ? store.l("action.copied") : store.l("action.copy"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(isCopied ? palette.accentSuccessSoft : palette.surfaceSubtle)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(
                                isCopied ? palette.accentSuccess.opacity(0.34) : palette.borderSubtle,
                                lineWidth: 1
                            )
                    )
                    .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: isCopied)
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        }
    }

    // MARK: - Actions & Feedback

    private func selectTab(_ tab: MenuBarFilterTab) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            selectedTab = tab
        }
        if store.isDemoMode {
            DemoMenuBarTabMemory.selectedTab = tab
        } else {
            MenuBarTriagePreferences.saveSelectedTab(tab)
        }
        if MenuBarSnapshotRefreshTrigger.shouldRefreshOnTabSwitch(
            inboxSnapshotIsEmpty: inboxSnapshot.isEmpty,
            isConnected: store.isConnected
        ) {
            Task {
                await refreshInboxSnapshot()
            }
        }
    }

    private func showFeedback(_ text: String) {
        feedbackTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            feedbackMessage = text
        }
        feedbackTask = Task {
            try? await Task.sleep(nanoseconds: 1_700_000_000)
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                feedbackMessage = nil
            }
        }
    }

    private func refreshInboxSnapshot() async {
        guard store.isConnected else { return }
        if let list = try? await store.client.listMessages(
            smartFolder: .unifiedInbox,
            unreadOnly: false,
            limit: 30
        ) {
            inboxSnapshot = list
        }
    }

    private func performToggleRead(_ msg: MessageSummary) async {
        guard !inFlightActionIds.contains(msg.id) else { return }
        inFlightActionIds.insert(msg.id)
        defer { inFlightActionIds.remove(msg.id) }

        let targetRead = !msg.isRead
        if let idx = inboxSnapshot.firstIndex(where: { $0.id == msg.id }) {
            inboxSnapshot[idx].isRead = targetRead
        }
        let ok = await store.toggleRead(msg)
        if ok {
            showFeedback(
                MenuBarNotificationL10n.string(
                    targetRead ? "menubar.feedback.marked_read" : "menubar.feedback.marked_unread",
                    localeCode: localeCode
                )
            )
        }
        await refreshInboxSnapshot()
    }

    private func performArchive(_ msg: MessageSummary) async {
        guard !inFlightActionIds.contains(msg.id) else { return }
        inFlightActionIds.insert(msg.id)
        defer { inFlightActionIds.remove(msg.id) }

        inboxSnapshot.removeAll { $0.id == msg.id }
        let ok = await store.archiveMessage(msg)
        if ok {
            showFeedback(MenuBarNotificationL10n.string("menubar.feedback.archived", localeCode: localeCode))
        }
        await refreshInboxSnapshot()
    }

    private func performToggleStar(_ msg: MessageSummary) async {
        guard !inFlightActionIds.contains(msg.id) else { return }
        inFlightActionIds.insert(msg.id)
        defer { inFlightActionIds.remove(msg.id) }

        let targetStar = !msg.isStarred
        if let idx = inboxSnapshot.firstIndex(where: { $0.id == msg.id }) {
            inboxSnapshot[idx].isStarred = targetStar
        }
        let ok = await store.toggleStar(msg)
        if ok {
            showFeedback(
                MenuBarNotificationL10n.string(
                    targetStar ? "menubar.feedback.starred" : "menubar.feedback.unstarred",
                    localeCode: localeCode
                )
            )
        }
        await refreshInboxSnapshot()
    }

    private func performMarkAllRead() async {
        let targets = visibleUnreadTargets
        guard !targets.isEmpty, !isMarkingAllRead else { return }
        isMarkingAllRead = true
        defer { isMarkingAllRead = false }

        let targetIds = Set(targets.map(\.id))
        for idx in inboxSnapshot.indices where targetIds.contains(inboxSnapshot[idx].id) {
            inboxSnapshot[idx].isRead = true
        }
        let ok = await store.setMessagesRead(targets, isRead: true)
        if ok {
            showFeedback(
                MenuBarNotificationL10n.format(
                    "menubar.feedback.marked_all_read",
                    localeCode: localeCode,
                    Int64(targets.count)
                )
            )
        }
        await refreshInboxSnapshot()
    }
}

private struct MenuBarTriageRow: View {
    let message: MessageSummary
    let isVip: Bool
    let time: String
    let localeCode: String
    let isBusy: Bool
    let onOpen: () -> Void
    let onToggleRead: () -> Void
    let onArchive: () -> Void
    let onToggleStar: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    private var subjectText: String {
        message.subject.isEmpty
            ? L10n.string("common.no_subject", localeCode: localeCode)
            : message.subject
    }

    var body: some View {
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        HStack(spacing: PlumeMetrics.space1 + 2) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(message.isRead ? Color.clear : palette.accentPrimary)
                            .frame(width: 6, height: 6)

                        Text(message.from.displayLabel)
                            .plumeFont(message.isRead ? PlumeTypography.rowSenderRead : PlumeTypography.rowSenderUnread)
                            .foregroundStyle(message.isRead ? palette.inkSecondary : palette.inkPrimary)
                            .lineLimit(1)

                        if isVip {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(palette.accentStar)
                        }

                        if message.needsReply {
                            Image(systemName: "arrowshape.turn.up.left.fill")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(palette.accentAi)
                        }

                        Spacer(minLength: 2)
                    }

                    Text(subjectText)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(message.isRead ? palette.inkTertiary : palette.inkSecondary)
                        .lineLimit(1)
                        .padding(.leading, 11)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isHovered {
                HStack(spacing: 2) {
                    MenuBarRowIconButton(
                        systemImage: message.isRead ? "envelope.badge" : "envelope.open",
                        helpText: MenuBarNotificationL10n.string(
                            message.isRead ? "menubar.action.mark_unread" : "menubar.action.mark_read",
                            localeCode: localeCode
                        ),
                        isDisabled: isBusy,
                        action: onToggleRead
                    )
                    MenuBarRowIconButton(
                        systemImage: "archivebox",
                        helpText: MenuBarNotificationL10n.string("menubar.action.archive", localeCode: localeCode),
                        isDisabled: isBusy,
                        action: onArchive
                    )
                    MenuBarRowIconButton(
                        systemImage: message.isStarred ? "star.fill" : "star",
                        isActive: message.isStarred,
                        activeTint: palette.accentStar,
                        helpText: MenuBarNotificationL10n.string(
                            message.isStarred ? "menubar.action.unstar" : "menubar.action.star",
                            localeCode: localeCode
                        ),
                        isDisabled: isBusy,
                        action: onToggleStar
                    )
                }
                .transition(.opacity)
            } else {
                HStack(spacing: 4) {
                    if message.isStarred {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.accentStar)
                    }
                    Text(time)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space2)
        .padding(.vertical, 6)
        .background(
            rowShape.fill(isHovered ? palette.surfaceHover : Color.clear)
        )
        .contentShape(rowShape)
        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        .onHover { isHovered = $0 }
    }
}

private struct MenuBarRowIconButton: View {
    let systemImage: String
    var isActive: Bool = false
    var activeTint: Color? = nil
    let helpText: String
    var isDisabled: Bool = false
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
        let tint = activeTint ?? palette.accentPrimary

        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                .foregroundStyle(
                    isActive
                        ? tint
                        : (isHovered ? palette.inkPrimary : palette.inkSecondary)
                )
                .frame(width: 22, height: 22)
                .background(
                    shape.fill(
                        isActive
                            ? tint.opacity(palette.isDark ? 0.20 : 0.13)
                            : (isHovered ? palette.surfaceCardElevated : palette.surfaceSubtle)
                    )
                )
                .overlay(
                    shape.strokeBorder(
                        isHovered ? palette.borderStrong : palette.borderSubtle,
                        lineWidth: 0.75
                    )
                )
                .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94))
        .focusEffectDisabled()
        .disabled(isDisabled)
        .onHover { isHovered = $0 }
        .help(helpText)
        .accessibilityLabel(helpText)
    }
}

private struct MenuBarActionRow: View {
    let title: String
    let systemImage: String
    var shortcut: String? = nil
    var isSubtle: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    var body: some View {
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        Button(action: action) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isSubtle ? palette.inkSecondary : palette.inkPrimary)
                    .frame(width: 16)
                Text(title)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(isSubtle ? palette.inkSecondary : palette.inkPrimary)
                Spacer()
                if let shortcut {
                    PlumeKeycapBadge(text: shortcut)
                }
            }
            .padding(.horizontal, PlumeMetrics.space2)
            .padding(.vertical, 6)
            .background(
                rowShape.fill(isHovered && !isDisabled ? palette.surfaceHover : Color.clear)
            )
            .contentShape(rowShape)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.5 : 1)
        .onHover { isHovered = $0 }
    }
}
