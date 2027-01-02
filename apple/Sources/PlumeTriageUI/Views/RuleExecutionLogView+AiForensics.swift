import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension RuleExecutionLogView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    func aiT(_ key: String) -> String {
        RuleAuditAiL10n.string(key, localeCode: locale)
    }

    func aiTf(_ key: String, _ args: CVarArg...) -> String {
        let template = aiT(key)
        return String(format: template, locale: Locale(identifier: locale), arguments: args)
    }

    var aiForensicsHeaderButton: some View {
        Button {
            toggleAiForensicsDrawer()
        } label: {
            Label(aiT("rule_audit_ai.entry.button"), systemImage: "sparkles")
        }
        .buttonStyle(SettingsActionButtonStyle(variant: showAiDrawer ? .primary : .secondary, compact: true))
        .help(aiT("rule_audit_ai.entry.button_help"))
        .focusEffectDisabled()
    }

    var aiForensicsDrawerSection: some View {
        RuleAuditAiDrawerView(
            localeCode: locale,
            isDemoActive: isDemoActive,
            isAiEnabled: store.settings.ai.enabled,
            hasEntries: !entries.isEmpty,
            report: aiReport,
            isLoading: isRunningAiForensics,
            errorMessage: aiError,
            applyingPatchIds: applyingPatchIds,
            appliedPatchIds: appliedPatchIds,
            onRefresh: { scheduleAiForensics(forceRefresh: true) },
            onOpenStudio: { showAiStudio = true },
            onCollapse: {
                withAnimation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion)) {
                    showAiDrawer = false
                }
            },
            onFocusRule: { ruleId in
                focusRuleInAuditLog(ruleId: ruleId)
            },
            onApplyProposal: { proposal in
                Task { await applyPatchProposal(proposal) }
            }
        )
        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
    }

    @ViewBuilder
    var aiForensicsStudioSheet: some View {
        if let activeReport = aiReport ?? fallbackLocalReportForSheet() {
            RuleAuditAiStudioSheetView(
                store: store,
                localeCode: locale,
                isDemoActive: isDemoActive,
                report: activeReport,
                applyingPatchIds: applyingPatchIds,
                appliedPatchIds: appliedPatchIds,
                onFocusRule: { ruleId in
                    focusRuleInAuditLog(ruleId: ruleId)
                },
                onApplyProposal: { proposal in
                    Task { await applyPatchProposal(proposal) }
                }
            )
        }
    }

    func toggleAiForensicsDrawer() {
        let opening = !showAiDrawer
        withAnimation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion)) {
            showAiDrawer = opening
        }
        if opening && (aiReport == nil || aiReport?.localeCode != locale) {
            scheduleAiForensics(forceRefresh: false)
        }
    }

    func scheduleAiForensics(forceRefresh: Bool) {
        aiForensicsTask?.cancel()
        aiForensicsTask = Task {
            await runAiForensics(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    func runAiForensics(forceRefresh: Bool) async {
        aiError = nil
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: locale)

        if isDemoActive {
            // Strictly isolate --demo runs from SQLite KV cache.
            aiReport = RuleAuditAiEngine.demoReport(
                entries: entries,
                hitStats: hitStats,
                rules: store.mailRules,
                localeCode: locale
            )
            return
        }

        let vipAddresses = collectedVipAddresses()
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let cacheKey = RuleAuditAiEngine.cacheKey(
            entries: entries,
            hitStats: hitStats,
            rules: store.mailRules,
            localeCode: locale,
            glossaryEntries: glossaryEntries
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = RuleAuditAiEngine.decodeCache(cachedJson),
           (!cached.isHeuristicFallback || !store.settings.ai.enabled) {
            aiReport = cached
            return
        }

        guard !Task.isCancelled else { return }

        let localBaseline = RuleAuditAiEngine.analyzeLocally(
            entries: entries,
            hitStats: hitStats,
            rules: store.mailRules,
            vipAddresses: vipAddresses,
            localeCode: locale,
            isDemo: false
        )

        guard store.settings.ai.enabled, !entries.isEmpty else {
            aiReport = localBaseline
            return
        }

        isRunningAiForensics = true
        defer { isRunningAiForensics = false }

        let targetLang = TranslationTargetLanguage.from(code: locale)
        let prompt = RuleAuditAiEngine.buildForensicsPrompt(
            entries: entries,
            hitStats: hitStats,
            rules: store.mailRules,
            localBaseline: localBaseline,
            targetLanguage: targetLang,
            localeCode: locale
        )

        do {
            let result = try await store.client.aiCompleteText(
                system: "Plume Mail Rule Audit Log Forensics",
                prompt: prompt,
                scenario: "triage",
                outputLanguage: targetLang.aiLanguageCode,
                responseFormat: "json",
                glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
            )
            guard !Task.isCancelled else { return }

            if let parsed = RuleAuditAiEngine.parseForensicsResponse(
                result.text,
                entries: entries,
                hitStats: hitStats,
                rules: store.mailRules,
                localBaseline: localBaseline,
                targetLanguage: targetLang,
                localeCode: locale
            ) {
                aiReport = parsed
                if let encoded = RuleAuditAiEngine.encodeCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiError = aiTf("rule_audit_ai.error.forensics_failed", error.localizedDescription)
        }

        aiReport = localBaseline
    }

    func focusRuleInAuditLog(ruleId: String) {
        withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
            selectedRuleId = ruleId
        }
        let name = store.mailRules.first(where: { $0.id == ruleId })?.name
            ?? entries.first(where: { $0.ruleId == ruleId })?.ruleName
            ?? ruleId
        statusMessage = aiTf("rule_audit_ai.status.filtered_rule", name)
        errorMessage = nil
    }

    @MainActor
    func applyPatchProposal(_ proposal: RuleAuditAiPatchProposal) async {
        guard let targetRule = store.mailRules.first(where: { $0.id == proposal.ruleId }) else {
            aiError = aiT("rule_audit_ai.studio.tightener.rule_missing")
            return
        }
        applyingPatchIds.insert(proposal.id)
        defer { applyingPatchIds.remove(proposal.id) }

        let updatedRule = RuleAuditAiEngine.applyProposal(proposal, to: targetRule)
        let saved = await store.saveMailRule(updatedRule)
        if saved {
            appliedPatchIds.insert(proposal.id)
            if let current = aiReport {
                let updatedProposals = current.proposals.map { item -> RuleAuditAiPatchProposal in
                    var copy = item
                    if copy.id == proposal.id {
                        copy.applied = true
                    }
                    return copy
                }
                aiReport = RuleAuditAiReport(
                    generatedAtTs: current.generatedAtTs,
                    localeCode: current.localeCode,
                    targetLanguageCode: current.targetLanguageCode,
                    executiveSummary: current.executiveSummary,
                    findings: current.findings,
                    proposals: updatedProposals,
                    factCheck: current.factCheck,
                    fromCache: current.fromCache,
                    isHeuristicFallback: current.isHeuristicFallback,
                    isDemo: current.isDemo
                )
            }
            aiError = nil
            errorMessage = nil
            let toast = aiTf("rule_audit_ai.status.patch_applied", updatedRule.name)
            statusMessage = toast
            store.showActionToast(toast)
        } else {
            let reason = store.ruleErrorMessage ?? "Validation failed"
            aiError = aiTf("rule_audit_ai.error.patch_failed", reason)
        }
    }

    private func collectedVipAddresses() -> Set<String> {
        var result = Set<String>()
        for pref in store.senderPreferences where pref.isVip == true {
            let norm = SenderPreference.normalizedAddress(pref.senderAddr)
            if !norm.isEmpty { result.insert(norm) }
        }
        for msg in store.messages where msg.isVip {
            let norm = SenderPreference.normalizedAddress(msg.from.address)
            if !norm.isEmpty { result.insert(norm) }
        }
        return result
    }

    private func fallbackLocalReportForSheet() -> RuleAuditAiReport? {
        if isDemoActive {
            return RuleAuditAiEngine.demoReport(
                entries: entries,
                hitStats: hitStats,
                rules: store.mailRules,
                localeCode: locale
            )
        }
        return RuleAuditAiEngine.analyzeLocally(
            entries: entries,
            hitStats: hitStats,
            rules: store.mailRules,
            vipAddresses: collectedVipAddresses(),
            localeCode: locale,
            isDemo: false
        )
    }
}
