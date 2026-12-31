import PlumeModels
import SwiftUI

/// Compact Atelier quick filter bar pinned at the top of the sidebar scroll content.
struct SidebarQuickFilterBarView: View {
    @Binding var query: String
    let matchCount: Int
    let localeCode: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool

    private var hasNonWhitespaceQuery: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isFocused ? palette.accentPrimary : palette.inkTertiary)
                .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isFocused)

            TextField(
                SidebarFilterL10n.string("sidebar_filter.placeholder", localeCode: localeCode),
                text: $query
            )
            .textFieldStyle(.plain)
            .plumeFont(PlumeTypography.callout)
            .foregroundStyle(palette.inkPrimary)
            .focused($isFocused)
            .onExitCommand {
                if !query.isEmpty {
                    query = ""
                }
            }
            .accessibilityLabel(SidebarFilterL10n.string("sidebar_filter.a11y.input", localeCode: localeCode))

            if hasNonWhitespaceQuery {
                Text(SidebarFilterL10n.format("sidebar_filter.match_badge", localeCode: localeCode, matchCount))
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(matchCount > 0 ? palette.inkSecondary : palette.inkTertiary)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .accessibilityLabel(
                        SidebarFilterL10n.format("sidebar_filter.match_accessibility", localeCode: localeCode, matchCount)
                    )
            }

            if !query.isEmpty {
                PlumeIconButton(
                    systemImage: "xmark.circle.fill",
                    size: 18,
                    iconSize: 11.5,
                    helpText: SidebarFilterL10n.string("sidebar_filter.clear_help", localeCode: localeCode),
                    accessibilityLabelText: SidebarFilterL10n.string("sidebar_filter.clear_help", localeCode: localeCode)
                ) {
                    query = ""
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(
                    isFocused
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.65 : 0.48)
                        : (palette.increasedContrast ? palette.borderStrong : palette.borderSubtle),
                    lineWidth: 1
                )
        )
        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isFocused)
    }
}

/// Horizontal strip of compact multi-account unread pills that jump directly to each account's Inbox.
struct SidebarAccountRollupStripView: View {
    let items: [AccountUnreadRollupItem]
    let selectedAccountId: String?
    let selectedFolderPath: String?
    let hideUnreadBadges: Bool
    let localeCode: String
    let onSelectAccount: (AccountUnreadRollupItem) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveredAccountId: String? = nil

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach(items) { item in
                    accountPill(for: item)
                }
            }
            .padding(.vertical, 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(SidebarFilterL10n.string("sidebar_filter.a11y.rollup_strip", localeCode: localeCode))
    }

    @ViewBuilder
    private func accountPill(for item: AccountUnreadRollupItem) -> some View {
        let isSelected = isInboxSelected(for: item)
        let isHovered = hoveredAccountId == item.accountId
        let showCount = item.unreadCount > 0 && !hideUnreadBadges
        let tooltip = showCount
            ? SidebarFilterL10n.format(
                "sidebar_filter.rollup.tooltip_unread",
                localeCode: localeCode,
                item.displayName,
                item.email,
                Int64(item.unreadCount)
            )
            : SidebarFilterL10n.format(
                "sidebar_filter.rollup.tooltip",
                localeCode: localeCode,
                item.displayName,
                item.email
            )

        Button {
            onSelectAccount(item)
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(item.color.swiftUIColor)
                    .frame(width: 7, height: 7)

                Text(item.displayName)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .lineLimit(1)

                if showCount {
                    Text("\(item.unreadCount)")
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(
                    isSelected
                        ? palette.surfaceSelection
                        : (isHovered ? palette.surfaceHover : palette.surfaceSubtle)
                )
            )
            .overlay(
                Capsule().strokeBorder(
                    isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle,
                    lineWidth: 1
                )
            )
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isSelected)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97, pressedOpacity: 0.93))
        .focusEffectDisabled()
        .help(tooltip)
        .onHover { hovering in
            hoveredAccountId = hovering ? item.accountId : (hoveredAccountId == item.accountId ? nil : hoveredAccountId)
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func isInboxSelected(for item: AccountUnreadRollupItem) -> Bool {
        guard let selectedAccountId, let selectedFolderPath, selectedAccountId == item.accountId else {
            return false
        }
        if let targetPath = item.inboxFolderPath {
            return selectedFolderPath.caseInsensitiveCompare(targetPath) == .orderedSame
        }
        return selectedFolderPath.caseInsensitiveCompare("INBOX") == .orderedSame
    }
}

/// Centered empty state displayed when the active sidebar filter matches zero items.
struct SidebarFilterEmptyStateView: View {
    let localeCode: String
    let onClear: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHoveringClear: Bool = false

    var body: some View {
        VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(palette.inkTertiary)

            Text(SidebarFilterL10n.string("sidebar_filter.empty.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)

            Text(SidebarFilterL10n.string("sidebar_filter.empty.subtitle", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .multilineTextAlignment(.center)

            Button(action: onClear) {
                Text(SidebarFilterL10n.string("sidebar_filter.empty.clear_action", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        Capsule().fill(isHoveringClear ? palette.surfaceHover : palette.surfaceCard)
                    )
                    .overlay(
                        Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                    .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHoveringClear)
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .onHover { isHoveringClear = $0 }
            .padding(.top, PlumeMetrics.space1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space6)
    }
}
