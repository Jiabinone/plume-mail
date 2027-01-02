import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// AI Schedule Strategist drawer orchestration, SQLite KV caching, Glossary configuration,
/// Responses API execution, Markdown briefing export, and Reschedule Studio launch wiring.
extension UnifiedScheduleCalendarSheetView {
    var aiStrategistDrawerSlot: some View {
        UnifiedScheduleAiStrategistDrawerView(
            plan: aiPlan,
            isLoading: isRunningAiPlan,
            errorMessage: aiPlanError,
            hasVisibleEvents: !filteredEvents.isEmpty,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            localeCode: localeCode,
            targetLanguage: $aiTargetLanguage,
            didCopyMarkdown: didCopyAiPlanMarkdown,
            onRefresh: {
                triggerAiScheduleStrategist(forceRefresh: true)
            },
            onCopyMarkdown: {
                copyAiPlanMarkdown()
            },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiStrategist = false
                }
            },
            onOpenReschedule: { advice in
                openRescheduleForAdvice(advice)
            },
            onOpenAiSettings: {
                openAiSettingsFromSchedule()
            }
        )
    }

    func resolvedDefaultScheduleAiLanguage() -> TranslationTargetLanguage {
        let configured = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        if !configured.isEmpty && configured.lowercased() != "auto" {
            return configured.lowercased().hasPrefix("en") ? .en : TranslationTargetLanguage.from(code: configured)
        }
        return localeCode.lowercased().hasPrefix("en") ? .en : TranslationTargetLanguage.from(code: localeCode)
    }

    func toggleAiStrategistDrawer() {
        if !aiTargetLanguageInitialized {
            aiTargetLanguage = resolvedDefaultScheduleAiLanguage()
            aiTargetLanguageInitialized = true
        }
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiStrategist.toggle()
        }
        if showAiStrategist && aiPlan == nil && !isRunningAiPlan {
            triggerAiScheduleStrategist(forceRefresh: false)
        }
    }

    func triggerAiScheduleStrategist(forceRefresh: Bool) {
        aiPlanTask?.cancel()
        aiPlanTask = Task { @MainActor in
            await runAiScheduleStrategist(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    func runAiScheduleStrategist(forceRefresh: Bool) async {
        let visibleEvents = filteredEvents
        guard !visibleEvents.isEmpty else {
            aiPlan = nil
            return
        }

        aiPlanError = nil
        let targetLang = aiTargetLanguage
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)

        if !store.settings.ai.enabled {
            if isDemoActive {
                aiPlan = UnifiedScheduleAiEngine.demoPlan(
                    events: visibleEvents,
                    viewMode: viewMode,
                    periodTitle: periodTitle,
                    targetLanguage: targetLang,
                    localeCode: localeCode
                )
            } else {
                aiPlan = UnifiedScheduleAiEngine.heuristicFallbackPlan(
                    events: visibleEvents,
                    viewMode: viewMode,
                    periodTitle: periodTitle,
                    targetLanguage: targetLang,
                    localeCode: localeCode
                )
            }
            return
        }

        let glossaryTexts = visibleEvents.flatMap { [$0.title, $0.subtitle] }
        let glossary = UnifiedScheduleAiEngine.activeGlossaryEntries(
            matching: glossaryTexts,
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        let cacheKey = UnifiedScheduleAiEngine.planCacheKey(
            events: visibleEvents,
            viewMode: viewMode,
            targetLanguage: targetLang,
            glossaryFingerprint: glossary.fingerprint
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = UnifiedScheduleAiEngine.decodePlanCache(cachedJson, skipDemoEntries: true) {
            aiPlan = cached
            return
        }

        isRunningAiPlan = true
        defer { isRunningAiPlan = false }

        let prompt = UnifiedScheduleAiEngine.buildStrategistPrompt(
            events: visibleEvents,
            viewMode: viewMode,
            periodTitle: periodTitle,
            targetLanguage: targetLang,
            glossaryEntries: glossary.entries,
            calendar: calendar
        )

        do {
            let plan: UnifiedScheduleAiPlan
            if let anchorId = resolveStrategistAnchorMessageId(from: visibleEvents) {
                let reply = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: targetLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                plan = UnifiedScheduleAiEngine.parsePlan(
                    from: reply.body,
                    targetLanguage: targetLang,
                    events: visibleEvents,
                    localeCode: localeCode
                )
            } else {
                let seed = UnifiedScheduleAiEngine.demoPlan(
                    events: visibleEvents,
                    viewMode: viewMode,
                    periodTitle: periodTitle,
                    targetLanguage: targetLang,
                    localeCode: localeCode
                )
                let tr = try await store.client.aiTranslateText(
                    subject: seed.headline,
                    body: seed.summary,
                    targetLanguage: targetLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                plan = UnifiedScheduleAiPlan(
                    overloadTier: seed.overloadTier,
                    headline: tr.translatedSubject.isEmpty ? seed.headline : tr.translatedSubject,
                    summary: tr.translatedBody.isEmpty ? seed.summary : tr.translatedBody,
                    topPriorities: seed.topPriorities,
                    conflictAdvices: seed.conflictAdvices,
                    focusBlocks: seed.focusBlocks,
                    deadlineAlerts: seed.deadlineAlerts,
                    targetLanguage: targetLang,
                    isDemoFallback: false
                )
            }

            aiPlan = plan
            if !plan.isDemoFallback && !plan.isHeuristicOnly,
               let encoded = UnifiedScheduleAiEngine.encodePlanCache(plan) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiPlanError = error.localizedDescription
        }
    }

    func resolveStrategistAnchorMessageId(from events: [UnifiedScheduleEvent]) -> String? {
        let mailboxIds = Set((loadedMessages + store.messages).map(\.id))
        if let matched = events.compactMap(\.messageId).first(where: { mailboxIds.contains($0) }) {
            return matched
        }
        return loadedMessages.first?.id ?? store.messages.first?.id
    }

    func openRescheduleForAdvice(_ advice: UnifiedScheduleAiConflictAdvice) {
        if let matched = allEvents.first(where: { $0.id == advice.eventId })
            ?? allEvents.first(where: { $0.title.localizedCaseInsensitiveContains(advice.eventTitle) })
            ?? filteredEvents.first {
            rescheduleTargetEvent = matched
        }
    }

    func copyAiPlanMarkdown() {
        guard let plan = aiPlan else { return }
        let md = UnifiedScheduleAiEngine.exportPlanMarkdown(
            plan: plan,
            periodTitle: periodTitle,
            localeCode: localeCode
        )
        store.copyWithToast(value: md, label: UnifiedScheduleAiL10n.string("sched_ai.drawer.toast_copied_md", localeCode: localeCode))
        aiCopyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyAiPlanMarkdown = true }
        aiCopyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { didCopyAiPlanMarkdown = false }
        }
    }

    func openAiSettingsFromSchedule() {
        dismiss()
        store.selectedSettingsTab = .ai
        openSettings()
    }
}
