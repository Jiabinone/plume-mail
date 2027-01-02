import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// Compact Plume Atelier summary card embedded in `PrivacySettingsTab` surfacing
/// Cloud-Translation Data-Boundary health score, risk pills, and Studio sheet entry.
package struct PrivacyTranslationGuardCardView: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showStudioSheet: Bool = false
    @State private var resolvedDemoTargets: Set<String> = []

    package init(store: AppStore) {
        self.store = store
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var snapshot: PrivacyTranslationGuardSnapshot {
        PrivacyTranslationGuardEngine.scan(
            aiConfig: store.settings.ai,
            autoTranslateForeign: store.autoTranslateForeignEmails,
            preferredEngine: store.preferredTranslationEngine,
            composeTranslateLocalOnly: store.composeTranslateLocalOnly,
            senderPreferences: store.senderPreferences,
            trustedSenders: store.trustedSenders,
            messages: store.messages,
            isDemo: isDemoActive,
            localeCode: localeCode,
            resolvedTargets: resolvedDemoTargets
        )
    }

    private func l(_ key: String) -> String {
        PrivacyTranslationGuardL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        PrivacyTranslationGuardL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private var tierColors: (fg: Color, bg: Color) {
        switch snapshot.tier {
        case .strong:
            return (palette.accentSuccess, palette.accentSuccessSoft)
        case .moderate:
            return (palette.accentWarning, palette.accentWarningSoft)
        case .attention:
            return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    package var body: some View {
        let current = snapshot
        SettingsSectionCard(
            title: l("ptg.card.section_title"),
            footer: l("ptg.card.section_footer"),
            headerAccessory: {
                HStack(spacing: 6) {
                    if current.usingDemoSamples {
                        statusPill(
                            l("ptg.card.demo_badge"),
                            icon: "sparkles",
                            fg: palette.accentAi,
                            bg: palette.accentAiSoft
                        )
                    }
                    let colors = tierColors
                    statusPill(
                        lf("ptg.card.score_badge", Int64(current.score), current.tier.localizedTitle(localeCode: localeCode)),
                        icon: current.tier == .strong ? "checkmark.shield.fill" : "exclamationmark.shield.fill",
                        fg: colors.fg,
                        bg: colors.bg
                    )
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                    ZStack {
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                            .fill(tierColors.bg)
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                            .strokeBorder(tierColors.fg.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1)
                        Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(tierColors.fg)
                    }
                    .frame(width: 34, height: 34)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("ptg.card.title"))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                        Text(
                            current.findings.isEmpty
                                ? l("ptg.card.subtitle_clean")
                                : lf("ptg.card.subtitle_risks", Int64(current.findings.count))
                        )
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            showStudioSheet = true
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 11, weight: .semibold))
                            Text(l("ptg.card.open_studio"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                }

                HStack(spacing: 6) {
                    let cloudRiskCount = current.confidentialCloudRiskCount
                    statusPill(
                        lf("ptg.card.pill.confidential_cloud", Int64(cloudRiskCount)),
                        icon: "lock.icloud.fill",
                        fg: cloudRiskCount > 0 ? palette.accentDanger : palette.accentSuccess,
                        bg: cloudRiskCount > 0 ? palette.accentDangerSoft : palette.accentSuccessSoft
                    )

                    statusPill(
                        lf("ptg.card.pill.tracker_whitelist", Int64(current.riskyTrustedSenderCount)),
                        icon: "eye.slash.fill",
                        fg: current.riskyTrustedSenderCount > 0 ? palette.accentWarning : palette.accentSuccess,
                        bg: current.riskyTrustedSenderCount > 0 ? palette.accentWarningSoft : palette.accentSuccessSoft
                    )

                    statusPill(
                        l(current.composeTranslateLocalOnly ? "ptg.card.pill.compose_local_on" : "ptg.card.pill.compose_local_off"),
                        icon: current.composeTranslateLocalOnly ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                        fg: current.composeTranslateLocalOnly ? palette.accentSuccess : palette.accentWarning,
                        bg: current.composeTranslateLocalOnly ? palette.accentSuccessSoft : palette.accentWarningSoft
                    )
                }
            }
        }
        .sheet(isPresented: $showStudioSheet) {
            PrivacyTranslationGuardStudioSheetView(
                store: store,
                resolvedDemoTargets: $resolvedDemoTargets
            )
        }
    }

    private func statusPill(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(bg))
        .fixedSize(horizontal: true, vertical: false)
    }
}
