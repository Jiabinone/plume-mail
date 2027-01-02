import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Compact toolbar trigger that opens the AI Smart Folder Filing & Cross-Language Taxonomy Advisor Studio.
package struct SmartFolderFilingAiButtonView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail

    @Environment(\.plumePalette) private var palette
    @State private var showStudioSheet: Bool = false

    package init(store: AppStore, detail: MessageDetail) {
        self.store = store
        self.detail = detail
    }

    private var localeCode: String { store.effectiveLocaleCode }

    package var body: some View {
        PlumeIconButton(
            systemImage: "folder.badge.gearshape",
            isActive: showStudioSheet,
            activeTint: palette.accentAi,
            helpText: SmartFolderFilingAiL10n.string("folder_ai.button.help", localeCode: localeCode),
            accessibilityLabelText: SmartFolderFilingAiL10n.string("folder_ai.button.accessibility", localeCode: localeCode)
        ) {
            showStudioSheet = true
        }
        .accessibilityIdentifier("reader.toolbar.smartFolderFilingAi")
        .sheet(isPresented: $showStudioSheet) {
            SmartFolderFilingAiStudioSheetView(store: store, detail: detail)
        }
    }
}
