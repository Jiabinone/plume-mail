import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension OutboxFailedSummaryBar {
    var safeRetryableIds: [String] {
        OutboxRecoveryAiEngine.safeRetryableItemIds(from: store.outboxItems)
    }

    var hasMixedSafeRetry: Bool {
        !safeRetryableIds.isEmpty && safeRetryableIds.count < failedCount
    }

    @MainActor
    func retrySafeOutboxItems(_ ids: [String]) async {
        guard !ids.isEmpty, !isRetryingSafeOnly else { return }
        isRetryingSafeOnly = true
        defer { isRetryingSafeOnly = false }

        var succeeded = 0
        for id in ids {
            if await store.retryFailedOutbox(id: id) {
                succeeded += 1
            }
        }
        if succeeded > 0 {
            store.showActionToast(
                OutboxRecoveryAiL10n.format(
                    "outbox_ai.banner.safe_retry_toast",
                    localeCode: store.effectiveLocaleCode,
                    Int64(succeeded)
                )
            )
        }
    }
}

extension OutboxRecoveryDetailCard {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var aiDoctorToggleButton: some View {
        let localeCode = store.effectiveLocaleCode
        return Button {
            toggleAiDoctorDrawer()
        } label: {
            HStack(spacing: 4) {
                if isRunningAiDoctor {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.72)
                        .frame(width: 11, height: 11)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                }
                Text(OutboxRecoveryAiL10n.string("outbox_ai.card.doctor_button", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(showAiDrawer ? .semibold : .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(showAiDrawer ? palette.accentAi : palette.inkPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(showAiDrawer ? palette.accentAiSoft : palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        showAiDrawer ? palette.accentAi.opacity(0.38) : palette.borderSubtle,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .fixedSize(horizontal: true, vertical: false)
        .help(OutboxRecoveryAiL10n.string("outbox_ai.card.doctor_button_help", localeCode: localeCode))
        .focusEffectDisabled()
    }

    @ViewBuilder
    var aiDoctorDrawerSlot: some View {
        if showAiDrawer {
            OutboxRecoveryAiDrawerView(
                localeCode: store.effectiveLocaleCode,
                isDemoActive: isDemoActive,
                isAiEnabled: store.settings.ai.enabled,
                diagnosis: aiDiagnosis,
                isLoading: isRunningAiDoctor,
                errorMessage: aiErrorMessage,
                isActionBusy: isBusy,
                onRefresh: { scheduleAiDiagnosis(forceRefresh: true) },
                onOpenStudio: { showAiStudioSheet = true },
                onCollapse: {
                    withAnimation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion)) {
                        showAiDrawer = false
                    }
                },
                onStepAction: { hint in
                    handleChecklistStepAction(hint)
                }
            )
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
        }
    }

    var aiDoctorStudioSheet: some View {
        let activeDiagnosis = aiDiagnosis ?? fallbackDiagnosis()
        return OutboxRecoveryAiStudioSheetView(
            store: store,
            item: item,
            initialDiagnosis: activeDiagnosis,
            isDemoActive: isDemoActive,
            onRetryNow: { triggerSingleRetry() },
            onRestoreDraft: { triggerRestoreToDraft() }
        )
    }

    func toggleAiDoctorDrawer() {
        let opening = !showAiDrawer
        withAnimation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion)) {
            showAiDrawer = opening
        }
        if opening {
            let needsLoad = aiDiagnosis == nil
                || aiDiagnosis?.itemId != item.id
                || aiDiagnosis?.localeCode != store.effectiveLocaleCode
            if needsLoad {
                scheduleAiDiagnosis(forceRefresh: false)
            }
        }
    }

    func scheduleAiDiagnosis(forceRefresh: Bool) {
        aiDoctorTask?.cancel()
        aiDoctorTask = Task {
            await runAiDiagnosis(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    func runAiDiagnosis(forceRefresh: Bool) async {
        let localeCode = store.effectiveLocaleCode
        aiErrorMessage = nil
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)

        if isDemoActive {
            aiDiagnosis = OutboxRecoveryAiEngine.demoDiagnosis(for: item, localeCode: localeCode)
            return
        }

        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let cacheKey = OutboxRecoveryAiEngine.cacheKey(
            item: item,
            localeCode: localeCode,
            glossaryEntries: glossaryEntries
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = OutboxRecoveryAiEngine.decodeCache(cachedJson),
           (!cached.isHeuristicFallback || !store.settings.ai.enabled) {
            aiDiagnosis = cached
            return
        }

        guard !Task.isCancelled else { return }

        let localBaseline = OutboxRecoveryAiEngine.analyzeLocally(
            item: item,
            localeCode: localeCode,
            isDemo: false
        )

        guard store.settings.ai.enabled else {
            aiDiagnosis = localBaseline
            return
        }

        isRunningAiDoctor = true
        defer { isRunningAiDoctor = false }

        let targetLang = OutboxAiExportLanguage.from(code: localeCode)
        let (sanitizedErr, redactedCount) = OutboxRecoveryAiEngine.sanitizeDiagnosticText(item.lastError)
        let prompt = OutboxRecoveryAiEngine.buildDiagnosisPrompt(
            item: item,
            sanitizedError: sanitizedErr,
            redactedCount: redactedCount,
            localBaseline: localBaseline,
            targetLanguage: targetLang,
            localeCode: localeCode
        )

        do {
            let result = try await store.client.aiCompleteText(
                system: "Plume Mail AI Outbox Bilingual Doctor",
                prompt: prompt,
                scenario: "triage",
                outputLanguage: targetLang.aiLanguageCode,
                responseFormat: "json",
                glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
            )
            guard !Task.isCancelled else { return }

            if let parsed = OutboxRecoveryAiEngine.parseDiagnosisResponse(
                result.text,
                item: item,
                localBaseline: localBaseline,
                targetLanguage: targetLang,
                localeCode: localeCode
            ) {
                aiDiagnosis = parsed
                if let encoded = OutboxRecoveryAiEngine.encodeCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiErrorMessage = OutboxRecoveryAiL10n.format(
                "outbox_ai.error.diagnosis_failed",
                localeCode: localeCode,
                error.localizedDescription
            )
        }

        aiDiagnosis = localBaseline
    }

    func handleChecklistStepAction(_ hint: OutboxAiStepActionHint) {
        switch hint {
        case .openAccountsSettings:
            store.selectedSettingsTab = .accounts
            openSettings()
        case .restoreDraft:
            triggerRestoreToDraft()
        case .retryNow:
            triggerSingleRetry()
        case .openStudio:
            showAiStudioSheet = true
        case .none:
            break
        }
    }

    func triggerSingleRetry() {
        guard !isBusy else { return }
        isRetrying = true
        Task {
            defer { isRetrying = false }
            _ = await store.retryFailedOutbox(id: item.id)
        }
    }

    func triggerRestoreToDraft() {
        guard !isBusy else { return }
        isRestoring = true
        Task {
            defer { isRestoring = false }
            _ = await store.restoreFailedOutboxToDraft(id: item.id)
        }
    }

    private func fallbackDiagnosis() -> OutboxRecoveryAiDiagnosis {
        let localeCode = store.effectiveLocaleCode
        if isDemoActive {
            return OutboxRecoveryAiEngine.demoDiagnosis(for: item, localeCode: localeCode)
        }
        return OutboxRecoveryAiEngine.analyzeLocally(item: item, localeCode: localeCode, isDemo: false)
    }
}
