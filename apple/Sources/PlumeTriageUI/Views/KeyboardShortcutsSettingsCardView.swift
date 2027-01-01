import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

/// Compact Atelier settings card inside Settings → General summarizing the active
/// keymap preset, customized binding count, conflict health, and Studio launch trigger.
package struct KeyboardShortcutsSettingsCardView: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @State private var shortcutStore = KeyboardShortcutStore.shared
    @State private var showStudioSheet: Bool = false

    private var locale: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    private func l(_ key: String) -> String {
        KeyboardShortcutL10n.string(key, localeCode: locale)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = KeyboardShortcutL10n.resolvedLocaleCode(from: locale)
        let template = KeyboardShortcutL10n.string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }

    private var statusPills: [(text: String, fg: Color, bg: Color)] {
        var pills: [(String, Color, Color)] = []

        pills.append((
            shortcutStore.activePreset.localizedTitle(localeCode: locale),
            palette.accentPrimary,
            palette.accentPrimarySoft
        ))

        let customized = shortcutStore.customizedCount
        if customized > 0 {
            pills.append((
                lf("shortcuts.card.pill_customized", Int64(customized)),
                palette.inkPrimary,
                palette.surfaceSubtle
            ))
        } else {
            pills.append((
                l("shortcuts.card.pill_default"),
                palette.inkSecondary,
                palette.surfaceSubtle
            ))
        }

        let conflictCount = shortcutStore.conflicts.count
        if conflictCount > 0 {
            pills.append((
                lf("shortcuts.card.pill_conflicts", Int64(conflictCount)),
                palette.accentDanger,
                palette.accentDangerSoft
            ))
        } else {
            pills.append((
                l("shortcuts.card.pill_no_conflicts"),
                palette.accentSuccess,
                palette.accentSuccessSoft
            ))
        }

        if isDemoActive {
            pills.append((l("shortcuts.card.pill_demo"), palette.accentAi, palette.accentAiSoft))
        }

        return pills
    }

    package var body: some View {
        SettingsSectionCard(
            title: l("shortcuts.card.section"),
            footer: l("shortcuts.card.footer")
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(palette.accentPrimarySoft)
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
                    Image(systemName: "keyboard")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(l("shortcuts.card.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("shortcuts.card.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button(l("shortcuts.card.configure")) {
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
            shortcutStore.configureDemoModeIfNeeded(isDemo: isDemoActive)
        }
        .sheet(isPresented: $showStudioSheet) {
            KeyboardShortcutsStudioSheetView(store: store, shortcutStore: shortcutStore)
        }
    }
}
