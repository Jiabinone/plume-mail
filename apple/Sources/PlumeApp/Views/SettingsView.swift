import PlumeModels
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

// MARK: - Plume Atelier Shared Settings Primitives

struct SettingsScrollContainer<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                content()
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.top, PlumeMetrics.space4)
            .padding(.bottom, PlumeMetrics.space5)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct SettingsSectionCard<HeaderAccessory: View, Content: View>: View {
    let title: String
    var footer: String? = nil
    @ViewBuilder var headerAccessory: () -> HeaderAccessory
    @ViewBuilder var content: () -> Content

    @Environment(\.plumePalette) private var palette

    init(
        title: String,
        footer: String? = nil,
        @ViewBuilder headerAccessory: @escaping () -> HeaderAccessory = { EmptyView() },
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.footer = footer
        self.headerAccessory = headerAccessory
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(title)
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: PlumeMetrics.space2)
                headerAccessory()
            }
            .padding(.horizontal, PlumeMetrics.space1)

            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(
                    top: PlumeMetrics.space3,
                    leading: PlumeMetrics.space4,
                    bottom: PlumeMetrics.space3,
                    trailing: PlumeMetrics.space4
                ),
                elevation: .card
            ) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    content()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let footer, !footer.isEmpty {
                Text(footer)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, PlumeMetrics.space1)
            }
        }
    }
}

struct SettingsRowDivider: View {
    @Environment(\.plumePalette) private var palette

    var body: some View {
        Rectangle()
            .fill(palette.borderSubtle)
            .frame(height: 1)
    }
}

struct SettingsControlRow<Control: View>: View {
    let label: String
    @ViewBuilder var control: () -> Control

    @Environment(\.plumePalette) private var palette

    var body: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            Text(label)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space3)
            control()
        }
    }
}

struct SettingsToggleRow: View {
    let label: String
    @Binding var isOn: Bool

    @Environment(\.plumePalette) private var palette

    var body: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            Text(label)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space3)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }
}

struct SettingsFooterBar<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @Environment(\.plumePalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
            HStack(spacing: PlumeMetrics.space2) {
                content()
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.vertical, PlumeMetrics.space3)
            .background(palette.canvasList)
        }
    }
}

struct SettingsActionButtonStyle: ButtonStyle {
    enum Variant {
        case primary
        case secondary
        case destructive
    }

    let variant: Variant
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        BodyView(configuration: configuration, variant: variant, compact: compact)
    }

    private struct BodyView: View {
        let configuration: Configuration
        let variant: Variant
        let compact: Bool

        @Environment(\.plumePalette) private var palette
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var isHovered: Bool = false

        var body: some View {
            let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
            let bg: Color = switch variant {
            case .primary:
                isEnabled
                    ? (isHovered ? palette.accentPrimary.opacity(0.90) : palette.accentPrimary)
                    : palette.surfaceSubtle
            case .secondary:
                isHovered && isEnabled ? palette.surfaceHover : palette.surfaceSubtle
            case .destructive:
                isHovered && isEnabled
                    ? palette.accentDanger.opacity(palette.isDark ? 0.24 : 0.16)
                    : palette.accentDangerSoft
            }

            let fg: Color = switch variant {
            case .primary:
                isEnabled ? palette.inkOnAccent : palette.inkTertiary
            case .secondary:
                isEnabled ? palette.inkPrimary : palette.inkTertiary
            case .destructive:
                isEnabled ? palette.accentDanger : palette.accentDanger.opacity(0.5)
            }

            let border: Color = switch variant {
            case .primary:
                if !isEnabled {
                    palette.borderSubtle
                } else {
                    palette.isDark ? Color.white.opacity(0.16) : Color.clear
                }
            case .secondary:
                isHovered && isEnabled ? palette.borderStrong : palette.borderSubtle
            case .destructive:
                palette.accentDanger.opacity(0.28)
            }

            configuration.label
                .lineLimit(1)
                .plumeFont(compact ? PlumeTypography.caption : PlumeTypography.callout)
                .fontWeight(.medium)
                .foregroundStyle(fg)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, compact ? 10 : 13)
                .padding(.vertical, compact ? 4.5 : 6)
                .background(shape.fill(bg))
                .overlay(shape.strokeBorder(border, lineWidth: 1))
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1.0)
                .opacity(configuration.isPressed ? 0.92 : 1.0)
                .animation(reduceMotion ? PlumeMotion.reducedMotionCrossfade : PlumeMotion.press, value: configuration.isPressed)
                .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
                .onHover { isHovered = $0 }
        }
    }
}

struct SettingsInputField: View {
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false
    var commitOnBlur: Bool = true
    var onCommit: (() -> Void)? = nil

    @Environment(\.plumePalette) private var palette
    @FocusState private var isFocused: Bool

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        Group {
            if isSecure {
                SecureField("", text: $text, prompt: Text(placeholder).foregroundStyle(palette.inkTertiary))
            } else {
                TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(palette.inkTertiary))
            }
        }
        .labelsHidden()
        .textFieldStyle(.plain)
        .plumeFont(PlumeTypography.callout)
        .foregroundStyle(palette.inkPrimary)
        .multilineTextAlignment(.leading)
        .focused($isFocused)
        .onSubmit { onCommit?() }
        .onChange(of: isFocused) { _, focused in
            if !focused && commitOnBlur { onCommit?() }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5.5)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(
            shape.strokeBorder(
                isFocused ? palette.accentPrimary.opacity(0.75) : palette.borderSubtle,
                lineWidth: isFocused ? 1.25 : 1
            )
        )
    }
}

struct SettingsInputRow: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false
    var onCommit: (() -> Void)? = nil

    var body: some View {
        SettingsControlRow(label: label) {
            SettingsInputField(
                placeholder: placeholder,
                text: $text,
                isSecure: isSecure,
                onCommit: onCommit
            )
            .frame(width: 280)
        }
    }
}

// MARK: - Selectable Option Card (Connection & AI)

struct SettingsSelectableCard: View {
    let icon: String
    let title: String
    let badge: String
    let description: String
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                    Text(title)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Spacer(minLength: PlumeMetrics.space1)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13.5))
                            .foregroundStyle(palette.accentPrimary)
                    }
                }

                Text(badge)
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                            .fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                    )

                Text(description)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)

                Spacer(minLength: 0)
            }
            .padding(PlumeMetrics.space3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                shape.fill(
                    isSelected
                        ? palette.accentPrimarySoft.opacity(palette.isDark ? 0.72 : 0.65)
                        : (isHovered ? palette.surfaceHover : palette.surfaceSubtle)
                )
            )
            .overlay(
                shape.strokeBorder(
                    isSelected
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.75 : 0.65)
                        : (isHovered ? palette.borderStrong : palette.borderSubtle),
                    lineWidth: isSelected ? 1.5 : 1
                )
            )
            .contentShape(shape)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isSelected)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
        .focusEffectDisabled()
        .onHover { isHovered = $0 }
    }
}
