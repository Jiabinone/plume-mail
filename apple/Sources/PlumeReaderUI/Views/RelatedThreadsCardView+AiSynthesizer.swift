import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Async hydration, SQLite KV caching, live Responses API orchestration,
/// `--demo` / heuristic fallbacks, and Compose handoff for `RelatedThreadsCardView`.
extension RelatedThreadsCardView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var aiBriefToggleButton: some View {
        let locale = store.effectiveLocaleCode
        return Button {
            toggleAiDrawer()
        } label: {
            HStack(spacing: 4.5) {
                if isLoadingAiBrief {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.68)
                        .frame(width: 10, height: 10)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isAiDrawerExpanded ? palette.inkOnAccent : palette.accentAi)
                }
                Text(RelatedThreadsAiL10n.string("rt_ai.trigger.title", localeCode: locale))
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isAiDrawerExpanded ? palette.inkOnAccent : palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(
                Capsule().fill(isAiDrawerExpanded ? palette.accentAi : palette.accentAiSoft)
            )
            .overlay(
                Capsule().strokeBorder(palette.accentAi.opacity(isAiDrawerExpanded ? 0 : 0.34), lineWidth: 0.9)
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(RelatedThreadsAiL10n.string("rt_ai.trigger.help", localeCode: locale))
    }

    var aiDrawerSlot: some View {
        RelatedThreadsAiDrawerView(
            report: aiReport,
            isLoading: isLoadingAiBrief,
            errorMessage: aiErrorMessage,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            localeCode: store.effectiveLocaleCode,
            targetLanguage: $aiTargetLanguage,
            showBilingual: $showBilingualNarrative,
            onRefresh: {
                triggerAiSynthesis(forceRefresh: true)
            },
            onJumpToMessage: { messageId in
                Task { await store.openMessageById(messageId) }
            },
            onOpenStudio: {
                showAiSynthesizerSheet = true
            },
            onOpenAiSettings: {
                store.selectedSettingsTab = .ai
                openSettings()
            },
            onClose: {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isAiDrawerExpanded = false
                }
            }
        )
        .onChange(of: aiTargetLanguage) {
            guard isAiDrawerExpanded || showAiSynthesizerSheet else { return }
            triggerAiSynthesis(forceRefresh: false)
        }
        .onChange(of: showBilingualNarrative) {
            guard isAiDrawerExpanded || showAiSynthesizerSheet else { return }
            if showBilingualNarrative, aiReport?.bilingualNarrative == nil {
                triggerAiSynthesis(forceRefresh: false)
            }
        }
    }

    var aiSynthesizerSheetSlot: some View {
        RelatedThreadsAiSynthesizerSheetView(
            store: store,
            detail: detail,
            candidates: candidates,
            hydratedInputs: aiHydratedInputs,
            report: $aiReport,
            targetLanguage: $aiTargetLanguage,
            showBilingual: $showBilingualNarrative,
            isLoadingSynthesis: isLoadingAiBrief,
            synthesisError: aiErrorMessage,
            onRefreshSynthesis: { force in
                triggerAiSynthesis(forceRefresh: force)
            },
            onJumpToMessage: { messageId in
                Task { await store.openMessageById(messageId) }
            },
            onOpenInCompose: { draft in
                openAiReplyInCompose(draft: draft)
            }
        )
        .environment(\.plumePalette, palette)
    }

    func toggleAiDrawer() {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isAiDrawerExpanded.toggle()
        }
        if isAiDrawerExpanded && aiReport == nil && !isLoadingAiBrief {
            triggerAiSynthesis(forceRefresh: false)
        }
    }

    func resetAiStateForMessageChange() {
        aiSynthesisTask?.cancel()
        aiSynthesisTask = nil
        aiReport = nil
        aiHydratedInputs = []
        aiErrorMessage = nil
        isLoadingAiBrief = false
        isAiDrawerExpanded = false
        showAiSynthesizerSheet = false
    }

    func triggerAiSynthesis(forceRefresh: Bool) {
        aiSynthesisTask?.cancel()
        aiSynthesisTask = Task { @MainActor in
            await runAiSynthesis(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    func runAiSynthesis(forceRefresh: Bool) async {
        aiErrorMessage = nil
        let locale = store.effectiveLocaleCode
        let targetLang = aiTargetLanguage
        let uiLang = TranslationTargetLanguage.from(code: locale)
        let secondaryLang: TranslationTargetLanguage? = showBilingualNarrative
            ? (targetLang == uiLang ? (uiLang == .en ? .zhHans : .en) : uiLang)
            : nil

        isLoadingAiBrief = true
        defer { isLoadingAiBrief = false }

        // 1. Hydrate top 4 candidate bodies in parallel with snippet fallback
        let client = store.client
        let targetIds = Array(candidates.prefix(RelatedThreadsAiEngine.maxHydratedCandidates).map(\.message.id))
        let fetchedDetails: [String: MessageDetail] = await withTaskGroup(of: (String, MessageDetail?).self) { group in
            for msgId in targetIds {
                group.addTask {
                    let fetched = try? await client.readMessage(id: msgId, allowRemote: false)
                    return (msgId, fetched)
                }
            }
            var result: [String: MessageDetail] = [:]
            for await (msgId, fetched) in group {
                if let fetched { result[msgId] = fetched }
            }
            return result
        }

        guard !Task.isCancelled else { return }
        let hydrated = RelatedThreadsAiEngine.buildHydratedInputs(
            candidates: candidates,
            fetchedDetails: fetchedDetails
        )
        aiHydratedInputs = hydrated

        // 2. Offline --demo path (zero network dependency)
        if isDemoActive {
            aiReport = RelatedThreadsAiEngine.demoReport(
                detail: detail,
                hydrated: hydrated,
                targetLanguage: targetLang,
                secondaryLanguage: secondaryLang,
                localeCode: locale
            )
            return
        }

        // 3. AI-disabled non-demo path: deterministic heuristic comparison + Settings CTA
        guard store.settings.ai.enabled else {
            aiReport = RelatedThreadsAiEngine.heuristicFallbackReport(
                detail: detail,
                hydrated: hydrated,
                targetLanguage: targetLang,
                secondaryLanguage: secondaryLang,
                localeCode: locale
            )
            return
        }

        // 4. Glossary & 24h SQLite KV cache lookup
        let corpusTexts = [detail.summary.subject, RelatedThreadsAiEngine.extractPlainBody(from: detail)]
            + hydrated.flatMap { [$0.message.subject, $0.bodyText] }
        let glossary = RelatedThreadsAiEngine.activeGlossaryEntries(
            matching: corpusTexts,
            isDemo: false,
            localeCode: locale
        )
        let cacheKey = RelatedThreadsAiEngine.cacheKey(
            detail: detail,
            candidates: candidates,
            targetLanguage: targetLang,
            secondaryLanguage: secondaryLang,
            glossaryFingerprint: glossary.fingerprint
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let env = RelatedThreadsAiEngine.decodeCache(cachedJson) {
            guard !Task.isCancelled else { return }
            aiReport = env.report
            return
        }

        // 5. Live Responses API synthesis
        let prompt = RelatedThreadsAiEngine.buildSynthesisPrompt(
            detail: detail,
            hydrated: hydrated,
            targetLanguage: targetLang,
            secondaryLanguage: secondaryLang,
            glossaryEntries: glossary.entries
        )

        do {
            let reply = try await store.client.aiDraftReply(
                messageId: detail.summary.id,
                instruction: prompt,
                outputLanguage: targetLang.aiLanguageCode
            )
            guard !Task.isCancelled else { return }

            var parsed = RelatedThreadsAiEngine.parseSynthesisResponse(
                rawText: reply.body,
                detail: detail,
                hydrated: hydrated,
                targetLanguage: targetLang,
                secondaryLanguage: secondaryLang,
                localeCode: locale
            )

            // Batch-translate missing secondary timeline summaries via [SEG N] if bilingual view is active
            if let secLang = secondaryLang,
               parsed.timeline.contains(where: { ($0.bilingualSummary ?? "").isEmpty }) {
                let batch = RelatedThreadsAiEngine.encodeTimelineForTranslation(
                    entries: parsed.timeline,
                    targetLanguage: secLang
                )
                if !batch.entriesToTranslate.isEmpty,
                   let tr = try? await store.client.aiTranslateText(
                       subject: parsed.headline,
                       body: batch.encodedBody,
                       targetLanguage: secLang.aiLanguageCode
                   ),
                   !Task.isCancelled {
                    let map = RelatedThreadsAiEngine.decodeTranslatedTimeline(
                        rawBody: tr.translatedBody,
                        entries: batch.entriesToTranslate
                    )
                    parsed.timeline = parsed.timeline.map { entry in
                        var updated = entry
                        if let bi = map[entry.id], !bi.isEmpty {
                            updated.bilingualSummary = bi
                        }
                        return updated
                    }
                    if (parsed.bilingualHeadline ?? "").isEmpty && !tr.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        parsed = RelatedThreadSynthesisReport(
                            anchorMessageId: parsed.anchorMessageId,
                            targetLanguage: parsed.targetLanguage,
                            secondaryLanguage: parsed.secondaryLanguage,
                            headline: parsed.headline,
                            bilingualHeadline: tr.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines),
                            executiveNarrative: parsed.executiveNarrative,
                            bilingualNarrative: parsed.bilingualNarrative,
                            deltas: parsed.deltas,
                            carryOverItems: parsed.carryOverItems,
                            timeline: parsed.timeline,
                            citations: parsed.citations,
                            factGuard: parsed.factGuard,
                            sourceLanguages: parsed.sourceLanguages,
                            generatedAtTs: parsed.generatedAtTs,
                            fromCache: false,
                            isHeuristicFallback: parsed.isHeuristicFallback,
                            isDemoFallback: parsed.isDemoFallback
                        )
                    }
                }
            }

            guard !Task.isCancelled else { return }
            aiReport = parsed

            if !parsed.isHeuristicFallback,
               let encoded = RelatedThreadsAiEngine.encodeCache(RelatedThreadAiCacheEnvelope(report: parsed)) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiErrorMessage = error.localizedDescription
        }
    }

    func openAiReplyInCompose(draft: RelatedThreadReplyDraft) {
        store.prepareReply(detail: detail, replyAll: false)
        let trimmedSubject = draft.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSubject.isEmpty {
            store.composeState.subject = trimmedSubject
        }
        let formattedDate = detail.summary.date.formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
        )
        let quoteHeader = store.lf("compose.reply_quote_header", formattedDate, detail.summary.from.displayLabel)
        let quotedText = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? RelatedThreadsAiEngine.extractPlainBody(from: detail)
            : detail.textBody
        let bodyWithQuote = "\(draft.body)\n\n\(quoteHeader)\n\(quotedText)"
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: bodyWithQuote,
            signature: store.signatureForAccount(id: detail.summary.accountId, context: .reply)
        )
        store.composeState.suggestedTranslateLanguage = draft.targetLanguage
        openWindow(id: "compose")
    }
}
