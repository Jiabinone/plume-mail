import Foundation
import PlumeModels
import PlumeTriageKit
import SwiftUI

package extension AppStore {
    /// Builds a drag payload for `primary`, automatically bundling all selected messages
    /// when `primary` belongs to an active multi-selection.
    func dragPayload(for primary: MessageSummary) -> MessageDragPayload {
        let draggedMessages: [MessageSummary]
        if selectedMessageIds.contains(primary.id) && selectedMessageIds.count > 1 {
            let selected = messages.filter { selectedMessageIds.contains($0.id) }
            draggedMessages = selected.isEmpty ? [primary] : selected
        } else {
            draggedMessages = [primary]
        }
        return MessageDragPayload(items: draggedMessages.map(MessageDragItem.init(message:)))
    }

    /// Evaluates and executes a native sidebar drop onto a folder, smart view, or custom label.
    @discardableResult
    func handleSidebarDrop(_ payload: MessageDragPayload, onto target: SidebarDropTarget) async -> Bool {
        let (eligibleItems, eligibility) = MessageDragDropValidator.eligibleItems(in: payload, for: target)

        switch eligibility {
        case .reject(let reason):
            showActionToast(dragRejectionToastMessage(for: reason, target: target))
            return false

        case .accept(_, let validatorSkippedCount):
            let messagesById = Dictionary(uniqueKeysWithValues: messages.map { ($0.id, $0) })
            let resolvedTargets = eligibleItems.compactMap { messagesById[$0.id] }
            let missingFromSnapshot = eligibleItems.count - resolvedTargets.count
            let skipped = validatorSkippedCount + missingFromSnapshot

            guard !resolvedTargets.isEmpty else {
                showActionToast(dragL10n("drag.toast.no_matching_messages"))
                return false
            }

            switch target {
            case .folder(_, let path, let displayName):
                await moveMessages(resolvedTargets, toFolder: path)
                showActionToast(dragMoveToast(count: resolvedTargets.count, destination: displayName, skipped: skipped))
                return true

            case .smart(.unifiedInbox):
                await moveMessagesToInbox(resolvedTargets)
                let inboxTitle = SmartFolder.unifiedInbox.localizedTitle(localeCode: effectiveLocaleCode)
                showActionToast(dragMoveToast(count: resolvedTargets.count, destination: inboxTitle, skipped: skipped))
                return true

            case .smart(.archive):
                let succeeded = await archiveMessages(resolvedTargets)
                if succeeded {
                    showActionToast(dragCountToast(
                        prefix: "drag.toast.archived",
                        count: resolvedTargets.count,
                        skipped: skipped
                    ))
                }
                return succeeded

            case .smart(.trash):
                await deleteMessages(resolvedTargets)
                showActionToast(dragCountToast(
                    prefix: "drag.toast.trashed",
                    count: resolvedTargets.count,
                    skipped: skipped
                ))
                return true

            case .smart(.starred):
                let unstarred = resolvedTargets.filter { !$0.isStarred }
                let totalSkipped = skipped + (resolvedTargets.count - unstarred.count)
                guard !unstarred.isEmpty else {
                    showActionToast(dragL10n("drag.toast.rejected_already_starred"))
                    return false
                }
                await toggleStar(unstarred)
                showActionToast(dragCountToast(
                    prefix: "drag.toast.starred",
                    count: unstarred.count,
                    skipped: totalSkipped
                ))
                return true

            case .smart(.needsReply):
                let pending = resolvedTargets.filter { !$0.needsReply }
                let totalSkipped = skipped + (resolvedTargets.count - pending.count)
                guard !pending.isEmpty else {
                    showActionToast(dragL10n("drag.toast.rejected_already_needs_reply"))
                    return false
                }
                await setMessagesNeedsReply(pending, needsReply: true)
                showActionToast(dragCountToast(
                    prefix: "drag.toast.needs_reply",
                    count: pending.count,
                    skipped: totalSkipped
                ))
                return true

            case .smart(.followUp):
                for msg in resolvedTargets {
                    await setFollowUp(msg, days: 2)
                }
                showActionToast(dragCountToast(
                    prefix: "drag.toast.follow_up",
                    count: resolvedTargets.count,
                    skipped: skipped
                ))
                return true

            case .label(let labelId, let labelName):
                let unlabeled = resolvedTargets.filter { msg in
                    !msg.labels.contains(where: { $0.id == labelId })
                }
                let totalSkipped = skipped + (resolvedTargets.count - unlabeled.count)
                guard !unlabeled.isEmpty else {
                    showActionToast(dragL10nFormat("drag.toast.rejected_already_labeled", labelName))
                    return false
                }
                await batchSetMessageLabels(
                    messageIds: unlabeled.map(\.id),
                    addLabelIds: [labelId],
                    removeLabelIds: []
                )
                showActionToast(dragLabelToast(labelName: labelName, count: unlabeled.count, skipped: totalSkipped))
                return true

            case .smart(.snoozed),
                 .smart(.verificationCodes),
                 .smart(.scheduled),
                 .smart(.drafts),
                 .smart(.sent),
                 .smart(.subscriptions),
                 .smart(.attachments),
                 .smart(.tempMail):
                showActionToast(dragRejectionToastMessage(for: .unsupportedTarget, target: target))
                return false
            }
        }
    }

    // MARK: - Localization Helpers

    private func dragL10n(_ key: String) -> String {
        MessageDragDropL10n.string(key, localeCode: effectiveLocaleCode)
    }

    private func dragL10nFormat(_ key: String, _ arguments: CVarArg...) -> String {
        let resolved = MessageDragDropL10n.resolvedLocaleCode(from: effectiveLocaleCode)
        let template = MessageDragDropL10n.string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: arguments)
    }

    private func dragMoveToast(count: Int, destination: String, skipped: Int) -> String {
        if skipped > 0 {
            return dragL10nFormat("drag.toast.moved_partial", Int64(count), destination, Int64(skipped))
        }
        if count == 1 {
            return dragL10nFormat("drag.toast.moved_single", destination)
        }
        return dragL10nFormat("drag.toast.moved_multi", Int64(count), destination)
    }

    private func dragCountToast(prefix: String, count: Int, skipped: Int) -> String {
        if skipped > 0 {
            return dragL10nFormat("\(prefix)_partial", Int64(count), Int64(skipped))
        }
        if count == 1 {
            return dragL10n("\(prefix)_single")
        }
        return dragL10nFormat("\(prefix)_multi", Int64(count))
    }

    private func dragLabelToast(labelName: String, count: Int, skipped: Int) -> String {
        if skipped > 0 {
            return dragL10nFormat("drag.toast.labeled_partial", labelName, Int64(count), Int64(skipped))
        }
        if count == 1 {
            return dragL10nFormat("drag.toast.labeled_single", labelName)
        }
        return dragL10nFormat("drag.toast.labeled_multi", labelName, Int64(count))
    }

    private func dragRejectionToastMessage(
        for reason: SidebarDropRejectReason,
        target: SidebarDropTarget
    ) -> String {
        let title = target.displayTitle(localeCode: effectiveLocaleCode)
        switch reason {
        case .unsupportedTarget:
            return dragL10nFormat("drag.toast.rejected_unsupported", title)
        case .emptyPayload:
            return dragL10n("drag.toast.rejected_empty")
        case .crossAccountMismatch:
            return dragL10nFormat("drag.toast.rejected_cross_account", title)
        case .alreadyInTargetFolder:
            return dragL10nFormat("drag.toast.rejected_already_in_folder", title)
        case .alreadyApplied:
            switch target {
            case .smart(.starred):
                return dragL10n("drag.toast.rejected_already_starred")
            case .smart(.needsReply):
                return dragL10n("drag.toast.rejected_already_needs_reply")
            case .label(_, let labelName):
                return dragL10nFormat("drag.toast.rejected_already_labeled", labelName)
            default:
                return dragL10n("drag.toast.rejected_already_applied")
            }
        }
    }
}
