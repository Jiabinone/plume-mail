import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

extension StorageAndSyncHealthView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    @ViewBuilder
    var aiDoctorDrawerSection: some View {
        SyncStorageAiDoctorDrawerView(
            report: aiDoctorReport,
            isLoading: isRunningAiDoctor,
            errorMessage: aiDoctorError,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            localeCode: store.effectiveLocaleCode,
            isExpanded: $isAiDoctorDrawerExpanded,
            onRunDiagnosis: {
                scheduleAiDoctorDiagnosis(forceRefresh: true)
            },
            onOpenStudio: {
                aiDoctorInitialTab = .syncTranslator
                showAiDoctorSheet = true
            }
        )
    }

    var aiDoctorSheetContent: some View {
        SyncStorageAiDoctorSheetView(
            store: store,
            initialTab: aiDoctorInitialTab,
            report: $aiDoctorReport
        )
    }

    func scheduleAiDoctorDiagnosis(forceRefresh: Bool) {
        aiDoctorTask?.cancel()
        aiDoctorTask = Task {
            await runAiDoctorDiagnosis(forceRefresh: forceRefresh)
        }
    }

    func runAiDoctorDiagnosis(forceRefresh: Bool) async {
        isRunningAiDoctor = true
        aiDoctorError = nil
        defer { isRunningAiDoctor = false }
        let result = await Self.performAiDoctorDiagnosis(
            store: store,
            isDemoActive: isDemoActive,
            forceRefresh: forceRefresh
        )
        guard !Task.isCancelled else { return }
        aiDoctorReport = result.report
        aiDoctorError = result.errorMessage
    }

    static func performAiDoctorDiagnosis(
        store: AppStore,
        isDemoActive: Bool,
        forceRefresh: Bool
    ) async -> (report: SyncStorageAiDiagnosticReport, errorMessage: String?) {
        let locale = store.effectiveLocaleCode
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: locale)

        let syncIn = SyncStorageAiDoctorEngine.effectiveSyncReportForDemo(store.syncHealthReport, isDemo: isDemoActive)
        let storageIn = SyncStorageAiDoctorEngine.effectiveStorageForDemo(store.storageBreakdown, isDemo: isDemoActive)
        let baseline = isDemoActive
            ? SyncStorageAiDoctorEngine.demoDiagnosticReport(
                syncReport: store.syncHealthReport,
                storage: store.storageBreakdown,
                localeCode: locale
            )
            : SyncStorageAiDoctorEngine.diagnoseLocally(
                syncReport: syncIn,
                storage: storageIn,
                localeCode: locale
            )

        let cacheKey = SyncStorageAiDoctorEngine.diagnosisCacheKey(
            syncReport: syncIn,
            storage: storageIn,
            localeCode: locale,
            glossaryFingerprint: TranslationGlossaryStore.shared.glossaryFingerprint
        )

        let isAiLive = store.settings.ai.enabled
        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = SyncStorageAiDoctorEngine.decodeDiagnosisCache(cachedJson),
           !(isAiLive && cached.isDemoFallback)
        {
            return (cached, nil)
        }

        if isDemoActive && !isAiLive {
            return (baseline, nil)
        }

        var errorMsg: String? = nil
        if isAiLive {
            do {
                let uiLang = TranslationTargetLanguage.from(code: locale)
                let prompt = SyncStorageAiDoctorEngine.buildDiagnosisPrompt(
                    syncReport: syncIn,
                    storage: storageIn,
                    glossaryEntries: TranslationGlossaryStore.shared.enabledEntries
                )
                let res = try await store.client.aiCompleteText(
                    system: "Sync & Storage Health Diagnosis",
                    prompt: prompt,
                    scenario: "analysis",
                    outputLanguage: uiLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                )
                guard !Task.isCancelled else { return (baseline, nil) }
                let parsed = SyncStorageAiDoctorEngine.parseDiagnosisResponse(
                    res.text,
                    baseline: baseline,
                    syncReport: syncIn,
                    storage: storageIn
                )
                if let encoded = SyncStorageAiDoctorEngine.encodeDiagnosisCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return (parsed, nil)
            } catch {
                guard !Task.isCancelled else { return (baseline, nil) }
                if !isDemoActive {
                    errorMsg = error.localizedDescription
                }
            }
        }

        return (baseline, errorMsg)
    }
}
