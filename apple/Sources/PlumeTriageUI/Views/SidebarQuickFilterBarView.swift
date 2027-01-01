import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

/// Compact Atelier quick filter bar pinned at the top of the sidebar scroll content.
package struct SidebarQuickFilterBarView: View {
    @Binding package var query: String
    package let matchCount: Int
    package let localeCode: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool

    private var hasNonWhitespaceQuery: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }


    package init(
        query: Binding<String>,
        matchCount: Int,
        localeCode: String
    ) {
        self._query = query
        self.matchCount = matchCount
        self.localeCode = localeCode
    }
    package var body: some View {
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
package struct SidebarAccountRollupStripView: View {
    package let items: [AccountUnreadRollupItem]
    package let selectedAccountId: String?
    package let selectedFolderPath: String?
    package let hideUnreadBadges: Bool
    package let localeCode: String
    package let onSelectAccount: (AccountUnreadRollupItem) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveredAccountId: String? = nil
    @State private var showOverflowPopover: Bool = false
    @State private var hoveringOverflowButton: Bool = false


    package init(
        items: [AccountUnreadRollupItem],
        selectedAccountId: String?,
        selectedFolderPath: String?,
        hideUnreadBadges: Bool,
        localeCode: String,
        onSelectAccount: @escaping (AccountUnreadRollupItem) -> Void
    ) {
        self.items = items
        self.selectedAccountId = selectedAccountId
        self.selectedFolderPath = selectedFolderPath
        self.hideUnreadBadges = hideUnreadBadges
        self.localeCode = localeCode
        self.onSelectAccount = onSelectAccount
    }
    package var body: some View {
        let full = SidebarAccountPresentation.make(
            items: items,
            selectedAccountId: selectedAccountId,
            selectedFolderPath: selectedFolderPath,
            maximumVisibleCount: items.count
        )
        let compact = SidebarAccountPresentation.make(
            items: items,
            selectedAccountId: selectedAccountId,
            selectedFolderPath: selectedFolderPath,
            maximumVisibleCount: 2
        )
        let focused = SidebarAccountPresentation.make(
            items: items,
            selectedAccountId: selectedAccountId,
            selectedFolderPath: selectedFolderPath,
            maximumVisibleCount: 1
        )

        ViewThatFits(in: .horizontal) {
            accountRow(full, useCompactLabels: false)
            accountRow(compact, useCompactLabels: false)
            accountRow(focused, useCompactLabels: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(SidebarFilterL10n.string("sidebar_filter.a11y.rollup_strip", localeCode: localeCode))
    }

    private func accountRow(
        _ presentation: SidebarAccountPresentation,
        useCompactLabels: Bool
    ) -> some View {
        HStack(spacing: 4) {
            ForEach(presentation.visibleItems) { item in
                accountPill(for: item, useCompactLabel: useCompactLabels)
            }
            if !presentation.overflowItems.isEmpty {
                accountOverflowMenu(for: presentation.overflowItems)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func accountOverflowMenu(for hiddenItems: [AccountUnreadRollupItem]) -> some View {
        let hasActiveHidden = hiddenItems.contains(where: { isInboxSelected(for: $0) })
        let a11y = SidebarFilterL10n.string("sidebar_filter.a11y.rollup_strip", localeCode: localeCode)

        Button {
            showOverflowPopover.toggle()
        } label: {
            HStack(spacing: 2.5) {
                Text("+\(hiddenItems.count)")
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(hasActiveHidden ? palette.accentPrimary : (hoveringOverflowButton ? palette.inkPrimary : palette.inkSecondary))
                Image(systemName: "chevron.down")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(hasActiveHidden ? palette.accentPrimary : (hoveringOverflowButton ? palette.inkPrimary : palette.inkTertiary))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3.5)
            .background(
                Capsule().fill(
                    hasActiveHidden
                        ? palette.surfaceSelection
                        : (hoveringOverflowButton ? palette.surfaceHover : palette.surfaceSubtle)
                )
            )
            .overlay(
                Capsule().strokeBorder(
                    hasActiveHidden ? palette.surfaceSelectionBorder : palette.borderSubtle,
                    lineWidth: 1
                )
            )
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: hoveringOverflowButton)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96, pressedOpacity: 0.92))
        .fixedSize(horizontal: true, vertical: false)
        .onHover { hoveringOverflowButton = $0 }
        .help(a11y)
        .accessibilityLabel(a11y)
        .popover(isPresented: $showOverflowPopover, arrowEdge: .bottom) {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(hiddenItems) { item in
                        let isSelected = isInboxSelected(for: item)
                        let showCount = item.unreadCount > 0 && !hideUnreadBadges
                        Button {
                            showOverflowPopover = false
                            onSelectAccount(item)
                        } label: {
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(item.color.swiftUIColor)
                                    .frame(width: 7, height: 7)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.displayName)
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(isSelected ? .semibold : .medium)
                                        .foregroundStyle(palette.inkPrimary)
                                        .lineLimit(1)
                                    Text(item.email)
                                        .plumeFont(PlumeTypography.caption)
                                        .foregroundStyle(palette.inkTertiary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 8)
                                if showCount {
                                    Text("\(item.unreadCount)")
                                        .plumeFont(PlumeTypography.badgeCount)
                                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                                }
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundStyle(palette.accentPrimary)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(isSelected ? palette.surfaceSelection : .clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("\(item.displayName) (\(item.email))")
                        .accessibilityLabel("\(item.displayName), \(item.email)")
                    }
                }
                .padding(6)
            }
            .frame(minWidth: 220, maxWidth: 280, maxHeight: 300)
            .scrollIndicators(.visible)
            .background(palette.surfaceCard)
        }
    }

    @ViewBuilder
    private func accountPill(for item: AccountUnreadRollupItem, useCompactLabel: Bool) -> some View {
        let isSelected = isInboxSelected(for: item)
        let isHovered = hoveredAccountId == item.accountId
        let showCount = item.unreadCount > 0 && !hideUnreadBadges
        let label = useCompactLabel ? SidebarAccountPresentation.compactLabel(for: item) : item.displayName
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
            HStack(spacing: 3.5) {
                Circle()
                    .fill(item.color.swiftUIColor)
                    .frame(width: 6.5, height: 6.5)
                    .fixedSize()

                Text(label)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: !useCompactLabel, vertical: false)

                if showCount {
                    Text("\(item.unreadCount)")
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(1)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3.5)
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
        .help(tooltip)
        .onHover { hovering in
            hoveredAccountId = hovering ? item.accountId : (hoveredAccountId == item.accountId ? nil : hoveredAccountId)
        }
        .accessibilityLabel("\(item.displayName), \(item.email)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func isInboxSelected(for item: AccountUnreadRollupItem) -> Bool {
        SidebarAccountPresentation.isInboxSelected(
            for: item,
            selectedAccountId: selectedAccountId,
            selectedFolderPath: selectedFolderPath
        )
    }
}

/// Centered empty state displayed when the active sidebar filter matches zero items.
package struct SidebarFilterEmptyStateView: View {
    package let localeCode: String
    package let onClear: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHoveringClear: Bool = false


    package init(
        localeCode: String,
        onClear: @escaping () -> Void
    ) {
        self.localeCode = localeCode
        self.onClear = onClear
    }
    package var body: some View {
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
