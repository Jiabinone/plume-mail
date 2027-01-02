import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

extension AttachmentAiStudioSheetView {
    // MARK: - Chunked Bilingual Progress & Footnote Banners

    var chunkProgressBanner: some View {
        let totalCount = max(1, translatingParagraphCount)
        let currentChunk = min(activeChunkIndex + 1, max(1, totalChunks))
        return HStack(spacing: PlumeMetrics.space3) {
            ProgressView(value: Double(translatedParagraphCount), total: Double(totalCount))
                .progressViewStyle(.linear)
                .tint(palette.accentAi)
                .frame(width: 120)

            Text(
                lf(
                    "att_ai.bilingual.chunk_progress",
                    Int64(currentChunk),
                    Int64(max(1, totalChunks)),
                    Int64(translatedParagraphCount),
                    Int64(translatingParagraphCount)
                )
            )
            .plumeFont(PlumeTypography.caption)
            .monospacedDigit()
            .foregroundStyle(palette.inkSecondary)

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                cancelChunkedTranslation(markStopped: true)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "stop.fill").font(.system(size: 9.5, weight: .semibold))
                    Text(l("att_ai.action.stop"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.accentDanger)
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.accentAiSoft.opacity(palette.isDark ? 0.25 : 0.35))
    }

    var chunkStoppedBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "pause.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(
                lf(
                    "att_ai.bilingual.chunk_stopped",
                    Int64(translatedParagraphCount),
                    Int64(translatingParagraphCount)
                )
            )
            .plumeFont(PlumeTypography.caption)
            .monospacedDigit()
            .foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.accentWarningSoft)
    }

    func chunkInlineErrorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
            Spacer(minLength: PlumeMetrics.space2)
            Button(l("att_ai.action.retry")) {
                Task { await loadOrTranslateDocument(forceRefresh: true, autoRunIfMissing: true) }
            }
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.semibold)
            .foregroundStyle(palette.accentPrimary)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.accentDangerSoft)
    }

    var chunkTruncatedFootnoteBanner: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle")
                .font(.system(size: 11, weight: .medium))
            Text(
                lf(
                    "att_ai.bilingual.truncated_note",
                    Int64(AttachmentAiStudioEngine.longDocMaxParagraphs),
                    Int64(AttachmentAiStudioEngine.longDocMaxTotalChars)
                )
            )
            .plumeFont(PlumeTypography.timestamp)
        }
        .foregroundStyle(palette.inkTertiary)
        .padding(.top, 4)
    }

    // MARK: - Progressive Multi-Chunk Execution & Cancellation

    func cancelChunkedTranslation(markStopped: Bool = true) {
        let wasActive = isTranslating || translationTask != nil
        translationTask?.cancel()
        translationTask = nil
        isTranslating = false
        if markStopped && wasActive {
            chunkTranslationStopped = true
        }
    }

    func loadOrTranslateDocument(forceRefresh: Bool, autoRunIfMissing: Bool) async {
        cancelChunkedTranslation(markStopped: false)
        translationError = nil
        chunkTranslationStopped = false

        let lang = translationLanguage.rawValue
        let cacheKey = AttachmentAiStudioEngine.translationCacheKey(itemId: item.id, language: lang)

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = AttachmentAiStudioEngine.decodeBilingualCache(cachedJson),
           !(cached.isDemoFallback && isAiLive) {
            bilingualDoc = cached
            translationFromCache = true
            activeChunkIndex = 0
            totalChunks = 0
            translatedParagraphCount = cached.paragraphs.count
            translatingParagraphCount = cached.paragraphs.count
            chunkTranslationWasTruncated = false
            return
        }

        guard autoRunIfMissing else {
            bilingualDoc = nil
            translationFromCache = false
            activeChunkIndex = 0
            totalChunks = 0
            translatedParagraphCount = 0
            translatingParagraphCount = 0
            chunkTranslationWasTruncated = false
            return
        }

        let plan = AttachmentAiStudioEngine.planChunkedTranslation(extractedText)
        guard !plan.allParagraphs.isEmpty, !plan.chunks.isEmpty else {
            translationError = l("att_ai.error.no_text")
            return
        }

        translatingParagraphCount = plan.allParagraphs.count
        totalChunks = plan.chunks.count
        activeChunkIndex = 0
        translatedParagraphCount = 0
        chunkTranslationWasTruncated = plan.wasTruncated
        translationFromCache = false
        isTranslating = true

        let seededParagraphs = plan.allParagraphs.enumerated().map { idx, text in
            AttachmentBilingualParagraph(index: idx, originalText: text, translatedText: "")
        }
        bilingualDoc = AttachmentBilingualDocument(
            targetLanguage: lang,
            translatedTitle: item.filename,
            paragraphs: seededParagraphs,
            cachedAtTs: Int64(Date().timeIntervalSince1970),
            isDemoFallback: !isAiLive
        )

        let currentItem = item
        let liveMode = isAiLive
        let demoMode = isDemoActive
        let client = store.client

        let task = Task { @MainActor in
            defer {
                if !Task.isCancelled {
                    isTranslating = false
                    translationTask = nil
                }
            }

            if liveMode {
                var resolvedTitle = currentItem.filename
                var workingParagraphs = seededParagraphs

                for chunk in plan.chunks {
                    if Task.isCancelled { break }
                    activeChunkIndex = chunk.chunkIndex

                    do {
                        let encodedBody = AttachmentAiStudioEngine.encodeSegments(chunk.paragraphs)
                        let subjectToTranslate = chunk.chunkIndex == 0 ? currentItem.filename : ""
                        let result = try await client.aiTranslateText(
                            subject: subjectToTranslate,
                            body: encodedBody,
                            targetLanguage: lang
                        )
                        if Task.isCancelled { break }

                        if chunk.chunkIndex == 0 {
                            let trimmed = result.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmed.isEmpty {
                                resolvedTitle = trimmed
                            }
                        }

                        workingParagraphs = AttachmentAiStudioEngine.mergeTranslatedChunk(
                            into: workingParagraphs,
                            chunk: chunk,
                            translatedBody: result.translatedBody
                        )
                        translatedParagraphCount = min(
                            plan.allParagraphs.count,
                            chunk.startParagraphIndex + chunk.paragraphs.count
                        )
                        bilingualDoc = AttachmentBilingualDocument(
                            targetLanguage: lang,
                            translatedTitle: resolvedTitle,
                            paragraphs: workingParagraphs,
                            cachedAtTs: Int64(Date().timeIntervalSince1970),
                            isDemoFallback: false
                        )
                    } catch is CancellationError {
                        break
                    } catch {
                        if Task.isCancelled { break }
                        translationError = lf("att_ai.error.generic", error.localizedDescription)
                        return
                    }
                }

                guard !Task.isCancelled else { return }
                if let finalDoc = bilingualDoc,
                   let encoded = AttachmentAiStudioEngine.encodeBilingualCache(finalDoc) {
                    try? await client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } else if demoMode {
                var resolvedTitle = currentItem.filename
                var workingParagraphs = seededParagraphs

                for chunk in plan.chunks {
                    if Task.isCancelled { break }
                    activeChunkIndex = chunk.chunkIndex

                    try? await Task.sleep(for: .milliseconds(120))
                    if Task.isCancelled { break }

                    let translatedParagraphs: [String] = chunk.paragraphs.map { orig in
                        let miniDoc = AttachmentAiStudioEngine.demoBilingualDocument(
                            for: currentItem,
                            extractedText: orig,
                            targetLanguage: lang
                        )
                        let joined = miniDoc.paragraphs.map(\.translatedText).joined(separator: "\n")
                        return joined.isEmpty ? orig : joined
                    }

                    if chunk.chunkIndex == 0 {
                        let titleDoc = AttachmentAiStudioEngine.demoBilingualDocument(
                            for: currentItem,
                            extractedText: chunk.paragraphs.first ?? currentItem.filename,
                            targetLanguage: lang
                        )
                        if !titleDoc.translatedTitle.isEmpty {
                            resolvedTitle = titleDoc.translatedTitle
                        }
                    }

                    let encodedDemoChunk = AttachmentAiStudioEngine.encodeSegments(translatedParagraphs)
                    workingParagraphs = AttachmentAiStudioEngine.mergeTranslatedChunk(
                        into: workingParagraphs,
                        chunk: chunk,
                        translatedBody: encodedDemoChunk
                    )
                    translatedParagraphCount = min(
                        plan.allParagraphs.count,
                        chunk.startParagraphIndex + chunk.paragraphs.count
                    )
                    bilingualDoc = AttachmentBilingualDocument(
                        targetLanguage: lang,
                        translatedTitle: resolvedTitle,
                        paragraphs: workingParagraphs,
                        cachedAtTs: Int64(Date().timeIntervalSince1970),
                        isDemoFallback: true
                    )
                }

                guard !Task.isCancelled else { return }
                if let finalDoc = bilingualDoc,
                   let encoded = AttachmentAiStudioEngine.encodeBilingualCache(finalDoc) {
                    try? await client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            }
        }

        translationTask = task
        await task.value
    }
}
