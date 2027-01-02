import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension FocusHeldTriageSectionView {
    // MARK: - AI Catch-Up Briefing Header Trigger, Drawer Slot & Studio Sheet

    var aiCatchUpHeaderButton: some View {
        Button {
            toggleAiDrawer()
        } label: {
            HStack(spacing: 3.5) {
                if isLoadingAiBrief {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.65)
                        .frame(width: 10, height: 10)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                Text(FocusCatchUpAiL10n.string("catchup_ai.trigger", localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isAiDrawerExpanded ? palette.inkOnAccent : palette.accentAi)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(
                Capsule().fill(isAiDrawerExpanded ? palette.accentAi : palette.accentAiSoft)
            )
            .overlay(
                Capsule().strokeBorder(
                    palette.accentAi.opacity(isAiDrawerExpanded ? 0 : 0.28),
                    lineWidth: 0.8
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .help(FocusCatchUpAiL10n.string("catchup_ai.trigger_help", localeCode: localeCode))
    }

    var aiCatchUpDrawerSlot: some View {
        FocusCatchUpAiDrawerView(
            brief: aiBrief,
            isLoading: isLoadingAiBrief,
            errorMessage: aiBriefError,
            targetLanguage: aiTargetLanguage,
            isAiEnabled: store.settings.ai.enabled,
            isDemoMode: store.isDemoMode || store.launchDemoMode,
            localeCode: localeCode,
            onSelectTargetLanguage: { lang in
                guard aiTargetLanguage != lang else { return }
                aiTargetLanguage = lang
                triggerAiBriefRefresh(forceRefresh: false)
            },
            onRefresh: {
                triggerAiBriefRefresh(forceRefresh: true)
            },
            onOpenStudio: {
                if aiBrief == nil && !isLoadingAiBrief {
                    triggerAiBriefRefresh(forceRefresh: false)
                }
                showAiTriageSheet = true
            },
            onOpenAiSettings: {
                store.selectedSettingsTab = .ai
                openSettings()
            }
        )
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    var aiTriageStudioSheet: some View {
        FocusCatchUpAiTriageSheetView(
            controller: controller,
            store: store,
            localeCode: localeCode,
            brief: aiBrief,
            isLoadingBrief: isLoadingAiBrief,
            briefError: aiBriefError,
            targetLanguage: aiTargetLanguage,
            onSelectTargetLanguage: { lang in
                guard aiTargetLanguage != lang else { return }
                aiTargetLanguage = lang
                triggerAiBriefRefresh(forceRefresh: true)
            },
            onRefreshBrief: {
                triggerAiBriefRefresh(forceRefresh: true)
            },
            onExecuteBatchPlan: { actionsById in
                await executeAiBatchPlan(actionsById: actionsById)
            },
            onOpenMessage: { messageId in
                showAiTriageSheet = false
                controller.removeHeldNotification(id: messageId)
                onOpenMessage(messageId)
            }
        )
    }

    // MARK: - AI Pipeline

    func toggleAiDrawer() {
        let shouldExpand = !isAiDrawerExpanded
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isAiDrawerExpanded = shouldExpand
        }
        if shouldExpand && aiBrief == nil && !isLoadingAiBrief {
            triggerAiBriefRefresh(forceRefresh: false)
        }
    }

    func triggerAiBriefRefresh(forceRefresh: Bool) {
        aiLoadTask?.cancel()
        aiLoadTask = Task {
            await runAiCatchUpBrief(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    func runAiCatchUpBrief(forceRefresh: Bool) async {
        let items = classifiedItems
        guard !items.isEmpty else {
            aiBrief = nil
            aiBriefError = nil
            return
        }

        let isDemo = store.isDemoMode || store.launchDemoMode
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemo, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFingerprint = TranslationGlossaryStore.shared.glossaryFingerprint
        let cacheKey = FocusCatchUpAiEngine.cacheKey(
            items: items,
            targetLanguage: aiTargetLanguage,
            glossaryFingerprint: glossaryFingerprint
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let envelope = FocusCatchUpAiEngine.decodeBriefEnvelope(from: cachedJson),
           !envelope.isExpired(),
           (!envelope.brief.isDemo || !store.settings.ai.enabled) {
            aiBrief = envelope.brief
            aiBriefError = nil
            return
        }

        if store.settings.ai.enabled {
            isLoadingAiBrief = true
            defer { isLoadingAiBrief = false }
            aiBriefError = nil

            let prompt = FocusCatchUpAiEngine.buildBriefPrompt(
                items: items,
                targetLanguage: aiTargetLanguage,
                uiLocale: localeCode,
                glossaryEntries: glossaryEntries
            )
            let anchorId = items.first(where: { $0.matchedSummary != nil })?.id
                ?? store.messages.first?.id
                ?? items.first?.id
                ?? "focus-catchup-anchor"

            do {
                let result = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: aiTargetLanguage.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                let parsed = FocusCatchUpAiEngine.parseBriefResponse(
                    result.body,
                    items: items,
                    targetLanguage: aiTargetLanguage,
                    localeCode: localeCode,
                    glossaryCount: glossaryEntries.count
                )
                aiBrief = parsed
                if !isDemo,
                   let encoded = FocusCatchUpAiEngine.encodeBriefEnvelope(FocusAiCacheEnvelope(brief: parsed)) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            } catch {
                guard !Task.isCancelled else { return }
                if let completed = try? await store.client.aiCompleteText(
                    system: "Focus Catch-Up Brief",
                    prompt: prompt,
                    scenario: "analysis",
                    outputLanguage: aiTargetLanguage.aiLanguageCode,
                    responseFormat: "json",
                    glossary: nil
                ) {
                    guard !Task.isCancelled else { return }
                    let parsed = FocusCatchUpAiEngine.parseBriefResponse(
                        completed.text,
                        items: items,
                        targetLanguage: aiTargetLanguage,
                        localeCode: localeCode,
                        glossaryCount: glossaryEntries.count
                    )
                    if !parsed.isHeuristicFallback {
                        aiBrief = parsed
                        if !isDemo,
                           let encoded = FocusCatchUpAiEngine.encodeBriefEnvelope(FocusAiCacheEnvelope(brief: parsed)) {
                            try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                        }
                        return
                    }
                }
                aiBriefError = isDemo ? nil : error.localizedDescription
            }
        }

        if isDemo {
            aiBrief = FocusCatchUpAiEngine.demoBrief(
                items: items,
                targetLanguage: aiTargetLanguage,
                localeCode: localeCode,
                glossaryAppliedCount: glossaryEntries.count
            )
            aiBriefError = nil
        } else {
            aiBrief = FocusCatchUpAiEngine.heuristicBrief(
                items: items,
                targetLanguage: aiTargetLanguage,
                localeCode: localeCode,
                glossaryAppliedCount: glossaryEntries.count
            )
        }
    }

    @MainActor
    func executeAiBatchPlan(actionsById: [String: FocusAiRecommendedAction]) async -> Int {
        guard !actionsById.isEmpty, !isProcessingBatch else { return 0 }
        isProcessingBatch = true
        defer { isProcessingBatch = false }

        let itemsById = Dictionary(classifiedItems.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var readSummaries: [MessageSummary] = []
        var archiveSummaries: [MessageSummary] = []
        var snoozeSummaries: [MessageSummary] = []
        var syntheticIds: Set<String> = []
        var openTargets: [String] = []

        for (id, action) in actionsById {
            guard let item = itemsById[id] else { continue }
            if action == .openNow {
                openTargets.append(id)
                continue
            }
            if let summary = await resolveSummary(for: item) {
                switch action {
                case .markRead: readSummaries.append(summary)
                case .archive: archiveSummaries.append(summary)
                case .snooze1h: snoozeSummaries.append(summary)
                case .openNow: break
                }
            } else if item.id.hasPrefix("demo:held:") {
                syntheticIds.insert(item.id)
            }
        }

        var processedIds = syntheticIds
        if !readSummaries.isEmpty, await store.setMessagesRead(readSummaries, isRead: true) {
            processedIds.formUnion(readSummaries.map(\.id))
        }
        if !archiveSummaries.isEmpty, await store.archiveMessages(archiveSummaries) {
            processedIds.formUnion(archiveSummaries.map(\.id))
        }
        for summary in snoozeSummaries {
            await store.snoozeMessage(summary, hours: 1)
            processedIds.insert(summary.id)
        }
        if let firstOpenId = openTargets.first {
            processedIds.formUnion(openTargets)
            controller.removeHeldNotifications(ids: processedIds)
            showAiTriageSheet = false
            onOpenMessage(firstOpenId)
        } else if !processedIds.isEmpty {
            controller.removeHeldNotifications(ids: processedIds)
        }

        let processedCount = processedIds.count
        if processedCount > 0 {
            showFeedback(
                FocusCatchUpAiL10n.format("catchup_ai.studio.executed_toast", localeCode: localeCode, Int64(processedCount))
            )
            if !classifiedItems.isEmpty {
                triggerAiBriefRefresh(forceRefresh: false)
            } else {
                aiBrief = nil
                isAiDrawerExpanded = false
            }
        } else {
            showFeedback(lc("catchup.feedback.unavailable"))
        }
        return processedCount
    }
}
