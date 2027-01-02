import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact Reader toolbar trigger that opens the 2-tab AI Bilingual Phrasebook,
/// Idiom Coach & Expression Vault Studio for the active email.
@MainActor
package struct BilingualPhrasebookButtonView: View {
    package let store: AppStore
    package let detail: MessageDetail
    package let onOpenCompose: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showStudio: Bool = false

    private var phrasebookStore: BilingualPhrasebookStore { .shared }

    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var helpText: String {
        BilingualPhrasebookL10n.string("phrasebook.trigger.help", localeCode: store.effectiveLocaleCode)
    }

    package init(
        store: AppStore,
        detail: MessageDetail,
        onOpenCompose: @escaping () -> Void
    ) {
        self.store = store
        self.detail = detail
        self.onOpenCompose = onOpenCompose
    }

    package var body: some View {
        PlumeIconButton(
            systemImage: "text.book.closed",
            isActive: showStudio,
            activeTint: palette.accentAi,
            helpText: helpText,
            accessibilityLabelText: helpText
        ) {
            showStudio = true
        }
        .overlay(alignment: .topTrailing) {
            if !phrasebookStore.entries.isEmpty {
                Circle()
                    .fill(palette.accentAi)
                    .frame(width: 5.5, height: 5.5)
                    .padding(3)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityIdentifier("reader.toolbar.bilingualPhrasebook")
        .onAppear {
            phrasebookStore.configureForMode(isDemo: isDemoActive, localeCode: store.effectiveLocaleCode)
        }
        .sheet(isPresented: $showStudio) {
            BilingualPhrasebookStudioSheetView(
                store: store,
                detail: detail,
                onOpenCompose: onOpenCompose
            )
            .environment(\.plumePalette, palette)
        }
    }
}
