import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI

package struct SubscriptionHubListView: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @Binding private var searchQuery: String
    @State private var sortOption: SubscriptionSortOption = .recent
    @State private var isMultiSelectMode: Bool = false
    @State private var selectedBulkSenders: Set<String> = []
    @State private var showBulkUnsubscribeConfirm: Bool = false
    @State private var showDigestIssue: Bool = false
    @State private var senderToReveal: String?

    private var feedController: SubscriptionFeedController {
        SubscriptionFeedController.shared(for: store)
    }

    private var isBulkProcessing: Bool {
        store.isUnsubscribingSender == "__bulk__"
    }

    private var inactiveCount: Int {
        store.subscriptions.filter { $0.isInactive && !$0.isUnsubscribed }.count
    }

    private var filteredSubscriptions: [SubscriptionSenderSummary] {
        SubscriptionHubFilterEngine.filterAndSort(
            store.subscriptions,
            filter: store.subscriptionFilter,
            query: searchQuery,
            sort: sortOption
        )
    }

    private var emptyPresentation: SubscriptionEmptyPresentation {
        SubscriptionEmptyPresentation(
            hasSubscriptions: !store.subscriptions.isEmpty,
            hasVisibleSubscriptions: !filteredSubscriptions.isEmpty,
            isLoading: store.isLoadingSubscriptions,
            query: searchQuery
        )
    }

    private var inactiveSelectableInFiltered: Set<String> {
        SubscriptionHubFilterEngine.inactiveSelectableAddresses(in: filteredSubscriptions)
    }

    private var bulkStats: SubscriptionBulkSelectionStats {
        SubscriptionHubFilterEngine.selectionStats(
            for: store.subscriptions,
            selectedAddresses: selectedBulkSenders
        )
    }

    private var selectedBulkSenderModels: [SubscriptionSenderSummary] {
        store.subscriptions.filter { selectedBulkSenders.contains($0.senderAddr) }
    }


    package init(
        store: AppStore,
        searchQuery: Binding<String>
    ) {
        self.store = store
        self._searchQuery = searchQuery
    }
    package var body: some View {
        let presentation = emptyPresentation
        VStack(spacing: 0) {
            hubHeader

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            if feedController.mode == .feed {
                SubscriptionFeedSidebarPanel(store: store, controller: feedController)
            } else if presentation == .loading {
                VStack(spacing: PlumeMetrics.space3) {
                    ProgressView()
                        .controlSize(.regular)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if presentation == .noSubscriptions {
                SubscriptionHubEmptyState(
                    icon: "newspaper",
                    title: store.l("subscriptions.empty_list.title"),
                    subtitle: store.l("subscriptions.empty_list.subtitle")
                )
            } else if let recovery = presentation.recovery {
                let isSearch = presentation == .noSearchResults
                SubscriptionHubEmptyState(
                    icon: isSearch ? "magnifyingglass" : "line.3.horizontal.decrease.circle",
                    title: isSearch
                        ? SubscriptionBulkCleanupL10n.string(
                            "subs_bulk.empty_search.title",
                            localeCode: store.effectiveLocaleCode
                        )
                        : store.l("subscriptions.empty_filter.title"),
                    actionTitle: SubscriptionBulkCleanupL10n.string(
                        recovery.titleKey,
                        localeCode: store.effectiveLocaleCode
                    ),
                    action: {
                        recovery.apply(query: $searchQuery, filter: $store.subscriptionFilter)
                    }
                )
                .disabled(isBulkProcessing)
            } else if isMultiSelectMode {
                List {
                    ForEach(filteredSubscriptions) { sender in
                        let isChecked = selectedBulkSenders.contains(sender.senderAddr)
                        Button {
                            toggleBulkSelection(sender.senderAddr)
                        } label: {
                            SubscriptionSenderRowView(
                                sender: sender,
                                isSelected: isChecked,
                                isMultiSelectMode: true,
                                isBulkChecked: isChecked,
                                store: store
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            SubscriptionBulkCleanupL10n.formatted(
                                "subs_bulk.row.select_toggle",
                                localeCode: store.effectiveLocaleCode,
                                sender.displayName
                            )
                        )
                        .listRowInsets(EdgeInsets(top: 3, leading: 8, bottom: 3, trailing: 8))
                        .listRowSeparator(.hidden)
                        .listRowBackground(palette.canvasList)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(palette.canvasList)
            } else {
                singleSelectionList
            }

            if feedController.mode == .manage && isMultiSelectMode {
                SubscriptionBulkActionBar(
                    stats: bulkStats,
                    inactiveSelectableCount: inactiveSelectableInFiltered.count,
                    isProcessing: isBulkProcessing,
                    localeCode: store.effectiveLocaleCode,
                    onSelectInactive: {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            selectedBulkSenders.formUnion(inactiveSelectableInFiltered)
                        }
                    },
                    onClearSelection: {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            selectedBulkSenders.removeAll()
                        }
                    },
                    onBatchArchive: {
                        let addrs = Array(selectedBulkSenders)
                        Task {
                            let result = await store.batchArchiveSubscriptionSenders(addrs)
                            if result.failedCount == 0 && result.processedCount > 0 {
                                selectedBulkSenders.removeAll()
                            }
                        }
                    },
                    onRequestBatchUnsubscribe: {
                        showBulkUnsubscribeConfirm = true
                    }
                )
                .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
            }
        }
        .background(palette.canvasList)
        .navigationTitle(SmartFolder.subscriptions.localizedTitle(localeCode: store.effectiveLocaleCode))
        .alert(
            SubscriptionBulkCleanupL10n.formatted(
                "subs_bulk.confirm.title",
                localeCode: store.effectiveLocaleCode,
                Int64(bulkStats.selectedCount)
            ),
            isPresented: $showBulkUnsubscribeConfirm
        ) {
            Button(
                SubscriptionBulkCleanupL10n.string(
                    "subs_bulk.confirm.confirm_btn",
                    localeCode: store.effectiveLocaleCode
                ),
                role: .destructive
            ) {
                let targets = selectedBulkSenderModels
                Task {
                    let result = await store.batchUnsubscribeSubscriptionSenders(
                        targets,
                        archiveExisting: true
                    )
                    if result.failedCount == 0 && result.processedCount > 0 {
                        selectedBulkSenders.removeAll()
                    }
                }
            }
            Button(
                SubscriptionBulkCleanupL10n.string(
                    "subs_bulk.confirm.cancel_btn",
                    localeCode: store.effectiveLocaleCode
                ),
                role: .cancel
            ) {}
        } message: {
            Text(
                SubscriptionBulkCleanupL10n.formatted(
                    "subs_bulk.confirm.message",
                    localeCode: store.effectiveLocaleCode,
                    Int64(bulkStats.selectedCount),
                    Int64(bulkStats.totalMessageCount)
                )
            )
        }
        .sheet(isPresented: $showDigestIssue) {
            SubscriptionDigestIssueSheetView(store: store)
        }
        .onChange(of: senderSelectionSnapshot, initial: true) { previous, current in
            let update = SubscriptionSenderSelection.reconcile(
                from: previous == current ? nil : previous,
                to: current
            )
            if store.selectedSubscriptionSender != update.selectedAddress {
                store.selectedSubscriptionSender = update.selectedAddress
            }
            if let address = update.revealAddress {
                senderToReveal = address
            } else if senderToReveal != update.selectedAddress || current.mode != .manage || current.isMultiSelectMode {
                senderToReveal = nil
            }
        }
        .onChange(of: store.subscriptions) { _, updated in
            let validAddrs = Set(updated.map(\.senderAddr))
            selectedBulkSenders.formIntersection(validAddrs)
        }
    }

    private var senderSelectionSnapshot: SubscriptionSenderSelection.Snapshot {
        SubscriptionSenderSelection.Snapshot(
            sourceAddresses: store.subscriptions.map(\.senderAddr),
            visibleAddresses: filteredSubscriptions.map(\.senderAddr),
            selectedAddress: store.selectedSubscriptionSender,
            filter: store.subscriptionFilter,
            query: searchQuery,
            sort: sortOption,
            mode: feedController.mode,
            isMultiSelectMode: isMultiSelectMode,
            isWaitingForSenders: store.isLoadingSubscriptions && store.subscriptions.isEmpty
        )
    }

    private var singleSelectionList: some View {
        ScrollViewReader { proxy in
            List(selection: $store.selectedSubscriptionSender) {
                ForEach(filteredSubscriptions) { sender in
                    let isSelected = store.selectedSubscriptionSender == sender.senderAddr
                    SubscriptionSenderRowView(
                        sender: sender,
                        isSelected: isSelected,
                        isMultiSelectMode: false,
                        isBulkChecked: false,
                        store: store
                    )
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .tag(sender.senderAddr)
                    .id(sender.senderAddr)
                    .listRowInsets(EdgeInsets(top: 3, leading: 8, bottom: 3, trailing: 8))
                    .listRowSeparator(.hidden)
                    .listRowBackground(palette.canvasList)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(palette.canvasList)
            .task(id: senderToReveal) { [senderToReveal] in
                guard let address = senderToReveal else { return }
                // 等列表处理新行后再定位，避免在异步加载和筛选后滚向旧行。
                await Task.yield()
                guard !Task.isCancelled,
                      address == store.selectedSubscriptionSender,
                      address == self.senderToReveal else { return }
                proxy.scrollTo(address)
                self.senderToReveal = nil
            }
        }
    }

    private func toggleBulkSelection(_ senderAddr: String) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if selectedBulkSenders.contains(senderAddr) {
                selectedBulkSenders.remove(senderAddr)
            } else {
                selectedBulkSenders.insert(senderAddr)
            }
            store.selectedSubscriptionSender = senderAddr
        }
    }

    private var hubHeader: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: PlumeMetrics.space2) {
                    hubTitleCluster
                    Spacer(minLength: PlumeMetrics.space2)
                    hubActionButtons
                }

                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(spacing: PlumeMetrics.space2) {
                        hubTitleCluster
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: PlumeMetrics.space2) {
                        hubActionButtons
                        Spacer(minLength: 0)
                    }
                }
            }

            SubscriptionHubModeSwitcher(
                store: store,
                controller: feedController,
                onWillEnterFeed: {
                    if isMultiSelectMode {
                        isMultiSelectMode = false
                        selectedBulkSenders.removeAll()
                    }
                }
            )

            if feedController.mode == .manage {
                HStack(spacing: PlumeMetrics.space1 + 2) {
                    ForEach(SubscriptionFilter.allCases) { filter in
                        filterPill(filter)
                    }
                    Spacer(minLength: 0)
                }

                SubscriptionHubSearchAndSortToolbar(
                    searchQuery: $searchQuery,
                    sortOption: $sortOption,
                    isMultiSelectMode: $isMultiSelectMode,
                    localeCode: store.effectiveLocaleCode,
                    isDisabled: store.subscriptions.isEmpty || isBulkProcessing,
                    onToggleMultiSelect: {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            isMultiSelectMode.toggle()
                            if !isMultiSelectMode {
                                selectedBulkSenders.removeAll()
                            }
                        }
                    }
                )
            } else {
                Text(
                    SubscriptionFeedL10n.formatted(
                        "subs_feed.sidebar.active_banner",
                        localeCode: store.effectiveLocaleCode,
                        Int64(feedController.senderOptions.count)
                    )
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(reduceTransparency ? palette.canvasList : palette.canvasList.opacity(0.95))
    }

    private var hubTitleCluster: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentPrimarySoft)
                Image(systemName: "newspaper")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 1) {
                Text(SmartFolder.subscriptions.localizedTitle(localeCode: store.effectiveLocaleCode))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(store.lf("subscriptions.header.count", Int64(store.subscriptions.count)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var hubActionButtons: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button { showDigestIssue = true } label: {
                HStack(spacing: 4) {
                    Image(systemName: "book.pages").font(.system(size: 10.5, weight: .semibold))
                    Text(SubscriptionDigestL10n.string("subs_digest.hub.button", localeCode: store.effectiveLocaleCode))
                        .lineLimit(1)
                }
                .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, PlumeMetrics.space2 + 2).padding(.vertical, 5)
                .background(Capsule().fill(palette.accentPrimarySoft))
                .overlay(Capsule().strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .fixedSize(horizontal: true, vertical: false)
            .help(SubscriptionDigestL10n.string("subs_digest.hub.button_help", localeCode: store.effectiveLocaleCode))

            Button {
                Task { await store.runAiSubscriptionDigest() }
            } label: {
                HStack(spacing: 5) {
                    if store.isLoadingSubscriptionDigest {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.72)
                            .frame(width: 12, height: 12)
                        Text(store.l("subscriptions.ai_digest.loading"))
                            .lineLimit(1)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(store.l("subscriptions.ai_digest.button"))
                            .lineLimit(1)
                    }
                }
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, PlumeMetrics.space2 + 2)
                .padding(.vertical, 5)
                .background(
                    Capsule().fill(palette.accentAiSoft)
                )
                .overlay(
                    Capsule().strokeBorder(
                        palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22),
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .fixedSize(horizontal: true, vertical: false)
            .disabled(store.isLoadingSubscriptionDigest)
        }
    }

    @ViewBuilder
    private func filterPill(_ filter: SubscriptionFilter) -> some View {
        let isActive = store.subscriptionFilter == filter
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                store.subscriptionFilter = filter
            }
        } label: {
            HStack(spacing: 4) {
                Text(filter.localizedTitle(localeCode: store.effectiveLocaleCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isActive ? .semibold : .medium)
                if filter == .inactive && inactiveCount > 0 {
                    Text("\(inactiveCount)")
                        .plumeFont(PlumeTypography.badgeCount)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            Capsule().fill(
                                isActive
                                    ? palette.accentWarning.opacity(palette.isDark ? 0.32 : 0.22)
                                    : palette.accentWarningSoft
                            )
                        )
                        .foregroundStyle(palette.accentWarning)
                }
            }
            .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                Capsule().fill(isActive ? palette.surfaceSelection : palette.surfaceSubtle)
            )
            .overlay(
                Capsule().strokeBorder(
                    isActive ? palette.surfaceSelectionBorder : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .fixedSize(horizontal: true, vertical: false)
    }
}

private struct SubscriptionSenderRowView: View {
    let sender: SubscriptionSenderSummary
    let isSelected: Bool
    let isMultiSelectMode: Bool
    let isBulkChecked: Bool
    let store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    private var avatarMonogram: String {
        let trimmed = sender.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.first.map { String($0).uppercased() } ?? "@"
    }

    private var avatarColor: Color {
        if let acct = store.accounts.first(where: { $0.id == sender.accountId }) {
            return acct.color.swiftUIColor
        }
        return palette.accentPrimary
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
            if isMultiSelectMode {
                Image(systemName: isBulkChecked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isBulkChecked ? palette.accentPrimary : palette.inkTertiary)
                    .padding(.top, 7)
                    .transition(.opacity)
            }

            PlumeAvatarBadge(
                monogram: avatarMonogram,
                color: avatarColor,
                size: 30,
                shape: .squircle
            )
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(sender.displayName)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if sender.isUnsubscribed {
                        statusPill(
                            text: store.l("subscriptions.badge.unsubscribed"),
                            fg: palette.accentSuccess,
                            bg: palette.accentSuccessSoft
                        )
                    } else if sender.isInactive {
                        statusPill(
                            text: store.l("subscriptions.badge.inactive"),
                            fg: palette.accentWarning,
                            bg: palette.accentWarningSoft
                        )
                    }
                }

                Text(sender.senderAddr)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                HStack(spacing: 5) {
                    Text(store.lf("subscriptions.row.recent_30d", Int64(sender.recent30dCount)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)

                    Text("·")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)

                    Text(store.lf("subscriptions.row.read_rate", Int64(sender.readRatePct)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(sender.isInactive && !sender.isUnsubscribed ? palette.accentWarning : palette.inkSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)

                    if sender.unreadCount > 0 {
                        Text("·")
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        Text(
                            SubscriptionBulkCleanupL10n.formatted(
                                "subs_bulk.row.unread_count",
                                localeCode: store.effectiveLocaleCode,
                                Int64(sender.unreadCount)
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    }

                    Spacer(minLength: 0)
                }

                SubscriptionReadHealthBar(
                    sender: sender,
                    localeCode: store.effectiveLocaleCode
                )
                .padding(.top, 1)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(
            shape.fill(
                isSelected
                    ? palette.surfaceSelection
                    : (isHovered ? palette.surfaceHover : Color.clear)
            )
        )
        .overlay(
            shape.strokeBorder(
                isSelected ? palette.surfaceSelectionBorder : Color.clear,
                lineWidth: 1
            )
        )
        .contentShape(shape)
        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        .onHover { isHovered = $0 }
    }

    private func statusPill(text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }
}

struct SubscriptionHubEmptyState: View {
    let icon: String
    let title: String
    private let subtitle: String?
    private let actionTitle: String?
    private let action: (() -> Void)?

    @Environment(\.plumePalette) private var palette

    init(
        icon: String,
        title: String,
        subtitle: String? = nil,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                Circle()
                    .fill(palette.accentPrimarySoft)
                    .frame(width: 56, height: 56)
                Circle()
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.30 : 0.18), lineWidth: 1)
                    .frame(width: 56, height: 56)
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(palette.accentPrimary)
            }

            VStack(spacing: 4) {
                Text(title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                if let subtitle {
                    Text(subtitle)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 300)
                }
            }

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }
}
