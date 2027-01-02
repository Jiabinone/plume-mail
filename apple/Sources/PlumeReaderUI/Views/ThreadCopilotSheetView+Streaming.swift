import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

@MainActor
private final class ThreadCopilotStreamBuffer {
    var text: String = ""
}

extension ThreadCopilotSheetView {
    // MARK: - Live Streaming Assistant Preview Bubble

    var streamingAssistantCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let streamingLabel = isZh ? "流式生成中…" : "Streaming…"
        let stopLabel = isZh ? "停止" : "Stop"

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(l("thread.copilot.turn.assistant_label"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                headerBadge(
                    text: l("thread.copilot.badge.live_ai"),
                    foreground: palette.accentAi,
                    background: palette.accentAiSoft,
                    border: palette.accentAi.opacity(0.24)
                )
                HStack(spacing: 4) {
                    if reduceMotion {
                        Circle().fill(palette.accentAi).frame(width: 6, height: 6)
                    } else {
                        ProgressView().controlSize(.mini).scaleEffect(0.72)
                    }
                    Text(streamingLabel)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                }

                Spacer(minLength: 0)

                Button {
                    stopActiveStreaming()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 8.5, weight: .bold))
                        Text(stopLabel)
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(palette.accentDangerSoft))
                    .overlay(Capsule().strokeBorder(palette.accentDanger.opacity(0.28), lineWidth: 0.75))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
            }

            if streamingDraftText.isEmpty {
                Text(lf("thread.copilot.thinking", Int64(max(1, nodes.count))))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(streamingDraftText)
                    .plumeFont(PlumeTypography.body)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(14)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.40 : 0.28), lineWidth: 1))
    }

    // MARK: - Live Streaming Orchestration & Non-Stream Fallback

    func runLiveStreamingTurn(
        question: String,
        quickAction: ThreadCopilotQuickAction?,
        priorHistory: [ThreadCopilotTurn],
        prompt: String,
        currentNodes: [ThreadCopilotMessageNode],
        langOption: ThreadCopilotLanguageOption,
        locale: String,
        anchorId: String,
        isDraft: Bool
    ) {
        cancelActiveStreaming(notifyServer: true)
        activeTask?.cancel()

        guard isAiEnabled else {
            runDemoTurn(
                question: question,
                quickAction: quickAction,
                priorHistory: priorHistory,
                currentNodes: currentNodes,
                langOption: langOption,
                locale: locale,
                isDraft: isDraft
            )
            return
        }

        guard !anchorId.isEmpty else {
            isLoading = false
            lastError = l("thread.copilot.error.no_anchor")
            lastFailedQuestion = question
            lastFailedQuickAction = quickAction
            return
        }

        let started = Date()
        let streamId = "copilot-\(UUID().uuidString)"
        let requestToken = UUID()
        let buffer = ThreadCopilotStreamBuffer()
        let apiLang = langOption.apiOutputLanguage(fallbackLocale: locale)

        activeStreamId = streamId
        activeStreamToken = requestToken
        activeStreamStartedAt = started
        activeStreamIsDraft = isDraft
        activeStreamLanguage = langOption
        streamingDraftText = ""
        isStreamingActive = true

        registerCopilotStreamListener(
            streamId: streamId,
            buffer: buffer,
            requestToken: requestToken,
            question: question,
            quickAction: quickAction,
            prompt: prompt,
            currentNodes: currentNodes,
            langOption: langOption,
            apiLang: apiLang,
            anchorId: anchorId,
            isDraft: isDraft,
            started: started
        )

        activeTask = Task { @MainActor in
            do {
                let res = try await store.client.aiDraftReplyStream(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: apiLang,
                    streamId: streamId
                )
                guard !Task.isCancelled, activeStreamToken == requestToken else {
                    QuickReplyAiStreamHub.shared.unregister(streamId: res.streamId)
                    return
                }
                if res.streamId != streamId && activeStreamId == streamId {
                    QuickReplyAiStreamHub.shared.unregister(streamId: streamId)
                    activeStreamId = res.streamId
                    registerCopilotStreamListener(
                        streamId: res.streamId,
                        buffer: buffer,
                        requestToken: requestToken,
                        question: question,
                        quickAction: quickAction,
                        prompt: prompt,
                        currentNodes: currentNodes,
                        langOption: langOption,
                        apiLang: apiLang,
                        anchorId: anchorId,
                        isDraft: isDraft,
                        started: started
                    )
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, activeStreamToken == requestToken else { return }
                QuickReplyAiStreamHub.shared.unregister(streamId: streamId)
                if buffer.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    await fallbackNonStreamingTurn(
                        requestToken: requestToken,
                        question: question,
                        quickAction: quickAction,
                        prompt: prompt,
                        currentNodes: currentNodes,
                        langOption: langOption,
                        apiLang: apiLang,
                        anchorId: anchorId,
                        isDraft: isDraft,
                        started: started
                    )
                } else {
                    finalizeStreamingTurn(
                        text: buffer.text,
                        currentNodes: currentNodes,
                        langOption: langOption,
                        isDraft: isDraft,
                        started: started
                    )
                }
            }
        }
    }

    private func runDemoTurn(
        question: String,
        quickAction: ThreadCopilotQuickAction?,
        priorHistory: [ThreadCopilotTurn],
        currentNodes: [ThreadCopilotMessageNode],
        langOption: ThreadCopilotLanguageOption,
        locale: String,
        isDraft: Bool
    ) {
        activeTask = Task { @MainActor in
            let started = Date()
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            let demoText = ThreadCopilotEngine.generateDemoReply(
                question: question,
                quickAction: quickAction,
                nodes: currentNodes,
                history: priorHistory,
                outputLanguage: langOption,
                localeCode: locale
            )
            turns.append(ThreadCopilotTurn(
                role: .assistant,
                text: demoText,
                citations: ThreadCopilotEngine.parseCitations(in: demoText, nodes: currentNodes),
                outputLanguage: langOption.rawValue,
                isDemoFallback: true,
                latencyMs: max(120, Int(Date().timeIntervalSince(started) * 1000)),
                isDraftSuggestion: isDraft
            ))
            isLoading = false
            persistConversation()
        }
    }

    private func registerCopilotStreamListener(
        streamId activeId: String,
        buffer: ThreadCopilotStreamBuffer,
        requestToken: UUID,
        question: String,
        quickAction: ThreadCopilotQuickAction?,
        prompt: String,
        currentNodes: [ThreadCopilotMessageNode],
        langOption: ThreadCopilotLanguageOption,
        apiLang: String?,
        anchorId: String,
        isDraft: Bool,
        started: Date
    ) {
        QuickReplyAiStreamHub.shared.register(
            streamId: activeId,
            onDelta: { delta in
                guard activeStreamToken == requestToken else { return }
                buffer.text.append(delta)
                streamingDraftText = buffer.text
            },
            onCompleted: { finalBody in
                guard activeStreamToken == requestToken else { return }
                let resolved = (finalBody?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
                    ? (finalBody ?? buffer.text)
                    : buffer.text
                finalizeStreamingTurn(
                    text: resolved,
                    currentNodes: currentNodes,
                    langOption: langOption,
                    isDraft: isDraft,
                    started: started
                )
            },
            onError: { errorMsg, canceled in
                guard activeStreamToken == requestToken else { return }
                let partial = buffer.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if canceled {
                    if !partial.isEmpty {
                        finalizeStreamingTurn(
                            text: partial,
                            currentNodes: currentNodes,
                            langOption: langOption,
                            isDraft: isDraft,
                            started: started
                        )
                    } else {
                        resetStreamingState()
                        isLoading = false
                    }
                    return
                }
                if partial.isEmpty {
                    activeTask = Task { @MainActor in
                        await fallbackNonStreamingTurn(
                            requestToken: requestToken,
                            question: question,
                            quickAction: quickAction,
                            prompt: prompt,
                            currentNodes: currentNodes,
                            langOption: langOption,
                            apiLang: apiLang,
                            anchorId: anchorId,
                            isDraft: isDraft,
                            started: started
                        )
                    }
                } else {
                    finalizeStreamingTurn(
                        text: partial,
                        currentNodes: currentNodes,
                        langOption: langOption,
                        isDraft: isDraft,
                        started: started
                    )
                    lastError = errorMsg
                }
            }
        )
    }

    @MainActor
    private func fallbackNonStreamingTurn(
        requestToken: UUID,
        question: String,
        quickAction: ThreadCopilotQuickAction?,
        prompt: String,
        currentNodes: [ThreadCopilotMessageNode],
        langOption: ThreadCopilotLanguageOption,
        apiLang: String?,
        anchorId: String,
        isDraft: Bool,
        started: Date
    ) async {
        guard activeStreamToken == requestToken else { return }
        isStreamingActive = false
        streamingDraftText = ""
        activeStreamId = nil

        do {
            let result = try await store.client.aiDraftReply(
                messageId: anchorId,
                instruction: prompt,
                outputLanguage: apiLang
            )
            guard !Task.isCancelled, activeStreamToken == requestToken else { return }
            let body = result.body.trimmingCharacters(in: .whitespacesAndNewlines)
            finalizeStreamingTurn(
                text: body,
                currentNodes: currentNodes,
                langOption: langOption,
                isDraft: isDraft,
                started: started
            )
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, activeStreamToken == requestToken else { return }
            resetStreamingState()
            isLoading = false
            lastError = error.localizedDescription
            lastFailedQuestion = question
            lastFailedQuickAction = quickAction
        }
    }

    func stopActiveStreaming() {
        let partial = streamingDraftText.trimmingCharacters(in: .whitespacesAndNewlines)
        let started = activeStreamStartedAt ?? Date()
        let langOption = activeStreamLanguage
        let isDraft = activeStreamIsDraft
        let currentNodes = nodes

        cancelActiveStreaming(notifyServer: true)

        if !partial.isEmpty {
            turns.append(ThreadCopilotTurn(
                role: .assistant,
                text: partial,
                citations: ThreadCopilotEngine.parseCitations(in: partial, nodes: currentNodes),
                outputLanguage: langOption.rawValue,
                isDemoFallback: false,
                latencyMs: Int(Date().timeIntervalSince(started) * 1000),
                isDraftSuggestion: isDraft
            ))
            persistConversation()
        }
        isLoading = false
    }

    func cancelActiveStreaming(notifyServer: Bool) {
        if let sid = activeStreamId {
            QuickReplyAiStreamHub.shared.unregister(streamId: sid)
            if notifyServer {
                Task { [client = store.client, sid] in
                    _ = try? await client.aiCancelStream(streamId: sid)
                }
            }
        }
        resetStreamingState()
    }

    private func finalizeStreamingTurn(
        text: String,
        currentNodes: [ThreadCopilotMessageNode],
        langOption: ThreadCopilotLanguageOption,
        isDraft: Bool,
        started: Date
    ) {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        resetStreamingState()
        isLoading = false
        guard !cleaned.isEmpty else { return }
        turns.append(ThreadCopilotTurn(
            role: .assistant,
            text: cleaned,
            citations: ThreadCopilotEngine.parseCitations(in: cleaned, nodes: currentNodes),
            outputLanguage: langOption.rawValue,
            isDemoFallback: false,
            latencyMs: Int(Date().timeIntervalSince(started) * 1000),
            isDraftSuggestion: isDraft
        ))
        persistConversation()
    }

    private func resetStreamingState() {
        isStreamingActive = false
        streamingDraftText = ""
        activeStreamId = nil
        activeStreamToken = nil
        activeStreamStartedAt = nil
    }
}
