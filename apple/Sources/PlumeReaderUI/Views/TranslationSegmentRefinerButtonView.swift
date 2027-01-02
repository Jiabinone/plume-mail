import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact inline-capsule trigger that opens the Paragraph-Level Bilingual Segment Refiner,
/// Selective Re-Translate & Cache Override Studio for the active email.
package struct TranslationSegmentRefinerButtonView: View {
    package let store: AppStore
    package let detail: MessageDetail

    @Environment(\.plumePalette) private var palette
    @State private var showStudio: Bool = false

    package init(store: AppStore, detail: MessageDetail) {
        self.store = store
        self.detail = detail
    }

    private var helpText: String {
        TranslationSegmentRefinerL10n.string("refiner.trigger.help", localeCode: store.effectiveLocaleCode)
    }

    package var body: some View {
        PlumeIconButton(
            systemImage: "slider.horizontal.below.rectangle",
            isActive: showStudio,
            activeTint: palette.accentPrimary,
            size: 22,
            iconSize: 11.5,
            helpText: helpText,
            accessibilityLabelText: helpText
        ) {
            showStudio = true
        }
        .sheet(isPresented: $showStudio) {
            TranslationSegmentRefinerSheetView(store: store, detail: detail)
                .environment(\.plumePalette, palette)
        }
    }
}
