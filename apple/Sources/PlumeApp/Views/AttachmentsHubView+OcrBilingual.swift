import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeAttachmentsUI
import PlumeModels
import SwiftUI

extension AttachmentsHubDetailView {
    @ViewBuilder
    func ocrBilingualTrigger(for item: IndexedAttachmentItem) -> some View {
        if AttachmentVisionOCR.isOcrCandidate(filename: item.filename, contentType: item.contentType) {
            AttachmentOcrBilingualTriggerView(
                localeCode: store.effectiveLocaleCode,
                isDisabled: store.busyAttachmentIds.contains(item.id)
            ) {
                ocrBilingualTarget = item
            }
        }
    }

    func ocrBilingualStudioSheet(_ item: IndexedAttachmentItem) -> some View {
        AttachmentOcrBilingualStudioSheetView(store: store, item: item) { subject, body, suggestedLanguage in
            openOcrBilingualReplyDraft(
                for: item,
                subject: subject,
                body: body,
                suggestedLanguage: suggestedLanguage
            )
        }
    }

    func openOcrBilingualReplyDraft(
        for item: IndexedAttachmentItem,
        subject: String,
        body: String,
        suggestedLanguage: TranslationTargetLanguage?
    ) {
        Task { @MainActor in
            if !item.messageId.isEmpty,
               let detail = try? await store.client.readMessage(id: item.messageId, allowRemote: false) {
                store.prepareReply(detail: detail, replyAll: false)
                let existing = store.composeState.body
                store.composeState.subject = subject
                store.composeState.body = existing.hasPrefix("\n\n")
                    ? body + existing
                    : body + "\n\n" + existing
                store.composeState.suggestedTranslateLanguage = suggestedLanguage
            } else {
                store.prepareNewCompose()
                let acctId = store.composeState.accountId.isEmpty
                    ? (store.accounts.first?.id ?? "")
                    : store.composeState.accountId
                store.composeState.to = item.senderAddr
                store.composeState.subject = subject
                store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
                    body: body,
                    signature: store.signatureForAccount(id: acctId, context: .reply)
                )
                store.composeState.suggestedTranslateLanguage = suggestedLanguage
            }
            store.lastComposeError = nil
            openWindow(id: "compose")
            store.showActionToast(
                AttachmentOcrBilingualL10n.string("ocr_studio.toast.reply_ready", localeCode: store.effectiveLocaleCode)
            )
        }
    }
}
