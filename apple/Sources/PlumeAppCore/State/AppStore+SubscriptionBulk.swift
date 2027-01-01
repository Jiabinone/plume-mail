import Foundation
import PlumeClient
import PlumeModels
import PlumeReaderKit

package extension AppStore {
    @discardableResult
    func batchArchiveSubscriptionSenders(_ senderAddrs: [String]) async -> SubscriptionBulkActionResult {
        let targets = deduplicatedAddresses(senderAddrs)
        guard !targets.isEmpty, isUnsubscribingSender == nil else {
            return SubscriptionBulkActionResult(processedCount: 0, failedCount: 0, archivedMessagesTotal: 0)
        }

        isUnsubscribingSender = "__bulk__"
        defer { isUnsubscribingSender = nil }

        var processedCount = 0
        var failedCount = 0
        var archivedTotal: UInt64 = 0

        for addr in targets {
            do {
                let res = try await client.archiveSubscriptionSender(senderAddr: addr)
                processedCount += 1
                archivedTotal &+= res.archivedCount
            } catch {
                failedCount += 1
            }
        }

        async let subsTask: Void = loadSubscriptions()
        async let countsTask: Void = refreshCounts()
        _ = await (subsTask, countsTask)

        let locale = effectiveLocaleCode
        if failedCount > 0 {
            showActionToast(
                SubscriptionBulkCleanupL10n.formatted(
                    "subs_bulk.toast.batch_partial_failed",
                    localeCode: locale,
                    Int64(processedCount),
                    Int64(failedCount)
                )
            )
        } else if archivedTotal > 0 {
            showActionToast(
                SubscriptionBulkCleanupL10n.formatted(
                    "subs_bulk.toast.batch_archived",
                    localeCode: locale,
                    Int64(archivedTotal),
                    Int64(processedCount)
                )
            )
        } else {
            showActionToast(
                SubscriptionBulkCleanupL10n.formatted(
                    "subs_bulk.toast.batch_archived_none",
                    localeCode: locale,
                    Int64(processedCount)
                )
            )
        }

        return SubscriptionBulkActionResult(
            processedCount: processedCount,
            failedCount: failedCount,
            archivedMessagesTotal: archivedTotal
        )
    }

    @discardableResult
    func batchUnsubscribeSubscriptionSenders(
        _ senders: [SubscriptionSenderSummary],
        archiveExisting: Bool
    ) async -> SubscriptionBulkActionResult {
        let targets = deduplicatedSenders(senders)
        guard !targets.isEmpty, isUnsubscribingSender == nil else {
            return SubscriptionBulkActionResult(processedCount: 0, failedCount: 0, archivedMessagesTotal: 0)
        }

        isUnsubscribingSender = "__bulk__"
        defer { isUnsubscribingSender = nil }

        var processedCount = 0
        var failedCount = 0
        var archivedTotal: UInt64 = 0
        var silentCount = 0
        var manualCount = 0

        for sender in targets {
            do {
                let res = try await client.unsubscribeSender(
                    senderAddr: sender.senderAddr,
                    messageId: sender.latestMessageId,
                    archiveExisting: archiveExisting
                )
                processedCount += 1
                archivedTotal &+= res.archivedCount
                if res.status == "open_url" || res.status == "open_mailto" {
                    manualCount += 1
                } else {
                    silentCount += 1
                }
            } catch {
                failedCount += 1
            }
        }

        async let subsTask: Void = loadSubscriptions()
        async let countsTask: Void = refreshCounts()
        async let prefsTask = client.listSenderPreferences()
        _ = await (subsTask, countsTask)
        if let loadedPrefs = try? await prefsTask {
            replaceSenderPreferences(loadedPrefs)
        }

        let locale = effectiveLocaleCode
        if failedCount > 0 {
            showActionToast(
                SubscriptionBulkCleanupL10n.formatted(
                    "subs_bulk.toast.batch_partial_failed",
                    localeCode: locale,
                    Int64(processedCount),
                    Int64(failedCount)
                )
            )
        } else if manualCount > 0 {
            showActionToast(
                SubscriptionBulkCleanupL10n.formatted(
                    "subs_bulk.toast.batch_unsubscribed_with_manual",
                    localeCode: locale,
                    Int64(processedCount),
                    Int64(manualCount),
                    Int64(archivedTotal)
                )
            )
        } else {
            showActionToast(
                SubscriptionBulkCleanupL10n.formatted(
                    "subs_bulk.toast.batch_unsubscribed",
                    localeCode: locale,
                    Int64(processedCount),
                    Int64(archivedTotal)
                )
            )
        }

        return SubscriptionBulkActionResult(
            processedCount: processedCount,
            failedCount: failedCount,
            archivedMessagesTotal: archivedTotal,
            silentUnsubscribedCount: silentCount,
            manualActionCount: manualCount
        )
    }

    func hasAutoArchiveRuleForSubscriptionSender(_ sender: SubscriptionSenderSummary) -> Bool {
        SubscriptionHubFilterEngine.existingAutoArchiveRule(
            for: sender.senderAddr,
            in: mailRules
        ) != nil
    }

    func createAutoArchiveRuleForSubscriptionSender(_ sender: SubscriptionSenderSummary) async {
        if mailRules.isEmpty, let refreshed = try? await client.listMailRules() {
            mailRules = refreshed
        }

        let locale = effectiveLocaleCode
        if SubscriptionHubFilterEngine.existingAutoArchiveRule(for: sender.senderAddr, in: mailRules) != nil {
            showActionToast(
                SubscriptionBulkCleanupL10n.formatted(
                    "subs_bulk.toast.rule_already_exists",
                    localeCode: locale,
                    sender.displayName
                )
            )
            return
        }

        let nextPriority = (mailRules.map(\.priority).max() ?? 0) + 10
        let draft = SubscriptionHubFilterEngine.makeAutoArchiveRule(
            for: sender,
            priority: nextPriority,
            localeCode: locale
        )

        do {
            let saved = try await client.upsertMailRule(draft)
            if let refreshed = try? await client.listMailRules() {
                mailRules = refreshed
            } else if let idx = mailRules.firstIndex(where: { $0.id == saved.id }) {
                mailRules[idx] = saved
            } else {
                mailRules.append(saved)
            }
            showActionToast(
                SubscriptionBulkCleanupL10n.formatted(
                    "subs_bulk.toast.rule_created",
                    localeCode: locale,
                    sender.displayName
                )
            )
        } catch {
            showError(error.localizedDescription)
        }
    }

    private func deduplicatedAddresses(_ addresses: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for raw in addresses {
            let norm = SenderPreference.normalizedAddress(raw)
            guard !norm.isEmpty, seen.insert(norm).inserted else { continue }
            result.append(raw)
        }
        return result
    }

    private func deduplicatedSenders(_ senders: [SubscriptionSenderSummary]) -> [SubscriptionSenderSummary] {
        var seen: Set<String> = []
        var result: [SubscriptionSenderSummary] = []
        for sender in senders {
            let norm = SenderPreference.normalizedAddress(sender.senderAddr)
            guard !norm.isEmpty, seen.insert(norm).inserted else { continue }
            result.append(sender)
        }
        return result
    }
}
