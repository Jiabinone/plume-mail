import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

/// Settings -> Accounts card displaying configured Workspace Spaces, current active space, and studio launcher.
package struct WorkspaceSpaceSettingsCardView: View {
    @Bindable package var store: AppStore
    @Binding package var showSheet: Bool

    @Environment(\.plumePalette) private var palette

    private var spaceStore: WorkspaceSpaceStore { .shared }
    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var summaryText: String {
        switch spaceStore.spaces.count {
        case 0:
            return l("spaces.settings.summary_empty")
        case 1:
            return l("spaces.settings.summary_one")
        default:
            return lf("spaces.settings.summary_many", Int64(spaceStore.spaces.count))
        }
    }


    package init(
        store: AppStore,
        showSheet: Binding<Bool>
    ) {
        self.store = store
        self._showSheet = showSheet
    }
    package var body: some View {
        SettingsSectionCard(title: l("spaces.settings.card_title")) {
            HStack(spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(palette.accentPrimarySoft)
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
                    Image(systemName: "rectangle.3.group.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(summaryText)
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)

                        activeSpaceBadge
                    }

                    Text(l("spaces.settings.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .layoutPriority(1)

                Spacer(minLength: PlumeMetrics.space2)

                Button(l("spaces.settings.open_button")) {
                    showSheet = true
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.vertical, 2)

            if !spaceStore.spaces.isEmpty {
                SettingsRowDivider()

                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    ForEach(spaceStore.spaces.prefix(4)) { space in
                        spaceSummaryRow(space)
                    }
                }
            }
        }
        .task(id: "\(isDemoActive):\(store.accounts.count):\(localeCode)") {
            spaceStore.syncDemoSession(
                isDemo: isDemoActive,
                accountIds: store.accounts.map(\.id),
                localeCode: localeCode
            )
        }
    }

    @ViewBuilder
    private var activeSpaceBadge: some View {
        let active = spaceStore.activeSpace
        let tint = active.map { workspaceSpaceAccentColor($0.colorHex) } ?? palette.accentPrimary
        HStack(spacing: 4) {
            if let active {
                Circle()
                    .fill(tint)
                    .frame(width: 6, height: 6)
                Image(systemName: active.iconName)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(tint)
            } else {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
            }
            Text("\(l("spaces.settings.active_prefix")) \(active?.name ?? l("spaces.settings.active_all"))")
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(active != nil ? tint : palette.inkSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2.5)
        .background(
            Capsule().fill(
                active != nil
                    ? tint.opacity(palette.isDark ? 0.18 : 0.11)
                    : palette.surfaceSubtle
            )
        )
        .overlay(
            Capsule().strokeBorder(
                active != nil
                    ? tint.opacity(palette.isDark ? 0.34 : 0.22)
                    : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .fixedSize(horizontal: true, vertical: false)
    }

    private func spaceSummaryRow(_ space: WorkspaceSpace) -> some View {
        let accent = workspaceSpaceAccentColor(space.colorHex)
        let validIds = WorkspaceSpaceEngine.validAccountIds(
            for: space,
            availableAccountIds: Set(store.accounts.map(\.id))
        )
        let isActive = spaceStore.activeSpaceId == space.id

        return HStack(spacing: PlumeMetrics.space2) {
            Circle()
                .fill(accent)
                .frame(width: 8, height: 8)

            Image(systemName: space.iconName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 14)

            Text(space.name)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(isActive ? .semibold : .medium)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if space.focusQuietHint {
                HStack(spacing: 3) {
                    Image(systemName: "moon.fill")
                        .font(.system(size: 8.5, weight: .semibold))
                    Text(l("spaces.switcher.quiet_badge"))
                        .font(.system(size: 10, weight: .medium))
                }
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(palette.surfaceSubtle))
            }

            Spacer(minLength: PlumeMetrics.space2)

            Text(lf("spaces.settings.member_count", Int64(validIds.count)))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private func l(_ key: String) -> String {
        WorkspaceSpaceL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = WorkspaceSpaceL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
