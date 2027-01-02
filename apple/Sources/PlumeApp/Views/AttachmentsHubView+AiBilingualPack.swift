import PlumeAppCore
import PlumeAttachmentsKit
import PlumeAttachmentsUI
import SwiftUI

extension AttachmentsHubListView {
    var aiBilingualPackButton: some View {
        AttachmentBilingualPackButtonView(localeCode: store.effectiveLocaleCode) {
            showAiBilingualPackStudio = true
        }
    }

    var aiBilingualPackStudioSheet: some View {
        AttachmentBilingualPackStudioSheetView(store: store) { attachmentId in
            selectAttachmentFromBilingualPack(attachmentId)
        }
    }

    private func selectAttachmentFromBilingualPack(_ attachmentId: String) {
        if !store.combinedVisibleAttachments().contains(where: { $0.id == attachmentId }),
           store.hasActiveAttachmentFilters {
            store.clearAttachmentFilters()
        }
        store.selectedAttachmentId = attachmentId
        store.showActionToast(
            AttachmentBilingualPackL10n.string(
                "bpack.toast.selected_in_hub",
                localeCode: store.effectiveLocaleCode
            )
        )
    }
}
