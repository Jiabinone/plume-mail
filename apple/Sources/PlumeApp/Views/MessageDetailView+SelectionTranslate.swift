import AppKit
import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import PlumeReaderUI
import SwiftUI

/// Encapsulated per-view state for Reader Selection Instant Translate & Contextual AI Explain Studio,
/// keeping `MessageDetailView.swift` minimal while isolating task cancellation and stale-response guards.
struct SelectionTranslateViewState {
    var selection: ReaderTextSelection? = nil
    var presentation: SelectionAssistPresentation = .hidden
    var mode: SelectionAssistMode = .translate
    var targetLanguage: TranslationTargetLanguage = .zhHans
    var loadState: SelectionAssistLoadState = .idle
    var requestNonce: Int = 0
    var activeTask: Task<Void, Never>? = nil
    var expandedCardHeight: CGFloat = 360
}

extension MessageDetailView {
    // MARK: - Lifecycle & Selection Bridge

    func resetSelectionTranslateState() {
        selectionAssist.activeTask?.cancel()
        selectionAssist.activeTask = nil
        selectionAssist.requestNonce += 1
        selectionAssist.selection = nil
        selectionAssist.presentation = .hidden
        selectionAssist.loadState = .idle
    }

    func handleWebViewSelectionChange(_ rawSelection: ReaderTextSelection?, for detail: MessageDetail) {
        guard let rawSelection else {
            // Preserve an expanded studio card so clicking/copying inside it never dismisses the result.
            if selectionAssist.presentation == .compactBar {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    selectionAssist.selection = nil
                    selectionAssist.presentation = .hidden
                    selectionAssist.loadState = .idle
                }
            }
            return
        }

        let enriched = rawSelection.withSourceMessageId(detail.summary.id)
        if selectionAssist.selection?.text == enriched.text,
           selectionAssist.selection?.sourceMessageId == enriched.sourceMessageId,
           selectionAssist.presentation != .hidden {
            return
        }

        selectionAssist.activeTask?.cancel()
        selectionAssist.activeTask = nil
        selectionAssist.requestNonce += 1

        let inferredTarget = SelectionTranslateEngine.inferTargetLanguage(
            for: enriched.text,
            preferredSettingCode: store.settings.ai.targetLanguage,
            uiLocaleCode: store.effectiveLocaleCode
        )

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            selectionAssist.selection = enriched
            selectionAssist.targetLanguage = inferredTarget
            selectionAssist.loadState = .idle
            selectionAssist.presentation = .compactBar
        }
    }

    // MARK: - Floating Overlay & `⌥⌘L` Keyboard Trigger

    @ViewBuilder
    func selectionTranslateOverlay(_ detail: MessageDetail) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                // Hidden keyboard trigger (`⌥⌘L`) for plain-text emails and keyboard-first workflows.
                Button("") {
                    triggerSelectionAssistShortcut(for: detail)
                }
                .keyboardShortcut("l", modifiers: [.option, .command])
                .opacity(0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

                if let activeSelection = selectionAssist.selection,
                   selectionAssist.presentation != .hidden,
                   geo.size.width > 0,
                   geo.size.height > 0 {
                    anchoredSelectionPopover(
                        detail: detail,
                        activeSelection: activeSelection,
                        viewportSize: geo.size
                    )
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .animation(
            PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
            value: selectionAssist.presentation
        )
        .animation(
            PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
            value: selectionAssist.selection
        )
    }

    @ViewBuilder
    private func anchoredSelectionPopover(
        detail: MessageDetail,
        activeSelection: ReaderTextSelection,
        viewportSize: CGSize
    ) -> some View {
        let emailExcerpt = String(detail.textBody.prefix(1500))
        let popover = SelectionTranslatePopoverView(
            selection: activeSelection,
            presentation: selectionAssist.presentation,
            mode: selectionAssist.mode,
            targetLanguage: selectionAssist.targetLanguage,
            loadState: selectionAssist.loadState,
            localeCode: store.effectiveLocaleCode,
            canReply: !isDraftDetail(detail),
            store: store,
            emailSubject: detail.summary.subject,
            senderLabel: detail.summary.from.displayLabel,
            emailExcerpt: emailExcerpt,
            onSelectMode: { chosenMode in
                runSelectionAssist(mode: chosenMode, detail: detail, forceRefresh: false)
            },
            onSelectTargetLanguage: { newTarget in
                selectionAssist.targetLanguage = newTarget
                runSelectionAssist(mode: selectionAssist.mode, detail: detail, forceRefresh: false)
            },
            onCopySource: {
                store.copyWithToast(
                    value: activeSelection.text,
                    label: SelectionTranslateL10n.string(
                        "selection_assist.toast.copied_source",
                        localeCode: store.effectiveLocaleCode
                    )
                )
                dismissSelectionTranslateOverlay()
            },
            onCopyTranslation: { translation in
                store.copyWithToast(
                    value: translation,
                    label: SelectionTranslateL10n.string(
                        "selection_assist.toast.copied_translation",
                        localeCode: store.effectiveLocaleCode
                    )
                )
            },
            onCopyBilingual: { translation in
                let formatted = SelectionTranslateEngine.formatBilingualCopy(
                    original: activeSelection.text,
                    translation: translation,
                    localeCode: store.effectiveLocaleCode
                )
                store.copyWithToast(
                    value: formatted,
                    label: SelectionTranslateL10n.string(
                        "selection_assist.toast.copied_bilingual",
                        localeCode: store.effectiveLocaleCode
                    )
                )
            },
            onQuoteAndReply: { translation, suggestedAngle in
                quoteSelectionIntoReply(
                    detail: detail,
                    selection: activeSelection,
                    translation: translation,
                    suggestedAngle: suggestedAngle
                )
            },
            onRegenerate: {
                runSelectionAssist(mode: selectionAssist.mode, detail: detail, forceRefresh: true)
            },
            onOpenAiSettings: {
                store.selectedSettingsTab = .ai
                openSettings()
            },
            onDismiss: {
                dismissSelectionTranslateOverlay()
            },
            onRetranslateEmailWithGlossary: {
                Task { @MainActor in
                    await store.applyGlossaryAndRetranslate(for: detail)
                }
            }
        )

        let margin: CGFloat = 16
        let anchorX = CGFloat(activeSelection.normalizedAnchorX) * viewportSize.width
        let anchorY = CGFloat(activeSelection.normalizedAnchorY) * viewportSize.height

        switch selectionAssist.presentation {
        case .hidden:
            EmptyView()
        case .compactBar:
            let barHalfWidth: CGFloat = 148
            let barHalfHeight: CGFloat = 22
            let minX = min(viewportSize.width * 0.5, margin + barHalfWidth)
            let maxX = max(minX, viewportSize.width - margin - barHalfWidth)
            let clampedX = min(max(anchorX, minX), maxX)
            let preferredY = anchorY < 64 ? (anchorY + 28) : (anchorY - 28)
            let minY = min(viewportSize.height * 0.5, margin + barHalfHeight)
            let maxY = max(minY, viewportSize.height - margin - barHalfHeight)
            let clampedY = min(max(preferredY, minY), maxY)
            popover
                .position(x: clampedX, y: clampedY)

        case .expandedCard:
            let measuredPopover = popover
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { newHeight in
                    if newHeight > 0 && abs(selectionAssist.expandedCardHeight - newHeight) > 1 {
                        selectionAssist.expandedCardHeight = newHeight
                    }
                }

            if viewportSize.width >= 620 {
                let cardLayoutWidth: CGFloat = 416
                let cardMaxWidth: CGFloat = 440
                let desiredLeading = anchorX - cardLayoutWidth * 0.5
                let maxLeading = max(margin, viewportSize.width - margin - cardMaxWidth)
                let clampedLeading = min(max(desiredLeading, margin), maxLeading)
                let effectiveCardHeight = min(
                    max(selectionAssist.expandedCardHeight, 220),
                    max(220, viewportSize.height - margin * 2)
                )
                let desiredTop = anchorY - 16
                let maxTop = max(margin, viewportSize.height - margin - effectiveCardHeight)
                let clampedTop = min(max(desiredTop, margin), maxTop)
                measuredPopover
                    .padding(.leading, clampedLeading)
                    .padding(.top, clampedTop)
            } else {
                HStack(spacing: 0) {
                    Spacer(minLength: margin)
                    measuredPopover
                }
                .padding(.top, PlumeMetrics.space3)
                .padding(.trailing, PlumeMetrics.space4)
            }
        }
    }

    private func dismissSelectionTranslateOverlay() {
        selectionAssist.activeTask?.cancel()
        selectionAssist.activeTask = nil
        selectionAssist.requestNonce += 1
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            selectionAssist.selection = nil
            selectionAssist.presentation = .hidden
            selectionAssist.loadState = .idle
        }
    }

    private func triggerSelectionAssistShortcut(for detail: MessageDetail) {
        if selectionAssist.presentation == .expandedCard {
            let nextMode: SelectionAssistMode = selectionAssist.mode == .translate ? .explain : .translate
            runSelectionAssist(mode: nextMode, detail: detail, forceRefresh: false)
            return
        }

        if selectionAssist.selection != nil {
            runSelectionAssist(mode: .explain, detail: detail, forceRefresh: false)
            return
        }

        // For plain-text emails or keyboard flow: prefer clipboard excerpt if it matches this email,
        // otherwise extract the opening substantive sentence of the message.
        let resolvedSelection: ReaderTextSelection? = {
            if let clip = NSPasteboard.general.string(forType: .string),
               let normalized = SelectionTranslateEngine.normalizeSelectionText(clip),
               detail.textBody.localizedCaseInsensitiveContains(String(normalized.prefix(40))) {
                return ReaderTextSelection(
                    text: normalized,
                    surroundingContext: SelectionTranslateEngine.normalizeContext(String(detail.textBody.prefix(400))),
                    sourceMessageId: detail.summary.id
                )
            }
            return SelectionTranslateEngine.extractFallbackSelection(from: detail)
        }()

        guard let resolvedSelection else {
            store.copyWithToast(
                value: detail.summary.subject,
                label: SelectionTranslateL10n.string(
                    "selection_assist.toast.no_text",
                    localeCode: store.effectiveLocaleCode
                )
            )
            return
        }

        let inferredTarget = SelectionTranslateEngine.inferTargetLanguage(
            for: resolvedSelection.text,
            preferredSettingCode: store.settings.ai.targetLanguage,
            uiLocaleCode: store.effectiveLocaleCode
        )
        selectionAssist.selection = resolvedSelection
        selectionAssist.targetLanguage = inferredTarget
        runSelectionAssist(mode: .explain, detail: detail, forceRefresh: false)
    }

    // MARK: - End-to-End RPC & Cache Execution

    private func runSelectionAssist(
        mode: SelectionAssistMode,
        detail: MessageDetail,
        forceRefresh: Bool
    ) {
        guard let selection = selectionAssist.selection else { return }

        selectionAssist.activeTask?.cancel()
        selectionAssist.requestNonce += 1
        let nonce = selectionAssist.requestNonce
        let targetLanguage = selectionAssist.targetLanguage
        let messageId = detail.summary.id
        let isDemo = store.isDemoMode || store.launchDemoMode
        let aiEnabled = store.settings.ai.enabled

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            selectionAssist.mode = mode
            selectionAssist.presentation = .expandedCard
            selectionAssist.loadState = .loading
        }

        selectionAssist.activeTask = Task { @MainActor in
            let cacheKey = SelectionTranslateEngine.cacheKey(
                mode: mode,
                text: selection.text,
                targetLanguage: targetLanguage,
                messageId: messageId
            )

            // 1. Check persistent SQLite translation cache unless user explicitly clicked Regenerate.
            if !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let data = cachedJson.data(using: .utf8),
               let payload = try? JSONDecoder().decode(SelectionTranslateCachePayload.self, from: data) {
                guard !Task.isCancelled,
                      selectionAssist.requestNonce == nonce,
                      store.selectedDetail?.summary.id == messageId else { return }
                switch mode {
                case .translate:
                    selectionAssist.loadState = .translated(payload.toTranslateResult(sourceText: selection.text))
                case .explain:
                    selectionAssist.loadState = .explained(payload.toExplainResult())
                }
                return
            }

            // 2. Live AI path via configured Responses / OpenAI-compatible backend.
            if aiEnabled {
                do {
                    switch mode {
                    case .translate:
                        let res = try await store.client.aiTranslateText(
                            subject: "",
                            body: selection.text,
                            targetLanguage: targetLanguage.aiLanguageCode
                        )
                        guard !Task.isCancelled,
                              selectionAssist.requestNonce == nonce,
                              store.selectedDetail?.summary.id == messageId else { return }
                        let cleaned = res.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                        let result = SelectionTranslateResult(
                            sourceText: selection.text,
                            translatedText: cleaned.isEmpty ? selection.text : cleaned,
                            targetLanguage: targetLanguage,
                            fromCache: false,
                            isDemoFallback: false
                        )
                        persistSelectionCache(
                            key: cacheKey,
                            payload: SelectionTranslateCachePayload.fromTranslate(result)
                        )
                        selectionAssist.loadState = .translated(result)

                    case .explain:
                        let instruction = SelectionTranslateEngine.buildExplainInstruction(
                            selection: selection,
                            targetLanguage: targetLanguage
                        )
                        let res = try await store.client.aiDraftReply(
                            messageId: messageId,
                            instruction: instruction,
                            outputLanguage: targetLanguage.aiLanguageCode
                        )
                        guard !Task.isCancelled,
                              selectionAssist.requestNonce == nonce,
                              store.selectedDetail?.summary.id == messageId else { return }
                        let result = SelectionTranslateEngine.parseExplainResponse(
                            res.body,
                            targetLanguage: targetLanguage,
                            fallbackText: selection.text
                        )
                        persistSelectionCache(
                            key: cacheKey,
                            payload: SelectionTranslateCachePayload.fromExplain(result)
                        )
                        selectionAssist.loadState = .explained(result)
                    }
                } catch {
                    guard !Task.isCancelled,
                          selectionAssist.requestNonce == nonce,
                          store.selectedDetail?.summary.id == messageId else { return }
                    selectionAssist.loadState = .failed(error.localizedDescription)
                }
                return
            }

            // 3. Offline `--demo` studio fallback.
            if isDemo {
                if !reduceMotion {
                    try? await Task.sleep(for: .milliseconds(150))
                }
                guard !Task.isCancelled,
                      selectionAssist.requestNonce == nonce,
                      store.selectedDetail?.summary.id == messageId else { return }
                switch mode {
                case .translate:
                    let demoResult = SelectionTranslateEngine.demoTranslate(
                        selection: selection,
                        targetLanguage: targetLanguage
                    )
                    selectionAssist.loadState = .translated(demoResult)
                case .explain:
                    let demoResult = SelectionTranslateEngine.demoExplain(
                        selection: selection,
                        detail: detail,
                        targetLanguage: targetLanguage
                    )
                    selectionAssist.loadState = .explained(demoResult)
                }
                return
            }

            // 4. AI not configured and not in demo mode.
            guard !Task.isCancelled,
                  selectionAssist.requestNonce == nonce else { return }
            selectionAssist.loadState = .aiNotConfigured
        }
    }

    private func persistSelectionCache(key: String, payload: SelectionTranslateCachePayload) {
        guard let data = try? JSONEncoder().encode(payload),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        let client = store.client
        Task {
            try? await client.setTranslationCache(key: key, contentJson: json)
        }
    }

    private func quoteSelectionIntoReply(
        detail: MessageDetail,
        selection: ReaderTextSelection,
        translation: String?,
        suggestedAngle: String?
    ) {
        let quotedBody = SelectionTranslateEngine.formatQuotedReplyBody(
            original: selection.text,
            translation: translation,
            suggestedAngle: suggestedAngle,
            localeCode: store.effectiveLocaleCode
        )
        store.expandQuickReplyToCompose(detail: detail, replyAll: false, body: quotedBody)
        dismissSelectionTranslateOverlay()
        openWindow(id: "compose")
    }
}
