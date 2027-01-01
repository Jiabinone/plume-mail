import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

package struct SwipeGestureSettingsSectionView: View {
    package let localeCode: String
    package let isDemoMode: Bool

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var config: SwipeTriageConfiguration

    package init(localeCode: String, isDemoMode: Bool) {
        self.localeCode = localeCode
        self.isDemoMode = isDemoMode
        self._config = State(initialValue: SwipeTriagePreferences.load(isDemoMode: isDemoMode))
    }

    private func l(_ key: String) -> String {
        SwipeTriageL10n.string(key, localeCode: localeCode)
    }

    private func binding(for keyPath: WritableKeyPath<SwipeTriageConfiguration, SwipeTriageAction>) -> Binding<SwipeTriageAction> {
        Binding(
            get: { config[keyPath: keyPath] },
            set: { newValue in
                var updated = config
                updated[keyPath: keyPath] = newValue
                applyConfig(updated)
            }
        )
    }

    private var allowsFullSwipeBinding: Binding<Bool> {
        Binding(
            get: { config.allowsFullSwipe },
            set: { newValue in
                var updated = config
                updated.allowsFullSwipe = newValue
                applyConfig(updated)
            }
        )
    }

    private func applyConfig(_ updated: SwipeTriageConfiguration) {
        guard updated != config else { return }
        config = updated
        SwipeTriagePreferences.save(updated, isDemoMode: isDemoMode)
    }

    package var body: some View {
        SettingsSectionCard(
            title: l("swipe.settings.section"),
            footer: l("swipe.settings.footer"),
            headerAccessory: {
                if config != .default {
                    Button(l("swipe.settings.reset")) {
                        SwipeTriagePreferences.resetToDefault(isDemoMode: isDemoMode)
                        config = .default
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accentPrimary)
                }
            }
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                Text(l("swipe.settings.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)

                swipePreviewStrip
            }

            SettingsRowDivider()

            actionPickerRow(
                label: l("swipe.leading.primary"),
                selection: binding(for: \.leadingPrimary)
            )

            SettingsRowDivider()

            actionPickerRow(
                label: l("swipe.leading.secondary"),
                selection: binding(for: \.leadingSecondary)
            )

            SettingsRowDivider()

            actionPickerRow(
                label: l("swipe.trailing.primary"),
                selection: binding(for: \.trailingPrimary)
            )

            SettingsRowDivider()

            actionPickerRow(
                label: l("swipe.trailing.secondary"),
                selection: binding(for: \.trailingSecondary)
            )

            SettingsRowDivider()

            HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                let title = l("swipe.full_swipe.toggle")
                let hint = l("swipe.full_swipe.hint")
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                    Text(hint)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityHidden(true)
                Spacer(minLength: PlumeMetrics.space3)
                Toggle("", isOn: allowsFullSwipeBinding)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .accessibilityLabel(Text(verbatim: title))
                    .accessibilityHint(Text(verbatim: hint))
            }
        }
        .onAppear {
            config = SwipeTriagePreferences.load(isDemoMode: isDemoMode)
        }
        .onChange(of: isDemoMode) { _, newValue in
            config = SwipeTriagePreferences.load(isDemoMode: newValue)
        }
        .onReceive(NotificationCenter.default.publisher(for: .plumeSwipeTriageConfigDidChange)) { _ in
            config = SwipeTriagePreferences.load(isDemoMode: isDemoMode)
        }
    }

    private func actionPickerRow(
        label: String,
        selection: Binding<SwipeTriageAction>
    ) -> some View {
        SettingsControlRow(label: label, controlHasLabel: true) {
            Picker(label, selection: selection) {
                ForEach(SwipeTriageAction.allCases) { action in
                    Label(
                        action.localizedTitle(localeCode: localeCode),
                        systemImage: action.systemImage
                    )
                    .tag(action)
                }
            }
            .labelsHidden()
            .frame(width: 210, alignment: .trailing)
        }
    }

    private var swipePreviewStrip: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let leadingActions = config.resolvedActions(for: .leading)
        let trailingActions = config.resolvedActions(for: .trailing)

        return VStack(spacing: PlumeMetrics.space2) {
            HStack {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(l("swipe.preview.swipe_right_hint"))
                        .plumeFont(PlumeTypography.caption)
                }
                .foregroundStyle(palette.inkTertiary)

                Spacer()

                Text(l("swipe.preview.label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)

                Spacer()

                HStack(spacing: 4) {
                    Text(l("swipe.preview.swipe_left_hint"))
                        .plumeFont(PlumeTypography.caption)
                    Image(systemName: "arrow.left")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(palette.inkTertiary)
            }

            HStack(spacing: PlumeMetrics.space2) {
                edgeActionCluster(actions: leadingActions, alignment: .leading)

                HStack(spacing: 6) {
                    Circle()
                        .fill(palette.accentPrimary)
                        .frame(width: 6, height: 6)
                    Text(l("swipe.preview.row_title"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                        .fill(palette.surfaceCardElevated)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
                .layoutPriority(1)

                edgeActionCluster(actions: trailingActions, alignment: .trailing)
            }
            .animation(
                PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
                value: config
            )
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func edgeActionCluster(
        actions: [SwipeTriageAction],
        alignment: HorizontalAlignment
    ) -> some View {
        HStack(spacing: 4) {
            if actions.isEmpty {
                actionPreviewPill(action: .none, isDisabledPlaceholder: true)
            } else {
                ForEach(actions) { action in
                    actionPreviewPill(action: action, isDisabledPlaceholder: false)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .trailing)
    }

    private func actionPreviewPill(
        action: SwipeTriageAction,
        isDisabledPlaceholder: Bool
    ) -> some View {
        let colors = colors(for: action.tone)
        let title = isDisabledPlaceholder
            ? l("swipe.preview.disabled")
            : action.localizedTitle(localeCode: localeCode)

        return HStack(spacing: 4) {
            Image(systemName: action.systemImage)
                .font(.system(size: 10.5, weight: .semibold))
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .foregroundStyle(isDisabledPlaceholder ? palette.inkTertiary : colors.foreground)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(
            Capsule(style: .continuous)
                .fill(isDisabledPlaceholder ? palette.surfaceCard : colors.background)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    isDisabledPlaceholder ? palette.borderSubtle : colors.foreground.opacity(0.24),
                    lineWidth: 1
                )
        )
    }

    private func colors(for tone: SwipeTriageActionTone) -> (foreground: Color, background: Color) {
        switch tone {
        case .neutral: (palette.inkTertiary, palette.surfaceSubtle)
        case .primary: (palette.accentPrimary, palette.accentPrimarySoft)
        case .ai: (palette.accentAi, palette.accentAiSoft)
        case .star: (palette.accentStar, palette.accentStarSoft)
        case .warning: (palette.accentWarning, palette.accentWarningSoft)
        case .secondary: (palette.inkSecondary, palette.surfaceHover)
        case .danger: (palette.accentDanger, palette.accentDangerSoft)
        }
    }
}
