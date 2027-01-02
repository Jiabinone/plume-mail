import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension RulesAuditorAndSimulatorView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    func aiL(_ key: String) -> String {
        MailRuleAiCopilotL10n.string(key, localeCode: locale)
    }

    var aiCopilotDrawerSection: some View {
        MailRuleAiCopilotDrawerView(
            store: store,
            localeCode: locale,
            isDemoActive: isDemoActive,
            targetLanguage: Binding(
                get: { aiTargetLanguage },
                set: { selectAiTargetLanguage($0) }
            ),
            analysis: aiAnalysis,
            isLoading: isRunningAiCopilot,
            errorMessage: aiCopilotError,
            feedbackMessage: appliedFixFeedback,
            canUndoFix: lastUndoRuleSnapshot != nil,
            onRefresh: { scheduleAiCopilot(forceRefresh: true) },
            onCopyMarkdown: { copyBilingualRulebookMarkdown() },
            onOpenArchitect: { showAiArchitectSheet = true },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiCopilotDrawer = false
                }
            },
            onApplyFix: { executeAutoFix($0) },
            onUndoFix: { undoLastAutoFix() },
            onDismissFeedback: {
                appliedFixFeedback = nil
                lastUndoRuleSnapshot = nil
            },
            onLoadAdversarialTest: { loadAdversarialTestIntoSimulator($0) }
        )
        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
    }

    func toggleAiCopilotDrawer() {
        let opening = !showAiCopilotDrawer
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiCopilotDrawer = opening
        }
        if opening && (aiAnalysis == nil || aiAnalysis?.targetLanguage != aiTargetLanguage) {
            scheduleAiCopilot(forceRefresh: false)
        }
    }

    func selectAiTargetLanguage(_ newLang: TranslationTargetLanguage) {
        guard aiTargetLanguage != newLang else { return }
        aiTargetLanguage = newLang
        scheduleAiCopilot(forceRefresh: false)
    }

    func scheduleAiCopilot(forceRefresh: Bool) {
        aiCopilotTask?.cancel()
        aiCopilotTask = Task {
            await runAiRuleCopilot(forceRefresh: forceRefresh)
        }
    }

    func runAiRuleCopilot(forceRefresh: Bool) async {
        aiCopilotError = nil
        let rules = store.mailRules
        guard !rules.isEmpty else {
            aiAnalysis = nil
            return
        }

        let report = MailRuleAuditor.audit(rules: rules)
        let cacheKey = MailRuleAiCopilotEngine.cacheKey(rules: rules, targetLanguage: aiTargetLanguage)

        if !forceRefresh,
           !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = MailRuleAiCopilotEngine.decodeAnalysisCache(cachedJson),
           (!cached.isHeuristicFallback || !store.settings.ai.enabled) {
            cached.fromCache = true
            aiAnalysis = cached
            return
        }

        guard !Task.isCancelled else { return }

        if isDemoActive {
            // Strictly isolate --demo runs from SQLite KV cache (never read or write).
            let demo = MailRuleAiCopilotEngine.demoAnalysis(
                rules: rules,
                report: report,
                targetLanguage: aiTargetLanguage,
                localeCode: locale
            )
            aiAnalysis = demo
            return
        }

        if store.settings.ai.enabled {
            isRunningAiCopilot = true
            defer { isRunningAiCopilot = false }

            let prompt = MailRuleAiCopilotEngine.buildCopilotPrompt(
                rules: rules,
                report: report,
                targetLanguage: aiTargetLanguage,
                localeCode: locale
            )
            do {
                let rawResponse: String
                if let anchorId = store.messages.first?.id {
                    let reply = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: aiTargetLanguage.aiLanguageCode
                    )
                    rawResponse = reply.body
                } else {
                    let completed = try await store.client.aiCompleteText(
                        system: "Plume Mail Rules Policy Analysis",
                        prompt: prompt,
                        scenario: "analysis",
                        outputLanguage: aiTargetLanguage.aiLanguageCode,
                        responseFormat: "json",
                        glossary: nil
                    )
                    rawResponse = completed.text
                }

                guard !Task.isCancelled else { return }

                if let parsed = MailRuleAiCopilotEngine.parseCopilotResponse(
                    rawResponse,
                    rules: rules,
                    report: report,
                    targetLanguage: aiTargetLanguage,
                    localeCode: locale
                ) {
                    aiAnalysis = parsed
                    if let encoded = MailRuleAiCopilotEngine.encodeAnalysisCache(parsed) {
                        try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                    }
                    return
                }
            } catch {
                guard !Task.isCancelled else { return }
                aiCopilotError = error.localizedDescription
            }
        }

        aiAnalysis = MailRuleAiCopilotEngine.heuristicAnalysis(
            rules: rules,
            report: report,
            targetLanguage: aiTargetLanguage,
            localeCode: locale
        )
    }

    func executeAutoFix(_ proposal: MailRuleAutoFixProposal) {
        if proposal.kind == .openRuleEditor {
            if let target = store.mailRules.first(where: { $0.id == proposal.ruleId }) {
                store.openEditRuleEditor(target)
            }
            return
        }

        guard let original = store.mailRules.first(where: { $0.id == proposal.ruleId }),
              let updated = MailRuleAiCopilotEngine.applyAutoFix(proposal, to: store.mailRules) else {
            return
        }

        lastUndoRuleSnapshot = original
        Task {
            let saved = await store.saveMailRule(updated)
            if saved {
                appliedFixFeedback = MailRuleAiCopilotL10n.format(
                    "rules.copilot.fix.applied_toast",
                    localeCode: locale,
                    updated.name
                )
                await runAiRuleCopilot(forceRefresh: false)
            } else {
                lastUndoRuleSnapshot = nil
                aiCopilotError = aiL("rules.copilot.fix.save_failed")
            }
        }
    }

    func undoLastAutoFix() {
        guard let snapshot = lastUndoRuleSnapshot else { return }
        Task {
            let restored = await store.saveMailRule(snapshot)
            if restored {
                appliedFixFeedback = MailRuleAiCopilotL10n.format(
                    "rules.copilot.fix.undone_toast",
                    localeCode: locale,
                    snapshot.name
                )
                lastUndoRuleSnapshot = nil
                await runAiRuleCopilot(forceRefresh: false)
            } else {
                aiCopilotError = aiL("rules.copilot.fix.save_failed")
            }
        }
    }

    func loadAdversarialTestIntoSimulator(_ testCase: MailRuleAdversarialTestCase) {
        hasEditedSample = true
        sample = testCase.toSimulationSample(accountId: sample.accountId)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isSimulatorExpanded = true
        }
        lastUndoRuleSnapshot = nil
        appliedFixFeedback = MailRuleAiCopilotL10n.format(
            "rules.copilot.fix.loaded_sim_toast",
            localeCode: locale,
            testCase.title
        )
    }

    func copyBilingualRulebookMarkdown() {
        guard let analysis = aiAnalysis else { return }
        let markdown = MailRuleAiCopilotEngine.exportBilingualRulebookMarkdown(
            analysis: analysis,
            rules: store.mailRules,
            localeCode: locale
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        store.showActionToast(aiL("rules.copilot.fix.copied_toast"))
    }
}
