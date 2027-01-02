import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

extension NestedEmlViewerSheetView {
    // MARK: - Header Toggle & Drawer Mount

    var aiDecoderToggleButton: some View {
        Button { toggleAiDrawer() } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                Text(aiL("nested_eml_ai.header.toggle"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(showAiDrawer ? palette.inkOnAccent : palette.accentAi)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(showAiDrawer ? palette.accentAi : palette.accentAiSoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.38 : 0.24), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .disabled(currentInspection == nil)
        .opacity(currentInspection == nil ? 0.55 : 1)
        .help(aiL("nested_eml_ai.header.toggle_help"))
    }

    func aiDecoderDrawerPane(_ inspection: NestedEmlInspection) -> some View {
        NestedEmlAiDecoderDrawerView(
            store: store,
            inspection: inspection,
            activeTab: $aiDrawerTab,
            bilingualMode: $aiBilingualMode,
            targetLanguage: $aiTargetLanguage,
            brief: aiBrief,
            briefFromCache: aiBriefFromCache,
            translation: aiTranslation,
            translationFromCache: aiTranslationFromCache,
            isRunningBrief: isRunningAiBrief,
            isRunningTranslation: isRunningAiTranslation && (aiTranslation == nil || aiTranslation?.paragraphs.isEmpty == true),
            errorMessage: aiErrorMessage,
            selectedFactIds: $selectedFactIds,
            onRefresh: {
                if aiDrawerTab == .brief {
                    runAiForensicBrief(forceRefresh: true)
                } else {
                    runAiBilingualTranslation(forceRefresh: true)
                }
            },
            onRunBrief: { runAiForensicBrief(forceRefresh: false) },
            onRunTranslation: { runAiBilingualTranslation(forceRefresh: false) },
            onCopyMarkdown: { copyAiBilingualMarkdown() },
            onOpenEscalation: { openAiEscalationSheet() },
            onClose: {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showAiDrawer = false
                }
            },
            onOpenAiSettings: {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
        )
        .transition(PlumeMotion.revealTransition(edge: .trailing, reduceMotion: reduceMotion))
    }

    @ViewBuilder
    var aiEscalationSheetContent: some View {
        if let inspection = currentInspection {
            NestedEmlAiEscalationSheetView(
                store: store,
                item: item,
                inspection: inspection,
                brief: aiBrief,
                preselectedFactIds: selectedFactIds
            )
        }
    }

    func handleAiTargetLanguageChange() {
        guard showAiDrawer, currentInspection != nil else { return }
        aiBrief = nil
        aiTranslation = nil
        if aiDrawerTab == .brief {
            runAiForensicBrief(forceRefresh: false)
        } else {
            runAiBilingualTranslation(forceRefresh: false)
        }
    }

    func handleAiDrawerTabChange(_ newTab: NestedEmlAiDrawerTab) {
        guard showAiDrawer, currentInspection != nil else { return }
        if newTab == .brief, aiBrief == nil, !isRunningAiBrief {
            runAiForensicBrief(forceRefresh: false)
        } else if newTab == .bilingual, aiTranslation == nil, !isRunningAiTranslation {
            runAiBilingualTranslation(forceRefresh: false)
        }
    }

    // MARK: - Drawer Lifecycle & Reset

    func toggleAiDrawer() {
        let next = !showAiDrawer
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            showAiDrawer = next
        }
        guard next, currentInspection != nil else { return }
        if aiDrawerTab == .brief, aiBrief == nil, !isRunningAiBrief {
            runAiForensicBrief(forceRefresh: false)
        } else if aiDrawerTab == .bilingual, aiTranslation == nil, !isRunningAiTranslation {
            runAiBilingualTranslation(forceRefresh: false)
        }
    }

    func cancelAiTasks() {
        aiBriefTask?.cancel()
        aiBriefTask = nil
        aiTranslationTask?.cancel()
        aiTranslationTask = nil
        isRunningAiBrief = false
        isRunningAiTranslation = false
    }

    func resetAiStateForFrameChange(rerunIfDrawerOpen: Bool = false) {
        cancelAiTasks()
        aiBrief = nil
        aiBriefFromCache = false
        aiTranslation = nil
        aiTranslationFromCache = false
        aiErrorMessage = nil
        selectedFactIds = []
        showAiEscalationSheet = false

        guard rerunIfDrawerOpen, showAiDrawer, currentInspection != nil else { return }
        if aiDrawerTab == .brief {
            runAiForensicBrief(forceRefresh: false)
        } else {
            runAiBilingualTranslation(forceRefresh: false)
        }
    }

    // MARK: - Forensic Brief Orchestration

    func runAiForensicBrief(forceRefresh: Bool) {
        guard let inspection = currentInspection else { return }
        aiBriefTask?.cancel()
        aiErrorMessage = nil

        let lang = aiTargetLanguage
        let isDemo = isDemoActive
        let isAiLive = store.settings.ai.enabled
        let cacheKey = NestedEmlAiEngine.briefCacheKey(for: inspection, targetLanguage: lang)

        isRunningAiBrief = true
        aiBriefTask = Task { @MainActor in
            defer {
                if !Task.isCancelled {
                    isRunningAiBrief = false
                }
            }

            if !isDemo && !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = NestedEmlAiEngine.decodeBrief(cachedJson),
               !(cached.isHeuristicFallback && isAiLive) {
                guard !Task.isCancelled else { return }
                applyResolvedBrief(cached, fromCache: true)
                return
            }

            if isDemo {
                let demo = NestedEmlAiEngine.demoForensicBrief(
                    inspection: inspection,
                    targetLanguage: lang
                )
                guard !Task.isCancelled else { return }
                applyResolvedBrief(demo, fromCache: false)
                return
            }

            if !isAiLive {
                let local = NestedEmlAiEngine.buildHeuristicBrief(
                    inspection: inspection,
                    targetLanguage: lang
                )
                guard !Task.isCancelled else { return }
                applyResolvedBrief(local, fromCache: false)
                return
            }

            do {
                let prompt = NestedEmlAiEngine.buildForensicPrompt(
                    inspection: inspection,
                    targetLanguage: lang
                )
                let anchorId = !item.messageId.isEmpty
                    ? item.messageId
                    : (store.messages.first?.id ?? "")

                var resolved: NestedEmlAiForensicBrief
                if !anchorId.isEmpty {
                    let result = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: lang.aiLanguageCode
                    )
                    guard !Task.isCancelled else { return }
                    resolved = NestedEmlAiEngine.parseForensicBrief(
                        raw: result.body,
                        inspection: inspection,
                        targetLanguage: lang
                    )
                } else {
                    resolved = NestedEmlAiEngine.buildHeuristicBrief(
                        inspection: inspection,
                        targetLanguage: lang
                    )
                }

                guard !Task.isCancelled else { return }
                applyResolvedBrief(resolved, fromCache: false)

                if !resolved.isHeuristicFallback,
                   let encoded = NestedEmlAiEngine.encodeBrief(resolved) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                aiErrorMessage = aiLf("nested_eml_ai.error.generic", error.localizedDescription)
            }
        }
    }

    private func applyResolvedBrief(_ brief: NestedEmlAiForensicBrief, fromCache: Bool) {
        aiBrief = brief
        aiBriefFromCache = fromCache
        if selectedFactIds.isEmpty {
            selectedFactIds = Set(brief.facts.prefix(4).map(\.id))
        }
    }

    // MARK: - Bilingual Paragraph Translation Orchestration

    func runAiBilingualTranslation(forceRefresh: Bool) {
        guard let inspection = currentInspection else { return }
        aiTranslationTask?.cancel()
        aiErrorMessage = nil

        let lang = aiTargetLanguage
        let isDemo = isDemoActive
        let isAiLive = store.settings.ai.enabled
        let locale = localeCode

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemo, localeCode: locale)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let cacheKey = NestedEmlAiEngine.translationCacheKey(
            for: inspection,
            targetLanguage: lang,
            glossaryFingerprint: glossaryFp
        )

        let chunks = NestedEmlAiEngine.splitParagraphChunks(from: inspection)
        guard !chunks.isEmpty else {
            aiErrorMessage = aiL("nested_eml_ai.error.empty_body")
            return
        }

        isRunningAiTranslation = true
        aiTranslationTask = Task { @MainActor in
            defer {
                if !Task.isCancelled {
                    isRunningAiTranslation = false
                }
            }

            if !isDemo && !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = NestedEmlAiEngine.decodeTranslation(cachedJson) {
                guard !Task.isCancelled else { return }
                aiTranslation = cached
                aiTranslationFromCache = true
                return
            }

            if isDemo {
                let demoTr = NestedEmlAiEngine.demoBilingualTranslation(
                    inspection: inspection,
                    targetLanguage: lang,
                    glossaryEntries: glossaryEntries
                )
                guard !Task.isCancelled else { return }
                aiTranslation = demoTr
                aiTranslationFromCache = false
                return
            }

            if !isAiLive {
                aiTranslation = nil
                aiTranslationFromCache = false
                return
            }

            aiTranslation = nil
            aiTranslationFromCache = false

            let subjectSource = inspection.message.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            var resolvedTranslatedSubject = subjectSource
            var accumulatedParagraphs: [NestedEmlBilingualParagraph] = []

            do {
                for (chunkIdx, chunkParagraphs) in chunks.enumerated() {
                    guard !Task.isCancelled else { return }
                    let segmentedBody = NestedEmlAiEngine.encodeSegmentedBody(
                        paragraphs: chunkParagraphs,
                        glossaryEntries: glossaryEntries
                    )
                    let rpcResult = try await store.client.aiTranslateText(
                        subject: chunkIdx == 0 ? subjectSource : "",
                        body: segmentedBody,
                        targetLanguage: lang.aiLanguageCode
                    )
                    guard !Task.isCancelled else { return }

                    if chunkIdx == 0 {
                        let translatedSubj = rpcResult.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !translatedSubj.isEmpty {
                            resolvedTranslatedSubject = translatedSubj
                        }
                    }

                    let parsedChunk = NestedEmlAiEngine.parseSegmentedTranslation(
                        rpcResult.translatedBody,
                        originalParagraphs: chunkParagraphs
                    )
                    let baseId = accumulatedParagraphs.count
                    let reindexed = parsedChunk.enumerated().map { offset, pair in
                        NestedEmlBilingualParagraph(
                            id: baseId + offset,
                            original: pair.original,
                            translated: pair.translated
                        )
                    }
                    accumulatedParagraphs.append(contentsOf: reindexed)

                    // Progressive UI update so chunk 1 renders immediately while remaining chunks translate.
                    aiTranslation = NestedEmlBilingualTranslation(
                        targetLanguage: lang,
                        translatedSubject: resolvedTranslatedSubject,
                        paragraphs: accumulatedParagraphs,
                        wasTruncated: false,
                        glossaryTermCount: glossaryEntries.count
                    )
                    aiTranslationFromCache = false
                }

                guard !Task.isCancelled, let completed = aiTranslation else { return }
                if let encoded = NestedEmlAiEngine.encodeTranslation(completed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                aiErrorMessage = aiLf("nested_eml_ai.error.generic", error.localizedDescription)
            }
        }
    }

    // MARK: - Actions & L10n

    func copyAiBilingualMarkdown() {
        guard let inspection = currentInspection else { return }
        let md = NestedEmlAiEngine.exportBilingualMarkdown(
            inspection: inspection,
            brief: aiBrief,
            translation: aiTranslation,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        feedbackMessage = aiL("nested_eml_ai.feedback.copied_md")
        feedbackIsError = false
    }

    func openAiEscalationSheet() {
        guard currentInspection != nil else { return }
        showAiEscalationSheet = true
    }

    func aiL(_ key: String) -> String {
        NestedEmlAiL10n.string(key, localeCode: localeCode)
    }

    func aiLf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: NestedEmlAiL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }
}
