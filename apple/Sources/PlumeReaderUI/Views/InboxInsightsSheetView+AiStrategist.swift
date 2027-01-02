import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// AI Executive Strategist orchestration, SQLite KV cache hydration, live Responses API calls,
/// `--demo`/heuristic fallbacks, Digest Studio launch, and Compose handoff for `InboxInsightsSheetView`.
extension InboxInsightsSheetView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var loadedReport: InboxInsightsReport? {
        if case .loaded(let report) = phase, !report.isEmpty {
            return report
        }
        return nil
    }

    func scopeLabel(for report: InboxInsightsReport) -> String {
        InboxInsightsReportContext(report: report, accounts: store.accounts, localeCode: localeCode).scope
    }

    var cardBackground: some View {
        PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
            .fill(palette.surfaceCard)
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
    }

    func categoryColor(_ category: String) -> Color {
        switch category.lowercased() {
        case "primary": palette.accentPrimary
        case "updates": palette.accentOtp
        case "newsletters": palette.accentAi
        case "promotions": palette.accentWarning
        default: palette.inkTertiary
        }
    }

    var aiStrategistHeaderButton: some View {
        let canTrigger = loadedReport != nil
        return Button {
            guard let report = loadedReport else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isAiDrawerExpanded.toggle()
            }
            if isAiDrawerExpanded && aiAuditReport == nil && !isLoadingAiAudit {
                triggerAiStrategistAudit(for: report, forceRefresh: false)
            }
        } label: {
            HStack(spacing: 4.5) {
                if isLoadingAiAudit {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.68)
                        .frame(width: 10, height: 10)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(isAiDrawerExpanded ? palette.inkOnAccent : palette.accentAi)
                }
                Text(InboxInsightsAiL10n.string("insights_ai.trigger.title", localeCode: localeCode))
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isAiDrawerExpanded ? palette.inkOnAccent : palette.inkPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                Capsule().fill(isAiDrawerExpanded ? palette.accentAi : palette.accentAiSoft)
            )
            .overlay(
                Capsule().strokeBorder(palette.accentAi.opacity(isAiDrawerExpanded ? 0 : 0.34), lineWidth: 0.9)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(!canTrigger)
        .opacity(canTrigger ? 1 : 0.5)
        .fixedSize(horizontal: true, vertical: false)
        .help(InboxInsightsAiL10n.string("insights_ai.trigger.help", localeCode: localeCode))
    }

    @ViewBuilder
    func aiStrategistDrawerSection(for report: InboxInsightsReport) -> some View {
        if isAiDrawerExpanded {
            InboxInsightsAiStrategistDrawerView(
                report: aiAuditReport,
                isLoading: isLoadingAiAudit,
                errorMessage: aiAuditError,
                isAiEnabled: store.settings.ai.enabled,
                isDemoActive: isDemoActive,
                localeCode: localeCode,
                outputLanguage: $aiOutputLanguage,
                showBilingual: $showBilingualAudit,
                isSenderVip: { store.isSenderVip(address: $0) },
                onRefresh: {
                    triggerAiStrategistAudit(for: report, forceRefresh: true)
                },
                onFilterSender: { query in
                    drillDown(toQuery: query)
                },
                onToggleVip: { addr, display in
                    Task {
                        await store.toggleSenderVip(senderAddr: addr, displayName: display)
                    }
                },
                onOpenDigestStudio: { kind in
                    initialDigestKind = kind
                    showAiDigestSheet = true
                },
                onOpenAiSettings: {
                    store.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                },
                onClose: {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isAiDrawerExpanded = false
                    }
                }
            )
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            .onChange(of: aiOutputLanguage) {
                guard isAiDrawerExpanded else { return }
                triggerAiStrategistAudit(for: report, forceRefresh: false)
            }
        }
    }

    @ViewBuilder
    var aiDigestSheetSlot: some View {
        if let report = loadedReport {
            InboxInsightsAiDigestSheetView(
                store: store,
                report: report,
                scopeLabel: scopeLabel(for: report),
                initialKind: initialDigestKind,
                initialLanguage: aiOutputLanguage,
                onOpenInCompose: { subject, body, targetLanguage in
                    openDigestInCompose(subject: subject, body: body, targetLanguage: targetLanguage)
                }
            )
            .environment(\.plumePalette, palette)
        }
    }

    func triggerAiStrategistAudit(for report: InboxInsightsReport, forceRefresh: Bool) {
        aiAuditTask?.cancel()
        aiAuditTask = Task { @MainActor in
            await runAiStrategistAudit(for: report, forceRefresh: forceRefresh)
        }
    }

    @MainActor
    func runAiStrategistAudit(for report: InboxInsightsReport, forceRefresh: Bool) async {
        aiAuditError = nil
        isLoadingAiAudit = true
        defer { isLoadingAiAudit = false }

        let scope = scopeLabel(for: report)
        let targetLang = aiOutputLanguage
        let uiLang = TranslationTargetLanguage.from(code: localeCode)
        let secLang: TranslationTargetLanguage = targetLang == uiLang
            ? (uiLang == .zhHans ? .en : .zhHans)
            : uiLang

        // 1. Offline --demo path (zero network)
        if isDemoActive {
            aiAuditReport = InboxInsightsAiEngine.demoAudit(
                report: report,
                scopeLabel: scope,
                outputLanguage: targetLang,
                localeCode: localeCode
            )
            return
        }

        // 2. AI-disabled non-demo path: deterministic heuristic audit + Settings CTA
        guard store.settings.ai.enabled else {
            aiAuditReport = InboxInsightsAiEngine.heuristicAudit(
                report: report,
                scopeLabel: scope,
                outputLanguage: targetLang,
                localeCode: localeCode
            )
            return
        }

        // 3. 24h SQLite KV cache lookup
        let cacheKey = InboxInsightsAiEngine.auditCacheKey(
            report: report,
            scopeLabel: scope,
            outputLanguage: targetLang
        )
        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = InboxInsightsAiEngine.decodeCache(cachedJson, as: InboxInsightsAiAuditReport.self) {
            guard !Task.isCancelled else { return }
            cached.fromCache = true
            aiAuditReport = cached
            return
        }

        // 4. Live Responses API audit via aiDraftReply (or aiCompleteText fallback when mailbox has no anchor message)
        let glossary = InboxInsightsAiEngine.activeGlossaryEntries(
            report: report,
            isDemo: false,
            localeCode: localeCode
        )
        let instruction = InboxInsightsAiEngine.buildAuditInstruction(
            report: report,
            scopeLabel: scope,
            outputLanguage: targetLang,
            secondaryLanguage: secLang,
            glossaryEntries: glossary,
            localeCode: localeCode
        )

        do {
            let rawText: String
            if let anchorMessageId = store.selectedDetail?.summary.id ?? store.messages.first?.id {
                let reply = try await store.client.aiDraftReply(
                    messageId: anchorMessageId,
                    instruction: instruction,
                    outputLanguage: targetLang.aiLanguageCode
                )
                rawText = reply.body
            } else {
                let completed = try await store.client.aiCompleteText(
                    system: "Inbox Insights Audit",
                    prompt: instruction,
                    scenario: "analysis",
                    outputLanguage: targetLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: nil
                )
                rawText = completed.text
            }

            guard !Task.isCancelled else { return }
            let parsed = InboxInsightsAiEngine.parseAuditResponse(
                rawText: rawText,
                report: report,
                scopeLabel: scope,
                outputLanguage: targetLang,
                localeCode: localeCode
            )
            aiAuditReport = parsed

            if !parsed.isHeuristicFallback,
               let encoded = InboxInsightsAiEngine.encodeCache(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiAuditError = error.localizedDescription
        }
    }

    func openDigestInCompose(
        subject: String,
        body: String,
        targetLanguage: TranslationTargetLanguage
    ) {
        store.prepareNewCompose()
        store.composeState.subject = subject
        store.composeState.body = body + (store.composeState.body.isEmpty ? "" : "\n\n" + store.composeState.body)
        store.composeState.suggestedTranslateLanguage = targetLanguage
        showAiDigestSheet = false
        dismiss()
        openWindow(id: "compose")
    }
}
