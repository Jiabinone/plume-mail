import SwiftUI

// MARK: - Plume Atelier Shared Settings Primitives

package struct SettingsScrollContainer<Content: View>: View {
    @ViewBuilder package var content: () -> Content

    package init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    package var body: some View {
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

package struct SettingsSectionCard<HeaderAccessory: View, Content: View>: View {
    package let title: String
    package var footer: String? = nil
    @ViewBuilder package var headerAccessory: () -> HeaderAccessory
    @ViewBuilder package var content: () -> Content

    @Environment(\.plumePalette) private var palette

    package init(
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

    package var body: some View {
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

package struct SettingsRowDivider: View {
    @Environment(\.plumePalette) private var palette

    package init() {}

    package var body: some View {
        Rectangle()
            .fill(palette.borderSubtle)
            .frame(height: 1)
    }
}

package struct SettingsControlRow<Control: View>: View {
    package let label: String
    private let controlHasLabel: Bool
    @ViewBuilder package var control: () -> Control

    @Environment(\.plumePalette) private var palette

    package init(label: String, controlHasLabel: Bool = false, @ViewBuilder control: @escaping () -> Control) {
        self.label = label
        self.controlHasLabel = controlHasLabel
        self.control = control
    }

    package var body: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            Text(label)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                // 控件已有原生标题时，只保留屏幕上的文字，避免逐项读屏重复报名称。
                .accessibilityHidden(controlHasLabel)
            Spacer(minLength: PlumeMetrics.space3)
            control()
        }
    }
}

package struct SettingsToggleRow: View {
    package let label: String
    @Binding package var isOn: Bool

    @Environment(\.plumePalette) private var palette

    package init(label: String, isOn: Binding<Bool>) {
        self.label = label
        self._isOn = isOn
    }

    package var body: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            Text(label)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            Spacer(minLength: PlumeMetrics.space3)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .accessibilityLabel(Text(verbatim: label))
        }
    }
}

package struct SettingsFooterBar<Content: View>: View {
    @ViewBuilder package var content: () -> Content
    @Environment(\.plumePalette) private var palette

    package init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    package var body: some View {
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

package struct SettingsActionButtonStyle: ButtonStyle {
    package enum Variant {
        case primary
        case secondary
        case destructive
    }

    package let variant: Variant
    package var compact: Bool = false

    package init(variant: Variant, compact: Bool = false) {
        self.variant = variant
        self.compact = compact
    }

    package func makeBody(configuration: Configuration) -> some View {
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

package struct SettingsInputField: View {
    package let placeholder: String
    @Binding package var text: String
    package var isSecure: Bool = false
    package var commitOnBlur: Bool = true
    package var onCommit: (() -> Void)? = nil

    @Environment(\.plumePalette) private var palette
    @FocusState private var isFocused: Bool

    package init(
        placeholder: String,
        text: Binding<String>,
        isSecure: Bool = false,
        commitOnBlur: Bool = true,
        onCommit: (() -> Void)? = nil
    ) {
        self.placeholder = placeholder
        self._text = text
        self.isSecure = isSecure
        self.commitOnBlur = commitOnBlur
        self.onCommit = onCommit
    }

    package var body: some View {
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

package struct SettingsInputRow: View {
    package let label: String
    package let placeholder: String
    @Binding package var text: String
    package var isSecure: Bool = false
    package var onCommit: (() -> Void)? = nil

    package init(
        label: String,
        placeholder: String,
        text: Binding<String>,
        isSecure: Bool = false,
        onCommit: (() -> Void)? = nil
    ) {
        self.label = label
        self.placeholder = placeholder
        self._text = text
        self.isSecure = isSecure
        self.onCommit = onCommit
    }

    package var body: some View {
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

package struct SettingsSelectableCard: View {
    package let icon: String
    package let title: String
    package let badge: String
    package let description: String
    package let isSelected: Bool
    package let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    package init(
        icon: String,
        title: String,
        badge: String,
        description: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) {
        self.icon = icon
        self.title = title
        self.badge = badge
        self.description = description
        self.isSelected = isSelected
        self.action = action
    }

    package var body: some View {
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
