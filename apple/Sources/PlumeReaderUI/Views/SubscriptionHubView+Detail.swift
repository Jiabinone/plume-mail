import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI

package struct SubscriptionHubDetailView: View {
    @Bindable package var store: AppStore
    private let scope: SubscriptionHubScope
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDigestExpanded: Bool = true
    @State private var creatingRuleForAddr: String? = nil

    private var feedController: SubscriptionFeedController {
        SubscriptionFeedController.shared(for: store)
    }

    private var selectedSender: SubscriptionSenderSummary? {
        guard let addr = store.selectedSubscriptionSender else { return nil }
        return store.subscriptions.first(where: { $0.senderAddr == addr })
    }

    private var shouldShowDigestCard: Bool {
        store.isLoadingSubscriptionDigest
            || store.subscriptionDigest != nil
            || store.subscriptionDigestError != nil
    }


    private var visibleSubscriptions: [SubscriptionSenderSummary] {
        SubscriptionHubFilterEngine.filterAndSort(
            store.subscriptions,
            filter: store.subscriptionFilter,
            query: scope.searchQuery,
            sort: scope.sort
        )
    }

    private var showsSelectionPrompt: Bool {
        return SubscriptionEmptyPresentation(
            hasSubscriptions: !store.subscriptions.isEmpty,
            hasVisibleSubscriptions: !visibleSubscriptions.isEmpty,
            isLoading: store.isLoadingSubscriptions,
            query: scope.searchQuery
        ).showsSelectionPrompt
    }

    package init(store: AppStore, scope: SubscriptionHubScope) {
        self.store = store
        self.scope = scope
    }

    package var body: some View {
        Group {
            if feedController.mode == .feed {
                SubscriptionFeedView(store: store, controller: feedController)
            } else if scope.isSelecting {
                SubscriptionBulkReviewView(
                    review: SubscriptionBulkReview(
                        senders: store.subscriptions,
                        visibleSenders: visibleSubscriptions,
                        selectedAddresses: scope.selectedAddresses
                    ),
                    localeCode: store.effectiveLocaleCode
                )
            } else if selectedSender != nil || shouldShowDigestCard {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                        if shouldShowDigestCard {
                            aiDigestCard
                        }

                        if let sender = selectedSender {
                            senderStudioCard(sender)
                            let availability = SubscriptionSenderActionAvailability(
                                sender: sender,
                                busySender: store.isUnsubscribingSender,
                                creatingRuleFor: creatingRuleForAddr
                            )
                            SubscriptionLatestEmailCard(
                                sender: sender,
                                messageID: availability.latestMessageID,
                                localeCode: store.effectiveLocaleCode
                            ) { messageID in
                                Task { await store.openMessageById(messageID) }
                            }
                            managementCard(sender, availability: availability)
                        }
                    }
                    .padding(PlumeMetrics.space5)
                }
                .background(palette.canvasDetail)
            } else if showsSelectionPrompt {
                SubscriptionHubEmptyState(
                    icon: "newspaper",
                    title: store.l("subscriptions.empty_detail.title"),
                    subtitle: store.l("subscriptions.empty_detail.subtitle")
                )
            } else {
                Color.clear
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
            }
        }
    }

    private func managementCard(
        _ sender: SubscriptionSenderSummary,
        availability: SubscriptionSenderActionAvailability
    ) -> some View {
        SubscriptionSenderActions(
            sender: sender,
            availability: availability,
            hasRule: store.hasAutoArchiveRuleForSubscriptionSender(sender),
            localeCode: store.effectiveLocaleCode,
            unsubscribe: { archiveExisting in
                Task {
                    await store.unsubscribeSender(
                        senderAddr: sender.senderAddr,
                        messageId: sender.latestMessageId,
                        archiveExisting: archiveExisting
                    )
                }
            },
            archive: {
                Task { await store.archiveSubscriptionSender(senderAddr: sender.senderAddr) }
            },
            autoArchive: {
                guard creatingRuleForAddr == nil else { return }
                creatingRuleForAddr = sender.senderAddr
                Task {
                    defer { creatingRuleForAddr = nil }
                    await store.createAutoArchiveRuleForSubscriptionSender(sender)
                }
            }
        )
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
