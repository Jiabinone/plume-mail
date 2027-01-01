import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

package func workspaceSpaceAccentColor(_ hex: String) -> Color {
    guard let rgb = WorkspaceSpaceEngine.rgbComponents(fromHex: hex) else {
        return Color(red: 0.231, green: 0.357, blue: 0.859)
    }
    return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
}

/// Compact multi-account Workspace Space pill switcher mounted above the sidebar account rollup strip.
package struct WorkspaceSpaceSwitcherView: View {
    package let spaces: [WorkspaceSpace]
    package let activeSpaceId: String?
    package let allRollupItems: [AccountUnreadRollupItem]
    package let hideUnreadBadges: Bool
    package let localeCode: String
    package let onSelectSpace: (String?) -> Void
    package let onOpenStudio: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var hoveredTargetId: String? = nil
    @State private var hoveringManageButton: Bool = false
    @State private var showOverflowPopover: Bool = false
    @State private var hoveringOverflowButton: Bool = false

    private static let allTargetId = "__all_spaces__"


    package init(
        spaces: [WorkspaceSpace],
        activeSpaceId: String?,
        allRollupItems: [AccountUnreadRollupItem],
        hideUnreadBadges: Bool,
        localeCode: String,
        onSelectSpace: @escaping (String?) -> Void,
        onOpenStudio: @escaping () -> Void
    ) {
        self.spaces = spaces
        self.activeSpaceId = activeSpaceId
        self.allRollupItems = allRollupItems
        self.hideUnreadBadges = hideUnreadBadges
        self.localeCode = localeCode
        self.onSelectSpace = onSelectSpace
        self.onOpenStudio = onOpenStudio
    }
    package var body: some View {
        HStack(spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    allSpacePill
                    ForEach(spaces) { space in
                        spacePill(for: space)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 1)

                if spaces.count > 2 {
                    overflowRow(visibleCount: 2)
                }

                if spaces.count > 1 {
                    overflowRow(visibleCount: 1)
                }

                if !spaces.isEmpty {
                    overflowRow(visibleCount: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            manageButton
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(WorkspaceSpaceL10n.string("spaces.switcher.a11y_bar", localeCode: localeCode))
    }

    private var allSpacePill: some View {
        let isSelected = activeSpaceId == nil
        let isHovered = hoveredTargetId == Self.allTargetId
        let totalUnread = WorkspaceSpaceEngine.unreadCount(for: nil, rollupItems: allRollupItems)
        let showCount = totalUnread > 0 && !hideUnreadBadges
        let tooltip = totalUnread > 0
            ? WorkspaceSpaceL10n.format(
                "spaces.switcher.all_tooltip",
                localeCode: localeCode,
                Int64(totalUnread),
                Int64(allRollupItems.count)
            )
            : WorkspaceSpaceL10n.format(
                "spaces.switcher.all_tooltip_zero",
                localeCode: localeCode,
                Int64(allRollupItems.count)
            )

        return Button {
            onSelectSpace(nil)
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)

                Text(WorkspaceSpaceL10n.string("spaces.switcher.all", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if showCount {
                    Text("\(totalUnread)")
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                        .fixedSize(horizontal: true, vertical: false)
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
        .focusEffectDisabled()
        .help(tooltip)
        .onHover { hovering in
            hoveredTargetId = hovering ? Self.allTargetId : (hoveredTargetId == Self.allTargetId ? nil : hoveredTargetId)
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func spacePill(for space: WorkspaceSpace) -> some View {
        let isSelected = activeSpaceId == space.id
        let isHovered = hoveredTargetId == space.id
        let accent = workspaceSpaceAccentColor(space.colorHex)
        let validIds = WorkspaceSpaceEngine.validAccountIds(
            for: space,
            availableAccountIds: Set(allRollupItems.map(\.accountId))
        )
        let unread = WorkspaceSpaceEngine.unreadCount(for: space, rollupItems: allRollupItems)
        let showCount = unread > 0 && !hideUnreadBadges
        let tooltip = WorkspaceSpaceL10n.format(
            space.focusQuietHint ? "spaces.switcher.space_tooltip_quiet" : "spaces.switcher.space_tooltip",
            localeCode: localeCode,
            space.name,
            Int64(validIds.count),
            Int64(unread)
        )

        Button {
            onSelectSpace(space.id)
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: space.iconName)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(accent)

                Text(space.name)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if space.focusQuietHint {
                    Image(systemName: "moon.fill")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(isSelected ? accent : palette.inkTertiary)
                }

                if showCount {
                    Text("\(unread)")
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(isSelected ? accent : palette.inkTertiary)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3.5)
            .background(
                Capsule().fill(
                    isSelected
                        ? accent.opacity(palette.isDark ? 0.22 : 0.13)
                        : (isHovered ? palette.surfaceHover : palette.surfaceSubtle)
                )
            )
            .overlay(
                Capsule().strokeBorder(
                    isSelected ? accent.opacity(palette.isDark ? 0.56 : 0.36) : palette.borderSubtle,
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
            hoveredTargetId = hovering ? space.id : (hoveredTargetId == space.id ? nil : hoveredTargetId)
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func overflowRow(visibleCount: Int) -> some View {
        let visibleSpaces = Array(spaces.prefix(visibleCount))
        let hiddenSpaces = Array(spaces.dropFirst(visibleCount))
        HStack(spacing: 4) {
            allSpacePill
            ForEach(visibleSpaces) { space in
                spacePill(for: space)
            }
            if !hiddenSpaces.isEmpty {
                overflowMenu(for: hiddenSpaces)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 1)
    }

    private func overflowMenu(for hiddenSpaces: [WorkspaceSpace]) -> some View {
        let activeHidden = hiddenSpaces.first(where: { $0.id == activeSpaceId })
        let activeAccent = activeHidden.map { workspaceSpaceAccentColor($0.colorHex) }
        let label = WorkspaceSpaceL10n.string("spaces.switcher.more_help", localeCode: localeCode)

        return Button {
            showOverflowPopover.toggle()
        } label: {
            HStack(spacing: 2.5) {
                if let activeAccent {
                    Circle()
                        .fill(activeAccent)
                        .frame(width: 5.5, height: 5.5)
                }
                Text("+\(hiddenSpaces.count)")
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(activeAccent ?? (hoveringOverflowButton ? palette.inkPrimary : palette.inkSecondary))
                Image(systemName: "chevron.down")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(activeAccent ?? (hoveringOverflowButton ? palette.inkPrimary : palette.inkTertiary))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3.5)
            .background(
                Capsule().fill(
                    activeAccent.map { $0.opacity(palette.isDark ? 0.22 : 0.13) }
                        ?? (hoveringOverflowButton ? palette.surfaceHover : palette.surfaceSubtle)
                )
            )
            .overlay(
                Capsule().strokeBorder(
                    activeAccent.map { $0.opacity(palette.isDark ? 0.56 : 0.36) } ?? palette.borderSubtle,
                    lineWidth: 1
                )
            )
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: hoveringOverflowButton)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96, pressedOpacity: 0.92))
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .onHover { hoveringOverflowButton = $0 }
        .help(label)
        .accessibilityLabel(label)
        .popover(isPresented: $showOverflowPopover, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(hiddenSpaces) { space in
                    let isSelected = activeSpaceId == space.id
                    let accent = workspaceSpaceAccentColor(space.colorHex)
                    let unread = WorkspaceSpaceEngine.unreadCount(for: space, rollupItems: allRollupItems)
                    let showCount = unread > 0 && !hideUnreadBadges
                    Button {
                        showOverflowPopover = false
                        onSelectSpace(space.id)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: space.iconName)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(accent)
                                .frame(width: 14)
                            Text(space.name)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(isSelected ? .semibold : .medium)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                            if space.focusQuietHint {
                                Image(systemName: "moon.fill")
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .foregroundStyle(palette.inkTertiary)
                            }
                            Spacer(minLength: 10)
                            if showCount {
                                Text("\(unread)")
                                    .plumeFont(PlumeTypography.badgeCount)
                                    .foregroundStyle(isSelected ? accent : palette.inkTertiary)
                            }
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(accent)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .frame(minWidth: 164, alignment: .leading)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(isSelected ? accent.opacity(palette.isDark ? 0.2 : 0.12) : .clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }
            }
            .padding(6)
            .background(palette.surfaceCard)
        }
    }

    private var manageButton: some View {
        let helpTitle = WorkspaceSpaceL10n.string("spaces.switcher.manage_help", localeCode: localeCode)
        return Button {
            onOpenStudio()
        } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(hoveringManageButton ? palette.inkPrimary : palette.inkSecondary)
                .frame(width: 22, height: 22)
                .background(
                    Circle().fill(hoveringManageButton ? palette.surfaceHover : palette.surfaceSubtle)
                )
                .overlay(
                    Circle().strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
                .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: hoveringManageButton)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94, pressedOpacity: 0.9))
        .focusEffectDisabled()
        .onHover { hoveringManageButton = $0 }
        .help(helpTitle)
        .accessibilityLabel(helpTitle)
    }
}
