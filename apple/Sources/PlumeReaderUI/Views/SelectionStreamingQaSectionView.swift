import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Inline live-streaming contextual Q&A and register-comparison section inside the
/// Reader Selection Studio, powered by `ai.complete_text_stream` + `AiCompleteStreamHub`.
package struct SelectionStreamingQaSectionView: View {
    package let store: AppStore?
    package let selection: ReaderTextSelection
    package let targetLanguage: TranslationTargetLanguage
    package let emailSubject: String
    package let senderLabel: String
    package let emailExcerpt: String
    package let localeCode: String
    package let canReply: Bool
    package let onQuoteAnswerToReply: (String) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var customQuestion: String = ""
    @State private var activeQuestion: String = ""
    @State private var ownedStreamId: String? = nil
    @State private var isStartingLiveStream: Bool = false

    @State private var isDemoStreaming: Bool = false
    @State private var isDemoReasoningActive: Bool = false
    @State private var demoStreamTask: Task<Void, Never>? = nil
    @State private var demoStreamedText: String = ""
    @State private var demoReasoningText: String = ""
    @State private var demoTtftMs: Int? = nil

    @State private var settledAnswer: String = ""
    @State private var settledReasoning: String = ""
    @State private var settledTtftMs: Int? = nil
    @State private var settledGlossaryCount: Int = 0
    @State private var settledWasCanceled: Bool = false
    @State private var settledIsDemo: Bool = false
    @State private var localError: String? = nil

    @State private var isReasoningExpanded: Bool = false
    @State private var isHistoryExpanded: Bool = false
    @State private var history: [SelectionQaHistoryItem] = []
    @State private var copiedAnswer: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var hub: AiCompleteStreamHub { AiCompleteStreamHub.shared }
    private var isDemoMode: Bool { store == nil || store?.isDemoMode == true || store?.launchDemoMode == true }

    private var isLiveStreamOwnedHere: Bool {
        if isStartingLiveStream && hub.isStreaming {
            return true
        }
        guard let ownedStreamId, let activeId = hub.activeStreamId else { return false }
        return ownedStreamId == activeId && hub.isStreaming
    }

    private var isStreamingNow: Bool {
        isDemoStreaming || isLiveStreamOwnedHere
    }

    private var currentAnswerText: String {
        if isLiveStreamOwnedHere { return hub.streamedText }
        if isDemoStreaming { return demoStreamedText }
        return settledAnswer
    }

    private var currentReasoningText: String {
        if isLiveStreamOwnedHere { return hub.reasoningText }
        if isDemoStreaming { return demoReasoningText }
        return settledReasoning
    }

    private var currentReasoningActive: Bool {
        if isLiveStreamOwnedHere { return hub.isReasoningActive }
        if isDemoStreaming { return isDemoReasoningActive }
        return false
    }

    private var currentTtftMs: Int? {
        if isLiveStreamOwnedHere { return hub.ttftMs }
        if isDemoStreaming { return demoTtftMs }
        return settledTtftMs
    }

    private var currentGlossaryCount: Int {
        if isLiveStreamOwnedHere { return hub.glossaryInjectedCount }
        return settledGlossaryCount
    }

    private var currentIsDemoBadge: Bool {
        if isLiveStreamOwnedHere { return hub.isDemoStream }
        if isDemoStreaming { return true }
        return settledIsDemo
    }

    package init(
        store: AppStore?,
        selection: ReaderTextSelection,
        targetLanguage: TranslationTargetLanguage,
        emailSubject: String,
        senderLabel: String,
        emailExcerpt: String,
        localeCode: String,
        canReply: Bool,
        onQuoteAnswerToReply: @escaping (String) -> Void
    ) {
        self.store = store
        self.selection = selection
        self.targetLanguage = targetLanguage
        self.emailSubject = emailSubject
        self.senderLabel = senderLabel
        self.emailExcerpt = emailExcerpt
        self.localeCode = localeCode
        self.canReply = canReply
        self.onQuoteAnswerToReply = onQuoteAnswerToReply
    }

    private func s(_ key: String) -> String {
        SelectionStreamingQaL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            sectionHeaderRow
            quickAskChipBar
            customQuestionRow

            if let localError, !localError.isEmpty {
                Text(localError)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !activeQuestion.isEmpty || isStreamingNow {
                activeResponseCard
            } else {
                Text(s("qa_studio.qa.empty_hint"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !history.isEmpty {
                historyDisclosureSection
            }
        }
        .padding(10)
        .background(shape.fill(palette.surfaceSubtle.opacity(palette.isDark ? 0.72 : 0.85)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
        .onChange(of: selection.text) { _, _ in
            cleanupStreamsAndResetAll()
        }
        .onChange(of: hub.isStreaming) { _, nowStreaming in
            if !nowStreaming, ownedStreamId != nil {
                snapshotFromHub()
                ownedStreamId = nil
                isStartingLiveStream = false
            }
        }
        .onChange(of: hub.activeStreamId) { oldId, newId in
            if let ownedStreamId, oldId == ownedStreamId, newId != ownedStreamId {
                if !hub.isStreaming {
                    snapshotFromHub()
                }
                self.ownedStreamId = nil
                isStartingLiveStream = false
            }
        }
        .onDisappear {
            cancelActiveStreamIfOwned()
            demoStreamTask?.cancel()
            demoStreamTask = nil
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Header & Quick Chips

    private var sectionHeaderRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "waveform.and.magnifyingglass")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(s("qa_studio.qa.title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkPrimary)

            Spacer(minLength: 4)

            if isStreamingNow || !settledAnswer.isEmpty {
                Text(s(currentIsDemoBadge ? "qa_studio.qa.demo_badge" : "qa_studio.qa.live_badge"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(currentIsDemoBadge ? palette.accentWarning : palette.accentAi)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(currentIsDemoBadge ? palette.accentWarningSoft : palette.accentAiSoft))
            }
        }
    }

    private var quickAskChipBar: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(SelectionQuickAskPreset.allCases) { preset in
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                Button {
                    submitQuestion(preset.localizedQuestion(localeCode: localeCode), preset: preset)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: preset.systemImage)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(preset.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(shape.fill(palette.surfaceCard))
                    .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .disabled(isStreamingNow)
            }
        }
    }

    private var customQuestionRow: some View {
        let canSubmit = !customQuestion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isStreamingNow
        return HStack(spacing: 6) {
            TextField(s("qa_studio.qa.input.placeholder"), text: $customQuestion)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5, weight: .regular))
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
                .onSubmit {
                    guard canSubmit else { return }
                    let q = customQuestion
                    customQuestion = ""
                    submitQuestion(q, preset: nil)
                }

            if isStreamingNow {
                Button {
                    stopStreaming()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(s("qa_studio.qa.action.stop"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
            } else {
                Button {
                    let q = customQuestion
                    customQuestion = ""
                    submitQuestion(q, preset: nil)
                } label: {
                    Text(s("qa_studio.qa.action.ask"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(canSubmit ? palette.accentAi : palette.accentAi.opacity(0.4))
                        )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .disabled(!canSubmit)
            }
        }
    }

    // MARK: - Streaming Response Card

    private var activeResponseCard: some View {
        let trimmedReasoning = currentReasoningText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAnswer = currentAnswerText.trimmingCharacters(in: .whitespacesAndNewlines)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return VStack(alignment: .leading, spacing: 6) {
            if !activeQuestion.isEmpty {
                Text(activeQuestion)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }

            if currentReasoningActive || !trimmedReasoning.isEmpty {
                reasoningTraceBar(trimmedReasoning: trimmedReasoning)
            }

            ScrollView(.vertical, showsIndicators: true) {
                if trimmedAnswer.isEmpty && isStreamingNow {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text(s(currentReasoningActive ? "qa_studio.qa.reasoning.live" : "qa_studio.qa.title"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                } else {
                    Text(currentAnswerText + (isStreamingNow && !currentReasoningActive ? " ▍" : ""))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxHeight: 160)
            .padding(8)
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            if !isStreamingNow && (!trimmedAnswer.isEmpty || settledWasCanceled) {
                HStack(spacing: 6) {
                    if settledWasCanceled {
                        Text(s("qa_studio.qa.status.canceled"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentWarning)
                    }
                    Spacer(minLength: 0)
                    if !trimmedAnswer.isEmpty {
                        Button {
                            copyAnswer(trimmedAnswer)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: copiedAnswer ? "checkmark" : "doc.on.doc")
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text(s(copiedAnswer ? "qa_studio.qa.action.copied" : "qa_studio.qa.action.copy"))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(.medium)
                            }
                            .foregroundStyle(copiedAnswer ? palette.accentSuccess : palette.inkSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(shape.fill(palette.surfaceCard))
                            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                        .focusEffectDisabled()

                        if canReply {
                            Button {
                                onQuoteAnswerToReply(trimmedAnswer)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "arrowshape.turn.up.left")
                                        .font(.system(size: 9.5, weight: .semibold))
                                    Text(s("qa_studio.qa.action.quote_reply"))
                                        .plumeFont(PlumeTypography.timestamp)
                                        .fontWeight(.semibold)
                                }
                                .foregroundStyle(palette.accentPrimary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3.5)
                                .background(shape.fill(palette.accentPrimarySoft))
                            }
                            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                            .focusEffectDisabled()
                        }
                    }
                }
            }
        }
    }

    private func reasoningTraceBar(trimmedReasoning: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isReasoningExpanded.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: isReasoningExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    Image(systemName: "brain.head.profile")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(s(currentReasoningActive ? "qa_studio.qa.reasoning.live" : "qa_studio.qa.reasoning.title"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentAi)

                    if !trimmedReasoning.isEmpty {
                        Text(SelectionStreamingQaL10n.format("qa_studio.qa.reasoning.chars", localeCode: localeCode, Int64(trimmedReasoning.count)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                    }

                    Spacer(minLength: 4)

                    if let ttft = currentTtftMs, ttft > 0 {
                        Text(SelectionStreamingQaL10n.format("qa_studio.qa.telemetry.ttft", localeCode: localeCode, Int64(ttft)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    if currentGlossaryCount > 0 {
                        Text(SelectionStreamingQaL10n.format("qa_studio.qa.telemetry.glossary", localeCode: localeCode, Int64(currentGlossaryCount)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentSuccess)
                    }
                }
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if isReasoningExpanded && !trimmedReasoning.isEmpty {
                ScrollView(.vertical, showsIndicators: true) {
                    Text(trimmedReasoning)
                        .font(.system(size: 11, weight: .regular, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxHeight: 84)
                .padding(6)
                .background(shape.fill(palette.surfaceCard.opacity(0.75)))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.32 : 0.45)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.20), lineWidth: 1))
    }

    private var historyDisclosureSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isHistoryExpanded.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isHistoryExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                    Text(SelectionStreamingQaL10n.format("qa_studio.qa.history.title", localeCode: localeCode, Int64(history.count)))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                }
                .foregroundStyle(palette.inkTertiary)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if isHistoryExpanded {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(history) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.question)
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkSecondary)
                            Text(item.answer)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    }
                }
            }
        }
    }

    // MARK: - Stream Execution & Cleanup

    private func submitQuestion(_ rawQuestion: String, preset: SelectionQuickAskPreset?) {
        let trimmed = rawQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        archiveSettledTurnIfNeeded()
        demoStreamTask?.cancel()
        demoStreamTask = nil
        localError = nil
        copiedAnswer = false
        activeQuestion = trimmed
        settledAnswer = ""
        settledReasoning = ""
        settledTtftMs = nil
        settledGlossaryCount = 0
        settledWasCanceled = false
        settledIsDemo = false

        if let store, store.settings.ai.enabled {
            let built = SelectionStreamingQaEngine.buildFollowUpPrompt(
                selection: selection,
                question: trimmed,
                preset: preset,
                emailSubject: emailSubject,
                senderLabel: senderLabel,
                emailExcerpt: emailExcerpt,
                targetLanguage: targetLanguage,
                localeCode: localeCode
            )
            let isDemo = store.isDemoMode || store.launchDemoMode
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemo, localeCode: localeCode)
            let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

            isStartingLiveStream = true
            isReasoningExpanded = true
            Task { @MainActor in
                let started = await hub.start(
                    client: store.client,
                    prompt: built.prompt,
                    system: built.system,
                    scenario: .analysis,
                    outputLanguage: targetLanguage.aiLanguageCode,
                    responseFormat: nil,
                    glossary: glossaryParams,
                    injectStoredGlossary: true
                )
                isStartingLiveStream = false
                if started {
                    if let activeId = hub.activeStreamId, hub.isStreaming {
                        ownedStreamId = activeId
                    } else {
                        snapshotFromHub()
                        ownedStreamId = nil
                    }
                } else {
                    ownedStreamId = nil
                    if let err = hub.errorMessage, !err.isEmpty {
                        localError = err
                    }
                }
            }
            return
        }

        if isDemoMode {
            runDemoStream(question: trimmed, preset: preset)
        } else {
            localError = s("qa_studio.qa.error.ai_disabled")
        }
    }

    private func runDemoStream(question: String, preset: SelectionQuickAskPreset?) {
        let generated = SelectionStreamingQaEngine.demoStreamingResponse(
            selectionText: selection.text,
            question: question,
            preset: preset,
            targetLanguage: targetLanguage,
            localeCode: localeCode
        )
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: true, localeCode: localeCode)
        let demoGlossaryCount = TranslationGlossaryStore.shared.enabledCount

        isDemoStreaming = true
        isDemoReasoningActive = true
        demoStreamedText = ""
        demoReasoningText = ""
        demoTtftMs = 92
        settledIsDemo = true
        settledGlossaryCount = demoGlossaryCount

        demoStreamTask = Task { @MainActor in
            for step in generated.reasoning {
                guard !Task.isCancelled else { return }
                demoReasoningText.append(step)
                if !reduceMotion {
                    try? await Task.sleep(for: .milliseconds(90))
                }
            }
            guard !Task.isCancelled else { return }
            isDemoReasoningActive = false

            for chunk in generated.answerChunks {
                guard !Task.isCancelled else { return }
                demoStreamedText.append(chunk)
                if !reduceMotion {
                    try? await Task.sleep(for: .milliseconds(26))
                }
            }
            guard !Task.isCancelled else { return }
            settledAnswer = demoStreamedText
            settledReasoning = demoReasoningText
            settledTtftMs = demoTtftMs
            settledGlossaryCount = demoGlossaryCount
            settledIsDemo = true
            isDemoStreaming = false
            isDemoReasoningActive = false
        }
    }

    private func stopStreaming() {
        if isDemoStreaming {
            demoStreamTask?.cancel()
            demoStreamTask = nil
            isDemoStreaming = false
            isDemoReasoningActive = false
            settledAnswer = demoStreamedText
            settledReasoning = demoReasoningText
            settledTtftMs = demoTtftMs
            settledWasCanceled = true
            return
        }
        cancelActiveStreamIfOwned()
    }

    private func cancelActiveStreamIfOwned() {
        guard let store else { return }
        if isLiveStreamOwnedHere {
            Task { @MainActor in
                await AiCompleteStreamHub.shared.cancel(using: store.client)
            }
        }
        ownedStreamId = nil
        isStartingLiveStream = false
    }

    private func snapshotFromHub() {
        settledAnswer = hub.streamedText
        settledReasoning = hub.reasoningText
        settledTtftMs = hub.ttftMs
        settledGlossaryCount = hub.glossaryInjectedCount
        settledWasCanceled = hub.wasCanceled
        settledIsDemo = hub.isDemoStream
        if let err = hub.errorMessage, !err.isEmpty {
            localError = err
        }
    }

    private func archiveSettledTurnIfNeeded() {
        let prevQ = activeQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        let prevA = currentAnswerText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prevQ.isEmpty, !prevA.isEmpty else { return }
        let item = SelectionQaHistoryItem(
            question: prevQ,
            answer: prevA,
            reasoning: currentReasoningText.trimmingCharacters(in: .whitespacesAndNewlines),
            isDemo: currentIsDemoBadge
        )
        history.insert(item, at: 0)
        if history.count > 5 {
            history = Array(history.prefix(5))
        }
    }

    private func cleanupStreamsAndResetAll() {
        cancelActiveStreamIfOwned()
        demoStreamTask?.cancel()
        demoStreamTask = nil
        isDemoStreaming = false
        isDemoReasoningActive = false
        customQuestion = ""
        activeQuestion = ""
        demoStreamedText = ""
        demoReasoningText = ""
        settledAnswer = ""
        settledReasoning = ""
        settledTtftMs = nil
        settledGlossaryCount = 0
        settledWasCanceled = false
        localError = nil
        history = []
    }

    private func copyAnswer(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedAnswer = true
        }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                copiedAnswer = false
            }
        }
    }
}
