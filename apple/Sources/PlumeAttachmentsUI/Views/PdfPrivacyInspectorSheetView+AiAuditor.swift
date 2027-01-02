import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

extension PdfPrivacyInspectorSheetView {
    // MARK: - Header Toggle & Drawer / Studio Mounts

    var aiAuditorToggleButton: some View {
        Button { toggleAiDrawer() } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                Text(aiL("pdf_ai.header.toggle"))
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
        .disabled(inspectionReport == nil)
        .opacity(inspectionReport == nil ? 0.55 : 1)
        .help(aiL("pdf_ai.header.toggle_help"))
    }

    func aiAuditorDrawerPane(_ report: PdfPrivacyInspectionReport) -> some View {
        PdfPrivacyAiAuditorDrawerView(
            store: store,
            report: report,
            scrubOptions: scrubOptions,
            scrubResult: scrubResult,
            activeTab: $aiDrawerTab,
            targetLanguage: $aiTargetLanguage,
            auditReport: aiAuditReport,
            bilingualTranslation: aiBilingualTranslation,
            isRunningAudit: isRunningAiAudit,
            isRunningTranslation: isRunningAiTranslation,
            errorMessage: aiErrorMessage,
            canUndoPolicy: previousScrubOptions != nil,
            onRefresh: {
                if aiDrawerTab == .audit {
                    runAiAudit(forceRefresh: true)
                } else {
                    runAiBilingualTranslation(forceRefresh: true)
                }
            },
            onRunAudit: { runAiAudit(forceRefresh: false) },
            onRunTranslation: { runAiBilingualTranslation(forceRefresh: false) },
            onApplyPolicy: { applyAiRecommendedPolicy($0) },
            onUndoPolicy: { undoAiRecommendedPolicy() },
            onCopyBilingualSegment: { copyBilingualSegment($0) },
            onCopyMarkdown: { copyAiBilingualAuditMarkdown() },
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
        if let report = inspectionReport {
            PdfPrivacyAiClearanceSheetView(
                store: store,
                item: item,
                report: report,
                audit: aiAuditReport,
                scrubResult: scrubResult,
                initialLanguage: aiTargetLanguage
            )
        }
    }

    // MARK: - Lifecycle & Events

    func toggleAiDrawer() {
        let next = !showAiDrawer
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            showAiDrawer = next
        }
        guard next, inspectionReport != nil else { return }
        if aiDrawerTab == .audit, aiAuditReport == nil, !isRunningAiAudit {
            runAiAudit(forceRefresh: false)
        } else if aiDrawerTab == .bilingual, aiBilingualTranslation == nil, !isRunningAiTranslation {
            runAiBilingualTranslation(forceRefresh: false)
        }
    }

    func handleAiTargetLanguageChange() {
        guard showAiDrawer, inspectionReport != nil else { return }
        aiAuditReport = nil
        aiBilingualTranslation = nil
        if aiDrawerTab == .audit {
            runAiAudit(forceRefresh: false)
        } else {
            runAiBilingualTranslation(forceRefresh: false)
        }
    }

    func handleAiDrawerTabChange(_ newTab: PdfAiDrawerTab) {
        guard showAiDrawer, inspectionReport != nil else { return }
        if newTab == .audit, aiAuditReport == nil, !isRunningAiAudit {
            runAiAudit(forceRefresh: false)
        } else if newTab == .bilingual, aiBilingualTranslation == nil, !isRunningAiTranslation {
            runAiBilingualTranslation(forceRefresh: false)
        }
    }

    func handleScrubResultChange() {
        guard inspectionReport != nil else { return }
        aiAuditReport = nil
        if showAiDrawer, aiDrawerTab == .audit {
            runAiAudit(forceRefresh: false)
        }
    }

    func cancelAiTasks() {
        aiAuditTask?.cancel()
        aiAuditTask = nil
        aiTranslationTask?.cancel()
        aiTranslationTask = nil
        isRunningAiAudit = false
        isRunningAiTranslation = false
    }

    func resetAiStateForReload() {
        cancelAiTasks()
        aiAuditReport = nil
        aiBilingualTranslation = nil
        aiErrorMessage = nil
        previousScrubOptions = nil
        showAiClearanceSheet = false
    }

    // MARK: - AI Risk Audit Orchestration

    func runAiAudit(forceRefresh: Bool) {
        guard let report = inspectionReport else { return }
        aiAuditTask?.cancel()
        aiErrorMessage = nil

        let lang = aiTargetLanguage
        let isDemo = isDemoActive || report.isDemoSample
        let isAiLive = store.settings.ai.enabled
        let currentScrub = scrubResult
        let cacheKey = PdfPrivacyAiEngine.auditCacheKey(
            report: report,
            scrubResult: currentScrub,
            targetLanguage: lang
        )

        isRunningAiAudit = true
        aiAuditTask = Task { @MainActor in
            defer {
                if !Task.isCancelled { isRunningAiAudit = false }
            }

            if !isDemo && !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = PdfPrivacyAiEngine.decodeAuditCache(cachedJson),
               !(cached.isHeuristic && isAiLive) {
                guard !Task.isCancelled else { return }
                aiAuditReport = cached
                return
            }

            if isDemo {
                let demo = PdfPrivacyAiEngine.demoAuditReport(
                    report: report,
                    scrubResult: currentScrub,
                    targetLanguage: lang
                )
                guard !Task.isCancelled else { return }
                aiAuditReport = demo
                return
            }

            if !isAiLive {
                let local = PdfPrivacyAiEngine.heuristicAuditReport(
                    report: report,
                    scrubResult: currentScrub,
                    targetLanguage: lang
                )
                guard !Task.isCancelled else { return }
                aiAuditReport = local
                return
            }

            do {
                let prompt = PdfPrivacyAiEngine.buildAuditPrompt(
                    report: report,
                    scrubResult: currentScrub,
                    targetLanguage: lang
                )
                let anchorId = !item.messageId.isEmpty ? item.messageId : (store.messages.first?.id ?? "")

                var resolved: PdfAiAuditReport
                if !anchorId.isEmpty {
                    let result = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: lang.aiLanguageCode
                    )
                    guard !Task.isCancelled else { return }
                    resolved = PdfPrivacyAiEngine.parseAuditReport(
                        raw: result.body,
                        report: report,
                        scrubResult: currentScrub,
                        targetLanguage: lang
                    )
                } else {
                    let local = PdfPrivacyAiEngine.heuristicAuditReport(
                        report: report,
                        scrubResult: currentScrub,
                        targetLanguage: lang
                    )
                    if let translated = try? await store.client.aiTranslateText(
                        subject: report.filename,
                        body: local.executiveSummary,
                        targetLanguage: lang.aiLanguageCode
                    ), !translated.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        resolved = PdfAiAuditReport(
                            riskScore: local.riskScore,
                            verdict: local.verdict,
                            executiveSummary: translated.translatedBody,
                            findings: local.findings,
                            recommendedPolicy: local.recommendedPolicy,
                            targetLanguage: lang,
                            isDemo: false,
                            isHeuristic: true,
                            fromCache: false
                        )
                    } else {
                        resolved = local
                    }
                }

                guard !Task.isCancelled else { return }
                aiAuditReport = resolved

                if !resolved.isHeuristic && !report.isDemoSample,
                   let encoded = PdfPrivacyAiEngine.encodeAuditCache(resolved) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                aiErrorMessage = aiLf("pdf_ai.error.generic", error.localizedDescription)
            }
        }
    }

    // MARK: - Bilingual Hidden-Note & Metadata Translation

    func runAiBilingualTranslation(forceRefresh: Bool) {
        guard let report = inspectionReport else { return }
        aiTranslationTask?.cancel()
        aiErrorMessage = nil

        let lang = aiTargetLanguage
        let isDemo = isDemoActive || report.isDemoSample
        let isAiLive = store.settings.ai.enabled

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemo, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let specs = PdfPrivacyAiEngine.collectSegmentSpecs(from: report)

        if specs.isEmpty {
            aiBilingualTranslation = PdfAiBilingualTranslation(
                targetLanguage: lang,
                segments: [],
                summaryNote: aiL("pdf_ai.bilingual.none_found"),
                glossaryTermCount: glossaryEntries.count,
                isDemo: isDemo,
                isHeuristic: false,
                fromCache: false
            )
            return
        }

        let cacheKey = PdfPrivacyAiEngine.bilingualCacheKey(
            report: report,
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
               let cached = PdfPrivacyAiEngine.decodeBilingualCache(cachedJson) {
                guard !Task.isCancelled else { return }
                aiBilingualTranslation = cached
                return
            }

            if isDemo {
                let demo = PdfPrivacyAiEngine.demoBilingualTranslation(
                    report: report,
                    targetLanguage: lang,
                    glossaryEntries: glossaryEntries
                )
                guard !Task.isCancelled else { return }
                aiBilingualTranslation = demo
                return
            }

            if !isAiLive {
                aiBilingualTranslation = nil
                return
            }

            do {
                let payload = PdfPrivacyAiEngine.encodeSegmentedPayload(
                    specs: specs,
                    glossaryEntries: glossaryEntries
                )
                let rpcResult = try await store.client.aiTranslateText(
                    subject: report.filename,
                    body: payload,
                    targetLanguage: lang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }

                let parsed = PdfPrivacyAiEngine.parseSegmentedTranslation(
                    rpcResult.translatedBody,
                    specs: specs,
                    targetLanguage: lang,
                    glossaryTermCount: glossaryEntries.count
                )
                aiBilingualTranslation = parsed

                if !report.isDemoSample,
                   let encoded = PdfPrivacyAiEngine.encodeBilingualCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                aiErrorMessage = aiLf("pdf_ai.error.generic", error.localizedDescription)
            }
        }
    }

    // MARK: - Policy Apply / Undo & Actions

    func applyAiRecommendedPolicy(_ policy: PdfAiRecommendedPolicy) {
        previousScrubOptions = scrubOptions
        scrubOptions = policy.asScrubOptions
        feedbackMessage = aiL("pdf_ai.feedback.applied_policy")
        feedbackIsError = false
    }

    func undoAiRecommendedPolicy() {
        guard let prev = previousScrubOptions else { return }
        scrubOptions = prev
        previousScrubOptions = nil
        feedbackMessage = aiL("pdf_ai.feedback.undone_policy")
        feedbackIsError = false
    }

    func copyBilingualSegment(_ segment: PdfAiTranslatedSegment) {
        let header = segment.pageIndex.map { "Page \($0 + 1) · \(segment.label)" } ?? segment.label
        let text = "[\(header)]\nOriginal: \(segment.originalText)\n\(aiTargetLanguage.nativeName): \(segment.translatedText)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        feedbackMessage = aiL("pdf_ai.feedback.copied_segment")
        feedbackIsError = false
    }

    func copyAiBilingualAuditMarkdown() {
        guard let report = inspectionReport else { return }
        let md = PdfPrivacyAiEngine.exportBilingualAuditMarkdown(
            report: report,
            audit: aiAuditReport,
            translation: aiBilingualTranslation,
            scrubResult: scrubResult,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        feedbackMessage = aiL("pdf_ai.feedback.copied_markdown")
        feedbackIsError = false
    }

    func openAiSettings() {
        store.selectedSettingsTab = .ai
        dismiss()
        openSettings()
    }

    func aiL(_ key: String) -> String {
        PdfPrivacyAiL10n.string(key, localeCode: localeCode)
    }

    func aiLf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: PdfPrivacyAiL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }
}
