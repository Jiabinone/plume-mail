import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import PlumeProductivityKit
import PlumeProductivityUI
import SwiftUI

extension MessageDetailView {
    @ViewBuilder
    func scheduledOutboxAiCard(for item: OutboxItem) -> some View {
        ScheduledOutboxAiCardView(
            store: store,
            item: item,
            onPullBackToCompose: { payload, revisedSubject, revisedBody in
                await pullScheduledItemBackToCompose(
                    item: item,
                    payload: payload,
                    revisedSubject: revisedSubject,
                    revisedBody: revisedBody
                )
            }
        )
    }

    private func pullScheduledItemBackToCompose(
        item: OutboxItem,
        payload: ScheduledOutboxPayloadSnapshot,
        revisedSubject: String,
        revisedBody: String
    ) async {
        if item.status == .scheduled || item.status == .undoWindow {
            await store.undoSend(outboxId: item.id)
        } else if item.status == .failed {
            _ = await store.discardFailedOutbox(id: item.id)
        }

        let targetAccountId = payload.accountId.isEmpty ? store.preferredAccountId : payload.accountId
        let sigContext: SignatureComposeContext = payload.inReplyTo != nil ? .reply : .newMessage
        let activeSignature = store.signatureForAccount(id: targetAccountId, context: sigContext)
        let split = ComposeSignatureHelper.splitBodyAndSignature(revisedBody, signature: activeSignature)
        let finalBody = split.trailingSignatureBlock.isEmpty
            ? ComposeSignatureHelper.applyInitialSignature(body: revisedBody, signature: activeSignature)
            : revisedBody

        store.composeState = ComposeDraftState(
            accountId: targetAccountId,
            to: formatOutboxAddresses(payload.to),
            cc: formatOutboxAddresses(payload.cc),
            bcc: formatOutboxAddresses(payload.bcc),
            subject: revisedSubject,
            body: finalBody,
            inReplyTo: payload.inReplyTo,
            references: payload.references,
            draftUid: payload.draftUid
        )
        store.lastComposeError = nil
        openWindow(id: "compose")
        store.showActionToast(
            ScheduledOutboxAiL10n.string(
                "sched_outbox_ai.studio.toast_pulled_to_compose",
                localeCode: store.effectiveLocaleCode
            )
        )
    }

    private func formatOutboxAddresses(_ addresses: [EmailAddress]) -> String {
        addresses.map { addr in
            if let name = addr.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                return "\(name) <\(addr.address)>"
            }
            return addr.address
        }
        .joined(separator: ", ")
    }
}
