import AppKit
import Foundation
import PlumeClient
import PlumeModels
import SwiftUI

package extension AppStore {
    @discardableResult
    func archiveMessage(_ msg: MessageSummary) async -> Bool {
        await archiveMessages([msg])
    }

    @discardableResult
    func archiveMessages(_ targets: [MessageSummary]) async -> Bool {
        guard !targets.isEmpty else { return false }
        let ids = Set(targets.map(\.id))
        let undoSnapshots = targets.map(makeUndoSnapshot(for:))
        let removed = optimisticallyRemove(ids: ids)

        let succeeded: Bool
        do {
            _ = try await client.batchMoveMessages(messageIds: targets.map(\.id), toFolder: "Archive")
            recordTriageUndo(kind: .archive, snapshots: undoSnapshots)
            succeeded = true
        } catch {
            rollbackRemoved(removed)
            showError(error.localizedDescription)
            succeeded = false
        }
        await refreshCounts()
        return succeeded
    }

    func setInboxTriageFilter(_ filter: InboxTriageFilter) async {
        guard inboxTriageFilter != filter else { return }
        inboxTriageFilter = filter
        await loadMessages()
    }

    func setMessageCategory(messageId: String, category: MailCategory, applyToSender: Bool) async {
        do {
            let updated = try await client.setMessageCategory(
                messageId: messageId,
                category: category,
                applyToSender: applyToSender
            )
            replaceMessage(updated)
            if applyToSender, let loadedPrefs = try? await client.listSenderPreferences() {
                replaceSenderPreferences(loadedPrefs)
            }
            let catTitle = category.localizedTitle(localeCode: effectiveLocaleCode)
            showActionToast(
                applyToSender
                    ? lf("toast.triage_saved_for_sender", catTitle)
                    : lf("toast.triage_moved", catTitle)
            )
            await refreshCounts()
            if selection == .smart(.unifiedInbox) && inboxTriageFilter != .all {
                await loadMessages()
            }
        } catch {
            showError(error.localizedDescription)
        }
    }

    func runAiClassify(messageId: String) async {
        guard !isClassifyingMessage else { return }
        isClassifyingMessage = true
        defer { isClassifyingMessage = false }

        do {
            let result = try await client.aiClassifyMessage(
                messageId: messageId,
                outputLanguage: settings.ai.outputLanguage
            )
            replaceMessage(result.message)
            let catTitle = result.category.localizedTitle(localeCode: effectiveLocaleCode)
            let trimmedReason = result.reason.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedReason.isEmpty {
                showActionToast(lf("toast.triage_ai_classified", catTitle))
            } else {
                showActionToast(lf("toast.triage_ai_classified_reason", catTitle, trimmedReason))
            }
            await refreshCounts()
            if selection == .smart(.unifiedInbox) && inboxTriageFilter != .all {
                await loadMessages()
            }
        } catch {
            showError(error.localizedDescription)
        }
    }

    func archiveAllInboxNoise() async {
        let noiseTargets = InboxTriageFilter.noiseArchiveTargets(
            in: messages,
            isUnifiedInbox: selection == .smart(.unifiedInbox),
            activeFilter: inboxTriageFilter,
            isLoading: isLoadingMessages,
            searchText: searchText
        )
        guard !noiseTargets.isEmpty else {
            return
        }
        await archiveMessages(noiseTargets)
    }

    func markAllCurrentTabRead() async {
        let targets = InboxTriageFilter.markAllReadTargets(
            in: messages,
            isUnifiedInbox: selection == .smart(.unifiedInbox),
            activeFilter: inboxTriageFilter,
            isLoading: isLoadingMessages,
            searchText: searchText
        )
        guard !targets.isEmpty else {
            return
        }
        await setMessagesRead(targets, isRead: true)
    }

    func isSenderVip(address: String) -> Bool {
        senderPreference(for: address)?.isVip == true
    }

    func applyLocalVipFlag(senderNorm: String, isVip: Bool) {
        for idx in messages.indices where SenderPreference.normalizedAddress(messages[idx].from.address) == senderNorm {
            messages[idx].isVip = isVip
        }
        for idx in threadMessages.indices where SenderPreference.normalizedAddress(threadMessages[idx].from.address) == senderNorm {
            threadMessages[idx].isVip = isVip
        }
        if var detail = selectedDetail,
           SenderPreference.normalizedAddress(detail.summary.from.address) == senderNorm {
            detail.summary.isVip = isVip
            selectedDetail = detail
        }
    }

    func toggleSenderVip(senderAddr: String, displayName: String? = nil) async {
        let norm = SenderPreference.normalizedAddress(senderAddr)
        guard !norm.isEmpty else { return }

        let currentlyVip = isSenderVip(address: norm)
            || messages.contains { SenderPreference.normalizedAddress($0.from.address) == norm && $0.isVip }
            || (selectedDetail.map {
                SenderPreference.normalizedAddress($0.summary.from.address) == norm && $0.summary.isVip
            } ?? false)
        let nextVip = !currentlyVip

        let seq = (senderPrefMutationSeq[norm] ?? 0) + 1
        senderPrefMutationSeq[norm] = seq

        let previous = senderPreferencesByAddress[norm]
        var optimistic = previous ?? SenderPreference(senderAddr: norm)
        optimistic.senderAddr = norm
        optimistic.isVip = nextVip ? true : nil
        upsertLocalSenderPreference(optimistic.isEmpty ? nil : optimistic, forNormalizedAddress: norm)
        applyLocalVipFlag(senderNorm: norm, isVip: nextVip)

        let label = (displayName?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? senderAddr
        showActionToast(
            nextVip
                ? lf("toast.vip_added", label)
                : lf("toast.vip_removed", label)
        )

        do {
            let persisted = try await client.setSenderVip(senderAddr: norm, isVip: nextVip)
            guard senderPrefMutationSeq[norm] == seq else { return }
            upsertLocalSenderPreference(persisted, forNormalizedAddress: norm)
            applyLocalVipFlag(senderNorm: norm, isVip: persisted?.isVip == true)
            await refreshCounts()
            if selection == .smart(.unifiedInbox) && inboxTriageFilter != .all {
                await loadMessages()
            }
        } catch {
            guard senderPrefMutationSeq[norm] == seq else { return }
            upsertLocalSenderPreference(previous, forNormalizedAddress: norm)
            applyLocalVipFlag(senderNorm: norm, isVip: previous?.isVip == true)
            showError(error.localizedDescription)
        }
    }

    func moveToInbox(_ msg: MessageSummary) async {
        await moveMessagesToInbox([msg])
    }

    func moveMessagesToInbox(_ targets: [MessageSummary]) async {
        await moveMessages(targets, toFolder: "INBOX")
    }

    func moveMessages(_ targets: [MessageSummary], toFolder: String) async {
        guard !targets.isEmpty else { return }
        let ids = Set(targets.map(\.id))
        let undoSnapshots = targets.map(makeUndoSnapshot(for:))
        let removed = optimisticallyRemove(ids: ids)

        do {
            _ = try await client.batchMoveMessages(messageIds: targets.map(\.id), toFolder: toFolder)
            recordTriageUndo(kind: .move(toFolder: toFolder), snapshots: undoSnapshots)
        } catch {
            rollbackRemoved(removed)
            showError(error.localizedDescription)
        }
        await refreshCounts()
    }

    func deleteMessage(_ msg: MessageSummary) async {
        await deleteMessages([msg])
    }

    func deleteMessages(_ targets: [MessageSummary]) async {
        guard !targets.isEmpty else { return }
        let allPermanent = targets.allSatisfy { isMessageInTrash($0) || $0.isDraft }
        let reversibleSnapshots = targets
            .filter { !isMessageInTrash($0) && !$0.isDraft }
            .map(makeUndoSnapshot(for:))
        let ids = Set(targets.map(\.id))
        let removed = optimisticallyRemove(ids: ids)
        if allPermanent {
            if targets.count == 1 {
                showActionToast(l("toast.deleted_permanently"))
            } else {
                showActionToast(lf("toast.batch_deleted_permanently", Int64(targets.count)))
            }
        }

        do {
            _ = try await client.batchDeleteMessages(messageIds: targets.map(\.id))
            if !reversibleSnapshots.isEmpty {
                recordTriageUndo(kind: .delete, snapshots: reversibleSnapshots)
            }
            let permanentCount = targets.count - reversibleSnapshots.count
            if permanentCount > 0 {
                todayTriagedCount = inboxZeroProgressStore.recordTriaged(count: permanentCount)
            }
        } catch {
            rollbackRemoved(removed)
            showError(error.localizedDescription)
        }
        await refreshCounts()
    }

    func emptyCurrentTrash() async {
        guard isViewingTrash else { return }
        let accountId = trashAccountIdForCurrentSelection
        let previousMessages = messages
        let previousSelection = selectedMessageIds
        let previousDetail = selectedDetail
        let previousFolders = folders

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            messages = []
            selectSingleMessage(nil)
            selectedDetail = nil
            threadMessages = []
            for idx in folders.indices {
                let f = folders[idx]
                let matchesAccount = (accountId == nil || f.accountId == accountId)
                let lower = f.path.lowercased()
                let isTrash = f.specialUse == .trash
                    || lower.contains("trash")
                    || lower.contains("deleted")
                    || lower.contains("bin")
                    || f.path.contains("已删除")
                    || f.path.contains("废纸篓")
                if matchesAccount && isTrash {
                    folders[idx].totalCount = 0
                    folders[idx].unreadCount = 0
                }
            }
        }
        showActionToast(l("toast.emptied_trash"))

        do {
            _ = try await client.emptyTrash(accountId: accountId)
            await refreshCounts()
        } catch {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
                messages = previousMessages
                selectedMessageIds = previousSelection
                selectedMessageId = previousSelection.count == 1 ? previousSelection.first : nil
                selectedDetail = previousDetail
                folders = previousFolders
            }
            showError(error.localizedDescription)
        }
    }

    func snoozeMessage(_ msg: MessageSummary, hours: Int) async {
        await snoozeMessage(msg, until: Date().addingTimeInterval(TimeInterval(hours * 3600)))
    }

    func snoozeMessage(_ msg: MessageSummary, until: Date) async {
        let untilTs = Int64(until.timeIntervalSince1970)
        let viewingSnoozed = (selection == .smart(.snoozed))
        let snapshot = msg
        var removed: [(index: Int, message: MessageSummary)] = []
        if viewingSnoozed {
            var updated = msg
            updated.snoozeUntilTs = untilTs
            replaceMessage(updated)
        } else {
            removed = optimisticallyRemove(ids: [msg.id])
        }
        showActionToast(l("toast.snoozed"))
        do {
            let serverSummary = try await client.snoozeMessage(messageId: msg.id, untilTs: untilTs)
            if viewingSnoozed {
                replaceMessage(serverSummary)
            }
            todayTriagedCount = inboxZeroProgressStore.recordTriaged(count: 1)
            await refreshCounts()
        } catch {
            if viewingSnoozed {
                replaceMessage(snapshot)
            } else {
                rollbackRemoved(removed)
            }
            showError(error.localizedDescription)
        }
    }

    func unsnoozeMessage(_ msg: MessageSummary) async {
        let viewingSnoozed = (selection == .smart(.snoozed))
        let snapshot = msg
        var removed: [(index: Int, message: MessageSummary)] = []
        if viewingSnoozed {
            removed = optimisticallyRemove(ids: [msg.id])
        } else {
            var updated = msg
            updated.snoozeUntilTs = nil
            replaceMessage(updated)
        }
        showActionToast(l("toast.unsnoozed"))
        do {
            let serverSummary = try await client.cancelSnooze(messageId: msg.id)
            if !viewingSnoozed {
                replaceMessage(serverSummary)
            }
            await refreshCounts()
        } catch {
            if viewingSnoozed {
                rollbackRemoved(removed)
            } else {
                replaceMessage(snapshot)
            }
            showError(error.localizedDescription)
        }
    }

    func setFollowUp(_ msg: MessageSummary, days: Int) async {
        await setFollowUp(msg, until: Date().addingTimeInterval(TimeInterval(max(1, days) * 86400)))
    }

    func setFollowUp(_ msg: MessageSummary, until: Date) async {
        let remindAtTs = Int64(until.timeIntervalSince1970)
        let snapshot = msg
        var updated = msg
        updated.followUpAtTs = remindAtTs
        replaceMessage(updated)
        showActionToast(l("toast.follow_up_set"))
        do {
            let serverSummary = try await client.setFollowUp(messageId: msg.id, remindAtTs: remindAtTs)
            replaceMessage(serverSummary)
            await refreshCounts()
        } catch {
            replaceMessage(snapshot)
            showError(error.localizedDescription)
        }
    }

    func dismissFollowUp(_ msg: MessageSummary) async {
        let viewingFollowUp = (selection == .smart(.followUp))
        let snapshot = msg
        var removed: [(index: Int, message: MessageSummary)] = []
        if viewingFollowUp {
            removed = optimisticallyRemove(ids: [msg.id])
        } else {
            var updated = msg
            updated.followUpAtTs = nil
            replaceMessage(updated)
        }
        showActionToast(l("toast.follow_up_canceled"))
        do {
            let serverSummary = try await client.dismissFollowUp(messageId: msg.id)
            if !viewingFollowUp {
                replaceMessage(serverSummary)
            }
            await refreshCounts()
        } catch {
            if viewingFollowUp {
                rollbackRemoved(removed)
            } else {
                replaceMessage(snapshot)
            }
            showError(error.localizedDescription)
        }
    }

    func triggerSnoozeShortcut() {
        guard let detail = selectedDetail, !detail.summary.isDraft else { return }
        PlumeMotion.perform(PlumeMotion.keyboard) {
            snoozePopoverTriggerNonce += 1
        }
    }

    func trustSenderAndReload(_ sender: String) async {
        do {
            try await client.trustSender(sender)
            trustedSenders = (try? await client.listTrustedSenders()) ?? trustedSenders
            showActionToast(l("toast.sender_trusted"))
            if let mid = selectedMessageId {
                await loadMessageDetail(id: mid, allowRemote: true)
            }
        } catch {
            showError(error.localizedDescription)
        }
    }

    func untrustSender(_ sender: String) async {
        do {
            try await client.untrustSender(sender)
            trustedSenders = (try? await client.listTrustedSenders()) ?? trustedSenders
        } catch {
            showError(error.localizedDescription)
        }
    }
}
