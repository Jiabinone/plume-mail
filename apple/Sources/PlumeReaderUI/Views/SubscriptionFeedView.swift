import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI

/// Compact segmented `Manage | Feed` switcher rendered in Subscription Hub's header.
struct SubscriptionHubModeSwitcher: View {
    @Bindable var store: AppStore
    @Bindable var controller: SubscriptionFeedController
    let onWillEnterFeed: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 3) {
            ForEach(SubscriptionHubMode.allCases) { mode in
                let isSelected = controller.mode == mode
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        if mode == .feed { onWillEnterFeed() }
                        controller.setMode(mode, store: store)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: mode == .manage ? "slider.horizontal.3" : "text.book.closed")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(mode.localizedTitle(localeCode: store.effectiveLocaleCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                    }
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(isSelected ? palette.surfaceCardElevated : Color.clear)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
        }
        .padding(3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
        .accessibilityLabel(SubscriptionFeedL10n.string("subs_feed.a11y.mode_picker", localeCode: store.effectiveLocaleCode))
    }
}

/// Middle-column source filter list shown when Subscription Hub is in `.feed` mode.
struct SubscriptionFeedSidebarPanel: View {
    @Bindable var store: AppStore
    @Bindable var controller: SubscriptionFeedController

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var localeCode: String { store.effectiveLocaleCode }

    var body: some View {
        List {
            allSourcesRow
                .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
                .listRowSeparator(.hidden)
                .listRowBackground(palette.canvasList)

            ForEach(controller.senderOptions) { option in
                sourceRow(option)
                    .listRowInsets(EdgeInsets(top: 3, leading: 8, bottom: 3, trailing: 8))
                    .listRowSeparator(.hidden)
                    .listRowBackground(palette.canvasList)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(palette.canvasList)
    }

    private var allSourcesRow: some View {
        sidebarRowChrome(isSelected: controller.selectedSenderFilter == nil) {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                controller.setSenderFilter(nil, subscriptions: store.subscriptions)
            }
        } content: {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft)
                Image(systemName: "text.book.closed.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 28, height: 28)

            Text(SubscriptionFeedL10n.string("subs_feed.filter.all_senders", localeCode: localeCode))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)
            countPill(unread: controller.progress.unreadCount, total: nil)
        }
    }

    private func sourceRow(_ option: SubscriptionFeedSenderOption) -> some View {
        sidebarRowChrome(isSelected: controller.selectedSenderFilter == option.normalizedAddr) {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                controller.setSenderFilter(option.normalizedAddr, subscriptions: store.subscriptions)
            }
        } content: {
            PlumeAvatarBadge(name: option.displayName, size: 28, shape: .squircle)

            VStack(alignment: .leading, spacing: 1) {
                Text(option.displayName)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(option.unreadCount > 0 ? .semibold : .medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(option.normalizedAddr)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 4)
            countPill(unread: option.unreadCount, total: option.issueCount)
        }
    }

    private func sidebarRowChrome<Content: View>(
        isSelected: Bool,
        action: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return Button(action: action) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                content()
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, PlumeMetrics.space2)
            .background(shape.fill(isSelected ? palette.surfaceSelection : Color.clear))
            .overlay(shape.strokeBorder(isSelected ? palette.surfaceSelectionBorder : Color.clear, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func countPill(unread: Int, total: Int?) -> some View {
        if unread > 0 {
            Text("\(unread)")
                .plumeFont(PlumeTypography.badgeCount)
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentPrimarySoft))
        } else if let total {
            Text("\(total)")
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
        }
    }
}

/// HEY "The Feed"-inspired calm single-column editorial Newsletter Reading Feed.
struct SubscriptionFeedView: View {
    @Bindable var store: AppStore
    @Bindable var controller: SubscriptionFeedController

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var localeCode: String { store.effectiveLocaleCode }

    private var visibleUnreadCount: Int {
        controller.items.reduce(0) { $0 + ($1.isRead ? 0 : 1) }
    }

    private var selectedSenderLabel: String {
        if let addr = controller.selectedSenderFilter,
           let match = controller.senderOptions.first(where: { $0.normalizedAddr == addr }) {
            return match.displayName
        }
        return SubscriptionFeedL10n.string("subs_feed.filter.all_senders", localeCode: localeCode)
    }

    var body: some View {
        VStack(spacing: 0) {
            stickyFeedTopBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            feedContentArea
        }
        .background(palette.canvasDetail)
        .task { await controller.loadFeed(store: store) }
        .onChange(of: store.subscriptions) { _, updated in
            controller.syncSubscriptions(updated)
        }
    }

    // MARK: - Sticky Top Bar

    private var stickyFeedTopBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space2 + 2) {
                    ZStack {
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentPrimarySoft)
                        Image(systemName: "text.book.closed.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                    }
                    .frame(width: 30, height: 30)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(SubscriptionFeedL10n.string("subs_feed.header.title", localeCode: localeCode))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                        Text(SubscriptionFeedL10n.string("subs_feed.header.subtitle", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: PlumeMetrics.space2)
                progressPill
            }

            GeometryReader { geo in
                let width = max(0, geo.size.width)
                let fillColor = controller.progress.isAllCaughtUp ? palette.accentSuccess : palette.accentPrimary
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.surfaceSubtle)
                    Capsule()
                        .fill(fillColor)
                        .frame(width: width * controller.progress.ratio)
                        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: controller.progress.ratio)
                }
            }
            .frame(height: 3.5)
            .accessibilityLabel(
                SubscriptionFeedL10n.formatted(
                    "subs_feed.a11y.progress",
                    localeCode: localeCode,
                    Int64(controller.progress.readCount),
                    Int64(controller.progress.totalCount)
                )
            )

            ViewThatFits(in: .horizontal) {
                HStack(spacing: PlumeMetrics.space2) {
                    unreadOnlyToggleChip
                    senderFilterMenu
                    sortMenu
                    Spacer(minLength: PlumeMetrics.space2)
                    refreshButton
                    markAllReadButton
                }
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(spacing: PlumeMetrics.space2) {
                        unreadOnlyToggleChip
                        senderFilterMenu
                        sortMenu
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: PlumeMetrics.space2) {
                        refreshButton
                        markAllReadButton
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3 + 2)
        .background(reduceTransparency ? palette.canvasDetail : palette.canvasDetail.opacity(0.94))
    }

    private var progressPill: some View {
        let caughtUp = controller.progress.isAllCaughtUp
        return HStack(spacing: 5) {
            Image(systemName: caughtUp ? "checkmark.seal.fill" : "book.pages")
                .font(.system(size: 11, weight: .semibold))
            Text(
                caughtUp
                    ? SubscriptionFeedL10n.string("subs_feed.progress.all_caught_up", localeCode: localeCode)
                    : SubscriptionFeedL10n.formatted(
                        "subs_feed.progress.summary",
                        localeCode: localeCode,
                        Int64(controller.progress.readCount),
                        Int64(controller.progress.totalCount)
                    )
            )
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.semibold)
            .monospacedDigit()
        }
        .foregroundStyle(caughtUp ? palette.accentSuccess : palette.inkSecondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(caughtUp ? palette.accentSuccessSoft : palette.surfaceSubtle))
        .overlay(
            Capsule().strokeBorder(
                caughtUp ? palette.accentSuccess.opacity(palette.isDark ? 0.35 : 0.22) : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .fixedSize(horizontal: true, vertical: false)
    }

    private var unreadOnlyToggleChip: some View {
        let isActive = controller.unreadOnly
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                controller.setUnreadOnly(!isActive, subscriptions: store.subscriptions)
            }
        } label: {
            pillLabel(isActive: isActive) {
                Circle()
                    .fill(isActive ? palette.accentPrimary : palette.inkTertiary)
                    .frame(width: 6, height: 6)
                Text(SubscriptionFeedL10n.string("subs_feed.filter.unread_only", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isActive ? .semibold : .medium)
            }
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    private var senderFilterMenu: some View {
        let isFiltered = controller.selectedSenderFilter != nil
        return Menu {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    controller.setSenderFilter(nil, subscriptions: store.subscriptions)
                }
            } label: {
                menuItemLabel(SubscriptionFeedL10n.string("subs_feed.filter.all_senders", localeCode: localeCode), checked: !isFiltered)
            }
            if !controller.senderOptions.isEmpty {
                Divider()
                ForEach(controller.senderOptions) { opt in
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            controller.setSenderFilter(opt.normalizedAddr, subscriptions: store.subscriptions)
                        }
                    } label: {
                        let labelText = opt.unreadCount > 0 ? "\(opt.displayName) (\(opt.unreadCount))" : opt.displayName
                        menuItemLabel(labelText, checked: controller.selectedSenderFilter == opt.normalizedAddr)
                    }
                }
            }
        } label: {
            pillLabel(isActive: isFiltered) {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.system(size: 10, weight: .semibold))
                Text(selectedSenderLabel)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isFiltered ? .semibold : .medium)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    private var sortMenu: some View {
        Menu {
            ForEach(SubscriptionFeedSort.allCases) { option in
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        controller.setSort(option, subscriptions: store.subscriptions)
                    }
                } label: {
                    menuItemLabel(option.localizedTitle(localeCode: localeCode), checked: controller.sort == option)
                }
            }
        } label: {
            pillLabel(isActive: false) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(controller.sort.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    private var refreshButton: some View {
        Button {
            Task { await controller.loadFeed(store: store) }
        } label: {
            pillLabel(isActive: false) {
                if controller.isLoading {
                    ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 11, height: 11)
                } else {
                    Image(systemName: "arrow.clockwise").font(.system(size: 10.5, weight: .semibold))
                }
                Text(SubscriptionFeedL10n.string("subs_feed.action.refresh", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
            }
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .disabled(controller.isLoading)
    }

    private var markAllReadButton: some View {
        let isDisabled = visibleUnreadCount == 0 || controller.isMarkingAllRead
        return Button {
            Task { await controller.markAllVisibleRead(store: store) }
        } label: {
            HStack(spacing: 5) {
                if controller.isMarkingAllRead {
                    ProgressView().controlSize(.small).scaleEffect(0.72).frame(width: 12, height: 12)
                    Text(SubscriptionFeedL10n.string("subs_feed.action.marking_all_read", localeCode: localeCode))
                } else {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11, weight: .semibold))
                    Text(SubscriptionFeedL10n.string("subs_feed.action.mark_all_read", localeCode: localeCode))
                }
            }
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.semibold)
            .foregroundStyle(isDisabled ? palette.inkTertiary : palette.inkOnAccent)
            .padding(.horizontal, 11)
            .padding(.vertical, 5.5)
            .background(Capsule().fill(isDisabled ? palette.surfaceSubtle : palette.accentPrimary))
            .overlay(Capsule().strokeBorder(isDisabled ? palette.borderSubtle : Color.clear, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .disabled(isDisabled)
    }

    private func pillLabel<Content: View>(isActive: Bool, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 4.5) {
            content()
        }
        .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(isActive ? palette.surfaceSelection : palette.surfaceSubtle))
        .overlay(Capsule().strokeBorder(isActive ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: 1))
    }

    @ViewBuilder
    private func menuItemLabel(_ title: String, checked: Bool) -> some View {
        if checked {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }

    // MARK: - Editorial Feed Content

    @ViewBuilder
    private var feedContentArea: some View {
        if controller.isLoading && controller.items.isEmpty {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(SubscriptionFeedL10n.string("subs_feed.empty.loading", localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if controller.items.isEmpty && controller.unreadOnly && controller.progress.totalCount > 0 {
            allCaughtUpEmptyState
        } else if controller.items.isEmpty {
            SubscriptionHubEmptyState(
                icon: "text.book.closed",
                title: SubscriptionFeedL10n.string("subs_feed.empty.no_issues.title", localeCode: localeCode),
                subtitle: SubscriptionFeedL10n.string("subs_feed.empty.no_issues.subtitle", localeCode: localeCode)
            )
        } else {
            ScrollView {
                HStack {
                    Spacer(minLength: 0)
                    LazyVStack(spacing: PlumeMetrics.space4) {
                        ForEach(controller.items) { item in
                            SubscriptionFeedIssueCard(item: item, store: store, controller: controller)
                        }
                    }
                    .frame(maxWidth: 740)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, PlumeMetrics.space5)
                .padding(.vertical, PlumeMetrics.space5)
            }
        }
    }

    private var allCaughtUpEmptyState: some View {
        VStack(spacing: PlumeMetrics.space4) {
            ZStack {
                Circle().fill(palette.accentSuccessSoft).frame(width: 60, height: 60)
                Circle()
                    .strokeBorder(palette.accentSuccess.opacity(palette.isDark ? 0.32 : 0.20), lineWidth: 1)
                    .frame(width: 60, height: 60)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
            }

            VStack(spacing: 6) {
                Text(SubscriptionFeedL10n.string("subs_feed.empty.all_read.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(SubscriptionFeedL10n.string("subs_feed.empty.all_read.subtitle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    controller.setUnreadOnly(false, subscriptions: store.subscriptions)
                }
            } label: {
                Text(SubscriptionFeedL10n.string("subs_feed.empty.all_read.show_all", localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, PlumeMetrics.space4)
                    .padding(.vertical, 7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentPrimarySoft))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }
}

// MARK: - Editorial Newsletter Card

private struct SubscriptionFeedIssueCard: View {
    let item: SubscriptionFeedItem
    @Bindable var store: AppStore
    @Bindable var controller: SubscriptionFeedController

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var localeCode: String { store.effectiveLocaleCode }
    private var isExpanded: Bool { controller.expandedItemIds.contains(item.id) }
    private var isUnsubscribingThis: Bool {
        store.isUnsubscribingSender?.lowercased() == item.senderAddr.lowercased()
    }

    private var avatarColor: Color {
        store.accounts.first(where: { $0.id == item.accountId })?.color.swiftUIColor
            ?? deterministicAvatarColor(for: item.senderName)
    }

    var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(
                top: PlumeMetrics.space4 + 2,
                leading: PlumeMetrics.space5,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space5
            ),
            elevation: .card,
            accentBarColor: item.isRead ? nil : palette.accentPrimary
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(alignment: .center, spacing: PlumeMetrics.space2 + 2) {
                    if !item.isRead {
                        Circle().fill(palette.accentPrimary).frame(width: 7, height: 7)
                    }

                    PlumeAvatarBadge(monogram: item.monogram, color: avatarColor, size: 30, shape: .squircle)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.senderName)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Text(relativeTimeString(for: item.date, localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    HStack(spacing: 4) {
                        Image(systemName: "clock").font(.system(size: 10, weight: .medium))
                        Text(SubscriptionFeedEngine.formattedReadingTime(minutes: item.estimatedReadingMinutes, localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .fixedSize(horizontal: true, vertical: false)
                }

                Text(item.subject.isEmpty ? store.l("common.no_subject") : item.subject)
                    .font(.system(size: 17.5, weight: item.isRead ? .medium : .bold, design: .default))
                    .tracking(-0.22)
                    .lineSpacing(3)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)

                if isExpanded {
                    SubscriptionFeedExpandedBodyView(
                        item: item,
                        controller: controller,
                        localeCode: localeCode
                    )
                } else if !item.excerpt.isEmpty {
                    Text(item.excerpt)
                        .font(.system(size: 13.5, weight: .regular, design: .default))
                        .lineSpacing(4.5)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Rectangle().fill(palette.borderSubtle).frame(height: 1).padding(.top, 2)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: PlumeMetrics.space2) {
                        expandToggleButton
                        markReadToggleButton
                        starToggleButton
                        openReaderButton
                        Spacer(minLength: PlumeMetrics.space2)
                        unsubscribeButton
                    }
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        HStack(spacing: PlumeMetrics.space2) {
                            expandToggleButton
                            markReadToggleButton
                            starToggleButton
                            Spacer(minLength: 0)
                        }
                        HStack(spacing: PlumeMetrics.space2) {
                            openReaderButton
                            Spacer(minLength: 0)
                            unsubscribeButton
                        }
                    }
                }
            }
        }
    }

    private var expandToggleButton: some View {
        actionChip(
            icon: isExpanded ? "chevron.up" : "doc.text",
            label: SubscriptionFeedL10n.string(isExpanded ? "subs_feed.card.collapse" : "subs_feed.card.expand", localeCode: localeCode),
            tint: isExpanded ? palette.accentPrimary : palette.inkPrimary,
            bg: isExpanded ? palette.accentPrimarySoft : palette.surfaceSubtle
        ) {
            Task {
                await controller.toggleExpand(item: item, store: store)
            }
        }
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: isExpanded)
    }

    private var markReadToggleButton: some View {
        actionChip(
            icon: item.isRead ? "envelope.badge" : "checkmark.circle",
            label: SubscriptionFeedL10n.string(item.isRead ? "subs_feed.card.mark_unread" : "subs_feed.card.mark_read", localeCode: localeCode),
            tint: item.isRead ? palette.inkSecondary : palette.accentPrimary,
            bg: item.isRead ? palette.surfaceSubtle : palette.accentPrimarySoft
        ) {
            Task { await controller.markRead(item: item, isRead: !item.isRead, store: store) }
        }
    }

    private var starToggleButton: some View {
        actionChip(
            icon: item.isStarred ? "star.fill" : "star",
            label: SubscriptionFeedL10n.string(item.isStarred ? "subs_feed.card.unstar" : "subs_feed.card.star", localeCode: localeCode),
            tint: item.isStarred ? palette.accentStar : palette.inkSecondary,
            bg: item.isStarred ? palette.accentStarSoft : palette.surfaceSubtle
        ) {
            Task { await controller.toggleStar(item: item, store: store) }
        }
    }

    private var openReaderButton: some View {
        actionChip(
            icon: "arrow.up.right.square",
            label: SubscriptionFeedL10n.string("subs_feed.card.open_reader", localeCode: localeCode),
            tint: palette.inkSecondary,
            bg: palette.surfaceSubtle
        ) {
            Task { await controller.openInReader(item: item, store: store) }
        }
    }

    private var unsubscribeButton: some View {
        Button {
            Task { await controller.unsubscribe(item: item, store: store) }
        } label: {
            HStack(spacing: 4) {
                if isUnsubscribingThis {
                    ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 11, height: 11)
                    Text(SubscriptionFeedL10n.string("subs_feed.card.unsubscribing", localeCode: localeCode))
                } else {
                    Image(systemName: item.unsubscribeOneClick ? "bolt.slash" : "hand.raised")
                        .font(.system(size: 10.5, weight: .medium))
                    Text(SubscriptionFeedL10n.string("subs_feed.card.unsubscribe", localeCode: localeCode))
                }
            }
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.medium)
            .foregroundStyle(palette.accentDanger)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentDangerSoft))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .disabled(store.isUnsubscribingSender != nil)
    }

    private func actionChip(
        icon: String,
        label: String,
        tint: Color,
        bg: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .semibold))
                Text(label).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(bg))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }
}
