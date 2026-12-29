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

struct SubscriptionHubDetailView: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDigestExpanded: Bool = true

    private var selectedSender: SubscriptionSenderSummary? {
        guard let addr = store.selectedSubscriptionSender else { return nil }
        return store.subscriptions.first(where: { $0.senderAddr == addr })
    }

    private var shouldShowDigestCard: Bool {
        store.isLoadingSubscriptionDigest
            || store.subscriptionDigest != nil
            || store.subscriptionDigestError != nil
    }

    var body: some View {
        Group {
            if selectedSender != nil || shouldShowDigestCard {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                        if shouldShowDigestCard {
                            aiDigestCard
                        }

                        if let sender = selectedSender {
                            senderStudioCard(sender)
                            latestEmailCard(sender)
                        }
                    }
                    .padding(PlumeMetrics.space5)
                }
                .background(palette.canvasDetail)
            } else {
                SubscriptionHubEmptyState(
                    icon: "newspaper",
                    title: store.l("subscriptions.empty_detail.title"),
                    subtitle: store.l("subscriptions.empty_detail.subtitle")
                )
            }
        }
        .background(palette.canvasDetail)
    }

    private var aiDigestCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(
                top: PlumeMetrics.space4,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(store.l("subscriptions.ai_digest.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    Spacer(minLength: PlumeMetrics.space2)

                    Button {
                        Task { await store.runAiSubscriptionDigest() }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(store.l("subscriptions.ai_digest.refresh"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                        }
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceSubtle)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(store.isLoadingSubscriptionDigest)

                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            isDigestExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Text(isDigestExpanded
                                ? store.l("subscriptions.ai_digest.collapse")
                                : store.l("subscriptions.ai_digest.expand"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                            Image(systemName: isDigestExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 9.5, weight: .semibold))
                        }
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                    .fixedSize(horizontal: true, vertical: false)
                }

                if isDigestExpanded {
                    if store.isLoadingSubscriptionDigest {
                        HStack(spacing: PlumeMetrics.space2) {
                            ProgressView()
                                .controlSize(.small)
                            Text(store.l("subscriptions.ai_digest.loading"))
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkSecondary)
                        }
                        .padding(.vertical, PlumeMetrics.space2)
                    } else if let err = store.subscriptionDigestError {
                        HStack(spacing: PlumeMetrics.space2) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(palette.accentDanger)
                            Text(err)
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } else if let digest = store.subscriptionDigest {
                        Text(digest.headline)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)

                        if digest.items.isEmpty {
                            Text(store.l("subscriptions.ai_digest.empty"))
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkSecondary)
                        } else {
                            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                                ForEach(digest.items) { item in
                                    digestItemRow(item)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func digestItemRow(_ item: AiSubscriptionDigestItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2) {
                Text(item.senderName)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
                    .lineLimit(1)

                Text("·")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)

                Text(item.subject)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Spacer(minLength: PlumeMetrics.space2)

                Button {
                    Task { await store.openMessageById(item.messageId) }
                } label: {
                    HStack(spacing: 3) {
                        Text(store.l("subscriptions.ai_digest.open_message"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(palette.accentPrimary)
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
            }

            Text(item.takeaway)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 1)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.surfaceSubtle)
        )
    }

    private func senderStudioCard(_ sender: SubscriptionSenderSummary) -> some View {
        let isAnyBusy = store.isUnsubscribingSender != nil
        let isThisSenderBusy = store.isUnsubscribingSender?.lowercased() == sender.senderAddr.lowercased()
        let monogram = sender.displayName.trimmingCharacters(in: .whitespacesAndNewlines).first.map { String($0).uppercased() } ?? "@"
        let avatarTint = store.accounts.first(where: { $0.id == sender.accountId })?.color.swiftUIColor ?? palette.accentPrimary

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(
                top: PlumeMetrics.space5,
                leading: PlumeMetrics.space5,
                bottom: PlumeMetrics.space5,
                trailing: PlumeMetrics.space5
            ),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                    PlumeAvatarBadge(
                        monogram: monogram,
                        color: avatarTint,
                        size: 42,
                        shape: .squircle
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: PlumeMetrics.space2) {
                            Text(sender.displayName)
                                .plumeFont(PlumeTypography.cardTitle)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)

                            if sender.isUnsubscribed {
                                badgeCapsule(
                                    text: store.l("subscriptions.badge.unsubscribed"),
                                    fg: palette.accentSuccess,
                                    bg: palette.accentSuccessSoft
                                )
                            } else if sender.isInactive {
                                badgeCapsule(
                                    text: store.l("subscriptions.badge.inactive"),
                                    fg: palette.accentWarning,
                                    bg: palette.accentWarningSoft
                                )
                            }
                        }

                        Text(sender.senderAddr)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer(minLength: PlumeMetrics.space2)
                }

                // 3 Concise Stat Pills
                HStack(spacing: PlumeMetrics.space3) {
                    statPill(
                        label: store.l("subscriptions.stat.total"),
                        value: "\(sender.totalCount)",
                        tint: palette.inkPrimary
                    )
                    statPill(
                        label: store.l("subscriptions.stat.recent_30d"),
                        value: "\(sender.recent30dCount)",
                        tint: palette.accentPrimary
                    )
                    statPill(
                        label: store.l("subscriptions.stat.read_rate"),
                        value: "\(sender.readRatePct)%",
                        tint: sender.isInactive && !sender.isUnsubscribed ? palette.accentWarning : palette.accentSuccess
                    )
                }

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                // Action Row — wraps cleanly on narrower detail widths
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: PlumeMetrics.space2 + 2) {
                        senderPrimaryActions(sender, isThisSenderBusy: isThisSenderBusy, isAnyBusy: isAnyBusy)
                        archiveHistoryButton(sender, isAnyBusy: isAnyBusy)
                        Spacer(minLength: 0)
                    }
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        HStack(spacing: PlumeMetrics.space2 + 2) {
                            senderPrimaryActions(sender, isThisSenderBusy: isThisSenderBusy, isAnyBusy: isAnyBusy)
                            Spacer(minLength: 0)
                        }
                        archiveHistoryButton(sender, isAnyBusy: isAnyBusy)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func senderPrimaryActions(
        _ sender: SubscriptionSenderSummary,
        isThisSenderBusy: Bool,
        isAnyBusy: Bool
    ) -> some View {
        if sender.isUnsubscribed {
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                Text(store.l("subscriptions.badge.unsubscribed"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
            }
            .foregroundStyle(palette.accentSuccess)
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, 7)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .fill(palette.accentSuccessSoft)
            )
            .fixedSize(horizontal: true, vertical: false)
        } else {
            Button {
                Task {
                    await store.unsubscribeSender(
                        senderAddr: sender.senderAddr,
                        messageId: sender.latestMessageId,
                        archiveExisting: false
                    )
                }
            } label: {
                HStack(spacing: 5) {
                    if isThisSenderBusy {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.75)
                            .frame(width: 12, height: 12)
                        Text(store.l("subscriptions.action.unsubscribing"))
                    } else {
                        Image(systemName: sender.unsubscribeOneClick ? "bolt.fill" : "hand.raised.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text(sender.unsubscribeOneClick
                            ? store.l("subscriptions.action.one_click_unsubscribe")
                            : store.l("subscriptions.action.unsubscribe"))
                    }
                }
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, PlumeMetrics.space3 + 2)
                .padding(.vertical, 7)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                        .fill(palette.accentPrimary)
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .fixedSize(horizontal: true, vertical: false)
            .disabled(isAnyBusy)

            Button {
                Task {
                    await store.unsubscribeSender(
                        senderAddr: sender.senderAddr,
                        messageId: sender.latestMessageId,
                        archiveExisting: true
                    )
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "archivebox")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(store.l("subscriptions.action.unsubscribe_and_archive"))
                }
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, PlumeMetrics.space3)
                .padding(.vertical, 7)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                        .fill(palette.surfaceSubtle)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .fixedSize(horizontal: true, vertical: false)
            .disabled(isAnyBusy)
        }
    }

    private func archiveHistoryButton(_ sender: SubscriptionSenderSummary, isAnyBusy: Bool) -> some View {
        Button {
            Task {
                await store.archiveSubscriptionSender(senderAddr: sender.senderAddr)
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "tray.and.arrow.down")
                    .font(.system(size: 11.5, weight: .medium))
                Text(store.l("subscriptions.action.archive_history"))
            }
            .plumeFont(PlumeTypography.callout)
            .fontWeight(.medium)
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, 7)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .fill(Color.clear)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .fixedSize(horizontal: true, vertical: false)
        .disabled(isAnyBusy)
    }

    private func latestEmailCard(_ sender: SubscriptionSenderSummary) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space4,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(store.l("subscriptions.latest_email.section"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    Spacer()

                    Text(
                        sender.latestDate.formatted(
                            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                }

                HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                    Text(sender.latestSubject.isEmpty ? store.l("common.no_subject") : sender.latestSubject)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        Task { await store.openMessageById(sender.latestMessageId) }
                    } label: {
                        HStack(spacing: 4) {
                            Text(store.l("subscriptions.latest_email.open"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .fill(palette.accentPrimarySoft)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }

    private func statPill(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    private func badgeCapsule(text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }
}

private struct SubscriptionHubEmptyState: View {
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
