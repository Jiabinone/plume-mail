import AppKit
import CoreGraphics
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Orchestration extension for `ReaderImageLightboxSheetView`:
/// on-device Apple Vision OCR (respecting image rotation), 24h SQLite KV cache,
/// live Responses API visual decoding + `[SEG N]` glossary translation, `--demo` fixtures,
/// and cross-language Visual Reply Studio handoff into Compose.
extension ReaderImageLightboxSheetView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var activeTranscript: ReaderImageOcrTranscript? {
        currentItem.flatMap { aiDecoderState.transcriptsByImageId[$0.id] }
    }

    var activeReport: ReaderImageAiDecodeReport? {
        guard let item = currentItem else { return nil }
        let slot = aiDecoderState.reportSlotKey(imageId: item.id, targetLanguage: aiDecoderState.targetLanguage)
        return aiDecoderState.reportsByCacheSlot[slot]
    }

    var activeDecodeError: String? {
        currentItem.flatMap { aiDecoderState.errorByImageId[$0.id] }
    }

    var aiDecodeTriggerKey: String {
        let itemId = currentItem?.id ?? ""
        let loaded = currentPayload != nil ? "1" : "0"
        let open = aiDecoderState.isDrawerOpen ? "1" : "0"
        let lang = aiDecoderState.targetLanguage.rawValue
        return "\(itemId)|\(loaded)|\(open)|\(lang)"
    }

    var aiDecodeToolbarButton: some View {
        let isOpen = aiDecoderState.isDrawerOpen
        let isBusy = aiDecoderState.isRunningOcr || aiDecoderState.isRunningAi
        return Button {
            toggleAiDecoderDrawer()
        } label: {
            HStack(spacing: 5) {
                if isBusy {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.72)
                        .frame(width: 11, height: 11)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isOpen ? palette.inkOnAccent : palette.accentAi)
                }
                Text(ReaderImageAiL10n.string("img_ai.trigger.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(isOpen ? palette.inkOnAccent : palette.inkPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(isOpen ? palette.accentAi : palette.accentAiSoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentAi.opacity(isOpen ? 0 : 0.34), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .disabled(currentItem == nil)
        .help(ReaderImageAiL10n.string("img_ai.trigger.help", localeCode: localeCode))
    }

    var aiDecodeDrawerView: some View {
        ReaderImageAiDecoderDrawerView(
            filename: currentItem?.displayName ?? "",
            transcript: activeTranscript,
            report: activeReport,
            hasLoadedPayload: currentPayload != nil,
            isRunningOcr: aiDecoderState.isRunningOcr,
            isRunningAi: aiDecoderState.isRunningAi,
            errorMessage: activeDecodeError,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            localeCode: localeCode,
            targetLanguage: $aiDecoderState.targetLanguage,
            displayMode: $aiDecoderState.displayMode,
            hoveredOcrBlockId: $aiDecoderState.hoveredOcrBlockId,
            selectedOcrBlockId: $aiDecoderState.selectedOcrBlockId,
            onRegenerate: {
                Task { @MainActor in
                    await runImageDecodePipeline(forceRefresh: true, forceOcr: false)
                }
            },
            onRescanOcr: {
                Task { @MainActor in
                    await runImageDecodePipeline(forceRefresh: true, forceOcr: true)
                }
            },
            onOpenReplyStudio: {
                aiDecoderState.replyTargetLanguage = aiDecoderState.targetLanguage
                aiDecoderState.replyDraft = nil
                aiDecoderState.replyErrorMessage = nil
                aiDecoderState.isReplySheetPresented = true
            },
            onOpenAiSettings: {
                dismiss()
                store.selectedSettingsTab = .ai
                openSettings()
            },
            onCopyText: { text, feedback in
                copyTextToPasteboard(text, feedback: feedback)
            },
            onClose: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    aiDecoderState.isDrawerOpen = false
                    aiDecoderState.hoveredOcrBlockId = nil
                    aiDecoderState.selectedOcrBlockId = nil
                }
            }
        )
    }

    /// Animated OCR bounding-box highlight overlay positioned in the aspect-fit image stage's
    /// normalized top-left coordinates when the user hovers or selects an OCR block in the drawer.
    @ViewBuilder
    func ocrBoundingBoxOverlay(stageSize: CGSize) -> some View {
        let activeId = aiDecoderState.hoveredOcrBlockId ?? aiDecoderState.selectedOcrBlockId
        let selectedId = aiDecoderState.selectedOcrBlockId
        let blocks = activeTranscript?.blocks ?? []

        ZStack(alignment: .topLeading) {
            if let selectedId,
               selectedId != activeId,
               let selectedBlock = blocks.first(where: { $0.id == selectedId }),
               let rect = selectedBlock.boundingBox {
                ocrHighlightBoxView(block: selectedBlock, rect: rect, stageSize: stageSize, isPrimary: false)
            }

            if let activeId,
               let activeBlock = blocks.first(where: { $0.id == activeId }),
               let rect = activeBlock.boundingBox {
                ocrHighlightBoxView(block: activeBlock, rect: rect, stageSize: stageSize, isPrimary: true)
            }
        }
        .frame(width: stageSize.width, height: stageSize.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: aiDecoderState.hoveredOcrBlockId)
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: aiDecoderState.selectedOcrBlockId)
    }

    private func ocrHighlightBoxView(
        block: ReaderImageOcrBlock,
        rect: ReaderImageOcrRect,
        stageSize: CGSize,
        isPrimary: Bool
    ) -> some View {
        let boxX = CGFloat(rect.x) * stageSize.width
        let boxY = CGFloat(rect.y) * stageSize.height
        let boxW = max(14, CGFloat(rect.width) * stageSize.width)
        let boxH = max(14, CGFloat(rect.height) * stageSize.height)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
        let badgeY = boxY >= 20 ? boxY - 18 : boxY + 2

        return ZStack(alignment: .topLeading) {
            shape
                .fill(palette.accentAi.opacity(isPrimary ? 0.22 : 0.12))
                .overlay(
                    shape.strokeBorder(
                        palette.accentAi.opacity(isPrimary ? 0.95 : 0.65),
                        lineWidth: isPrimary ? 2 : 1.25
                    )
                )
                .shadow(
                    color: palette.accentAi.opacity(isPrimary ? 0.35 : 0.12),
                    radius: isPrimary ? 6 : 2
                )
                .frame(width: boxW, height: boxH)
                .offset(x: boxX, y: boxY)

            Text("#\(block.index + 1)")
                .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(palette.accentAi))
                .offset(x: min(max(0, boxX), max(0, stageSize.width - 28)), y: badgeY)
        }
    }

    var aiReplySheetView: some View {
        ReaderImageAiReplySheetView(
            filename: currentItem?.displayName ?? "",
            ocrText: activeTranscript?.rawText ?? "",
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            localeCode: localeCode,
            state: $aiDecoderState,
            onGenerate: {
                Task { @MainActor in
                    await generateVisualReplyDraft()
                }
            },
            onCopyReply: { text in
                copyTextToPasteboard(
                    text,
                    feedback: ReaderImageAiL10n.string("img_ai.reply.copied", localeCode: localeCode)
                )
            },
            onOpenInCompose: {
                openVisualReplyInCompose()
            },
            onOpenAiSettings: {
                aiDecoderState.isReplySheetPresented = false
                dismiss()
                store.selectedSettingsTab = .ai
                openSettings()
            }
        )
        .environment(\.plumePalette, palette)
    }

    // MARK: - Pipeline Actions

    func initializeAiTargetLanguageIfNeeded() {
        guard !aiDecoderState.hasInitializedTargetLanguage else { return }
        aiDecoderState.hasInitializedTargetLanguage = true
        let initialCode = isDemoActive ? localeCode : store.preferredAiTargetLanguage
        aiDecoderState.targetLanguage = TranslationTargetLanguage.from(code: initialCode)
        aiDecoderState.replyTargetLanguage = aiDecoderState.targetLanguage
    }

    func toggleAiDecoderDrawer() {
        initializeAiTargetLanguageIfNeeded()
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            aiDecoderState.isDrawerOpen.toggle()
        }
    }

    @MainActor
    func handleAutoDecodeTrigger() async {
        guard aiDecoderState.isDrawerOpen else { return }
        initializeAiTargetLanguageIfNeeded()
        guard let item = currentItem, currentPayload != nil else { return }
        let slot = aiDecoderState.reportSlotKey(imageId: item.id, targetLanguage: aiDecoderState.targetLanguage)
        if aiDecoderState.reportsByCacheSlot[slot] != nil {
            return
        }
        await runImageDecodePipeline(forceRefresh: false, forceOcr: false)
    }

    @MainActor
    func runImageDecodePipeline(forceRefresh: Bool, forceOcr: Bool) async {
        initializeAiTargetLanguageIfNeeded()
        guard let item = currentItem, let payload = currentPayload else { return }

        aiDecoderState.errorByImageId[item.id] = nil
        let targetLang = aiDecoderState.targetLanguage
        let slot = aiDecoderState.reportSlotKey(imageId: item.id, targetLanguage: targetLang)

        let transcript = await resolveTranscript(item: item, payload: payload, forceOcr: forceOcr)
        guard !Task.isCancelled, let transcript else { return }

        if transcript.isEmpty {
            aiDecoderState.reportsByCacheSlot.removeValue(forKey: slot)
            return
        }

        if payload.isDemoPreview || (!store.settings.ai.enabled && isDemoActive) {
            let demoReport = ReaderImageAiEngine.demoDecodeReport(
                imageKey: item.id,
                filename: item.displayName,
                emailSubject: detail.summary.subject,
                transcript: transcript,
                targetLanguage: targetLang
            )
            aiDecoderState.reportsByCacheSlot[slot] = demoReport
            return
        }

        guard store.settings.ai.enabled else {
            return
        }

        let glossary = ReaderImageAiEngine.activeGlossaryEntries(
            matching: transcript.rawText,
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        let kvKey = ReaderImageAiEngine.cacheKey(
            messageId: item.messageId,
            partId: item.partId,
            ocrText: transcript.rawText,
            targetLanguage: targetLang,
            uiLocale: localeCode,
            glossaryFingerprint: glossary.fingerprint
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: kvKey),
           let cachedReport = ReaderImageAiEngine.decodeCache(cachedJson) {
            guard !Task.isCancelled else { return }
            aiDecoderState.reportsByCacheSlot[slot] = cachedReport
            return
        }

        aiDecoderState.isRunningAi = true
        defer { aiDecoderState.isRunningAi = false }

        do {
            let decodePrompt = ReaderImageAiEngine.buildVisualDecodePrompt(
                filename: item.displayName,
                emailSubject: detail.summary.subject,
                senderName: detail.summary.from.displayLabel,
                ocrTranscript: transcript,
                targetLanguage: targetLang,
                uiLocale: localeCode,
                glossaryEntries: glossary.entries
            )
            let encodedBlocks = ReaderImageAiEngine.encodeSegmentedBlocks(transcript.blocks)
            let glossaryParams = glossary.entries.compactMap { $0.toRpcParam() }

            async let briefTask = store.client.aiDraftReply(
                messageId: detail.summary.id,
                instruction: decodePrompt,
                outputLanguage: targetLang.aiLanguageCode
            )
            async let translateTask = store.client.aiTranslateText(
                subject: item.displayName,
                body: encodedBlocks,
                targetLanguage: targetLang.aiLanguageCode,
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )

            let briefResult = try await briefTask
            let translatedResult = try? await translateTask
            guard !Task.isCancelled else { return }

            let translatedBlocks: [ReaderImageTranslatedBlock]
            if let translatedResult {
                translatedBlocks = ReaderImageAiEngine.parseSegmentedTranslation(
                    translatedResult.translatedBody,
                    sourceBlocks: transcript.blocks
                )
            } else {
                translatedBlocks = transcript.blocks.map {
                    ReaderImageTranslatedBlock(id: $0.id, index: $0.index, originalText: $0.text, translatedText: $0.text)
                }
            }

            let report = ReaderImageAiEngine.parseVisualDecodeResponse(
                briefResult.body,
                ocrTranscript: transcript,
                translatedBlocks: translatedBlocks,
                imageKey: item.id,
                filename: item.displayName,
                targetLanguage: targetLang
            )
            aiDecoderState.reportsByCacheSlot[slot] = report

            if let encoded = ReaderImageAiEngine.encodeCache(ReaderImageAiCacheEnvelope(report: report)) {
                try? await store.client.setTranslationCache(key: kvKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive {
                aiDecoderState.reportsByCacheSlot[slot] = ReaderImageAiEngine.demoDecodeReport(
                    imageKey: item.id,
                    filename: item.displayName,
                    emailSubject: detail.summary.subject,
                    transcript: transcript,
                    targetLanguage: targetLang
                )
            } else {
                aiDecoderState.errorByImageId[item.id] = error.localizedDescription
            }
        }
    }

    @MainActor
    private func resolveTranscript(
        item: ReaderImageItem,
        payload: ReaderLoadedImagePayload,
        forceOcr: Bool
    ) async -> ReaderImageOcrTranscript? {
        if !forceOcr, let existing = aiDecoderState.transcriptsByImageId[item.id] {
            return existing
        }

        if payload.isDemoPreview {
            let demoTranscript = ReaderImageAiEngine.demoOcrTranscript(
                for: item.displayName,
                emailSubject: detail.summary.subject,
                localeCode: localeCode
            )
            aiDecoderState.transcriptsByImageId[item.id] = demoTranscript
            return demoTranscript
        }

        guard let cgImage = extractRotatedCGImage(from: payload.image, degrees: rotationDegrees) else {
            aiDecoderState.errorByImageId[item.id] = ReaderImageGalleryL10n.string(
                "reader_gallery.error.decode_failed",
                localeCode: localeCode
            )
            return nil
        }

        aiDecoderState.isRunningOcr = true
        defer { aiDecoderState.isRunningOcr = false }

        do {
            let recognized = try await ReaderImageAiEngine.recognizeText(from: cgImage)
            guard !Task.isCancelled else { return nil }
            aiDecoderState.transcriptsByImageId[item.id] = recognized
            return recognized
        } catch {
            guard !Task.isCancelled else { return nil }
            aiDecoderState.errorByImageId[item.id] = error.localizedDescription
            return nil
        }
    }

    @MainActor
    func generateVisualReplyDraft() async {
        guard let item = currentItem, let transcript = activeTranscript else { return }
        aiDecoderState.replyErrorMessage = nil

        let chosenLang = aiDecoderState.replyTargetLanguage
        let chosenIntent = aiDecoderState.replyIntent
        let chosenTone = aiDecoderState.replyTone
        let nativeLang = TranslationTargetLanguage.from(code: localeCode)

        if (currentPayload?.isDemoPreview == true) || (!store.settings.ai.enabled && isDemoActive) {
            aiDecoderState.replyDraft = ReaderImageAiEngine.demoReplyDraft(
                filename: item.displayName,
                emailSubject: detail.summary.subject,
                transcript: transcript,
                report: activeReport,
                intent: chosenIntent,
                tone: chosenTone,
                targetLanguage: chosenLang,
                nativeLanguage: nativeLang,
                userNote: aiDecoderState.replyUserNote
            )
            return
        }

        guard store.settings.ai.enabled else { return }

        aiDecoderState.isGeneratingReply = true
        defer { aiDecoderState.isGeneratingReply = false }

        let glossary = ReaderImageAiEngine.activeGlossaryEntries(
            matching: transcript.rawText,
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        let prompt = ReaderImageAiEngine.buildReplyPrompt(
            filename: item.displayName,
            emailSubject: detail.summary.subject,
            senderName: detail.summary.from.displayLabel,
            ocrTranscript: transcript,
            report: activeReport,
            intent: chosenIntent,
            tone: chosenTone,
            targetLanguage: chosenLang,
            nativeLanguage: nativeLang,
            userNote: aiDecoderState.replyUserNote,
            glossaryEntries: glossary.entries
        )

        do {
            let result = try await store.client.aiDraftReply(
                messageId: detail.summary.id,
                instruction: prompt,
                outputLanguage: chosenLang.aiLanguageCode
            )
            guard !Task.isCancelled else { return }

            var parsed = ReaderImageAiEngine.parseReplyDraftResponse(
                rawBody: result.body,
                rawSubject: result.subject,
                ocrText: transcript.rawText,
                fallbackSubject: detail.summary.subject,
                targetLanguage: chosenLang
            )
            if parsed.backTranslation.isEmpty && chosenLang != nativeLang {
                if let back = try? await store.client.aiTranslateText(
                    subject: parsed.subject,
                    body: parsed.body,
                    targetLanguage: nativeLang.aiLanguageCode
                ), !Task.isCancelled {
                    parsed.backTranslation = back.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            guard !Task.isCancelled else { return }
            aiDecoderState.replyDraft = parsed
        } catch {
            guard !Task.isCancelled else { return }
            aiDecoderState.replyErrorMessage = error.localizedDescription
        }
    }

    @MainActor
    func openVisualReplyInCompose() {
        guard let draft = aiDecoderState.replyDraft else { return }
        store.prepareReply(detail: detail, replyAll: false)
        let acctId = detail.summary.accountId.isEmpty ? (store.accounts.first?.id ?? "") : detail.summary.accountId
        let signature = store.signatureForAccount(id: acctId, context: .reply)
        store.composeState.subject = draft.subject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: draft.body, signature: signature)
        store.composeState.suggestedTranslateLanguage = draft.targetLanguage
        aiDecoderState.isReplySheetPresented = false
        openWindow(id: "compose")
        dismiss()
    }

    private func copyTextToPasteboard(_ text: String, feedback: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        feedbackMessage = feedback
        feedbackIsError = false
    }

    private func extractRotatedCGImage(from image: NSImage, degrees: Int) -> CGImage? {
        var rect = NSRect(origin: .zero, size: image.size)
        guard let cgImage = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return nil
        }
        let normalized = ((degrees % 360) + 360) % 360
        guard normalized != 0 else { return cgImage }

        let origW = cgImage.width
        let origH = cgImage.height
        let isQuarter = (normalized % 180) != 0
        let outW = isQuarter ? origH : origW
        let outH = isQuarter ? origW : origH

        guard let ctx = CGContext(
            data: nil,
            width: outW,
            height: outH,
            bitsPerComponent: 8,
            bytesPerRow: outW * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return cgImage
        }

        switch normalized {
        case 90:
            ctx.translateBy(x: 0, y: CGFloat(origW))
            ctx.rotate(by: -CGFloat.pi / 2)
        case 180:
            ctx.translateBy(x: CGFloat(origW), y: CGFloat(origH))
            ctx.rotate(by: CGFloat.pi)
        case 270:
            ctx.translateBy(x: CGFloat(origH), y: 0)
            ctx.rotate(by: CGFloat.pi / 2)
        default:
            break
        }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: origW, height: origH))
        return ctx.makeImage() ?? cgImage
    }
}
