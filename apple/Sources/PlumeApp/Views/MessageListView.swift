import PlumeModels
import SwiftUI

struct MessageListView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) var openWindow
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @FocusState var isSearchFocused: Bool
    @Namespace var splitInboxNamespace
    @State var hoveredSplitTab: InboxTriageFilter? = nil
    @State var showQuickFilterPopover: Bool = false
    @State var quickFilterFromDraft: String = ""
    @State var showSaveViewPopover: Bool = false
    @State var saveViewNameDraft: String = ""
    @State var saveViewIconDraft: String = "bookmark.fill"
    @State var saveViewColorDraft: String = "indigo"
    @State var isSavingView: Bool = false
    @State var showBulkLabelPopover: Bool = false
    @State var showInsightsSheet: Bool = false
    @State var followUpFilter: FollowUpRadarFilter = .all
    @State var followUpSort: FollowUpRadarSort = .mostUrgent
    @State var snoozedFilter: SnoozedQueueFilter = .all
    @State var snoozedSort: SnoozedQueueSort = .soonestWake
    @State var sentFilter: SentReplyRadarFilter = .all
    @State var sentSort: SentReplyRadarSort = .oldestUnanswered
    @State var sentThreadCounts: [String: Int] = [:]
    @State var otpFilter: OtpVaultFilter = .all
    @State var otpSort: OtpVaultSort = .activeFirst
    @State var needsReplyFilter: NeedsReplySlaBucket = .all
    @State var needsReplySort: NeedsReplySlaSort = .longestWaiting
    @State var draftsFilter: DraftsTriageFilter = .all
    @State var draftsSort: DraftsTriageSort = .newestEdited
    @State var isCleaningStaleDrafts: Bool = false

    var isBulkSelecting: Bool {
        if case .smart(.scheduled) = store.selection {
            return false
        }
        return store.selectedMessageIds.count > 1
    }

    var isFollowUpView: Bool {
        store.selection == .smart(.followUp)
    }

    var isSnoozedView: Bool {
        store.selection == .smart(.snoozed)
    }

    var isSentView: Bool {
        store.selection == .smart(.sent)
    }

    var isOtpView: Bool {
        store.selection == .smart(.verificationCodes)
    }

    var isNeedsReplyView: Bool {
        store.selection == .smart(.needsReply)
    }

    var isDraftsView: Bool {
        store.selection == .smart(.drafts)
    }

    var vipAddressSet: Set<String> {
        var vips = Set(
            store.senderPreferences
                .filter { $0.isVip == true }
                .map { SenderPreference.normalizedAddress($0.senderAddr) }
                .filter { !$0.isEmpty }
        )
        for msg in store.messages where msg.isVip {
            let norm = SenderPreference.normalizedAddress(msg.from.address)
            if !norm.isEmpty {
                vips.insert(norm)
            }
        }
        return vips
    }

    var displayedMessages: [MessageSummary] {
        if isNeedsReplyView {
            return NeedsReplySlaEngine.filterAndSort(
                store.messages,
                vipAddresses: vipAddressSet,
                filter: needsReplyFilter,
                sort: needsReplySort
            )
        }
        if isFollowUpView {
            return FollowUpRadarEngine.filterAndSort(
                store.messages,
                filter: followUpFilter,
                sort: followUpSort
            )
        }
        if isSnoozedView {
            return SnoozedQueueEngine.filterAndSort(
                store.messages,
                filter: snoozedFilter,
                sort: snoozedSort
            )
        }
        if isSentView {
            return SentReplyRadarEngine.filterAndSort(
                store.messages,
                filter: sentFilter,
                sort: sentSort,
                threadCounts: sentThreadCounts
            )
        }
        if isOtpView {
            return OtpVaultEngine.filterAndSort(
                store.messages,
                filter: otpFilter,
                sort: otpSort
            )
        }
        if isDraftsView {
            return DraftsTriageEngine.filterAndSort(
                store.messages,
                filter: draftsFilter,
                sort: draftsSort
            )
        }
        return store.messages
    }

    var dateSections: [MessageDateSection<MessageSummary>] {
        MessageDateGroup.groupMessages(displayedMessages)
    }

    var body: some View {
        VStack(spacing: 0) {
            if case .smart(.scheduled) = store.selection {
                scheduledHeaderBar
            } else {
                searchAndFilterHeader
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
                .overlay(alignment: .bottom) {
                    HairlineSyncProgressBar(activity: store.syncActivity, isSyncing: store.isSyncing)
                }

            if case .smart(.unifiedInbox) = store.selection, store.screenerPendingCount > 0 {
                screenerBannerPill
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }

            if isFollowUpView && !store.messages.isEmpty {
                followUpRadarBar
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }

            if isSnoozedView && !store.messages.isEmpty {
                snoozedQueueBar
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }

            if isSentView && !store.messages.isEmpty {
                sentReplyRadarBar
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }

            if isOtpView && !store.messages.isEmpty {
                otpVaultCommandBar
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }

            if isNeedsReplyView && !store.messages.isEmpty {
                needsReplySlaBar
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }

            if isDraftsView && !store.messages.isEmpty {
                draftsTriageBar
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }

            ZStack(alignment: .bottom) {
                contentBody

                VStack(spacing: PlumeMetrics.space2) {
                    if let undoEntry = store.activeTriageUndoEntry {
                        TriageUndoToastView(
                            entry: undoEntry,
                            localeCode: store.effectiveLocaleCode,
                            isUndoing: store.isPerformingTriageUndo,
                            onUndo: {
                                Task { await store.performTriageUndo() }
                            },
                            onDismiss: {
                                store.dismissTriageUndoToast()
                            }
                        )
                        .transition(PlumeMotion.scaleRevealTransition(anchor: .bottom, reduceMotion: reduceMotion))
                    }

                    if isBulkSelecting {
                        bulkActionBar
                            .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
                    }
                }
                .padding(.horizontal, PlumeMetrics.space3)
                .padding(.bottom, PlumeMetrics.space3)
            }
            .animation(
                PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
                value: isBulkSelecting
            )
            .animation(
                PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
                value: store.activeTriageUndoEntry?.id
            )
        }
        .background(palette.canvasList)
        .navigationTitle(headerTitle)
        .alert(store.l("trash.empty_confirm.title"), isPresented: $store.showEmptyTrashConfirm) {
            Button(store.l("action.cancel"), role: .cancel) {}
            Button(store.l("trash.empty_confirm.confirm"), role: .destructive) {
                Task { await store.emptyCurrentTrash() }
            }
        } message: {
            Text(store.lf("trash.empty_confirm.message", Int64(store.messages.count)))
        }
        .sheet(isPresented: $store.showScreenerSheet) {
            ScreenerSheetView(store: store)
        }
        .sheet(isPresented: $showInsightsSheet) {
            InboxInsightsSheetView(store: store)
        }
        .task(id: store.isConnected) {
            if store.isConnected {
                await store.loadScreenerPending()
            }
        }
        .onChange(of: store.selection) { _, newSelection in
            if case .smart(.unifiedInbox) = newSelection, store.isConnected {
                Task { await store.loadScreenerPending() }
            }
            if case .smart(.followUp) = newSelection {
                followUpFilter = .all
            }
            if case .smart(.snoozed) = newSelection {
                snoozedFilter = .all
            }
            if case .smart(.sent) = newSelection {
                sentFilter = .all
            }
            if case .smart(.verificationCodes) = newSelection {
                otpFilter = .all
            }
            if case .smart(.needsReply) = newSelection {
                needsReplyFilter = .all
            }
            if case .smart(.drafts) = newSelection {
                draftsFilter = .all
            }
        }
        .animation(
            PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
            value: store.screenerPendingCount > 0
        )
    }

    // MARK: - Screener Banner Pill

    private var screenerBannerPill: some View {
        let count = store.screenerPendingCount
        let localeCode = store.effectiveLocaleCode
        let title = count == 1
            ? ScreenerL10n.string("screener.banner.title_one", localeCode: localeCode)
            : ScreenerL10n.format("screener.banner.title_many", localeCode: localeCode, Int64(count))

        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "person.badge.shield.checkmark.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)

            Text(title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)

            Button {
                Task { await store.openScreenerSheet() }
            } label: {
                Text(ScreenerL10n.string("screener.banner.review", localeCode: localeCode))
                    .plumeFont(PlumeTypography.badgeCount)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                    .overlay(
                        Capsule().strokeBorder(
                            palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24),
                            lineWidth: 1
                        )
                    )
            }
            .buttonStyle(PlumePressButtonStyle())
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.30 : 0.18), lineWidth: 1)
        )
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.top, PlumeMetrics.space2)
        .padding(.bottom, 2)
    }

    // MARK: - Compact Unified Header

    private var scheduledHeaderBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(store.lf("scheduled.count", Int64(store.outboxItems.count)))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    // MARK: - Main Content Body

    @ViewBuilder
    private var contentBody: some View {
        if case .smart(.scheduled) = store.selection {
            scheduledOutboxList
        } else if store.isLoadingMessages && store.messages.isEmpty {
            ProgressView()
                .controlSize(.regular)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if displayedMessages.isEmpty {
            contextualEmptyStateView
        } else {
            messageList
        }
    }

    @ViewBuilder
    private var contextualEmptyStateView: some View {
        if !store.searchText.isEmpty {
            PlumeListEmptyState(
                systemImage: "magnifyingglass",
                title: store.l("list.search_empty.title"),
                subtitle: store.l("list.search_empty.description"),
                actionTitle: store.l("list.search.clear"),
                action: { store.clearSearch() }
            )
        } else if InboxZeroEligibility.shouldShowInboxZero(
            isUnifiedInbox: store.selection == .smart(.unifiedInbox),
            searchText: store.searchText,
            unreadOnly: store.unreadOnly,
            isLoading: store.isLoadingMessages,
            messageCount: store.messages.count
        ) {
            InboxZeroStateView(
                localeCode: store.effectiveLocaleCode,
                activeFilter: store.inboxTriageFilter,
                todayTriagedCount: store.todayTriagedCount,
                smartCounts: store.smartCounts,
                isSyncing: store.isSyncing,
                onJumpSmartFolder: { sf in
                    store.selectSidebar(.smart(sf))
                },
                onShowAllInbox: {
                    Task { await store.setInboxTriageFilter(.all) }
                },
                onSyncNow: {
                    Task { await store.syncAllAccounts() }
                }
            )
        } else {
            switch store.selection {
            case .smart(.snoozed):
                if !store.messages.isEmpty && snoozedFilter != .all {
                    let filterTitle = snoozedFilter.localizedTitle(localeCode: store.effectiveLocaleCode)
                    PlumeListEmptyState(
                        systemImage: snoozedFilter.systemImage,
                        title: SnoozedQueueL10n.format("snoozed.queue.filtered_empty.title", localeCode: store.effectiveLocaleCode, filterTitle),
                        subtitle: SnoozedQueueL10n.string("snoozed.queue.filtered_empty.subtitle", localeCode: store.effectiveLocaleCode),
                        actionTitle: SnoozedQueueL10n.string("snoozed.queue.filtered_empty.show_all", localeCode: store.effectiveLocaleCode),
                        action: { snoozedFilter = .all }
                    )
                } else {
                    PlumeListEmptyState(
                        systemImage: "clock",
                        title: store.l("snoozed.empty.title"),
                        subtitle: store.l("snoozed.empty.description"),
                        actionTitle: nil,
                        action: nil
                    )
                }
            case .smart(.followUp):
                if !store.messages.isEmpty && followUpFilter != .all {
                    let filterTitle = followUpFilter.localizedTitle(localeCode: store.effectiveLocaleCode)
                    PlumeListEmptyState(
                        systemImage: followUpFilter.systemImage,
                        title: FollowUpRadarL10n.format("followup.radar.filtered_empty.title", localeCode: store.effectiveLocaleCode, filterTitle),
                        subtitle: FollowUpRadarL10n.string("followup.radar.filtered_empty.subtitle", localeCode: store.effectiveLocaleCode),
                        actionTitle: FollowUpRadarL10n.string("followup.radar.filtered_empty.show_all", localeCode: store.effectiveLocaleCode),
                        action: { followUpFilter = .all }
                    )
                } else {
                    PlumeListEmptyState(
                        systemImage: "bell.badge",
                        title: store.l("followup.empty.title"),
                        subtitle: store.l("followup.empty.description"),
                        actionTitle: nil,
                        action: nil
                    )
                }
            case .smart(.sent):
                if !store.messages.isEmpty && sentFilter != .all {
                    let filterTitle = sentFilter.localizedTitle(localeCode: store.effectiveLocaleCode)
                    PlumeListEmptyState(
                        systemImage: sentFilter.systemImage,
                        title: SentReplyRadarL10n.format("sent.radar.filtered_empty.title", localeCode: store.effectiveLocaleCode, filterTitle),
                        subtitle: SentReplyRadarL10n.string("sent.radar.filtered_empty.subtitle", localeCode: store.effectiveLocaleCode),
                        actionTitle: SentReplyRadarL10n.string("sent.radar.filtered_empty.show_all", localeCode: store.effectiveLocaleCode),
                        action: { sentFilter = .all }
                    )
                } else {
                    PlumeListEmptyState(
                        systemImage: "paperplane",
                        title: store.l("list.empty.title"),
                        subtitle: store.l("list.empty.description"),
                        actionTitle: nil,
                        action: nil
                    )
                }
            case .smart(.needsReply):
                if !store.messages.isEmpty && needsReplyFilter != .all {
                    let filterTitle = needsReplyFilter.localizedTitle(localeCode: store.effectiveLocaleCode)
                    PlumeListEmptyState(
                        systemImage: needsReplyFilter.systemImage,
                        title: NeedsReplySlaL10n.format("needs_reply.sla.filtered_empty.title", localeCode: store.effectiveLocaleCode, filterTitle),
                        subtitle: NeedsReplySlaL10n.string("needs_reply.sla.filtered_empty.subtitle", localeCode: store.effectiveLocaleCode),
                        actionTitle: NeedsReplySlaL10n.string("needs_reply.sla.filtered_empty.show_all", localeCode: store.effectiveLocaleCode),
                        action: { needsReplyFilter = .all }
                    )
                } else {
                    PlumeListEmptyState(
                        systemImage: "tray",
                        title: store.l("list.empty.title"),
                        subtitle: store.l("list.empty.description"),
                        actionTitle: nil,
                        action: nil
                    )
                }
            case .smart(.verificationCodes):
                otpVaultEmptyStateView()
            case .smart(.unifiedInbox) where store.inboxTriageFilter != .all:
                let filter = store.inboxTriageFilter
                let filterTitle = filter.localizedTitle(localeCode: store.effectiveLocaleCode)
                PlumeListEmptyState(
                    systemImage: filter.systemImage,
                    title: store.lf("triage.filter.empty.title", filterTitle),
                    subtitle: store.l(
                        filter == .vip
                            ? "triage.filter.empty.vip_description"
                            : "triage.filter.empty.description"
                    ),
                    actionTitle: store.l("triage.filter.empty.show_all"),
                    action: {
                        Task { await store.setInboxTriageFilter(.all) }
                    }
                )
            case .smart(.drafts) where !store.messages.isEmpty && draftsFilter != .all:
                let filterTitle = draftsFilter.localizedTitle(localeCode: store.effectiveLocaleCode)
                PlumeListEmptyState(
                    systemImage: draftsFilter.systemImage,
                    title: DraftsTriageL10n.format("drafts.triage.filtered_empty.title", localeCode: store.effectiveLocaleCode, filterTitle),
                    subtitle: DraftsTriageL10n.string("drafts.triage.filtered_empty.subtitle", localeCode: store.effectiveLocaleCode),
                    actionTitle: DraftsTriageL10n.string("drafts.triage.filtered_empty.show_all", localeCode: store.effectiveLocaleCode),
                    action: { draftsFilter = .all }
                )
            case .label:
                PlumeListEmptyState(
                    systemImage: "tag",
                    title: store.l("list.empty.title"),
                    subtitle: store.l("list.empty.description"),
                    actionTitle: nil,
                    action: nil
                )
            default:
                PlumeListEmptyState(
                    systemImage: "tray",
                    title: store.l("list.empty.title"),
                    subtitle: store.l("list.empty.description"),
                    actionTitle: nil,
                    action: nil
                )
            }
        }
    }

    // MARK: - Scheduled Outbox List

    private var scheduledOutboxList: some View {
        Group {
            if store.outboxItems.isEmpty {
                PlumeListEmptyState(
                    systemImage: "calendar.badge.clock",
                    title: store.l("scheduled.empty"),
                    subtitle: nil,
                    actionTitle: nil,
                    action: nil
                )
            } else {
                List(selection: $store.selectedOutboxId) {
                    ForEach(store.outboxItems) { item in
                        let isSelected = store.selectedOutboxId == item.id
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: PlumeMetrics.space2) {
                                Text(item.subject.isEmpty ? store.l("common.no_subject") : item.subject)
                                    .plumeFont(PlumeTypography.cardTitle)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text(item.status.localizedTitle(localeCode: store.effectiveLocaleCode))
                                    .plumeFont(PlumeTypography.badgeCount)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(palette.accentPrimarySoft))
                                    .foregroundStyle(palette.accentPrimary)
                            }
                            Text(store.lf("common.to_prefix", item.to.map(\.address).joined(separator: ", ")))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                            if let sendAt = item.sendAtTs {
                                let formatted = Date(timeIntervalSince1970: TimeInterval(sendAt)).formatted(
                                    Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
                                )
                                Text(store.lf("scheduled.send_at", formatted))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            if item.status == .scheduled || item.status == .undoWindow {
                                let isCanceling = store.cancelingOutboxIds.contains(item.id)
                                Button(role: .destructive) {
                                    Task { await store.undoSend(outboxId: item.id) }
                                } label: {
                                    HStack(spacing: 5) {
                                        if isCanceling {
                                            ProgressView()
                                                .controlSize(.small)
                                                .scaleEffect(0.7)
                                                .frame(width: 12, height: 12)
                                        }
                                        Text(store.l("action.cancel_send"))
                                            .plumeFont(PlumeTypography.caption)
                                            .fontWeight(.medium)
                                    }
                                    .foregroundStyle(palette.accentDanger)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .fill(isSelected ? palette.surfaceCardElevated : palette.accentDangerSoft)
                                    )
                                    .overlay(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .strokeBorder(
                                                palette.accentDanger.opacity(isSelected ? 0.42 : 0.28),
                                                lineWidth: 1
                                            )
                                    )
                                }
                                .buttonStyle(PlumePressButtonStyle())
                                .disabled(isCanceling)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .fill(isSelected ? palette.surfaceSelection : Color.clear)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .strokeBorder(
                                    isSelected
                                        ? (palette.isDark || palette.increasedContrast
                                            ? palette.surfaceSelectionBorder
                                            : palette.accentPrimary.opacity(0.18))
                                        : Color.clear,
                                    lineWidth: 1
                                )
                        )
                        .tag(item.id)
                        .listRowSeparator(.hidden)
                        .listRowBackground(palette.canvasList)
                        .listRowInsets(EdgeInsets(top: 2, leading: 6, bottom: 2, trailing: 6))
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(palette.canvasList)
            }
        }
    }

    // MARK: - Helpers

    var visibleItemCount: Int {
        if case .smart(.scheduled) = store.selection {
            return store.outboxItems.count
        }
        return displayedMessages.count
    }

    private var headerTitle: String {
        switch store.selection {
        case .smart(let sf):
            return sf.localizedTitle(localeCode: store.effectiveLocaleCode)
        case .folder(let accountId, let path, let name):
            if let folder = store.folders.first(where: { $0.accountId == accountId && $0.path == path }),
               let localized = folder.specialUse.localizedTitle(localeCode: store.effectiveLocaleCode) {
                return localized
            }
            return name
        case .label(let labelId):
            return store.labels.first(where: { $0.id == labelId })?.name ?? store.l("labels.manage")
        }
    }

    func accountColor(for accountId: String) -> Color {
        store.accounts.first(where: { $0.id == accountId })?.color.swiftUIColor ?? palette.accentPrimary
    }

    func tomorrowNineAm() -> Date {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date().addingTimeInterval(86400)
        return Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    private func fetchDetail(for msg: MessageSummary) async -> MessageDetail? {
        if let existing = store.selectedDetail, existing.summary.id == msg.id {
            return existing
        }
        do {
            return try await store.client.readMessage(id: msg.id, allowRemote: false)
        } catch {
            store.showError(error.localizedDescription)
            return nil
        }
    }

    func editDraft(for msg: MessageSummary) async {
        guard let detail = await fetchDetail(for: msg) else { return }
        store.prepareEditDraft(detail: detail)
        openWindow(id: "compose")
    }

    func forwardMessage(for msg: MessageSummary) async {
        guard let detail = await fetchDetail(for: msg) else { return }
        store.prepareForward(detail: detail)
        openWindow(id: "compose")
    }
}

// MARK: - Bespoke Plume Atelier Empty State

struct PlumeListEmptyState: View {
    let systemImage: String
    let title: String
    let subtitle: String?
    let actionTitle: String?
    let action: (() -> Void)?

    @Environment(\.plumePalette) private var palette

    var body: some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusLg + 2)
                    .fill(palette.surfaceCard)
                    .frame(width: 56, height: 56)
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusLg + 2)
                            .strokeBorder(
                                palette.isDark ? palette.specularRimGradient : LinearGradient(
                                    colors: [palette.borderSubtle, palette.borderSubtle],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1
                            )
                    )
                    .plumeShadow(palette.shadowContact)

                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .fill(palette.accentPrimarySoft)
                    .frame(width: 36, height: 36)

                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(palette.accentPrimary)
            }

            VStack(spacing: 4) {
                Text(title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .multilineTextAlignment(.center)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 240)
                }
            }

            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                        .overlay(
                            Capsule().strokeBorder(
                                palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.24),
                                lineWidth: 1
                            )
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
                .padding(.top, 2)
            }
        }
        .padding(PlumeMetrics.space6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
