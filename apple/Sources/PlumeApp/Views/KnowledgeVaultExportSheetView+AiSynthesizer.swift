import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import PlumeReaderUI
import SwiftUI

/// AI Bilingual Wiki Synthesizer & Frontmatter Architect orchestration for `KnowledgeVaultExportSheetView`:
/// header & toolbar controls, SQLite KV cache lookup/save, live Responses API synthesis with PII-safe digests,
/// cancellable batch execution, `--demo` offline fixtures, and `effectiveVaultPlan` derivation.
extension KnowledgeVaultExportSheetView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || usingDemoDataset || CommandLine.arguments.contains("--demo")
    }

    /// Effective vault plan with any active AI enrichments merged into notes and `index.md`.
    var effectiveVaultPlan: KnowledgeVaultPlan {
        KnowledgeVaultAiEngine.effectivePlan(
            base: plan,
            enrichmentsByPath: enrichmentsByPath,
            options: options,
            includeFrontmatterTags: aiIncludeFrontmatterTags,
            localeCode: localeCode
        )
    }

    /// Raw (un-enriched) note currently selected in the preview picker, used as the baseline for synthesis & diffing.
    var selectedRawNote: KnowledgeVaultNote? {
        if let selectedFilePath,
           let matched = plan.allFiles.first(where: { $0.relativePath == selectedFilePath })
        {
            return matched
        }
        return plan.allFiles.first
    }

    /// Active preview plan respecting the `Raw | AI Enriched` toggle.
    var displayedPreviewPlan: KnowledgeVaultPlan {
        aiPreviewMode == .aiEnriched ? effectiveVaultPlan : plan
    }

    var currentSelectedEnrichment: KnowledgeVaultAiEnrichment? {
        guard let raw = selectedRawNote else { return nil }
        return enrichmentsByPath[raw.relativePath]
    }

    var activeEnrichedCount: Int {
        plan.allFiles.filter { enrichmentsByPath[$0.relativePath] != nil }.count
    }

    // MARK: - Header & Toolbar Views

    var aiHeaderToggleButton: some View {
        let count = activeEnrichedCount
        let labelKey = count > 0 ? "vault_ai.trigger.count" : "vault_ai.trigger.title"
        let labelText = count > 0
            ? String(format: KnowledgeVaultAiL10n.string(labelKey, localeCode: localeCode), locale: Locale(identifier: localeCode), Int64(count))
            : KnowledgeVaultAiL10n.string(labelKey, localeCode: localeCode)

        return Button {
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                showAiDrawer.toggle()
            }
        } label: {
            HStack(spacing: 5) {
                if aiBatchProgress.isRunning || aiIsRunningSingle {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.72)
                        .frame(width: 11, height: 11)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(showAiDrawer ? palette.inkOnAccent : palette.accentAi)
                }
                Text(labelText)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(showAiDrawer ? palette.inkOnAccent : palette.inkPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(showAiDrawer ? palette.accentAi : palette.accentAiSoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentAi.opacity(showAiDrawer ? 0 : 0.34), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(plan.isEmpty)
        .help(KnowledgeVaultAiL10n.string("vault_ai.trigger.help", localeCode: localeCode))
    }

    @ViewBuilder
    var aiPreviewTogglePill: some View {
        if currentSelectedEnrichment != nil {
            HStack(spacing: 2) {
                ForEach(KnowledgeVaultAiPreviewMode.allCases) { mode in
                    let active = aiPreviewMode == mode
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            aiPreviewMode = mode
                        }
                    } label: {
                        Text(mode.localizedTitle(localeCode: localeCode))
                            .font(.system(size: 10.5, weight: active ? .semibold : .regular))
                            .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .fill(active ? palette.surfaceCardElevated : Color.clear)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .strokeBorder(active ? palette.borderSubtle : Color.clear, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        }
    }

    var aiDrawerSlot: some View {
        KnowledgeVaultAiSynthesizerDrawerView(
            selectedNote: selectedRawNote,
            currentEnrichment: currentSelectedEnrichment,
            totalFileCount: min(plan.allFiles.count, KnowledgeVaultAiEngine.maxBatchNotes),
            enrichedCount: activeEnrichedCount,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            isRedactingPii: options.redactSensitiveData,
            isRunningSingle: aiIsRunningSingle,
            batchProgress: aiBatchProgress,
            errorMessage: aiErrorMessage,
            localeCode: localeCode,
            style: $aiStyle,
            targetLanguage: $aiTargetLanguage,
            includeFrontmatterTags: $aiIncludeFrontmatterTags,
            onEnrichSelected: { triggerEnrichSelectedNote() },
            onEnrichAll: { triggerEnrichAllNotes() },
            onCancelBatch: { cancelBatchSynthesis() },
            onClearSelected: { clearSelectedEnrichment() },
            onOpenInspector: {
                if currentSelectedEnrichment != nil {
                    showAiPreviewSheet = true
                }
            },
            onOpenAiSettings: { openAiSettingsFromVault() },
            onClose: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiDrawer = false
                }
            }
        )
    }

    @ViewBuilder
    var aiPreviewSheetSlot: some View {
        if let rawNote = selectedRawNote,
           let enrichment = enrichmentsByPath[rawNote.relativePath]
        {
            KnowledgeVaultAiPreviewSheetView(
                rawNote: rawNote,
                enrichment: enrichment,
                options: options,
                includeFrontmatterTags: aiIncludeFrontmatterTags,
                localeCode: localeCode,
                onApply: { updated in
                    enrichmentsByPath[rawNote.relativePath] = updated
                    aiPreviewMode = .aiEnriched
                    lastWriteResult = nil
                    if let encoded = KnowledgeVaultAiEngine.encodeCache(updated) {
                        let key = KnowledgeVaultAiEngine.cacheKey(
                            for: rawNote,
                            targetLanguage: updated.targetLanguage,
                            style: updated.style,
                            redactSensitiveData: options.redactSensitiveData
                        )
                        Task {
                            try? await store.client.setTranslationCache(key: key, contentJson: encoded)
                        }
                    }
                },
                onClear: {
                    enrichmentsByPath.removeValue(forKey: rawNote.relativePath)
                    lastWriteResult = nil
                }
            )
        }
    }

    // MARK: - Synthesis Orchestration

    func triggerEnrichSelectedNote() {
        guard let rawNote = selectedRawNote else { return }
        aiSingleTask?.cancel()
        aiErrorMessage = nil
        aiSingleTask = Task { @MainActor in
            aiIsRunningSingle = true
            defer { aiIsRunningSingle = false }
            let effectiveStyle: KnowledgeVaultAiStyle = rawNote.relativePath == "index.md" ? .mocCrossSynthesis : aiStyle
            do {
                let enrichment = try await synthesizeSingleNote(
                    rawNote,
                    targetLanguage: aiTargetLanguage,
                    style: effectiveStyle
                )
                guard !Task.isCancelled else { return }
                enrichmentsByPath[rawNote.relativePath] = enrichment
                aiPreviewMode = .aiEnriched
                lastWriteResult = nil
            } catch {
                guard !Task.isCancelled else { return }
                aiErrorMessage = error.localizedDescription
            }
        }
    }

    func triggerEnrichAllNotes() {
        guard !plan.allFiles.isEmpty else { return }
        aiBatchTask?.cancel()
        aiErrorMessage = nil

        // Synthesize regular notes first, then `index.md` MOC last.
        let orderedTargets = Array((plan.notes + (plan.indexNote.map { [$0] } ?? [])).prefix(KnowledgeVaultAiEngine.maxBatchNotes))
        guard !orderedTargets.isEmpty else { return }

        aiBatchTask = Task { @MainActor in
            aiBatchProgress = KnowledgeVaultAiBatchProgress(
                completed: 0,
                total: orderedTargets.count,
                currentTitle: orderedTargets[0].title,
                isRunning: true
            )
            defer {
                aiBatchProgress = .idle
            }

            for (idx, note) in orderedTargets.enumerated() {
                if Task.isCancelled { break }
                aiBatchProgress = KnowledgeVaultAiBatchProgress(
                    completed: idx,
                    total: orderedTargets.count,
                    currentTitle: note.title,
                    isRunning: true
                )
                let noteStyle: KnowledgeVaultAiStyle = note.relativePath == "index.md" ? .mocCrossSynthesis : aiStyle
                do {
                    let enrichment = try await synthesizeSingleNote(
                        note,
                        targetLanguage: aiTargetLanguage,
                        style: noteStyle
                    )
                    if Task.isCancelled { break }
                    enrichmentsByPath[note.relativePath] = enrichment
                    aiPreviewMode = .aiEnriched
                    lastWriteResult = nil
                } catch {
                    if Task.isCancelled { break }
                    aiErrorMessage = error.localizedDescription
                    break
                }
            }
        }
    }

    func cancelBatchSynthesis() {
        aiBatchTask?.cancel()
        aiBatchTask = nil
        aiBatchProgress = .idle
    }

    func clearSelectedEnrichment() {
        guard let raw = selectedRawNote else { return }
        enrichmentsByPath.removeValue(forKey: raw.relativePath)
        lastWriteResult = nil
    }

    func cancelAiTasks() {
        aiSingleTask?.cancel()
        aiSingleTask = nil
        aiBatchTask?.cancel()
        aiBatchTask = nil
        aiBatchProgress = .idle
        aiIsRunningSingle = false
    }

    func openAiSettingsFromVault() {
        dismiss()
        store.selectedSettingsTab = .ai
        openSettings()
    }

    @MainActor
    private func synthesizeSingleNote(
        _ note: KnowledgeVaultNote,
        targetLanguage: TranslationTargetLanguage,
        style: KnowledgeVaultAiStyle
    ) async throws -> KnowledgeVaultAiEnrichment {
        // 1. Offline / AI-disabled path
        if !store.settings.ai.enabled {
            return isDemoActive
                ? KnowledgeVaultAiEngine.demoEnrich(
                    note: note,
                    plan: plan,
                    targetLanguage: targetLanguage,
                    style: style,
                    localeCode: localeCode
                )
                : KnowledgeVaultAiEngine.heuristicEnrich(
                    note: note,
                    plan: plan,
                    targetLanguage: targetLanguage,
                    style: style,
                    localeCode: localeCode
                )
        }

        // 2. SQLite KV cache lookup
        let cacheKey = KnowledgeVaultAiEngine.cacheKey(
            for: note,
            targetLanguage: targetLanguage,
            style: style,
            redactSensitiveData: options.redactSensitiveData
        )
        if let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = KnowledgeVaultAiEngine.decodeCache(cachedJson, skipFallbackEntries: !isDemoActive)
        {
            return cached
        }

        // 3. Offline demo daemon fallback when AI is enabled in demo preset without live connection
        if (store.isDemoMode || store.launchDemoMode) && !store.isConnected {
            return KnowledgeVaultAiEngine.demoEnrich(
                note: note,
                plan: plan,
                targetLanguage: targetLanguage,
                style: style,
                localeCode: localeCode
            )
        }

        // 4. Live Responses API synthesis (strictly fed with the compiled, optionally PII-redacted `KnowledgeVaultNote`)
        let prompt = KnowledgeVaultAiEngine.buildNoteSynthesisPrompt(
            note: note,
            plan: plan,
            targetLanguage: targetLanguage,
            style: style
        )

        let enrichment: KnowledgeVaultAiEnrichment
        if let anchorId = resolveAnchorMessageId(for: note) {
            let reply = try await store.client.aiDraftReply(
                messageId: anchorId,
                instruction: prompt,
                outputLanguage: targetLanguage.aiLanguageCode
            )
            try Task.checkCancellation()
            enrichment = KnowledgeVaultAiEngine.parseSynthesisResponse(
                reply.body,
                sourceNote: note,
                targetLanguage: targetLanguage,
                style: style
            ) ?? KnowledgeVaultAiEngine.heuristicEnrich(
                note: note,
                plan: plan,
                targetLanguage: targetLanguage,
                style: style,
                localeCode: localeCode
            )
        } else {
            let digest = KnowledgeVaultAiEngine.buildCompactNoteDigest(note: note)
            let translated = try await store.client.aiTranslateText(
                subject: note.title,
                body: digest,
                targetLanguage: targetLanguage.aiLanguageCode
            )
            try Task.checkCancellation()
            var base = KnowledgeVaultAiEngine.heuristicEnrich(
                note: note,
                plan: plan,
                targetLanguage: targetLanguage,
                style: style,
                localeCode: localeCode
            )
            let cleanTranslated = translated.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanTranslated.isEmpty {
                base.bilingualTitle = translated.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? base.bilingualTitle
                    : translated.translatedSubject
                base.executiveSummary = String(cleanTranslated.prefix(320))
                base.bilingualSummary = String(cleanTranslated.prefix(1200))
                base.isHeuristicFallback = false
                base.factGuard = KnowledgeVaultAiEngine.verifyFactPreservation(sourceNote: note, enrichment: base)
            }
            enrichment = base
        }

        // 5. Persist non-fallback results in SQLite KV cache
        if !enrichment.isHeuristicFallback,
           let encoded = KnowledgeVaultAiEngine.encodeCache(enrichment)
        {
            try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
        }

        return enrichment
    }

    private func resolveAnchorMessageId(for note: KnowledgeVaultNote) -> String? {
        let liveIds = Set(store.messages.map(\.id))
        if let matched = note.messageIds.first(where: { liveIds.contains($0) }) {
            return matched
        }
        if let selected = store.selectedMessageId, liveIds.contains(selected) {
            return selected
        }
        return store.messages.first?.id
    }
}
