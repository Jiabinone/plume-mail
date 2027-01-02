import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ComposeTableStudioSheetView {
    // MARK: - Header Controls, Drawer & Localizer Modal

    var isDemoActive: Bool {
        isDemoMode || store?.isDemoMode == true || store?.launchDemoMode == true || CommandLine.arguments.contains("--demo")
    }

    var isAiLive: Bool {
        store?.settings.ai.enabled == true
    }

    @ViewBuilder
    var aiHeaderControls: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if aiUndoSnapshot != nil {
                Button {
                    undoAiTableChange()
                } label: {
                    Label(aiL("table_ai.header.undo"), systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .help(aiL("table_ai.header.undo_help"))
            }

            let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showAiArchitectDrawer.toggle()
                }
                TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                    Text(aiL("table_ai.header.architect"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(showAiArchitectDrawer ? palette.accentAi : palette.inkPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(pillShape.fill(showAiArchitectDrawer ? palette.accentAiSoft : palette.surfaceSubtle))
                .overlay(
                    pillShape.strokeBorder(
                        showAiArchitectDrawer ? palette.accentAi.opacity(0.45) : palette.borderStrong.opacity(0.7),
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
            .focusEffectDisabled()
            .help(aiL("table_ai.header.architect_help"))

            Button {
                TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
                aiLocalizationError = nil
                showAiLocalizerSheet = true
            } label: {
                Label(aiL("table_ai.header.localize"), systemImage: "globe")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(document.isEmpty)
            .help(aiL("table_ai.header.localize_help"))
        }
    }

    var aiArchitectDrawerPane: some View {
        let hasDraftContext: Bool = {
            guard let store else { return false }
            let subj = store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            let body = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)
            return !subj.isEmpty || !body.isEmpty
        }()

        return ComposeTableAiArchitectDrawerView(
            store: store,
            mode: $aiArchitectMode,
            promptText: $aiPromptText,
            targetLanguage: $aiTargetLanguage,
            includeBilingualTakeaway: $aiIncludeBilingualTakeaway,
            selectedPreset: $aiSelectedPreset,
            synthesisResult: aiSynthesisResult,
            isRunning: isRunningAiSynthesis,
            errorMessage: aiSynthesisError,
            isDemoActive: isDemoActive,
            localeCode: localeCode,
            hasComposeDraftContext: hasDraftContext,
            onSynthesize: { fromDraft in triggerTableSynthesis(fromComposeDraft: fromDraft) },
            onCancelRunning: { cancelTableSynthesis() },
            onApplyToGrid: { res in applySynthesisResult(res, appendOnly: false) },
            onAppendRows: { res in applySynthesisResult(res, appendOnly: true) },
            onOpenLocalizerForResult: { res in
                applySynthesisResult(res, appendOnly: false)
                showAiLocalizerSheet = true
            },
            onDismissForSettings: {
                store?.selectedSettingsTab = .ai
                dismiss()
            }
        )
    }

    var aiLocalizerSheetContent: some View {
        ComposeTableAiLocalizerSheetView(
            sourceDocument: document,
            targetLanguage: $aiLocalizerTargetLanguage,
            layout: $aiLocalizerLayout,
            initialTakeaway: aiActiveTakeaway,
            totalsLabel: totalsLabel,
            localeCode: localeCode,
            isDemoActive: isDemoActive,
            isAiLive: isAiLive,
            glossaryEntries: TranslationGlossaryStore.shared.enabledEntries,
            result: aiLocalizationResult,
            isRunning: isRunningAiLocalization,
            errorMessage: aiLocalizationError,
            onRunLocalize: { target, layout, takeaway in
                triggerTableLocalization(targetLanguage: target, layout: layout, takeaway: takeaway)
            },
            onCancelRunning: { cancelTableLocalization() },
            onApplyToGrid: { localizedDoc, takeaway in
                aiUndoSnapshot = ComposeTableUndoSnapshot(
                    document: document,
                    takeaway: aiActiveTakeaway,
                    bilingualTakeaway: aiActiveBilingualTakeaway
                )
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    document = localizedDoc.normalized()
                    aiActiveTakeaway = takeaway.trimmingCharacters(in: .whitespacesAndNewlines)
                    aiActiveBilingualTakeaway = nil
                }
            },
            onInsertIntoCompose: { markdown in
                onInsertMarkdown(markdown)
                dismiss()
            },
            onOpenAiSettings: {
                store?.selectedSettingsTab = .ai
                dismiss()
            }
        )
    }

    @ViewBuilder
    var aiTakeawayActiveBanner: some View {
        let trimmed = aiActiveTakeaway.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "text.quote")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(aiL("table_ai.takeaway.banner_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
                Text(trimmed)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                PlumeIconButton(
                    systemImage: "xmark",
                    size: 18,
                    iconSize: 9,
                    helpText: aiL("table_ai.takeaway.clear_help")
                ) {
                    aiActiveTakeaway = ""
                    aiActiveBilingualTakeaway = nil
                }
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, 5)
            .background(palette.accentAiSoft.opacity(0.45))
        }
    }

    // MARK: - Synthesis Orchestration

    func triggerTableSynthesis(fromComposeDraft: Bool) {
        aiSynthesisTask?.cancel()
        aiSynthesisTask = Task {
            await runTableSynthesis(fromComposeDraft: fromComposeDraft)
        }
    }

    func cancelTableSynthesis() {
        aiSynthesisTask?.cancel()
        aiSynthesisTask = nil
        isRunningAiSynthesis = false
    }

    func runTableSynthesis(fromComposeDraft: Bool) async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint

        let effectivePrompt: String
        if fromComposeDraft, let store {
            let subj = store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            let body = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)
            let parts = [
                subj.isEmpty ? nil : "Subject: \(subj)",
                body.isEmpty ? nil : "Email Draft:\n\(String(body.prefix(1200)))",
            ].compactMap { $0 }
            effectivePrompt = parts.joined(separator: "\n")
        } else {
            effectivePrompt = aiPromptText.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if effectivePrompt.isEmpty && !isDemoActive {
            aiSynthesisError = aiL("table_ai.error.empty_prompt")
            return
        }

        aiSynthesisError = nil
        isRunningAiSynthesis = true
        defer { isRunningAiSynthesis = false }

        let existingDoc = aiArchitectMode == .refine ? document : nil
        let cacheKey = ComposeTableAiEngine.synthesisCacheKey(
            prompt: effectivePrompt,
            existingDocument: existingDoc,
            targetLanguage: aiTargetLanguage,
            mode: aiArchitectMode,
            includeBilingualTakeaway: aiIncludeBilingualTakeaway,
            glossaryFingerprint: glossaryFp
        )

        if !isDemoActive,
           let client = store?.client,
           let cachedJson = try? await client.getTranslationCache(key: cacheKey),
           var cached = ComposeTableAiEngine.decodeEnvelope(from: cachedJson, as: ComposeTableAiSynthesisResult.self),
           !(isAiLive && cached.isDemo) {
            cached.fromCache = true
            aiSynthesisResult = cached
            return
        }

        if isDemoActive && !isAiLive {
            aiSynthesisResult = ComposeTableAiEngine.demoSynthesize(
                preset: aiSelectedPreset,
                promptText: effectivePrompt,
                targetLanguage: aiTargetLanguage,
                includeBilingualTakeaway: aiIncludeBilingualTakeaway,
                localeCode: localeCode
            )
            return
        }

        if !isAiLive {
            aiSynthesisResult = ComposeTableAiEngine.heuristicSynthesize(
                from: effectivePrompt,
                existingDocument: existingDoc,
                targetLanguage: aiTargetLanguage,
                localeCode: localeCode
            )
            return
        }

        guard let client = store?.client else {
            aiSynthesisResult = ComposeTableAiEngine.heuristicSynthesize(
                from: effectivePrompt,
                existingDocument: existingDoc,
                targetLanguage: aiTargetLanguage,
                localeCode: localeCode
            )
            return
        }

        let secondLang: TranslationTargetLanguage = (aiTargetLanguage == .en) ? .zhHans : .en
        let prompt = ComposeTableAiEngine.buildSynthesisPrompt(
            promptText: effectivePrompt,
            existingDocument: existingDoc,
            mode: aiArchitectMode,
            targetLanguage: aiTargetLanguage,
            includeBilingualTakeaway: aiIncludeBilingualTakeaway,
            bilingualSecondLanguage: secondLang,
            glossaryEntries: glossaryEntries,
            uiLocaleCode: localeCode
        )

        do {
            let rawText: String
            if let anchorId = store?.selectedMessageId ?? store?.messages.first?.id {
                let reply = try await client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: aiTargetLanguage.aiLanguageCode
                )
                rawText = reply.body
            } else {
                let heuristic = ComposeTableAiEngine.heuristicSynthesize(
                    from: effectivePrompt,
                    existingDocument: existingDoc,
                    targetLanguage: aiTargetLanguage,
                    localeCode: localeCode
                )
                let scaffoldMd = ComposeTableStudioEngine.renderMarkdown(heuristic.document, totalsLabel: totalsLabel)
                let translated = try await client.aiTranslateText(
                    subject: heuristic.executiveTakeaway,
                    body: scaffoldMd,
                    targetLanguage: aiTargetLanguage.aiLanguageCode
                )
                rawText = translated.translatedBody
            }

            guard !Task.isCancelled else { return }
            let result = ComposeTableAiEngine.parseSynthesisResponse(
                raw: rawText,
                targetLanguage: aiTargetLanguage,
                fallbackPrompt: effectivePrompt,
                existingDocument: existingDoc,
                sourceMode: "live",
                localeCode: localeCode
            )
            aiSynthesisResult = result
            if !isDemoActive, let encoded = ComposeTableAiEngine.encodeEnvelope(result) {
                try? await client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                aiSynthesisResult = ComposeTableAiEngine.demoSynthesize(
                    preset: aiSelectedPreset,
                    promptText: effectivePrompt,
                    targetLanguage: aiTargetLanguage,
                    includeBilingualTakeaway: aiIncludeBilingualTakeaway,
                    localeCode: localeCode
                )
            } else {
                aiSynthesisError = ComposeTableAiL10n.format(
                    "table_ai.error.request_fmt",
                    localeCode: localeCode,
                    error.localizedDescription
                )
            }
        }
    }

    // MARK: - Localization Orchestration

    func triggerTableLocalization(
        targetLanguage: TranslationTargetLanguage,
        layout: ComposeTableLocalizationLayout,
        takeaway: String
    ) {
        aiLocalizationTask?.cancel()
        aiLocalizationTask = Task {
            await runTableLocalization(targetLanguage: targetLanguage, layout: layout, takeaway: takeaway)
        }
    }

    func cancelTableLocalization() {
        aiLocalizationTask?.cancel()
        aiLocalizationTask = nil
        isRunningAiLocalization = false
    }

    func runTableLocalization(
        targetLanguage: TranslationTargetLanguage,
        layout: ComposeTableLocalizationLayout,
        takeaway: String
    ) async {
        guard !document.isEmpty else {
            aiLocalizationError = aiL("table_ai.error.empty_table")
            return
        }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint

        aiLocalizationError = nil
        isRunningAiLocalization = true
        defer { isRunningAiLocalization = false }

        let cacheKey = ComposeTableAiEngine.localizationCacheKey(
            document: document,
            takeaway: takeaway,
            targetLanguage: targetLanguage,
            layout: layout,
            glossaryFingerprint: glossaryFp
        )

        if !isDemoActive,
           let client = store?.client,
           let cachedJson = try? await client.getTranslationCache(key: cacheKey),
           var cached = ComposeTableAiEngine.decodeEnvelope(from: cachedJson, as: ComposeTableAiLocalizationResult.self),
           !(isAiLive && cached.isDemo) {
            cached.fromCache = true
            aiLocalizationResult = cached
            return
        }

        if isDemoActive && !isAiLive {
            aiLocalizationResult = ComposeTableAiEngine.demoLocalize(
                document: document,
                targetLanguage: targetLanguage,
                layout: layout,
                takeaway: takeaway,
                localeCode: localeCode
            )
            return
        }

        if !isAiLive {
            aiLocalizationResult = ComposeTableAiEngine.heuristicLocalize(
                document: document,
                targetLanguage: targetLanguage,
                layout: layout,
                takeaway: takeaway,
                glossaryEntries: glossaryEntries,
                localeCode: localeCode
            )
            return
        }

        guard let client = store?.client else {
            aiLocalizationResult = ComposeTableAiEngine.heuristicLocalize(
                document: document,
                targetLanguage: targetLanguage,
                layout: layout,
                takeaway: takeaway,
                glossaryEntries: glossaryEntries,
                localeCode: localeCode
            )
            return
        }

        let (prompt, mapping, segPayloadBody) = ComposeTableAiEngine.buildLocalizationPrompt(
            document: document,
            takeaway: takeaway,
            targetLanguage: targetLanguage,
            layout: layout,
            glossaryEntries: glossaryEntries,
            uiLocaleCode: localeCode
        )

        if mapping.segmentTexts.isEmpty {
            aiLocalizationResult = ComposeTableAiEngine.applyLocalization(
                mapping: mapping,
                translatedSegments: [:],
                targetLanguage: targetLanguage,
                layout: layout,
                sourceTakeaway: takeaway,
                sourceMode: "live"
            )
            return
        }

        do {
            let rawTranslated: String
            if let anchorId = store?.selectedMessageId ?? store?.messages.first?.id {
                let reply = try await client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: targetLanguage.aiLanguageCode
                )
                rawTranslated = reply.body
            } else {
                let tr = try await client.aiTranslateText(
                    subject: "",
                    body: segPayloadBody,
                    targetLanguage: targetLanguage.aiLanguageCode
                )
                rawTranslated = tr.translatedBody
            }

            guard !Task.isCancelled else { return }
            let segments = ComposeTableAiEngine.parseSegMarkers(
                raw: rawTranslated,
                expectedCount: mapping.segmentTexts.count
            )

            var result = ComposeTableAiEngine.applyLocalization(
                mapping: mapping,
                translatedSegments: segments,
                targetLanguage: targetLanguage,
                layout: layout,
                sourceTakeaway: takeaway,
                sourceMode: "live"
            )

            // Optional native back-verification of takeaway when non-empty
            if !result.localizedTakeaway.isEmpty {
                let uiLang = TranslationTargetLanguage.from(code: localeCode)
                if uiLang != targetLanguage,
                   let back = try? await client.aiTranslateText(
                       subject: "",
                       body: result.localizedTakeaway,
                       targetLanguage: uiLang.aiLanguageCode
                   ) {
                    let backText = back.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !backText.isEmpty {
                        result.backTranslatedTakeaway = backText
                    }
                }
            }

            guard !Task.isCancelled else { return }
            aiLocalizationResult = result
            if !isDemoActive, let encoded = ComposeTableAiEngine.encodeEnvelope(result) {
                try? await client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                aiLocalizationResult = ComposeTableAiEngine.demoLocalize(
                    document: document,
                    targetLanguage: targetLanguage,
                    layout: layout,
                    takeaway: takeaway,
                    localeCode: localeCode
                )
            } else {
                aiLocalizationError = ComposeTableAiL10n.format(
                    "table_ai.error.request_fmt",
                    localeCode: localeCode,
                    error.localizedDescription
                )
            }
        }
    }

    // MARK: - Grid Mutation & Undo

    func applySynthesisResult(_ res: ComposeTableAiSynthesisResult, appendOnly: Bool) {
        aiUndoSnapshot = ComposeTableUndoSnapshot(
            document: document,
            takeaway: aiActiveTakeaway,
            bilingualTakeaway: aiActiveBilingualTakeaway
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if appendOnly {
                document = ComposeTableAiEngine.appendSynthesizedRows(from: res.document, into: document)
            } else {
                document = res.document.normalized()
            }
            if !res.executiveTakeaway.isEmpty {
                aiActiveTakeaway = res.executiveTakeaway
                aiActiveBilingualTakeaway = res.bilingualTakeaway
            }
        }
        aiLocalizationResult = nil
    }

    func undoAiTableChange() {
        guard let snap = aiUndoSnapshot else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            document = snap.document
            aiActiveTakeaway = snap.takeaway
            aiActiveBilingualTakeaway = snap.bilingualTakeaway
            aiUndoSnapshot = nil
            aiLocalizationResult = nil
        }
    }

    private func aiL(_ key: String) -> String {
        ComposeTableAiL10n.string(key, localeCode: localeCode)
    }
}
