import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

/// Reusable 30-minute interval picker for minute-of-day values (`0...1439`).
struct FocusQuietTimePicker: View {
    let title: String
    @Binding var minute: Int
    var width: CGFloat = 96

    @Environment(\.plumePalette) private var palette

    var options: [Int] {
        var values = stride(from: 0, to: 1440, by: 30).map { $0 }
        let clamped = FocusModeConfig.clampedMinute(minute)
        if !values.contains(clamped) {
            values.append(clamped)
            values.sort()
        }
        return values
    }

    var body: some View {
        Picker(title, selection: $minute) {
            ForEach(options, id: \.self) { m in
                Text(FocusModeConfig.formatMinute(m))
                    .monospacedDigit()
                    .tag(m)
            }
        }
        .labelsHidden()
        .frame(width: width)
        .foregroundStyle(palette.inkPrimary)
    }
}

/// Reusable schedule and VIP/OTP break-through controls shared by `FocusModePopoverView`
/// and `GeneralSettingsTab`.
package struct FocusQuietScheduleControls: View {
    @Bindable package var controller: FocusModeController
    package let localeCode: String
    package var useSettingsRows: Bool = false

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    package init(
        controller: FocusModeController,
        localeCode: String,
        useSettingsRows: Bool = false
    ) {
        self.controller = controller
        self.localeCode = localeCode
        self.useSettingsRows = useSettingsRows
    }
    private func l(_ key: String) -> String {
        FocusModeL10n.string(key, localeCode: localeCode)
    }

    private var quietHoursBinding: Binding<Bool> {
        Binding(
            get: { controller.config.quietHoursEnabled },
            set: { newVal in
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    controller.config.quietHoursEnabled = newVal
                }
            }
        )
    }

    private var startMinuteBinding: Binding<Int> {
        Binding(
            get: { controller.config.quietStartMinute },
            set: { controller.config.quietStartMinute = FocusModeConfig.clampedMinute($0) }
        )
    }

    private var endMinuteBinding: Binding<Int> {
        Binding(
            get: { controller.config.quietEndMinute },
            set: { controller.config.quietEndMinute = FocusModeConfig.clampedMinute($0) }
        )
    }

    private var weekendsBinding: Binding<Bool> {
        Binding(
            get: { controller.config.quietWeekendsAllDay },
            set: { controller.config.quietWeekendsAllDay = $0 }
        )
    }

    private var vipBinding: Binding<Bool> {
        Binding(
            get: { controller.config.allowVipBreakthrough },
            set: { controller.config.allowVipBreakthrough = $0 }
        )
    }

    private var otpBinding: Binding<Bool> {
        Binding(
            get: { controller.config.allowOtpBreakthrough },
            set: { controller.config.allowOtpBreakthrough = $0 }
        )
    }

    private var hideUnreadBadgesBinding: Binding<Bool> {
        Binding(
            get: { controller.config.hideUnreadBadgesInFocus },
            set: { controller.config.hideUnreadBadgesInFocus = $0 }
        )
    }

    package var body: some View {
        if useSettingsRows {
            settingsBody
        } else {
            compactPopoverBody
        }
    }

    @ViewBuilder
    private var settingsBody: some View {
        SettingsToggleRow(label: l("focus.quiet.enable"), isOn: quietHoursBinding)

        if controller.config.quietHoursEnabled {
            SettingsRowDivider()
            SettingsControlRow(label: "\(l("focus.quiet.start")) / \(l("focus.quiet.end"))", controlHasLabel: true) {
                HStack(spacing: PlumeMetrics.space2) {
                    FocusQuietTimePicker(title: l("focus.quiet.start"), minute: startMinuteBinding, width: 88)
                    Text("–")
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkTertiary)
                    FocusQuietTimePicker(title: l("focus.quiet.end"), minute: endMinuteBinding, width: 88)
                }
            }
        }

        SettingsRowDivider()

        SettingsToggleRow(label: l("focus.quiet.weekends"), isOn: weekendsBinding)

        SettingsRowDivider()

        HStack(spacing: PlumeMetrics.space2) {
            let title = l("focus.breakthrough.vip")
            Image(systemName: "crown.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.accentStar)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(title)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .accessibilityHidden(true)
            Spacer(minLength: PlumeMetrics.space2)
            Toggle("", isOn: vipBinding)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .accessibilityLabel(Text(verbatim: title))
        }

        SettingsRowDivider()

        HStack(spacing: PlumeMetrics.space2) {
            let title = l("focus.breakthrough.otp")
            Image(systemName: "key.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.accentOtp)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(title)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .accessibilityHidden(true)
            Spacer(minLength: PlumeMetrics.space2)
            Toggle("", isOn: otpBinding)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .accessibilityLabel(Text(verbatim: title))
        }

        SettingsRowDivider()

        HStack(spacing: PlumeMetrics.space2) {
            let title = l("focus.badges.hide_unread")
            Image(systemName: "app.badge.checkmark")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.accentPrimary)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(title)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .accessibilityHidden(true)
            Spacer(minLength: PlumeMetrics.space2)
            Toggle("", isOn: hideUnreadBadgesBinding)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .accessibilityLabel(Text(verbatim: title))
        }
    }

    private var cardFill: Color {
        palette.isDark ? palette.surfaceSubtle : palette.surfaceCard
    }

    private var cardBorder: Color {
        palette.isDark ? palette.borderSubtle : palette.borderStrong
    }

    @ViewBuilder
    private var compactPopoverBody: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            Text(l("focus.quiet.section"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            VStack(spacing: PlumeMetrics.space2) {
                compactToggleRow(
                    icon: "moon.zzz",
                    iconColor: palette.accentPrimary,
                    title: l("focus.quiet.enable"),
                    isOn: quietHoursBinding
                )

                if controller.config.quietHoursEnabled {
                    HStack(spacing: PlumeMetrics.space2) {
                        Text(l("focus.quiet.window_label"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: PlumeMetrics.space2)
                        FocusQuietTimePicker(title: l("focus.quiet.start"), minute: startMinuteBinding, width: 84)
                        Text("–")
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                        FocusQuietTimePicker(title: l("focus.quiet.end"), minute: endMinuteBinding, width: 84)
                    }
                    .padding(.leading, 22)
                }

                Divider()
                    .opacity(0.55)

                compactToggleRow(
                    icon: "calendar",
                    iconColor: palette.inkSecondary,
                    title: l("focus.quiet.weekends"),
                    isOn: weekendsBinding
                )
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, PlumeMetrics.space2 + 2)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .fill(cardFill)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .strokeBorder(cardBorder, lineWidth: 1)
            )

            Text(l("focus.breakthrough.section"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)
                .padding(.top, 2)

            VStack(spacing: PlumeMetrics.space2) {
                compactToggleRow(
                    icon: "crown.fill",
                    iconColor: palette.accentStar,
                    title: l("focus.breakthrough.vip"),
                    isOn: vipBinding
                )

                Divider()
                    .opacity(0.55)

                compactToggleRow(
                    icon: "key.fill",
                    iconColor: palette.accentOtp,
                    title: l("focus.breakthrough.otp"),
                    isOn: otpBinding
                )

                Divider()
                    .opacity(0.55)

                compactToggleRow(
                    icon: "app.badge.checkmark",
                    iconColor: palette.accentPrimary,
                    title: l("focus.badges.hide_unread"),
                    isOn: hideUnreadBadgesBinding
                )
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, PlumeMetrics.space2 + 2)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .fill(cardFill)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .strokeBorder(cardBorder, lineWidth: 1)
            )
        }
    }

    private func compactToggleRow(
        icon: String,
        iconColor: Color,
        title: String,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(iconColor)
                .frame(width: 14)
                .accessibilityHidden(true)
            Text(title)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .accessibilityHidden(true)
            Spacer(minLength: PlumeMetrics.space2)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .accessibilityLabel(Text(verbatim: title))
        }
    }
}

/// Plume Atelier Focus Mode popover showing active timer, quick-start presets,
/// Quiet Hours & break-through settings, and a clickable held-notifications digest.
package struct FocusModePopoverView: View {
    @Bindable package var controller: FocusModeController
    @Bindable package var store: AppStore
    package let localeCode: String
    package let onOpenMessage: (String) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State var showAiPolicyStudio: Bool = false
    @State var showAiQuickDrawer: Bool = false
    @State var aiStudioInitialTab: FocusPolicyAiStudioTab = .architect
    @State var aiActiveBlueprint: FocusAiPolicyBlueprint? = nil
    @State var aiUndoSnapshot: FocusConfigSnapshot? = nil


    package init(
        controller: FocusModeController,
        store: AppStore,
        localeCode: String,
        onOpenMessage: @escaping (String) -> Void
    ) {
        self.controller = controller
        self.store = store
        self.localeCode = localeCode
        self.onOpenMessage = onOpenMessage
    }
    private func l(_ key: String) -> String {
        FocusModeL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ arg: Int64) -> String {
        FocusModeL10n.format(key, localeCode: localeCode, arg)
    }

    private var activeReason: FocusActiveReason? {
        _ = controller.clockTick
        return controller.activeReason()
    }

    private var isFocusActive: Bool {
        activeReason != nil
    }

    private var statusTitle: String {
        controller.remainingSummary(localeCode: localeCode) ?? l("focus.status.off")
    }

    private var statusSubtitle: String {
        isFocusActive ? l("focus.subtitle.active") : l("focus.subtitle.off")
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3 + 2) {
            statusHeader
            Divider()
                .opacity(0.6)
            presetsSection
            aiPolicyArchitectEntryStrip
            FocusQuietScheduleControls(
                controller: controller,
                localeCode: localeCode,
                useSettingsRows: false
            )
            heldDigestSection
        }
        .padding(PlumeMetrics.space4)
        .frame(width: 368)
        .background(palette.surfaceFloating)
        .sheet(isPresented: $showAiPolicyStudio) {
            aiPolicyStudioSheet
        }
    }

    // MARK: - Sections

    private var statusHeader: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                Circle()
                    .fill(isFocusActive ? palette.accentPrimarySoft : palette.surfaceSubtle)
                    .frame(width: 34, height: 34)
                Image(systemName: isFocusActive ? "moon.fill" : "moon")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isFocusActive ? palette.accentPrimary : palette.inkSecondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(statusTitle)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(isFocusActive ? palette.accentPrimary : palette.inkPrimary)
                    .lineLimit(1)
                Text(statusSubtitle)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if controller.activeSession != nil {
                Button(l("focus.action.end")) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        controller.endSession()
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
    }

    private var presetsSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
            Text(l("focus.presets.header"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: PlumeMetrics.space2),
                    GridItem(.flexible(), spacing: PlumeMetrics.space2)
                ],
                spacing: PlumeMetrics.space2
            ) {
                ForEach(FocusSessionPreset.allCases) { preset in
                    let isSelected = controller.activeSession?.preset == preset
                        && controller.activeSession?.isActive() == true
                    FocusPresetPillButton(
                        title: preset.localizedTitle(localeCode: localeCode),
                        isSelected: isSelected
                    ) {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            if isSelected {
                                controller.endSession()
                            } else {
                                controller.startSession(preset)
                            }
                        }
                    }
                }
            }
        }
    }

    private var heldDigestSection: some View {
        FocusHeldTriageSectionView(
            controller: controller,
            store: store,
            localeCode: localeCode,
            onOpenMessage: onOpenMessage
        )
    }
}

private struct FocusPresetPillButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "timer")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                Text(title)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkPrimary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, PlumeMetrics.space2)
            .padding(.vertical, 6)
            .background(
                shape.fill(
                    isSelected
                        ? palette.accentPrimarySoft
                        : (isHovered
                            ? palette.surfaceHover
                            : (palette.isDark ? palette.surfaceSubtle : palette.surfaceCard))
                )
            )
            .overlay(
                shape.strokeBorder(
                    isSelected
                        ? palette.accentPrimary.opacity(0.65)
                        : (palette.isDark ? palette.borderSubtle : palette.borderStrong),
                    lineWidth: isSelected ? 1.2 : 1
                )
            )
            .contentShape(shape)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .onHover { isHovered = $0 }
    }
}
