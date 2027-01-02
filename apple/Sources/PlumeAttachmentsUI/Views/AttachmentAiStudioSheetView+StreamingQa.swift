import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

extension AttachmentAiStudioSheetView {
    private var qaHub: AiCompleteStreamHub { AiCompleteStreamHub.shared }

    var isLiveQaStreamOwnedHere: Bool {
        if isStartingQaStream && qaHub.isStreaming {
            return true
        }
        guard let ownedQaStreamId, let activeId = qaHub.activeStreamId else { return false }
        return ownedQaStreamId == activeId && qaHub.isStreaming
    }

    var isStreamingQaNow: Bool {
        isDemoQaStreaming || isLiveQaStreamOwnedHere
    }

    // MARK: - Tab 3: Live Streaming Bilingual Q&A & Glossary Miner

    var askTabView: some View {
        let quickPrompts = AttachmentStreamingQaEngine.quickPrompts(
            for: item,
            extractedText: extractedText,
            localeCode: localeCode
        )

        return VStack(spacing: 0) {
            qaControlsBar
            Divider().overlay(palette.borderSubtle)
            qaQuickPromptsBar(quickPrompts)
            Divider().overlay(palette.borderSubtle)

            if streamingQaTurns.isEmpty && !isStreamingQaNow && minedGlossaryTerms.isEmpty {
                ScrollView {
                    VStack(spacing: PlumeMetrics.space4) {
                        statusStateView(
                            icon: "waveform.and.magnifyingglass",
                            tint: palette.accentAi,
                            title: qaL("att_stream_qa.empty.title"),
                            bodyText: qaL("att_stream_qa.empty.subtitle")
                        )
                        .padding(.top, PlumeMetrics.space4)

                        AttachmentMinedGlossarySectionView(
                            terms: minedGlossaryTerms,
                            lockingIds: lockingTermIds,
                            isMining: isMiningTerms,
                            localeCode: localeCode,
                            onLockTerm: { candidate in Task { await lockMinedGlossaryTerm(candidate) } },
                            onMineNow: { Task { await mineTermsFromAttachment() } }
                        )
                    }
                    .padding(PlumeMetrics.space4)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        ForEach(streamingQaTurns) { turn in
                            AttachmentStreamingQaTurnCard(
                                turn: turn,
                                localeCode: localeCode,
                                onCopyMarkdown: { copyTurnMarkdown($0) },
                                onQuoteToCompose: { quoteTurnToCompose($0) }
                            )
                        }

                        if isStreamingQaNow {
                            let liveTelemetry = AttachmentStreamingQaTelemetry(
                                ttftMs: isLiveQaStreamOwnedHere ? qaHub.ttftMs : demoQaTtftMs,
                                elapsedMs: isLiveQaStreamOwnedHere ? qaHub.elapsedMs : 0,
                                charsPerSecond: isLiveQaStreamOwnedHere ? qaHub.charsPerSecond : demoQaCps,
                                glossaryInjectedCount: isLiveQaStreamOwnedHere
                                    ? qaHub.glossaryInjectedCount
                                    : TranslationGlossaryStore.shared.enabledCount,
                                isStreaming: true,
                                isReasoningActive: isLiveQaStreamOwnedHere
                                    ? qaHub.isReasoningActive
                                    : isDemoQaReasoningActive,
                                isDemo: isLiveQaStreamOwnedHere ? qaHub.isDemoStream : true,
                                wasCanceled: false
                            )

                            AttachmentStreamingLiveResponseCard(
                                question: activeQuestion,
                                rawStreamedText: isLiveQaStreamOwnedHere ? qaHub.streamedText : demoQaStreamedText,
                                reasoningText: isLiveQaStreamOwnedHere ? qaHub.reasoningText : demoQaReasoningText,
                                telemetry: liveTelemetry,
                                isReasoningExpanded: $isQaReasoningExpanded,
                                localeCode: localeCode,
                                onStop: { stopStreamingQuestion() }
                            )
                        }

                        AttachmentMinedGlossarySectionView(
                            terms: minedGlossaryTerms,
                            lockingIds: lockingTermIds,
                            isMining: isMiningTerms,
                            localeCode: localeCode,
                            onLockTerm: { candidate in Task { await lockMinedGlossaryTerm(candidate) } },
                            onMineNow: { Task { await mineTermsFromAttachment() } }
                        )
                    }
                    .padding(PlumeMetrics.space4)
                }
            }

            if let askError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.accentDanger)
                    Text(askError)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentDanger)
                        .lineLimit(2)
                    Spacer()
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, 6)
                .background(palette.accentDangerSoft)
            }

            Divider().overlay(palette.borderSubtle)
            qaInputComposerRow
        }
    }

    private var qaControlsBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(qaL("att_stream_qa.lang.label"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)

            Picker("", selection: $qaLanguage) {
                ForEach(AttachmentAiLanguageOption.allCases) { Text($0.nativeTitle).tag($0) }
            }
            .labelsHidden()
            .frame(width: 122)

            Picker("", selection: $qaAnswerMode) {
                ForEach(AttachmentQaAnswerMode.allCases) { mode in
                    Text(qaL(mode.l10nKey)).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 268)

            Spacer(minLength: PlumeMetrics.space2)

            AttachmentAiStudioThemeHelpers.secondaryActionButton(
                icon: isMiningTerms ? "hourglass" : "wand.and.stars",
                title: qaL(isMiningTerms ? "att_stream_qa.action.mining_terms" : "att_stream_qa.action.mine_terms"),
                palette: palette
            ) {
                Task { await mineTermsFromAttachment() }
            }
            .disabled(isMiningTerms || isStreamingQaNow)

            if !streamingQaTurns.isEmpty {
                Button(qaL("att_stream_qa.action.clear")) {
                    streamingQaTurns.removeAll()
                    askError = nil
                }
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 9)
        .background(palette.canvasDetail)
    }

    private func qaQuickPromptsBar(_ prompts: [AttachmentQaQuickPrompt]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(qaL("att_stream_qa.quick_prompts.title"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkTertiary)

            AttachmentFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(prompts) { quick in
                    Button {
                        submitStreamingQuestion(quick.prompt)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: quick.systemImage)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.accentAi)
                            Text(quick.title)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkPrimary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(palette.surfaceSubtle))
                        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .disabled(isStreamingQaNow)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 9)
        .background(palette.canvasDetail)
    }

    private var qaInputComposerRow: some View {
        let trimmedInput = questionInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return HStack(spacing: PlumeMetrics.space2) {
            TextField(qaL("att_stream_qa.input.placeholder"), text: $questionInput)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.callout)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))
                .onSubmit {
                    let q = questionInput
                    submitStreamingQuestion(q)
                }
                .disabled(isStreamingQaNow)

            if isStreamingQaNow {
                Button {
                    stopStreamingQuestion()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "stop.fill").font(.system(size: 10.5, weight: .semibold))
                        Text(qaL("att_stream_qa.action.stop"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentDangerSoft))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            } else {
                AttachmentAiStudioThemeHelpers.primaryActionButton(
                    icon: "paperplane.fill",
                    title: qaL("att_stream_qa.action.send"),
                    palette: palette,
                    disabled: trimmedInput.isEmpty
                ) {
                    let q = questionInput
                    submitStreamingQuestion(q)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 10)
        .background(palette.canvasDetail)
    }

    // MARK: - Streaming Execution Lifecycle

    func submitStreamingQuestion(_ rawQuestion: String) {
        let trimmed = rawQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isStreamingQaNow else { return }

        askError = nil
        questionInput = ""
        activeQuestion = trimmed
        isQaReasoningExpanded = true

        if isAiLive {
            let lang = qaLanguage.rawValue
            let built = AttachmentStreamingQaEngine.buildStreamingQaPrompt(
                item: item,
                extractedText: extractedText,
                question: trimmed,
                history: streamingQaTurns,
                answerMode: qaAnswerMode,
                outputLanguage: lang
            )
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

            isStartingQaStream = true
            let client = store.client

            Task { @MainActor in
                let started = await qaHub.start(
                    client: client,
                    prompt: built.prompt,
                    system: built.system,
                    scenario: .analysis,
                    outputLanguage: lang,
                    responseFormat: nil,
                    glossary: glossaryParams,
                    injectStoredGlossary: true
                )
                isStartingQaStream = false
                if started {
                    if let activeId = qaHub.activeStreamId, qaHub.isStreaming {
                        ownedQaStreamId = activeId
                    } else {
                        finalizeLiveQaTurnFromHub()
                        ownedQaStreamId = nil
                    }
                } else {
                    ownedQaStreamId = nil
                    if let err = qaHub.errorMessage, !err.isEmpty {
                        askError = qaLf("att_stream_qa.error.prefix", err)
                    }
                }
            }
            return
        }

        if isDemoActive {
            runDemoStreamingQuestion(trimmed)
        } else {
            askError = qaL("att_stream_qa.error.ai_disabled")
        }
    }

    private func runDemoStreamingQuestion(_ question: String) {
        demoQaTask?.cancel()
        let lang = qaLanguage.rawValue
        let mode = qaAnswerMode
        let payload = AttachmentStreamingQaEngine.demoStreamingPayload(
            for: item,
            extractedText: extractedText,
            question: question,
            answerMode: mode,
            outputLanguage: lang
        )

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: true, localeCode: localeCode)
        let glossaryCount = TranslationGlossaryStore.shared.enabledCount

        isDemoQaStreaming = true
        isDemoQaReasoningActive = true
        isQaReasoningExpanded = true
        demoQaStreamedText = ""
        demoQaReasoningText = ""
        demoQaTtftMs = 94
        demoQaCps = 0
        let startedAt = Date()

        demoQaTask = Task { @MainActor in
            for step in payload.reasoningSteps {
                guard !Task.isCancelled else { return }
                demoQaReasoningText.append(step)
                if !reduceMotion {
                    try? await Task.sleep(for: .milliseconds(75))
                }
            }
            guard !Task.isCancelled else { return }
            isDemoQaReasoningActive = false
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isQaReasoningExpanded = false
            }

            for chunk in payload.answerChunks {
                guard !Task.isCancelled else { return }
                demoQaStreamedText.append(chunk)
                let secs = max(0.05, Date().timeIntervalSince(startedAt))
                demoQaCps = Double(demoQaStreamedText.count) / secs
                if !reduceMotion {
                    try? await Task.sleep(for: .milliseconds(20))
                }
            }
            guard !Task.isCancelled else { return }

            let elapsed = max(1, Int(Date().timeIntervalSince(startedAt) * 1000.0))
            let syncedTerms = markLockedTermsAgainstStore(payload.minedTerms)
            let factCheck = AttachmentStreamingQaEngine.verifyNumericFacts(
                answer: demoQaStreamedText,
                sourceText: extractedText
            )

            let turn = AttachmentStreamingQaTurn(
                question: question,
                answer: demoQaStreamedText,
                reasoningTrace: demoQaReasoningText,
                verbatimQuote: payload.verbatimQuote,
                translatedQuote: payload.translatedQuote,
                sectionHint: payload.sectionHint,
                answerMode: mode,
                factCheck: factCheck,
                minedTerms: syncedTerms,
                ttftMs: demoQaTtftMs,
                elapsedMs: elapsed,
                charsPerSecond: demoQaCps,
                glossaryInjectedCount: glossaryCount,
                wasCanceled: false,
                isDemo: true
            )
            streamingQaTurns.append(turn)
            mergeMinedGlossaryCandidates(syncedTerms)
            isDemoQaStreaming = false
            isDemoQaReasoningActive = false
            activeQuestion = ""
        }
    }

    func stopStreamingQuestion() {
        if isDemoQaStreaming {
            demoQaTask?.cancel()
            demoQaTask = nil
            let partial = demoQaStreamedText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !partial.isEmpty || !demoQaReasoningText.isEmpty {
                let factCheck = AttachmentStreamingQaEngine.verifyNumericFacts(
                    answer: partial,
                    sourceText: extractedText
                )
                let turn = AttachmentStreamingQaTurn(
                    question: activeQuestion,
                    answer: partial.isEmpty ? qaL("att_stream_qa.badge.canceled") : partial,
                    reasoningTrace: demoQaReasoningText,
                    answerMode: qaAnswerMode,
                    factCheck: factCheck,
                    ttftMs: demoQaTtftMs,
                    charsPerSecond: demoQaCps,
                    glossaryInjectedCount: TranslationGlossaryStore.shared.enabledCount,
                    wasCanceled: true,
                    isDemo: true
                )
                streamingQaTurns.append(turn)
            }
            isDemoQaStreaming = false
            isDemoQaReasoningActive = false
            activeQuestion = ""
            return
        }

        if isLiveQaStreamOwnedHere {
            let client = store.client
            Task { @MainActor in
                await qaHub.cancel(using: client)
            }
        }
    }

    func handleQaStreamStateChange(nowStreaming: Bool) {
        if !nowStreaming, ownedQaStreamId != nil {
            finalizeLiveQaTurnFromHub()
            ownedQaStreamId = nil
            isStartingQaStream = false
        }
    }

    func handleQaStreamIdChange(oldId: String?, newId: String?) {
        if let ownedQaStreamId, oldId == ownedQaStreamId, newId != ownedQaStreamId {
            if !qaHub.isStreaming {
                finalizeLiveQaTurnFromHub()
            }
            self.ownedQaStreamId = nil
            isStartingQaStream = false
        }
    }

    func handleQaReasoningActiveChange(wasActive: Bool, nowActive: Bool) {
        guard isLiveQaStreamOwnedHere else { return }
        if nowActive {
            isQaReasoningExpanded = true
        } else if wasActive && !qaHub.streamedText.isEmpty {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isQaReasoningExpanded = false
            }
        }
    }

    private func finalizeLiveQaTurnFromHub() {
        if let err = qaHub.errorMessage, !err.isEmpty {
            askError = qaLf("att_stream_qa.error.prefix", err)
        }

        let rawStream = qaHub.streamedText
        let reasoning = qaHub.reasoningText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawStream.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !reasoning.isEmpty else {
            activeQuestion = ""
            return
        }

        let parsed = AttachmentStreamingQaEngine.parseStreamingQaOutput(
            rawStream,
            answerMode: qaAnswerMode,
            sourceText: extractedText
        )
        let syncedTerms = markLockedTermsAgainstStore(parsed.minedTerms)

        let turn = AttachmentStreamingQaTurn(
            question: activeQuestion,
            answer: parsed.answer.isEmpty ? qaL("att_stream_qa.badge.canceled") : parsed.answer,
            reasoningTrace: reasoning,
            verbatimQuote: parsed.verbatimQuote,
            translatedQuote: parsed.translatedQuote,
            sectionHint: parsed.sectionHint,
            answerMode: qaAnswerMode,
            factCheck: parsed.factCheck,
            minedTerms: syncedTerms,
            ttftMs: qaHub.ttftMs,
            elapsedMs: qaHub.elapsedMs,
            charsPerSecond: qaHub.charsPerSecond,
            glossaryInjectedCount: qaHub.glossaryInjectedCount,
            wasCanceled: qaHub.wasCanceled,
            isDemo: qaHub.isDemoStream
        )
        streamingQaTurns.append(turn)
        mergeMinedGlossaryCandidates(syncedTerms)
        activeQuestion = ""
    }

    func cleanupStreamingQa() {
        demoQaTask?.cancel()
        demoQaTask = nil
        termMiningTask?.cancel()
        termMiningTask = nil
        isDemoQaStreaming = false
        isDemoQaReasoningActive = false
        if isLiveQaStreamOwnedHere {
            let client = store.client
            Task { @MainActor in
                await qaHub.cancel(using: client)
            }
        }
        ownedQaStreamId = nil
        isStartingQaStream = false
    }

    // MARK: - Glossary Term Mining & SQLite Upsert

    func mineTermsFromAttachment() async {
        guard !isMiningTerms, hasExtractedText else { return }
        askError = nil
        isMiningTerms = true
        defer { isMiningTerms = false }

        let lang = qaLanguage.rawValue
        if isAiLive {
            do {
                let built = AttachmentStreamingQaEngine.buildTermMiningPrompt(
                    item: item,
                    extractedText: extractedText,
                    outputLanguage: lang
                )
                TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
                let response = try await store.client.aiCompleteText(
                    system: built.system,
                    prompt: built.prompt,
                    scenario: "analysis",
                    outputLanguage: lang,
                    responseFormat: "json",
                    glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                )
                let parsed = AttachmentStreamingQaEngine.parseMinedTerms(response.text)
                let synced = markLockedTermsAgainstStore(parsed)
                mergeMinedGlossaryCandidates(synced)
                let msg = qaLf("att_stream_qa.toast.terms_mined", Int64(synced.count))
                localFeedback = msg
                store.showActionToast(msg)
            } catch {
                askError = qaLf("att_stream_qa.error.prefix", error.localizedDescription)
            }
        } else if isDemoActive {
            try? await Task.sleep(for: .milliseconds(160))
            let demoTerms = AttachmentStreamingQaEngine.demoMinedTerms(
                for: item,
                extractedText: extractedText,
                outputLanguage: lang
            )
            let synced = markLockedTermsAgainstStore(demoTerms)
            mergeMinedGlossaryCandidates(synced)
            let msg = qaLf("att_stream_qa.toast.terms_mined", Int64(synced.count))
            localFeedback = msg
            store.showActionToast(msg)
        } else {
            askError = qaL("att_stream_qa.error.ai_disabled")
        }
    }

    func lockMinedGlossaryTerm(_ candidate: AttachmentMinedGlossaryCandidate) async {
        guard !lockingTermIds.contains(candidate.id) else { return }
        lockingTermIds.insert(candidate.id)
        defer { lockingTermIds.remove(candidate.id) }

        let trimmedSource = candidate.sourceTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSource.isEmpty else { return }

        let trimmedTarget = candidate.targetTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectivePreserve = candidate.preserveOriginal || trimmedTarget.isEmpty
        let effectiveTarget = effectivePreserve ? "" : trimmedTarget

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        _ = TranslationGlossaryStore.shared.addEntry(
            source: trimmedSource,
            target: effectiveTarget,
            preserveOriginal: effectivePreserve,
            note: candidate.note
        )

        if store.isConnected {
            let upsertItem = DaemonTranslationGlossaryUpsertItem(
                sourceTerm: trimmedSource,
                targetTerm: effectiveTarget,
                preserveOriginal: effectivePreserve,
                note: candidate.note,
                domain: candidate.domain.isEmpty ? "general" : candidate.domain,
                isEnabled: true
            )
            _ = try? await store.client.upsertTranslationGlossary(entries: [upsertItem])
        }

        let norm = candidate.normalizedKey
        for idx in minedGlossaryTerms.indices where minedGlossaryTerms[idx].normalizedKey == norm {
            minedGlossaryTerms[idx].isLockedToGlossary = true
        }
        for tIdx in streamingQaTurns.indices {
            for mIdx in streamingQaTurns[tIdx].minedTerms.indices
            where streamingQaTurns[tIdx].minedTerms[mIdx].normalizedKey == norm {
                streamingQaTurns[tIdx].minedTerms[mIdx].isLockedToGlossary = true
            }
        }

        let toast = qaLf("att_stream_qa.toast.term_locked", trimmedSource)
        localFeedback = toast
        store.showActionToast(toast)
    }

    private func markLockedTermsAgainstStore(
        _ candidates: [AttachmentMinedGlossaryCandidate]
    ) -> [AttachmentMinedGlossaryCandidate] {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let existingKeys = Set(
            TranslationGlossaryStore.shared.entries.map {
                $0.source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            }
        )
        return candidates.map { item in
            var copy = item
            if existingKeys.contains(item.normalizedKey) {
                copy.isLockedToGlossary = true
            }
            return copy
        }
    }

    private func mergeMinedGlossaryCandidates(_ incoming: [AttachmentMinedGlossaryCandidate]) {
        guard !incoming.isEmpty else { return }
        var seen = Set(minedGlossaryTerms.map(\.normalizedKey))
        for item in incoming where seen.insert(item.normalizedKey).inserted {
            minedGlossaryTerms.append(item)
        }
    }

    // MARK: - Copy & Reply Compose Actions

    private func copyTurnMarkdown(_ turn: AttachmentStreamingQaTurn) {
        let md = AttachmentStreamingQaEngine.formatMarkdownExport(
            item: item,
            turn: turn,
            localeCode: localeCode
        )
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(md, forType: .string)
        let msg = qaL("att_stream_qa.toast.md_copied")
        localFeedback = msg
        store.showActionToast(msg)
    }

    private func quoteTurnToCompose(_ turn: AttachmentStreamingQaTurn) {
        let draft = AttachmentStreamingQaEngine.formatComposeDraft(
            item: item,
            turn: turn,
            localeCode: localeCode
        )
        store.prepareNewCompose()
        let acctId = store.composeState.accountId.isEmpty
            ? (store.accounts.first?.id ?? "")
            : store.composeState.accountId
        if !item.senderAddr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            store.composeState.to = item.senderAddr
        }
        store.composeState.subject = draft.subject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: draft.body,
            signature: store.signatureForAccount(id: acctId, context: .newMessage)
        )
        store.composeState.suggestedTranslateLanguage = TranslationTargetLanguage.from(code: qaLanguage.rawValue)
        openWindow(id: "compose")
        dismiss()
        store.showActionToast(qaL("att_stream_qa.toast.compose_ready"))
    }

    func qaL(_ key: String) -> String {
        AttachmentStreamingQaL10n.string(key, localeCode: localeCode)
    }

    func qaLf(_ key: String, _ args: CVarArg...) -> String {
        String(format: qaL(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}
