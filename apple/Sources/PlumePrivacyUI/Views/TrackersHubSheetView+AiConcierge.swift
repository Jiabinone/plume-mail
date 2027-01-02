import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

extension TrackersHubSheetView {
    // MARK: - AI Concierge Drawer Slot

    @ViewBuilder
    var aiConciergeDrawerSlot: some View {
        if showAiConciergeDrawer {
            TrackersAiConciergeDrawerView(
                report: aiConciergeReport,
                items: allItems,
                isLoading: isGeneratingAiConcierge,
                errorMessage: aiConciergeError,
                isAiEnabled: isAiLive,
                isDemoActive: isDemoActive,
                localeCode: localeCode,
                targetLanguage: $aiTargetLanguage,
                onChangeLanguage: { _ in
                    Task { await runAiConciergeBrief(forceRefresh: false) }
                },
                onRefresh: {
                    Task { await runAiConciergeBrief(forceRefresh: true) }
                },
                onCopyBrief: { copyAiConciergeBrief() },
                onDraftSupport: { item, intent in
                    openAiOutreach(for: item, intent: intent)
                },
                onOpenSettings: { openAiSettings() },
                onCollapse: {
                    PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                        showAiConciergeDrawer = false
                    }
                }
            )
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.top, PlumeMetrics.space3)
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
        }
    }

    // MARK: - Lifecycle & Orchestration

    func initializeAiConciergeIfNeeded() {
        if !hasInitializedAiLanguage {
            hasInitializedAiLanguage = true
            let preferred = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
            if preferred.isEmpty {
                aiTargetLanguage = TrackersAiLanguage.from(code: localeCode)
            } else {
                aiTargetLanguage = TrackersAiLanguage.from(code: preferred)
            }
        }
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        Task { await hydrateCachedAiConciergeReport() }
    }

    func toggleAiConciergeDrawer() {
        let opening = !showAiConciergeDrawer
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiConciergeDrawer = opening
        }
        if opening && (aiConciergeReport == nil || aiConciergeReport?.targetLanguage != aiTargetLanguage) {
            Task { await runAiConciergeBrief(forceRefresh: false) }
        }
    }

    func hydrateCachedAiConciergeReport() async {
        let activeItems = TrackersAiConciergeEngine.cappedActiveItems(from: allItems)
        guard !activeItems.isEmpty else {
            aiConciergeReport = nil
            return
        }
        let cacheKey = TrackersAiConciergeEngine.cacheKey(
            items: activeItems,
            targetLanguage: aiTargetLanguage,
            glossaryFingerprint: TranslationGlossaryStore.shared.glossaryFingerprint
        )
        if let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = TrackersAiConciergeEngine.decodeCache(cachedJson),
           !(isAiLive && cached.isDemoFallback)
        {
            cached.fromCache = true
            aiConciergeReport = cached
        }
    }

    func runAiConciergeBrief(forceRefresh: Bool) async {
        aiConciergeError = nil
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let activeItems = TrackersAiConciergeEngine.cappedActiveItems(from: allItems)
        guard !activeItems.isEmpty else {
            aiConciergeReport = nil
            return
        }

        let cacheKey = TrackersAiConciergeEngine.cacheKey(
            items: activeItems,
            targetLanguage: aiTargetLanguage,
            glossaryFingerprint: TranslationGlossaryStore.shared.glossaryFingerprint
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = TrackersAiConciergeEngine.decodeCache(cachedJson),
           !(isAiLive && cached.isDemoFallback)
        {
            cached.fromCache = true
            aiConciergeReport = cached
            return
        }

        if isAiLive {
            if let anchorId = resolveConciergeAnchorMessageId(for: activeItems) {
                isGeneratingAiConcierge = true
                defer { isGeneratingAiConcierge = false }
                do {
                    let prompt = TrackersAiConciergeEngine.buildConciergePrompt(
                        items: activeItems,
                        targetLanguage: aiTargetLanguage,
                        glossaryEntries: TranslationGlossaryStore.shared.enabledEntries
                    )
                    let reply = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: aiTargetLanguage.aiLanguageCode
                    )
                    let parsed = TrackersAiConciergeEngine.parseConciergeResponse(
                        reply.body,
                        items: activeItems,
                        targetLanguage: aiTargetLanguage,
                        localeCode: localeCode
                    )
                    aiConciergeReport = parsed
                    if let encoded = TrackersAiConciergeEngine.encodeCache(parsed) {
                        try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                    }
                    return
                } catch {
                    if !isDemoActive {
                        aiConciergeError = TrackersAiConciergeL10n.format(
                            "trackers_ai.drawer.error_prefix",
                            localeCode: localeCode,
                            error.localizedDescription
                        )
                        aiConciergeReport = TrackersAiConciergeEngine.heuristicConciergeReport(
                            items: activeItems,
                            targetLanguage: aiTargetLanguage,
                            localeCode: localeCode
                        )
                        return
                    }
                }
            }
        }

        if isDemoActive {
            let demo = TrackersAiConciergeEngine.demoConciergeReport(
                items: activeItems,
                targetLanguage: aiTargetLanguage,
                localeCode: localeCode
            )
            aiConciergeReport = demo
            if let encoded = TrackersAiConciergeEngine.encodeCache(demo) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } else {
            aiConciergeReport = TrackersAiConciergeEngine.heuristicConciergeReport(
                items: activeItems,
                targetLanguage: aiTargetLanguage,
                localeCode: localeCode
            )
        }
    }

    func openAiOutreach(for item: TrackerHubItem, intent: TrackersAiSupportIntent? = nil) {
        activeAiOutreachRequest = TrackersAiOutreachRequest(
            item: item,
            initialIntent: intent ?? TrackersAiSupportIntent.defaultIntent(for: item.category)
        )
    }

    func openAiOutreachInCompose(
        item: TrackerHubItem,
        subject: String,
        body: String,
        targetLanguage: TrackersAiLanguage
    ) {
        store.prepareNewCompose()
        if !item.accountId.isEmpty && item.accountId != "demo-account" {
            store.composeState.accountId = item.accountId
        }
        let recipient = item.senderAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        if !recipient.isEmpty {
            store.composeState.to = recipient
        }
        store.composeState.subject = subject
        store.composeState.body = body + (store.composeState.body.isEmpty ? "" : "\n\n" + store.composeState.body)
        store.composeState.suggestedTranslateLanguage = targetLanguage.translationTarget
        activeAiOutreachRequest = nil
        dismiss()
        openWindow(id: "compose")
        store.showActionToast(
            TrackersAiConciergeL10n.string("trackers_ai.studio.toast_compose_ready", localeCode: localeCode)
        )
    }

    func copyAiConciergeBrief() {
        guard let aiConciergeReport else { return }
        let markdown = TrackersAiConciergeEngine.exportBriefMarkdown(
            report: aiConciergeReport,
            items: allItems,
            localeCode: localeCode
        )
        store.copyWithToast(
            value: markdown,
            label: TrackersAiConciergeL10n.string("trackers_ai.drawer.toast_copied", localeCode: localeCode)
        )
    }

    func openAiSettings() {
        store.selectedSettingsTab = .ai
        dismiss()
        openSettings()
    }

    private func resolveConciergeAnchorMessageId(for items: [TrackerHubItem]) -> String? {
        for item in items where store.messages.contains(where: { $0.id == item.messageId }) {
            return item.messageId
        }
        return store.selectedMessageId ?? store.messages.first?.id
    }
}
