import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

/// Compact Atelier settings card inside Settings → General summarizing outbound
/// webhook channels, active rule count, and recent delivery telemetry.
package struct WebhookNotifierSettingsCardView: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @State private var webhookStore = WebhookNotifierStore.shared
    @State private var showStudioSheet: Bool = false

    private var locale: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    private func l(_ key: String) -> String {
        WebhookNotifierL10n.string(key, localeCode: locale)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = WebhookNotifierL10n.resolvedLocaleCode(from: locale)
        let template = WebhookNotifierL10n.string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }

    private var enabledRules: [WebhookRule] {
        webhookStore.rules.filter(\.enabled)
    }

    private var statusPills: [(text: String, fg: Color, bg: Color)] {
        var pills: [(String, Color, Color)] = []

        if enabledRules.isEmpty {
            pills.append((l("webhook.card.pill_disabled"), palette.inkSecondary, palette.surfaceSubtle))
        } else {
            pills.append((
                lf("webhook.card.pill_enabled", Int64(enabledRules.count)),
                palette.accentPrimary,
                palette.accentPrimarySoft
            ))
        }

        if isDemoActive {
            pills.append((l("webhook.card.pill_demo"), palette.accentAi, palette.accentAiSoft))
        }

        if let latest = webhookStore.logs.first {
            if !latest.success {
                pills.append((l("webhook.card.pill_last_err"), palette.accentWarning, palette.accentWarningSoft))
            } else if latest.isSimulated {
                pills.append((
                    lf("webhook.card.pill_last_sim", Int64(latest.latencyMs)),
                    palette.accentSuccess,
                    palette.accentSuccessSoft
                ))
            } else {
                pills.append((
                    lf("webhook.card.pill_last_ok", Int64(latest.statusCode ?? 200), Int64(latest.latencyMs)),
                    palette.accentSuccess,
                    palette.accentSuccessSoft
                ))
            }
        } else {
            pills.append((l("webhook.card.pill_ready"), palette.inkSecondary, palette.surfaceSubtle))
        }

        return pills
    }

    package var body: some View {
        SettingsSectionCard(
            title: l("webhook.card.section"),
            footer: l("webhook.card.footer")
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(palette.accentPrimarySoft)
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(l("webhook.card.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("webhook.card.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button(l("webhook.card.configure")) {
                    showStudioSheet = true
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .padding(.vertical, 2)

            SettingsRowDivider()

            HStack(spacing: 6) {
                ForEach(Array(statusPills.enumerated()), id: \.offset) { _, pill in
                    Text(pill.text)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(pill.fg)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Capsule(style: .continuous).fill(pill.bg))
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(pill.fg.opacity(palette.isDark ? 0.28 : 0.18), lineWidth: 1)
                        )
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
        .task(id: isDemoActive) {
            webhookStore.configureDemoModeIfNeeded(isDemo: isDemoActive)
        }
        .sheet(isPresented: $showStudioSheet) {
            WebhookNotifierStudioSheetView(store: store, webhookStore: webhookStore)
        }
    }
}
