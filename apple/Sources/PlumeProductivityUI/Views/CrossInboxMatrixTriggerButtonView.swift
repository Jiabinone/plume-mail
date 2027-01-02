import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Compact Atelier pill button placed inside Ask My Inbox to launch the
/// Cross-Inbox AI Bilingual Comparison Matrix & Multi-Thread Research Studio.
package struct CrossInboxMatrixTriggerButtonView: View {
    @Bindable package var store: AppStore
    package let onOpenCompose: () -> Void
    package let onOpenEmail: (String) -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showStudio: Bool = false

    package init(
        store: AppStore,
        onOpenCompose: @escaping () -> Void,
        onOpenEmail: @escaping (String) -> Void
    ) {
        self.store = store
        self.onOpenCompose = onOpenCompose
        self.onOpenEmail = onOpenEmail
    }

    private var localeCode: String { store.effectiveLocaleCode }

    package var body: some View {
        Button {
            showStudio = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "tablecells")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(CrossInboxMatrixL10n.string("cross_matrix.trigger.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(showStudio ? palette.accentAi : palette.inkPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                Capsule().fill(showStudio ? palette.accentAiSoft : palette.surfaceCard)
            )
            .overlay(
                Capsule().strokeBorder(
                    showStudio
                        ? palette.accentAi.opacity(palette.isDark ? 0.44 : 0.28)
                        : palette.accentAi.opacity(palette.isDark ? 0.30 : 0.20),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(CrossInboxMatrixL10n.string("cross_matrix.trigger.help", localeCode: localeCode))
        .accessibilityLabel(CrossInboxMatrixL10n.string("cross_matrix.trigger.a11y", localeCode: localeCode))
        .accessibilityIdentifier("ask_inbox.cross_matrix.trigger")
        .sheet(isPresented: $showStudio) {
            CrossInboxMatrixStudioSheetView(
                store: store,
                onOpenCompose: onOpenCompose,
                onOpenEmail: onOpenEmail
            )
            .plumeThemeScope()
        }
    }
}
