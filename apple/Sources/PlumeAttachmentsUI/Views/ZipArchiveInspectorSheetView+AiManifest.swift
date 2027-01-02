import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

extension ZipArchiveInspectorSheetView {
    // MARK: - Header Toggle & Drawer Mount

    var aiManifestToggleButton: some View {
        Button { toggleAiDrawer() } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                Text(aiL("zip_ai.header.toggle"))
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
        .disabled(report == nil)
        .opacity(report == nil ? 0.55 : 1)
        .help(aiL("zip_ai.header.toggle_help"))
    }

    func aiManifestDrawerPane(_ report: ZipArchiveInspectionReport) -> some View {
        ZipArchiveAiManifestDrawerView(
            store: store,
            report: report,
            activeTab: $aiDrawerTab,
            showInlineBilingualPaths: $showInlineBilingualPaths,
            targetLanguage: $aiTargetLanguage,
            brief: aiBrief,
            translation: aiTranslation,
            isRunningBrief: isRunningAiBrief,
            isRunningTranslation: isRunningAiTranslation,
            errorMessage: aiErrorMessage,
            selectedEntryId: selectedEntryId,
            selectedFollowUpEntryIds: $selectedFollowUpEntryIds,
            selectedFollowUpCheckIds: $selectedFollowUpCheckIds,
            onRefresh: {
                if aiDrawerTab == .audit {
                    runAiManifestBrief(forceRefresh: true)
                } else {
                    runAiFilenameTranslation(forceRefresh: true)
                }
            },
            onRunBrief: { runAiManifestBrief(forceRefresh: false) },
            onRunTranslation: { runAiFilenameTranslation(forceRefresh: false) },
            onSelectEntry: { entryId in selectEntryFromAiInsight(entryId) },
            onCopyBilingualManifest: { copyAiBilingualManifest() },
            onOpenReplyStudio: { showAiReplySheet = true },
            onClose: {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showAiDrawer = false
                }
            },
            onOpenAiSettings: { openAiSettings() }
        )
        .transition(PlumeMotion.revealTransition(edge: .trailing, reduceMotion: reduceMotion))
    }

    @ViewBuilder
    var aiReplySheetContent: some View {
        if let report {
            ZipArchiveAiReplySheetView(
                store: store,
                item: item,
                report: report,
                parentContext: parentEmailContext,
                brief: aiBrief,
                preselectedEntryIds: selectedFollowUpEntryIds,
                preselectedCheckIds: selectedFollowUpCheckIds
            )
        }
    }

    var parentEmailContext: ZipAiParentContext {
        let matchedSnippet = store.messages.first(where: { $0.id == item.messageId })?.snippet ?? ""
        return ZipAiParentContext(
            subject: item.subject,
            senderName: item.senderName,
            senderEmail: item.senderAddr,
            snippet: matchedSnippet
        )
    }

    // MARK: - Lifecycle & State Transitions

    func toggleAiDrawer() {
        let next = !showAiDrawer
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            showAiDrawer = next
        }
        guard next, report != nil else { return }
        if aiDrawerTab == .audit, aiBrief == nil, !isRunningAiBrief {
            runAiManifestBrief(forceRefresh: false)
        } else if aiDrawerTab == .bilingual, aiTranslation == nil, !isRunningAiTranslation {
            runAiFilenameTranslation(forceRefresh: false)
        }
    }

    func handleAiTargetLanguageChange() {
        guard showAiDrawer, report != nil else { return }
        aiBrief = nil
        aiTranslation = nil
        if aiDrawerTab == .audit {
            runAiManifestBrief(forceRefresh: false)
        } else {
            runAiFilenameTranslation(forceRefresh: false)
        }
    }

    func handleAiDrawerTabChange(_ newTab: ZipAiDrawerTab) {
        guard showAiDrawer, report != nil else { return }
        if newTab == .audit, aiBrief == nil, !isRunningAiBrief {
            runAiManifestBrief(forceRefresh: false)
        } else if newTab == .bilingual, aiTranslation == nil, !isRunningAiTranslation {
            runAiFilenameTranslation(forceRefresh: false)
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

    func resetAiStateForReload() {
        cancelAiTasks()
        aiBrief = nil
        aiTranslation = nil
        aiErrorMessage = nil
        selectedFollowUpEntryIds = []
        selectedFollowUpCheckIds = []
        showAiReplySheet = false
    }

    // MARK: - AI Manifest Audit Orchestration

    func runAiManifestBrief(forceRefresh: Bool) {
        guard let report else { return }
        aiBriefTask?.cancel()
        aiErrorMessage = nil

        let lang = aiTargetLanguage
        let isDemo = isDemoActive
        let isAiLive = store.settings.ai.enabled
        let context = parentEmailContext
        let cacheKey = ZipArchiveAiEngine.briefCacheKey(for: report, targetLanguage: lang)

        isRunningAiBrief = true
        aiBriefTask = Task { @MainActor in
            defer {
                if !Task.isCancelled { isRunningAiBrief = false }
            }

            if !isDemo && !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = ZipArchiveAiEngine.decodeBrief(cachedJson),
               !(cached.isHeuristicFallback && isAiLive) {
                guard !Task.isCancelled else { return }
                applyResolvedBrief(cached)
                return
            }

            if isDemo {
                let demo = ZipArchiveAiEngine.demoManifestBrief(
                    report: report,
                    parentContext: context,
                    targetLanguage: lang
                )
                guard !Task.isCancelled else { return }
                applyResolvedBrief(demo)
                return
            }

            if !isAiLive {
                let local = ZipArchiveAiEngine.heuristicBrief(
                    report: report,
                    subject: context.subject,
                    localeCode: localeCode,
                    targetLanguage: lang
                )
                guard !Task.isCancelled else { return }
                applyResolvedBrief(local)
                return
            }

            do {
                let prompt = ZipArchiveAiEngine.buildManifestBriefPrompt(
                    report: report,
                    parentContext: context,
                    targetLanguage: lang
                )
                let anchorId = !item.messageId.isEmpty
                    ? item.messageId
                    : (store.messages.first?.id ?? "")

                let resolved: ZipAiManifestBrief
                if !anchorId.isEmpty {
                    let result = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: lang.aiLanguageCode
                    )
                    guard !Task.isCancelled else { return }
                    resolved = ZipArchiveAiEngine.parseManifestBrief(
                        raw: result.body,
                        report: report,
                        parentContext: context,
                        targetLanguage: lang
                    )
                } else {
                    do {
                        let result = try await store.client.aiCompleteText(
                            system: "Archive Manifest Brief",
                            prompt: prompt,
                            scenario: "analysis",
                            outputLanguage: lang.aiLanguageCode,
                            responseFormat: "json",
                            glossary: nil
                        )
                        guard !Task.isCancelled else { return }
                        resolved = ZipArchiveAiEngine.parseManifestBrief(
                            raw: result.text,
                            report: report,
                            parentContext: context,
                            targetLanguage: lang
                        )
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        resolved = ZipArchiveAiEngine.heuristicBrief(
                            report: report,
                            subject: context.subject,
                            localeCode: localeCode,
                            targetLanguage: lang
                        )
                    }
                }

                guard !Task.isCancelled else { return }
                applyResolvedBrief(resolved)

                if !resolved.isHeuristicFallback,
                   let encoded = ZipArchiveAiEngine.encodeBrief(resolved) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                aiErrorMessage = aiLf("zip_ai.error.generic", error.localizedDescription)
            }
        }
    }

    private func applyResolvedBrief(_ brief: ZipAiManifestBrief) {
        aiBrief = brief
        if selectedFollowUpEntryIds.isEmpty {
            let riskyIds = brief.riskInsights.compactMap(\.entryId)
            if !riskyIds.isEmpty {
                selectedFollowUpEntryIds = Set(riskyIds)
            } else if let firstFile = report?.entries.first(where: { !$0.isDirectory }) {
                selectedFollowUpEntryIds = [firstFile.id]
            }
        }
        if selectedFollowUpCheckIds.isEmpty {
            let actionChecks = brief.deliverableChecks
                .filter { $0.status != .present }
                .map(\.id)
            selectedFollowUpCheckIds = Set(actionChecks)
        }
    }

    // MARK: - Glossary-Aware Bilingual Filename Translation

    func runAiFilenameTranslation(forceRefresh: Bool) {
        guard let report else { return }
        aiTranslationTask?.cancel()
        aiErrorMessage = nil

        let lang = aiTargetLanguage
        let isDemo = isDemoActive
        let isAiLive = store.settings.ai.enabled
        let locale = localeCode

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemo, localeCode: locale)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let cacheKey = ZipArchiveAiEngine.translationCacheKey(
            for: report,
            targetLanguage: lang,
            glossaryFingerprint: glossaryFp
        )

        isRunningAiTranslation = true
        aiTranslationTask = Task { @MainActor in
            defer {
                if !Task.isCancelled { isRunningAiTranslation = false }
            }

            if !isDemo && !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = ZipArchiveAiEngine.decodeTranslation(cachedJson) {
                guard !Task.isCancelled else { return }
                aiTranslation = cached
                showInlineBilingualPaths = true
                return
            }

            if isDemo {
                let demoTr = ZipArchiveAiEngine.demoFilenameTranslation(
                    report: report,
                    targetLanguage: lang,
                    glossaryEntries: glossaryEntries
                )
                guard !Task.isCancelled else { return }
                aiTranslation = demoTr
                showInlineBilingualPaths = true
                return
            }

            if !isAiLive {
                aiTranslation = nil
                return
            }

            do {
                let segmented = ZipArchiveAiEngine.buildSegmentedTranslationPayload(
                    report: report,
                    glossaryEntries: glossaryEntries
                )
                let rpcResult = try await store.client.aiTranslateText(
                    subject: report.filename,
                    body: segmented.payload,
                    targetLanguage: lang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }

                let translated = ZipArchiveAiEngine.parseSegmentedFilenameTranslation(
                    raw: rpcResult.translatedBody,
                    entries: segmented.entries,
                    targetLanguage: lang,
                    glossaryTermsApplied: glossaryEntries.count,
                    wasTruncated: segmented.wasTruncated
                )
                aiTranslation = translated
                showInlineBilingualPaths = true

                if let encoded = ZipArchiveAiEngine.encodeTranslation(translated) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                aiErrorMessage = aiLf("zip_ai.error.generic", error.localizedDescription)
            }
        }
    }

    // MARK: - Actions & L10n

    func selectEntryFromAiInsight(_ entryId: Int) {
        selectedEntryId = entryId
    }

    func copyAiBilingualManifest() {
        guard let report else { return }
        let md = ZipArchiveAiEngine.exportBilingualManifestMarkdown(
            report: report,
            translation: aiTranslation,
            brief: aiBrief,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        feedbackMessage = aiL("zip_ai.feedback.copied_manifest")
        feedbackIsError = false
    }

    func openAiSettings() {
        store.selectedSettingsTab = .ai
        dismiss()
        openSettings()
    }

    func aiL(_ key: String) -> String {
        ZipArchiveAiL10n.string(key, localeCode: localeCode)
    }

    func aiLf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: ZipArchiveAiL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }
}
