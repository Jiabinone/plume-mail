import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact inline-capsule trigger that opens the Translation Multi-Register Comparator,
/// Cultural Nuance Decoder & Parallel Bilingual Export Studio for the active email.
package struct TranslationCompareTriggerButton: View {
    package let store: AppStore
    package let detail: MessageDetail

    @Environment(\.plumePalette) private var palette
    @State private var showStudio: Bool = false

    package init(store: AppStore, detail: MessageDetail) {
        self.store = store
        self.detail = detail
    }

    private var helpText: String {
        TranslationCompareL10n.string("compare.trigger.help", localeCode: store.effectiveLocaleCode)
    }

    package var body: some View {
        PlumeIconButton(
            systemImage: "rectangle.split.2x1",
            isActive: showStudio,
            activeTint: palette.accentAi,
            size: 22,
            iconSize: 11.5,
            helpText: helpText,
            accessibilityLabelText: helpText
        ) {
            showStudio = true
        }
        .sheet(isPresented: $showStudio) {
            TranslationCompareStudioSheetView(store: store, detail: detail)
                .environment(\.plumePalette, palette)
        }
    }
}
