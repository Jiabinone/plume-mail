import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Calm Plume Atelier Inbox Zero view rendered when Unified Inbox (or active Split Inbox tab)
/// is cleared without an active search or unread-only filter.
package struct InboxZeroStateView: View {
    package let localeCode: String
    package let activeFilter: InboxTriageFilter
    package let todayTriagedCount: Int
    package let smartCounts: SmartFolderCounts
    package let isSyncing: Bool
    package let onJumpSmartFolder: (SmartFolder) -> Void
    package let onShowAllInbox: () -> Void
    package let onSyncNow: () -> Void

    @Environment(\.plumePalette) private var palette

    private var isAllInboxTab: Bool {
        activeFilter == .all
    }

    private var titleText: String {
        if isAllInboxTab {
            return TriageFlowL10n.string("inbox_zero.unified.title", localeCode: localeCode)
        }
        let tabTitle = activeFilter.localizedTitle(localeCode: localeCode)
        return TriageFlowL10n.format("inbox_zero.tab.title", localeCode: localeCode, tabTitle)
    }

    private var subtitleText: String {
        TriageFlowL10n.string(
            isAllInboxTab ? "inbox_zero.unified.subtitle" : "inbox_zero.tab.subtitle",
            localeCode: localeCode
        )
    }

    private var jumpTargets: [(folder: SmartFolder, label: String, icon: String, tint: Color)] {
        var targets: [(SmartFolder, String, String, Color)] = []
        if smartCounts.needsReply > 0 {
            targets.append((
                .needsReply,
                TriageFlowL10n.format("inbox_zero.jump.needs_reply", localeCode: localeCode, Int64(smartCounts.needsReply)),
                "arrowshape.turn.up.left.circle",
                palette.accentPrimary
            ))
        }
        if smartCounts.followUp > 0 {
            targets.append((
                .followUp,
                TriageFlowL10n.format("inbox_zero.jump.follow_up", localeCode: localeCode, Int64(smartCounts.followUp)),
                "bell.badge",
                palette.accentWarning
            ))
        }
        if smartCounts.snoozed > 0 {
            targets.append((
                .snoozed,
                TriageFlowL10n.format("inbox_zero.jump.snoozed", localeCode: localeCode, Int64(smartCounts.snoozed)),
                "clock",
                palette.accentAi
            ))
        }
        return targets
    }


    package init(
        localeCode: String,
        activeFilter: InboxTriageFilter,
        todayTriagedCount: Int,
        smartCounts: SmartFolderCounts,
        isSyncing: Bool,
        onJumpSmartFolder: @escaping (SmartFolder) -> Void,
        onShowAllInbox: @escaping () -> Void,
        onSyncNow: @escaping () -> Void
    ) {
        self.localeCode = localeCode
        self.activeFilter = activeFilter
        self.todayTriagedCount = todayTriagedCount
        self.smartCounts = smartCounts
        self.isSyncing = isSyncing
        self.onJumpSmartFolder = onJumpSmartFolder
        self.onShowAllInbox = onShowAllInbox
        self.onSyncNow = onSyncNow
    }
    package var body: some View {
        VStack(spacing: PlumeMetrics.space4) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusLg + 4)
                    .fill(palette.surfaceCard)
                    .frame(width: 60, height: 60)
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusLg + 4)
                            .strokeBorder(
                                palette.isDark
                                    ? palette.specularRimGradient
                                    : LinearGradient(
                                        colors: [palette.borderSubtle, palette.borderSubtle],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                lineWidth: 1
                            )
                    )
                    .plumeShadow(palette.shadowContact)

                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .fill(palette.accentSuccessSoft)
                    .frame(width: 38, height: 38)

                Image(systemName: isAllInboxTab ? "checkmark.seal.fill" : activeFilter.activeSystemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
            }

            VStack(spacing: PlumeMetrics.space1 + 2) {
                Text(titleText)
                    .plumeFont(PlumeTypography.windowTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .multilineTextAlignment(.center)

                Text(subtitleText)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 256)
            }

            if todayTriagedCount > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentSuccess)
                    Text(
                        todayTriagedCount == 1
                            ? TriageFlowL10n.string("inbox_zero.triaged_today_one", localeCode: localeCode)
                            : TriageFlowL10n.format(
                                "inbox_zero.triaged_today_many",
                                localeCode: localeCode,
                                Int64(todayTriagedCount)
                            )
                    )
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                }
                .padding(.horizontal, PlumeMetrics.space3)
                .padding(.vertical, 5)
                .background(Capsule().fill(palette.accentSuccessSoft))
                .overlay(
                    Capsule().strokeBorder(
                        palette.accentSuccess.opacity(palette.isDark ? 0.34 : 0.22),
                        lineWidth: 1
                    )
                )
            }

            if !jumpTargets.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Text(TriageFlowL10n.string("inbox_zero.next_heading", localeCode: localeCode))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    VStack(spacing: 6) {
                        ForEach(jumpTargets, id: \.folder) { item in
                            Button {
                                onJumpSmartFolder(item.folder)
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: item.icon)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(item.tint)
                                    Text(item.label)
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(.medium)
                                        .foregroundStyle(palette.inkPrimary)
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(palette.inkTertiary)
                                }
                                .padding(.horizontal, PlumeMetrics.space3)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(palette.surfaceCard))
                                .overlay(
                                    Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1)
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle())
                            .focusEffectDisabled()
                        }
                    }
                }
            }

            if !isAllInboxTab && smartCounts.unifiedInbox > 0 {
                Button(action: onShowAllInbox) {
                    Text(TriageFlowL10n.string("inbox_zero.action.show_all", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                        .overlay(
                            Capsule().strokeBorder(
                                palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.24),
                                lineWidth: 1
                            )
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            } else {
                Button(action: onSyncNow) {
                    HStack(spacing: 6) {
                        if isSyncing {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.68)
                                .frame(width: 12, height: 12)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        Text(TriageFlowL10n.string("inbox_zero.action.sync_now", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .overlay(
                        Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(isSyncing)
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
