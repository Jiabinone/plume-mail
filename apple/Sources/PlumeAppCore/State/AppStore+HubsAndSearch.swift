import AppKit
import Foundation
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

package extension AppStore {
    func loadSubscriptions() async {
        isLoadingSubscriptions = true
        defer { isLoadingSubscriptions = false }
        do {
            let fetched = try await client.listSubscriptions()
            subscriptions = fetched
            if let sel = selectedSubscriptionSender,
               !subscriptions.contains(where: { $0.senderAddr == sel }) {
                selectedSubscriptionSender = subscriptions.first?.senderAddr
            } else if selectedSubscriptionSender == nil {
                selectedSubscriptionSender = subscriptions.first?.senderAddr
            }
        } catch {
            showError(error.localizedDescription)
        }
    }

    func unsubscribeSender(
        senderAddr: String,
        messageId: String? = nil,
        archiveExisting: Bool = false
    ) async {
        guard isUnsubscribingSender == nil else { return }
        isUnsubscribingSender = senderAddr
        defer { isUnsubscribingSender = nil }
        let normalizedAddr = SenderPreference.normalizedAddress(senderAddr)
        let displayLabel = subscriptions.first(where: {
            SenderPreference.normalizedAddress($0.senderAddr) == normalizedAddr
        })?.displayName ?? senderAddr
        do {
            let res = try await client.unsubscribeSender(
                senderAddr: senderAddr,
                messageId: messageId,
                archiveExisting: archiveExisting
            )
            switch res.status {
            case "unsubscribed_one_click":
                if res.archivedCount > 0 {
                    showActionToast(lf("subscriptions.toast.unsubscribed_and_archived", displayLabel, Int64(res.archivedCount)))
                } else {
                    showActionToast(lf("subscriptions.toast.unsubscribed_one_click", displayLabel))
                }
            case "open_url":
                if let url = res.validatedHttpsOpenUrl() {
                    NSWorkspace.shared.open(url)
                    showActionToast(lf("subscriptions.toast.opened_url", displayLabel))
                }
            case "open_mailto":
                if let recipient = res.validatedMailtoRecipient()
                    ?? (AccountOnboardingHelper.isValidEmail(normalizedAddr) ? normalizedAddr : nil)
                {
                    prepareNewCompose()
                    composeState.to = recipient
                    composeState.subject = "Unsubscribe"
                    onRestoreComposeWindow?()
                    showActionToast(lf("subscriptions.toast.opened_mailto", displayLabel))
                }
            default:
                if res.archivedCount > 0 {
                    showActionToast(lf("subscriptions.toast.unsubscribed_and_archived", displayLabel, Int64(res.archivedCount)))
                } else {
                    showActionToast(lf("subscriptions.toast.muted_locally", displayLabel))
                }
            }
            async let subsTask: Void = loadSubscriptions()
            async let countsTask: Void = refreshCounts()
            async let prefsTask = client.listSenderPreferences()
            _ = await (subsTask, countsTask)
            if let loadedPrefs = try? await prefsTask {
                replaceSenderPreferences(loadedPrefs)
            }
            if case .smart(.subscriptions) = selection {
                // Already reloaded via loadSubscriptions()
            } else if archiveExisting {
                await loadMessages()
            }
        } catch {
            showError(error.localizedDescription)
        }
    }

    func archiveSubscriptionSender(senderAddr: String) async {
        guard isUnsubscribingSender == nil else { return }
        isUnsubscribingSender = senderAddr
        defer { isUnsubscribingSender = nil }
        let normalizedAddr = SenderPreference.normalizedAddress(senderAddr)
        let displayLabel = subscriptions.first(where: {
            SenderPreference.normalizedAddress($0.senderAddr) == normalizedAddr
        })?.displayName ?? senderAddr
        do {
            let res = try await client.archiveSubscriptionSender(senderAddr: senderAddr)
            if res.archivedCount > 0 {
                showActionToast(lf("subscriptions.toast.archived_sender", Int64(res.archivedCount), displayLabel))
            } else {
                showActionToast(lf("subscriptions.toast.no_messages_to_archive", displayLabel))
            }
            await loadSubscriptions()
            await refreshCounts()
        } catch {
            showError(error.localizedDescription)
        }
    }

    func runAiSubscriptionDigest() async {
        guard !isLoadingSubscriptionDigest else { return }
        isLoadingSubscriptionDigest = true
        subscriptionDigestError = nil
        defer { isLoadingSubscriptionDigest = false }
        do {
            subscriptionDigest = try await client.aiDigestSubscriptions(outputLanguage: settings.ai.outputLanguage)
        } catch {
            subscriptionDigestError = error.localizedDescription
        }
    }

    // MARK: - Attachments & Receipts Hub

    @discardableResult
    func beginAttachmentsLoadCycle() -> Int {
        attachmentLoadGeneration += 1
        return attachmentLoadGeneration
    }

    func loadAttachments(expectedGeneration: Int? = nil) async {
        let generation: Int
        if let expectedGeneration {
            guard !Task.isCancelled, expectedGeneration == attachmentLoadGeneration else { return }
            generation = expectedGeneration
        } else {
            generation = beginAttachmentsLoadCycle()
        }
        let category = attachmentCategoryFilter
        let accountId = attachmentAccountFilter
        let query = attachmentSearchQuery

        isLoadingAttachments = true
        defer {
            if generation == attachmentLoadGeneration {
                isLoadingAttachments = false
            }
        }
        do {
            let fetched = try await client.listAttachments(
                category: category,
                accountId: accountId,
                query: query,
                limit: 200,
                offset: 0
            )
            guard !Task.isCancelled, generation == attachmentLoadGeneration else { return }
            indexedAttachments = fetched
            if let sel = selectedAttachmentId,
               !indexedAttachments.contains(where: { $0.id == sel }) {
                selectedAttachmentId = indexedAttachments.first?.id
            } else if selectedAttachmentId == nil {
                selectedAttachmentId = indexedAttachments.first?.id
            }
        } catch {
            if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
                return
            }
            if generation == attachmentLoadGeneration {
                showError(error.localizedDescription)
            }
        }
    }

    private func ensureDownloadedAttachmentURL(for item: IndexedAttachmentItem) async throws -> URL {
        if let cached = cachedAttachmentURLs.value(forKey: item.id),
           FileManager.default.fileExists(atPath: cached.url.path) {
            return cached.url
        }
        let res = try await client.downloadAttachment(messageId: item.messageId, partId: item.partId)
        guard let data = Data(base64Encoded: res.dataBase64, options: .ignoreUnknownCharacters) else {
            throw PlumeClientError.invalidResponse("Invalid attachment encoding")
        }
        let safeMsgDir = AttachmentCachePathSanitizer.safeDirectorySegment(messageId: item.messageId, partId: item.partId)
        let rawName = res.filename.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? item.filename : res.filename
        let safeFileName = AttachmentCachePathSanitizer.safeFilename(rawName, fallbackPartId: item.partId)
        let dirURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("plume-attachments", isDirectory: true)
            .appendingPathComponent(safeMsgDir, isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        let fileURL = dirURL.appendingPathComponent(safeFileName)
        try data.write(to: fileURL, options: .atomic)
        cachedAttachmentURLs[item.id] = (accountId: item.accountId, url: fileURL)
        return fileURL
    }

    func quickLookAttachment(_ item: IndexedAttachmentItem) async {
        guard !busyAttachmentIds.contains(item.id) else { return }
        busyAttachmentIds.insert(item.id)
        defer { busyAttachmentIds.remove(item.id) }
        do {
            let fileURL = try await ensureDownloadedAttachmentURL(for: item)
            quickLookSession = AttachmentQuickLookSession(item: item, fileURL: fileURL)
        } catch {
            showError(error.localizedDescription)
        }
    }

    func revealAttachmentInFinder(_ item: IndexedAttachmentItem) async {
        guard !busyAttachmentIds.contains(item.id) else { return }
        busyAttachmentIds.insert(item.id)
        defer { busyAttachmentIds.remove(item.id) }
        do {
            let fileURL = try await ensureDownloadedAttachmentURL(for: item)
            NSWorkspace.shared.activateFileViewerSelecting([fileURL])
        } catch {
            showError(error.localizedDescription)
        }
    }

    func saveAttachmentCopy(_ item: IndexedAttachmentItem) async {
        guard !busyAttachmentIds.contains(item.id) else { return }
        busyAttachmentIds.insert(item.id)
        defer { busyAttachmentIds.remove(item.id) }
        do {
            let cachedURL = try await ensureDownloadedAttachmentURL(for: item)
            let panel = NSSavePanel()
            panel.canCreateDirectories = true
            panel.nameFieldStringValue = AttachmentCachePathSanitizer.safeFilename(item.filename, fallbackPartId: item.partId)
            let response = panel.runModal()
            guard response == .OK, let destURL = panel.url else { return }
            if FileManager.default.fileExists(atPath: destURL.path) {
                try FileManager.default.removeItem(at: destURL)
            }
            try FileManager.default.copyItem(at: cachedURL, to: destURL)
            showActionToast(lf("attachments.toast.saved", destURL.lastPathComponent))
        } catch {
            showError(error.localizedDescription)
        }
    }

    func openSourceMessage(for item: IndexedAttachmentItem) async {
        await openMessageById(item.messageId)
    }

    func downloadAndPreviewAttachment(messageId: String, partId: String) async {
        let key = "\(messageId):\(partId)"
        guard !downloadingAttachmentKeys.contains(key) else { return }
        downloadingAttachmentKeys.insert(key)
        defer { downloadingAttachmentKeys.remove(key) }

        do {
            let res = try await client.downloadAttachment(messageId: messageId, partId: partId)
            guard let data = Data(base64Encoded: res.dataBase64, options: .ignoreUnknownCharacters) else {
                showError(lf("error.invalid_response", "Invalid attachment encoding"))
                return
            }
            let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("plume-preview", isDirectory: true)
            try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
            let rawName = (res.filename as NSString).lastPathComponent
            let safeName = (rawName.isEmpty || rawName == "." || rawName == "..")
                ? "attachment-\(partId)"
                : rawName
            let fileURL = tmpDir.appendingPathComponent(safeName)
            try data.write(to: fileURL)
            NSWorkspace.shared.open(fileURL)
        } catch {
            showError(error.localizedDescription)
        }
    }

    // MARK: - Temp Mail

    @discardableResult
    func createTempAlias(note: String, ttlMinutes: Int) async -> Bool {
        await createTempAlias(note: note, ttlSecs: UInt64(max(1, ttlMinutes)) * 60)
    }

    @discardableResult
    func createTempAlias(note: String, ttlSecs: UInt64) async -> Bool {
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let alias = try await client.createTempAlias(
                note: trimmedNote.isEmpty ? nil : trimmedNote,
                ttlSecs: ttlSecs
            )
            tempAliases.insert(alias, at: 0)
            selectedTempAliasId = alias.id
            tempMessages = []
            copyTempAlias(alias.address)
            await refreshCounts()
            return true
        } catch {
            showError(error.localizedDescription)
            return false
        }
    }

    func applyTempAliases(_ aliases: [TempAlias], replacing previous: [TempAlias]) -> Bool {
        // 拉取期间用户可能已经创建或删除地址，迟到的列表不能覆盖当前结果。
        guard tempAliases == previous else { return false }
        tempAliases = aliases
        if let current = selectedTempAliasId {
            if previous.contains(where: { $0.id == current }), !aliases.contains(where: { $0.id == current }) {
                selectedTempAliasId = nil
                tempMessages = []
            }
        } else if previous.isEmpty {
            // 只在首次获得地址时选择第一项。筛选造成的空选择在刷新后仍应保留。
            selectedTempAliasId = aliases.first?.id
            tempMessages = []
        }
        return true
    }

    func selectTempAlias(_ aliasId: String, loadGeneration: Int? = nil) async {
        func selectionIsCurrent() -> Bool {
            !Task.isCancelled
                && selectedTempAliasId == aliasId
                && tempAliases.contains { $0.id == aliasId }
                && (loadGeneration == nil || loadGeneration == loadMessagesGeneration)
        }

        // 演示地址只在界面中存在，已取消选择的地址也不需要请求。
        guard selectionIsCurrent() else { return }
        do {
            let fetched = try await client.listTempMessages(aliasId: aliasId)
            guard selectionIsCurrent() else { return }
            tempMessages = fetched.filter { $0.aliasId == aliasId }
        } catch {
            guard selectionIsCurrent(), selection == .smart(.tempMail) else { return }
            showError(error.localizedDescription)
        }
    }

    func deleteTempAlias(_ aliasId: String) async {
        do {
            try await client.deleteTempAlias(id: aliasId)
            tempAliases.removeAll { $0.id == aliasId }
            if selectedTempAliasId == aliasId {
                selectedTempAliasId = tempAliases.first?.id
                tempMessages = []
                if let next = selectedTempAliasId {
                    await selectTempAlias(next)
                }
            }
            showActionToast(l("toast.alias_deleted"))
            await refreshCounts()
        } catch {
            showError(error.localizedDescription)
        }
    }

    // MARK: - Search 2.0 (Structured Filter Chips & AI Parse)

    func accountDisplayName(forSearchToken token: String) -> String? {
        let needle = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return nil }
        return accounts.first(where: {
            $0.id.caseInsensitiveCompare(needle) == .orderedSame
                || $0.email.address.caseInsensitiveCompare(needle) == .orderedSame
                || $0.displayName.caseInsensitiveCompare(needle) == .orderedSame
        })?.displayName
    }

    func invalidateAiSearchExplanation(bumpGeneration: Bool = true) {
        if bumpGeneration {
            aiParseGeneration &+= 1
            isParsingAiSearch = false
        }
        aiSearchExplanation = nil
        aiExplainedQuery = nil
    }

    func handleSearchTextChanged(from oldValue: String, to newValue: String) {
        let trimmedNew = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if aiExplainedQuery != trimmedNew {
            invalidateAiSearchExplanation(bumpGeneration: true)
        }
        if let activeId = activeSavedSearchId,
           let activeSaved = savedSearches.first(where: { $0.id == activeId }),
           activeSaved.query.trimmingCharacters(in: .whitespacesAndNewlines) != trimmedNew {
            activeSavedSearchId = nil
        }
        if !oldValue.isEmpty && newValue.isEmpty {
            Task { await loadMessages() }
        }
    }

    func clearSearch(reload: Bool = false) {
        let hadSearch = !searchText.isEmpty || remoteSearch
        activeSavedSearchId = nil
        searchText = ""
        remoteSearch = false
        invalidateAiSearchExplanation(bumpGeneration: true)
        if reload && hadSearch {
            Task { await loadMessages() }
        }
    }

    func applySearchChip(_ chip: SearchFilterChip) {
        let updated = SearchQueryParser.applyingChip(chip, to: searchText)
        guard updated != searchText else { return }
        searchText = updated
        invalidateAiSearchExplanation(bumpGeneration: true)
        Task { await loadMessages() }
    }

    func updateSearchChip(_ chip: SearchFilterChip, newValue: String) {
        let updated = SearchQueryParser.updatingChip(chip, newValue: newValue, in: searchText)
        searchText = updated
        invalidateAiSearchExplanation(bumpGeneration: true)
        Task { await loadMessages() }
    }

    func removeSearchChip(_ chip: SearchFilterChip) {
        let updated = SearchQueryParser.removingChip(chip, from: searchText)
        searchText = updated
        invalidateAiSearchExplanation(bumpGeneration: true)
        Task { await loadMessages() }
    }

    func dismissAiSearchExplanation() {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            aiSearchExplanation = nil
            aiExplainedQuery = nil
        }
    }

    func parseSearchWithAI() async {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isParsingAiSearch else { return }
        aiParseGeneration &+= 1
        let generation = aiParseGeneration
        let startingSelection = selection
        isParsingAiSearch = true
        defer {
            if generation == aiParseGeneration {
                isParsingAiSearch = false
            }
        }

        do {
            let result = try await client.aiParseSearch(
                query: trimmed,
                locale: effectiveLocaleCode,
                todayDate: SearchQueryParser.utcDateString()
            )
            guard generation == aiParseGeneration,
                  selection == startingSelection,
                  searchText.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed else {
                return
            }
            let canonical = result.structuredQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedQuery = canonical.isEmpty ? trimmed : canonical
            aiExplainedQuery = resolvedQuery
            if !canonical.isEmpty {
                searchText = canonical
            }
            let explanation = result.explanation.trimmingCharacters(in: .whitespacesAndNewlines)
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
                aiSearchExplanation = explanation.isEmpty ? nil : explanation
            }
            await loadMessages()
        } catch {
            guard generation == aiParseGeneration,
                  selection == startingSelection,
                  searchText.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed else {
                return
            }
            showError(error.localizedDescription)
        }
    }

    // MARK: - Trackers Hub (Packages, Trips & Bills)

    func loadTrackerCandidateMessages(limit: Int = 120) async -> [MessageSummary] {
        do {
            return try await client.listMessages(
                smartFolder: .unifiedInbox,
                unreadOnly: false,
                categoryFilter: nil,
                limit: max(1, limit)
            )
        } catch {
            return messages
        }
    }

    func cachedTrackerBodies() -> [String: String] {
        guard let detail = selectedDetail else { return [:] }
        let body = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return [:] }
        return [detail.summary.id: body]
    }

    func openTrackerSourceMessage(id: String) async {
        if id.hasPrefix("demo-tracker-") {
            var existsLocally = messages.contains(where: { $0.id == id })
            if !existsLocally {
                existsLocally = (try? await client.readMessage(id: id, allowRemote: false)) != nil
            }
            if !existsLocally {
                showActionToast(
                    TrackersHubL10n.string("trackers.toast.sample_unavailable", localeCode: effectiveLocaleCode)
                )
                return
            }
        }
        await openMessageById(id)
    }
}
