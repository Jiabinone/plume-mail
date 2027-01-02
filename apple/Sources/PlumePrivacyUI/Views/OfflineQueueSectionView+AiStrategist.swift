import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

extension OfflineQueueSectionView {
    var localeCode: String { store.effectiveLocaleCode }

    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var effectiveQueueItems: [OfflineMutationItem] {
        if !store.offlineQueue.items.isEmpty {
            return store.offlineQueue.items
        }
        return isDemoActive ? OfflineQueueAiEngine.demoQueueItems(localeCode: localeCode) : []
    }

    var offlineQueueAiHeaderButton: some View {
        Button {
            toggleOfflineQueueAiDrawer()
        } label: {
            HStack(spacing: 4) {
                if isRunningAiAudit {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                }
                Text(OfflineQueueAiL10n.string("oq_ai.entry.button", localeCode: localeCode))
                    .lineLimit(1)
            }
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        .fixedSize(horizontal: true, vertical: false)
        .help(OfflineQueueAiL10n.string("oq_ai.entry.button_help", localeCode: localeCode))
    }

    @ViewBuilder
    var offlineQueueAiDrawerSection: some View {
        if isAiDrawerExpanded || !effectiveQueueItems.isEmpty {
            SettingsRowDivider()
                .padding(.vertical, 6)

            OfflineQueueAiDrawerView(
                report: aiAuditReport,
                isLoading: isRunningAiAudit,
                isReplayingSafe: isReplayingSafeOnly,
                errorMessage: aiAuditError,
                feedbackMessage: aiFeedbackMessage,
                isAiEnabled: store.settings.ai.enabled,
                isDemoActive: isDemoActive,
                localeCode: localeCode,
                isExpanded: $isAiDrawerExpanded,
                onRefresh: {
                    scheduleOfflineQueueAiAudit(forceRefresh: true)
                },
                onReplaySafeOnly: {
                    Task { await replaySafeOfflineMutations() }
                },
                onRetryItem: { itemId in
                    Task { await retrySingleMutation(id: itemId) }
                },
                onDiscardItem: { itemId in
                    Task { await discardSingleMutation(id: itemId) }
                },
                onOpenStudio: {
                    showOfflineQueueAiStudio = true
                }
            )
            .padding(.bottom, 6)
        }
    }

    var offlineQueueAiStudioSheet: some View {
        OfflineQueueAiStudioSheetView(
            store: store,
            report: $aiAuditReport,
            isLoadingAudit: isRunningAiAudit,
            isReplayingSafe: isReplayingSafeOnly,
            isDemoActive: isDemoActive,
            onRefreshAudit: {
                scheduleOfflineQueueAiAudit(forceRefresh: true)
            },
            onReplaySafeOnly: {
                await replaySafeOfflineMutations()
            },
            onRetryItem: { itemId in
                await retrySingleMutation(id: itemId)
            },
            onDiscardItem: { itemId in
                await discardSingleMutation(id: itemId)
            }
        )
    }

    func toggleOfflineQueueAiDrawer() {
        let opening = !isAiDrawerExpanded
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            isAiDrawerExpanded = opening
        }
        if opening && aiAuditReport == nil {
            scheduleOfflineQueueAiAudit(forceRefresh: false)
        }
    }

    func bootstrapOfflineQueueAiIfNeeded() async {
        guard !effectiveQueueItems.isEmpty else { return }
        if isDemoActive && store.offlineQueue.items.isEmpty {
            isAiDrawerExpanded = true
        }
        await runOfflineQueueAiAudit(forceRefresh: false)
    }

    func scheduleOfflineQueueAiAudit(forceRefresh: Bool) {
        aiAuditTask?.cancel()
        aiAuditTask = Task {
            await runOfflineQueueAiAudit(forceRefresh: forceRefresh)
        }
    }

    func runOfflineQueueAiAudit(forceRefresh: Bool) async {
        let items = effectiveQueueItems
        guard !items.isEmpty else {
            aiAuditReport = nil
            aiAuditError = nil
            return
        }

        isRunningAiAudit = true
        aiAuditError = nil
        defer { isRunningAiAudit = false }

        let locale = localeCode
        let usingDemoItems = store.offlineQueue.items.isEmpty && isDemoActive
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: locale)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint

        let baseline = usingDemoItems
            ? OfflineQueueAiEngine.demoAuditReport(localeCode: locale, glossaryEntries: glossaryEntries)
            : OfflineQueueAiEngine.analyzeLocally(
                items: items,
                accounts: store.accounts,
                localeCode: locale,
                glossaryEntries: glossaryEntries,
                isDemoData: false
            )

        let cacheKey = OfflineQueueAiEngine.auditCacheKey(
            items: items,
            localeCode: locale,
            glossaryFingerprint: glossaryFp
        )

        let isAiLive = store.settings.ai.enabled
        if !forceRefresh,
           !usingDemoItems,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = OfflineQueueAiEngine.decodeAuditCache(cachedJson),
           !(isAiLive && !cached.usedLiveAi) {
            guard !Task.isCancelled else { return }
            aiAuditReport = cached
            return
        }

        if usingDemoItems && !isAiLive {
            guard !Task.isCancelled else { return }
            aiAuditReport = baseline
            return
        }

        if isAiLive {
            do {
                let uiLang = OfflineQueueAiLanguage.from(code: locale)
                let prompt = OfflineQueueAiEngine.buildAuditPrompt(
                    items: items,
                    accounts: store.accounts,
                    localeCode: locale,
                    glossaryEntries: glossaryEntries
                )
                let res = try await store.client.aiCompleteText(
                    system: "Offline Queue Bilingual Conflict Audit",
                    prompt: prompt,
                    scenario: "analysis",
                    outputLanguage: uiLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                )
                guard !Task.isCancelled else { return }
                let parsed = OfflineQueueAiEngine.parseAuditResponse(
                    res.text,
                    sourceItems: items,
                    accounts: store.accounts,
                    localeCode: locale,
                    glossaryEntries: glossaryEntries,
                    baseline: baseline
                )
                aiAuditReport = parsed
                if !usingDemoItems, let encoded = OfflineQueueAiEngine.encodeAuditCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            } catch {
                guard !Task.isCancelled else { return }
                if !isDemoActive {
                    aiAuditError = error.localizedDescription
                }
            }
        }

        aiAuditReport = baseline
    }

    func replaySafeOfflineMutations() async {
        guard let report = aiAuditReport else { return }
        let safeIds = report.safeItemIds
        guard !safeIds.isEmpty else {
            aiFeedbackMessage = OfflineQueueAiL10n.string("oq_ai.feedback.no_safe_items", localeCode: localeCode)
            return
        }

        isReplayingSafeOnly = true
        aiAuditError = nil
        defer { isReplayingSafeOnly = false }

        if store.offlineQueue.items.isEmpty && isDemoActive {
            let safeSet = Set(safeIds)
            let remaining = report.findings.filter { !safeSet.contains($0.itemId) }
            let remainingPhases = report.replayPhases.compactMap { phase -> OfflineQueueAiReplayPhase? in
                let kept = phase.itemIds.filter { !safeSet.contains($0) }
                guard !kept.isEmpty else { return nil }
                return OfflineQueueAiReplayPhase(
                    phaseNumber: phase.phaseNumber,
                    title: phase.title,
                    rationale: phase.rationale,
                    itemIds: kept
                )
            }
            aiAuditReport = OfflineQueueAiAuditReport(
                generatedAtTs: report.generatedAtTs,
                usedLiveAi: report.usedLiveAi,
                isFromCache: report.isFromCache,
                summaryHeadline: report.summaryHeadline,
                summaryNarrative: report.summaryNarrative,
                findings: remaining,
                replayPhases: remainingPhases,
                factCheck: OfflineQueueAiFactCheck(
                    passed: true,
                    verifiedItemCount: remaining.count,
                    destructiveGuardEnforced: remaining.contains(where: \.isDestructive),
                    warnings: report.factCheck.warnings
                ),
                isDemoData: true
            )
            let msg = OfflineQueueAiL10n.format(
                "oq_ai.feedback.safe_replayed",
                localeCode: localeCode,
                Int64(safeIds.count),
                Int64(report.riskyOrDestructiveCount)
            )
            aiFeedbackMessage = msg
            store.showActionToast(msg)
            return
        }

        let liveIds = Set(store.offlineQueue.items.map(\.id))
        var replayed = 0
        for id in safeIds where liveIds.contains(id) {
            await store.retryOfflineMutations(id: id)
            replayed += 1
        }
        let msg = OfflineQueueAiL10n.format(
            "oq_ai.feedback.safe_replayed",
            localeCode: localeCode,
            Int64(replayed),
            Int64(report.riskyOrDestructiveCount)
        )
        aiFeedbackMessage = msg
        store.showActionToast(msg)
        await runOfflineQueueAiAudit(forceRefresh: false)
    }

    func retrySingleMutation(id: String) async {
        if store.offlineQueue.items.isEmpty && isDemoActive {
            let subject = aiAuditReport?.findings.first(where: { $0.itemId == id })?.originalSubject ?? id
            let msg = OfflineQueueAiL10n.format("oq_ai.feedback.demo_retry", localeCode: localeCode, subject)
            aiFeedbackMessage = msg
            store.showActionToast(msg)
            return
        }
        await store.retryOfflineMutations(id: id)
        await runOfflineQueueAiAudit(forceRefresh: false)
    }

    func discardSingleMutation(id: String) async {
        if store.offlineQueue.items.isEmpty && isDemoActive {
            let subject = aiAuditReport?.findings.first(where: { $0.itemId == id })?.originalSubject ?? id
            if let report = aiAuditReport {
                let remaining = report.findings.filter { $0.itemId != id }
                aiAuditReport = OfflineQueueAiAuditReport(
                    generatedAtTs: report.generatedAtTs,
                    usedLiveAi: report.usedLiveAi,
                    isFromCache: report.isFromCache,
                    summaryHeadline: report.summaryHeadline,
                    summaryNarrative: report.summaryNarrative,
                    findings: remaining,
                    replayPhases: report.replayPhases,
                    factCheck: report.factCheck,
                    isDemoData: true
                )
            }
            let msg = OfflineQueueAiL10n.format("oq_ai.feedback.demo_discard", localeCode: localeCode, subject)
            aiFeedbackMessage = msg
            store.showActionToast(msg)
            return
        }
        await store.discardOfflineMutation(id: id)
        await runOfflineQueueAiAudit(forceRefresh: false)
    }

    // MARK: - Studio Tab 2 Static Helpers

    static func generateCatchUpDraft(
        store: AppStore,
        report: OfflineQueueAiAuditReport,
        language: OfflineQueueAiLanguage,
        userNote: String,
        isDemoActive: Bool,
        forceRefresh: Bool
    ) async -> (draft: OfflineQueueAiCatchUpDraft, errorMessage: String?) {
        let locale = store.effectiveLocaleCode
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: locale)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint

        let fallback = OfflineQueueAiEngine.localCatchUpDraft(
            report: report,
            language: language,
            uiLocaleCode: locale,
            userNote: userNote,
            isDemoData: isDemoActive && store.offlineQueue.items.isEmpty
        )

        let cacheKey = OfflineQueueAiEngine.catchUpCacheKey(
            report: report,
            language: language,
            uiLocaleCode: locale,
            userNote: userNote,
            glossaryFingerprint: glossaryFp
        )

        let isAiLive = store.settings.ai.enabled
        if !forceRefresh,
           !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = OfflineQueueAiEngine.decodeCatchUpCache(cachedJson) {
            return (cached, nil)
        }

        if isDemoActive && !isAiLive {
            return (fallback, nil)
        }

        if isAiLive {
            do {
                let prompt = OfflineQueueAiEngine.buildCatchUpPrompt(
                    findings: report.findings,
                    targetLanguage: language,
                    uiLocaleCode: locale,
                    userNote: userNote,
                    glossaryEntries: glossaryEntries
                )
                let res = try await store.client.aiCompleteText(
                    system: "Offline Queue Catch-Up Note",
                    prompt: prompt,
                    scenario: "compose",
                    outputLanguage: language.aiLanguageCode,
                    responseFormat: "json",
                    glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                )
                guard !Task.isCancelled else { return (fallback, nil) }
                let parsed = OfflineQueueAiEngine.parseCatchUpResponse(res.text, language: language, fallback: fallback)
                if !isDemoActive, let encoded = OfflineQueueAiEngine.encodeCatchUpCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return (parsed, nil)
            } catch {
                guard !Task.isCancelled else { return (fallback, nil) }
                return (fallback, isDemoActive ? nil : error.localizedDescription)
            }
        }

        return (fallback, nil)
    }

    static func openCatchUpInCompose(
        store: AppStore,
        draft: OfflineQueueAiCatchUpDraft,
        targetAccountId: String?
    ) {
        store.prepareNewCompose()
        let resolvedAcctId: String
        if let targetAccountId, store.accounts.contains(where: { $0.id == targetAccountId }) {
            resolvedAcctId = targetAccountId
        } else {
            resolvedAcctId = store.preferredAccountId
        }
        store.composeState.accountId = resolvedAcctId
        store.composeState.subject = draft.subject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: draft.body,
            signature: store.signatureForAccount(id: resolvedAcctId, context: .newMessage)
        )
        store.composeState.suggestedTranslateLanguage = draft.language.translationTargetLanguage
    }
}
