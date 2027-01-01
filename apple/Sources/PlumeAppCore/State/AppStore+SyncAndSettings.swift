import AppKit
import Foundation
import PlumeClient
import PlumeModels
import SwiftUI

package extension AppStore {
    func setOtpQuickPasteHotkeyEnabled(_ enabled: Bool) {
        otpQuickPasteHotkeyEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "plume.otpQuickPasteHotkeyEnabled")
        if ProcessInfo.processInfo.environment["PLUME_NO_HOTKEY"] != "1" {
            OtpAutoPasteService.shared.configureGlobalHotkey(
                enabled: enabled,
                shortcut: otpQuickPasteShortcut
            )
        }
    }

    func setOtpQuickPasteShortcut(_ shortcut: OtpShortcut) {
        otpQuickPasteShortcut = shortcut
        if let data = try? JSONEncoder().encode(shortcut) {
            UserDefaults.standard.set(data, forKey: "plume.otpQuickPasteShortcut")
        }
        if ProcessInfo.processInfo.environment["PLUME_NO_HOTKEY"] != "1" {
            OtpAutoPasteService.shared.configureGlobalHotkey(
                enabled: otpQuickPasteHotkeyEnabled,
                shortcut: shortcut
            )
        }
    }

    func showError(_ message: String) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        errorDismissTask?.cancel()
        copiedToastDismissTask?.cancel()
        copiedToastDismissTask = nil
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            copiedToastLabel = nil
            copiedToastValue = nil
            actionError = trimmed
        }
        errorDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard let self, !Task.isCancelled else { return }
            defer { self.errorDismissTask = nil }
            guard self.actionError == trimmed else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: self.shouldReduceMotion) {
                self.actionError = nil
            }
        }
    }

    func dismissError() {
        errorDismissTask?.cancel()
        errorDismissTask = nil
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            actionError = nil
        }
    }

    var preferredAccountId: String {
        if case .folder(let accountId, _, _) = selection,
           accounts.contains(where: { $0.id == accountId }) {
            return accountId
        }
        if !composeState.accountId.isEmpty,
           accounts.contains(where: { $0.id == composeState.accountId }) {
            return composeState.accountId
        }
        return accounts.first?.id ?? ""
    }

    func deleteAccount(id: String) async -> Bool {
        do {
            try await client.deleteAccount(id: id)
            if case .folder(let aid, _, _) = selection, aid == id {
                selection = .smart(.unifiedInbox)
            }
            let resetAttachmentFilter = (attachmentAccountFilter == id)
            if resetAttachmentFilter {
                attachmentAccountFilter = nil
            }
            let removedURLs = Set(cachedAttachmentURLs.values.filter { $0.accountId == id }.map(\.url))
            if let currentSession = quickLookSession,
               currentSession.item.accountId == id || removedURLs.contains(currentSession.fileURL) {
                quickLookSession = nil
            }
            cachedAttachmentURLs.removeAll { $0.value.accountId == id }
            triageUndoStack.removeAccount(id)
            if let active = activeTriageUndoEntry {
                activeTriageUndoEntry = active.filteringOutAccount(id)
            }
            async let accts = client.listAccounts()
            async let flds = client.listFolders()
            accounts = (try? await accts) ?? accounts.filter { $0.id != id }
            folders = (try? await flds) ?? folders.filter { $0.accountId != id }
            if composeState.accountId == id {
                composeState.accountId = accounts.first?.id ?? ""
            }
            await refreshCounts()
            if selection == .smart(.attachments) {
                if !resetAttachmentFilter {
                    await loadAttachments()
                }
            } else {
                await loadMessages()
            }
            showActionToast(l("toast.account_deleted"))
            return true
        } catch {
            showError(error.localizedDescription)
            return false
        }
    }

    func setLanguage(_ language: AppLanguage) async {
        launchLanguageOverride = nil
        settings.language = language.rawValue
        UserDefaults.standard.set(language.rawValue, forKey: "plume.language")
        NotificationService.shared.configure(localeCode: effectiveLocaleCode)
        dailyBriefing = nil
        do {
            let updated = try await client.updateSettings(settings)
            settings = updated
        } catch {
            showError(error.localizedDescription)
        }
        if showBriefingSheet && briefingMode == .briefing && isConnected {
            await loadDailyBriefing(forceRefresh: false)
        }
    }

    func persistSettings() async {
        if shouldPersistLanguagePreference {
            UserDefaults.standard.set(settings.language, forKey: "plume.language")
        }
        do {
            settings = try await client.updateSettings(settings)
            briefingNeedsAiConfig = false
            askInboxNeedsAiConfig = false
        } catch {
            showError(error.localizedDescription)
        }
    }

    func syncAccount(_ id: String) async {
        guard !isBatchSyncingAll, !syncingAccountIds.contains(id) else { return }
        syncDismissTask?.cancel()
        syncDismissTask = nil
        let acctLabel = accounts.first(where: { $0.id == id })?.displayName
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            syncingAccountIds.insert(id)
            syncActivity = SyncActivityState(
                phase: .syncing,
                accountId: id,
                accountLabel: acctLabel,
                currentFolderLabel: nil,
                completedSteps: 0,
                totalSteps: 0,
                progressFraction: 0,
                newMessagesCount: 0
            )
        }
        do {
            let synced = try await client.syncAccount(id: id)
            await refreshAll()
            let finalSteps = max(syncActivity?.totalSteps ?? 1, 1)
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                syncingAccountIds.remove(id)
                syncActivity = SyncActivityState(
                    phase: .completed(newCount: synced),
                    accountId: id,
                    accountLabel: acctLabel,
                    currentFolderLabel: nil,
                    completedSteps: finalSteps,
                    totalSteps: finalSteps,
                    progressFraction: 1.0,
                    newMessagesCount: synced
                )
            }
            scheduleSyncActivityDismiss(afterSeconds: 2.4)
        } catch {
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                syncingAccountIds.remove(id)
                syncActivity = SyncActivityState(
                    phase: .failed(message: error.localizedDescription),
                    accountId: id,
                    accountLabel: acctLabel,
                    currentFolderLabel: nil,
                    completedSteps: syncActivity?.completedSteps ?? 0,
                    totalSteps: syncActivity?.totalSteps ?? 0,
                    progressFraction: syncActivity?.progressFraction ?? 0,
                    newMessagesCount: syncActivity?.newMessagesCount ?? 0
                )
            }
            scheduleSyncActivityDismiss(afterSeconds: 5.0)
        }
    }

    func syncAllAccounts() async {
        let targetAccounts = accounts.filter(\.enabled)
        await syncAccountsBatch(targetAccounts)
    }

    func retryFailedAccounts(_ accountIds: [String]) async {
        let idSet = Set(accountIds)
        let targets = accounts.filter { $0.enabled && idSet.contains($0.id) }
        if targets.isEmpty {
            await syncAllAccounts()
        } else {
            await syncAccountsBatch(targets)
        }
    }

    private func syncAccountsBatch(_ targetAccounts: [AccountInfo]) async {
        guard !isSyncing else { return }
        syncDismissTask?.cancel()
        syncDismissTask = nil

        if targetAccounts.isEmpty || !isConnected {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
                syncActivity = SyncActivityState(
                    phase: .syncing,
                    accountId: nil,
                    accountLabel: l("sync.status.syncing_all"),
                    currentFolderLabel: nil,
                    completedSteps: 0,
                    totalSteps: 0,
                    progressFraction: 0,
                    newMessagesCount: 0
                )
            }
            await refreshAll()
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                if isConnected {
                    syncActivity = SyncActivityState(
                        phase: .completed(newCount: 0),
                        accountId: nil,
                        accountLabel: nil,
                        currentFolderLabel: nil,
                        completedSteps: 1,
                        totalSteps: 1,
                        progressFraction: 1.0,
                        newMessagesCount: 0
                    )
                } else {
                    syncActivity = SyncActivityState(
                        phase: .failed(message: statusError ?? l("status.offline")),
                        accountId: nil,
                        accountLabel: nil,
                        currentFolderLabel: nil,
                        completedSteps: 0,
                        totalSteps: 0,
                        progressFraction: 0,
                        newMessagesCount: 0
                    )
                }
            }
            scheduleSyncActivityDismiss(afterSeconds: isConnected ? 2.4 : 5.0)
            return
        }

        // Single account: preserve rich folder-by-folder progress
        if targetAccounts.count == 1, let only = targetAccounts.first {
            await syncAccount(only.id)
            return
        }

        // Multiple accounts: sync concurrently with aggregated account-level progress
        let totalCount = targetAccounts.count
        let batchLabel = lf("sync.status.syncing_accounts_count", Int64(totalCount))
        isBatchSyncingAll = true
        batchTargetAccountIds = Set(targetAccounts.map(\.id))
        batchCompletedAccountIds = []
        batchAccountProgress = Dictionary(uniqueKeysWithValues: targetAccounts.map { ($0.id, 0.0) })
        defer {
            isBatchSyncingAll = false
            batchTargetAccountIds = []
            batchCompletedAccountIds = []
            batchAccountProgress = [:]
            for acct in targetAccounts {
                syncingAccountIds.remove(acct.id)
            }
            if Task.isCancelled && syncActivity?.phase == .syncing {
                syncActivity = nil
            }
        }

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            for acct in targetAccounts {
                syncingAccountIds.insert(acct.id)
            }
            syncActivity = SyncActivityState(
                phase: .syncing,
                accountId: nil,
                accountLabel: batchLabel,
                currentFolderLabel: nil,
                completedSteps: 0,
                totalSteps: totalCount,
                progressFraction: 0.06,
                newMessagesCount: 0
            )
        }

        struct AccountSyncOutcome: Sendable {
            let id: String
            let displayName: String
            let syncedCount: Int?
            let errorMessage: String?
        }

        let apiClient = self.client
        var totalSynced = 0
        var succeededCount = 0
        var failures: [(id: String, name: String, error: String)] = []

        await withTaskGroup(of: AccountSyncOutcome.self) { group in
            for acct in targetAccounts {
                let acctId = acct.id
                let acctName = acct.displayName
                group.addTask {
                    do {
                        let count = try await apiClient.syncAccount(id: acctId)
                        return AccountSyncOutcome(id: acctId, displayName: acctName, syncedCount: count, errorMessage: nil)
                    } catch {
                        return AccountSyncOutcome(id: acctId, displayName: acctName, syncedCount: nil, errorMessage: error.localizedDescription)
                    }
                }
            }

            for await outcome in group {
                if let count = outcome.syncedCount {
                    totalSynced += count
                    succeededCount += 1
                } else {
                    failures.append((
                        id: outcome.id,
                        name: outcome.displayName,
                        error: outcome.errorMessage ?? l("sync.status.failed")
                    ))
                }
                batchCompletedAccountIds.insert(outcome.id)
                batchAccountProgress[outcome.id] = 1.0
                let avgFraction = batchAccountProgress.values.reduce(0, +) / Double(max(totalCount, 1))
                PlumeMotion.perform(Animation.easeOut(duration: 0.22), reduceMotion: shouldReduceMotion) {
                    syncingAccountIds.remove(outcome.id)
                    if var current = syncActivity, current.phase == .syncing {
                        current.completedSteps = batchCompletedAccountIds.count
                        current.progressFraction = max(current.progressFraction, min(0.98, avgFraction))
                        current.newMessagesCount = totalSynced
                        syncActivity = current
                    }
                }
            }
        }

        await refreshAll()
        guard !Task.isCancelled else { return }

        let failureSummary = failures
            .map { "\($0.name): \($0.error)" }
            .joined(separator: "\n")
        let failedIds = failures.map(\.id)

        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
            if failures.isEmpty {
                syncActivity = SyncActivityState(
                    phase: .completed(newCount: totalSynced),
                    accountId: nil,
                    accountLabel: nil,
                    currentFolderLabel: nil,
                    completedSteps: totalCount,
                    totalSteps: totalCount,
                    progressFraction: 1.0,
                    newMessagesCount: totalSynced
                )
            } else if succeededCount > 0 {
                syncActivity = SyncActivityState(
                    phase: .partialFailure(
                        newCount: totalSynced,
                        failedCount: failures.count,
                        totalCount: totalCount,
                        summary: failureSummary
                    ),
                    accountId: nil,
                    accountLabel: nil,
                    currentFolderLabel: nil,
                    completedSteps: succeededCount,
                    totalSteps: totalCount,
                    progressFraction: 1.0,
                    newMessagesCount: totalSynced,
                    failedAccountIds: failedIds
                )
            } else {
                syncActivity = SyncActivityState(
                    phase: .failed(message: failureSummary.isEmpty ? l("sync.status.failed") : failureSummary),
                    accountId: nil,
                    accountLabel: nil,
                    currentFolderLabel: nil,
                    completedSteps: 0,
                    totalSteps: totalCount,
                    progressFraction: 0,
                    newMessagesCount: totalSynced,
                    failedAccountIds: failedIds
                )
            }
        }
        scheduleSyncActivityDismiss(afterSeconds: failures.isEmpty ? 2.4 : 6.0)
    }

    private func scheduleSyncActivityDismiss(afterSeconds seconds: Double) {
        syncDismissTask?.cancel()
        let nanos = UInt64(seconds * 1_000_000_000)
        syncDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: nanos)
            guard let self, !Task.isCancelled else { return }
            defer { self.syncDismissTask = nil }
            if self.syncActivity?.phase != .syncing {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: self.shouldReduceMotion) {
                    self.syncActivity = nil
                }
            }
        }
    }

    func setAppearance(_ appearance: AppAppearance) {
        launchAppearanceOverride = nil
        selectedAppearance = appearance
        UserDefaults.standard.set(appearance.rawValue, forKey: "plume.appearance")
        NSApp?.appearance = appearance.nsAppearance
    }

    func setListDensity(_ density: ListDensity) {
        launchDensityOverride = nil
        listDensity = density
        UserDefaults.standard.set(density.rawValue, forKey: "plume.listDensity")
    }

    // MARK: - Reader Preferences

    func setReaderZoom(_ value: Double) {
        let clamped = ReaderZoom.clamp(value)
        readerZoom = clamped
        if !isDemoMode && !launchDemoMode && launchReaderZoomOverride == nil {
            UserDefaults.standard.set(clamped, forKey: ReaderZoom.userDefaultsKey)
        }
    }

    func zoomInReader() {
        setReaderZoom(ReaderZoom.stepUp(readerZoom))
    }

    func zoomOutReader() {
        setReaderZoom(ReaderZoom.stepDown(readerZoom))
    }

    func resetReaderZoom() {
        setReaderZoom(ReaderZoom.defaultValue)
    }

    func setReaderWidthMode(_ mode: ReaderWidthMode) {
        readerWidthMode = mode
        if !isDemoMode && !launchDemoMode && launchReaderWidthOverride == nil {
            UserDefaults.standard.set(mode.rawValue, forKey: ReaderWidthMode.userDefaultsKey)
        }
    }

    func toggleReaderWidthMode() {
        setReaderWidthMode(readerWidthMode == .standard ? .wide : .standard)
    }

    func setMarkAsReadDelay(_ delay: MarkAsReadDelay) {
        markAsReadDelay = delay
        if !isDemoMode && !launchDemoMode && launchMarkReadDelayOverride == nil {
            UserDefaults.standard.set(delay.rawValue, forKey: MarkAsReadDelay.userDefaultsKey)
        }
        if delay == .manual {
            pendingMarkReadTask?.cancel()
            pendingMarkReadTask = nil
            pendingMarkReadMessageId = nil
        }
    }

    func toggleDarkMode(currentColorScheme: ColorScheme) {
        setAppearance(currentColorScheme == .dark ? .light : .dark)
    }
}
