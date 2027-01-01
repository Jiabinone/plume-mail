import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI

struct SubscriptionHubSearchAndSortToolbar: View {
    @Binding var searchQuery: String
    @Binding var sortOption: SubscriptionSortOption
    @Binding var isMultiSelectMode: Bool
    let localeCode: String
    let isDisabled: Bool
    let onToggleMultiSelect: () -> Void

    @Environment(\.plumePalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(searchQuery.isEmpty ? palette.inkTertiary : palette.accentPrimary)

                TextField(
                    SubscriptionBulkCleanupL10n.string("subs_bulk.search.placeholder", localeCode: localeCode),
                    text: $searchQuery
                )
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)

                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help(SubscriptionBulkCleanupL10n.string("subs_bulk.search.clear", localeCode: localeCode))
                    .accessibilityLabel(SubscriptionBulkCleanupL10n.string("subs_bulk.search.clear", localeCode: localeCode))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(palette.surfaceSubtle))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))

            HStack(spacing: PlumeMetrics.space2) {
                Menu {
                    ForEach(SubscriptionSortOption.allCases) { option in
                        Button {
                            sortOption = option
                        } label: {
                            if sortOption == option {
                                Label(option.localizedTitle(localeCode: localeCode), systemImage: "checkmark")
                            } else {
                                Text(option.localizedTitle(localeCode: localeCode))
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(sortOption == .recent ? palette.inkTertiary : palette.accentPrimary)
                        Text(sortOption.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                    }
                    .foregroundStyle(sortOption == .recent ? palette.inkSecondary : palette.inkPrimary)
                    .padding(.horizontal, 8.5)
                    .padding(.vertical, 4.5)
                    .background(
                        Capsule().fill(sortOption == .recent ? palette.surfaceSubtle : palette.surfaceSelection)
                    )
                    .overlay(
                        Capsule().strokeBorder(
                            sortOption == .recent ? palette.borderSubtle : palette.surfaceSelectionBorder,
                            lineWidth: 1
                        )
                    )
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: PlumeMetrics.space1)

                Button(action: onToggleMultiSelect) {
                    HStack(spacing: 4) {
                        Image(systemName: isMultiSelectMode ? "checkmark.circle.fill" : "checklist")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(
                            SubscriptionBulkCleanupL10n.string(
                                isMultiSelectMode ? "subs_bulk.select.done" : "subs_bulk.select.enter",
                                localeCode: localeCode
                            )
                        )
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                    }
                    .foregroundStyle(isMultiSelectMode ? palette.inkOnAccent : palette.inkSecondary)
                    .padding(.horizontal, 9.5)
                    .padding(.vertical, 4.5)
                    .background(
                        Capsule().fill(isMultiSelectMode ? palette.accentPrimary : palette.surfaceSubtle)
                    )
                    .overlay(
                        Capsule().strokeBorder(
                            isMultiSelectMode ? palette.accentPrimary : palette.borderSubtle,
                            lineWidth: 1
                        )
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
                .disabled(isDisabled)
            }
        }
    }
}

struct SubscriptionReadHealthBar: View {
    let sender: SubscriptionSenderSummary
    let localeCode: String

    @Environment(\.plumePalette) private var palette

    private var tier: SubscriptionEngagementTier {
        SubscriptionHubFilterEngine.engagementTier(for: sender)
    }

    private var tintColor: Color {
        switch tier {
        case .unsubscribed: palette.inkTertiary
        case .noisy: palette.accentWarning
        case .moderate: palette.accentPrimary
        case .engaged: palette.accentSuccess
        }
    }

    private var fillFraction: CGFloat {
        let clamped = min(max(Double(sender.readRatePct), 0), 100) / 100.0
        return max(clamped, sender.isUnsubscribed ? 0.0 : 0.06)
    }

    var body: some View {
        HStack(spacing: PlumeMetrics.space2) {
            GeometryReader { geo in
                let width = max(0, geo.size.width)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.surfaceSubtle)
                    Capsule()
                        .fill(tintColor.opacity(sender.isUnsubscribed ? 0.45 : 0.85))
                        .frame(width: width * fillFraction)
                }
            }
            .frame(height: 3.5)

            if sender.unsubscribeOneClick && !sender.isUnsubscribed {
                HStack(spacing: 2) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 8, weight: .bold))
                    Text(L10n.string("subscriptions.badge.one_click", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.accentPrimary)
                .fixedSize(horizontal: true, vertical: false)
            }

            HStack(spacing: 3.5) {
                Circle()
                    .fill(tintColor)
                    .frame(width: 5, height: 5)
                Text(tier.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(tier == .noisy ? palette.accentWarning : palette.inkTertiary)
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }
}

struct SubscriptionBulkActionBar: View {
    let stats: SubscriptionBulkSelectionStats
    let inactiveSelectableCount: Int
    let isProcessing: Bool
    let localeCode: String
    let onSelectInactive: () -> Void
    let onClearSelection: () -> Void
    let onBatchArchive: () -> Void
    let onRequestBatchUnsubscribe: () -> Void

    @Environment(\.plumePalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space1 + 2) {
                    if stats.selectedCount > 0 {
                        Text(
                            SubscriptionBulkCleanupL10n.formatted(
                                "subs_bulk.bulk.selected_summary",
                                localeCode: localeCode,
                                Int64(stats.selectedCount),
                                Int64(stats.totalMessageCount)
                            )
                        )
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    } else {
                        Text(SubscriptionBulkCleanupL10n.string("subs_bulk.bulk.selected_none", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: PlumeMetrics.space1)

                    if inactiveSelectableCount > 0 {
                        Button(action: onSelectInactive) {
                            Text(SubscriptionBulkCleanupL10n.string("subs_bulk.select.all_inactive", localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.accentWarning)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(palette.accentWarningSoft))
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .fixedSize(horizontal: true, vertical: false)
                        .disabled(isProcessing)
                    }

                    if stats.selectedCount > 0 {
                        Button(action: onClearSelection) {
                            Text(SubscriptionBulkCleanupL10n.string("subs_bulk.select.clear", localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 3)
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .fixedSize(horizontal: true, vertical: false)
                        .disabled(isProcessing)
                    }
                }

                HStack(spacing: PlumeMetrics.space2) {
                    if isProcessing {
                        HStack(spacing: 6) {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.75)
                                .frame(width: 14, height: 14)
                            Text(SubscriptionBulkCleanupL10n.string("subs_bulk.bulk.working", localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 5)
                    } else {
                        Button(action: onBatchArchive) {
                            HStack(spacing: 4) {
                                Image(systemName: "archivebox")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(SubscriptionBulkCleanupL10n.string("subs_bulk.bulk.archive", localeCode: localeCode))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.semibold)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(stats.selectedCount > 0 ? palette.inkPrimary : palette.inkTertiary)
                            .padding(.horizontal, PlumeMetrics.space3)
                            .padding(.vertical, 6.5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.surfaceSubtle)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .fixedSize(horizontal: true, vertical: false)
                        .disabled(stats.selectedCount == 0)

                        Button(action: onRequestBatchUnsubscribe) {
                            HStack(spacing: 4) {
                                Image(systemName: "hand.raised.fill")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(SubscriptionBulkCleanupL10n.string("subs_bulk.bulk.unsubscribe_archive", localeCode: localeCode))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.semibold)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(stats.selectedCount > 0 ? palette.inkOnAccent : palette.inkTertiary)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, PlumeMetrics.space2)
                            .padding(.vertical, 6.5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(stats.selectedCount > 0 ? palette.accentPrimary : palette.surfaceSubtle)
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .disabled(stats.selectedCount == 0)
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, PlumeMetrics.space2 + 2)
            .background(palette.surfaceCard)
        }
    }
}
