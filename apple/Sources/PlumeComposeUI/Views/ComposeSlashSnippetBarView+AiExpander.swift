import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ComposeSlashSnippetBarView {
    var activeAiSlashQuery: ComposeSlashAiQuery? {
        guard dismissedAiSlashBody != bodyText else { return nil }
        return ComposeSlashAiEngine.detectTrailingAiQuery(
            in: bodyText,
            signatureBlock: signatureBlock
        )
    }

    var isDemoActive: Bool {
        (store?.isDemoMode ?? false) || CommandLine.arguments.contains("--demo")
    }

    var replyContextText: String? {
        guard let detail = store?.selectedDetail else { return nil }
        let body = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
        return body.isEmpty ? nil : body
    }

    var detectedRecipientLanguage: TranslationTargetLanguage {
        let recipientEmails = AccountOnboardingHelper
            .parseRecipientAddresses(store?.composeState.to ?? "")
            .map(\.address)
        return ComposeSlashAiEngine.detectRecipientLanguage(
            recipients: recipientEmails,
            replySubject: store?.selectedDetail?.summary.subject ?? store?.composeState.subject,
            replyBody: replyContextText,
            preferredLanguageHint: store?.composeState.suggestedTranslateLanguage
        )
    }

    var activeGlossaryParams: [TranslationGlossaryParam] {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        return TranslationGlossaryStore.shared.rpcGlossaryParams
    }

    func aiSlashInlineDrawer(query: ComposeSlashAiQuery) -> some View {
        ComposeSlashAiDrawerView(
            query: query,
            detectedTargetLanguage: detectedRecipientLanguage,
            unresolvedVariableCount: unresolvedPlaceholders.count,
            isAiAutofilling: isAiAutofilling,
            localeCode: localeCode,
            onSelectQuickIntent: { intent in
                openAiExpander(prompt: intent.prompt, template: nil)
            },
            onAutoFillVariables: {
                Task { await runAiVariableAutoFill() }
            },
            onOpenExpander: {
                openAiExpander(prompt: query.intentText, template: nil)
            },
            onDismiss: {
                dismissedAiSlashBody = bodyText
            }
        )
    }

    var aiBilingualExpandToolbarButton: some View {
        Button {
            let selectedTpl = activeSlashQuery.flatMap { query in
                let matches = ComposeSnippetEngine.matchTemplates(
                    query: query.token,
                    templates: templates,
                    limit: 5
                )
                return ComposeSnippetEngine.selectedTemplate(in: matches, index: selectedIndex)
            }
            openAiExpander(
                prompt: activeAiSlashQuery?.intentText ?? "",
                template: selectedTpl
            )
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "wand.and.sparkles")
                    .font(.system(size: 10, weight: .semibold))
                Text(ComposeSlashAiL10n.string("compose.slash.ai.action.bilingual", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .help(ComposeSlashAiL10n.string("compose.slash.ai.action.bilingual_help", localeCode: localeCode))
    }

    var aiAutoFillVariablesButton: some View {
        Button {
            Task { await runAiVariableAutoFill() }
        } label: {
            HStack(spacing: 4) {
                if isAiAutofilling {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .semibold))
                }
                Text(isAiAutofilling
                     ? ComposeSlashAiL10n.string("compose.slash.ai.drawer.autofilling", localeCode: localeCode)
                     : ComposeSlashAiL10n.string("compose.slash.ai.action.autofill", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .disabled(isAiAutofilling)
        .fixedSize()
        .help(ComposeSlashAiL10n.string("compose.slash.ai.action.autofill_help", localeCode: localeCode))
    }

    var aiExpanderSheet: some View {
        ComposeSlashAiExpanderSheetView(
            store: store,
            templates: templates,
            templateContext: templateContext,
            detectedTargetLanguage: detectedRecipientLanguage,
            initialPrompt: aiExpanderInitialPrompt,
            initialTemplate: aiExpanderInitialTemplate,
            localeCode: localeCode,
            isDemoActive: isDemoActive,
            onInsertText: { formattedText in
                let updated = ComposeSlashAiEngine.applyAiExpansion(
                    in: bodyText,
                    query: activeAiSlashQuery,
                    expandedText: formattedText,
                    signatureBlock: signatureBlock
                )
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    dismissedAiSlashBody = nil
                    bodyText = updated
                }
                onBodyCommitted()
            }
        )
        .plumeThemeScope()
    }

    func openAiExpander(prompt: String, template: ReplyTemplate?) {
        aiExpanderInitialPrompt = prompt
        aiExpanderInitialTemplate = template
        showAiExpanderSheet = true
    }

    @MainActor
    func runAiVariableAutoFill() async {
        let keys = studioFields
        guard !keys.isEmpty else { return }

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isVariableStudioExpanded = true
        }

        let deterministic = ComposeSlashAiEngine.suggestVariablesFromContext(
            keys: keys,
            templateContext: templateContext,
            subject: store?.composeState.subject ?? templateContext.subject ?? "",
            draftBody: bodyText,
            replyBody: replyContextText
        )
        applyVariableSuggestions(deterministic)

        let remainingKeys = keys.filter {
            variableValues[$0]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
        }
        guard !remainingKeys.isEmpty else { return }

        if let store,
           store.settings.ai.enabled,
           !(store.composeTranslateLocalOnly && !store.settings.ai.isLocalEndpoint) {
            isAiAutofilling = true
            defer { isAiAutofilling = false }
            let prompt = ComposeSlashAiEngine.buildVariableAutofillPrompt(
                keys: remainingKeys,
                subject: store.composeState.subject,
                draftBody: bodyText,
                replyBody: replyContextText
            )
            if let res = try? await store.client.aiCompleteText(
                system: "Compose Slash Variable Autofill",
                prompt: prompt,
                scenario: "compose",
                outputLanguage: "en",
                responseFormat: "json",
                glossary: activeGlossaryParams.isEmpty ? nil : activeGlossaryParams
            ) {
                let parsed = ComposeSlashAiEngine.parseVariableAutofillResponse(
                    res.text,
                    allowedKeys: remainingKeys
                )
                applyVariableSuggestions(parsed)
                return
            }
        }

        if isDemoActive {
            let demoSuggestions = ComposeSlashAiEngine.demoVariableSuggestions(
                for: remainingKeys,
                localeCode: localeCode
            )
            applyVariableSuggestions(demoSuggestions)
        }
    }

    private func applyVariableSuggestions(_ suggestions: [ComposeSlashVariableSuggestion]) {
        for item in suggestions {
            aiVariableSuggestions[item.key.lowercased()] = item
            if (variableValues[item.key]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) {
                variableValues[item.key] = item.suggestedValue
            }
        }
    }
}
