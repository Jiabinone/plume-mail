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
            HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("app_lock.settings.enable"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("app_lock.settings.enable_hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                Spacer(minLength: PlumeMetrics.space3)
                Toggle("", isOn: enabledBinding)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }

            SettingsRowDivider()

            SettingsControlRow(label: l("app_lock.settings.timeout")) {
                Picker("", selection: timeoutBinding) {
                    ForEach(AppLockTimeout.allCases) { option in
                        Text(option.localizedTitle(localeCode: localeCode))
                            .tag(option)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: 160, alignment: .trailing)
                .disabled(!store.appLockConfig.isEnabled)
            }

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
