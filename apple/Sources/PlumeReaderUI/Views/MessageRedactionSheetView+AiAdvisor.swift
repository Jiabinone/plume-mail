import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// AI Semantic Confidentiality Advisor controls, SQLite cache + Responses API orchestration,
/// hybrid preview rendering, combined export/forward, and Safe Bilingual Forward Studio sheet host.
extension MessageRedactionSheetView {
    var activeSemanticFindings: [SemanticRedactionFinding] {
        (semanticReport?.findings ?? []).filter { enabledSemanticFindingIds.contains($0.id) }
    }

    var aiSemanticAuditTriggerButton: some View {
        let hasActiveAi = !activeSemanticFindings.isEmpty || isSemanticAdvisorExpanded
        return Button {
            toggleSemanticAdvisor()
        } label: {
            HStack(spacing: 5) {
                if isSemanticScanLoading {
                    ProgressView().controlSize(.mini).scaleEffect(0.72).frame(width: 11, height: 11)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(hasActiveAi ? palette.inkOnAccent : palette.accentAi)
                }
                Text(MessageRedactionAiL10n.string("redact_ai.trigger.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(hasActiveAi ? palette.inkOnAccent : palette.inkPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(hasActiveAi ? palette.accentAi : palette.accentAiSoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentAi.opacity(hasActiveAi ? 0 : 0.32), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(MessageRedactionAiL10n.string("redact_ai.trigger.help", localeCode: localeCode))
    }

    var aiAdvisorCardSlot: some View {
        MessageRedactionAiAdvisorCardView(
            report: semanticReport,
            isExpanded: isSemanticAdvisorExpanded,
            isLoading: isSemanticScanLoading,
            errorMessage: semanticScanError,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            enabledFindingIds: enabledSemanticFindingIds,
            selectedStyle: selectedStyle,
            localeCode: localeCode,
            onToggleExpand: {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isSemanticAdvisorExpanded.toggle()
                }
            },
            onRefresh: {
                runSemanticAudit(forceRefresh: true)
            },
            onToggleFinding: { findingId in
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    if enabledSemanticFindingIds.contains(findingId) {
                        enabledSemanticFindingIds.remove(findingId)
                    } else {
                        enabledSemanticFindingIds.insert(findingId)
                    }
                }
            },
            onAcceptHighRisk: {
                acceptHighRiskSemanticFindings()
            },
            onAcceptAll: {
                acceptAllSemanticFindings()
            },
            onClearAll: {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    enabledSemanticFindingIds.removeAll()
                }
            },
            onOpenAiSettings: {
                dismiss()
                store.selectedSettingsTab = .ai
                openSettings()
            }
        )
    }

    var aiBilingualForwardButton: some View {
        PlumeSubtlePillButton(
            title: MessageRedactionAiL10n.string("redact_ai.forward.cta", localeCode: localeCode),
            systemImage: "sparkles",
            horizontalPadding: 10
        ) {
            showSafeForwardSheet = true
        }
    }

    var safeForwardStudioSheetContent: some View {
        MessageRedactionSafeForwardSheetView(
            store: store,
            detail: detail,
            regexReport: report,
            semanticFindings: semanticReport?.findings ?? [],
            disabledCategories: disabledCategories,
            excludedRegexIds: excludedFindingIds,
            enabledSemanticIds: enabledSemanticFindingIds,
            selectedStyle: selectedStyle,
            onOpenCompose: {
                dismiss()
                openComposeWindow()
            }
        )
        .environment(\.plumePalette, palette)
    }

    // MARK: - Hybrid Preview, Export & Safe Forward

    func combinedAttributedPreview(
        text: String,
        target: RedactionTarget,
        regexFindings: [RedactionFinding],
        baseFont: Font
    ) -> AttributedString {
        let semanticForTarget = (semanticReport?.findings ?? []).filter { $0.target == target }
        let segments = MessageRedactionAiEngine.buildCombinedPreviewSegments(
            text: text,
            regexFindings: regexFindings,
            semanticFindings: semanticForTarget,
            disabledCategories: disabledCategories,
            excludedRegexIds: excludedFindingIds,
            enabledSemanticIds: enabledSemanticFindingIds,
            style: selectedStyle,
            showOriginalHighlighted: showOriginalHighlighted
        )
        var result = AttributedString()
        for segment in segments {
            var attr = AttributedString(segment.text)
            attr.font = baseFont
            if segment.isSemanticAi {
                if showOriginalHighlighted {
                    attr.foregroundColor = palette.accentAi
                    attr.backgroundColor = palette.accentAiSoft
                } else {
                    attr.font = .system(size: 12, weight: .semibold, design: .monospaced)
                    attr.foregroundColor = palette.accentAi
                    attr.backgroundColor = palette.accentAiSoft
                }
            } else if segment.regexFinding != nil {
                if showOriginalHighlighted {
                    if segment.isRedacted {
                        attr.foregroundColor = palette.accentWarning
                        attr.backgroundColor = palette.accentWarningSoft
                    } else {
                        attr.foregroundColor = palette.inkSecondary
                        attr.backgroundColor = palette.surfaceHover
                    }
                } else if segment.isRedacted {
                    attr.font = .system(size: 12, weight: .semibold, design: .monospaced)
                    attr.foregroundColor = palette.accentPrimary
                    attr.backgroundColor = palette.accentPrimarySoft
                } else {
                    attr.foregroundColor = palette.inkPrimary
                }
            } else {
                attr.foregroundColor = palette.inkPrimary
            }
            result.append(attr)
        }
        return result
    }

    func buildCombinedRedactedMarkdown() -> String {
        MessageRedactionAiEngine.renderCombinedMarkdown(
            detail: detail,
            report: report,
            semanticFindings: semanticReport?.findings ?? [],
            disabledCategories: disabledCategories,
            excludedRegexIds: excludedFindingIds,
            enabledSemanticIds: enabledSemanticFindingIds,
            style: selectedStyle,
            labels: detail.summary.labels.map(\.name),
            localeCode: localeCode
        )
    }

    func combinedRedactedSubject() -> String {
        let subjectSemantics = (semanticReport?.findings ?? []).filter { $0.target == .subject }
        return MessageRedactionAiEngine.applyCombinedRedaction(
            to: report.subject,
            regexFindings: report.subjectFindings,
            semanticFindings: subjectSemantics,
            disabledCategories: disabledCategories,
            excludedRegexIds: excludedFindingIds,
            enabledSemanticIds: enabledSemanticFindingIds,
            style: selectedStyle
        )
    }

    func performCombinedSafeForward() {
        let forward = MessageRedactionAiEngine.renderCombinedSafeForward(
            detail: detail,
            report: report,
            semanticFindings: semanticReport?.findings ?? [],
            disabledCategories: disabledCategories,
            excludedRegexIds: excludedFindingIds,
            enabledSemanticIds: enabledSemanticFindingIds,
            style: selectedStyle,
            localeCode: localeCode
        )
        store.prepareForward(detail: detail)
        store.composeState.subject = forward.subject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: forward.body,
            signature: store.signatureForAccount(id: detail.summary.accountId)
        )
        dismiss()
        openComposeWindow()
        store.showActionToast(
            MessageRedactionL10n.string("redaction.toast.safe_forward_ready", localeCode: localeCode)
        )
    }

    // MARK: - AI Semantic Audit Orchestration

    func toggleSemanticAdvisor() {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isSemanticAdvisorExpanded.toggle()
        }
        if isSemanticAdvisorExpanded && semanticReport == nil && !isSemanticScanLoading {
            runSemanticAudit(forceRefresh: false)
        }
    }

    func runSemanticAudit(forceRefresh: Bool) {
        semanticScanTask?.cancel()
        semanticScanError = nil
        let targetLang = TranslationTargetLanguage.from(code: localeCode)

        semanticScanTask = Task { @MainActor in
            await executeSemanticAudit(targetLanguage: targetLang, forceRefresh: forceRefresh)
        }
    }

    private func executeSemanticAudit(
        targetLanguage: TranslationTargetLanguage,
        forceRefresh: Bool
    ) async {
        let glossary = MessageRedactionAiEngine.activeGlossaryEntries(
            matchingSubject: report.subject,
            body: report.body,
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        let cacheKey = MessageRedactionAiEngine.cacheKey(
            messageId: detail.summary.id,
            subject: report.subject,
            body: report.body,
            targetLanguage: targetLanguage,
            glossaryFingerprint: glossary.fingerprint
        )

        if !store.settings.ai.enabled {
            let result = isDemoActive
                ? MessageRedactionAiEngine.demoSemanticReport(
                    messageId: detail.summary.id,
                    report: report,
                    targetLanguage: targetLanguage,
                    localeCode: localeCode
                )
                : MessageRedactionAiEngine.heuristicSemanticScan(
                    messageId: detail.summary.id,
                    report: report,
                    targetLanguage: targetLanguage,
                    localeCode: localeCode
                )
            applySemanticReport(result)
            return
        }

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = MessageRedactionAiEngine.decodeCache(cachedJson) {
            applySemanticReport(cached)
            return
        }

        isSemanticScanLoading = true
        defer { isSemanticScanLoading = false }

        let prompt = MessageRedactionAiEngine.buildSemanticScanPrompt(
            subject: report.subject,
            body: report.body,
            regexFindings: report.allFindings,
            targetLanguage: targetLanguage,
            glossaryEntries: glossary.entries
        )

        do {
            let reply = try await store.client.aiDraftReply(
                messageId: detail.summary.id,
                instruction: prompt,
                outputLanguage: targetLanguage.aiLanguageCode
            )
            guard !Task.isCancelled else { return }
            let parsed = MessageRedactionAiEngine.parseSemanticScanResponse(
                rawText: reply.body,
                messageId: detail.summary.id,
                report: report,
                targetLanguage: targetLanguage,
                localeCode: localeCode
            )
            applySemanticReport(parsed)
            if let encoded = MessageRedactionAiEngine.encodeCache(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive {
                let demo = MessageRedactionAiEngine.demoSemanticReport(
                    messageId: detail.summary.id,
                    report: report,
                    targetLanguage: targetLanguage,
                    localeCode: localeCode
                )
                applySemanticReport(demo)
            } else {
                semanticScanError = error.localizedDescription
            }
        }
    }

    private func applySemanticReport(_ newReport: SemanticRedactionReport) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            semanticReport = newReport
            // Auto-enable high-severity findings on first load; user can toggle freely.
            let highIds = Set(newReport.findings.filter { $0.severity == .high }.map(\.id))
            if !highIds.isEmpty {
                enabledSemanticFindingIds = highIds
            } else {
                enabledSemanticFindingIds = Set(newReport.findings.map(\.id))
            }
        }
    }

    func acceptHighRiskSemanticFindings() {
        guard let findings = semanticReport?.findings else { return }
        let high = Set(findings.filter { $0.severity == .high }.map(\.id))
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            enabledSemanticFindingIds.formUnion(high)
        }
    }

    func acceptAllSemanticFindings() {
        guard let findings = semanticReport?.findings else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            enabledSemanticFindingIds = Set(findings.map(\.id))
        }
    }
}
