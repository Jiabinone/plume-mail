import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// AI Prompt Architect, Token-Shielded Multilingual Localizer, Live Sandbox execution,
/// SQLite KV caching (`prompt_arch:` / `prompt_loc:`), and JSON import/export helpers.
extension AiCustomPromptsStudioSheetView {
    var aiArchitectDrawerSlot: some View {
        let liveAudit = AiPromptArchitectEngine.auditPrompt(
            name: draftName,
            instruction: draftInstruction,
            mode: draftMode,
            localeCode: locale
        )
        let glossaryCount = TranslationGlossaryStore.shared.enabledCount
        let hasSourceDraft = !draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !draftInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return AiPromptArchitectDrawerView(
            activeTab: $architectTab,
            goalPrompt: $architectGoal,
            targetLanguage: $architectTargetLang,
            desiredCategory: $architectCategory,
            desiredMode: $architectMode,
            localizeTargetLanguage: $localizeTargetLang,
            includeBackTranslation: $localizeBackTranslation,
            liveAudit: liveAudit,
            proposal: architectProposal,
            localizationResult: localizationResult,
            isGenerating: isRunningArchitect,
            isLocalizing: isRunningLocalize,
            architectError: architectError,
            localizeError: localizeError,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            glossaryCount: glossaryCount,
            hasSourceDraft: hasSourceDraft,
            sourceName: draftName,
            localeCode: locale,
            onGenerateProposal: { forceRefresh in
                triggerAiPromptArchitect(forceRefresh: forceRefresh)
            },
            onApplyProposalToDraft: { proposal in
                applyArchitectProposalToDraft(proposal)
            },
            onSaveProposalAsNew: { proposal in
                saveArchitectProposalAsNew(proposal)
            },
            onAutoHardenDraft: {
                applyAuditHardeningToDraft()
            },
            onRunLocalize: { forceRefresh in
                triggerAiPromptLocalize(forceRefresh: forceRefresh)
            },
            onRepairLocalizedTokens: {
                repairLocalizedResultTokens()
            },
            onReplaceDraftWithLocalized: { result in
                applyLocalizedPromptToDraft(result)
            },
            onSaveLocalizedCopy: { result in
                saveLocalizedPromptAsCopy(result)
            },
            onOpenAiSettings: {
                openAiSettingsFromPrompts()
            },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiArchitectDrawer = false
                }
            }
        )
    }

    var aiSandboxSheetSlot: some View {
        AiPromptSandboxSheetView(
            store: store,
            templateName: draftName,
            templateMode: draftMode,
            draftInstruction: $draftInstruction,
            isDemoActive: isDemoActive,
            localeCode: locale,
            onExecuteSandbox: { sample in
                try await runSandboxExecution(sample: sample)
            },
            onTranslateOutput: { text, targetLang in
                try await translateSandboxOutput(text: text, targetLanguage: targetLang)
            },
            onRefinePrompt: { currentInst, output, feedback in
                try await runSandboxRefine(
                    currentInstruction: currentInst,
                    sandboxOutput: output,
                    feedback: feedback
                )
            },
            onApplyRefined: { refinedInstruction in
                applyRefinedInstructionToDraft(refinedInstruction)
            },
            onOpenAiSettings: {
                showAiSandboxSheet = false
                openAiSettingsFromPrompts()
            }
        )
    }

    func toggleAiArchitectDrawer() {
        if !architectLangInitialized {
            let defaultLang = resolvedDefaultPromptLanguage()
            architectTargetLang = defaultLang
            localizeTargetLang = resolvedDefaultLocalizeLanguage(from: "\(draftName)\n\(draftInstruction)")
            architectLangInitialized = true
        }
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: locale)
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiArchitectDrawer.toggle()
        }
    }

    func openAiSettingsFromPrompts() {
        store.selectedSettingsTab = .ai
        dismiss()
        openSettings()
    }

    private func resolvedDefaultPromptLanguage() -> TranslationTargetLanguage {
        let configured = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        if !configured.isEmpty && configured.lowercased() != "auto" {
            return TranslationTargetLanguage.from(code: configured)
        }
        return AiCustomPromptsL10n.resolvedLocaleCode(from: locale) == "zh-Hans" ? .zhHans : .en
    }

    private func resolvedDefaultLocalizeLanguage(from sourceText: String) -> TranslationTargetLanguage {
        if let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: sourceText) {
            let sourceLang = TranslationTargetLanguage.from(code: detected)
            if sourceLang == .zhHans { return .en }
            if sourceLang == .en {
                return AiCustomPromptsL10n.resolvedLocaleCode(from: locale) == "zh-Hans" ? .zhHans : .ja
            }
        }
        return AiCustomPromptsL10n.resolvedLocaleCode(from: locale) == "zh-Hans" ? .en : .zhHans
    }

    // MARK: - AI Prompt Architect

    func triggerAiPromptArchitect(forceRefresh: Bool) {
        architectError = nil
        let goal = architectGoal.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !goal.isEmpty || isDemoActive else {
            architectError = AiPromptArchitectL10n.string("error.empty_goal", localeCode: locale)
            return
        }
        architectTask?.cancel()
        architectTask = Task { @MainActor in
            await runAiPromptArchitect(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    func runAiPromptArchitect(forceRefresh: Bool) async {
        architectError = nil
        let goal = architectGoal.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetLang = architectTargetLang
        let category = architectCategory
        let mode = architectMode

        let glossary = AiPromptArchitectEngine.activeGlossaryEntries(
            matching: [goal, draftName, draftInstruction],
            isDemo: isDemoActive,
            localeCode: locale
        )
        let cacheKey = AiPromptArchitectEngine.architectCacheKey(
            goal: goal,
            category: category,
            mode: mode,
            targetLanguage: targetLang,
            uiLocale: locale,
            glossaryFingerprint: glossary.fingerprint
        )

        if !forceRefresh && !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = AiPromptArchitectEngine.decodeCache(
               cachedJson,
               as: AiPromptArchitectProposal.self,
               skipDemoEntries: true,
               isDemoPredicate: { $0.isDemo }
           )
        {
            cached.isFromCache = true
            architectProposal = cached
            return
        }

        isRunningArchitect = true
        defer { isRunningArchitect = false }

        if isDemoActive || !store.settings.ai.enabled {
            try? await Task.sleep(for: .milliseconds(240))
            guard !Task.isCancelled else { return }
            architectProposal = AiPromptArchitectEngine.demoArchitectProposal(
                goal: goal,
                category: category,
                mode: mode,
                targetLanguage: targetLang,
                uiLocale: locale,
                markAsDemo: isDemoActive
            )
            return
        }

        let instruction = AiPromptArchitectEngine.buildArchitectInstruction(
            goal: goal,
            category: category,
            mode: mode,
            targetLanguage: targetLang,
            uiLocale: locale,
            glossaryEntries: glossary.entries
        )

        do {
            let proposal: AiPromptArchitectProposal
            if let anchorId = store.selectedDetail?.summary.id ?? store.messages.first?.id {
                let res = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: instruction,
                    outputLanguage: targetLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                proposal = AiPromptArchitectEngine.parseArchitectResponse(
                    rawText: res.body,
                    goal: goal,
                    category: category,
                    mode: mode,
                    targetLanguage: targetLang,
                    uiLocale: locale
                )
            } else {
                let seed = AiPromptArchitectEngine.demoArchitectProposal(
                    goal: goal,
                    category: category,
                    mode: mode,
                    targetLanguage: targetLang,
                    uiLocale: locale,
                    markAsDemo: false
                )
                let tr = try await store.client.aiTranslateText(
                    subject: seed.name,
                    body: seed.instructionTemplate,
                    targetLanguage: targetLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                let finalName = tr.translatedSubject.isEmpty ? seed.name : tr.translatedSubject
                let finalBody = tr.translatedBody.isEmpty ? seed.instructionTemplate : tr.translatedBody
                let audit = AiPromptArchitectEngine.auditPrompt(
                    name: finalName,
                    instruction: finalBody,
                    mode: mode,
                    localeCode: locale
                )
                proposal = AiPromptArchitectProposal(
                    name: finalName,
                    icon: seed.icon,
                    category: category,
                    mode: mode,
                    instructionTemplate: finalBody,
                    rationale: seed.rationale,
                    bilingualSummary: seed.bilingualSummary,
                    targetLanguage: targetLang,
                    qualityAudit: audit,
                    isFromCache: false,
                    isDemo: false
                )
            }

            architectProposal = proposal
            if !proposal.isDemo, let encoded = AiPromptArchitectEngine.encodeCache(proposal) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            architectError = AiPromptArchitectL10n.format("error.ai_failed", localeCode: locale, error.localizedDescription)
        }
    }

    // MARK: - Token-Shielded Prompt Localizer

    func triggerAiPromptLocalize(forceRefresh: Bool) {
        localizeError = nil
        let srcName = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        let srcInst = draftInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !srcName.isEmpty || !srcInst.isEmpty else {
            localizeError = AiPromptArchitectL10n.string("localize.empty_source", localeCode: locale)
            return
        }
        localizeTask?.cancel()
        localizeTask = Task { @MainActor in
            await runAiPromptLocalize(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    func runAiPromptLocalize(forceRefresh: Bool) async {
        localizeError = nil
        let srcName = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        let srcInst = draftInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetLang = localizeTargetLang
        let includeBack = localizeBackTranslation

        let glossary = AiPromptArchitectEngine.activeGlossaryEntries(
            matching: [srcName, srcInst],
            isDemo: isDemoActive,
            localeCode: locale
        )
        let cacheKey = AiPromptArchitectEngine.localizeCacheKey(
            name: srcName,
            instruction: srcInst,
            targetLanguage: targetLang,
            uiLocale: locale,
            includeBackTranslation: includeBack,
            glossaryFingerprint: glossary.fingerprint
        )

        if !forceRefresh && !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = AiPromptArchitectEngine.decodeCache(
               cachedJson,
               as: AiPromptLocalizationResult.self,
               skipDemoEntries: true,
               isDemoPredicate: { $0.isDemo }
           )
        {
            cached.isFromCache = true
            localizationResult = cached
            return
        }

        isRunningLocalize = true
        defer { isRunningLocalize = false }

        if isDemoActive || !store.settings.ai.enabled {
            try? await Task.sleep(for: .milliseconds(240))
            guard !Task.isCancelled else { return }
            localizationResult = AiPromptArchitectEngine.demoLocalizationResult(
                sourceName: srcName,
                sourceInstruction: srcInst,
                targetLanguage: targetLang,
                uiLocale: locale,
                includeBackTranslation: includeBack,
                glossaryAppliedCount: glossary.entries.count,
                markAsDemo: isDemoActive
            )
            return
        }

        let shield = AiPromptArchitectEngine.shieldPlaceholders(in: srcInst)
        let instruction = AiPromptArchitectEngine.buildLocalizeInstruction(
            name: srcName,
            shieldedInstruction: shield.shieldedText,
            targetLanguage: targetLang,
            uiLocale: locale,
            includeBackTranslation: includeBack,
            glossaryEntries: glossary.entries
        )

        do {
            let result: AiPromptLocalizationResult
            if let anchorId = store.selectedDetail?.summary.id ?? store.messages.first?.id {
                let res = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: instruction,
                    outputLanguage: targetLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                result = AiPromptArchitectEngine.parseLocalizationResponse(
                    rawText: res.body,
                    sourceName: srcName,
                    sourceInstruction: srcInst,
                    shield: shield,
                    targetLanguage: targetLang,
                    uiLocale: locale,
                    glossaryAppliedCount: glossary.entries.count
                )
            } else {
                let tr = try await store.client.aiTranslateText(
                    subject: srcName,
                    body: shield.shieldedText,
                    targetLanguage: targetLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                let restoredName = AiPromptArchitectEngine.restorePlaceholders(in: tr.translatedSubject, shield: shield)
                let restoredBody = AiPromptArchitectEngine.restorePlaceholders(in: tr.translatedBody, shield: shield)
                let guardResult = AiPromptArchitectEngine.verifyPlaceholderIntegrity(source: srcInst, localized: restoredBody)
                result = AiPromptLocalizationResult(
                    targetLanguage: targetLang,
                    localizedName: restoredName.isEmpty ? srcName : restoredName,
                    localizedInstruction: restoredBody.isEmpty ? srcInst : restoredBody,
                    backTranslationName: "",
                    backTranslationInstruction: "",
                    notes: "",
                    placeholderGuard: guardResult,
                    glossaryAppliedCount: glossary.entries.count,
                    isFromCache: false,
                    isDemo: false
                )
            }

            localizationResult = result
            if !result.isDemo, let encoded = AiPromptArchitectEngine.encodeCache(result) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            localizeError = AiPromptArchitectL10n.format("error.ai_failed", localeCode: locale, error.localizedDescription)
        }
    }

    // MARK: - Live Sandbox & Iterative Refine Execution

    @MainActor
    func runSandboxExecution(sample: AiPromptSandboxSample) async throws -> AiPromptSandboxRunResult {
        let context = AiPromptRenderContext(
            sender: sample.sender,
            subject: sample.subject,
            dateText: sample.dateText,
            outputLanguage: AiCustomPromptEngine.resolvedOutputLanguageLabel(
                rawSetting: store.settings.ai.outputLanguage,
                localeCode: locale
            ),
            bodyText: sample.bodyText
        )
        let tempTemplate = AiCustomPromptTemplate(
            id: selectedTemplate?.id ?? "sandbox-draft",
            name: draftName,
            icon: draftIcon,
            category: draftCategory,
            mode: draftMode,
            instructionTemplate: draftInstruction
        )
        let rendered = AiCustomPromptEngine.renderInstruction(
            template: tempTemplate,
            context: context,
            localeCode: locale
        )

        if isDemoActive || !store.settings.ai.enabled {
            try? await Task.sleep(for: .milliseconds(260))
            return AiPromptArchitectEngine.demoSandboxRun(
                sample: sample,
                renderedInstruction: rendered,
                localeCode: locale
            )
        }

        let start = Date()
        let output: String
        if let messageId = sample.messageId ?? store.selectedDetail?.summary.id ?? store.messages.first?.id {
            let res = try await store.client.aiDraftReply(
                messageId: messageId,
                instruction: rendered,
                outputLanguage: store.settings.ai.outputLanguage.isEmpty ? nil : store.settings.ai.outputLanguage
            )
            output = res.body
        } else {
            let tr = try await store.client.aiTranslateText(
                subject: sample.subject,
                body: rendered,
                targetLanguage: resolvedDefaultPromptLanguage().aiLanguageCode
            )
            output = tr.translatedBody
        }
        let elapsedMs = max(1, Int(Date().timeIntervalSince(start) * 1_000))
        return AiPromptSandboxRunResult(
            sampleTitle: sample.title,
            renderedInstruction: rendered,
            outputText: output,
            elapsedMs: elapsedMs,
            inputCharCount: rendered.count,
            outputCharCount: output.count,
            isDemo: false
        )
    }

    @MainActor
    func translateSandboxOutput(text: String, targetLanguage: TranslationTargetLanguage) async throws -> String {
        if isDemoActive || !store.settings.ai.enabled {
            try? await Task.sleep(for: .milliseconds(180))
            if targetLanguage == .zhHans {
                return "【中文对照译文】\n" + text
            }
            return "[\(targetLanguage.nativeName) Side-by-Side Translation]\n" + text
        }
        let res = try await store.client.aiTranslateText(
            subject: "",
            body: text,
            targetLanguage: targetLanguage.aiLanguageCode
        )
        return res.translatedBody
    }

    @MainActor
    func runSandboxRefine(
        currentInstruction: String,
        sandboxOutput: String,
        feedback: String
    ) async throws -> AiPromptRefineProposal {
        if isDemoActive || !store.settings.ai.enabled {
            try? await Task.sleep(for: .milliseconds(220))
            return AiPromptArchitectEngine.demoRefineProposal(
                currentInstruction: currentInstruction,
                feedback: feedback,
                uiLocale: locale,
                markAsDemo: isDemoActive
            )
        }

        let prompt = AiPromptArchitectEngine.buildRefineInstruction(
            currentInstruction: currentInstruction,
            sandboxOutput: sandboxOutput,
            feedback: feedback,
            uiLocale: locale
        )
        if let anchorId = store.selectedDetail?.summary.id ?? store.messages.first?.id {
            let res = try await store.client.aiDraftReply(
                messageId: anchorId,
                instruction: prompt,
                outputLanguage: resolvedDefaultPromptLanguage().aiLanguageCode
            )
            return AiPromptArchitectEngine.parseRefineResponse(
                rawText: res.body,
                currentInstruction: currentInstruction,
                feedback: feedback,
                uiLocale: locale
            )
        }
        return AiPromptArchitectEngine.demoRefineProposal(
            currentInstruction: currentInstruction,
            feedback: feedback,
            uiLocale: locale,
            markAsDemo: false
        )
    }

    // MARK: - Writeback & Persistence Actions

    func applyArchitectProposalToDraft(_ proposal: AiPromptArchitectProposal) {
        draftName = proposal.name
        draftIcon = proposal.icon
        draftCategory = proposal.category
        draftMode = proposal.mode
        draftInstruction = proposal.instructionTemplate
        errorMessage = nil
        statusMessage = AiPromptArchitectL10n.string("toast.architect_applied", localeCode: locale)
    }

    func saveArchitectProposalAsNew(_ proposal: AiPromptArchitectProposal) {
        errorMessage = nil
        do {
            let created = try promptStore.addCustomTemplate(
                name: proposal.name,
                category: proposal.category,
                mode: proposal.mode,
                icon: proposal.icon,
                instructionTemplate: proposal.instructionTemplate,
                isPinned: false
            )
            selectTemplate(created)
            statusMessage = AiPromptArchitectL10n.string("toast.architect_saved", localeCode: locale)
        } catch let err as AiPromptLibraryError {
            errorMessage = err.localizedMessage(localeCode: locale)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func applyAuditHardeningToDraft() {
        draftInstruction = AiPromptArchitectEngine.hardenInstruction(
            instruction: draftInstruction,
            mode: draftMode,
            localeCode: locale
        )
        errorMessage = nil
        statusMessage = AiPromptArchitectL10n.string("toast.template_hardened", localeCode: locale)
    }

    func repairLocalizedResultTokens() {
        guard var current = localizationResult else { return }
        let repaired = AiPromptArchitectEngine.autoRepairMissingPlaceholders(
            source: draftInstruction,
            localized: current.localizedInstruction
        )
        current.localizedInstruction = repaired
        current.placeholderGuard = AiPromptArchitectEngine.verifyPlaceholderIntegrity(
            source: draftInstruction,
            localized: repaired
        )
        localizationResult = current
        statusMessage = AiPromptArchitectL10n.string("toast.tokens_repaired", localeCode: locale)
    }

    func applyLocalizedPromptToDraft(_ result: AiPromptLocalizationResult) {
        draftName = result.localizedName
        draftInstruction = result.localizedInstruction
        errorMessage = nil
        statusMessage = AiPromptArchitectL10n.string("toast.localized_replaced", localeCode: locale)
    }

    func saveLocalizedPromptAsCopy(_ result: AiPromptLocalizationResult) {
        errorMessage = nil
        do {
            let created = try promptStore.addCustomTemplate(
                name: result.localizedName,
                category: draftCategory,
                mode: draftMode,
                icon: draftIcon,
                instructionTemplate: result.localizedInstruction,
                isPinned: false
            )
            selectTemplate(created)
            statusMessage = AiPromptArchitectL10n.string("toast.localized_saved", localeCode: locale)
        } catch let err as AiPromptLibraryError {
            errorMessage = err.localizedMessage(localeCode: locale)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func applyRefinedInstructionToDraft(_ refinedInstruction: String) {
        draftInstruction = refinedInstruction
        errorMessage = nil
        statusMessage = AiPromptArchitectL10n.string("toast.refined_applied", localeCode: locale)
    }

    // MARK: - JSON Import / Export (Migrated to Keep Main Studio File Compact)

    func exportPromptsToPanel() {
        errorMessage = nil
        guard let result = AiCustomPromptsJsonPanelHelper.exportPrompts(promptStore: promptStore, locale: locale) else { return }
        switch result {
        case .success(let count):
            statusMessage = tf("toast.exported", Int64(count))
        case .failure(let err as AiPromptLibraryError):
            errorMessage = err.localizedMessage(localeCode: locale)
        case .failure(let err):
            errorMessage = err.localizedDescription
        }
    }

    func importPromptsFromPanel() {
        errorMessage = nil
        guard let result = AiCustomPromptsJsonPanelHelper.importPrompts(promptStore: promptStore) else { return }
        switch result {
        case .success(let parsed):
            if let firstImported = parsed.templates.first { selectTemplate(firstImported) }
            statusMessage = parsed.skippedCount > 0
                ? tf("toast.imported_with_skipped", Int64(parsed.templates.count), Int64(parsed.skippedCount))
                : tf("toast.imported", Int64(parsed.templates.count))
        case .failure(let err as AiPromptLibraryError):
            errorMessage = err.localizedMessage(localeCode: locale)
        case .failure(let err):
            errorMessage = err.localizedDescription
        }
    }

    // MARK: - CRUD & Run Actions (Migrated from Main View)

    func saveDraft() {
        errorMessage = nil
        statusMessage = nil
        do {
            if isCreatingNew {
                let created = try promptStore.addCustomTemplate(
                    name: draftName,
                    category: draftCategory,
                    mode: draftMode,
                    icon: draftIcon,
                    instructionTemplate: draftInstruction,
                    isPinned: draftPinned
                )
                isCreatingNew = false
                selectedId = created.id
                loadDraft(from: created)
                statusMessage = t("toast.created")
            } else if let selectedId {
                if let updated = try promptStore.updateTemplate(
                    id: selectedId,
                    name: draftName,
                    category: draftCategory,
                    mode: draftMode,
                    icon: draftIcon,
                    instructionTemplate: draftInstruction,
                    isPinned: draftPinned,
                    localeCode: locale
                ) {
                    loadDraft(from: updated)
                    statusMessage = t("toast.saved")
                }
            }
        } catch let err as AiPromptLibraryError {
            errorMessage = err.localizedMessage(localeCode: locale)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func duplicateCurrentTemplate(_ item: AiCustomPromptTemplate) {
        errorMessage = nil
        if let copy = promptStore.duplicateTemplate(id: item.id, localeCode: locale) {
            selectTemplate(copy)
            statusMessage = t("toast.duplicated")
        }
    }

    func confirmDeleteTemplate(_ id: String) {
        pendingDeleteId = nil
        if promptStore.deleteCustomTemplate(id: id) {
            if let next = filteredTemplates.first ?? promptStore.templates.first {
                selectTemplate(next)
            } else {
                beginNewTemplateDraft()
            }
            statusMessage = t("toast.deleted")
        }
    }

    func runOnEmail(_ detail: MessageDetail) {
        if let current = selectedTemplate {
            promptStore.recordUsage(id: current.id)
        }
        let rendered = liveRenderedPreview
        switch draftMode {
        case .draftReply:
            store.showAiPanel = true
            dismiss()
            openWindow(id: "compose")
            Task {
                await store.startAiDraftReplyStream(detail: detail, instruction: rendered)
            }
        case .copyPrompt:
            store.copyWithToast(value: rendered, label: t("toast.copied_prompt"))
            statusMessage = t("toast.copied_prompt")
        }
    }
}
