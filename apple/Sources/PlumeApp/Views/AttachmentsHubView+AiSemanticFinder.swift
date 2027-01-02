import PlumeAppCore
import PlumeAttachmentsKit
import PlumeAttachmentsUI
import SwiftUI

extension AttachmentsHubListView {
    var aiSemanticFinderButton: some View {
        AttachmentSemanticFinderButtonView(localeCode: store.effectiveLocaleCode) {
            showAiSemanticFinderStudio = true
        }
    }

    var aiSemanticFinderStudioSheet: some View {
        AttachmentSemanticFinderStudioSheetView(store: store) { attachmentId in
            selectAttachmentFromSemanticFinder(attachmentId)
        }
    }

    private func selectAttachmentFromSemanticFinder(_ attachmentId: String) {
        if !store.combinedVisibleAttachments().contains(where: { $0.id == attachmentId }),
           store.hasActiveAttachmentFilters {
            store.clearAttachmentFilters()
        }
        store.selectedAttachmentId = attachmentId
        store.showActionToast(
            AttachmentSemanticFinderL10n.string(
                "semfinder.toast.selected_in_hub",
                localeCode: store.effectiveLocaleCode
            )
        )
    }
}
