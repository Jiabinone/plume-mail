#if canImport(AppKit)
import AppKit
#endif
import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

/// Atelier settings card for configuring native Touch ID / biometric App Lock and privacy veil options.
package struct AppLockSettingsCardView: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var localeCode: String {
        store.effectiveLocaleCode
    }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    private func l(_ key: String) -> String {
        AppLockL10n.string(key, localeCode: localeCode)
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { store.appLockConfig.isEnabled },
            set: { newValue in
                var updated = store.appLockConfig
                updated.isEnabled = newValue
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    store.appLockConfig = updated
                }
            }
        )
    }

    private var timeoutBinding: Binding<AppLockTimeout> {
        Binding(
            get: { store.appLockConfig.timeout },
            set: { newValue in
                var updated = store.appLockConfig
                updated.timeout = newValue
                store.appLockConfig = updated
            }
        )
    }

    private var lockOnSleepBinding: Binding<Bool> {
        Binding(
            get: { store.appLockConfig.lockOnSleep },
            set: { newValue in
                var updated = store.appLockConfig
                updated.lockOnSleep = newValue
                store.appLockConfig = updated
            }
        )
    }

    private var blurInactiveBinding: Binding<Bool> {
        Binding(
            get: { store.appLockConfig.blurWhenInactive },
            set: { newValue in
                var updated = store.appLockConfig
                updated.blurWhenInactive = newValue
                store.appLockConfig = updated
            }
        )
    }

    private var biometry: AppLockBiometryKind {
        store.appLockBiometryKind
    }

    private var biometryColors: (Color, Color) {
        switch biometry {
        case .touchID, .opticID, .faceID:
            (palette.accentSuccess, palette.accentSuccessSoft)
        case .passcodeOnly:
            (palette.accentPrimary, palette.accentPrimarySoft)
        case .unavailable:
            (palette.accentWarning, palette.accentWarningSoft)
        }
    }

    package var body: some View {
        SettingsSectionCard(
            title: l("app_lock.settings.section_title"),
            footer: l("app_lock.settings.section_footer"),
            headerAccessory: {
                biometryBadge
            }
        ) {
            AppLockSettingsControls(
                localeCode: localeCode,
                isEnabled: enabledBinding,
                timeout: timeoutBinding
            )

            SettingsRowDivider()

            SettingsToggleRow(label: l("app_lock.settings.lock_on_sleep"), isOn: lockOnSleepBinding)
                .disabled(!store.appLockConfig.isEnabled)

            SettingsRowDivider()

            SettingsToggleRow(label: l("app_lock.settings.blur_inactive"), isOn: blurInactiveBinding)
                .disabled(!store.appLockConfig.isEnabled)

            SettingsRowDivider()

            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        store.lockAppNow(reason: .manual)
                    }
                    bringMainWindowForwardForPreview()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text(l("app_lock.settings.lock_now"))
                        PlumeKeycapBadge(text: "⌃⌘L")
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(store.isAppLockDemoActive || !store.appLockConfig.isEnabled || store.isAppLocked)

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        store.enterLockPreview()
                    }
                    bringMainWindowForwardForPreview()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "eye")
                            .font(.system(size: 11, weight: .semibold))
                        Text(l("app_lock.settings.preview"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Spacer(minLength: 0)
            }

            if store.isAppLockDemoActive {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 11, weight: .medium))
                    Text(l("app_lock.settings.demo_notice"))
                        .plumeFont(PlumeTypography.caption)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(palette.inkTertiary)
            }
        }
        .onAppear {
            store.refreshAppLockBiometryAvailability()
        }
    }

    private var biometryBadge: some View {
        let (fg, bg) = biometryColors
        return HStack(spacing: 4) {
            Image(systemName: biometry.systemImage)
                .font(.system(size: 10, weight: .semibold))
            Text(biometry.badgeTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(bg))
    }

    private func bringMainWindowForwardForPreview() {
        #if canImport(AppKit)
        guard !NSApp.windows.isEmpty else { return }
        if let mainWindow = NSApp.windows.first(where: { window in
            let rawId = window.identifier?.rawValue ?? ""
            return rawId == "main" || rawId.hasPrefix("main-")
        }) {
            mainWindow.makeKeyAndOrderFront(nil)
        }
        #endif
    }
}

package struct AppLockSettingsControls: View {
    package let localeCode: String
    @Binding var isEnabled: Bool
    @Binding var timeout: AppLockTimeout

    @Environment(\.plumePalette) private var palette

    package init(localeCode: String, isEnabled: Binding<Bool>, timeout: Binding<AppLockTimeout>) {
        self.localeCode = localeCode
        self._isEnabled = isEnabled
        self._timeout = timeout
    }

    package var enableTitle: String {
        AppLockL10n.string("app_lock.settings.enable", localeCode: localeCode)
    }

    package var enableHint: String {
        AppLockL10n.string("app_lock.settings.enable_hint", localeCode: localeCode)
    }

    package var timeoutTitle: String {
        AppLockL10n.string("app_lock.settings.timeout", localeCode: localeCode)
    }

    package var body: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(enableTitle)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                Text(enableHint)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            // 隐藏独立文本，把名称和说明交给原生开关朗读。
            .accessibilityHidden(true)
            Spacer(minLength: PlumeMetrics.space3)
            Toggle("", isOn: $isEnabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .accessibilityLabel(Text(verbatim: enableTitle))
                .accessibilityHint(Text(verbatim: enableHint))
        }

        SettingsRowDivider()

        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            Text(timeoutTitle)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            Spacer(minLength: PlumeMetrics.space3)
            Picker("", selection: $timeout) {
                ForEach(AppLockTimeout.allCases) { option in
                    Text(option.localizedTitle(localeCode: localeCode))
                        .tag(option)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: 160, alignment: .trailing)
            .accessibilityLabel(Text(verbatim: timeoutTitle))
            .disabled(!isEnabled)
        }
    }
}
