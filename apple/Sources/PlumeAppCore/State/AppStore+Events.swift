import AppKit
import Foundation
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

package extension AppStore {
    func startEventLoop() {
        eventTask?.cancel()
        let apiClient = self.client
        eventTask = Task { [weak self] in
            let stream = await apiClient.subscribeEvents()
            for await event in stream {
                guard let self, !Task.isCancelled else { break }
                self.handleEvent(event)
            }
        }
    }

    func handleEvent(_ event: DaemonEvent) {
        switch event {
        case .countsUpdated(let unread, let counts):
            totalUnread = unread
            smartCounts = counts
            updateDockBadge(unread)
        case .verificationCodeDetected(let record):
            otpRecords.removeAll { $0.messageId == record.messageId }
            otpRecords.insert(record, at: 0)
            if let idx = messages.firstIndex(where: { $0.id == record.messageId }) {
                messages[idx].otpCode = record.code
                if let svc = record.service, !svc.isEmpty {
                    messages[idx].otpService = svc
                }
                let src = messages[idx].categorySource
                if src == nil || src == "" || src == "rule" {
                    messages[idx].category = .primary
                }
            }
            if selectedDetail?.summary.id == record.messageId {
                selectedDetail?.summary.otpCode = record.code
                if let svc = record.service, !svc.isEmpty {
                    selectedDetail?.summary.otpService = svc
                }
                let src = selectedDetail?.summary.categorySource
                if src == nil || src == "" || src == "rule" {
                    selectedDetail?.summary.category = .primary
                }
            }
            if settings.autoCopyOtp {
                copyOtp(record.code)
            }
            if settings.notificationsEnabled {
                NotificationService.shared.notifyOtp(
                    code: record.code,
                    service: record.service,
                    subject: record.subject,
                    messageId: record.messageId,
                    localeCode: effectiveLocaleCode,
                    accountId: record.accountId,
                    senderAddress: record.from.address,
                    category: .primary
                )
            }
            let otpDemoActive = isDemoMode || launchDemoMode
            let otpSenderIsVip = isSenderVip(address: record.from.address)
            let otpWebhookEvent = WebhookEventPayload(
                kind: .otpDetected,
                messageId: record.messageId,
                accountId: record.accountId,
                senderName: record.from.displayLabel,
                senderAddress: record.from.address,
                subject: record.subject,
                snippet: "",
                category: .primary,
                isVip: otpSenderIsVip,
                otpCode: record.code,
                otpService: record.service,
                timestamp: record.dateTs
            )
            Task { @MainActor in
                await WebhookNotifierService.shared.dispatchEvent(otpWebhookEvent, isDemo: otpDemoActive)
            }
        case .newMessage(let msg):
            let isVipSender = msg.isVip || isSenderVip(address: msg.from.address)
            if settings.notificationsEnabled && msg.otpCode == nil {
                NotificationService.shared.notifyNewMail(
                    messageId: msg.id,
                    from: msg.from.displayLabel,
                    subject: msg.subject,
                    snippet: msg.snippet,
                    isVip: isVipSender,
                    isOtp: false,
                    accountId: msg.accountId,
                    senderAddress: msg.from.address,
                    category: msg.category,
                    localeCode: effectiveLocaleCode
                )
            }
            if msg.otpCode == nil {
                let msgDemoActive = isDemoMode || launchDemoMode
                let msgWebhookEvent = WebhookEventPayload(
                    kind: isVipSender ? .vipMessage : .newMessage,
                    messageId: msg.id,
                    accountId: msg.accountId,
                    senderName: msg.from.displayLabel,
                    senderAddress: msg.from.address,
                    subject: msg.subject,
                    snippet: msg.snippet,
                    category: msg.category,
                    isVip: isVipSender,
                    otpCode: nil,
                    otpService: nil,
                    timestamp: msg.dateTs
                )
                Task { @MainActor in
                    await WebhookNotifierService.shared.dispatchEvent(msgWebhookEvent, isDemo: msgDemoActive)
                }
            }
            Task {
                await refreshCounts()
                await loadMessages()
                await loadScreenerPending()
            }
        case .outboxUpdated(let item):
            if case .smart(.scheduled) = selection {
                if !OutboxQueuePartition.isVisibleStatus(item.status) {
                    outboxItems.removeAll { $0.id == item.id }
                } else if let idx = outboxItems.firstIndex(where: { $0.id == item.id }) {
                    outboxItems[idx] = item
                    outboxItems = OutboxQueuePartition.partition(outboxItems).allVisible
                } else {
                    outboxItems = OutboxQueuePartition.partition([item] + outboxItems).allVisible
                }
                if let sel = selectedOutboxId, !outboxItems.contains(where: { $0.id == sel }) {
                    selectedOutboxId = outboxItems.first?.id
                }
            } else if let idx = outboxItems.firstIndex(where: { $0.id == item.id }) {
                outboxItems[idx] = item
            } else {
                outboxItems.insert(item, at: 0)
            }
        case .offlineQueueUpdated(let snapshot):
            offlineQueueGeneration += 1
            offlineQueue = snapshot
        case .tempMailReceived(let aliasId, let msg):
            if selectedTempAliasId == aliasId {
                tempMessages.insert(msg, at: 0)
            }
            if let code = msg.otpCode, settings.autoCopyOtp {
                copyOtp(code)
            }
        case .accountStateChanged(let accountId, let state, let error):
            if let idx = accounts.firstIndex(where: { $0.id == accountId }) {
                accounts[idx].state = state
                accounts[idx].lastError = error
            }
            if state == .syncing {
                syncDismissTask?.cancel()
                syncDismissTask = nil
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
                    syncingAccountIds.insert(accountId)
                    if !isBatchSyncingAll, syncActivity == nil || syncActivity?.phase != .syncing {
                        syncActivity = SyncActivityState(
                            phase: .syncing,
                            accountId: accountId,
                            accountLabel: accounts.first(where: { $0.id == accountId })?.displayName,
                            currentFolderLabel: nil,
                            completedSteps: 0,
                            totalSteps: 0,
                            progressFraction: 0,
                            newMessagesCount: 0
                        )
                    }
                }
            } else if state == .connected || state == .error {
                if !isBatchSyncingAll || !batchTargetAccountIds.contains(accountId) {
                    syncingAccountIds.remove(accountId)
                }
                if state == .connected && !isBatchSyncingAll {
                    Task { await loadMessages() }
                }
            }
        case .syncProgress(let accountId, let folder, let synced, let folderDisplayName, let completedFolders, let totalFolders, let phase):
            guard phase != "finished" else { break }

            if isBatchSyncingAll {
                if batchTargetAccountIds.contains(accountId),
                   let total = totalFolders, total > 0 {
                    let completed = completedFolders ?? 0
                    let computedFraction = phase == "syncing_folder"
                        ? min(0.96, (Double(completed) + 0.3) / Double(total))
                        : min(1.0, Double(completed) / Double(total))
                    batchAccountProgress[accountId] = max(batchAccountProgress[accountId] ?? 0, computedFraction)
                    let avgFraction = batchAccountProgress.values.reduce(0, +) / Double(max(batchTargetAccountIds.count, 1))
                    PlumeMotion.perform(Animation.easeOut(duration: 0.22), reduceMotion: shouldReduceMotion) {
                        if var current = syncActivity, current.phase == .syncing {
                            current.progressFraction = max(current.progressFraction, min(0.98, avgFraction))
                            syncActivity = current
                        }
                    }
                }
                break
            }

            // Ignore late trailing folder_done events that arrive after the RPC already settled.
            if !syncingAccountIds.contains(accountId),
               let currentPhase = syncActivity?.phase,
               currentPhase != .syncing {
                break
            }

            let total = totalFolders ?? syncActivity?.totalSteps ?? 0
            let completed = completedFolders ?? syncActivity?.completedSteps ?? 0
            let computedFraction: Double
            if total > 0 {
                if phase == "syncing_folder" {
                    computedFraction = min(0.96, (Double(completed) + 0.3) / Double(total))
                } else {
                    computedFraction = min(1.0, Double(completed) / Double(total))
                }
            } else {
                computedFraction = 0
            }

            let acctLabel = accounts.first(where: { $0.id == accountId })?.displayName
            let folderLabel = resolvedSyncFolderLabel(
                accountId: accountId,
                folderPath: folder,
                fallbackDisplayName: folderDisplayName
            )
            let sameAccount = syncActivity?.accountId == accountId && syncActivity?.phase == .syncing
            let nextFraction = sameAccount ? max(syncActivity?.progressFraction ?? 0, computedFraction) : computedFraction
            syncDismissTask?.cancel()
            syncDismissTask = nil
            PlumeMotion.perform(Animation.easeOut(duration: 0.22), reduceMotion: shouldReduceMotion) {
                syncingAccountIds.insert(accountId)
                syncActivity = SyncActivityState(
                    phase: .syncing,
                    accountId: accountId,
                    accountLabel: acctLabel,
                    currentFolderLabel: folderLabel,
                    completedSteps: completed,
                    totalSteps: total,
                    progressFraction: nextFraction,
                    newMessagesCount: max(sameAccount ? (syncActivity?.newMessagesCount ?? 0) : 0, synced)
                )
            }
        case .snoozeExpired(let messageId, _, let subject):
            let resolvedSubject = subject ?? messages.first(where: { $0.id == messageId })?.subject
            NotificationService.shared.notifySnoozeExpired(
                messageId: messageId,
                subject: resolvedSubject,
                localeCode: effectiveLocaleCode
            )
            Task {
                await refreshCounts()
                await loadMessages(preservingMessageId: selectedMessageId)
            }
        case .followUpDue(let messageId, _, let subject):
            NotificationService.shared.notifyFollowUpDue(
                messageId: messageId,
                subject: subject,
                localeCode: effectiveLocaleCode
            )
            Task {
                await refreshCounts()
                await loadMessages(preservingMessageId: selectedMessageId)
            }
        case .messageUpdated(let messageId, _):
            Task {
                await refreshCounts()
                // When viewing an unread-only list or `is:unread` search, avoid reloading
                // in response to our own read-state update on the currently open message —
                // otherwise the message vanishes mid-read and auto-selection cascades
                // through every unread email in the list.
                if isUnreadFilterActive && messageId == selectedMessageId {
                    return
                }
                await loadMessages()
            }
        case .aiStreamDelta(let streamId, let messageId, let kind, let delta):
            if kind == "summarize" {
                guard activeSummaryStreamId == streamId, selectedMessageId == messageId else { break }
                ReaderAiStreamReasoningHub.shared.markSummaryReasoningPhaseEnded(
                    streamId: streamId,
                    messageId: messageId
                )
                streamingSummaryRawText.append(delta)
                let parsed = AiStreamingSummaryParser.parse(streamingSummaryRawText)
                if !parsed.tldr.isEmpty || !parsed.bulletPoints.isEmpty {
                    aiSummary = parsed
                }
            } else if kind == "summarize_reasoning" {
                guard activeSummaryStreamId == streamId, selectedMessageId == messageId else { break }
                ReaderAiStreamReasoningHub.shared.appendSummaryReasoning(
                    streamId: streamId,
                    messageId: messageId,
                    delta: delta
                )
            } else if kind == "draft_reply" {
                ReaderAiStreamReasoningHub.shared.markDraftReasoningPhaseEnded(
                    streamId: streamId,
                    messageId: messageId
                )
                if QuickReplyAiStreamHub.shared.handleDelta(streamId: streamId, delta: delta) {
                    break
                }
                guard activeDraftStreamId == streamId, !draftStreamYieldedToUser else { break }
                if composeState.body != lastStreamedDraftBody {
                    notifyUserEditedDraftBody()
                    break
                }
                composeState.body.append(delta)
                lastStreamedDraftBody = composeState.body
            } else if kind == "draft_reply_reasoning" {
                ReaderAiStreamReasoningHub.shared.appendDraftReasoning(
                    streamId: streamId,
                    messageId: messageId,
                    delta: delta
                )
            } else if kind == "polish_text" {
                guard activePolishStreamId == streamId else { break }
                polishStreamRawText.append(delta)
                let parsed = ComposePolishStreamParser.parse(
                    polishStreamRawText,
                    includeSubject: polishStreamIncludeSubject
                )
                if let subj = parsed.subject, !subj.isEmpty {
                    polishPreviewSubject = subj
                }
                polishPreviewBody = parsed.body
            } else if kind == "translate" {
                handleTranslateStreamDelta(streamId: streamId, messageId: messageId, delta: delta)
            } else if kind == "translate_reasoning" {
                guard activeTranslateStreamId == streamId, selectedMessageId == messageId else { break }
                TranslationStreamReasoningHub.shared.appendReasoning(
                    streamId: streamId,
                    messageId: messageId,
                    delta: delta
                )
            } else if kind == "ask_inbox" {
                AskInboxStreamHub.shared.handleAnswerDelta(streamId: streamId, delta: delta)
            } else if kind == "ask_inbox_reasoning" {
                AskInboxStreamHub.shared.handleReasoningDelta(streamId: streamId, delta: delta)
            } else if kind == "complete_text" {
                AiCompleteStreamHub.shared.handleTextDelta(streamId: streamId, delta: delta)
            } else if kind == "complete_text_reasoning" {
                AiCompleteStreamHub.shared.handleReasoningDelta(streamId: streamId, delta: delta)
            } else if kind == "translate_batch_item" {
                InboxBatchTranslateStreamHub.shared.handleItemDelta(
                    streamId: streamId,
                    deltaJson: delta
                )
            } else if kind == "batch_analyze"
                || kind == "batch_analyze_reasoning"
                || kind == "batch_analyze_payload" {
                BatchAnalyzeStreamHub.shared.handleDelta(
                    streamId: streamId,
                    kind: kind,
                    delta: delta
                )
            }
        case .aiTranslateStreamCompleted(let streamId, let messageId, let translateResult):
            handleTranslateStreamCompleted(
                streamId: streamId,
                messageId: messageId,
                result: translateResult
            )
        case .aiAskStreamCompleted(let streamId, _, let result, let suggestedFollowUps, let reasoningSummary):
            AskInboxStreamHub.shared.handleCompleted(
                streamId: streamId,
                result: result,
                suggestedFollowUps: suggestedFollowUps,
                reasoningSummary: reasoningSummary
            )
        case .aiStreamCompleted(let streamId, let messageId, let kind, let summaryResult, let draftResult):
            if kind == "summarize" {
                ReaderAiStreamReasoningHub.shared.finishSummaryStream(
                    streamId: streamId,
                    messageId: messageId
                )
                guard activeSummaryStreamId == streamId, selectedMessageId == messageId else { break }
                if let summaryResult {
                    aiSummary = summaryResult
                } else if !streamingSummaryRawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    aiSummary = AiStreamingSummaryParser.parse(streamingSummaryRawText)
                }
                activeSummaryStreamId = nil
                aiLoading = false
            } else if kind == "draft_reply" {
                ReaderAiStreamReasoningHub.shared.finishDraftStream(
                    streamId: streamId,
                    messageId: messageId
                )
                if QuickReplyAiStreamHub.shared.handleCompleted(
                    streamId: streamId,
                    finalBody: draftResult?.body
                ) {
                    break
                }
                guard activeDraftStreamId == streamId else { break }
                if composeState.body != lastStreamedDraftBody {
                    notifyUserEditedDraftBody()
                    break
                }
                if !draftStreamYieldedToUser,
                   let finalBody = draftResult?.body,
                   !finalBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let withSig = ComposeSignatureHelper.applyInitialSignature(
                        body: finalBody,
                        signature: activeComposeSignature
                    )
                    composeState.body = withSig
                    lastStreamedDraftBody = withSig
                }
                activeDraftStreamId = nil
            } else if kind == "polish_text" {
                guard activePolishStreamId == streamId else { break }
                if let finalResult = draftResult {
                    if polishStreamIncludeSubject,
                       !finalResult.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        polishPreviewSubject = finalResult.subject
                    }
                    if !finalResult.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        polishPreviewBody = finalResult.body
                    }
                } else if !polishStreamRawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let parsed = ComposePolishStreamParser.parse(
                        polishStreamRawText,
                        includeSubject: polishStreamIncludeSubject
                    )
                    polishPreviewSubject = parsed.subject
                    polishPreviewBody = parsed.body
                }
                activePolishStreamId = nil
            } else if kind == "complete_text" {
                AiCompleteStreamHub.shared.handleCompleted(
                    streamId: streamId,
                    finalText: draftResult?.body
                )
            } else if kind == "translate_batch" {
                InboxBatchTranslateStreamHub.shared.handleCompleted(streamId: streamId)
            } else if kind == "batch_analyze" {
                BatchAnalyzeStreamHub.shared.handleCompleted(streamId: streamId, result: nil)
            }
        case .aiStreamError(let streamId, let messageId, let kind, let error, let canceled):
            if kind == "summarize" {
                ReaderAiStreamReasoningHub.shared.finishSummaryStream(
                    streamId: streamId,
                    messageId: messageId
                )
                guard activeSummaryStreamId == streamId, selectedMessageId == messageId else { break }
                activeSummaryStreamId = nil
                aiLoading = false
                if !canceled {
                    aiError = error
                }
            } else if kind == "draft_reply" {
                ReaderAiStreamReasoningHub.shared.finishDraftStream(
                    streamId: streamId,
                    messageId: messageId
                )
                if QuickReplyAiStreamHub.shared.handleError(
                    streamId: streamId,
                    error: error,
                    canceled: canceled
                ) {
                    break
                }
                guard activeDraftStreamId == streamId else { break }
                activeDraftStreamId = nil
                if !canceled {
                    draftStreamError = error
                    aiError = error
                    showError(error)
                }
            } else if kind == "polish_text" {
                guard activePolishStreamId == streamId else { break }
                activePolishStreamId = nil
                if !canceled {
                    polishStreamError = error
                }
            } else if kind == "translate" {
                handleTranslateStreamError(
                    streamId: streamId,
                    messageId: messageId,
                    error: error,
                    canceled: canceled
                )
            } else if kind == "ask_inbox" {
                AskInboxStreamHub.shared.handleError(
                    streamId: streamId,
                    error: error,
                    canceled: canceled
                )
            } else if kind == "complete_text" {
                AiCompleteStreamHub.shared.handleError(
                    streamId: streamId,
                    error: error,
                    canceled: canceled
                )
            } else if kind == "translate_batch" {
                InboxBatchTranslateStreamHub.shared.handleError(
                    streamId: streamId,
                    error: error,
                    canceled: canceled
                )
            } else if kind == "batch_analyze" {
                BatchAnalyzeStreamHub.shared.handleError(
                    streamId: streamId,
                    error: error,
                    canceled: canceled
                )
            }
        default:
            break
        }
    }

    private func resolvedSyncFolderLabel(accountId: String, folderPath: String, fallbackDisplayName: String?) -> String? {
        if let matched = folders.first(where: { $0.accountId == accountId && $0.path == folderPath }) {
            if let localized = matched.specialUse.localizedTitle(localeCode: effectiveLocaleCode) {
                return localized
            }
            return stripGmailPrefix(matched.displayName)
        }
        let raw = (fallbackDisplayName?.isEmpty == false ? fallbackDisplayName : nil) ?? folderPath
        let cleaned = stripGmailPrefix(raw)
        if cleaned.isEmpty { return nil }
        switch cleaned.lowercased() {
        case "inbox": return SpecialUse.inbox.localizedTitle(localeCode: effectiveLocaleCode) ?? cleaned
        case "starred": return SpecialUse.flagged.localizedTitle(localeCode: effectiveLocaleCode) ?? cleaned
        case "sent": return SpecialUse.sent.localizedTitle(localeCode: effectiveLocaleCode) ?? cleaned
        case "drafts": return SpecialUse.drafts.localizedTitle(localeCode: effectiveLocaleCode) ?? cleaned
        case "trash": return SpecialUse.trash.localizedTitle(localeCode: effectiveLocaleCode) ?? cleaned
        case "archive": return SpecialUse.archive.localizedTitle(localeCode: effectiveLocaleCode) ?? cleaned
        default: return cleaned
        }
    }

    private func stripGmailPrefix(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["[Gmail]/", "[gmail]/", "[Google Mail]/", "[google mail]/"] {
            if trimmed.hasPrefix(prefix) {
                let rest = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !rest.isEmpty { return rest }
            }
        }
        return trimmed
    }
}
