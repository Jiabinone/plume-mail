import AppKit
import Foundation
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import PlumeTriageKit
import SwiftUI

package extension AppStore {
    func selectSingleMessage(_ id: String?) {
        if id != selectedMessageId {
            pendingMarkReadTask?.cancel()
            pendingMarkReadTask = nil
            pendingMarkReadMessageId = nil
        }
        selectedMessageId = id
        selectedMessageIds = id.map { [$0] } ?? []
    }

    func syncSelectionFromMultiSelect(_ ids: Set<String>) {
        if ids.count == 1, let only = ids.first {
            if suppressNextMultiSelectLoadForId == only {
                suppressNextMultiSelectLoadForId = nil
                return
            }
            if selectedMessageId != only {
                selectedMessageId = only
            }
            Task { await loadMessageDetail(id: only, allowRemote: false) }
        } else if ids.isEmpty {
            // Preserve an active out-of-list thread sibling (e.g. Sent/Archive message opened from ThreadTimelineView)
            // when SwiftUI's List reconciles an unknown selection back to empty.
            if let currentId = selectedMessageId,
               !messages.contains(where: { $0.id == currentId }),
               threadMessages.contains(where: { $0.id == currentId }) {
                return
            }
            pendingMarkReadTask?.cancel()
            pendingMarkReadTask = nil
            pendingMarkReadMessageId = nil
            selectedMessageId = nil
            selectedDetail = nil
            threadMessages = []
        } else {
            // Multiple messages selected: clear single-message detail so shortcuts never target a stale hidden email.
            pendingMarkReadTask?.cancel()
            pendingMarkReadTask = nil
            pendingMarkReadMessageId = nil
            selectedMessageId = nil
            selectedDetail = nil
            threadMessages = []
        }
    }

    private func shouldResetUnreadFilter(for selection: SidebarSelection) -> Bool {
        switch selection {
        case .smart(let sf):
            switch sf {
            case .drafts, .sent, .trash, .archive, .scheduled, .subscriptions, .attachments, .tempMail:
                return true
            default:
                return false
            }
        case .folder(let accountId, let path, _):
            if let folder = folders.first(where: { $0.accountId == accountId && $0.path == path }) {
                switch folder.specialUse {
                case .drafts, .sent, .trash, .archive, .all:
                    return true
                default:
                    return false
                }
            }
            let lower = path.lowercased()
            return lower.contains("draft")
                || lower.contains("sent")
                || lower.contains("trash")
                || lower.contains("deleted")
                || lower.contains("bin")
                || lower.contains("archive")
        case .label:
            return false
        }
    }

    func selectSidebar(_ newSelection: SidebarSelection) {
        let hadSearch = !searchText.isEmpty || remoteSearch
        let previousUnreadOnly = unreadOnly
        activeSavedSearchId = nil
        pinnedMessageIdForNextLoad = nil
        searchText = ""
        remoteSearch = false
        invalidateAiSearchExplanation(bumpGeneration: true)
        if shouldResetUnreadFilter(for: newSelection) {
            unreadOnly = false
        }
        let changedSelection = selection != newSelection
        if changedSelection {
            pendingMarkReadTask?.cancel()
            pendingMarkReadTask = nil
            pendingMarkReadMessageId = nil
        }
        selection = newSelection
        if !changedSelection && (hadSearch || previousUnreadOnly != unreadOnly) {
            Task { await loadMessages() }
        }
    }

    func consumeSuppressedSelectionReload() -> Bool {
        guard suppressNextSelectionReload else { return false }
        suppressNextSelectionReload = false
        return true
    }

    func openMessageById(_ messageId: String) async {
        let detail = try? await client.readMessage(id: messageId, allowRemote: false)
        let targetSelection: SidebarSelection
        switch MessageSidebarRouter.destination(for: detail?.summary, folders: folders) {
        case .smart(let sf):
            if sf == .unifiedInbox {
                inboxTriageFilter = .all
            }
            targetSelection = .smart(sf)
        case .folder(let accountId, let path, let displayName):
            targetSelection = .folder(accountId: accountId, path: path, displayName: displayName)
        }

        activeSavedSearchId = nil
        unreadOnly = false
        searchText = ""
        remoteSearch = false
        invalidateAiSearchExplanation(bumpGeneration: true)
        pinnedMessageIdForNextLoad = messageId
        if selection != targetSelection {
            suppressNextSelectionReload = true
            selection = targetSelection
        }
        selectSingleMessage(messageId)
        await loadMessages(preservingMessageId: messageId)
        if selectedMessageId == messageId && selectedDetail?.summary.id != messageId {
            if let detail {
                selectedDetail = detail
            } else {
                await loadMessageDetail(id: messageId, allowRemote: false)
            }
        }
    }

    func openMessageInInbox(id: String) {
        activeSavedSearchId = nil
        searchText = ""
        remoteSearch = false
        invalidateAiSearchExplanation(bumpGeneration: true)
        unreadOnly = false
        pinnedMessageIdForNextLoad = id
        inboxTriageFilter = .all
        if selection != .smart(.unifiedInbox) {
            suppressNextSelectionReload = true
            selection = .smart(.unifiedInbox)
        }
        selectSingleMessage(id)
        Task {
            await loadMessages(preservingMessageId: id)
            if selectedMessageId == id && selectedDetail?.summary.id != id {
                await loadMessageDetail(id: id, allowRemote: false)
            }
        }
    }

    func loadMessages(
        preservingMessageId: String? = nil,
        automaticallySelectMessage: Bool = true
    ) async {
        loadMessagesGeneration += 1
        let generation = loadMessagesGeneration
        let targetSelection = selection
        let targetSearch = searchText
        let targetRemoteSearch = remoteSearch
        let targetUnreadOnly = unreadOnly
        let targetInboxTriageFilter = inboxTriageFilter

        isLoadingMessages = true
        defer {
            if generation == loadMessagesGeneration {
                isLoadingMessages = false
            }
        }
        do {
            var fetchedMessages: [MessageSummary] = []
            var fetchedOutbox: [OutboxItem]? = nil
            var fetchedAliases: [TempAlias]? = nil
            let initialAliasId = selectedTempAliasId
            let initialAliases = tempAliases

            if !targetSearch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let accountFilter: String? = if case .folder(let aid, _, _) = targetSelection { aid } else { nil }
                let rawResults = try await client.searchMessages(query: targetSearch, accountId: accountFilter, remote: targetRemoteSearch)
                fetchedMessages = MessageDateGroup.filterMessages(rawResults, unreadOnly: targetUnreadOnly)
            } else {
                switch targetSelection {
                case .smart(let sf):
                    if sf == .scheduled {
                        let rawOutbox = try await client.listOutbox(pendingOnly: false)
                        fetchedOutbox = OutboxQueuePartition.partition(rawOutbox).allVisible
                    } else if sf == .subscriptions {
                        isLoadingSubscriptions = true
                        defer {
                            if generation == loadMessagesGeneration {
                                isLoadingSubscriptions = false
                            }
                        }
                        let fetchedSubs = try await client.listSubscriptions()
                        guard generation == loadMessagesGeneration else { return }
                        subscriptions = fetchedSubs
                        if let sel = selectedSubscriptionSender,
                           !subscriptions.contains(where: { $0.senderAddr == sel }) {
                            selectedSubscriptionSender = subscriptions.first?.senderAddr
                        } else if selectedSubscriptionSender == nil {
                            selectedSubscriptionSender = subscriptions.first?.senderAddr
                        }
                        return
                    } else if sf == .attachments {
                        selectedMessageId = nil
                        selectedMessageIds = []
                        selectedDetail = nil
                        threadMessages = []
                        return
                    } else if sf == .tempMail {
                        fetchedAliases = try await client.listTempAliases()
                    } else {
                        let categoryFilter = (sf == .unifiedInbox) ? targetInboxTriageFilter.rpcCategoryFilter : nil
                        fetchedMessages = try await client.listMessages(
                            smartFolder: sf,
                            unreadOnly: targetUnreadOnly,
                            categoryFilter: categoryFilter,
                            limit: 80
                        )
                    }
                case .folder(let accountId, let path, _):
                    fetchedMessages = try await client.listMessages(accountId: accountId, folder: path, unreadOnly: targetUnreadOnly, limit: 80)
                case .label(let labelId):
                    fetchedMessages = try await client.listMessages(unreadOnly: targetUnreadOnly, labelId: labelId, limit: 80)
                }
            }

            guard generation == loadMessagesGeneration, selection == targetSelection else { return }

            if let fetchedOutbox {
                outboxItems = fetchedOutbox
                if let sel = selectedOutboxId, !outboxItems.contains(where: { $0.id == sel }) {
                    selectedOutboxId = outboxItems.first?.id
                } else if selectedOutboxId == nil {
                    selectedOutboxId = outboxItems.first?.id
                }
            }
            if let fetchedAliases {
                let selectionUnchanged = selectedTempAliasId == initialAliasId
                if applyTempAliases(fetchedAliases, replacing: initialAliases),
                   selectionUnchanged, let aliasId = selectedTempAliasId {
                    await selectTempAlias(aliasId, loadGeneration: generation)
                    guard generation == loadMessagesGeneration, selection == targetSelection else { return }
                }
            }
            messages = fetchedMessages

            let validIds = Set(messages.map(\.id))
            let preserveId = preservingMessageId ?? pinnedMessageIdForNextLoad
            let pruned = selectedMessageIds.intersection(validIds)
            if let preserveId {
                pinnedMessageIdForNextLoad = nil
                selectSingleMessage(preserveId)
            } else if !pruned.isEmpty {
                selectedMessageIds = pruned
                if pruned.count == 1 {
                    selectedMessageId = pruned.first
                } else {
                    selectedMessageId = nil
                    selectedDetail = nil
                    threadMessages = []
                }
            } else if let sel = selectedMessageId, validIds.contains(sel) {
                selectedMessageIds = [sel]
            } else if !automaticallySelectMessage {
                selectSingleMessage(nil)
            } else if targetSelection == .smart(.followUp),
                      let preferred = FollowUpRadarEngine.preferredInitialSelection(in: messages) {
                selectSingleMessage(preferred.id)
            } else {
                selectSingleMessage(messages.first?.id)
            }

            if let mid = selectedMessageId {
                let keepRemote = (selectedDetail?.summary.id == mid) ? (selectedDetail?.remoteAllowed ?? false) : false
                await loadMessageDetail(id: mid, allowRemote: keepRemote)
            } else if selectedMessageIds.isEmpty {
                selectedDetail = nil
                threadMessages = []
            }
        } catch {
            if generation == loadMessagesGeneration {
                statusError = error.localizedDescription
                if isConnected {
                    showError(error.localizedDescription)
                }
            }
        }
    }

    private func applyOptimisticRead(for summary: MessageSummary) {
        var readSummary = summary
        readSummary.isRead = true
        replaceMessage(readSummary)
        recentUnreadMessages.removeAll { $0.id == summary.id }
        if let fIdx = folders.firstIndex(where: { $0.accountId == summary.accountId && $0.path == summary.folderPath }) {
            if folders[fIdx].unreadCount > 0 {
                folders[fIdx].unreadCount -= 1
            }
            if folders[fIdx].specialUse == .inbox && smartCounts.unifiedInbox > 0 {
                smartCounts.unifiedInbox -= 1
            }
        } else if summary.folderPath.lowercased() == "inbox", smartCounts.unifiedInbox > 0 {
            smartCounts.unifiedInbox -= 1
        }
        if let aIdx = accounts.firstIndex(where: { $0.id == summary.accountId }), accounts[aIdx].unreadCount > 0 {
            accounts[aIdx].unreadCount -= 1
        }
        if totalUnread > 0 {
            totalUnread -= 1
            updateDockBadge(totalUnread)
        }
    }

    private func sendReadFlagInBackground(for unreadSummary: MessageSummary) {
        let messageId = unreadSummary.id
        Task { [weak self] in
            guard let self else { return }
            do {
                let updated = try await self.client.setFlags(messageId: messageId, read: true)
                self.replaceMessage(updated)
                await self.refreshCounts()
            } catch {
                var reverted = unreadSummary
                reverted.isRead = false
                self.replaceMessage(reverted)
                await self.refreshCounts()
                self.showError(error.localizedDescription)
            }
        }
    }

    private func scheduleAutoMarkReadIfNeeded(for unreadSummary: MessageSummary) {
        guard !unreadSummary.isRead else { return }
        switch markAsReadDelay {
        case .manual:
            return
        case .immediate:
            applyOptimisticRead(for: unreadSummary)
            sendReadFlagInBackground(for: unreadSummary)
        case .short, .medium:
            guard let delayNanos = markAsReadDelay.nanoseconds, delayNanos > 0 else {
                applyOptimisticRead(for: unreadSummary)
                sendReadFlagInBackground(for: unreadSummary)
                return
            }
            let messageId = unreadSummary.id
            if pendingMarkReadMessageId == messageId, pendingMarkReadTask != nil {
                return
            }
            pendingMarkReadTask?.cancel()
            pendingMarkReadMessageId = messageId
            pendingMarkReadTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: delayNanos)
                guard let self, !Task.isCancelled else { return }
                defer {
                    if self.pendingMarkReadMessageId == messageId {
                        self.pendingMarkReadTask = nil
                        self.pendingMarkReadMessageId = nil
                    }
                }
                let isStillSelected = (self.selectedMessageIds == [messageId])
                    || (self.selectedDetail?.summary.id == messageId && self.selectedMessageId == messageId)
                guard isStillSelected else { return }
                let latestSummary = self.messages.first(where: { $0.id == messageId })
                    ?? (self.selectedDetail?.summary.id == messageId ? self.selectedDetail?.summary : nil)
                guard let current = latestSummary, !current.isRead else { return }
                self.applyOptimisticRead(for: current)
                self.sendReadFlagInBackground(for: current)
            }
        }
    }

    func loadMessageDetail(id: String, allowRemote: Bool) async {
        loadMessageDetailGeneration += 1
        let generation = loadMessageDetailGeneration
        let switchedMessage = selectedDetail?.summary.id != id
        if pendingMarkReadMessageId != id {
            pendingMarkReadTask?.cancel()
            pendingMarkReadTask = nil
            pendingMarkReadMessageId = nil
        }
        autoSummarizeTask?.cancel()
        autoSummarizeTask = nil
        autoTranslateTask?.cancel()
        autoTranslateTask = nil
        if switchedMessage {
            cancelActiveSummaryStream()
            manuallyDismissedTranslationMessageId = nil
            PlumeMotion.perform(PlumeMotion.keyboard) {
                streamingSummaryRawText = ""
                aiSummary = nil
                aiTodos = []
                aiError = nil
                aiLoading = false
                showTranslationBar = false
                translationDisplayMode = .original
                activeTranslation = nil
                translationLoading = false
                translationError = nil
                pendingSystemTranslation = nil
            }
        }

        let cachedUnread = messages.first(where: { $0.id == id && !$0.isRead })
        if let unreadSummary = cachedUnread {
            scheduleAutoMarkReadIfNeeded(for: unreadSummary)
        }

        do {
            var detail = try await client.readMessage(id: id, allowRemote: allowRemote)
            guard generation == loadMessageDetailGeneration, selectedMessageId == id else { return }
            if markAsReadDelay == .immediate {
                if cachedUnread != nil {
                    detail.summary.isRead = true
                } else if !detail.summary.isRead {
                    let unreadSummary = detail.summary
                    detail.summary.isRead = true
                    applyOptimisticRead(for: unreadSummary)
                    sendReadFlagInBackground(for: unreadSummary)
                }
            } else if !detail.summary.isRead {
                scheduleAutoMarkReadIfNeeded(for: detail.summary)
            }
            selectedDetail = detail
            if !threadMessages.contains(where: { $0.threadId == detail.summary.threadId }) {
                threadMessages = []
            }
            let fetchedThread = (try? await client.getThread(messageId: id)) ?? []
            guard generation == loadMessageDetailGeneration, selectedMessageId == id else { return }
            threadMessages = fetchedThread
            if !detail.summary.isDraft,
               !showTranslationBar,
               generation == loadMessageDetailGeneration,
               selectedMessageId == id {
                let sample = detail.summary.subject + "\n" + (detail.textBody.isEmpty ? (detail.sanitizedHtml ?? "") : detail.textBody)
                let nativeTarget = defaultTranslationTarget
                let senderPref = senderPreference(for: detail.summary.from.address)
                SenderLanguageProfileStore.shared.configureDemoModeIfNeeded(
                    isDemo: isDemoMode || launchDemoMode,
                    localeCode: effectiveLocaleCode
                )
                let senderProfile = SenderLanguageProfileStore.shared.profile(for: detail.summary.from.address)
                let effectiveGlobalAutoTranslate = autoTranslateForeignEmails
                    || (senderPref?.autoTranslate == nil && senderProfile.autoTranslateForeign)
                let resolved = SenderPreferenceResolver.resolve(
                    senderPreference: senderPref,
                    globalAutoTranslateForeign: effectiveGlobalAutoTranslate,
                    globalEngine: preferredTranslationEngine,
                    textSample: sample,
                    nativeTarget: nativeTarget,
                    sessionManualAutoTranslate: manuallyDismissedTranslationMessageId == id ? false : nil
                )
                if resolved.shouldAutoTranslate {
                    let preferredTarget = senderProfile.resolvedTargetLanguage ?? resolved.targetLanguage
                    let preferredTone = senderProfile.translationTone.mappedTranslationTone
                    autoTranslateTask = Task { [weak self] in
                        defer {
                            if let self, !Task.isCancelled, self.loadMessageDetailGeneration == generation {
                                self.autoTranslateTask = nil
                            }
                        }
                        try? await Task.sleep(nanoseconds: 180_000_000)
                        guard let self,
                              !Task.isCancelled,
                              self.loadMessageDetailGeneration == generation,
                              self.selectedMessageId == id,
                              !self.showTranslationBar,
                              let currentDetail = self.selectedDetail,
                              currentDetail.summary.id == id else {
                            return
                        }
                        self.translationDisplayMode = resolved.displayMode
                        await self.requestTranslation(
                            for: currentDetail,
                            target: preferredTarget,
                            engine: resolved.engine,
                            toneOverride: preferredTone
                        )
                    }
                }
            }
            if settings.ai.enabled,
               settings.ai.autoSummarize,
               !detail.summary.isDraft,
               aiSummary == nil,
               generation == loadMessageDetailGeneration,
               selectedMessageId == id {
                let delayNs = autoSummarizeDelayNanoseconds
                autoSummarizeTask = Task { [weak self] in
                    defer {
                        if let self, !Task.isCancelled, self.loadMessageDetailGeneration == generation {
                            self.autoSummarizeTask = nil
                        }
                    }
                    try? await Task.sleep(nanoseconds: delayNs)
                    guard let self,
                          !Task.isCancelled,
                          self.loadMessageDetailGeneration == generation,
                          self.selectedMessageId == id,
                          self.settings.ai.enabled,
                          self.settings.ai.autoSummarize else {
                        return
                    }
                    PlumeMotion.perform(PlumeMotion.standard, reduceMotion: self.shouldReduceMotion) {
                        self.showAiPanel = true
                    }
                    await self.runAiSummarize(expectedMessageId: id)
                }
            }
        } catch {
            guard generation == loadMessageDetailGeneration, selectedMessageId == id else { return }
            statusError = error.localizedDescription
            if isConnected {
                showError(error.localizedDescription)
            }
        }
    }

    func copyOtp(_ code: String) {
        copyWithToast(value: code, label: l("toast.copied_otp"))
        NotificationService.shared.dismissOtpNotifications(forCode: code)
    }

    func pasteLatestOtpIntoActiveApp() async {
        let code = otpRecords.first?.code
            ?? tempMessages.first(where: { $0.otpCode != nil })?.otpCode
        guard let code, !code.isEmpty else {
            NSSound.beep()
            return
        }
        let result = await OtpAutoPasteService.shared.pasteCodeIntoActiveApp(
            code,
            restoreClipboard: true,
            waitForModifierRelease: true,
            initialDelayMs: 30
        )
        if result == .pasted {
            NotificationService.shared.dismissOtpNotifications(forCode: code)
        } else if result == .needsAccessibilityPermission {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(code, forType: .string)
            OtpAutoPasteService.shared.requestAccessibilityPrompt()
        }
    }

    func copyTempAlias(_ address: String) {
        copyWithToast(value: address, label: l("toast.copied_alias"))
    }

    func copyWithToast(value: String, label: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        presentToast(label: label, value: value)
    }

    func presentToast(label: String, value: String) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            copiedToastLabel = label
            copiedToastValue = value
        }
        copiedToastDismissTask?.cancel()
        copiedToastDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard let self, !Task.isCancelled else { return }
            defer { self.copiedToastDismissTask = nil }
            if self.copiedToastValue == value && self.copiedToastLabel == label {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: self.shouldReduceMotion) {
                    self.copiedToastLabel = nil
                    self.copiedToastValue = nil
                }
            }
        }
    }

    func selectNextMessage(delta: Int) {
        guard let nextId = navigationTarget(delta: delta) else { return }
        // Strictly 0ms keyboard selection (PlumeMotion.keyboard == nil)
        PlumeMotion.perform(PlumeMotion.keyboard) {
            selectSingleMessage(nextId)
        }
    }

    func replaceMessage(_ updated: MessageSummary) {
        if let idx = messages.firstIndex(where: { $0.id == updated.id }) {
            messages[idx] = updated
        }
        if let tIdx = threadMessages.firstIndex(where: { $0.id == updated.id }) {
            threadMessages[tIdx] = updated
        }
        if selectedDetail?.summary.id == updated.id {
            selectedDetail?.summary = updated
        }
    }

    func refreshCounts() async {
        async let statusTask = client.status()
        async let accountsTask = client.listAccounts()
        async let foldersTask = client.listFolders()
        async let labelsTask = client.listLabels()
        async let recentUnreadTask = client.listMessages(smartFolder: .unifiedInbox, unreadOnly: true, limit: 5)

        if let st = try? await statusTask {
            totalUnread = st.totalUnread
            smartCounts = st.smartCounts
            updateDockBadge(st.totalUnread)
        }
        if let updatedAccounts = try? await accountsTask {
            accounts = updatedAccounts
        }
        if let updatedFolders = try? await foldersTask {
            folders = updatedFolders
        }
        if let updatedLabels = try? await labelsTask {
            labels = updatedLabels
        }
        if let updatedRecent = try? await recentUnreadTask {
            recentUnreadMessages = updatedRecent
        }
    }

    func updateDockBadge(_ unread: UInt64) {
        let shouldHide = FocusModeController.shared.shouldHideUnreadBadges
        NSApplication.shared.dockTile.badgeLabel = (!shouldHide && unread > 0) ? "\(unread)" : nil
    }
}
