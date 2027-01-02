import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension RuleTemplatesGalleryView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var currentAiTemplate: MailRuleTemplate {
        let all = MailRuleTemplate.builtInTemplates()
        return all.first(where: { $0.id == selectedAiTemplateId }) ?? all[0]
    }

    func aiT(_ key: String) -> String {
        RuleTemplatesAiL10n.string(key, localeCode: locale)
    }

    func aiTf(_ key: String, _ args: CVarArg...) -> String {
        let template = aiT(key)
        return String(format: template, locale: Locale(identifier: locale), arguments: args)
    }

    var aiGalleryEntryButton: some View {
        Button {
            toggleAiDrawer()
        } label: {
            Label(aiT("rules.ai_localizer.entry.button"), systemImage: "sparkles")
        }
        .buttonStyle(SettingsActionButtonStyle(variant: showAiDrawer ? .primary : .secondary, compact: true))
        .help(aiT("rules.ai_localizer.entry.button_help"))
        .focusEffectDisabled()
    }

    func aiTemplateCardButton(for template: MailRuleTemplate) -> some View {
        Button {
            openAiStudio(for: template)
        } label: {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        .help(aiT("rules.ai_localizer.card.action_help"))
        .accessibilityLabel(aiT("rules.ai_localizer.card.action_help"))
        .focusEffectDisabled()
    }

    var ruleTemplatesAiDrawerSection: some View {
        RuleTemplatesAiDrawerView(
            localeCode: locale,
            isDemoActive: isDemoActive,
            isAiEnabled: store.settings.ai.enabled,
            selectedTemplate: currentAiTemplate,
            plan: aiLocalizedPlan,
            enabledConditionIds: aiEnabledConditionIds,
            isLoading: isRunningAiLocalizer,
            isInstalling: isInstallingAiRule,
            errorMessage: aiLocalizerError,
            installFeedback: aiInstallFeedback,
            onSelectTemplate: { tpl in
                selectedAiTemplateId = tpl.id
                scheduleTemplateAiLocalization(forceRefresh: false)
            },
            onRefresh: {
                scheduleTemplateAiLocalization(forceRefresh: true)
            },
            onOpenStudio: {
                showRuleTemplatesAiStudio = true
            },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiDrawer = false
                }
            },
            onInstallLocalized: {
                guard let plan = aiLocalizedPlan else { return }
                Task {
                    await installLocalizedRulePlan(plan, enabledConditionIds: aiEnabledConditionIds)
                }
            },
            onOpenInEditor: {
                guard let plan = aiLocalizedPlan else { return }
                openLocalizedPlanInEditor(plan, enabledConditionIds: aiEnabledConditionIds)
            }
        )
        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
    }

    @ViewBuilder
    var ruleTemplatesAiStudioSheet: some View {
        let activePlan = aiLocalizedPlan ?? RuleTemplatesAiEngine.buildLocalPlan(
            template: currentAiTemplate,
            languages: aiSelectedLanguages,
            customPrompt: aiCustomPrompt,
            messages: store.messages,
            localeCode: locale,
            glossaryEntries: TranslationGlossaryStore.shared.enabledEntries
        )
        RuleTemplatesAiStudioSheetView(
            store: store,
            localeCode: locale,
            isDemoActive: isDemoActive,
            selectedTemplateId: $selectedAiTemplateId,
            selectedLanguages: $aiSelectedLanguages,
            customPrompt: $aiCustomPrompt,
            enabledConditionIds: $aiEnabledConditionIds,
            plan: activePlan,
            isCompiling: isRunningAiLocalizer,
            isInstalling: isInstallingAiRule,
            errorMessage: aiLocalizerError,
            installFeedback: aiInstallFeedback,
            onCompile: { forceRefresh in
                scheduleTemplateAiLocalization(forceRefresh: forceRefresh)
            },
            onRerunDryRun: {
                rerunLocalDryRun()
            },
            onInstallLocalized: {
                let targetPlan = aiLocalizedPlan ?? activePlan
                Task {
                    await installLocalizedRulePlan(targetPlan, enabledConditionIds: aiEnabledConditionIds)
                }
            },
            onOpenInEditor: {
                let targetPlan = aiLocalizedPlan ?? activePlan
                openLocalizedPlanInEditor(targetPlan, enabledConditionIds: aiEnabledConditionIds)
            }
        )
    }

    func toggleAiDrawer() {
        let opening = !showAiDrawer
        if opening && (aiLocalizedPlan == nil || aiLocalizedPlan?.templateId != selectedAiTemplateId) {
            seedImmediateBaseline(for: currentAiTemplate)
            scheduleTemplateAiLocalization(forceRefresh: false)
        }
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiDrawer = opening
        }
    }

    func openAiStudio(for template: MailRuleTemplate) {
        selectedAiTemplateId = template.id
        aiInstallFeedback = nil
        if !showAiDrawer {
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                showAiDrawer = true
            }
        }
        if aiLocalizedPlan?.templateId != template.id {
            seedImmediateBaseline(for: template)
            scheduleTemplateAiLocalization(forceRefresh: false)
        }
        showRuleTemplatesAiStudio = true
    }

    private func seedImmediateBaseline(for template: MailRuleTemplate) {
        if isDemoActive {
            applyPlanSelection(RuleTemplatesAiEngine.demoPlan(
                template: template,
                languages: aiSelectedLanguages,
                customPrompt: aiCustomPrompt,
                messages: store.messages,
                localeCode: locale
            ))
        } else {
            applyPlanSelection(RuleTemplatesAiEngine.buildLocalPlan(
                template: template,
                languages: aiSelectedLanguages,
                customPrompt: aiCustomPrompt,
                messages: store.messages,
                localeCode: locale,
                glossaryEntries: TranslationGlossaryStore.shared.enabledEntries
            ))
        }
    }

    func scheduleTemplateAiLocalization(forceRefresh: Bool) {
        aiLocalizerTask?.cancel()
        aiLocalizerTask = Task {
            await runTemplateAiLocalization(
                template: currentAiTemplate,
                languages: aiSelectedLanguages,
                customPrompt: aiCustomPrompt,
                forceRefresh: forceRefresh
            )
        }
    }

    @MainActor
    func runTemplateAiLocalization(
        template: MailRuleTemplate,
        languages: [RuleTemplateAiLanguagePack],
        customPrompt: String,
        forceRefresh: Bool
    ) async {
        aiLocalizerError = nil
        aiInstallFeedback = nil
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: locale)

        if isDemoActive {
            let demo = RuleTemplatesAiEngine.demoPlan(
                template: template,
                languages: languages,
                customPrompt: customPrompt,
                messages: store.messages,
                localeCode: locale
            )
            applyPlanSelection(demo)
            return
        }

        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let cacheKey = RuleTemplatesAiEngine.cacheKey(
            templateId: template.id,
            languages: languages,
            customPrompt: customPrompt,
            localeCode: locale,
            glossaryEntries: glossaryEntries
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = RuleTemplatesAiEngine.decodeCache(cachedJson),
           (cached.usedLiveAi || !store.settings.ai.enabled) {
            applyPlanSelection(cached)
            return
        }

        guard !Task.isCancelled else { return }

        let baseline = RuleTemplatesAiEngine.buildLocalPlan(
            template: template,
            languages: languages,
            customPrompt: customPrompt,
            messages: store.messages,
            localeCode: locale,
            glossaryEntries: glossaryEntries
        )

        var resolvedPlan = baseline
        if store.settings.ai.enabled {
            isRunningAiLocalizer = true
            defer { isRunningAiLocalizer = false }

            let prompt = RuleTemplatesAiEngine.buildLocalizationPrompt(
                template: template,
                languages: languages,
                customPrompt: customPrompt,
                localeCode: locale,
                glossaryEntries: glossaryEntries
            )
            let targetLang = TranslationTargetLanguage.from(code: locale)
            let trimmedCustom = customPrompt.trimmingCharacters(in: .whitespacesAndNewlines)

            do {
                let translated = try await store.client.aiTranslateText(
                    subject: RuleTemplatesAndPortabilityL10n.string(template.titleKey, localeCode: locale),
                    body: prompt,
                    targetLanguage: targetLang.aiLanguageCode,
                    tone: nil,
                    glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                )
                guard !Task.isCancelled else { return }

                var parsedRule: AiParseRuleResult? = nil
                if !trimmedCustom.isEmpty {
                    let rulePrompt = "\(RuleTemplatesAndPortabilityL10n.string(template.titleKey, localeCode: "en")): \(trimmedCustom)"
                    parsedRule = try? await store.client.aiParseMailRule(
                        prompt: rulePrompt,
                        accountId: nil,
                        targetLanguage: targetLang.aiLanguageCode
                    )
                }

                guard !Task.isCancelled else { return }
                resolvedPlan = RuleTemplatesAiEngine.mergeAiResult(
                    basePlan: baseline,
                    baseTemplate: template,
                    parsedRule: parsedRule,
                    translatedSubject: translated.translatedSubject,
                    translatedBody: translated.translatedBody,
                    messages: store.messages,
                    localeCode: locale
                )
            } catch {
                guard !Task.isCancelled else { return }
                aiLocalizerError = aiTf("rules.ai_localizer.error.ai_fallback", error.localizedDescription)
                resolvedPlan = baseline
            }
        }

        // Enrich with real daemon preview matches when connected, silently keeping local simulation on failure.
        let draftRule = RuleTemplatesAiEngine.materializeMailRule(
            from: resolvedPlan,
            enabledConditionIds: nil,
            priority: 100
        )
        if let preview = try? await store.previewMailRule(draftRule, limit: 8) {
            resolvedPlan = RuleTemplatesAiEngine.enrichWithPreviewResult(
                preview,
                plan: resolvedPlan,
                enabledConditionIds: nil,
                localeCode: locale
            )
        }

        guard !Task.isCancelled else { return }
        if resolvedPlan.usedLiveAi,
           let encoded = RuleTemplatesAiEngine.encodeCache(resolvedPlan) {
            try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
        }
        applyPlanSelection(resolvedPlan)
    }

    @MainActor
    func installLocalizedRulePlan(
        _ plan: RuleTemplateAiLocalizedPlan,
        enabledConditionIds: Set<String>
    ) async {
        guard !isInstallingAiRule else { return }
        isInstallingAiRule = true
        defer { isInstallingAiRule = false }

        let nextPriority = Int((store.mailRules.map(\.priority).max() ?? 0) + 10)
        let rule = RuleTemplatesAiEngine.materializeMailRule(
            from: plan,
            enabledConditionIds: enabledConditionIds,
            priority: nextPriority
        )
        let saved = await store.saveMailRule(rule)
        if saved {
            aiLocalizerError = nil
            let msg = aiTf("rules.ai_localizer.status.installed", rule.name)
            aiInstallFeedback = msg
            store.ruleStatusMessage = msg
            store.showActionToast(msg)
        } else {
            let reason = store.ruleErrorMessage ?? "Validation failed"
            aiLocalizerError = aiTf("rules.ai_localizer.error.save_failed", reason)
        }
    }

    func openLocalizedPlanInEditor(
        _ plan: RuleTemplateAiLocalizedPlan,
        enabledConditionIds: Set<String>
    ) {
        let nextPriority = Int((store.mailRules.map(\.priority).max() ?? 0) + 10)
        let rule = RuleTemplatesAiEngine.materializeMailRule(
            from: plan,
            enabledConditionIds: enabledConditionIds,
            priority: nextPriority
        )
        store.openNewRuleEditor(template: rule)
        let msg = aiT("rules.ai_localizer.status.opened_editor")
        aiInstallFeedback = msg
        store.showActionToast(msg)
    }

    private func rerunLocalDryRun() {
        guard var current = aiLocalizedPlan else { return }
        let conditions = RuleTemplatesAiEngine.selectedConditions(
            from: current,
            enabledConditionIds: aiEnabledConditionIds
        )
        let localSamples = RuleTemplatesAiEngine.simulateMatches(
            conditions: conditions,
            matchMode: current.matchMode,
            messages: store.messages,
            localeCode: locale
        )
        current.matchSamples = localSamples.isEmpty && isDemoActive
            ? RuleTemplatesAiEngine.demoPlan(
                template: currentAiTemplate,
                languages: aiSelectedLanguages,
                customPrompt: aiCustomPrompt,
                messages: store.messages,
                localeCode: locale
            ).matchSamples
            : localSamples
        aiLocalizedPlan = current
    }

    private func applyPlanSelection(_ plan: RuleTemplateAiLocalizedPlan) {
        aiLocalizedPlan = plan
        aiEnabledConditionIds = Set(plan.conditionDiffs.filter(\.isEnabledByDefault).prefix(10).map(\.id))
    }
}
