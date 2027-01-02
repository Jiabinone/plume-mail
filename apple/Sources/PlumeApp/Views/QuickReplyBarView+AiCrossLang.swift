import Foundation
import PlumeAppCore
import PlumeComposeKit
import PlumeComposeUI
import PlumeModels
import SwiftUI

extension QuickReplyBarView {
    // MARK: - Environment & Capabilities

    var isCrossLangDemoMode: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var isCrossLangAiEnabled: Bool {
        store.settings.ai.enabled
    }

    var isCrossLangCloudBlockedByPrivacy: Bool {
        store.composeTranslateLocalOnly && isCrossLangAiEnabled && !store.settings.ai.isLocalEndpoint
    }

    var userNativeCrossLangLanguage: TranslationTargetLanguage {
        QuickReplyCrossLangEngine.resolveUserNativeLanguage(localeCode: store.effectiveLocaleCode)
    }

    var shouldShowBackTranslationStrip: Bool {
        crossLangState.lastResult != nil
            || crossLangState.isBackTranslating
            || (crossLangState.backTranslationError?.isEmpty == false)
    }

    // MARK: - Mounted Views

    var collapsedCrossLangChip: some View {
        let langName = crossLangState.detectedSenderLanguage.nativeName
        let shape = Capsule()
        return Button {
            expandAndFocus(consumeLaunchFlag: false)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .semibold))
                Text(QuickReplyCrossLangL10n.format(
                    "quick_reply.ai.collapsed_badge",
                    localeCode: store.effectiveLocaleCode,
                    langName
                ))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .lineLimit(1)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(shape.fill(palette.accentAiSoft))
            .overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .help(QuickReplyCrossLangL10n.format(
            "quick_reply.ai.collapsed_badge_help",
            localeCode: store.effectiveLocaleCode,
            langName
        ))
    }

    var quickReplyAiAssistantBar: some View {
        let hasText = !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return QuickReplyAiAssistantBarView(
            state: crossLangState,
            hasDraftText: hasText,
            localeCode: store.effectiveLocaleCode,
            onSelectTargetLanguage: { lang in
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    crossLangState.selectedTargetLanguage = lang
                    crossLangState.errorMessage = nil
                }
            },
            onMatchSenderLanguage: {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    crossLangState.selectedTargetLanguage = crossLangState.detectedSenderLanguage
                    crossLangState.errorMessage = nil
                }
            },
            onSelectTone: { tone in
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    crossLangState.selectedTone = tone
                }
            },
            onGenerateDraft: {
                runQuickReplyAiDraft(intent: nil, translateOnly: false)
            },
            onTranslateDraftOnly: {
                runQuickReplyAiDraft(intent: nil, translateOnly: true)
            },
            onTriggerIntentPreset: { preset in
                runQuickReplyAiDraft(intent: preset, translateOnly: false)
            },
            onRestoreOriginalNote: {
                restoreOriginalQuickReplyNote()
            },
            onDismissError: {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    crossLangState.errorMessage = nil
                }
            },
            onCancelGeneration: {
                cancelQuickReplyAiGeneration()
            }
        )
    }

    @ViewBuilder
    var quickReplyBackTranslationStrip: some View {
        if shouldShowBackTranslationStrip {
            QuickReplyBackTranslationStripView(
                result: crossLangState.lastResult,
                isBackTranslating: crossLangState.isBackTranslating,
                backTranslationError: crossLangState.backTranslationError,
                isCollapsed: crossLangState.isBackTranslationCollapsed,
                targetLanguage: crossLangState.selectedTargetLanguage,
                userNativeLanguage: userNativeCrossLangLanguage,
                localeCode: store.effectiveLocaleCode,
                onToggleCollapse: {
                    crossLangState.isBackTranslationCollapsed.toggle()
                },
                onRegenerateWithTone: { newTone in
                    regenerateWithTone(newTone)
                },
                onRestoreOriginalNote: {
                    restoreOriginalQuickReplyNote()
                },
                onRetryBackTranslation: {
                    retryQuickReplyBackTranslation()
                },
                onHideStrip: {
                    crossLangState.lastResult = nil
                    crossLangState.isBackTranslating = false
                    crossLangState.backTranslationError = nil
                }
            )
            .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
        }
    }

    // MARK: - Lifecycle & Reset

    func syncCrossLangForCurrentMessage() {
        crossLangTask?.cancel()
        crossLangTask = nil
        unregisterActiveQuickReplyStream(cancelRemote: true)
        let detected = QuickReplyCrossLangEngine.detectSenderLanguage(
            for: detail,
            fallbackUI: store.effectiveLocaleCode
        )
        crossLangState.reset(forDetectedSenderLanguage: detected)
    }

    func resetCrossLangAfterSend() {
        crossLangTask?.cancel()
        crossLangTask = nil
        unregisterActiveQuickReplyStream(cancelRemote: true)
        crossLangState.isGenerating = false
        crossLangState.isStreaming = false
        crossLangState.activeStreamId = nil
        crossLangState.isBackTranslating = false
        crossLangState.errorMessage = nil
        crossLangState.backTranslationError = nil
        crossLangState.lastResult = nil
        crossLangState.originalNoteSnapshot = nil
        crossLangState.lastIntentPreset = nil
        crossLangState.lastWasTranslateOnly = false
        crossLangState.activeRequestToken = nil
    }

    func cancelQuickReplyAiGeneration() {
        crossLangTask?.cancel()
        crossLangTask = nil
        unregisterActiveQuickReplyStream(cancelRemote: true)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            crossLangState.isGenerating = false
            crossLangState.isStreaming = false
            crossLangState.activeStreamId = nil
            crossLangState.activeRequestToken = nil
        }
    }

    func unregisterActiveQuickReplyStream(cancelRemote: Bool) {
        guard let streamId = crossLangState.activeStreamId else { return }
        QuickReplyAiStreamHub.shared.unregister(streamId: streamId)
        crossLangState.activeStreamId = nil
        if cancelRemote {
            let client = store.client
            Task { _ = try? await client.aiCancelStream(streamId: streamId) }
        }
    }

    // MARK: - AI Orchestration

    func runQuickReplyAiDraft(
        intent: QuickReplyAiIntentPreset?,
        translateOnly: Bool,
        overrideTone: QuickReplyAiTone? = nil,
        useSavedSnapshotAsSource: Bool = false
    ) {
        let locale = store.effectiveLocaleCode
        if let overrideTone {
            crossLangState.selectedTone = overrideTone
        }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: isCrossLangDemoMode,
            localeCode: locale
        )

        let rawSource: String = useSavedSnapshotAsSource
            ? (crossLangState.originalNoteSnapshot ?? "")
            : draftText
        let trimmedSource = rawSource.trimmingCharacters(in: .whitespacesAndNewlines)

        if translateOnly && trimmedSource.isEmpty {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                crossLangState.errorMessage = QuickReplyCrossLangL10n.string(
                    "quick_reply.ai.error.empty_translate",
                    localeCode: locale
                )
            }
            return
        }

        if isCrossLangCloudBlockedByPrivacy {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                crossLangState.errorMessage = QuickReplyCrossLangL10n.string(
                    "quick_reply.ai.error.local_only",
                    localeCode: locale
                )
            }
            return
        }

        if !isCrossLangAiEnabled && !isCrossLangDemoMode {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                crossLangState.errorMessage = QuickReplyCrossLangL10n.string(
                    "quick_reply.ai.error.not_configured",
                    localeCode: locale
                )
            }
            return
        }

        crossLangTask?.cancel()
        crossLangTask = nil
        unregisterActiveQuickReplyStream(cancelRemote: true)
        let requestToken = UUID()
        let targetMessageId = messageId
        let targetLang = crossLangState.selectedTargetLanguage
        let senderLang = crossLangState.detectedSenderLanguage
        let tone = crossLangState.selectedTone
        let nativeLang = userNativeCrossLangLanguage
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        crossLangState.activeRequestToken = requestToken
        crossLangState.originalNoteSnapshot = rawSource
        crossLangState.lastIntentPreset = intent
        crossLangState.lastWasTranslateOnly = translateOnly

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            crossLangState.isGenerating = true
            crossLangState.isStreaming = !translateOnly
            crossLangState.activeStreamId = nil
            crossLangState.isBackTranslating = false
            crossLangState.isBackTranslationCollapsed = false
            crossLangState.errorMessage = nil
            crossLangState.backTranslationError = nil
        }

        if !isCrossLangAiEnabled && isCrossLangDemoMode {
            let demoResult = QuickReplyCrossLangEngine.demoGenerateReply(
                detail: detail,
                userNote: rawSource,
                intent: intent,
                targetLanguage: targetLang,
                tone: tone,
                userNativeLanguage: nativeLang,
                detectedSenderLanguage: senderLang,
                translateOnly: translateOnly
            )
            let chunks = Self.splitStreamingChunks(demoResult.generatedBody, targetChunkCount: 9)
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                draftBinding.wrappedValue = ""
                crossLangState.lastResult = nil
            }
            if !isExpanded {
                expandAndFocus(consumeLaunchFlag: false)
            }
            crossLangTask = Task { @MainActor in
                for chunk in chunks {
                    try? await Task.sleep(for: .milliseconds(35))
                    guard !Task.isCancelled,
                          crossLangState.activeRequestToken == requestToken,
                          store.selectedMessageId == targetMessageId else {
                        return
                    }
                    draftBinding.wrappedValue.append(chunk)
                }
                guard !Task.isCancelled,
                      crossLangState.activeRequestToken == requestToken,
                      store.selectedMessageId == targetMessageId else {
                    return
                }
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    draftBinding.wrappedValue = demoResult.generatedBody
                    crossLangState.isGenerating = false
                    crossLangState.isStreaming = false
                    crossLangState.activeStreamId = nil
                    crossLangState.lastResult = demoResult
                }
            }
            return
        }

        let currentDetail = detail
        if translateOnly {
            crossLangTask = Task {
                do {
                    let directive = QuickReplyCrossLangEngine.buildTranslateDirective(
                        targetLanguage: targetLang,
                        tone: tone,
                        glossaryParams: glossaryParams
                    )
                    let res = try await store.client.aiTranslateText(
                        subject: "",
                        body: rawSource,
                        targetLanguage: directive
                    )
                    let generatedRaw = res.translatedBody

                    guard !Task.isCancelled,
                          crossLangState.activeRequestToken == requestToken,
                          store.selectedMessageId == targetMessageId else {
                        return
                    }

                    await finalizeQuickReplyGeneration(
                        rawGenerated: generatedRaw,
                        trimmedSource: trimmedSource,
                        rawSource: rawSource,
                        targetLang: targetLang,
                        senderLang: senderLang,
                        tone: tone,
                        nativeLang: nativeLang,
                        intent: intent,
                        translateOnly: true,
                        requestToken: requestToken,
                        targetMessageId: targetMessageId
                    )
                } catch is CancellationError {
                    return
                } catch {
                    guard !Task.isCancelled,
                          crossLangState.activeRequestToken == requestToken,
                          store.selectedMessageId == targetMessageId else {
                        return
                    }
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        crossLangState.isGenerating = false
                        crossLangState.isStreaming = false
                        crossLangState.activeStreamId = nil
                        crossLangState.errorMessage = QuickReplyCrossLangL10n.format(
                            "quick_reply.ai.error.failed",
                            localeCode: locale,
                            error.localizedDescription
                        )
                    }
                }
            }
            return
        }

        let streamId = "qr-\(UUID().uuidString)"
        let instruction = QuickReplyCrossLangEngine.buildDraftInstruction(
            userNote: rawSource,
            intent: intent,
            targetLanguage: targetLang,
            tone: tone,
            glossaryParams: glossaryParams
        )
        let buffer = QuickReplyStreamBuffer()

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            crossLangState.activeStreamId = streamId
            crossLangState.lastResult = nil
            draftBinding.wrappedValue = ""
        }
        if !isExpanded {
            expandAndFocus(consumeLaunchFlag: false)
        }

        registerQuickReplyStreamListener(
            streamId: streamId,
            buffer: buffer,
            requestToken: requestToken,
            targetMessageId: targetMessageId,
            trimmedSource: trimmedSource,
            rawSource: rawSource,
            targetLang: targetLang,
            senderLang: senderLang,
            tone: tone,
            nativeLang: nativeLang,
            intent: intent,
            locale: locale
        )

        crossLangTask = Task { @MainActor in
            do {
                let res = try await store.client.aiDraftReplyStream(
                    messageId: currentDetail.summary.id,
                    instruction: instruction,
                    outputLanguage: targetLang.aiLanguageCode,
                    streamId: streamId
                )
                guard !Task.isCancelled,
                      crossLangState.activeRequestToken == requestToken,
                      store.selectedMessageId == targetMessageId else {
                    QuickReplyAiStreamHub.shared.unregister(streamId: res.streamId)
                    return
                }
                if res.streamId != streamId && crossLangState.activeStreamId == streamId {
                    QuickReplyAiStreamHub.shared.unregister(streamId: streamId)
                    crossLangState.activeStreamId = res.streamId
                    registerQuickReplyStreamListener(
                        streamId: res.streamId,
                        buffer: buffer,
                        requestToken: requestToken,
                        targetMessageId: targetMessageId,
                        trimmedSource: trimmedSource,
                        rawSource: rawSource,
                        targetLang: targetLang,
                        senderLang: senderLang,
                        tone: tone,
                        nativeLang: nativeLang,
                        intent: intent,
                        locale: locale
                    )
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled,
                      crossLangState.activeRequestToken == requestToken,
                      store.selectedMessageId == targetMessageId else {
                    return
                }
                QuickReplyAiStreamHub.shared.unregister(streamId: streamId)
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    crossLangState.isGenerating = false
                    crossLangState.isStreaming = false
                    crossLangState.activeStreamId = nil
                    crossLangState.errorMessage = QuickReplyCrossLangL10n.format(
                        "quick_reply.ai.error.failed",
                        localeCode: locale,
                        error.localizedDescription
                    )
                }
            }
        }
    }

    private func registerQuickReplyStreamListener(
        streamId activeId: String,
        buffer: QuickReplyStreamBuffer,
        requestToken: UUID,
        targetMessageId: String,
        trimmedSource: String,
        rawSource: String,
        targetLang: TranslationTargetLanguage,
        senderLang: TranslationTargetLanguage,
        tone: QuickReplyAiTone,
        nativeLang: TranslationTargetLanguage,
        intent: QuickReplyAiIntentPreset?,
        locale: String
    ) {
        QuickReplyAiStreamHub.shared.register(
            streamId: activeId,
            onDelta: { delta in
                guard crossLangState.activeRequestToken == requestToken,
                      crossLangState.activeStreamId == activeId,
                      store.selectedMessageId == targetMessageId else {
                    return
                }
                buffer.raw.append(delta)
                draftBinding.wrappedValue = buffer.raw
                if !isExpanded {
                    expandAndFocus(consumeLaunchFlag: false)
                }
            },
            onCompleted: { finalBody in
                guard crossLangState.activeRequestToken == requestToken,
                      crossLangState.activeStreamId == activeId,
                      store.selectedMessageId == targetMessageId else {
                    return
                }
                crossLangState.activeStreamId = nil
                let rawFinal = (finalBody?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
                    ? (finalBody ?? buffer.raw)
                    : buffer.raw
                crossLangTask = Task { @MainActor in
                    await finalizeQuickReplyGeneration(
                        rawGenerated: rawFinal,
                        trimmedSource: trimmedSource,
                        rawSource: rawSource,
                        targetLang: targetLang,
                        senderLang: senderLang,
                        tone: tone,
                        nativeLang: nativeLang,
                        intent: intent,
                        translateOnly: false,
                        requestToken: requestToken,
                        targetMessageId: targetMessageId
                    )
                }
            },
            onError: { error, canceled in
                guard crossLangState.activeRequestToken == requestToken,
                      crossLangState.activeStreamId == activeId,
                      store.selectedMessageId == targetMessageId else {
                    return
                }
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    crossLangState.isGenerating = false
                    crossLangState.isStreaming = false
                    crossLangState.activeStreamId = nil
                    if !canceled {
                        crossLangState.errorMessage = QuickReplyCrossLangL10n.format(
                            "quick_reply.ai.error.failed",
                            localeCode: locale,
                            error
                        )
                    }
                }
            }
        )
    }

    private func finalizeQuickReplyGeneration(
        rawGenerated: String,
        trimmedSource: String,
        rawSource: String,
        targetLang: TranslationTargetLanguage,
        senderLang: TranslationTargetLanguage,
        tone: QuickReplyAiTone,
        nativeLang: TranslationTargetLanguage,
        intent: QuickReplyAiIntentPreset?,
        translateOnly: Bool,
        requestToken: UUID,
        targetMessageId: String
    ) async {
        let cleanedBody = sanitizeGeneratedReplyBody(rawGenerated)
        let factCheck = QuickReplyCrossLangEngine.verifyFactualIntegrity(
            sourceNote: trimmedSource,
            generatedReply: cleanedBody
        )

        let initialResult = QuickReplyCrossLangResult(
            targetLanguage: targetLang,
            senderLanguage: senderLang,
            matchesSenderLanguage: targetLang == senderLang,
            tone: tone,
            generatedBody: cleanedBody,
            backTranslatedBody: nil,
            backTranslationLanguage: nativeLang,
            factCheck: factCheck,
            isDemo: false,
            originalNoteSnapshot: rawSource,
            intentPreset: intent,
            wasTranslateOnly: translateOnly
        )

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            draftBinding.wrappedValue = cleanedBody
            crossLangState.isGenerating = false
            crossLangState.isStreaming = false
            crossLangState.activeStreamId = nil
            crossLangState.lastResult = initialResult
        }

        if !isExpanded {
            expandAndFocus(consumeLaunchFlag: false)
        }

        if targetLang != nativeLang && !cleanedBody.isEmpty {
            await performBackTranslation(
                for: initialResult,
                requestToken: requestToken,
                targetMessageId: targetMessageId
            )
        }
    }

    private func performBackTranslation(
        for baseResult: QuickReplyCrossLangResult,
        requestToken: UUID,
        targetMessageId: String
    ) async {
        let locale = store.effectiveLocaleCode
        let nativeLang = baseResult.backTranslationLanguage
        let directive = QuickReplyCrossLangEngine.buildBackTranslateDirective(nativeLanguage: nativeLang)

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            crossLangState.isBackTranslating = true
            crossLangState.backTranslationError = nil
        }

        do {
            let res = try await store.client.aiTranslateText(
                subject: "",
                body: baseResult.generatedBody,
                targetLanguage: directive
            )
            guard !Task.isCancelled,
                  crossLangState.activeRequestToken == requestToken,
                  store.selectedMessageId == targetMessageId else {
                return
            }

            let updatedResult = QuickReplyCrossLangResult(
                targetLanguage: baseResult.targetLanguage,
                senderLanguage: baseResult.senderLanguage,
                matchesSenderLanguage: baseResult.matchesSenderLanguage,
                tone: baseResult.tone,
                generatedBody: baseResult.generatedBody,
                backTranslatedBody: res.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines),
                backTranslationLanguage: nativeLang,
                factCheck: baseResult.factCheck,
                isDemo: baseResult.isDemo,
                originalNoteSnapshot: baseResult.originalNoteSnapshot,
                intentPreset: baseResult.intentPreset,
                wasTranslateOnly: baseResult.wasTranslateOnly
            )

            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                crossLangState.isBackTranslating = false
                crossLangState.backTranslationError = nil
                crossLangState.lastResult = updatedResult
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled,
                  crossLangState.activeRequestToken == requestToken,
                  store.selectedMessageId == targetMessageId else {
                return
            }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                crossLangState.isBackTranslating = false
                crossLangState.backTranslationError = QuickReplyCrossLangL10n.format(
                    "quick_reply.ai.error.back_failed",
                    localeCode: locale,
                    error.localizedDescription
                )
            }
        }
    }

    func regenerateWithTone(_ tone: QuickReplyAiTone) {
        let savedIntent = crossLangState.lastResult?.intentPreset ?? crossLangState.lastIntentPreset
        let savedTranslateOnly = crossLangState.lastResult?.wasTranslateOnly ?? crossLangState.lastWasTranslateOnly
        let hasSavedSnapshot = !(crossLangState.originalNoteSnapshot?
            .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        runQuickReplyAiDraft(
            intent: savedIntent,
            translateOnly: savedTranslateOnly && hasSavedSnapshot,
            overrideTone: tone,
            useSavedSnapshotAsSource: hasSavedSnapshot || savedIntent != nil
        )
    }

    func retryQuickReplyBackTranslation() {
        guard let currentResult = crossLangState.lastResult,
              isCrossLangAiEnabled,
              !isCrossLangCloudBlockedByPrivacy else {
            return
        }
        crossLangTask?.cancel()
        let requestToken = UUID()
        let targetMessageId = messageId
        crossLangState.activeRequestToken = requestToken
        crossLangTask = Task {
            await performBackTranslation(
                for: currentResult,
                requestToken: requestToken,
                targetMessageId: targetMessageId
            )
        }
    }

    func restoreOriginalQuickReplyNote() {
        crossLangTask?.cancel()
        crossLangTask = nil
        unregisterActiveQuickReplyStream(cancelRemote: true)
        let snapshot = crossLangState.originalNoteSnapshot
            ?? crossLangState.lastResult?.originalNoteSnapshot
            ?? ""
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            draftBinding.wrappedValue = snapshot
            crossLangState.isGenerating = false
            crossLangState.isStreaming = false
            crossLangState.activeStreamId = nil
            crossLangState.isBackTranslating = false
            crossLangState.errorMessage = nil
            crossLangState.backTranslationError = nil
            crossLangState.lastResult = nil
            crossLangState.originalNoteSnapshot = nil
            crossLangState.activeRequestToken = nil
        }
    }

    private static func splitStreamingChunks(_ text: String, targetChunkCount: Int) -> [String] {
        guard !text.isEmpty else { return [] }
        let chars = Array(text)
        let chunkSize = max(1, (chars.count + targetChunkCount - 1) / max(1, targetChunkCount))
        var chunks: [String] = []
        var index = 0
        while index < chars.count {
            let end = min(chars.count, index + chunkSize)
            chunks.append(String(chars[index..<end]))
            index = end
        }
        return chunks
    }

    private func sanitizeGeneratedReplyBody(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            let lines = text.components(separatedBy: .newlines)
            if lines.count >= 2 {
                let droppedFirst = lines.dropFirst()
                let trimmedLines = (droppedFirst.last?.trimmingCharacters(in: .whitespaces) == "```")
                    ? Array(droppedFirst.dropLast())
                    : Array(droppedFirst)
                text = trimmedLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return text
    }
}

@MainActor
private final class QuickReplyStreamBuffer {
    var raw: String = ""
}
