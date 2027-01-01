import Foundation
import PlumeClient
import PlumeModels

package extension AppStore {
    func refreshOutboxWithFailures() async {
        do {
            let rawItems = try await client.listOutbox(pendingOnly: false)
            let visible = OutboxQueuePartition.partition(rawItems).allVisible
            outboxItems = visible
            if let selected = selectedOutboxId, !visible.contains(where: { $0.id == selected }) {
                selectedOutboxId = visible.first?.id
            } else if selectedOutboxId == nil {
                selectedOutboxId = visible.first?.id
            }
        } catch {
            showError(error.localizedDescription)
        }
    }

    @discardableResult
    func retryFailedOutbox(id: String) async -> Bool {
        do {
            _ = try await client.retryOutbox(outboxId: id)
            await refreshOutboxWithFailures()
            await refreshCounts()
            showActionToast(
                OutboxRecoveryL10n.string("outbox.recovery.toast.retried", localeCode: effectiveLocaleCode)
            )
            return true
        } catch {
            showError(error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func retryAllFailedOutbox() async -> Int {
        let failedIds = outboxItems.filter { $0.status == .failed }.map(\.id)
        guard !failedIds.isEmpty else { return 0 }

        var succeeded = 0
        var lastErr: Error?
        for id in failedIds {
            do {
                _ = try await client.retryOutbox(outboxId: id)
                succeeded += 1
            } catch {
                lastErr = error
            }
        }

        await refreshOutboxWithFailures()
        await refreshCounts()

        if succeeded == failedIds.count {
            showActionToast(
                OutboxRecoveryL10n.format(
                    "outbox.recovery.toast.retried_all",
                    localeCode: effectiveLocaleCode,
                    Int64(succeeded)
                )
            )
        } else if succeeded > 0 {
            showActionToast(
                OutboxRecoveryL10n.format(
                    "outbox.recovery.toast.retried_partial",
                    localeCode: effectiveLocaleCode,
                    Int64(succeeded),
                    Int64(failedIds.count)
                )
            )
        } else if let lastErr {
            showError(lastErr.localizedDescription)
        }
        return succeeded
    }

    @discardableResult
    func discardFailedOutbox(id: String) async -> Bool {
        do {
            _ = try await client.discardOutbox(outboxId: id)
            outboxItems.removeAll { $0.id == id }
            if selectedOutboxId == id {
                selectedOutboxId = outboxItems.first?.id
            }
            await refreshCounts()
            showActionToast(
                OutboxRecoveryL10n.string("outbox.recovery.toast.discarded", localeCode: effectiveLocaleCode)
            )
            return true
        } catch {
            showError(error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func restoreFailedOutboxToDraft(id: String) async -> Bool {
        do {
            let payload = try await client.getOutboxRequest(outboxId: id)
            let req = payload.request
            let targetAccountId = req.accountId.isEmpty ? preferredAccountId : req.accountId
            _ = try await client.saveDraft(
                accountId: targetAccountId,
                replaceUid: req.draftUid,
                to: req.to,
                cc: req.cc,
                bcc: req.bcc,
                subject: req.subject,
                textBody: req.textBody
            )
            _ = try? await client.discardOutbox(outboxId: id)
            await refreshOutboxWithFailures()
            await refreshCounts()
            showActionToast(
                OutboxRecoveryL10n.string("outbox.recovery.toast.restored_draft", localeCode: effectiveLocaleCode)
            )
            return true
        } catch {
            showError(error.localizedDescription)
            return false
        }
    }
}
