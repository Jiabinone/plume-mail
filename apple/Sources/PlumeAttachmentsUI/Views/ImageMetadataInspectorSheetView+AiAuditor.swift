import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

extension ImageMetadataInspectorSheetView {
    // MARK: - Header Toggle & Drawer / Studio Mounts

    var aiAuditorToggleButton: some View {
        Button { toggleAiDrawer() } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                Text(aiL("image_exif_ai.header.toggle"))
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
        .help(aiL("image_exif_ai.header.toggle_help"))
    }

    func aiAuditorDrawerPane(_ currentReport: ImageMetadataInspectionReport) -> some View {
        ImageExifAiAuditorDrawerView(
            store: store,
            report: currentReport,
            scrubOptions: scrubOptions,
            scrubResult: scrubResult,
            activeTab: $aiDrawerTab,
            targetLanguage: $aiTargetLanguage,
            auditReport: aiAuditReport,
            bilingualTags: aiBilingualTags,
            isRunningAudit: isRunningAiAudit,
            isRunningTags: isRunningAiTags,
            errorMessage: aiErrorMessage,
            canUndoPreset: previousScrubOptions != nil,
            onRefresh: {
                if aiDrawerTab == .audit {
                    runAiAudit(forceRefresh: true)
                } else {
                    runAiBilingualTags(forceRefresh: true)
                }
            },
            onRunAudit: { runAiAudit(forceRefresh: false) },
            onRunTags: { runAiBilingualTags(forceRefresh: false) },
            onApplyPreset: { applyAiRecommendedPreset($0) },
            onUndoPreset: { undoAiRecommendedPreset() },
            onCopyTagItem: { copyBilingualTagItem($0) },
            onCopyMarkdown: { copyAiAuditMarkdown() },
            onOpenClearanceStudio: { showAiClearanceSheet = true },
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
    var aiClearanceSheetContent: some View {
        if let currentReport = report {
            ImageExifAiClearanceSheetView(
                store: store,
                item: item,
                report: currentReport,
                audit: aiAuditReport,
                bilingualTags: aiBilingualTags,
                scrubResult: scrubResult,
                initialLanguage: aiTargetLanguage,
                onEnsureScrubbed: { performScrub() }
            )
        }
    }

    // MARK: - Lifecycle & Events

    func toggleAiDrawer() {
        let next = !showAiDrawer
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            showAiDrawer = next
        }
        guard next, report != nil else { return }
        if aiDrawerTab == .audit, aiAuditReport == nil, !isRunningAiAudit {
            runAiAudit(forceRefresh: false)
        } else if aiDrawerTab == .bilingualTags, aiBilingualTags == nil, !isRunningAiTags {
            runAiBilingualTags(forceRefresh: false)
        }
    }

    func handleAiTargetLanguageChange() {
        guard showAiDrawer, report != nil else { return }
        aiAuditReport = nil
        aiBilingualTags = nil
        if aiDrawerTab == .audit {
            runAiAudit(forceRefresh: false)
        } else {
            runAiBilingualTags(forceRefresh: false)
        }
    }

    func handleAiDrawerTabChange(_ newTab: ImageExifAiDrawerTab) {
        guard showAiDrawer, report != nil else { return }
        if newTab == .audit, aiAuditReport == nil, !isRunningAiAudit {
            runAiAudit(forceRefresh: false)
        } else if newTab == .bilingualTags, aiBilingualTags == nil, !isRunningAiTags {
            runAiBilingualTags(forceRefresh: false)
        }
    }

    func handleScrubResultChange() {
        guard report != nil else { return }
        aiAuditReport = nil
        if showAiDrawer, aiDrawerTab == .audit {
            runAiAudit(forceRefresh: false)
        }
    }

    func cancelAiTasks() {
        aiAuditTask?.cancel()
        aiAuditTask = nil
        aiTagsTask?.cancel()
        aiTagsTask = nil
        isRunningAiAudit = false
        isRunningAiTags = false
    }

    func resetAiStateForReload() {
        cancelAiTasks()
        aiAuditReport = nil
        aiBilingualTags = nil
        aiErrorMessage = nil
        previousScrubOptions = nil
        showAiClearanceSheet = false
    }

    // MARK: - Zero-Pixel AI Risk Audit Orchestration

    func runAiAudit(forceRefresh: Bool) {
        guard let currentReport = report else { return }
        aiAuditTask?.cancel()
        aiErrorMessage = nil

        let lang = aiTargetLanguage
        let isDemo = isDemoActive || currentReport.isDemoSample
        let isAiLive = store.settings.ai.enabled
        let currentScrub = scrubResult
        let cacheKey = ImageExifAiAuditorEngine.auditCacheKey(
            report: currentReport,
            scrubResult: currentScrub,
            targetLanguage: lang
        )

        isRunningAiAudit = true
        aiAuditTask = Task { @MainActor in
            let startedAt = Date()
            defer {
                if !Task.isCancelled { isRunningAiAudit = false }
            }

            if !isDemo && !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = ImageExifAiAuditorEngine.decodeAuditCache(cachedJson),
               !(cached.usedFallback && isAiLive) {
                guard !Task.isCancelled else { return }
                aiAuditReport = cached
                return
            }

            if isDemo {
                let demo = ImageExifAiAuditorEngine.demoAuditReport(
                    report: currentReport,
                    scrubResult: currentScrub,
                    targetLanguage: lang
                )
                guard !Task.isCancelled else { return }
                aiAuditReport = demo
                return
            }

            if !isAiLive {
                let local = ImageExifAiAuditorEngine.heuristicAuditReport(
                    report: currentReport,
                    scrubResult: currentScrub,
                    targetLanguage: lang
                )
                guard !Task.isCancelled else { return }
                aiAuditReport = local
                return
            }

            do {
                TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: false, localeCode: localeCode)
                let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
                let prompt = ImageExifAiAuditorEngine.buildAuditPrompt(
                    report: currentReport,
                    scrubResult: currentScrub,
                    targetLanguage: lang,
                    glossaryEntries: glossaryEntries
                )
                let anchorId = !item.messageId.isEmpty ? item.messageId : (store.messages.first?.id ?? "")

                var resolved: ImageExifAiAuditReport
                if !anchorId.isEmpty {
                    let result = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: lang.aiLanguageCode
                    )
                    guard !Task.isCancelled else { return }
                    let elapsedMs = max(1, Int(Date().timeIntervalSince(startedAt) * 1000))
                    resolved = ImageExifAiAuditorEngine.parseAuditReport(
                        raw: result.body,
                        report: currentReport,
                        scrubResult: currentScrub,
                        targetLanguage: lang,
                        latencyMs: elapsedMs
                    )
                } else {
                    let local = ImageExifAiAuditorEngine.heuristicAuditReport(
                        report: currentReport,
                        scrubResult: currentScrub,
                        targetLanguage: lang
                    )
                    if let translated = try? await store.client.aiTranslateText(
                        subject: currentReport.filename,
                        body: local.executiveSummary,
                        targetLanguage: lang.aiLanguageCode,
                        glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                    ), !translated.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        let elapsedMs = max(1, Int(Date().timeIntervalSince(startedAt) * 1000))
                        resolved = ImageExifAiAuditReport(
                            filename: local.filename,
                            targetLanguage: lang,
                            verdict: local.verdict,
                            riskScore: local.riskScore,
                            executiveSummary: translated.translatedBody,
                            findings: local.findings,
                            recommendedPreset: local.recommendedPreset,
                            fromCache: false,
                            usedFallback: true,
                            latencyMs: elapsedMs,
                            isDemo: false
                        )
                    } else {
                        resolved = local
                    }
                }

                guard !Task.isCancelled else { return }
                aiAuditReport = resolved

                if !resolved.usedFallback && !currentReport.isDemoSample,
                   let encoded = ImageExifAiAuditorEngine.encodeAuditCache(resolved) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                aiErrorMessage = aiLf("image_exif_ai.error.generic", error.localizedDescription)
            }
        }
    }

    // MARK: - Bilingual IPTC / XMP / EXIF Tag Translation

    func runAiBilingualTags(forceRefresh: Bool) {
        guard let currentReport = report else { return }
        aiTagsTask?.cancel()
        aiErrorMessage = nil

        let lang = aiTargetLanguage
        let isDemo = isDemoActive || currentReport.isDemoSample
        let isAiLive = store.settings.ai.enabled

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemo, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let specs = ImageExifAiAuditorEngine.collectTranslatableTags(from: currentReport)

        if specs.isEmpty {
            aiBilingualTags = ImageExifBilingualTagResult(
                targetLanguage: lang,
                items: [],
                summaryNote: aiL("image_exif_ai.bilingual.none_found"),
                glossaryTermCount: glossaryEntries.count,
                isDemo: isDemo
            )
            return
        }

        let cacheKey = ImageExifAiAuditorEngine.bilingualTagsCacheKey(
            report: currentReport,
            targetLanguage: lang,
            glossaryFingerprint: glossaryFp
        )

        isRunningAiTags = true
        aiTagsTask = Task { @MainActor in
            defer {
                if !Task.isCancelled { isRunningAiTags = false }
            }

            if !isDemo && !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = ImageExifAiAuditorEngine.decodeBilingualTagsCache(cachedJson) {
                guard !Task.isCancelled else { return }
                aiBilingualTags = cached
                return
            }

            if isDemo {
                let demo = ImageExifAiAuditorEngine.demoBilingualTagResult(
                    report: currentReport,
                    targetLanguage: lang,
                    glossaryEntries: glossaryEntries
                )
                guard !Task.isCancelled else { return }
                aiBilingualTags = demo
                return
            }

            if !isAiLive {
                aiBilingualTags = nil
                return
            }

            do {
                let payload = ImageExifAiAuditorEngine.encodeSegmentedTagPayload(
                    specs: specs,
                    glossaryEntries: glossaryEntries
                )
                let rpcResult = try await store.client.aiTranslateText(
                    subject: currentReport.filename,
                    body: payload,
                    targetLanguage: lang.aiLanguageCode,
                    glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                )
                guard !Task.isCancelled else { return }

                let parsed = ImageExifAiAuditorEngine.parseSegmentedTagTranslation(
                    rpcResult.translatedBody,
                    specs: specs,
                    targetLanguage: lang,
                    glossaryTermCount: glossaryEntries.count
                )
                aiBilingualTags = parsed

                if !currentReport.isDemoSample,
                   let encoded = ImageExifAiAuditorEngine.encodeBilingualTagsCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                aiErrorMessage = aiLf("image_exif_ai.error.generic", error.localizedDescription)
            }
        }
    }

    // MARK: - Preset Apply / Undo & Clipboard Actions

    func applyAiRecommendedPreset(_ preset: ImageExifRecommendedPreset) {
        previousScrubOptions = scrubOptions
        scrubOptions = preset.applying(to: scrubOptions)
        feedbackMessage = aiL("image_exif_ai.feedback.applied_preset")
        feedbackIsError = false
    }

    func undoAiRecommendedPreset() {
        guard let prev = previousScrubOptions else { return }
        scrubOptions = prev
        previousScrubOptions = nil
        feedbackMessage = aiL("image_exif_ai.feedback.undone_preset")
        feedbackIsError = false
    }

    func copyBilingualTagItem(_ item: ImageExifBilingualTagItem) {
        let text = "[\(item.rawKey) · \(item.label)]\nOriginal: \(item.originalValue)\n\(aiTargetLanguage.nativeName): \(item.translatedValue)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        feedbackMessage = aiL("image_exif_ai.feedback.copied_tag")
        feedbackIsError = false
    }

    func copyAiAuditMarkdown() {
        guard let currentReport = report else { return }
        let md = ImageExifAiAuditorEngine.renderClearanceMarkdown(
            report: currentReport,
            audit: aiAuditReport,
            bilingualTags: aiBilingualTags,
            scrubResult: scrubResult,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        feedbackMessage = aiL("image_exif_ai.feedback.copied_markdown")
        feedbackIsError = false
    }

    func openAiSettings() {
        store.selectedSettingsTab = .ai
        dismiss()
        openSettings()
    }

    func aiL(_ key: String) -> String {
        ImageExifAiAuditorL10n.string(key, localeCode: localeCode)
    }

    func aiLf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: ImageExifAiAuditorL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }
}
