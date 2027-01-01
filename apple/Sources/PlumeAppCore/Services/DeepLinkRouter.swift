import AppKit
import Foundation
import PlumeModels

package enum DeepLinkReferenceKind: Sendable {
    case deepLink
    case markdownLink
    case taskSnippet
}

@MainActor
package enum DeepLinkCopyService {
    package static func copy(_ kind: DeepLinkReferenceKind, for summary: MessageSummary, store: AppStore) {
        let localeCode = store.effectiveLocaleCode
        let reference = MessageReferenceFormatter.format(summary: summary, localeCode: localeCode)

        switch kind {
        case .deepLink:
            let label = DeepLinkL10n.string("deeplink.toast.copied_deep_link", localeCode: localeCode)
            store.copyWithToast(value: reference.deepLink, label: label)
        case .markdownLink:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(reference.markdownLink, forType: .string)
            store.showActionToast(DeepLinkL10n.string("deeplink.toast.copied_markdown", localeCode: localeCode))
        case .taskSnippet:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(reference.taskSnippet, forType: .string)
            store.showActionToast(DeepLinkL10n.string("deeplink.toast.copied_task_snippet", localeCode: localeCode))
        }
    }
}

@MainActor
package enum DeepLinkRouter {
    @discardableResult
    package static func handle(
        _ url: URL,
        store: AppStore,
        openComposeWindow: @escaping @MainActor () -> Void,
        openMainWindow: (@MainActor () -> Void)? = nil
    ) -> Bool {
        switch PlumeDeepLinkParser.parseStrict(url) {
        case .success(let link):
            Task { @MainActor in
                await execute(
                    link,
                    store: store,
                    openComposeWindow: openComposeWindow,
                    openMainWindow: openMainWindow
                )
            }
            return true
        case .failure:
            let message = DeepLinkL10n.format(
                "deeplink.error.invalid_url",
                localeCode: store.effectiveLocaleCode,
                url.absoluteString
            )
            store.showError(message)
            return false
        }
    }

    package static func execute(
        _ link: PlumeDeepLink,
        store: AppStore,
        openComposeWindow: @MainActor () -> Void,
        openMainWindow: (@MainActor () -> Void)? = nil
    ) async {
        switch link {
        case .message(let id, let accountId):
            dismissTransientOverlays(in: store)
            openMainWindow?()
            let trimmedAccountId = accountId?.trimmingCharacters(in: .whitespacesAndNewlines)
            let expectedAccountId = (trimmedAccountId?.isEmpty == false) ? trimmedAccountId : nil

            if let expectedAccountId,
               !store.accounts.isEmpty,
               !store.accounts.contains(where: { $0.id == expectedAccountId }) {
                store.showError(
                    DeepLinkL10n.format(
                        "deeplink.error.message_not_found",
                        localeCode: store.effectiveLocaleCode,
                        id
                    )
                )
                return
            }

            await store.openMessageById(id)

            if let expectedAccountId,
               let loaded = store.selectedDetail?.summary,
               loaded.id == id,
               loaded.accountId != expectedAccountId {
                store.selectedDetail = nil
                store.showError(
                    DeepLinkL10n.format(
                        "deeplink.error.message_not_found",
                        localeCode: store.effectiveLocaleCode,
                        id
                    )
                )
                return
            }

            if store.selectedDetail?.summary.id != id,
               store.statusError == nil,
               store.actionError == nil {
                store.showError(
                    DeepLinkL10n.format(
                        "deeplink.error.message_not_found",
                        localeCode: store.effectiveLocaleCode,
                        id
                    )
                )
            }

        case .search(let query):
            dismissTransientOverlays(in: store)
            openMainWindow?()
            store.activeSavedSearchId = nil
            if store.selection != .smart(.unifiedInbox) {
                store.suppressNextSelectionReload = true
                store.selection = .smart(.unifiedInbox)
            }
            store.inboxTriageFilter = .all
            store.unreadOnly = false
            store.remoteSearch = false
            store.invalidateAiSearchExplanation(bumpGeneration: true)
            store.searchText = query
            await store.loadMessages()

        case .smartView(let folder):
            dismissTransientOverlays(in: store)
            openMainWindow?()
            store.selectSidebar(.smart(folder))

        case .compose(let to, let cc, let bcc, let subject, let body):
            store.prepareNewCompose()
            store.composeState.to = to
            store.composeState.cc = cc
            store.composeState.bcc = bcc
            store.composeState.subject = subject
            if !body.isEmpty {
                store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
                    body: body,
                    signature: store.signatureForAccount(id: store.composeState.accountId)
                )
            }
            openComposeWindow()
        }
    }

    private static func dismissTransientOverlays(in store: AppStore) {
        store.showCommandPalette = false
        store.showShortcutsSheet = false
        store.showBriefingSheet = false
    }
}
