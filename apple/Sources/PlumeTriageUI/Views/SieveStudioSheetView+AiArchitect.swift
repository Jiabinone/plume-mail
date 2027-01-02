import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension SieveStudioSheetView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var activeSieveScriptSource: SieveAiScriptSource {
        activeTab == .export ? .export : .import
    }

    var activeSieveScriptForAudit: String {
        activeTab == .export ? compileResult.script : importScriptText
    }

    func aiText(_ key: String) -> String {
        SieveAiArchitectL10n.string(key, localeCode: locale)
    }

    var sieveAiHeaderButtons: some View {
        HStack(spacing: 6) {
            Button {
                toggleAiAuditorDrawer()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                    Text(aiText("sieve.ai.entry.audit"))
                        .lineLimit(1)
                }
                .foregroundStyle(showAiAuditorDrawer ? palette.inkOnAccent : palette.accentAi)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: showAiAuditorDrawer ? .primary : .secondary, compact: true))
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .help(aiText("sieve.ai.entry.audit_help"))

            Button {
                showAiArchitectSheet = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 11, weight: .semibold))
                    Text(aiText("sieve.ai.entry.architect"))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.accentAi)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .help(aiText("sieve.ai.entry.architect_help"))
        }
    }

    var sieveAiAuditorDrawerSection: some View {
        SieveAiAuditorDrawerView(
            localeCode: locale,
            scriptSource: activeSieveScriptSource,
            hasScript: !activeSieveScriptForAudit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            isDemoActive: isDemoActive,
            isAiEnabled: store.settings.ai.enabled,
            selectedServer: $selectedAiServer,
            showSecondaryLanguage: $showBilingualAuditSecondary,
            report: aiAuditReport,
            isLoading: isRunningAiAudit,
            errorMessage: aiAuditError,
            onRefresh: { scheduleAiAudit(forceRefresh: true) },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiAuditorDrawer = false
                }
            },
            onLoadRewrittenScript: { rewritten in
                loadAiScriptIntoImportTab(rewritten)
            },
            onOpenAiSettings: {
                openAiSettingsFromSieve()
            }
        )
        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
    }

    var sieveAiArchitectSheetContent: some View {
        SieveAiArchitectSheetView(
            store: store,
            localeCode: locale,
            initialServer: selectedAiServer,
            isDemoActive: isDemoActive,
            onLoadIntoImportTab: { script in
                loadAiScriptIntoImportTab(script)
            },
            onOpenHandoffInCompose: { subject, body, targetLanguage in
                openHandoffInCompose(subject: subject, body: body, targetLanguage: targetLanguage)
            },
            onOpenAiSettings: {
                openAiSettingsFromSieve()
            }
        )
    }

    func toggleAiAuditorDrawer() {
        let opening = !showAiAuditorDrawer
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiAuditorDrawer = opening
        }
        if opening {
            scheduleAiAudit(forceRefresh: false)
        }
    }

    func scheduleAiAudit(forceRefresh: Bool) {
        aiAuditTask?.cancel()
        aiAuditTask = Task {
            await runAiSieveAudit(forceRefresh: forceRefresh)
        }
    }

    func runAiSieveAudit(forceRefresh: Bool) async {
        aiAuditError = nil
        let script = activeSieveScriptForAudit.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !script.isEmpty else {
            aiAuditReport = nil
            return
        }

        let cacheKey = SieveAiArchitectEngine.auditCacheKey(
            script: script,
            server: selectedAiServer,
            localeCode: locale
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = SieveAiArchitectEngine.decodeCache(SieveAiAuditReport.self, from: cachedJson),
           (!cached.isHeuristicFallback || (!store.settings.ai.enabled && !isDemoActive)) {
            cached.fromCache = true
            aiAuditReport = cached
            return
        }

        guard !Task.isCancelled else { return }

        if isDemoActive {
            let demo = SieveAiArchitectEngine.demoAuditReport(
                script: script,
                server: selectedAiServer,
                localeCode: locale
            )
            aiAuditReport = demo
            if let encoded = SieveAiArchitectEngine.encodeCache(demo) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return
        }

        if store.settings.ai.enabled {
            isRunningAiAudit = true
            defer { isRunningAiAudit = false }

            let instruction = SieveAiArchitectEngine.buildAuditInstruction(
                script: script,
                server: selectedAiServer,
                localeCode: locale
            )
            let targetLangCode = SieveAiArchitectL10n.isChineseLocale(locale) ? "zh-CN" : "en"

            do {
                let rawResponse: String
                if let anchorId = store.messages.first?.id, !anchorId.isEmpty {
                    let reply = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: instruction,
                        outputLanguage: targetLangCode
                    )
                    rawResponse = reply.body
                } else {
                    let completed = try await store.client.aiCompleteText(
                        system: "Plume RFC 5228 Sieve Audit",
                        prompt: instruction,
                        scenario: "analysis",
                        outputLanguage: targetLangCode,
                        responseFormat: "json",
                        glossary: nil
                    )
                    rawResponse = completed.text
                }

                guard !Task.isCancelled else { return }

                if let parsed = SieveAiArchitectEngine.parseAuditResponse(
                    rawResponse,
                    script: script,
                    server: selectedAiServer,
                    localeCode: locale
                ) {
                    aiAuditReport = parsed
                    if let encoded = SieveAiArchitectEngine.encodeCache(parsed) {
                        try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                    }
                    return
                }
            } catch {
                guard !Task.isCancelled else { return }
                aiAuditError = error.localizedDescription
            }
        }

        aiAuditReport = SieveAiArchitectEngine.heuristicAudit(
            script: script,
            server: selectedAiServer,
            localeCode: locale
        )
    }

    func loadAiScriptIntoImportTab(_ script: String) {
        sheetErrorMessage = nil
        sheetStatusMessage = aiText(showAiArchitectSheet ? "sieve.ai.architect.loaded_import_toast" : "sieve.ai.drawer.loaded_toast")
        showAiArchitectSheet = false
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            activeTab = .import
            importScriptText = script
        }
    }

    func openAiSettingsFromSieve() {
        showAiArchitectSheet = false
        store.selectedSettingsTab = .ai
        dismiss()
        openSettings()
    }

    func openHandoffInCompose(
        subject: String,
        body: String,
        targetLanguage: TranslationTargetLanguage
    ) {
        store.prepareNewCompose()
        store.composeState.subject = subject
        let existingBody = store.composeState.body
        store.composeState.body = existingBody.isEmpty ? body : "\(body)\n\n\(existingBody)"
        store.composeState.suggestedTranslateLanguage = targetLanguage
        showAiArchitectSheet = false
        dismiss()
        openWindow(id: "compose")
    }
}
