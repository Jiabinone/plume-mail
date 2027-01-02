import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Atelier storyboard card representing one cross-language semantic topic cluster.
package struct InboxTopicClusterCardView: View {
    package let cluster: InboxTopicCluster
    package let localeCode: String
    package let isBusy: Bool
    package let onJumpToMessage: (String) -> Void
    package let onMarkRead: () -> Void
    package let onStar: () -> Void
    package let onArchive: () -> Void
    package let onCopyBrief: () -> Void
    package let onDraftUpdate: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showAllMessages: Bool = false

    package init(
        cluster: InboxTopicCluster,
        localeCode: String,
        isBusy: Bool,
        onJumpToMessage: @escaping (String) -> Void,
        onMarkRead: @escaping () -> Void,
        onStar: @escaping () -> Void,
        onArchive: @escaping () -> Void,
        onCopyBrief: @escaping () -> Void,
        onDraftUpdate: @escaping () -> Void
    ) {
        self.cluster = cluster
        self.localeCode = localeCode
        self.isBusy = isBusy
        self.onJumpToMessage = onJumpToMessage
        self.onMarkRead = onMarkRead
        self.onStar = onStar
        self.onArchive = onArchive
        self.onCopyBrief = onCopyBrief
        self.onDraftUpdate = onDraftUpdate
    }

    private func t(_ key: String) -> String {
        InboxTopicClustersL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = InboxTopicClustersL10n.resolvedLocaleCode(from: localeCode)
        let locale = Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en")
        return String(format: t(key), locale: locale, arguments: args)
    }

    private var urgencyColor: Color {
        switch cluster.urgency {
        case .critical: palette.accentDanger
        case .actionNeeded: palette.accentWarning
        case .fyi: palette.accentPrimary
        case .noise: palette.inkTertiary
        }
    }

    private var urgencySoftColor: Color {
        switch cluster.urgency {
        case .critical: palette.accentDangerSoft
        case .actionNeeded: palette.accentWarningSoft
        case .fyi: palette.accentPrimarySoft
        case .noise: palette.surfaceSubtle
        }
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            elevation: cluster.urgency == .critical ? .card : .flat,
            accentBarColor: urgencyColor
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                headerBadgesRow
                titleSection
                synthesisSection
                recommendedActionCallout
                if !cluster.stakeholders.isEmpty {
                    stakeholdersRow
                }
                citedMessagesSection
                actionStrip
            }
        }
    }

    // MARK: - Subviews

    private var headerBadgesRow: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            badgePill(
                cluster.urgency.localizedTitle(localeCode: localeCode),
                systemImage: cluster.urgency.sfSymbol,
                fg: urgencyColor,
                bg: urgencySoftColor
            )

            if cluster.isCrossLanguage {
                badgePill(
                    t("clusters.badge.cross_lang"),
                    systemImage: "globe.asia.australia.fill",
                    fg: palette.accentAi,
                    bg: palette.accentAiSoft
                )
            }

            ForEach(cluster.languageBadges, id: \.self) { lang in
                badgePill(
                    lang,
                    fg: palette.inkPrimary,
                    bg: palette.surfaceSubtle
                )
            }

            if cluster.unreadCount > 0 {
                badgePill(
                    tf("clusters.badge.unread_count", Int64(cluster.unreadCount)),
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
            }

            badgePill(
                tf("clusters.badge.msg_count", Int64(cluster.citedMessages.count)),
                fg: palette.inkSecondary,
                bg: palette.surfaceSubtle
            )
        }
    }

    private var titleSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(cluster.title)
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            if !cluster.secondaryTag.isEmpty {
                Text(cluster.secondaryTag)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var synthesisSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(t("clusters.card.summary_label"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
            Text(cluster.executiveSummary)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var recommendedActionCallout: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Image(systemName: "arrow.turn.down.right")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(urgencyColor)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(t("clusters.card.action_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(urgencyColor)
                Text(cluster.recommendedAction)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, PlumeMetrics.space2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(urgencySoftColor.opacity(palette.isDark ? 0.55 : 0.72))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(urgencyColor.opacity(palette.isDark ? 0.28 : 0.18), lineWidth: 1)
        )
    }

    private var stakeholdersRow: some View {
        HStack(alignment: .center, spacing: 6) {
            Image(systemName: "person.2")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(t("clusters.card.stakeholders"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(cluster.stakeholders, id: \.self) { person in
                    Text(person)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .fill(palette.surfaceSubtle)
                        )
                }
            }
        }
    }

    private var citedMessagesSection: some View {
        let total = cluster.citedMessages.count
        let visibleItems = showAllMessages ? cluster.citedMessages : Array(cluster.citedMessages.prefix(3))

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(tf("clusters.card.cited_messages", Int64(total)))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                Spacer()
                if total > 3 {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            showAllMessages.toggle()
                        }
                    } label: {
                        Text(
                            showAllMessages
                                ? t("clusters.card.collapse_messages")
                                : tf("clusters.card.expand_messages", Int64(total))
                        )
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentPrimary)
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
            }

            VStack(spacing: 4) {
                ForEach(visibleItems) { cited in
                    CitedMessageRow(
                        cited: cited,
                        localeCode: localeCode,
                        jumpHint: t("clusters.card.jump_hint"),
                        onTap: { onJumpToMessage(cited.id) }
                    )
                }
            }
        }
    }

    private var actionStrip: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            Button(action: onMarkRead) {
                Label(t("clusters.action.mark_read"), systemImage: "envelope.open")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(cluster.unreadCount == 0 || isBusy)

            Button(action: onStar) {
                Label(t("clusters.action.star"), systemImage: "star")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isBusy)

            Button(action: onArchive) {
                Label(t("clusters.action.archive"), systemImage: "archivebox")
            }
            .buttonStyle(
                SettingsActionButtonStyle(
                    variant: cluster.urgency == .noise ? .primary : .secondary,
                    compact: true
                )
            )
            .disabled(isBusy)

            Button(action: onCopyBrief) {
                Label(t("clusters.action.copy_brief"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button(action: onDraftUpdate) {
                Label(t("clusters.action.draft_update"), systemImage: "square.and.pencil")
            }
            .buttonStyle(
                SettingsActionButtonStyle(
                    variant: (cluster.urgency == .critical || cluster.urgency == .actionNeeded) ? .primary : .secondary,
                    compact: true
                )
            )
        }
        .padding(.top, 2)
    }

    private func badgePill(
        _ text: String,
        systemImage: String? = nil,
        fg: Color,
        bg: Color
    ) -> some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 9.5, weight: .semibold))
            }
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(bg))
        .fixedSize()
    }
}

private struct CitedMessageRow: View {
    let cited: TopicClusterCitedMessage
    let localeCode: String
    let jumpHint: String
    let onTap: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var isHovering: Bool = false

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: PlumeMetrics.space2) {
                Circle()
                    .fill(cited.isUnread ? palette.accentPrimary : Color.clear)
                    .frame(width: 6, height: 6)

                Text(cited.languageBadge)
                    .plumeFont(PlumeTypography.keycap)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentAiSoft))
                    .fixedSize()

                VStack(alignment: .leading, spacing: 1) {
                    Text(cited.subject)
                        .plumeFont(cited.isUnread ? PlumeTypography.rowSubjectUnread : PlumeTypography.rowSubjectRead)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text("\(cited.senderLabel) · \(relativeTimeString(for: cited.date, localeCode: localeCode))")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Image(systemName: "arrow.up.forward.app")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isHovering ? palette.accentPrimary : palette.inkTertiary)
            }
            .padding(.horizontal, PlumeMetrics.space2)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(isHovering ? palette.surfaceHover : palette.surfaceSubtle.opacity(0.65))
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        isHovering ? palette.borderStrong : palette.borderSubtle,
                        lineWidth: 0.75
                    )
            )
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.99, pressedOpacity: 0.92))
        .focusEffectDisabled()
        .onHover { hovering in
            isHovering = hovering
        }
        .help(jumpHint)
    }
}
