import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact inline-capsule trigger that opens the Reader AI Bilingual Metrics,
/// Currency, Date & Timezone Normalizer Studio for the active email.
package struct BilingualMetricsNormalizerButtonView: View {
    package let store: AppStore
    package let detail: MessageDetail
    package let onOpenReplyWithSnippet: (String) -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showStudio: Bool = false

    package init(
        store: AppStore,
        detail: MessageDetail,
        onOpenReplyWithSnippet: @escaping (String) -> Void
    ) {
        self.store = store
        self.detail = detail
        self.onOpenReplyWithSnippet = onOpenReplyWithSnippet
    }

    private var localeCode: String { store.effectiveLocaleCode }

    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var hasAlertIndicator: Bool {
        if isDemoActive { return true }
        let matchedTranslation = (store.activeTranslation?.messageId == detail.summary.id)
            ? store.activeTranslation
            : nil
        return BilingualMetricsNormalizerEngine.quickAmbiguityScan(
            detail: detail,
            activeTranslation: matchedTranslation
        )
    }

    private var helpText: String {
        BilingualMetricsNormalizerL10n.string(
            hasAlertIndicator ? "metrics.trigger.help_alert" : "metrics.trigger.help",
            localeCode: localeCode
        )
    }

    package var body: some View {
        ZStack(alignment: .topTrailing) {
            PlumeIconButton(
                systemImage: "number.circle",
                isActive: showStudio,
                activeTint: palette.accentPrimary,
                size: 22,
                iconSize: 11.5,
                helpText: helpText,
                accessibilityLabelText: helpText
            ) {
                showStudio = true
            }

            if hasAlertIndicator {
                Circle()
                    .fill(palette.accentWarning)
                    .frame(width: 5.5, height: 5.5)
                    .offset(x: -1.5, y: 2)
                    .allowsHitTesting(false)
            }
        }
        .sheet(isPresented: $showStudio) {
            BilingualMetricsNormalizerStudioSheetView(
                store: store,
                detail: detail,
                onOpenReplyWithSnippet: onOpenReplyWithSnippet
            )
            .plumeThemeScope()
        }
    }
}
