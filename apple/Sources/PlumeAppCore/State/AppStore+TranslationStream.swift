import Foundation
import PlumeClient
import PlumeModels

package struct ActiveTranslateStreamContext: Sendable {
    package let messageId: String
    package let cacheKey: String
    package let originalSubject: String
    package let sourceLanguageCode: String?
    package let targetLanguage: TranslationTargetLanguage
    package let tone: TranslationTone
    package let glossaryParams: [TranslationGlossaryParam]
    package let htmlDocument: PreparedHtmlTranslation?
    package let plainParagraphs: [String]
    package let chunks: [EmailHtmlTranslator.AiSegmentChunk]
    package var currentChunkIndex: Int
    package var rawChunkBuffer: String
    package var translatedSubject: String
    package var translatedSegments: [Int: String]
    package var lastHtmlRenderTime: Date
    package var lastRenderedSegmentCount: Int
    package var forceRefresh: Bool

    package var totalSegments: Int {
        if let htmlDocument {
            return htmlDocument.uniqueTexts.count
        }
        return plainParagraphs.count
    }
}

package extension AppStore {
    func configureTranslationGlossaryForCurrentMode() {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: isDemoMode || launchDemoMode,
            localeCode: effectiveLocaleCode
        )
    }

    func translationCacheKey(
        messageId: String,
        engine: TranslationEngine,
        target: TranslationTargetLanguage,
        tone: TranslationTone? = nil
    ) -> String {
        if engine == .ai {
            configureTranslationGlossaryForCurrentMode()
            let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
            let effectiveTone = tone ?? activeTranslationTone
            return "\(messageId)|\(engine.rawValue)|\(target.rawValue)|\(effectiveTone.rawValue)|\(glossaryFp)"
        }
        return "\(messageId)|\(engine.rawValue)|\(target.rawValue)"
    }

    func setTranslationTone(_ tone: TranslationTone, for detail: MessageDetail?) async {
        activeTranslationTone = tone
        if !isDemoMode && !launchDemoMode {
            UserDefaults.standard.set(tone.rawValue, forKey: "plume.translationTone")
        }
        guard let detail, showTranslationBar else { return }
        await requestTranslation(
            for: detail,
            target: activeTranslationTarget,
            engine: .ai,
            toneOverride: tone
        )
    }

    func applyGlossaryAndRetranslate(for detail: MessageDetail?) async {
        showTranslationGlossarySheet = false
        guard let detail else { return }
        await requestTranslation(
            for: detail,
            target: activeTranslationTarget,
            engine: .ai,
            forceRefresh: true
        )
    }

    func cancelActiveTranslateStream() {
        let activeMessageId = activeTranslateStreamContext?.messageId
        guard let streamId = activeTranslateStreamId else {
            if let activeMessageId {
                TranslationStreamReasoningHub.shared.cancelTranslation(messageId: activeMessageId)
            }
            activeTranslateStreamContext = nil
            streamingTranslatedSegmentCount = 0
            streamingTotalSegmentCount = 0
            return
        }
        if let activeMessageId {
            TranslationStreamReasoningHub.shared.cancelTranslation(messageId: activeMessageId)
        }
        activeTranslateStreamId = nil
        activeTranslateStreamContext = nil
        translationLoading = false
        streamingTranslatedSegmentCount = 0
        streamingTotalSegmentCount = 0
        Task { [client] in
            _ = try? await client.aiCancelStream(streamId: streamId)
        }
    }

    func startStreamingAiTranslation(
        for detail: MessageDetail,
        paragraphs: [String],
        htmlDocument: PreparedHtmlTranslation?,
        detectedSourceId: String?,
        target: TranslationTargetLanguage,
        cacheKey: String,
        forceRefresh: Bool,
        tone: TranslationTone? = nil
    ) async {
        cancelActiveTranslateStream()
        configureTranslationGlossaryForCurrentMode()

        let chunks: [EmailHtmlTranslator.AiSegmentChunk]
        if let htmlDocument {
            chunks = EmailHtmlTranslator.encodeAiSegmentChunks(uniqueTexts: htmlDocument.uniqueTexts)
        } else if !paragraphs.isEmpty {
            chunks = EmailHtmlTranslator.encodeAiSegmentChunks(uniqueTexts: paragraphs)
        } else {
            chunks = [EmailHtmlTranslator.AiSegmentChunk(indices: [], payload: "")]
        }

        let context = ActiveTranslateStreamContext(
            messageId: detail.summary.id,
            cacheKey: cacheKey,
            originalSubject: detail.summary.subject,
            sourceLanguageCode: detectedSourceId,
            targetLanguage: target,
            tone: tone ?? activeTranslationTone,
            glossaryParams: TranslationGlossaryStore.shared.rpcGlossaryParams,
            htmlDocument: htmlDocument,
            plainParagraphs: paragraphs,
            chunks: chunks,
            currentChunkIndex: 0,
            rawChunkBuffer: "",
            translatedSubject: detail.summary.subject,
            translatedSegments: [:],
            lastHtmlRenderTime: .distantPast,
            lastRenderedSegmentCount: 0,
            forceRefresh: forceRefresh
        )

        activeTranslateStreamContext = context
        streamingTotalSegmentCount = context.totalSegments
        streamingTranslatedSegmentCount = 0
        translationLoading = true
        translationError = nil
        pendingSystemTranslation = nil
        TranslationStreamReasoningHub.shared.beginTranslation(
            messageId: detail.summary.id,
            chunkCount: chunks.count
        )

        await launchNextTranslateStreamChunk()
    }

    func launchNextTranslateStreamChunk() async {
        guard var ctx = activeTranslateStreamContext else { return }
        guard selectedMessageId == ctx.messageId else {
            cancelActiveTranslateStream()
            return
        }

        if ctx.currentChunkIndex >= ctx.chunks.count {
            finalizeCompletedTranslateStream(context: ctx)
            return
        }

        let chunk = ctx.chunks[ctx.currentChunkIndex]
        let streamId = UUID().uuidString
        ctx.rawChunkBuffer = ""
        activeTranslateStreamContext = ctx
        activeTranslateStreamId = streamId
        TranslationStreamReasoningHub.shared.bindStream(
            streamId: streamId,
            messageId: ctx.messageId
        )

        do {
            let res = try await client.aiTranslateStream(
                messageId: ctx.messageId,
                subject: ctx.currentChunkIndex == 0 ? ctx.originalSubject : "",
                body: chunk.payload,
                targetLanguage: ctx.targetLanguage.aiLanguageCode,
                tone: ctx.tone,
                glossary: ctx.glossaryParams,
                streamId: streamId,
                forceRefresh: ctx.forceRefresh
            )
            guard activeTranslateStreamId == streamId, selectedMessageId == ctx.messageId else {
                return
            }
            if let cached = res.cached {
                consumeCompletedTranslateChunk(result: cached, fallbackRaw: "")
            } else if res.streamId != streamId {
                activeTranslateStreamId = res.streamId
                TranslationStreamReasoningHub.shared.bindStream(
                    streamId: res.streamId,
                    messageId: ctx.messageId
                )
            }
        } catch {
            guard activeTranslateStreamId == streamId, selectedMessageId == ctx.messageId else {
                return
            }
            TranslationStreamReasoningHub.shared.cancelTranslation(messageId: ctx.messageId)
            activeTranslateStreamId = nil
            activeTranslateStreamContext = nil
            translationLoading = false
            streamingTranslatedSegmentCount = 0
            streamingTotalSegmentCount = 0
            translationError = error.localizedDescription
        }
    }

    func handleTranslateStreamDelta(streamId: String, messageId: String, delta: String) {
        guard activeTranslateStreamId == streamId,
              selectedMessageId == messageId,
              var ctx = activeTranslateStreamContext else {
            return
        }

        TranslationStreamReasoningHub.shared.markTextDelta(
            streamId: streamId,
            messageId: messageId
        )
        ctx.rawChunkBuffer.append(delta)
        let allowedSet: Set<Int>? = ctx.currentChunkIndex < ctx.chunks.count
            ? Set(ctx.chunks[ctx.currentChunkIndex].indices)
            : nil
        let parsed = StreamingTranslationParser.parse(ctx.rawChunkBuffer, allowedIndices: allowedSet)

        if ctx.currentChunkIndex == 0,
           let parsedSubject = parsed.subject?.trimmingCharacters(in: .whitespacesAndNewlines),
           !parsedSubject.isEmpty {
            ctx.translatedSubject = parsedSubject
        }

        for (idx, text) in parsed.segments {
            ctx.translatedSegments[idx] = text
        }

        let total = ctx.totalSegments
        streamingTotalSegmentCount = total
        streamingTranslatedSegmentCount = min(ctx.translatedSegments.count, total)

        let now = Date()
        let shouldRender: Bool
        if ctx.htmlDocument != nil {
            let segmentCountIncreased = ctx.translatedSegments.count > ctx.lastRenderedSegmentCount
            let intervalElapsed = now.timeIntervalSince(ctx.lastHtmlRenderTime) >= 0.35
            shouldRender = (segmentCountIncreased || intervalElapsed)
                && (!ctx.translatedSegments.isEmpty || ctx.translatedSubject != ctx.originalSubject)
        } else {
            shouldRender = !ctx.translatedSegments.isEmpty
                || !parsed.plainBody.isEmpty
                || ctx.translatedSubject != ctx.originalSubject
        }

        if shouldRender {
            ctx.lastHtmlRenderTime = now
            ctx.lastRenderedSegmentCount = ctx.translatedSegments.count
            activeTranslation = buildStreamingTranslationResult(
                context: ctx,
                fallbackPlainBody: parsed.hasSegmentMarkers ? nil : parsed.plainBody
            )
        }

        activeTranslateStreamContext = ctx
    }

    func handleTranslateStreamCompleted(
        streamId: String,
        messageId: String,
        result: AiTranslateResult?
    ) {
        guard activeTranslateStreamId == streamId,
              selectedMessageId == messageId,
              let ctx = activeTranslateStreamContext else {
            return
        }
        consumeCompletedTranslateChunk(result: result, fallbackRaw: ctx.rawChunkBuffer)
    }

    func handleTranslateStreamError(
        streamId: String,
        messageId: String,
        error: String,
        canceled: Bool
    ) {
        guard activeTranslateStreamId == streamId, selectedMessageId == messageId else { return }
        TranslationStreamReasoningHub.shared.cancelTranslation(messageId: messageId)
        activeTranslateStreamId = nil
        activeTranslateStreamContext = nil
        translationLoading = false
        streamingTranslatedSegmentCount = 0
        streamingTotalSegmentCount = 0
        if !canceled {
            translationError = error
        }
    }

    // MARK: - Private Chunk Helpers

    private func consumeCompletedTranslateChunk(result: AiTranslateResult?, fallbackRaw: String) {
        guard var ctx = activeTranslateStreamContext else { return }
        let chunk = ctx.currentChunkIndex < ctx.chunks.count ? ctx.chunks[ctx.currentChunkIndex] : nil
        let allowedSet = chunk.map { Set($0.indices) }

        let finalBodyText: String
        if let result {
            if ctx.currentChunkIndex == 0 {
                let subj = result.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                if !subj.isEmpty {
                    ctx.translatedSubject = subj
                }
            }
            finalBodyText = result.translatedBody
        } else {
            let parsedFallback = StreamingTranslationParser.parse(fallbackRaw, allowedIndices: allowedSet)
            if ctx.currentChunkIndex == 0,
               let subj = parsedFallback.subject?.trimmingCharacters(in: .whitespacesAndNewlines),
               !subj.isEmpty {
                ctx.translatedSubject = subj
            }
            finalBodyText = parsedFallback.plainBody
        }

        let decoded = EmailHtmlTranslator.decodeAiSegmentPayload(finalBodyText, allowedIndices: allowedSet)
        if !decoded.isEmpty {
            for (idx, text) in decoded {
                ctx.translatedSegments[idx] = text
            }
        } else if ctx.htmlDocument == nil,
                  !finalBodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let indices = chunk?.indices, !indices.isEmpty {
            // Fallback when model returned plain paragraphs without [SEG N] prefixes
            let origChunkParagraphs = indices.compactMap { idx in
                idx < ctx.plainParagraphs.count ? ctx.plainParagraphs[idx] : nil
            }
            let paired = EmailTranslationHelper.pairParagraphs(
                originals: origChunkParagraphs,
                translatedBody: finalBodyText
            )
            for (offset, pair) in paired.enumerated() where offset < indices.count {
                if !pair.translated.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ctx.translatedSegments[indices[offset]] = pair.translated
                }
            }
        }

        ctx.lastHtmlRenderTime = Date()
        ctx.lastRenderedSegmentCount = ctx.translatedSegments.count
        streamingTranslatedSegmentCount = min(ctx.translatedSegments.count, ctx.totalSegments)
        activeTranslation = buildStreamingTranslationResult(context: ctx, fallbackPlainBody: nil)

        ctx.currentChunkIndex += 1
        activeTranslateStreamContext = ctx

        if ctx.currentChunkIndex < ctx.chunks.count {
            Task { @MainActor [weak self] in
                await self?.launchNextTranslateStreamChunk()
            }
        } else {
            finalizeCompletedTranslateStream(context: ctx)
        }
    }

    private func finalizeCompletedTranslateStream(context ctx: ActiveTranslateStreamContext) {
        let finalResult = buildStreamingTranslationResult(context: ctx, fallbackPlainBody: nil)
        translationCache[ctx.cacheKey] = finalResult
        persistTranslationCache(key: ctx.cacheKey, result: finalResult)
        TranslationStreamReasoningHub.shared.finishTranslation(messageId: ctx.messageId)

        activeTranslation = finalResult
        activeTranslateStreamId = nil
        activeTranslateStreamContext = nil
        translationLoading = false
        translationError = nil
        streamingTranslatedSegmentCount = ctx.totalSegments
        streamingTotalSegmentCount = ctx.totalSegments
    }

    private func buildStreamingTranslationResult(
        context ctx: ActiveTranslateStreamContext,
        fallbackPlainBody: String?
    ) -> EmailTranslationResult {
        if let htmlDocument = ctx.htmlDocument {
            let translatedHtml = htmlDocument.renderTranslatedHtml(translations: ctx.translatedSegments)
            let bilingualHtml = htmlDocument.renderBilingualHtml(translations: ctx.translatedSegments)
            return EmailTranslationResult(
                messageId: ctx.messageId,
                engine: .ai,
                sourceLanguageCode: ctx.sourceLanguageCode,
                targetLanguage: ctx.targetLanguage,
                translatedSubject: ctx.translatedSubject,
                paragraphs: [],
                translatedHtml: translatedHtml,
                bilingualHtml: bilingualHtml
            )
        }

        let paragraphs: [TranslatedParagraph]
        if !ctx.translatedSegments.isEmpty {
            paragraphs = ctx.plainParagraphs.enumerated().map { idx, original in
                TranslatedParagraph(
                    id: idx,
                    original: original,
                    translated: ctx.translatedSegments[idx] ?? ""
                )
            }
        } else if let fallback = fallbackPlainBody, !fallback.isEmpty {
            paragraphs = EmailTranslationHelper.pairParagraphs(
                originals: ctx.plainParagraphs,
                translatedBody: fallback
            )
        } else {
            paragraphs = ctx.plainParagraphs.enumerated().map { idx, original in
                TranslatedParagraph(id: idx, original: original, translated: "")
            }
        }

        return EmailTranslationResult(
            messageId: ctx.messageId,
            engine: .ai,
            sourceLanguageCode: ctx.sourceLanguageCode,
            targetLanguage: ctx.targetLanguage,
            translatedSubject: ctx.translatedSubject,
            paragraphs: paragraphs
        )
    }
}
