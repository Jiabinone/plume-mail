import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact inline-capsule trigger that opens the Reader Translation Fidelity QA,
/// Blind Back-Translation & Omission/Drift Auditor Studio for the active email.
package struct TranslationFidelityQaTriggerView: View {
    package let store: AppStore
    package let detail: MessageDetail

    @Environment(\.plumePalette) private var palette
    @State private var showStudio: Bool = false

    package init(store: AppStore, detail: MessageDetail) {
        self.store = store
        self.detail = detail
    }

    private var localeCode: String { store.effectiveLocaleCode }

    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var localSummary: TranslationQaLocalCheckSummary {
        let active = (store.activeTranslation?.messageId == detail.summary.id)
            ? store.activeTranslation
            : nil
        return TranslationFidelityQaEngine.quickPreAudit(
            detail: detail,
            activeTranslation: active,
            glossaryTerms: TranslationGlossaryStore.shared.entries
        )
    }

    private var hasRiskIndicator: Bool {
        isDemoActive || localSummary.hasAnyRisk
    }

    private var indicatorColor: Color {
        if !localSummary.negationRiskParagraphs.isEmpty || !localSummary.missingNumbers.isEmpty {
            return palette.accentDanger
        }
        return palette.accentWarning
    }

    private var helpText: String {
        TranslationFidelityQaL10n.string(
            hasRiskIndicator ? "qa.trigger.help_alert" : "qa.trigger.help",
            localeCode: localeCode
        )
    }

    package var body: some View {
        ZStack(alignment: .topTrailing) {
            PlumeIconButton(
                systemImage: "checkmark.shield",
                isActive: showStudio,
                activeTint: palette.accentPrimary,
                size: 22,
                iconSize: 11.5,
                helpText: helpText,
                accessibilityLabelText: helpText
            ) {
                showStudio = true
            }

            if hasRiskIndicator {
                Circle()
                    .fill(indicatorColor)
                    .frame(width: 5.5, height: 5.5)
                    .offset(x: -1.5, y: 2)
                    .allowsHitTesting(false)
            }
        }
        .sheet(isPresented: $showStudio) {
            TranslationFidelityQaStudioSheetView(store: store, detail: detail)
                .plumeThemeScope()
        }
    }
}
