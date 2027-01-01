import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

/// Full-window frosted Atelier privacy shield presented while Plume Mail is locked or in preview mode.
struct AppLockOverlayView: View {
    @Bindable var store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var localeCode: String {
        store.effectiveLocaleCode
    }

    private var reason: AppLockReason {
        store.appLockReason ?? .manual
    }

    private var isPreview: Bool {
        reason.isPreview
    }

    private var biometry: AppLockBiometryKind {
        store.appLockBiometryKind
    }

    var body: some View {
        ZStack {
            backdropLayer
                .ignoresSafeArea()

            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusLg,
                padding: EdgeInsets(
                    top: PlumeMetrics.space6 + 4,
                    leading: PlumeMetrics.space8,
                    bottom: PlumeMetrics.space6 + 4,
                    trailing: PlumeMetrics.space8
                ),
                elevation: .floating
            ) {
                VStack(spacing: PlumeMetrics.space4) {
                    emblemBadge

                    VStack(spacing: PlumeMetrics.space2) {
                        Text(AppLockL10n.string("app_lock.overlay.title", localeCode: localeCode))
                            .plumeFont(PlumeTypography.windowTitle)
                            .foregroundStyle(palette.inkPrimary)
                            .multilineTextAlignment(.center)

                        reasonBadge

                        Text(
                            AppLockL10n.string(
                                isPreview ? "app_lock.overlay.preview_hint" : "app_lock.overlay.subtitle",
                                localeCode: localeCode
                            )
                        )
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    if let errorMessage = store.appLockErrorMessage {
                        errorBanner(errorMessage)
                    }

                    actionButtons
                }
                .frame(maxWidth: 340)
            }
            .frame(maxWidth: 404)
            .padding(PlumeMetrics.space6)
        }
        .contentShape(Rectangle())
        .onExitCommand {
            if isPreview {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    store.exitLockPreview()
                }
            }
        }
        .accessibilityAddTraits(.isModal)
    }

    @ViewBuilder
    private var backdropLayer: some View {
        if reduceTransparency {
            palette.canvasDetail
        } else {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                palette.canvasDetail.opacity(palette.isDark ? 0.66 : 0.76)
            }
        }
    }

    private var emblemBadge: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd + 4)
        return ZStack {
            shape
                .fill(palette.accentPrimarySoft)
                .frame(width: 56, height: 56)
            shape
                .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                .frame(width: 56, height: 56)
            Image(systemName: biometry == .touchID ? "touchid" : "lock.shield.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
        }
        .accessibilityHidden(true)
    }

    private var reasonBadge: some View {
        let tint: Color = isPreview ? palette.accentWarning : palette.inkSecondary
        let bg: Color = isPreview ? palette.accentWarningSoft : palette.surfaceSubtle
        return HStack(spacing: 5) {
            Image(systemName: reason.systemImage)
                .font(.system(size: 10.5, weight: .semibold))
            Text(reason.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Capsule().fill(bg))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11.5, weight: .semibold))
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(palette.accentDanger)
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.accentDangerSoft)
        )
    }

    private var actionButtons: some View {
        VStack(spacing: PlumeMetrics.space2) {
            Button {
                if isPreview {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        store.exitLockPreview()
                    }
                } else {
                    Task { await store.unlockApp() }
                }
            } label: {
                HStack(spacing: 6) {
                    if store.isAppAuthenticating {
                        ProgressView()
                            .controlSize(.small)
                        Text(AppLockL10n.string("app_lock.overlay.authenticating", localeCode: localeCode))
                    } else {
                        Image(systemName: biometry.systemImage)
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(biometry.unlockButtonTitle(localeCode: localeCode))
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary))
            .keyboardShortcut(.defaultAction)
            .disabled(store.isAppAuthenticating)

            if isPreview {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        store.exitLockPreview()
                    }
                } label: {
                    Text(AppLockL10n.string("app_lock.overlay.exit_preview", localeCode: localeCode))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
            }
        }
        .padding(.top, PlumeMetrics.space1)
    }
}

/// Lighter non-blocking privacy veil displayed when `blurWhenInactive` is enabled and the app loses focus.
struct AppLockInactiveVeilView: View {
    let localeCode: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            Group {
                if reduceTransparency {
                    palette.canvasDetail.opacity(0.95)
                } else {
                    Rectangle().fill(.thinMaterial)
                }
            }
            .ignoresSafeArea()

            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(
                    top: PlumeMetrics.space3,
                    leading: PlumeMetrics.space4,
                    bottom: PlumeMetrics.space3,
                    trailing: PlumeMetrics.space4
                ),
                elevation: .floating
            ) {
                HStack(spacing: PlumeMetrics.space2 + 2) {
                    Image(systemName: "eye.slash.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppLockL10n.string("app_lock.veil.label", localeCode: localeCode))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                        Text(AppLockL10n.string("app_lock.veil.hint", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                }
            }
            .padding(PlumeMetrics.space5)
        }
        .allowsHitTesting(false)
    }
}

/// Attaches App Lock lifecycle monitoring, lock overlay, and inactive blur veil to the main window.
package struct AppLockOverlayModifier: ViewModifier {
    @Bindable package var store: AppStore

    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package func body(content: Content) -> some View {
        content
            .overlay {
                if store.isAppLocked {
                    AppLockOverlayView(store: store)
                        .transition(PlumeMotion.scaleRevealTransition(anchor: .center, reduceMotion: reduceMotion))
                        .zIndex(1000)
                } else if store.isAppInactiveBlurActive {
                    AppLockInactiveVeilView(localeCode: store.effectiveLocaleCode)
                        .transition(.opacity)
                        .zIndex(999)
                }
            }
            .animation(
                PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion),
                value: store.isAppLocked
            )
            .animation(
                PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion),
                value: store.isAppInactiveBlurActive
            )
            .onAppear {
                store.startAppLockMonitoring()
            }
            .onDisappear {
                store.stopAppLockMonitoring()
            }
            .onChange(of: store.isDemoMode) { _, isDemo in
                store.handleAppLockDemoModeTransition(isDemo: isDemo)
            }
            .onChange(of: store.launchDemoMode) { _, isDemo in
                store.handleAppLockDemoModeTransition(isDemo: isDemo)
            }
    }
}

/// Shields secondary windows (Compose / Settings) when a real lock or inactive veil is active.
package struct AppLockSecondaryWindowModifier: ViewModifier {
    @Bindable package var store: AppStore

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shouldShieldSecondary: Bool {
        store.isAppLocked && !store.isAppLockPreviewing
    }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package func body(content: Content) -> some View {
        content
            .overlay {
                if shouldShieldSecondary {
                    AppLockOverlayView(store: store)
                        .transition(PlumeMotion.scaleRevealTransition(anchor: .center, reduceMotion: reduceMotion))
                        .zIndex(1000)
                } else if store.isAppInactiveBlurActive {
                    AppLockInactiveVeilView(localeCode: store.effectiveLocaleCode)
                        .transition(.opacity)
                        .zIndex(999)
                }
            }
            .animation(
                PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion),
                value: shouldShieldSecondary
            )
    }
}
