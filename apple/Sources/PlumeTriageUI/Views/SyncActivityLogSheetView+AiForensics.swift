#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension SyncActivityLogSheetView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    func aiT(_ key: String) -> String {
        SyncActivityAiL10n.string(key, localeCode: locale)
    }

    func aiTf(_ key: String, _ args: CVarArg...) -> String {
        let template = aiT(key)
        return String(format: template, locale: Locale(identifier: locale), arguments: args)
    }

    var aiToolbarStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                toggleAiForensicsDrawer()
            } label: {
                HStack(spacing: 5) {
                    if isRunningAiForensics {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.75)
                            .frame(width: 11, height: 11)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    Text(aiT("sync_ai.entry.toggle"))
                        .lineLimit(1)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: isAiForensicsExpanded ? .primary : .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
            .help(aiT("sync_ai.entry.toggle_help"))
            .focusEffectDisabled()

            Button {
                openAiForensicsStudio()
            } label: {
                Label(aiT("sync_ai.entry.open_studio"), systemImage: "wand.and.stars")
                    .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
            .focusEffectDisabled()

            if isDemoActive {
                Button {
                    loadRichForensicsDemo()
                } label: {
                    Label(aiT("sync_ai.entry.load_demo"), systemImage: "waveform.path.ecg")
                        .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
                .focusEffectDisabled()
            }

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    var aiForensicsDrawerSlot: some View {
        if isAiForensicsExpanded {
            SyncActivityAiDrawerView(
                localeCode: locale,
                isDemoActive: isDemoActive,
                isAiEnabled: store.settings.ai.enabled,
                hasEntries: !(report?.entries.isEmpty ?? true),
                report: aiForensicsReport,
                isLoading: isRunningAiForensics,
                errorMessage: aiForensicsError,
                targetLanguage: $aiTargetLanguage,
                showBilingualSecondary: $showAiBilingualSecondary,
                copiedMarkdown: copiedAiMarkdown,
                onRefresh: { scheduleAiForensics(forceRefresh: true) },
                onOpenStudio: { openAiForensicsStudio() },
                onCollapse: {
                    withAnimation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion)) {
                        isAiForensicsExpanded = false
                    }
                },
                onRetrySafeAccounts: { ids in
                    retrySafeSyncAccounts(ids)
                },
                onCopyMarkdown: {
                    copyAiForensicsMarkdown()
                },
                onLoadDemo: isDemoActive ? { loadRichForensicsDemo() } : nil
            )
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
        }
    }

    @ViewBuilder
    var aiForensicsStudioSheet: some View {
        let activeReport = aiForensicsReport ?? SyncActivityAiEngine.analyzeLocally(
            report: effectiveReportForForensics(),
            targetLanguage: aiTargetLanguage,
            userLocaleCode: locale,
            isDemo: isDemoActive
        )
        SyncActivityAiStudioSheetView(
            store: store,
            report: activeReport,
            targetLanguage: $aiTargetLanguage,
            showBilingualSecondary: $showAiBilingualSecondary,
            selectedAudience: $selectedTicketAudience,
            ticketDraft: aiTicketDraft ?? SyncActivityAiEngine.buildHeuristicTicket(
                report: activeReport,
                audience: selectedTicketAudience,
                targetLanguage: aiTargetLanguage,
                userLocaleCode: locale
            ),
            isRunningForensics: isRunningAiForensics,
            isGeneratingTicket: isGeneratingAiTicket,
            ticketError: aiTicketError,
            isDemoActive: isDemoActive,
            onRefreshForensics: { scheduleAiForensics(forceRefresh: true) },
            onRegenerateTicket: { scheduleAiTicketGeneration(forceRefresh: true) },
            onRetrySafeAccounts: { ids in
                retrySafeSyncAccounts(ids)
            },
            onOpenCompose: { subject, body, lang in
                openTicketInCompose(subject: subject, body: body, targetLanguage: lang)
            }
        )
    }

    func effectiveReportForForensics() -> SyncActivityReport {
        if let report, !report.entries.isEmpty {
            return report
        }
        if isDemoActive {
            return SyncActivityAiEngine.makeDemoReport()
        }
        return report ?? SyncActivityReport(
            generatedAtTs: Int64(Date().timeIntervalSince1970),
            summary: SyncActivitySummary(totalCount: 0, successCount: 0, warnCount: 0, errorCount: 0, avgDurationMs: nil),
            entries: []
        )
    }

    func loadRichForensicsDemo() {
        let demo = SyncActivityAiEngine.makeDemoReport()
        report = demo
        mergeAccountsFromEntries(demo.entries)
        withAnimation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion)) {
            isAiForensicsExpanded = true
        }
        scheduleAiForensics(forceRefresh: false)
        store.showActionToast(aiT("sync_ai.toast.demo_loaded"))
    }

    func toggleAiForensicsDrawer() {
        let opening = !isAiForensicsExpanded
        withAnimation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion)) {
            isAiForensicsExpanded = opening
        }
        if opening {
            scheduleAiForensics(forceRefresh: false)
        }
    }

    func openAiForensicsStudio() {
        if aiForensicsReport == nil {
            let baseline = SyncActivityAiEngine.analyzeLocally(
                report: effectiveReportForForensics(),
                targetLanguage: aiTargetLanguage,
                userLocaleCode: locale,
                isDemo: isDemoActive
            )
            aiForensicsReport = baseline
            aiTicketDraft = SyncActivityAiEngine.buildHeuristicTicket(
                report: baseline,
                audience: selectedTicketAudience,
                targetLanguage: aiTargetLanguage,
                userLocaleCode: locale
            )
        } else if aiTicketDraft == nil, let current = aiForensicsReport {
            aiTicketDraft = SyncActivityAiEngine.buildHeuristicTicket(
                report: current,
                audience: selectedTicketAudience,
                targetLanguage: aiTargetLanguage,
                userLocaleCode: locale
            )
        }
        showAiForensicsStudio = true
        scheduleAiForensics(forceRefresh: false)
    }

    func scheduleAiForensics(forceRefresh: Bool) {
        aiForensicsTask?.cancel()
        aiForensicsTask = Task {
            await runAiForensics(forceRefresh: forceRefresh)
        }
    }

    func scheduleAiTicketGeneration(forceRefresh: Bool) {
        aiTicketTask?.cancel()
        aiTicketTask = Task {
            await generateAiEscalationTicket(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    func runAiForensics(forceRefresh: Bool) async {
        aiForensicsError = nil
        let source = effectiveReportForForensics()
        let localBaseline = SyncActivityAiEngine.analyzeLocally(
            report: source,
            targetLanguage: aiTargetLanguage,
            userLocaleCode: locale,
            isDemo: isDemoActive
        )

        if aiForensicsReport == nil || isDemoActive {
            aiForensicsReport = localBaseline
            aiTicketDraft = SyncActivityAiEngine.buildHeuristicTicket(
                report: localBaseline,
                audience: selectedTicketAudience,
                targetLanguage: aiTargetLanguage,
                userLocaleCode: locale
            )
        }

        if isDemoActive && !store.settings.ai.enabled {
            return
        }

        let cacheKey = SyncActivityAiEngine.cacheKey(
            report: source,
            targetLanguage: aiTargetLanguage,
            userLocaleCode: locale
        )

        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = SyncActivityAiEngine.decodeReportCache(cachedJson),
           (!cached.isHeuristicFallback || !store.settings.ai.enabled) {
            aiForensicsReport = cached
            aiTicketDraft = SyncActivityAiEngine.buildHeuristicTicket(
                report: cached,
                audience: selectedTicketAudience,
                targetLanguage: aiTargetLanguage,
                userLocaleCode: locale
            )
            return
        }

        guard store.settings.ai.enabled, !source.entries.isEmpty else {
            aiForensicsReport = localBaseline
            aiTicketDraft = SyncActivityAiEngine.buildHeuristicTicket(
                report: localBaseline,
                audience: selectedTicketAudience,
                targetLanguage: aiTargetLanguage,
                userLocaleCode: locale
            )
            return
        }

        isRunningAiForensics = true
        defer { isRunningAiForensics = false }

        let glossary = SyncActivityAiEngine.buildTranslationGlossary(from: localBaseline)
        do {
            let translated = try await store.client.aiTranslateText(
                subject: localBaseline.headlinePrimary,
                body: localBaseline.narrativePrimary,
                targetLanguage: aiTargetLanguage.aiLanguageCode,
                tone: TranslationTone.technical.rawValue,
                glossary: glossary
            )
            guard !Task.isCancelled else { return }

            let (scrubbedSubject, extra1) = SyncActivityAiEngine.sanitizeFullText(translated.translatedSubject)
            let (scrubbedBody, extra2) = SyncActivityAiEngine.sanitizeFullText(translated.translatedBody)
            var refined = localBaseline
            if !scrubbedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                refined.headlinePrimary = scrubbedSubject
            }
            if !scrubbedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                refined.narrativePrimary = scrubbedBody
            }
            refined = SyncActivityAiReport(
                generatedAtTs: refined.generatedAtTs,
                userLocaleCode: refined.userLocaleCode,
                targetLanguage: refined.targetLanguage,
                secondaryLanguage: refined.secondaryLanguage,
                verdict: refined.verdict,
                redactedSecretCount: refined.redactedSecretCount + extra1 + extra2,
                headlinePrimary: refined.headlinePrimary,
                headlineSecondary: refined.headlineSecondary,
                narrativePrimary: refined.narrativePrimary,
                narrativeSecondary: refined.narrativeSecondary,
                clusters: refined.clusters,
                remediationSteps: refined.remediationSteps,
                factGuard: SyncActivityAiEngine.evaluateFactGuard(
                    narrative: "\(refined.headlinePrimary)\n\(refined.narrativePrimary)",
                    clusters: refined.clusters,
                    summary: source.summary,
                    redactedCount: refined.redactedSecretCount + extra1 + extra2,
                    expectedCodes: refined.factGuard.verifiedCodes
                ),
                isHeuristicFallback: false,
                fromCache: false,
                isDemo: isDemoActive
            )

            aiForensicsReport = refined
            if !isDemoActive, let encoded = SyncActivityAiEngine.encodeReportCache(refined) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            await generateAiEscalationTicket(forceRefresh: forceRefresh)
        } catch {
            guard !Task.isCancelled else { return }
            aiForensicsError = aiTf("sync_ai.error.forensics_failed", error.localizedDescription)
            aiForensicsReport = localBaseline
        }
    }

    @MainActor
    func generateAiEscalationTicket(forceRefresh: Bool) async {
        aiTicketError = nil
        let activeReport = aiForensicsReport ?? SyncActivityAiEngine.analyzeLocally(
            report: effectiveReportForForensics(),
            targetLanguage: aiTargetLanguage,
            userLocaleCode: locale,
            isDemo: isDemoActive
        )
        let heuristic = SyncActivityAiEngine.buildHeuristicTicket(
            report: activeReport,
            audience: selectedTicketAudience,
            targetLanguage: aiTargetLanguage,
            userLocaleCode: locale
        )
        aiTicketDraft = heuristic

        let cacheKey = SyncActivityAiEngine.ticketCacheKey(
            report: activeReport,
            audience: selectedTicketAudience,
            targetLanguage: aiTargetLanguage,
            userLocaleCode: locale
        )

        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = SyncActivityAiEngine.decodeTicketCache(cachedJson),
           (!cached.isHeuristicFallback || !store.settings.ai.enabled) {
            aiTicketDraft = cached
            return
        }

        guard store.settings.ai.enabled, !activeReport.clusters.isEmpty else {
            return
        }

        isGeneratingAiTicket = true
        defer { isGeneratingAiTicket = false }

        let glossary = SyncActivityAiEngine.buildTranslationGlossary(from: activeReport)
        do {
            let translated = try await store.client.aiTranslateText(
                subject: heuristic.subject,
                body: heuristic.body,
                targetLanguage: aiTargetLanguage.aiLanguageCode,
                tone: TranslationTone.formal.rawValue,
                glossary: glossary
            )
            guard !Task.isCancelled else { return }

            let (cleanSubj, _) = SyncActivityAiEngine.sanitizeFullText(translated.translatedSubject)
            let (cleanBody, _) = SyncActivityAiEngine.sanitizeFullText(translated.translatedBody)
            let finalSubj = cleanSubj.isEmpty ? heuristic.subject : cleanSubj
            let finalBody = cleanBody.isEmpty ? heuristic.body : cleanBody

            var backSubj = heuristic.backTranslationSubject
            var backBody = heuristic.backTranslationBody
            let backLang = heuristic.backTranslationLanguage
            if backLang != aiTargetLanguage {
                if let backTr = try? await store.client.aiTranslateText(
                    subject: finalSubj,
                    body: finalBody,
                    targetLanguage: backLang.aiLanguageCode,
                    tone: TranslationTone.literal.rawValue,
                    glossary: glossary
                ) {
                    let (s, _) = SyncActivityAiEngine.sanitizeFullText(backTr.translatedSubject)
                    let (b, _) = SyncActivityAiEngine.sanitizeFullText(backTr.translatedBody)
                    if !s.isEmpty { backSubj = s }
                    if !b.isEmpty { backBody = b }
                }
            } else {
                backSubj = finalSubj
                backBody = finalBody
            }

            let fg = SyncActivityAiEngine.evaluateFactGuard(
                narrative: "\(finalSubj)\n\(finalBody)",
                clusters: activeReport.clusters,
                summary: SyncActivitySummary(
                    totalCount: activeReport.clusters.reduce(0) { $0 + $1.eventCount },
                    successCount: 0,
                    warnCount: activeReport.clusters.reduce(0) { $0 + $1.warnCount },
                    errorCount: activeReport.factGuard.verifiedErrorCount,
                    avgDurationMs: nil
                ),
                redactedCount: activeReport.redactedSecretCount,
                expectedCodes: activeReport.factGuard.verifiedCodes
            )

            let polished = SyncActivityAiTicketDraft(
                audience: selectedTicketAudience,
                targetLanguage: aiTargetLanguage,
                backTranslationLanguage: backLang,
                subject: finalSubj,
                body: finalBody,
                backTranslationSubject: backSubj,
                backTranslationBody: backBody,
                factGuard: fg,
                isHeuristicFallback: false,
                fromCache: false,
                generatedAtTs: activeReport.generatedAtTs
            )
            aiTicketDraft = polished
            if !isDemoActive, let encoded = SyncActivityAiEngine.encodeTicketCache(polished) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiTicketError = aiTf("sync_ai.error.ticket_failed", error.localizedDescription)
        }
    }

    func retrySafeSyncAccounts(_ accountIds: [String]) {
        guard !accountIds.isEmpty else {
            store.showActionToast(aiT("sync_ai.toast.no_safe_accounts"))
            return
        }
        let knownIds = Set(store.accounts.map(\.id))
        let matched = accountIds.filter { knownIds.contains($0) }
        store.showActionToast(aiTf("sync_ai.toast.safe_sync_started", Int64(accountIds.count)))
        if !matched.isEmpty {
            Task {
                await store.retryFailedAccounts(matched)
            }
        }
    }

    func openTicketInCompose(
        subject: String,
        body: String,
        targetLanguage: SyncActivityAiLanguage
    ) {
        let accountId = store.preferredAccountId
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: body,
            signature: store.signatureForAccount(id: accountId)
        )
        store.composeState = ComposeDraftState(
            accountId: accountId,
            to: "",
            cc: "",
            bcc: "",
            subject: subject,
            body: bodyWithSignature,
            suggestedTranslateLanguage: targetLanguage.translationTargetLanguage
        )
        store.lastComposeError = nil
        openWindow(id: "compose")
    }

    func copyAiForensicsMarkdown() {
        let activeReport = aiForensicsReport ?? SyncActivityAiEngine.analyzeLocally(
            report: effectiveReportForForensics(),
            targetLanguage: aiTargetLanguage,
            userLocaleCode: locale,
            isDemo: isDemoActive
        )
        let md = SyncActivityAiEngine.buildMarkdownExport(
            report: activeReport,
            ticket: aiTicketDraft,
            localeCode: locale
        )
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        #endif
        copiedAiMarkdown = true
        store.showActionToast(aiT("sync_ai.studio.toast.copied_md"))
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1_600))
            copiedAiMarkdown = false
        }
    }
}
