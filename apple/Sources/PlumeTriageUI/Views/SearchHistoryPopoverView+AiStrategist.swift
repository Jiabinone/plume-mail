import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Shared async loader for `SearchHistoryPopoverView` and `SearchHistoryAiStudioSheetView`:
/// handles translation-cache lookup, live `ai.complete_text` execution, and deterministic fallback.
enum SearchHistoryAiReportLoader {
    @MainActor
    static func fetchReport(
        store: AppStore,
        focusQuery: String,
        recentEntries: [RecentSearchEntry],
        currentHitCount: Int,
        targetLanguage: SearchHistoryAiTargetLanguage,
        isDemoActive: Bool,
        isAiEnabled: Bool,
        forceRefresh: Bool,
        onLoadingChanged: ((Bool) -> Void)? = nil
    ) async -> SearchHistoryAiReport? {
        let currentLocale = store.effectiveLocaleCode
        let trimmedFocus = focusQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: currentLocale)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFingerprint = TranslationGlossaryStore.shared.glossaryFingerprint
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        let key = SearchHistoryAiEngine.cacheKey(
            focusQuery: trimmedFocus,
            recentQueries: recentEntries.map(\.query),
            currentHitCount: currentHitCount,
            targetLanguage: targetLanguage,
            localeCode: currentLocale,
            glossaryFingerprint: glossaryFingerprint
        )

        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: key),
           let cached = SearchHistoryAiEngine.decodeReport(cachedJson),
           (cached.usedLiveAi || !isAiEnabled) {
            guard !Task.isCancelled else { return nil }
            return cached
        }

        if isAiEnabled && !isDemoActive {
            onLoadingChanged?(true)
            defer { onLoadingChanged?(false) }

            let prompt = SearchHistoryAiEngine.buildPrompt(
                focusQuery: trimmedFocus,
                recentEntries: recentEntries,
                currentHitCount: currentHitCount,
                targetLanguage: targetLanguage,
                uiLocaleCode: currentLocale,
                glossaryEntries: glossaryEntries
            )
            if let res = try? await store.client.aiCompleteText(
                system: "Plume Search History Bilingual Query Strategist",
                prompt: prompt,
                scenario: "analysis",
                outputLanguage: targetLanguage.aiLanguageCode,
                responseFormat: "json",
                glossary: glossaryParams
            ) {
                guard !Task.isCancelled else { return nil }
                let parsed = SearchHistoryAiEngine.parseResponse(
                    rawText: res.text,
                    focusQuery: trimmedFocus,
                    recentEntries: recentEntries,
                    currentHitCount: currentHitCount,
                    targetLanguage: targetLanguage,
                    uiLocaleCode: currentLocale,
                    glossaryCount: glossaryEntries.count
                )
                if let encoded = SearchHistoryAiEngine.encodeReport(parsed) {
                    try? await store.client.setTranslationCache(key: key, contentJson: encoded)
                }
                return parsed
            }
        }

        guard !Task.isCancelled else { return nil }
        return SearchHistoryAiEngine.buildOfflineReport(
            focusQuery: trimmedFocus,
            recentEntries: recentEntries,
            currentHitCount: currentHitCount,
            targetLanguage: targetLanguage,
            uiLocaleCode: currentLocale,
            isDemo: isDemoActive,
            glossaryCount: glossaryEntries.count
        )
    }
}

extension SearchHistoryPopoverView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var isAiEnabled: Bool {
        store.settings.ai.enabled
    }

    var effectiveFocusQuery: String {
        let active = store.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !active.isEmpty { return active }
        return recentEntries.first?.query ?? ""
    }

    var currentHitCount: Int {
        store.messages.count
    }

    var aiHeaderToggleButton: some View {
        Button {
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                showAiDrawer.toggle()
            }
            if showAiDrawer && aiReport == nil {
                scheduleAiReportLoad(forceRefresh: false)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(showAiDrawer ? palette.inkOnAccent : palette.accentAi)
                Text(SearchHistoryAiL10n.string("search_ai.header.toggle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(showAiDrawer ? palette.inkOnAccent : palette.inkPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(showAiDrawer ? palette.accentAi : palette.accentAiSoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentAi.opacity(palette.isDark ? 0.45 : 0.30),
                    lineWidth: 0.75
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .help(SearchHistoryAiL10n.string("search_ai.header.toggle_help", localeCode: localeCode))
    }

    @ViewBuilder
    var aiStrategistSection: some View {
        if showAiDrawer {
            SearchHistoryAiDrawerView(
                localeCode: localeCode,
                focusQuery: effectiveFocusQuery,
                currentHitCount: currentHitCount,
                report: aiReport,
                isLoading: isLoadingAiReport,
                isDemoActive: isDemoActive,
                isAiEnabled: isAiEnabled,
                onApplyQuery: { query in
                    store.applyRecentSearchQuery(query)
                    isPresented = false
                },
                onRefresh: {
                    scheduleAiReportLoad(forceRefresh: true)
                },
                onOpenStudio: { mode in
                    onOpenStudio(mode, aiReport, aiTargetLanguage)
                    isPresented = false
                },
                onCollapse: {
                    PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                        showAiDrawer = false
                    }
                }
            )
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
        }
    }

    func prepareAiStrategistOnAppear() {
        aiTargetLanguage = SearchHistoryAiTargetLanguage.defaultTarget(
            for: localeCode,
            query: effectiveFocusQuery
        )
        let activeTrimmed = store.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !activeTrimmed.isEmpty && currentHitCount == 0 {
            showAiDrawer = true
        }
        if showAiDrawer && aiReport == nil {
            scheduleAiReportLoad(forceRefresh: false)
        }
    }

    func scheduleAiReportLoad(forceRefresh: Bool) {
        aiLoadTask?.cancel()
        aiLoadGeneration &+= 1
        let generation = aiLoadGeneration
        let entries = recentEntries
        let focus = effectiveFocusQuery
        let hits = currentHitCount
        let targetLang = aiTargetLanguage
        let demo = isDemoActive
        let aiEnabled = isAiEnabled

        aiLoadTask = Task { @MainActor in
            let fetched = await SearchHistoryAiReportLoader.fetchReport(
                store: store,
                focusQuery: focus,
                recentEntries: entries,
                currentHitCount: hits,
                targetLanguage: targetLang,
                isDemoActive: demo,
                isAiEnabled: aiEnabled,
                forceRefresh: forceRefresh,
                onLoadingChanged: { loading in
                    if generation == aiLoadGeneration {
                        isLoadingAiReport = loading
                    }
                }
            )
            guard generation == aiLoadGeneration, !Task.isCancelled, let fetched else { return }
            aiReport = fetched
        }
    }
}
