import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact inline-capsule trigger that opens the Reader AI Bilingual Plain-Language
/// Simplifier & Reading-Level Adapter Studio for the active email.
package struct ReaderPlainLanguageButtonView: View {
    package let store: AppStore
    package let detail: MessageDetail
    package let onOpenComposeWithBrief: (String) -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showStudio: Bool = false

    package init(
        store: AppStore,
        detail: MessageDetail,
        onOpenComposeWithBrief: @escaping (String) -> Void
    ) {
        self.store = store
        self.detail = detail
        self.onOpenComposeWithBrief = onOpenComposeWithBrief
    }

    private var localeCode: String { store.effectiveLocaleCode }

    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var hasDenseIndicator: Bool {
        isDemoActive || ReaderPlainLanguageEngine.quickDensityCheck(detail: detail)
    }

    private var helpText: String {
        ReaderPlainLanguageL10n.string(
            hasDenseIndicator ? "plain.trigger.help_dense" : "plain.trigger.help",
            localeCode: localeCode
        )
    }

    package var body: some View {
        ZStack(alignment: .topTrailing) {
            PlumeIconButton(
                systemImage: "text.badge.star",
                isActive: showStudio,
                activeTint: palette.accentAi,
                size: 22,
                iconSize: 11.5,
                helpText: helpText,
                accessibilityLabelText: helpText
            ) {
                showStudio = true
            }

            if hasDenseIndicator {
                Circle()
                    .fill(isDemoActive ? palette.accentAi : palette.accentPrimary)
                    .frame(width: 5.5, height: 5.5)
                    .offset(x: -1.5, y: 2)
                    .allowsHitTesting(false)
            }
        }
        .sheet(isPresented: $showStudio) {
            ReaderPlainLanguageStudioSheetView(
                store: store,
                detail: detail,
                onOpenComposeWithBrief: onOpenComposeWithBrief
            )
            .plumeThemeScope()
        }
    }
}
