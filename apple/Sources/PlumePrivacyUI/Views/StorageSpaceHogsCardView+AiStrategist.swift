import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

extension StorageSpaceHogsCardView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var effectiveReportForAi: StorageSpaceHogsReport? {
        StorageSpaceHogsAiEngine.effectiveDemoReport(from: report, isDemo: isDemoActive)
    }

    var aiStrategistHeaderButton: some View {
        PlumeSubtlePillButton(
            title: StorageSpaceHogsAiL10n.string(
                showAiDrawer ? "hog_ai.entry.pill_hide" : "hog_ai.entry.pill",
                localeCode: localeCode
            ),
            systemImage: "sparkles",
            prominentTint: palette.accentAi,
            horizontalPadding: 8,
            isLoading: isRunningAiEvaluation,
            isDisabled: isLoading || (effectiveReportForAi?.isEmpty ?? true)
        ) {
            toggleAiDrawer()
        }
        .help(StorageSpaceHogsAiL10n.string("hog_ai.entry.pill_help", localeCode: localeCode))
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    var aiSummaryStrip: some View {
        if !showAiDrawer, let aiReport, !(effectiveReportForAi?.isEmpty ?? true) {
            let safeStr = StorageSpaceHogsReport.formattedBytes(aiReport.safeReclaimableBytes, localeCode: localeCode)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    aiSummaryLabel(aiReport: aiReport, safeStr: safeStr)
                    Spacer(minLength: 6)
                    aiSummaryButtons
                }

                VStack(alignment: .leading, spacing: 6) {
                    aiSummaryLabel(aiReport: aiReport, safeStr: safeStr)
                    HStack(spacing: 6) {
                        aiSummaryButtons
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft.opacity(0.65))
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1)
            )
        }
    }

    private func aiSummaryLabel(aiReport: StorageSpaceHogsAiReport, safeStr: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(
                StorageSpaceHogsAiL10n.format(
                    "hog_ai.entry.summary_strip",
                    localeCode: localeCode,
                    Int64(aiReport.safeCount),
                    safeStr,
                    Int64(aiReport.protectedCount)
                )
            )
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkPrimary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var aiSummaryButtons: some View {
        Button {
            toggleAiDrawer()
        } label: {
            Text(StorageSpaceHogsAiL10n.string("hog_ai.entry.pill", localeCode: localeCode))
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        .fixedSize(horizontal: true, vertical: false)

        Button {
            showAiStudio = true
        } label: {
            Text(StorageSpaceHogsAiL10n.string("hog_ai.drawer.cta_open_studio", localeCode: localeCode))
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    var aiStrategistDrawerSlot: some View {
        if showAiDrawer {
            StorageSpaceHogsAiDrawerView(
                report: effectiveReportForAi,
                aiReport: aiReport,
                isLoading: isRunningAiEvaluation,
                isEvicting: isBulkEvicting || !evictingIds.isEmpty,
                errorMessage: aiEvaluationError,
                isAiEnabled: store.settings.ai.enabled,
                isDemoActive: isDemoActive,
                localeCode: localeCode,
                onRefresh: {
                    scheduleAiEvaluation(forceRefresh: true)
                },
                onEvictSafeOnly: {
                    showSafeEvictConfirm = true
                },
                onOpenStudio: {
                    showAiStudio = true
                },
                onOpenAiSettings: {
                    store.selectedSettingsTab = .ai
                    openSettings()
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

    @ViewBuilder
    var aiStudioSheetContent: some View {
        if let activeReport = effectiveReportForAi {
            StorageSpaceHogsAiStudioSheetView(
                store: store,
                sourceReport: activeReport,
                aiReport: $aiReport,
                isLoadingAi: isRunningAiEvaluation,
                isEvicting: isBulkEvicting || !evictingIds.isEmpty,
                onRefreshAi: {
                    scheduleAiEvaluation(forceRefresh: true)
                },
                onEvictMessageIds: { ids in
                    await evictAiSelectedIds(ids)
                }
            )
        }
    }

    func toggleAiDrawer() {
        let opening = !showAiDrawer
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiDrawer = opening
        }
        if opening && (aiReport == nil || !aiReportMatchesCurrentReport) {
            scheduleAiEvaluation(forceRefresh: false)
        }
    }

    private var aiReportMatchesCurrentReport: Bool {
        guard let aiReport, let activeReport = effectiveReportForAi else { return false }
        let aiIds = Set(aiReport.findings.map(\.messageId))
        let srcIds = Set(activeReport.topMessages.map(\.messageId))
        return aiIds == srcIds
    }

    func scheduleAiEvaluation(forceRefresh: Bool) {
        aiEvaluationTask?.cancel()
        aiEvaluationTask = Task {
            await runAiEvaluation(forceRefresh: forceRefresh)
        }
    }

    func runAiEvaluation(forceRefresh: Bool) async {
        guard let activeReport = effectiveReportForAi, !activeReport.isEmpty else {
            aiReport = nil
            aiEvaluationError = nil
            return
        }

        isRunningAiEvaluation = true
        aiEvaluationError = nil
        defer { isRunningAiEvaluation = false }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint

        let baseline = isDemoActive
            ? StorageSpaceHogsAiEngine.demoReport(for: activeReport, localeCode: localeCode)
            : StorageSpaceHogsAiEngine.analyzeLocally(report: activeReport, localeCode: localeCode, isDemo: false)

        let cacheKey = StorageSpaceHogsAiEngine.cacheKey(
            report: activeReport,
            localeCode: localeCode,
            glossaryFingerprint: glossaryFp
        )

        let isAiLive = store.settings.ai.enabled
        if !forceRefresh,
           !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = StorageSpaceHogsAiEngine.decodeCache(cachedJson),
           !(isAiLive && cached.isDemoFallback)
        {
            guard !Task.isCancelled else { return }
            aiReport = cached
            return
        }

        if isDemoActive && !isAiLive {
            guard !Task.isCancelled else { return }
            aiReport = baseline
            return
        }

        if isAiLive {
            do {
                let uiLang = TranslationTargetLanguage.from(code: localeCode)
                let prompt = StorageSpaceHogsAiEngine.buildPrompt(
                    report: activeReport,
                    localeCode: localeCode,
                    glossary: glossaryEntries
                )
                let res = try await store.client.aiCompleteText(
                    system: "Storage Space Hogs Retention Strategy",
                    prompt: prompt,
                    scenario: "analysis",
                    outputLanguage: uiLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                )
                guard !Task.isCancelled else { return }
                let parsed = StorageSpaceHogsAiEngine.parseAiResponse(
                    res.text,
                    fallbackReport: baseline,
                    report: activeReport,
                    localeCode: localeCode
                )
                aiReport = parsed
                if !isDemoActive, let encoded = StorageSpaceHogsAiEngine.encodeCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            } catch {
                guard !Task.isCancelled else { return }
                if !isDemoActive {
                    aiEvaluationError = error.localizedDescription
                }
            }
        }

        guard !Task.isCancelled else { return }
        aiReport = baseline
    }

    func evictAiSafeOnly() async {
        guard let ids = aiReport?.safeToEvictMessageIds, !ids.isEmpty else { return }
        await evictAiSelectedIds(ids)
    }

    func evictAiSelectedIds(_ messageIds: [String]) async {
        guard !messageIds.isEmpty else { return }
        isBulkEvicting = true
        defer { isBulkEvicting = false }
        await performEviction(messageIds: messageIds)
        await runAiEvaluation(forceRefresh: false)
    }

    func applyDemoEvictionIfNeeded(messageIds: [String]) -> Bool {
        let demoIds = Set(messageIds.filter { $0.hasPrefix("demo-hog-") })
        guard isDemoActive && !demoIds.isEmpty, let current = report else {
            return false
        }

        let evicted = current.topMessages.filter { demoIds.contains($0.messageId) }
        let remaining = current.topMessages.filter { !demoIds.contains($0.messageId) }
        let reclaimedBytes = evicted.reduce(UInt64(0)) { $0 + $1.totalBytes }
        let totalRemaining = remaining.reduce(UInt64(0)) { $0 + $1.totalBytes }

        report = StorageSpaceHogsReport(
            topMessages: remaining,
            topSenders: current.topSenders,
            totalReclaimableBytes: totalRemaining
        )
        let bytesStr = StorageSpaceHogsReport.formattedBytes(reclaimedBytes, localeCode: localeCode)
        feedbackMessage = StorageSpaceHogsAiL10n.format(
            "hog_ai.brief.toast_evicted",
            localeCode: localeCode,
            Int64(evicted.count),
            bytesStr
        )
        feedbackIsError = false
        return true
    }
}
