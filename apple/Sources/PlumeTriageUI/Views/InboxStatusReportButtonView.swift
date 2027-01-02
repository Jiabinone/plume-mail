import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Compact 24x22 capsule toolbar trigger opening the AI Bilingual Weekly Status Report
/// & Executive Memo Compiler Studio.
package struct InboxStatusReportButtonView: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.openWindow) private var openWindow
    @State private var showStudio: Bool = false

    package init(store: AppStore) {
        self.store = store
    }

    private var localeCode: String { store.effectiveLocaleCode }

    private var helpText: String {
        InboxStatusReportL10n.string("status_report.toolbar.help", localeCode: localeCode)
    }

    private var accessibilityText: String {
        InboxStatusReportL10n.string("status_report.toolbar.accessibility", localeCode: localeCode)
    }

    package var body: some View {
        Button {
            showStudio = true
        } label: {
            Image(systemName: "doc.richtext")
                .font(.system(size: 11, weight: showStudio ? .semibold : .medium))
                .foregroundStyle(showStudio ? palette.accentPrimary : palette.inkSecondary)
                .frame(width: 24, height: 22)
                .background(
                    Capsule().fill(showStudio ? palette.accentPrimarySoft : palette.surfaceSubtle)
                )
                .overlay(
                    Capsule().strokeBorder(
                        showStudio
                            ? palette.accentPrimary.opacity(palette.isDark ? 0.38 : 0.26)
                            : (palette.increasedContrast ? palette.borderStrong : palette.borderSubtle),
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .help(helpText)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("list.toolbar.statusReport")
        .sheet(isPresented: $showStudio) {
            InboxStatusReportStudioSheetView(
                store: store,
                onOpenCompose: { openWindow(id: "compose") }
            )
            .plumeThemeScope()
        }
    }
}
