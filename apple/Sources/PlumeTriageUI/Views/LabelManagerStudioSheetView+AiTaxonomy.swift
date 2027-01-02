import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension LabelManagerStudioSheetView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    // MARK: - Header Toggle & Trailing Drawer

    var aiTaxonomyToggleButton: some View {
        Button {
            toggleAiDrawer()
        } label: {
            HStack(spacing: 4.5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(showAiDrawer ? palette.inkOnAccent : palette.accentAi)
                Text(LabelAiTaxonomyL10n.string("labels_ai.header.toggle", localeCode: locale))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(showAiDrawer ? palette.inkOnAccent : palette.inkPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(showAiDrawer ? palette.accentAi : palette.accentAiSoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        palette.accentAi.opacity(palette.isDark ? 0.45 : 0.30),
                        lineWidth: 0.75
                    )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .help(LabelAiTaxonomyL10n.string("labels_ai.header.toggle_help", localeCode: locale))
    }

    var aiTaxonomyDrawerPane: some View {
        LabelAiArchitectDrawerView(
            store: store,
            localeCode: locale,
            isDemoActive: isDemoActive,
            activeTab: Binding(
                get: { aiDrawerTab },
                set: { selectAiDrawerTab($0) }
            ),
            targetLanguage: Binding(
                get: { aiTargetLanguage },
                set: { selectAiTargetLanguage($0) }
            ),
            taxonomyAudit: aiTaxonomyAudit,
            bilingualGloss: aiBilingualGloss,
            isLoadingTaxonomy: isRunningAiTaxonomy,
            isLoadingBilingual: isRunningAiBilingual,
            errorMessage: aiErrorMessage,
            onRefresh: { refreshActiveAiTab() },
            onClose: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiDrawer = false
                }
            },
            onOpenMergeProposal: { openMergeFromAiProposal($0) },
            onCreateSuggestedLabel: { createSuggestedLabel($0) },
            onApplyStandardizedName: { labelId, newName in
                applyStandardizedLabelName(labelId: labelId, newName: newName)
            },
            onCopyMarkdown: { copyBilingualTaxonomyMarkdown() },
            onOpenAutoTagger: { showAiAutoTaggerSheet = true },
            onOpenAiSettings: { openAiSettings() }
        )
        .transition(PlumeMotion.revealTransition(edge: .trailing, reduceMotion: reduceMotion))
    }

    var aiAutoTaggerSheetContent: some View {
        LabelAiAutoTaggerSheetView(
            store: store,
            localeCode: locale,
            isDemoActive: isDemoActive,
            initialTargetLanguage: aiTargetLanguage,
            onApplied: {
                if aiDrawerTab == .taxonomy || aiTaxonomyAudit != nil {
                    scheduleAiTaxonomyAudit(forceRefresh: false)
                }
            }
        )
    }

    // MARK: - Navigation & Lifecycle

    func toggleAiDrawer() {
        let opening = !showAiDrawer
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiDrawer = opening
        }
        guard opening else { return }
        switch aiDrawerTab {
        case .taxonomy:
            if aiTaxonomyAudit == nil || aiTaxonomyAudit?.targetLanguage != aiTargetLanguage.rawValue {
                scheduleAiTaxonomyAudit(forceRefresh: false)
            }
        case .bilingual:
            if aiBilingualGloss == nil || aiBilingualGloss?.targetLanguage != aiTargetLanguage.rawValue {
                scheduleAiBilingualGloss(forceRefresh: false)
            }
        }
    }

    func selectAiDrawerTab(_ tab: LabelAiDrawerTab) {
        guard aiDrawerTab != tab else { return }
        aiDrawerTab = tab
        aiErrorMessage = nil
        switch tab {
        case .taxonomy:
            if aiTaxonomyAudit == nil || aiTaxonomyAudit?.targetLanguage != aiTargetLanguage.rawValue {
                scheduleAiTaxonomyAudit(forceRefresh: false)
            }
        case .bilingual:
            if aiBilingualGloss == nil || aiBilingualGloss?.targetLanguage != aiTargetLanguage.rawValue {
                scheduleAiBilingualGloss(forceRefresh: false)
            }
        }
    }

    func selectAiTargetLanguage(_ newLanguage: TranslationTargetLanguage) {
        guard aiTargetLanguage != newLanguage else { return }
        aiTargetLanguage = newLanguage
        aiErrorMessage = nil
        switch aiDrawerTab {
        case .taxonomy:
            scheduleAiTaxonomyAudit(forceRefresh: false)
        case .bilingual:
            scheduleAiBilingualGloss(forceRefresh: false)
        }
    }

    func refreshActiveAiTab() {
        switch aiDrawerTab {
        case .taxonomy:
            scheduleAiTaxonomyAudit(forceRefresh: true)
        case .bilingual:
            scheduleAiBilingualGloss(forceRefresh: true)
        }
    }

    func cancelAiTaxonomyTasks() {
        aiTaxonomyTask?.cancel()
        aiTaxonomyTask = nil
        aiBilingualTask?.cancel()
        aiBilingualTask = nil
    }

    // MARK: - Async AI Orchestration & SQLite KV Cache

    func scheduleAiTaxonomyAudit(forceRefresh: Bool) {
        aiTaxonomyTask?.cancel()
        aiTaxonomyTask = Task {
            await runAiTaxonomyAudit(forceRefresh: forceRefresh)
        }
    }

    func scheduleAiBilingualGloss(forceRefresh: Bool) {
        aiBilingualTask?.cancel()
        aiBilingualTask = Task {
            await runAiBilingualGloss(forceRefresh: forceRefresh)
        }
    }

    func runAiTaxonomyAudit(forceRefresh: Bool) async {
        aiErrorMessage = nil
        let labels = store.labels
        guard !labels.isEmpty else {
            aiTaxonomyAudit = nil
            return
        }

        let targetLang = aiTargetLanguage
        let messages = store.messages
        let cacheKey = LabelAiTaxonomyEngine.taxonomyCacheKey(
            labels: labels,
            messages: messages,
            targetLanguage: targetLang
        )

        if !forceRefresh,
           !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = LabelAiTaxonomyEngine.decodeCache(cachedJson, as: LabelAiTaxonomyAudit.self),
           (!cached.isHeuristic || !store.settings.ai.enabled) {
            guard !Task.isCancelled else { return }
            cached.fromCache = true
            cached.mergeProposals = LabelAiTaxonomyEngine.validatedMergeProposals(
                cached.mergeProposals,
                validLabels: labels
            )
            aiTaxonomyAudit = cached
            return
        }

        guard !Task.isCancelled else { return }

        if isDemoActive {
            // Never write SQLite cache when isDemoActive.
            aiTaxonomyAudit = LabelAiTaxonomyEngine.demoTaxonomyAudit(
                labels: labels,
                messages: messages,
                targetLanguage: targetLang,
                localeCode: locale
            )
            return
        }

        if store.settings.ai.enabled {
            isRunningAiTaxonomy = true
            defer { isRunningAiTaxonomy = false }

            let prompt = LabelAiTaxonomyEngine.buildTaxonomyAuditPrompt(
                labels: labels,
                messages: messages,
                targetLanguage: targetLang,
                localeCode: locale
            )
            do {
                let rawResponse: String
                if let anchorId = messages.first?.id {
                    let res = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: targetLang.aiLanguageCode
                    )
                    rawResponse = res.body
                } else {
                    let res = try await store.client.aiCompleteText(
                        system: "Label Taxonomy Audit",
                        prompt: prompt,
                        scenario: "analysis",
                        outputLanguage: targetLang.aiLanguageCode,
                        responseFormat: "json",
                        glossary: nil
                    )
                    rawResponse = res.text
                }
                guard !Task.isCancelled else { return }
                if let parsed = LabelAiTaxonomyEngine.parseTaxonomyAuditResponse(
                    rawResponse,
                    labels: labels,
                    targetLanguage: targetLang,
                    localeCode: locale
                ) {
                    aiTaxonomyAudit = parsed
                    if let encoded = LabelAiTaxonomyEngine.encodeCache(parsed) {
                        try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                    }
                    return
                }
            } catch {
                guard !Task.isCancelled else { return }
                aiErrorMessage = error.localizedDescription
            }
        }

        let heuristic = LabelAiTaxonomyEngine.heuristicTaxonomyAudit(
            labels: labels,
            messages: messages,
            targetLanguage: targetLang,
            localeCode: locale
        )
        aiTaxonomyAudit = heuristic
        if !isDemoActive, let encoded = LabelAiTaxonomyEngine.encodeCache(heuristic) {
            try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
        }
    }

    func runAiBilingualGloss(forceRefresh: Bool) async {
        aiErrorMessage = nil
        let labels = store.labels
        guard !labels.isEmpty else {
            aiBilingualGloss = nil
            return
        }

        let targetLang = aiTargetLanguage
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: locale)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let cacheKey = LabelAiTaxonomyEngine.bilingualGlossCacheKey(
            labels: labels,
            targetLanguage: targetLang,
            glossaryFingerprint: glossaryFp
        )

        if !forceRefresh,
           !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = LabelAiTaxonomyEngine.decodeCache(cachedJson, as: LabelAiBilingualGlossReport.self),
           (!cached.isHeuristic || !store.settings.ai.enabled) {
            guard !Task.isCancelled else { return }
            cached.fromCache = true
            aiBilingualGloss = cached
            return
        }

        guard !Task.isCancelled else { return }

        if isDemoActive {
            // Never write SQLite cache when isDemoActive.
            aiBilingualGloss = LabelAiTaxonomyEngine.demoBilingualGloss(
                labels: labels,
                targetLanguage: targetLang,
                glossaryEntries: glossaryEntries,
                localeCode: locale
            )
            return
        }

        if store.settings.ai.enabled {
            isRunningAiBilingual = true
            defer { isRunningAiBilingual = false }

            let payload = LabelAiTaxonomyEngine.buildBilingualGlossPayload(
                labels: labels,
                targetLanguage: targetLang,
                glossaryEntries: glossaryEntries
            )
            do {
                let res = try await store.client.aiTranslateText(
                    subject: payload.subject,
                    body: payload.body,
                    targetLanguage: targetLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                let report = LabelAiTaxonomyEngine.parseBilingualGlossResponse(
                    res.translatedBody,
                    labels: labels,
                    targetLanguage: targetLang,
                    glossaryEntries: glossaryEntries
                )
                aiBilingualGloss = report
                if let encoded = LabelAiTaxonomyEngine.encodeCache(report) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            } catch {
                guard !Task.isCancelled else { return }
                aiErrorMessage = error.localizedDescription
            }
        }

        let heuristic = LabelAiTaxonomyEngine.heuristicBilingualGloss(
            labels: labels,
            targetLanguage: targetLang,
            glossaryEntries: glossaryEntries,
            localeCode: locale
        )
        aiBilingualGloss = heuristic
        if !isDemoActive, let encoded = LabelAiTaxonomyEngine.encodeCache(heuristic) {
            try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
        }
    }

    // MARK: - Mutation & Navigation Actions

    func openMergeFromAiProposal(_ proposal: LabelAiSemanticMergeProposal) {
        let validIds = Set(store.labels.map(\.id))
        guard validIds.contains(proposal.targetLabelId) else { return }
        let sources = Set(proposal.sourceLabelIds.filter { $0 != proposal.targetLabelId && validIds.contains($0) })
        guard !sources.isEmpty else { return }
        mergeSheetState = MergeSheetContext(sourceIds: sources, targetId: proposal.targetLabelId)
    }

    func createSuggestedLabel(_ suggestion: LabelAiSuggestedNewLabel) {
        let trimmed = suggestion.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard MailLabel.isValidName(trimmed) else {
            store.labelManagerErrorMessage = LabelAiTaxonomyL10n.string("labels_ai.error.invalid_name", localeCode: locale)
            return
        }
        let exists = store.labels.contains {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(trimmed) == .orderedSame
        }
        guard !exists else { return }

        let draft = MailLabel(
            id: "",
            name: trimmed,
            color: suggestion.color,
            position: Int64(store.labels.count)
        )
        Task {
            if !isDemoActive || store.isConnected {
                if await store.upsertLabel(draft) != nil {
                    store.labelManagerStatusMessage = LabelAiTaxonomyL10n.formatted(
                        "labels_ai.toast.created_label",
                        localeCode: locale,
                        trimmed
                    )
                    scheduleAiTaxonomyAudit(forceRefresh: false)
                }
            } else {
                var offline = draft
                offline.id = "demo-ai-lbl-\(UUID().uuidString.prefix(8))"
                store.labels.append(offline)
                let msg = LabelAiTaxonomyL10n.formatted("labels_ai.toast.created_label", localeCode: locale, trimmed)
                store.labelManagerStatusMessage = msg
                store.showActionToast(msg)
                scheduleAiTaxonomyAudit(forceRefresh: false)
            }
        }
    }

    func applyStandardizedLabelName(labelId: String, newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard MailLabel.isValidName(trimmed) else {
            store.labelManagerErrorMessage = LabelAiTaxonomyL10n.string("labels_ai.error.invalid_name", localeCode: locale)
            return
        }
        guard let idx = store.labels.firstIndex(where: { $0.id == labelId }) else { return }
        var updated = store.labels[idx]
        guard updated.name.trimmingCharacters(in: .whitespacesAndNewlines) != trimmed else { return }
        updated.name = trimmed

        Task {
            if !isDemoActive || store.isConnected {
                if await store.upsertLabel(updated) != nil {
                    store.labelManagerStatusMessage = LabelAiTaxonomyL10n.formatted(
                        "labels_ai.toast.renamed_label",
                        localeCode: locale,
                        trimmed
                    )
                    scheduleAiBilingualGloss(forceRefresh: false)
                }
            } else {
                store.labels[idx] = updated
                let msg = LabelAiTaxonomyL10n.formatted("labels_ai.toast.renamed_label", localeCode: locale, trimmed)
                store.labelManagerStatusMessage = msg
                store.showActionToast(msg)
                scheduleAiBilingualGloss(forceRefresh: false)
            }
        }
    }

    func copyBilingualTaxonomyMarkdown() {
        let markdown = LabelAiTaxonomyEngine.exportBilingualTaxonomyMarkdown(
            labels: store.labels,
            audit: aiTaxonomyAudit,
            gloss: aiBilingualGloss,
            targetLanguage: aiTargetLanguage,
            localeCode: locale
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        let msg = LabelAiTaxonomyL10n.string("labels_ai.toast.copied_guide", localeCode: locale)
        store.labelManagerStatusMessage = msg
        store.showActionToast(msg)
    }

    func openAiSettings() {
        store.selectedSettingsTab = .ai
        openSettings()
    }
}
