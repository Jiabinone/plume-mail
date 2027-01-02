import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Compact 24x22 toolbar trigger button that opens the AI Cross-Language Topic Clusters
/// & Bilingual Storyboard Studio sheet.
package struct InboxTopicClustersButtonView: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.openWindow) private var openWindow
    @State private var showStudio: Bool = false

    package init(store: AppStore) {
        self.store = store
    }

    private var localeCode: String { store.effectiveLocaleCode }

    private var helpText: String {
        InboxTopicClustersL10n.string("clusters.toolbar.help", localeCode: localeCode)
    }

    private var accessibilityText: String {
        InboxTopicClustersL10n.string("clusters.toolbar.accessibility", localeCode: localeCode)
    }

    package var body: some View {
        Button {
            showStudio = true
        } label: {
            Image(systemName: "rectangle.3.group")
                .font(.system(size: 11, weight: showStudio ? .semibold : .medium))
                .foregroundStyle(showStudio ? palette.accentAi : palette.inkSecondary)
                .frame(width: 24, height: 22)
                .background(
                    Capsule().fill(showStudio ? palette.accentAiSoft : palette.surfaceSubtle)
                )
                .overlay(
                    Capsule().strokeBorder(
                        showStudio
                            ? palette.accentAi.opacity(palette.isDark ? 0.38 : 0.26)
                            : (palette.increasedContrast ? palette.borderStrong : palette.borderSubtle),
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .help(helpText)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("list.toolbar.topicClusters")
        .sheet(isPresented: $showStudio) {
            InboxTopicClustersStudioSheetView(
                store: store,
                onOpenCompose: { openWindow(id: "compose") }
            )
            .plumeThemeScope()
        }
    }
}
