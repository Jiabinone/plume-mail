import AppKit
import Foundation
import PlumeClient
import PlumeModels
import SwiftUI

package extension AppStore {
    var hasActiveEventLoop: Bool {
        eventTask != nil
    }

    var hasActiveTransientTimerTasks: Bool {
        pendingMarkReadTask != nil
            || autoSummarizeTask != nil
            || autoTranslateTask != nil
            || triageUndoDismissTask != nil
            || syncDismissTask != nil
            || errorDismissTask != nil
            || copiedToastDismissTask != nil
    }

    func cancelTransientTimerTasks() {
        pendingMarkReadTask?.cancel()
        pendingMarkReadTask = nil
        pendingMarkReadMessageId = nil

        autoSummarizeTask?.cancel()
        autoSummarizeTask = nil

        autoTranslateTask?.cancel()
        autoTranslateTask = nil

        triageUndoDismissTask?.cancel()
        triageUndoDismissTask = nil

        syncDismissTask?.cancel()
        syncDismissTask = nil

        errorDismissTask?.cancel()
        errorDismissTask = nil

        copiedToastDismissTask?.cancel()
        copiedToastDismissTask = nil
    }

    func disconnect() {
        isConnected = false
        eventTask?.cancel()
        eventTask = nil
        cancelTransientTimerTasks()
        loadMessagesGeneration += 1
        loadMessageDetailGeneration += 1
        diagnosticsGeneration += 1
        offlineQueueGeneration += 1
        isLoadingDiagnostics = false
        isLoadingOfflineQueue = false
        offlineQueue = .empty
        offlineQueueError = nil
        syncHealthReport = nil
        storageBreakdown = nil
        diagnosticsError = nil
        triageUndoStack.clear()
        activeTriageUndoEntry = nil
    }

    func bootstrap() async {
        NSApp?.appearance = effectiveAppearance.nsAppearance
        NotificationService.shared.configure(localeCode: effectiveLocaleCode)
        if connectionMode == "local" {
            await launcher.ensureLocalDaemonRunning(socketPath: localSocketPath, demoMode: launchDemoMode)
        }
        if let targetId = launchSelectMessageId {
            pinnedMessageIdForNextLoad = targetId
        }
        await refreshAll()
        if let targetId = launchSelectMessageId {
            if messages.contains(where: { $0.id == targetId }) {
                suppressNextMultiSelectLoadForId = targetId
                selectSingleMessage(targetId)
                if selectedDetail?.summary.id != targetId {
                    await loadMessageDetail(id: targetId, allowRemote: false)
                }
            } else {
                await openMessageById(targetId)
            }
        } else if (isDemoMode || launchDemoMode),
                  let subjectNeedle = launchSelectSubjectContains?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !subjectNeedle.isEmpty,
                  let matched = messages.first(where: { $0.subject.localizedCaseInsensitiveContains(subjectNeedle) }) {
            suppressNextMultiSelectLoadForId = matched.id
            selectSingleMessage(matched.id)
            if selectedDetail?.summary.id != matched.id {
                await loadMessageDetail(id: matched.id, allowRemote: false)
            }
        }
        hasCompletedLaunchRouting = true
        if launchDemoSyncing {
            let demoAcct = accounts.first
            if let aid = demoAcct?.id {
                syncingAccountIds.insert(aid)
            }
            syncActivity = SyncActivityState(
                phase: .syncing,
                accountId: demoAcct?.id,
                accountLabel: demoAcct?.displayName,
                currentFolderLabel: SpecialUse.flagged.localizedTitle(localeCode: effectiveLocaleCode) ?? "Starred",
                completedSteps: 3,
                totalSteps: 8,
                progressFraction: 0.42,
                newMessagesCount: 2
            )
        }
        await applyLaunchPreviewOverrides()
        startEventLoop()
    }

    private func applyLaunchPreviewOverrides() async {
        let isDemo = launchDemoMode || isDemoMode
        let isZh = effectiveLocaleCode.hasPrefix("zh")

        if launchOpenTranslation, let detail = selectedDetail {
            if manuallyDismissedTranslationMessageId == detail.summary.id {
            manuallyDismissedTranslationMessageId = nil
        }
        showTranslationBar = true
            if isDemo {
                let target: TranslationTargetLanguage = isZh ? .zhHans : .en
                activeTranslationTarget = target
                activeTranslationEngine = .system
                translationDisplayMode = .translated
                translationLoading = false
                translationError = nil

                let sourceParagraphs = EmailTranslationHelper.extractParagraphs(
                    textBody: detail.textBody,
                    fallbackHTML: detail.htmlBody
                )
                let fallbackOriginal = sourceParagraphs.isEmpty
                    ? [detail.summary.snippet.isEmpty ? detail.summary.subject : detail.summary.snippet]
                    : Array(sourceParagraphs.prefix(4))
                let zhDemoMap: [String] = [
                    "你好 jiabinfeng！",
                    "检测到一次新的登录尝试，由于系统未能识别当前设备，需要您进行额外验证。",
                    "验证码：482910",
                    "该验证码将在 15 分钟后失效。如非本人操作，请立即更新您的账户密码。"
                ]
                let enDemoMap: [String] = [
                    "Hi jiabinfeng!",
                    "A sign-in attempt requires further verification because this device was not recognized.",
                    "Verification code: 482910",
                    "This code expires in 15 minutes. If you did not attempt to sign in, update your password immediately."
                ]
                let translatedParagraphs: [TranslatedParagraph] = fallbackOriginal.enumerated().map { idx, orig in
                    let translatedText: String
                    if isZh {
                        translatedText = idx < zhDemoMap.count ? zhDemoMap[idx] : "请查收以上邮件内容并根据需要及时处理。"
                    } else {
                        translatedText = idx < enDemoMap.count ? enDemoMap[idx] : "Please review the message details above."
                    }
                    return TranslatedParagraph(id: idx, original: orig, translated: translatedText)
                }
                let translatedSubject: String = {
                    if isZh {
                        if detail.summary.subject.contains("Please verify your device") {
                            return "[GitHub] 请验证您的设备"
                        }
                        return "译文：\(detail.summary.subject)"
                    } else {
                        return "Translated: \(detail.summary.subject)"
                    }
                }()
                activeTranslation = EmailTranslationResult(
                    messageId: detail.summary.id,
                    engine: .system,
                    sourceLanguageCode: isZh ? "en" : "zh-Hans",
                    targetLanguage: target,
                    translatedSubject: translatedSubject,
                    paragraphs: translatedParagraphs
                )
            } else {
                await requestTranslation(for: detail)
            }
        }

        if launchOpenAi {
            showAiPanel = true
            if isDemo && aiSummary == nil {
                aiLoading = false
                aiError = nil
                if isZh {
                    aiSummary = AiSummaryResult(
                        tldr: "发件人希望确认下周二上午 10:00 的产品发布评审时间，并同步最终版测试清单。",
                        bulletPoints: [
                            "核心交付项已完成内部验收，等待最终签核。",
                            "如周二时间冲突，可顺延至周三下午进行。",
                            "需在周四前确认发布公告文案与回滚方案。"
                        ]
                    )
                    aiTodos = [
                        AiTodoItem(task: "确认周二 10:00 发布评审会议时间", dueHint: "今天 18:00 前"),
                        AiTodoItem(task: "审阅并签核最终版发布测试清单", dueHint: "本周四")
                    ]
                } else {
                    aiSummary = AiSummaryResult(
                        tldr: "The sender asks to confirm Tuesday 10:00 AM for the launch review and align on the final release checklist.",
                        bulletPoints: [
                            "Core deliverables passed internal QA and await final sign-off.",
                            "Wednesday afternoon is available as an alternate slot.",
                            "Release notes and rollback checklist should be locked before Thursday."
                        ]
                    )
                    aiTodos = [
                        AiTodoItem(task: "Confirm Tuesday 10:00 AM launch review slot", dueHint: "Today 6:00 PM"),
                        AiTodoItem(task: "Review and sign off final release checklist", dueHint: "Thursday")
                    ]
                }
            }
        }

        if launchOpenPalette {
            showCommandPalette = true
        }
    }

    func applyConnectionSettings() async {
        let defaults = UserDefaults.standard
        defaults.set(connectionMode, forKey: "plume.connectionMode")
        defaults.set(localSocketPath, forKey: "plume.localSocketPath")
        defaults.set(remoteBaseURL, forKey: "plume.remoteBaseURL")
        defaults.set(remoteToken, forKey: "plume.remoteToken")

        appliedConnectionMode = connectionMode
        appliedLocalSocketPath = localSocketPath
        appliedRemoteBaseURL = remoteBaseURL
        appliedRemoteToken = remoteToken

        disconnect()
        isLoadingDiagnostics = true
        if connectionMode == "remote", let url = URL(string: remoteBaseURL) {
            await client.updateConfig(.remoteHTTP(baseURL: url, token: remoteToken))
        } else {
            await client.updateConfig(.localSocket(path: localSocketPath))
            await launcher.ensureLocalDaemonRunning(socketPath: localSocketPath, demoMode: launchDemoMode)
        }
        await refreshAll()
        if isConnected {
            await refreshDiagnostics(force: true)
        } else {
            isLoadingDiagnostics = false
            diagnosticsError = statusError
        }
        if launchDemoSyncing {
            let demoAcct = accounts.first
            if let aid = demoAcct?.id {
                syncingAccountIds.insert(aid)
            }
            syncActivity = SyncActivityState(
                phase: .syncing,
                accountId: demoAcct?.id,
                accountLabel: demoAcct?.displayName,
                currentFolderLabel: SpecialUse.flagged.localizedTitle(localeCode: effectiveLocaleCode) ?? "Starred",
                completedSteps: 3,
                totalSteps: 8,
                progressFraction: 0.42,
                newMessagesCount: 2
            )
        }
    }

    // MARK: - Sync Health & Local Storage Diagnostics Actions

    func refreshDiagnostics(force: Bool = false) async {
        if !force {
            guard !isLoadingDiagnostics else { return }
        }
        diagnosticsGeneration += 1
        let diagGeneration = diagnosticsGeneration
        let queueGeneration = offlineQueueGeneration
        isLoadingDiagnostics = true
        diagnosticsError = nil
        defer {
            if diagnosticsGeneration == diagGeneration {
                isLoadingDiagnostics = false
            }
        }
        async let healthTask = client.syncHealth()
        async let statsTask = client.storageStats()
        async let queueTask = client.offlineQueueList()
        var errors: [String] = []
        do {
            let loadedHealth = try await healthTask
            if diagnosticsGeneration == diagGeneration {
                syncHealthReport = loadedHealth
            }
        } catch {
            if diagnosticsGeneration == diagGeneration {
                errors.append(error.localizedDescription)
            }
        }
        do {
            let loadedStats = try await statsTask
            if diagnosticsGeneration == diagGeneration {
                storageBreakdown = loadedStats
            }
        } catch {
            if diagnosticsGeneration == diagGeneration {
                errors.append(error.localizedDescription)
            }
        }
        do {
            let loadedQueue = try await queueTask
            if offlineQueueGeneration == queueGeneration {
                offlineQueue = loadedQueue
                offlineQueueError = nil
            }
        } catch {
            if offlineQueueGeneration == queueGeneration {
                offlineQueueError = error.localizedDescription
            }
        }
        if diagnosticsGeneration == diagGeneration {
            diagnosticsError = errors.isEmpty ? nil : errors.joined(separator: " · ")
        }
    }

    // MARK: - Offline Mutation Queue Actions

    func refreshOfflineQueue() async {
        guard !isLoadingOfflineQueue else { return }
        isLoadingOfflineQueue = true
        offlineQueueError = nil
        defer { isLoadingOfflineQueue = false }
        let queueGeneration = offlineQueueGeneration
        do {
            let loadedQueue = try await client.offlineQueueList()
            if offlineQueueGeneration == queueGeneration {
                offlineQueue = loadedQueue
            }
        } catch {
            if offlineQueueGeneration == queueGeneration {
                offlineQueueError = error.localizedDescription
            }
        }
    }

    func retryOfflineMutations(id: String? = nil) async {
        offlineQueueError = nil
        if let id {
            guard !retryingOfflineMutationIds.contains(id) else { return }
            retryingOfflineMutationIds.insert(id)
            defer { retryingOfflineMutationIds.remove(id) }
            let queueGeneration = offlineQueueGeneration
            do {
                let updated = try await client.offlineQueueRetryNow(mutationId: id)
                if offlineQueueGeneration == queueGeneration {
                    offlineQueueGeneration += 1
                    offlineQueue = updated
                }
            } catch {
                if offlineQueueGeneration == queueGeneration {
                    offlineQueueError = error.localizedDescription
                }
            }
        } else {
            guard !isRetryingAllOfflineMutations else { return }
            isRetryingAllOfflineMutations = true
            defer { isRetryingAllOfflineMutations = false }
            let queueGeneration = offlineQueueGeneration
            do {
                let updated = try await client.offlineQueueRetryNow(mutationId: nil)
                if offlineQueueGeneration == queueGeneration {
                    offlineQueueGeneration += 1
                    offlineQueue = updated
                }
            } catch {
                if offlineQueueGeneration == queueGeneration {
                    offlineQueueError = error.localizedDescription
                }
            }
        }
    }

    func discardOfflineMutation(id: String) async {
        guard !discardingOfflineMutationIds.contains(id) else { return }
        discardingOfflineMutationIds.insert(id)
        offlineQueueError = nil
        defer { discardingOfflineMutationIds.remove(id) }
        let queueGeneration = offlineQueueGeneration
        do {
            let updated = try await client.offlineQueueDiscard(mutationId: id)
            if offlineQueueGeneration == queueGeneration {
                offlineQueueGeneration += 1
                offlineQueue = updated
            }
        } catch {
            if offlineQueueGeneration == queueGeneration {
                offlineQueueError = error.localizedDescription
            }
        }
    }

    func retryAccountSync(_ accountId: String) async {
        guard !retryingAccountIds.contains(accountId) else { return }
        retryingAccountIds.insert(accountId)
        defer { retryingAccountIds.remove(accountId) }
        do {
            _ = try await client.syncAccount(id: accountId)
            await refreshDiagnostics()
            await refreshAll()
        } catch {
            storageActionIsError = true
            storageActionFeedback = error.localizedDescription
            await refreshDiagnostics()
        }
    }

    func pruneAttachmentCache(olderThanDays: UInt32 = 30) async {
        guard !isPruningCache else { return }
        isPruningCache = true
        storageActionIsError = false
        defer { isPruningCache = false }
        do {
            let res = try await client.pruneStorageCache(
                olderThanDays: olderThanDays,
                includeAiCache: false,
                aiCacheOnly: false
            )
            if res.prunedAttachments > 0 {
                let bytesText = PlumeByteFormatter.format(res.reclaimedAttachmentBytes, localeCode: effectiveLocaleCode)
                storageActionFeedback = String(
                    format: l("diagnostics.storage.feedback.pruned"),
                    Int(res.prunedAttachments),
                    bytesText
                )
            } else {
                storageActionFeedback = l("diagnostics.storage.feedback.nothing_to_prune")
            }
            if let stats = try? await client.storageStats() {
                storageBreakdown = stats
            }
        } catch {
            storageActionIsError = true
            storageActionFeedback = error.localizedDescription
        }
    }

    func clearAiCache() async {
        guard !isClearingAiCache else { return }
        isClearingAiCache = true
        storageActionIsError = false
        defer { isClearingAiCache = false }
        do {
            let res = try await client.pruneStorageCache(
                olderThanDays: nil,
                includeAiCache: true,
                aiCacheOnly: true
            )
            if res.clearedAiEntries > 0 {
                let bytesText = PlumeByteFormatter.format(res.reclaimedAiBytes, localeCode: effectiveLocaleCode)
                storageActionFeedback = String(
                    format: l("diagnostics.storage.feedback.ai_cleared"),
                    Int(res.clearedAiEntries),
                    bytesText
                )
            } else {
                storageActionFeedback = l("diagnostics.storage.feedback.ai_empty")
            }
            if let stats = try? await client.storageStats() {
                storageBreakdown = stats
            }
        } catch {
            storageActionIsError = true
            storageActionFeedback = error.localizedDescription
        }
    }

    func vacuumDatabase() async {
        guard !isVacuumingStorage else { return }
        isVacuumingStorage = true
        storageActionIsError = false
        defer { isVacuumingStorage = false }
        do {
            let res = try await client.vacuumStorage()
            if res.reclaimedBytes > 0 {
                let reclaimedText = PlumeByteFormatter.format(res.reclaimedBytes, localeCode: effectiveLocaleCode)
                storageActionFeedback = String(
                    format: l("diagnostics.storage.feedback.vacuumed"),
                    reclaimedText
                )
            } else {
                let afterText = PlumeByteFormatter.format(res.afterBytes, localeCode: effectiveLocaleCode)
                storageActionFeedback = String(
                    format: l("diagnostics.storage.feedback.vacuum_compact"),
                    afterText
                )
            }
            if let stats = try? await client.storageStats() {
                storageBreakdown = stats
            }
        } catch {
            storageActionIsError = true
            storageActionFeedback = error.localizedDescription
        }
    }

    func reconnect() async {
        if connectionMode == "local" {
            await launcher.ensureLocalDaemonRunning(socketPath: localSocketPath, demoMode: launchDemoMode)
        }
        await refreshAll()
        if isConnected {
            startEventLoop()
            if syncHealthReport == nil || storageBreakdown == nil {
                await refreshDiagnostics(force: true)
            }
        }
    }

    func refreshAll() async {
        do {
            let st = try await client.status()
            isConnected = true
            isDemoMode = st.demoMode
            totalUnread = st.totalUnread
            smartCounts = st.smartCounts
            statusError = nil
            updateDockBadge(st.totalUnread)

            async let accts = client.listAccounts()
            async let flds = client.listFolders()
            async let pr = client.listPresets()
            async let set = client.getSettings()
            async let otps = client.listOtps()
            async let trusted = client.listTrustedSenders()
            async let senderPrefs = client.listSenderPreferences()
            async let rules = client.listMailRules()
            async let savedViews = client.listSavedSearches()
            async let templates = client.listReplyTemplates()
            async let labelList = client.listLabels()
            let initialAliases = tempAliases
            async let aliases = client.listTempAliases()
            async let outbox = client.listOutbox(pendingOnly: false)
            let offlineQueueGen = offlineQueueGeneration
            async let offlineQ = client.offlineQueueList()
            async let recentUnread = client.listMessages(smartFolder: .unifiedInbox, unreadOnly: true, limit: 5)

            accounts = try await accts
            folders = try await flds
            presets = try await pr
            settings = try await set
            if shouldPersistLanguagePreference {
                UserDefaults.standard.set(settings.language, forKey: "plume.language")
            }
            NotificationService.shared.configure(localeCode: effectiveLocaleCode)
            otpRecords = try await otps
            trustedSenders = try await trusted
            if let loadedSenderPrefs = try? await senderPrefs {
                replaceSenderPreferences(loadedSenderPrefs)
            }
            if let loadedQueue = try? await offlineQ,
               offlineQueueGeneration == offlineQueueGen {
                offlineQueue = loadedQueue
            }
            if let loadedRules = try? await rules {
                mailRules = loadedRules
            }
            if let loadedSavedViews = try? await savedViews {
                savedSearches = loadedSavedViews
            }
            if let loadedTemplates = try? await templates {
                replyTemplates = loadedTemplates
            }
            if let loadedLabels = try? await labelList {
                labels = loadedLabels
            }
            let fetchedAliases = try await aliases
            let loadedOutbox = try await outbox
            if case .smart(.scheduled) = selection {
                outboxItems = OutboxQueuePartition.partition(loadedOutbox).allVisible
            } else {
                outboxItems = loadedOutbox
            }
            recentUnreadMessages = (try? await recentUnread) ?? recentUnreadMessages

            if composeState.accountId.isEmpty, let first = accounts.first {
                composeState.accountId = first.id
            }
            if applyTempAliases(fetchedAliases, replacing: initialAliases),
               initialAliases.isEmpty, selection != .smart(.tempMail), let aliasId = selectedTempAliasId {
                await selectTempAlias(aliasId)
            }
            await loadMessages()
            if isConnected, eventTask == nil {
                startEventLoop()
            }
        } catch {
            disconnect()
            statusError = error.localizedDescription
        }
    }
}
