import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import PlumeTriageUI
import SwiftUI

// MARK: - Starred Pinboard AI Bilingual Review & Resolution Studio Wiring

extension MessageListView {
    var isStarredView: Bool {
        store.selection == .smart(.starred)
    }

    var starredPinboardAiBar: some View {
        StarredPinboardAiBarView(
            metrics: StarredPinboardAiEngine.computeMetrics(
                messages: store.messages,
                uiLocale: store.effectiveLocaleCode
            ),
            localeCode: store.effectiveLocaleCode,
            onOpenStudio: {
                showStarredAiStudio = true
            }
        )
    }

    var starredPinboardAiStudioSheet: some View {
        StarredPinboardAiStudioSheetView(
            store: store,
            onBatchUnstar: { ids in
                await batchUnstarStarredMessages(ids: ids)
            },
            onJumpToMessage: { messageId in
                jumpToStarredMessage(id: messageId)
            },
            onDraftFollowUp: { item in
                openStarredFollowUpCompose(item: item)
            }
        )
    }

    func batchUnstarStarredMessages(ids: Set<String>) async -> Set<String> {
        let targets = store.messages.filter { ids.contains($0.id) && $0.isStarred }
        guard !targets.isEmpty else { return [] }
        var unstarred = Set<String>()
        for message in targets {
            if await store.toggleStar(message) {
                unstarred.insert(message.id)
            }
        }
        return unstarred
    }

    func jumpToStarredMessage(id: String) {
        store.selectSingleMessage(id)
        Task { await store.loadMessageDetail(id: id, allowRemote: false) }
    }

    func openStarredFollowUpCompose(item: StarredPinboardItemReview) {
        store.cancelActiveDraftStream()
        let msg = store.messages.first(where: { $0.id == item.messageId })
        let ownAddresses = Set(
            store.accounts.map { $0.email.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        )
        let recipientAddress: String = {
            if let msg {
                let fromLower = msg.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if ownAddresses.contains(fromLower), let external = msg.to.first(where: {
                    !ownAddresses.contains($0.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
                }) {
                    return external.address
                }
                return msg.from.address
            }
            return item.counterpartyAddress
        }()

        let accountId: String = {
            if let msg, store.accounts.contains(where: { $0.id == msg.accountId }) {
                return msg.accountId
            }
            return store.preferredAccountId
        }()

        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: item.followUpDraftBody,
            signature: store.signatureForAccount(id: accountId, context: .reply)
        )

        store.composeState = ComposeDraftState(
            accountId: accountId,
            to: recipientAddress,
            cc: "",
            bcc: "",
            subject: item.followUpDraftSubject,
            body: bodyWithSignature,
            inReplyTo: msg?.messageIdHeader,
            references: msg?.messageIdHeader.map { [$0] } ?? [],
            suggestedTranslateLanguage: item.followUpLanguage
        )
        store.lastComposeError = nil
        openWindow(id: "compose")
    }
}
