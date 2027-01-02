import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

@MainActor
private final class FocusReplyStreamBuffer {
    var raw: String = ""
}

extension FocusCatchUpAiTriageSheetView {
    // MARK: - Live AI Streaming Preview Banner

    var streamingReplyPreviewBanner: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.72)

                Text(lc("catchup_ai.reply.streaming_badge"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Button {
                    stopStreamingReply()
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: "stop.circle.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text(lc("catchup_ai.reply.stop_stream"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.accentDangerSoft))
                    .overlay(Capsule().strokeBorder(palette.accentDanger.opacity(0.32), lineWidth: 0.75))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
            }

            if streamingReplyPreviewText.isEmpty {
                Text(lc("catchup_ai.reply.streaming_waiting"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            } else {
                ScrollView(.vertical) {
                    Text(streamingReplyPreviewText)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxHeight: 72)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.55 : 0.75)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.32), lineWidth: 1))
    }

    // MARK: - Streaming & Fallback Orchestration

    func triggerReplyGeneration(forceRefresh: Bool) {
        cancelActiveReplyStream(notifyServer: true)
        guard let item = selectedReplyItem else { return }
        let token = UUID()
        replyRequestToken = token
        replyToastText = nil
        replyTask = Task { @MainActor in
            await loadOrGenerateReply(for: item, forceRefresh: forceRefresh, requestToken: token)
        }
    }

    func cancelActiveReplyStream(notifyServer: Bool) {
        if let streamId = activeReplyStreamId {
            QuickReplyAiStreamHub.shared.unregister(streamId: streamId)
            activeReplyStreamId = nil
            if notifyServer {
                Task { _ = try? await store.client.aiCancelStream(streamId: streamId) }
            }
        }
        replyTask?.cancel()
        replyTask = nil
        streamingReplyPreviewText = ""
        isGeneratingReply = false
    }

    func stopStreamingReply() {
        replyRequestToken = UUID()
        cancelActiveReplyStream(notifyServer: true)
        replyToastText = lc("catchup_ai.reply.stream_stopped")
    }

    @MainActor
    func loadOrGenerateReply(
        for item: FocusCatchUpItem,
        forceRefresh: Bool,
        requestToken: UUID
    ) async {
        replyError = nil
        let intent = replyIntent
        let tone = replyTone
        let targetLang = replyTargetLanguage
        let etaSnapshot = etaText
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let cacheKey = FocusCatchUpAiEngine.replyCacheKey(
            item: item,
            intent: intent,
            tone: tone,
            targetLanguage: targetLang,
            uiLocale: localeCode,
            etaText: etaSnapshot,
            glossaryFingerprint: TranslationGlossaryStore.shared.glossaryFingerprint
        )

        if !forceRefresh,
           !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = FocusCatchUpAiEngine.decodeReplyDraft(from: cachedJson),
           (!cached.isDemo || !isAiLive) {
            guard !Task.isCancelled, replyRequestToken == requestToken else { return }
            applyReplyDraft(cached)
            return
        }

        guard !Task.isCancelled, replyRequestToken == requestToken else { return }

        if isAiLive {
            let prompt = FocusCatchUpAiEngine.buildReturnReplyPrompt(
                item: item,
                intent: intent,
                tone: tone,
                targetLanguage: targetLang,
                uiLocale: localeCode,
                etaText: etaSnapshot,
                glossaryEntries: glossaryEntries
            )
            let anchorId = item.matchedSummary?.id ?? store.messages.first?.id ?? item.id
            await startStreamingReply(
                item: item,
                intent: intent,
                tone: tone,
                targetLanguage: targetLang,
                etaSnapshot: etaSnapshot,
                cacheKey: cacheKey,
                anchorId: anchorId,
                prompt: prompt,
                requestToken: requestToken
            )
            return
        }

        applyReplyDraft(
            FocusCatchUpAiEngine.demoReturnReply(
                item: item,
                intent: intent,
                tone: tone,
                targetLanguage: targetLang,
                etaText: etaSnapshot,
                localeCode: localeCode,
                markAsDemo: isDemoActive
            )
        )
    }

    @MainActor
    private func startStreamingReply(
        item: FocusCatchUpItem,
        intent: FocusAiReplyIntent,
        tone: FocusAiReplyTone,
        targetLanguage: TranslationTargetLanguage,
        etaSnapshot: String,
        cacheKey: String,
        anchorId: String,
        prompt: String,
        requestToken: UUID
    ) async {
        let streamId = "focus-catchup-\(UUID().uuidString)"
        let buffer = FocusReplyStreamBuffer()

        isGeneratingReply = true
        activeReplyStreamId = streamId
        streamingReplyPreviewText = ""

        registerReplyStreamListener(
            streamId: streamId,
            buffer: buffer,
            requestToken: requestToken,
            item: item,
            intent: intent,
            tone: tone,
            targetLanguage: targetLanguage,
            etaSnapshot: etaSnapshot,
            cacheKey: cacheKey,
            anchorId: anchorId,
            prompt: prompt
        )

        do {
            let res = try await store.client.aiDraftReplyStream(
                messageId: anchorId,
                instruction: prompt,
                outputLanguage: targetLanguage.aiLanguageCode,
                streamId: streamId
            )
            guard !Task.isCancelled, replyRequestToken == requestToken else {
                QuickReplyAiStreamHub.shared.unregister(streamId: streamId)
                QuickReplyAiStreamHub.shared.unregister(streamId: res.streamId)
                return
            }
            if res.streamId != streamId && activeReplyStreamId == streamId {
                QuickReplyAiStreamHub.shared.unregister(streamId: streamId)
                activeReplyStreamId = res.streamId
                registerReplyStreamListener(
                    streamId: res.streamId,
                    buffer: buffer,
                    requestToken: requestToken,
                    item: item,
                    intent: intent,
                    tone: tone,
                    targetLanguage: targetLanguage,
                    etaSnapshot: etaSnapshot,
                    cacheKey: cacheKey,
                    anchorId: anchorId,
                    prompt: prompt
                )
            }
        } catch is CancellationError {
            QuickReplyAiStreamHub.shared.unregister(streamId: streamId)
            return
        } catch {
            QuickReplyAiStreamHub.shared.unregister(streamId: streamId)
            guard !Task.isCancelled, replyRequestToken == requestToken else { return }
            activeReplyStreamId = nil
            streamingReplyPreviewText = ""
            if buffer.raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                await runNonStreamingReplyFallback(
                    item: item,
                    intent: intent,
                    tone: tone,
                    targetLanguage: targetLanguage,
                    etaSnapshot: etaSnapshot,
                    cacheKey: cacheKey,
                    anchorId: anchorId,
                    prompt: prompt,
                    requestToken: requestToken
                )
            } else {
                finalizeStreamedReply(
                    rawText: buffer.raw,
                    item: item,
                    intent: intent,
                    tone: tone,
                    targetLanguage: targetLanguage,
                    etaSnapshot: etaSnapshot,
                    cacheKey: cacheKey
                )
            }
        }
    }

    @MainActor
    private func registerReplyStreamListener(
        streamId activeId: String,
        buffer: FocusReplyStreamBuffer,
        requestToken: UUID,
        item: FocusCatchUpItem,
        intent: FocusAiReplyIntent,
        tone: FocusAiReplyTone,
        targetLanguage: TranslationTargetLanguage,
        etaSnapshot: String,
        cacheKey: String,
        anchorId: String,
        prompt: String
    ) {
        QuickReplyAiStreamHub.shared.register(
            streamId: activeId,
            onDelta: { delta in
                guard replyRequestToken == requestToken,
                      activeReplyStreamId == activeId else {
                    return
                }
                buffer.raw.append(delta)
                streamingReplyPreviewText = Self.extractLivePreviewText(from: buffer.raw)
            },
            onCompleted: { finalBody in
                guard replyRequestToken == requestToken,
                      activeReplyStreamId == activeId else {
                    return
                }
                activeReplyStreamId = nil
                streamingReplyPreviewText = ""
                let rawFinal = (finalBody?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
                    ? (finalBody ?? buffer.raw)
                    : buffer.raw
                if rawFinal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    replyTask = Task { @MainActor in
                        await runNonStreamingReplyFallback(
                            item: item,
                            intent: intent,
                            tone: tone,
                            targetLanguage: targetLanguage,
                            etaSnapshot: etaSnapshot,
                            cacheKey: cacheKey,
                            anchorId: anchorId,
                            prompt: prompt,
                            requestToken: requestToken
                        )
                    }
                    return
                }
                finalizeStreamedReply(
                    rawText: rawFinal,
                    item: item,
                    intent: intent,
                    tone: tone,
                    targetLanguage: targetLanguage,
                    etaSnapshot: etaSnapshot,
                    cacheKey: cacheKey
                )
            },
            onError: { errorMsg, canceled in
                guard replyRequestToken == requestToken,
                      activeReplyStreamId == activeId else {
                    return
                }
                activeReplyStreamId = nil
                streamingReplyPreviewText = ""
                if canceled {
                    isGeneratingReply = false
                    return
                }
                if buffer.raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    replyTask = Task { @MainActor in
                        await runNonStreamingReplyFallback(
                            item: item,
                            intent: intent,
                            tone: tone,
                            targetLanguage: targetLanguage,
                            etaSnapshot: etaSnapshot,
                            cacheKey: cacheKey,
                            anchorId: anchorId,
                            prompt: prompt,
                            requestToken: requestToken
                        )
                    }
                } else {
                    replyError = isDemoActive ? nil : errorMsg
                    finalizeStreamedReply(
                        rawText: buffer.raw,
                        item: item,
                        intent: intent,
                        tone: tone,
                        targetLanguage: targetLanguage,
                        etaSnapshot: etaSnapshot,
                        cacheKey: cacheKey
                    )
                }
            }
        )
    }

    @MainActor
    private func finalizeStreamedReply(
        rawText: String,
        item: FocusCatchUpItem,
        intent: FocusAiReplyIntent,
        tone: FocusAiReplyTone,
        targetLanguage: TranslationTargetLanguage,
        etaSnapshot: String,
        cacheKey: String
    ) {
        isGeneratingReply = false
        let parsed = FocusCatchUpAiEngine.parseReplyResponse(
            rawText,
            item: item,
            intent: intent,
            tone: tone,
            targetLanguage: targetLanguage,
            uiLocale: localeCode,
            etaText: etaSnapshot
        )
        applyReplyDraft(parsed)
        if !isDemoActive, let encoded = FocusCatchUpAiEngine.encodeReplyDraft(parsed) {
            Task { try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded) }
        }
    }

    @MainActor
    private func runNonStreamingReplyFallback(
        item: FocusCatchUpItem,
        intent: FocusAiReplyIntent,
        tone: FocusAiReplyTone,
        targetLanguage: TranslationTargetLanguage,
        etaSnapshot: String,
        cacheKey: String,
        anchorId: String,
        prompt: String,
        requestToken: UUID
    ) async {
        isGeneratingReply = true
        defer { isGeneratingReply = false }

        do {
            let result = try await store.client.aiDraftReply(
                messageId: anchorId,
                instruction: prompt,
                outputLanguage: targetLanguage.aiLanguageCode
            )
            guard !Task.isCancelled, replyRequestToken == requestToken else { return }
            let parsed = FocusCatchUpAiEngine.parseReplyResponse(
                result.body,
                item: item,
                intent: intent,
                tone: tone,
                targetLanguage: targetLanguage,
                uiLocale: localeCode,
                etaText: etaSnapshot
            )
            applyReplyDraft(parsed)
            if !isDemoActive, let encoded = FocusCatchUpAiEngine.encodeReplyDraft(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return
        } catch {
            guard !Task.isCancelled, replyRequestToken == requestToken else { return }
            replyError = isDemoActive ? nil : error.localizedDescription
        }

        applyReplyDraft(
            FocusCatchUpAiEngine.demoReturnReply(
                item: item,
                intent: intent,
                tone: tone,
                targetLanguage: targetLanguage,
                etaText: etaSnapshot,
                localeCode: localeCode,
                markAsDemo: isDemoActive
            )
        )
    }

    func applyReplyDraft(_ draft: FocusAiReturnReplyDraft) {
        replyDraft = draft
        editedSubject = draft.subject
        editedBody = draft.body
    }

    // MARK: - Live JSON Token Preview Extractor

    static func extractLivePreviewText(from raw: String) -> String {
        if let body = extractPartialJsonStringValue(forKey: "body", in: raw) {
            return body
        }
        if let subject = extractPartialJsonStringValue(forKey: "subject", in: raw) {
            return subject
        }
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            if let nl = cleaned.firstIndex(of: "\n") {
                cleaned = String(cleaned[cleaned.index(after: nl)...])
            }
            cleaned = cleaned.replacingOccurrences(of: "```", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return cleaned
    }

    private static func extractPartialJsonStringValue(forKey key: String, in raw: String) -> String? {
        let token = "\"\(key)\""
        guard let keyRange = raw.range(of: token) else { return nil }
        var idx = keyRange.upperBound
        while idx < raw.endIndex, raw[idx].isWhitespace {
            idx = raw.index(after: idx)
        }
        guard idx < raw.endIndex, raw[idx] == ":" else { return nil }
        idx = raw.index(after: idx)
        while idx < raw.endIndex, raw[idx].isWhitespace {
            idx = raw.index(after: idx)
        }
        guard idx < raw.endIndex, raw[idx] == "\"" else { return nil }
        idx = raw.index(after: idx)

        var output = ""
        var escaping = false
        while idx < raw.endIndex {
            let ch = raw[idx]
            if escaping {
                switch ch {
                case "n": output.append("\n")
                case "r": output.append("\r")
                case "t": output.append("\t")
                case "\"": output.append("\"")
                case "\\": output.append("\\")
                case "/": output.append("/")
                default: output.append(ch)
                }
                escaping = false
            } else if ch == "\\" {
                escaping = true
            } else if ch == "\"" {
                break
            } else {
                output.append(ch)
            }
            idx = raw.index(after: idx)
        }
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
