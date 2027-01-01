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
                let title = mode.localizedTitle(localeCode: store.effectiveLocaleCode)
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        if mode == .feed { onWillEnterFeed() }
                        controller.setMode(mode, store: store)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: mode == .manage ? "slider.horizontal.3" : "text.book.closed")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(title)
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
                .accessibilityLabel(Text(title))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(SubscriptionFeedL10n.string("subs_feed.a11y.mode_picker", localeCode: store.effectiveLocaleCode)))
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
        let title = SubscriptionFeedL10n.string("subs_feed.filter.all_senders", localeCode: localeCode)
        let unread = controller.feedScope.globalUnreadCount
        let isSelected = controller.selectedSenderFilter == nil
        return sidebarRowChrome(isSelected: isSelected) {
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

            Text(title)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)
            counts(unread: unread)
        }
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(unreadLabel(unread)))
    }

    private func sourceRow(_ option: SubscriptionFeedSenderOption) -> some View {
        let isSelected = controller.selectedSenderFilter == option.normalizedAddr
        return sidebarRowChrome(isSelected: isSelected) {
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
            counts(unread: option.unreadCount, total: option.issueCount)
        }
        .accessibilityLabel(Text("\(option.displayName), \(option.normalizedAddr)"))
        .accessibilityValue(
            Text(SubscriptionFeedL10n.formatted(
                "subs_feed.a11y.source_counts", localeCode: localeCode, Int64(option.unreadCount), Int64(option.issueCount)
            ))
        )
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
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func counts(unread: Int, total: Int? = nil) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(unreadLabel(unread))
                .fontWeight(unread > 0 ? .semibold : .regular)
                .foregroundStyle(unread > 0 ? palette.accentPrimary : palette.inkSecondary)
            if let total {
                Text(SubscriptionFeedL10n.formatted("subs_feed.count.total", localeCode: localeCode, Int64(total)))
                    .foregroundStyle(palette.inkTertiary)
            }
        }
        .plumeFont(PlumeTypography.timestamp)
        .monospacedDigit()
        .fixedSize()
    }

    private func unreadLabel(_ count: Int) -> String {
        SubscriptionFeedL10n.formatted("subs_feed.count.unread", localeCode: localeCode, Int64(count))
    }
}
