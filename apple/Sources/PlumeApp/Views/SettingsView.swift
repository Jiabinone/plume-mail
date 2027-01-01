import PlumeModels
import PlumeAppCore
import SwiftUI

struct SettingsView: View {
    @Bindable var store: AppStore
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private let tabs: [SettingsTab] = [.general, .accounts, .rules, .connection, .privacy, .ai]

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: PlumeMetrics.space1) {
                ForEach(tabs, id: \.self) { tab in
                    SettingsSidebarTabRow(
                        title: title(for: tab),
                        iconName: iconName(for: tab),
                        iconTint: iconTint(for: tab),
                        isSelected: store.selectedSettingsTab == tab,
                        appearsActive: appearsActive,
                        statusDotColor: tab == .connection ? connectionDotColor : nil
                    ) {
                        store.selectedSettingsTab = tab
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .padding(.vertical, PlumeMetrics.space3)
            .frame(width: 196)
            .frame(maxHeight: .infinity)
            .background {
                if reduceTransparency {
                    palette.canvasSidebar
                } else {
                    ZStack {
                        Rectangle().fill(.ultraThinMaterial)
                        palette.canvasSidebar.opacity(palette.isDark ? 0.62 : 0.68)
                    }
                }
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(width: 1)

            Group {
                switch store.selectedSettingsTab {
                case .general:
                    GeneralSettingsTab(store: store)
                case .accounts:
                    AccountsSettingsTab(store: store)
                case .rules:
                    RulesSettingsTab(store: store)
                case .connection:
                    ConnectionSettingsTab(store: store)
                case .privacy:
                    PrivacySettingsTab(store: store)
                case .ai:
                    AiSettingsTab(store: store)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasList)
        }
        .navigationTitle(title(for: store.selectedSettingsTab))
        .frame(width: 756, height: 616)
    }

    private var connectionDotColor: Color {
        if store.hasPendingConnectionChanges { return palette.accentWarning }
        return store.isConnected ? palette.accentSuccess : palette.accentWarning
    }

    private func title(for tab: SettingsTab) -> String {
        switch tab {
        case .general: store.l("settings.tab.general")
        case .accounts: store.l("settings.tab.accounts")
        case .rules: store.l("settings.tab.rules")
        case .connection: store.l("settings.tab.connection")
        case .privacy: store.l("settings.tab.privacy")
        case .ai: store.l("settings.tab.ai")
        }
    }

    private func iconName(for tab: SettingsTab) -> String {
        switch tab {
        case .general: "gearshape"
        case .accounts: "at"
        case .rules: "slider.horizontal.3"
        case .connection: "network"
        case .privacy: "lock.shield"
        case .ai: "sparkles"
        }
    }

    private func iconTint(for tab: SettingsTab) -> Color {
        switch tab {
        case .general: palette.inkSecondary
        case .accounts: palette.accentPrimary
        case .rules: palette.accentPrimary
        case .connection: palette.accentOtp
        case .privacy: palette.accentPrimary
        case .ai: palette.accentAi
        }
    }
}

// MARK: - Sidebar Navigation Tab Row

private struct SettingsSidebarTabRow: View {
    let title: String
    let iconName: String
    let iconTint: Color
    let isSelected: Bool
    let appearsActive: Bool
    let statusDotColor: Color?
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    private var rowFill: Color {
        if isSelected {
            return appearsActive ? palette.surfaceSelection : palette.surfaceSelection.opacity(0.75)
        }
        return isHovered ? palette.surfaceHover : .clear
    }

    private var rowBorder: Color {
        if isSelected {
            return appearsActive ? palette.surfaceSelectionBorder : palette.surfaceSelectionBorder.opacity(0.60)
        }
        return .clear
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.sidebarRowRadius)
        Button(action: action) {
            HStack(spacing: PlumeMetrics.space2 + 1) {
                Image(systemName: iconName)
                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? palette.accentPrimary : iconTint)
                    .frame(width: 20)

                Text(title)
                    .plumeFont(isSelected ? PlumeTypography.rowSenderUnread : PlumeTypography.callout)
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .lineLimit(1)

                Spacer(minLength: PlumeMetrics.space1)

                if let dot = statusDotColor {
                    Circle()
                        .fill(dot)
                        .frame(width: 6.5, height: 6.5)
                }
            }
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .padding(.vertical, 7)
            .background(shape.fill(rowFill))
            .overlay(shape.strokeBorder(rowBorder, lineWidth: 1))
            .contentShape(shape)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isSelected)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
        .focusEffectDisabled()
        .onHover { isHovered = $0 }
    }
}
