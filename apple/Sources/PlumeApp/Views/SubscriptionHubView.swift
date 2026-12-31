import AppKit
import PlumeModels
import SwiftUI

struct SubscriptionHubListView: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var inactiveCount: Int {
        store.subscriptions.filter { $0.isInactive && !$0.isUnsubscribed }.count
    }

    private var filteredSubscriptions: [SubscriptionSenderSummary] {
        switch store.subscriptionFilter {
        case .all:
            return store.subscriptions
        case .inactive:
            return store.subscriptions.filter { $0.isInactive && !$0.isUnsubscribed }
        case .unsubscribed:
            return store.subscriptions.filter { $0.isUnsubscribed }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            hubHeader

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            if store.isLoadingSubscriptions && store.subscriptions.isEmpty {
                VStack(spacing: PlumeMetrics.space3) {
                    ProgressView()
                        .controlSize(.regular)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.subscriptions.isEmpty {
                SubscriptionHubEmptyState(
                    icon: "newspaper",
                    title: store.l("subscriptions.empty_list.title"),
                    subtitle: store.l("subscriptions.empty_list.subtitle")
                )
            } else if filteredSubscriptions.isEmpty {
                SubscriptionHubEmptyState(
                    icon: "line.3.horizontal.decrease.circle",
                    title: store.l("subscriptions.empty_filter.title"),
                    subtitle: store.l("subscriptions.empty_list.subtitle")
                )
            } else {
                List(selection: $store.selectedSubscriptionSender) {
                    ForEach(filteredSubscriptions) { sender in
                        SubscriptionSenderRowView(
                            sender: sender,
                            isSelected: store.selectedSubscriptionSender == sender.senderAddr,
                            store: store
                        )
                        .tag(sender.senderAddr)
                        .listRowInsets(EdgeInsets(top: 3, leading: 8, bottom: 3, trailing: 8))
                        .listRowSeparator(.hidden)
                        .listRowBackground(palette.canvasList)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(palette.canvasList)
            }
        }
        .background(palette.canvasList)
        .navigationTitle(SmartFolder.subscriptions.localizedTitle(localeCode: store.effectiveLocaleCode))
        .onChange(of: store.subscriptionFilter) { _, _ in
            if let sel = store.selectedSubscriptionSender,
               !filteredSubscriptions.contains(where: { $0.senderAddr == sel }) {
                store.selectedSubscriptionSender = filteredSubscriptions.first?.senderAddr
            } else if store.selectedSubscriptionSender == nil {
                store.selectedSubscriptionSender = filteredSubscriptions.first?.senderAddr
            }
        }
    }

    private var hubHeader: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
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
                }

                Spacer(minLength: PlumeMetrics.space2)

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
                        } else {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(store.l("subscriptions.ai_digest.button"))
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

            HStack(spacing: PlumeMetrics.space1 + 2) {
                ForEach(SubscriptionFilter.allCases) { filter in
                    filterPill(filter)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(reduceTransparency ? palette.canvasList : palette.canvasList.opacity(0.95))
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

                HStack(spacing: 6) {
                    Text(store.lf("subscriptions.row.recent_30d", Int64(sender.recent30dCount)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)

                    Text("·")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)

                    Text(store.lf("subscriptions.row.read_rate", Int64(sender.readRatePct)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(sender.isInactive && !sender.isUnsubscribed ? palette.accentWarning : palette.inkSecondary)

                    if sender.unsubscribeOneClick && !sender.isUnsubscribed {
                        Spacer(minLength: 4)
                        HStack(spacing: 2.5) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 8.5, weight: .bold))
                            Text(store.l("subscriptions.badge.one_click"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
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
    let subtitle: String

    @Environment(\.plumePalette) private var palette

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
                Text(subtitle)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }
}
