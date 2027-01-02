import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ComposeWatermarkPopoverView {
    var isDemoActive: Bool {
        (store?.isDemoMode ?? false) || CommandLine.arguments.contains("--demo")
    }

    var activeAiReport: ComposeWatermarkAiReport? {
        guard let id = activeAttachment?.id else { return nil }
        return aiReports[id]
    }

    // MARK: - AI Sensitivity & Bilingual Guard Section

    var aiGuardSection: some View {
        ComposeWatermarkAiDrawerView(
            localeCode: localeCode,
            report: activeAiReport,
            isAnalyzing: isAnalyzingAi,
            errorMessage: aiError,
            onAnalyze: {
                Task {
                    await runAiWatermarkAnalysis()
                }
            },
            onApplyRecommendation: { rec in
                applyAiRecommendation(rec)
            },
            onOpenStudio: {
                if selectedAttachmentId == nil {
                    selectedAttachmentId = activeAttachment?.id
                }
                showAiStudioSheet = true
            }
        )
    }

    var aiStudioSheet: some View {
        ComposeWatermarkAiStudioSheetView(
            store: store,
            attachment: activeAttachment,
            localeCode: localeCode,
            isDemoActive: isDemoActive,
            report: activeAiReport,
            targetLanguage: $selectedAiTargetLang,
            tone: $selectedAiTone,
            isAnalyzing: isAnalyzingAi,
            errorMessage: aiError,
            onRunAnalysis: {
                await runAiWatermarkAnalysis()
            },
            onApplyRecommendation: { rec in
                applyAiRecommendation(rec)
            },
            onInsertCoverNote: onInsertCoverNote
        )
        .plumeThemeScope()
    }

    @MainActor
    func runAiWatermarkAnalysis(for attachmentId: UUID? = nil) async {
        aiError = nil
        let targetAttachment: ComposeAttachment? = if let attachmentId {
            supportedAttachments.first(where: { $0.id == attachmentId })
        } else {
            activeAttachment
        }
        guard let att = targetAttachment else { return }

        let isPDF = ComposeWatermarkHelper.isPDFAttachment(att)
        let pdfPreview: String = {
            guard isPDF, let source = loadSourceData(att) else { return "" }
            return ComposeWatermarkAiEngine.extractPdfTextPreview(data: source, maxChars: 1200)
        }()

        let input = ComposeWatermarkAiInput(
            attachmentId: att.id,
            filename: att.filename,
            contentType: att.contentType,
            sizeBytes: att.sizeBytes,
            isPDF: isPDF,
            pdfTextPreview: pdfPreview,
            composeSubject: composeSubject,
            composeBody: composeBody,
            recipientHint: recipientHint,
            targetLanguage: selectedAiTargetLang,
            tone: selectedAiTone
        )

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        let aiEnabled = store?.settings.ai.enabled ?? false
        let isLocalEndpoint = store?.settings.ai.isLocalEndpoint ?? false
        let cloudBlocked = (store?.composeTranslateLocalOnly ?? false) && aiEnabled && !isLocalEndpoint
        let canCallLiveAi = store != nil && aiEnabled && !cloudBlocked

        isAnalyzingAi = true
        defer { isAnalyzingAi = false }

        let completeHook: WatermarkAiCompleteText?
        if canCallLiveAi, let clientRef = store?.client {
            completeHook = { system, prompt, scenario, outputLang, format, glossary in
                let res = try await clientRef.aiCompleteText(
                    system: system,
                    prompt: prompt,
                    scenario: scenario,
                    outputLanguage: outputLang,
                    responseFormat: format,
                    glossary: glossary
                )
                return res.text
            }
        } else {
            completeHook = nil
        }

        let result = await ComposeWatermarkAiEngine.analyzeAndRecommendWithStatus(
            input: input,
            localeCode: localeCode,
            isDemo: isDemoActive,
            aiEnabled: canCallLiveAi,
            glossaryEntries: glossaryEntries,
            glossaryParams: glossaryParams,
            completeText: completeHook
        )

        aiReports[att.id] = result.report
        if let err = result.fallbackError,
           !(isDemoActive && AiBriefingHelper.isNotConfiguredError(err)) {
            aiError = err
        }
    }

    @MainActor
    func applyAiRecommendation(_ recommendation: WatermarkAiRecommendation) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            options = ComposeWatermarkAiEngine.applyRecommendation(recommendation, to: options)
            statusIsError = false
            statusMessage = ComposeWatermarkAiL10n.string("wm_ai.feedback.rec_applied", localeCode: localeCode)
        }
    }

    // MARK: - Footer & Apply Action (relocated from ComposeWatermarkPopoverView to preserve line budget)

    var footerSection: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            if let statusMessage {
                HStack(spacing: 4) {
                    Image(systemName: statusIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(statusMessage)
                        .plumeFont(PlumeTypography.caption)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .foregroundStyle(statusIsError ? palette.accentDanger : palette.accentSuccess)
            }

            Spacer(minLength: 4)

            let alreadyApplied = activeAttachment.map { isWatermarked($0.id) } ?? false
            Button {
                Task {
                    await applyToSelectedAttachment()
                }
            } label: {
                HStack(spacing: 6) {
                    if isProcessing {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.75)
                            .tint(palette.inkOnAccent)
                    } else {
                        Image(systemName: "seal.fill")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    Text(
                        isProcessing
                            ? ComposeWatermarkL10n.string("watermark.action.applying", localeCode: localeCode)
                            : ComposeWatermarkL10n.string(
                                alreadyApplied ? "watermark.action.reapply" : "watermark.action.apply",
                                localeCode: localeCode
                            )
                    )
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 6.5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(palette.accentPrimary)
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(isProcessing || activeAttachment == nil)
            .opacity((isProcessing || activeAttachment == nil) ? 0.5 : 1.0)
        }
    }

    @MainActor
    func applyToSelectedAttachment() async {
        guard let att = activeAttachment, !isProcessing else { return }
        isProcessing = true
        statusMessage = nil
        statusIsError = false
        defer { isProcessing = false }

        if let res = await onApplyWatermark(att.id, options) {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                statusIsError = false
                let sizeStr = ComposeAttachment.formattedByteSize(res.byteSize)
                if ComposeWatermarkHelper.isPDFAttachment(att) {
                    if res.pageCount > 1 {
                        statusMessage = ComposeWatermarkL10n.format(
                            "watermark.feedback.success_pdf",
                            localeCode: localeCode,
                            Int64(res.pageCount),
                            sizeStr
                        )
                    } else {
                        statusMessage = ComposeWatermarkL10n.format(
                            "watermark.feedback.success_pdf_single",
                            localeCode: localeCode,
                            sizeStr
                        )
                    }
                } else {
                    statusMessage = ComposeWatermarkL10n.format(
                        "watermark.feedback.success_image",
                        localeCode: localeCode,
                        sizeStr
                    )
                }
            }
        } else {
            statusIsError = true
            statusMessage = ComposeWatermarkL10n.string("watermark.feedback.failed", localeCode: localeCode)
        }
    }
}
