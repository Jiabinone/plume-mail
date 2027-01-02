import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

extension McpAgentSetupCardView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode
    }

    var policyAuditRefreshKey: String {
        [
            disclosure.selectedTarget.rawValue,
            "\(disclosure.profile.allowTriage)",
            "\(disclosure.profile.allowSend)",
            "\(disclosure.profile.maxBodyChars)",
            store.appliedConnectionMode,
            store.appliedRemoteBaseURL,
            store.appliedLocalSocketPath,
            localeCode,
            "\(isDemoActive)",
        ].joined(separator: "|")
    }

    var effectiveAiReport: McpAgentAiReport {
        aiReport ?? McpAgentAiEngine.auditAndCompileLocally(
            client: disclosure.selectedTarget,
            profile: disclosure.profile,
            connection: connectionTarget,
            intentText: aiIntentText,
            localeCode: localeCode,
            isDemo: isDemoActive
        )
    }

    var aiArchitectHeaderButton: some View {
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showAiDrawer.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(McpAgentAiL10n.string("mcp.ai.header_button", localeCode: localeCode))
                    .plumeFont(PlumeTypography.keycap)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(palette.accentAiSoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22),
                    lineWidth: 1
                )
            )
            .fixedSize()
        }
        .buttonStyle(PlumePressButtonStyle())
    }

    var aiDrawerSlot: some View {
        McpAgentAiDrawerView(
            report: effectiveAiReport,
            localeCode: localeCode,
            intentText: $aiIntentText,
            isCompiling: isCompilingAiPolicy,
            appliedFeedback: aiAppliedFeedback,
            onCompileIntent: {
                runCompileDrawerPolicy()
            },
            onApplyRecommended: { recommended in
                applyRecommendedProfile(recommended)
            },
            onOpenStudio: {
                showAiStudioSheet = true
            }
        )
        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
    }

    var mcpAgentAiStudioSheet: some View {
        McpAgentAiStudioSheetView(
            store: store,
            clientTarget: disclosure.selectedTarget,
            currentProfile: disclosure.profile,
            connection: connectionTarget,
            generatedConfigJSON: generatedConfigJSON,
            intentText: $aiIntentText,
            initialReport: effectiveAiReport,
            onApplyProfile: { recommended in
                applyRecommendedProfile(recommended)
            }
        )
    }

    func refreshLocalAuditReport() {
        if isDemoActive && aiIntentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            aiIntentText = McpAgentAiEngine.demoDefaultIntent(localeCode: localeCode)
        }
        aiReport = McpAgentAiEngine.auditAndCompileLocally(
            client: disclosure.selectedTarget,
            profile: disclosure.profile,
            connection: connectionTarget,
            intentText: aiIntentText,
            localeCode: localeCode,
            isDemo: isDemoActive
        )
    }

    func runCompileDrawerPolicy() {
        let prompt = aiIntentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }
        aiCompileTask?.cancel()
        isCompilingAiPolicy = true
        aiCompileTask = Task {
            let report = await McpAgentAiCoordinator.compilePolicy(
                client: disclosure.selectedTarget,
                currentProfile: disclosure.profile,
                connection: connectionTarget,
                intentText: prompt,
                forceRefresh: false,
                store: store,
                locale: localeCode,
                isDemo: isDemoActive
            )
            guard !Task.isCancelled else { return }
            await MainActor.run {
                aiReport = report
                isCompilingAiPolicy = false
            }
        }
    }

    func applyRecommendedProfile(_ profile: McpPermissionProfile) {
        disclosure.profile = profile
        refreshLocalAuditReport()
        aiAppliedResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            aiAppliedFeedback = true
        }
        aiAppliedResetTask = Task {
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    aiAppliedFeedback = false
                }
            }
        }
    }
}

enum McpAgentAiCoordinator {
    @MainActor
    static func compilePolicy(
        client: McpClientTarget,
        currentProfile: McpPermissionProfile,
        connection: McpConnectionTarget,
        intentText: String,
        forceRefresh: Bool,
        store: AppStore,
        locale: String,
        isDemo: Bool
    ) async -> McpAgentAiReport {
        let localFallback = McpAgentAiEngine.auditAndCompileLocally(
            client: client,
            profile: currentProfile,
            connection: connection,
            intentText: intentText,
            localeCode: locale,
            isDemo: isDemo
        )
        guard !isDemo && store.settings.ai.enabled else {
            return localFallback
        }

        let (glossaryEntries, glossaryFp) = McpAgentAiEngine.activeGlossaryEntries(
            matching: [intentText],
            isDemo: false,
            localeCode: locale
        )
        let cacheKey = McpAgentAiEngine.cacheKeyReport(
            client: client,
            profile: currentProfile,
            connection: connection,
            intentText: intentText,
            localeCode: locale,
            glossaryFingerprint: glossaryFp
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = McpAgentAiEngine.decodeCache(
               cachedJson,
               as: McpAgentAiReport.self,
               isDemoPredicate: { $0.isDemo }
           ) {
            cached = McpAgentAiEngine.buildReport(
                client: client,
                currentProfile: currentProfile,
                recommendedProfile: cached.recommendedProfile,
                connection: connection,
                intentText: intentText,
                rationale: cached.rationale,
                localeCode: locale,
                usedLiveAi: false,
                fromCache: true,
                isDemo: false
            )
            return cached
        }

        let prompt = McpAgentAiEngine.buildCompilePrompt(
            client: client,
            currentProfile: currentProfile,
            connection: connection,
            intentText: intentText,
            localeCode: locale,
            glossaryEntries: glossaryEntries
        )
        do {
            let res = try await store.client.aiCompleteText(
                system: prompt.subject,
                prompt: prompt.body,
                scenario: "analysis",
                outputLanguage: prompt.targetLanguage,
                responseFormat: "json",
                glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
            )
            let merged = McpAgentAiEngine.mergeAiCompileResponse(
                res.text,
                fallbackReport: localFallback,
                client: client,
                currentProfile: currentProfile,
                connection: connection,
                localeCode: locale
            )
            if let encoded = McpAgentAiEngine.encodeCache(merged) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return merged
        } catch {
            return localFallback
        }
    }

    @MainActor
    static func generateGuardrailPlaybook(
        client: McpClientTarget,
        profile: McpPermissionProfile,
        connection: McpConnectionTarget,
        targetLanguage: McpAiExportLanguage,
        forceRefresh: Bool,
        store: AppStore,
        locale: String,
        isDemo: Bool
    ) async -> McpAiGuardrailPlaybook {
        let (glossaryEntries, glossaryFp) = McpAgentAiEngine.activeGlossaryEntries(
            matching: [client.rawValue],
            isDemo: isDemo,
            localeCode: locale
        )
        let localPlaybook = McpAgentAiEngine.buildLocalGuardrailPlaybook(
            client: client,
            profile: profile,
            connection: connection,
            targetLanguage: targetLanguage,
            uiLocaleCode: locale,
            glossaryEntries: glossaryEntries,
            isDemo: isDemo
        )
        guard !isDemo && store.settings.ai.enabled else {
            return localPlaybook
        }

        let cacheKey = McpAgentAiEngine.cacheKeyPlaybook(
            client: client,
            profile: profile,
            connection: connection,
            targetLanguage: targetLanguage,
            localeCode: locale,
            glossaryFingerprint: glossaryFp
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = McpAgentAiEngine.decodeCache(
               cachedJson,
               as: McpAiGuardrailPlaybook.self,
               isDemoPredicate: { $0.isDemo }
           ) {
            return McpAiGuardrailPlaybook(
                targetLanguage: cached.targetLanguage,
                clientTarget: cached.clientTarget,
                targetFileHint: cached.targetFileHint,
                systemPrompt: cached.systemPrompt,
                backTranslation: cached.backTranslation,
                safetyRules: cached.safetyRules,
                glossaryCount: cached.glossaryCount,
                factCheck: cached.factCheck,
                usedLiveAi: false,
                fromCache: true,
                isDemo: false
            )
        }

        let req = McpAgentAiEngine.buildPlaybookTranslationRequest(
            basePlaybook: localPlaybook,
            targetLanguage: targetLanguage
        )
        do {
            let res = try await store.client.aiTranslateText(
                subject: req.subject,
                body: req.body,
                targetLanguage: req.targetLanguage,
                tone: "professional",
                glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
            )
            let merged = McpAgentAiEngine.mergeAiPlaybookResponse(
                res.translatedBody,
                basePlaybook: localPlaybook,
                connection: connection,
                uiLocaleCode: locale
            )
            if let encoded = McpAgentAiEngine.encodeCache(merged) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return merged
        } catch {
            return localPlaybook
        }
    }
}
