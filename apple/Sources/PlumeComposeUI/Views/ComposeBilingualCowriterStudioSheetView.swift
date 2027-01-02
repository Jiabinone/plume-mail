import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Modal studio sheet (`860×660`) for Compose AI Streaming Bilingual Co-Writer &
/// Thread-Grounded Continuation Studio. Streams live Responses API continuations via
/// `AiCompleteStreamHub.shared` with strict sheet-local stream ownership and progressive
/// `--demo` simulation when AI is disabled in demo mode.
package struct ComposeBilingualCowriterStudioSheetView: View {
    @Bindable package var store: AppStore
    package let onDraftMutated: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var targetLanguage: TranslationTargetLanguage
    @State private var selectedGoal: CowriterContinuationGoal = .continueThought
    @State private var intentHint: String = ""
    @State private var voiceContext: CowriterVoiceContext? = nil

    // Sheet-owned streaming state (strictly isolated from unrelated streams)
    @State private var ownedStreamId: String? = nil
    @State private var awaitingStreamOwnership: Bool = false
    @State private var isStreamingLocal: Bool = false
    @State private var isReasoningActiveLocal: Bool = false
    @State private var streamedTextLocal: String = ""
    @State private var reasoningTextLocal: String = ""
    @State private var errorMessageLocal: String? = nil
    @State private var wasCanceledLocal: Bool = false
    @State private var ttftMsLocal: Int? = nil
    @State private var elapsedMsLocal: Int = 0
    @State private var charsPerSecondLocal: Double = 0
    @State private var glossaryInjectedLocal: Int = 0
    @State private var isReasoningExpanded: Bool = true
    @State private var parseResult: CowriterStreamParseResult = CowriterStreamParseResult()

    @State private var lastInsertSnapshot: CowriterInsertSnapshot? = nil
    @State private var statusNote: String? = nil
    @State private var demoStreamTask: Task<Void, Never>? = nil

    private var hub: AiCompleteStreamHub { AiCompleteStreamHub.shared }
    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool {
        store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint
    }
    private var canRunStream: Bool {
        !isStreamingLocal && ((isAiEnabled && !isCloudBlockedByPrivacy) || isDemoActive)
    }

    package init(store: AppStore, onDraftMutated: @escaping () -> Void) {
        self.store = store
        self.onDraftMutated = onDraftMutated
        let resolved = ComposeBilingualCowriterEngine.resolveTargetLanguage(
            suggested: store.composeState.suggestedTranslateLanguage,
            draftSubject: store.composeState.subject,
            draftBody: store.composeState.body,
            threadDetail: store.selectedDetail,
            localeCode: store.effectiveLocaleCode
        )
        _targetLanguage = State(initialValue: resolved)
    }

    private func l(_ key: String) -> String {
        ComposeBilingualCowriterL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeBilingualCowriterL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private var editableDraftText: String {
        ComposeBilingualCowriterEngine.extractEditableDraftContext(
            store.composeState.body,
            activeSignature: store.activeComposeSignature
        ).editable
    }

    private var groundingContextText: String {
        let threadText = store.selectedDetail?.textBody ?? ""
        return "\(store.composeState.subject)\n\(editableDraftText)\n\(threadText)"
    }

    private var glossarySources: [String] {
        TranslationGlossaryStore.shared.enabledEntries.map(\.source)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                controlsPanel

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        statusBannerStack

                        if isReasoningActiveLocal || !reasoningTextLocal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            ComposeBilingualCowriterReasoningCardView(
                                reasoningText: reasoningTextLocal,
                                isReasoningActive: isReasoningActiveLocal,
                                ttftMs: ttftMsLocal,
                                elapsedMs: elapsedMsLocal,
                                charsPerSecond: charsPerSecondLocal,
                                glossaryInjectedCount: glossaryInjectedLocal,
                                localeCode: localeCode,
                                isExpanded: $isReasoningExpanded
                            )
                        }

                        if isStreamingLocal && parseResult.options.count < 3 {
                            ComposeBilingualCowriterStreamPreviewCardView(
                                streamedText: streamedTextLocal,
                                contextNotes: parseResult.contextNotes,
                                isStreaming: isStreamingLocal,
                                localeCode: localeCode
                            )
                        }

                        if parseResult.options.isEmpty && !isStreamingLocal {
                            ComposeBilingualCowriterEmptyStateView(
                                title: l("cowriter.empty.title"),
                                subtitle: l("cowriter.empty.subtitle")
                            )
                        } else {
                            ForEach(parseResult.options) { option in
                                ComposeBilingualCowriterOptionCardView(
                                    option: option,
                                    localeCode: localeCode,
                                    isStreaming: isStreamingLocal,
                                    onAppend: { applyOption(option, mode: .appendParagraph) },
                                    onReplaceLast: { applyOption(option, mode: .replaceLastParagraph) }
                                )
                            }
                        }
                    }
                    .padding(.bottom, PlumeMetrics.space2)
                }
            }
            .padding(PlumeMetrics.space4)
            .background(palette.canvasDetail)

            SettingsFooterBar { footerContent }
        }
        .frame(minWidth: 780, idealWidth: 880, minHeight: 580, idealHeight: 670)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            voiceContext = ComposeBilingualCowriterEngine.loadActiveVoiceContext(
                targetLanguage: targetLanguage,
                isDemo: isDemoActive,
                localeCode: localeCode
            )
            if isDemoActive && editableDraftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                loadSampleDraft(autoStream: true)
            }
        }
        .onChange(of: targetLanguage) { _, newLang in
            voiceContext = ComposeBilingualCowriterEngine.loadActiveVoiceContext(
                targetLanguage: newLang,
                isDemo: isDemoActive,
                localeCode: localeCode
            )
        }
        .onChange(of: hub.activeStreamId) { _, newId in
            handleHubActiveStreamChanged(newId)
        }
        .onChange(of: hub.streamedText) { _, _ in
            syncFromOwnedHubIfActive()
        }
        .onChange(of: hub.reasoningText) { _, _ in
            syncFromOwnedHubIfActive()
        }
        .onChange(of: hub.isStreaming) { _, _ in
            syncFromOwnedHubIfActive()
        }
        .onChange(of: hub.errorMessage) { _, _ in
            syncFromOwnedHubIfActive()
        }
        .onDisappear {
            cleanupOnDisappear()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "text.append")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("cowriter.sheet.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(l("cowriter.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let voiceContext {
                ComposeBilingualCowriterPillBadge(
                    text: lf("cowriter.badge.voice_fmt", voiceContext.profileName),
                    icon: "waveform.path.ecg",
                    fg: palette.accentAi,
                    bg: palette.accentAiSoft
                )
            }

            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            ComposeBilingualCowriterPillBadge(
                text: glossaryCount > 0 ? lf("cowriter.badge.glossary_fmt", Int64(glossaryCount)) : l("cowriter.badge.glossary_none"),
                icon: glossaryCount > 0 ? "lock.doc" : "doc.text",
                fg: glossaryCount > 0 ? palette.accentPrimary : palette.inkSecondary,
                bg: glossaryCount > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle
            )

            modePill

            Button(l("cowriter.sheet.done")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    @ViewBuilder
    private var modePill: some View {
        if isAiEnabled && !isCloudBlockedByPrivacy {
            let text = isLocalEndpoint
                ? lf("cowriter.badge.live_local_fmt", endpointHost)
                : lf("cowriter.badge.live_cloud_fmt", endpointHost)
            ComposeBilingualCowriterPillBadge(
                text: text,
                icon: "sparkles",
                fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft
            )
        } else if isDemoActive {
            ComposeBilingualCowriterPillBadge(
                text: l("cowriter.badge.demo"),
                icon: "wand.and.stars",
                fg: palette.accentAi,
                bg: palette.accentAiSoft
            )
        } else {
            ComposeBilingualCowriterPillBadge(
                text: l("cowriter.badge.ai_off"),
                icon: "bolt.slash",
                fg: palette.inkSecondary,
                bg: palette.surfaceSubtle
            )
        }
    }

    // MARK: - Controls Panel

    private var controlsPanel: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let draftChars = editableDraftText.trimmingCharacters(in: .whitespacesAndNewlines).count
        let hasThread = store.selectedDetail != nil
        let recipient = store.composeState.to.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                ComposeBilingualCowriterPillBadge(
                    text: lf("cowriter.grounding.draft_chars_fmt", Int64(draftChars)),
                    icon: "doc.plaintext",
                    fg: palette.inkSecondary,
                    bg: palette.surfaceSubtle
                )
                ComposeBilingualCowriterPillBadge(
                    text: hasThread ? l("cowriter.grounding.thread_linked") : l("cowriter.grounding.no_thread"),
                    icon: hasThread ? "link" : "square.and.pencil",
                    fg: hasThread ? palette.accentSuccess : palette.inkSecondary,
                    bg: hasThread ? palette.accentSuccessSoft : palette.surfaceSubtle
                )
                if !recipient.isEmpty {
                    ComposeBilingualCowriterPillBadge(
                        text: lf("cowriter.grounding.recipient_fmt", recipient),
                        icon: "person",
                        fg: palette.inkSecondary,
                        bg: palette.surfaceSubtle
                    )
                }

                Spacer(minLength: 4)

                Button {
                    loadSampleDraft(autoStream: false)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "text.badge.plus")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(l("cowriter.grounding.load_sample"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .disabled(isStreamingLocal)
            }

            HStack(spacing: PlumeMetrics.space3) {
                HStack(spacing: 6) {
                    Text(l("cowriter.controls.target_lang"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $targetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { lang in
                            Text(lang.nativeName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 136)
                    .disabled(isStreamingLocal)
                }

                Spacer(minLength: PlumeMetrics.space2)

                if isStreamingLocal {
                    Button {
                        stopStreaming()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 10, weight: .semibold))
                            Text(l("cowriter.action.stop"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                    .focusEffectDisabled()
                } else {
                    Button {
                        startStreaming()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(parseResult.options.isEmpty ? l("cowriter.action.stream") : l("cowriter.action.restream"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .focusEffectDisabled()
                    .disabled(!canRunStream)
                    .keyboardShortcut(.return, modifiers: .command)
                }
            }

            ComposeBilingualCowriterGoalStripView(
                selectedGoal: $selectedGoal,
                isDisabled: isStreamingLocal,
                localeCode: localeCode
            )

            // Optional Native-Language Intent Nudge
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(l("cowriter.controls.intent_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                    if !intentHint.isEmpty {
                        Button(l("cowriter.controls.clear_intent")) {
                            intentHint = ""
                        }
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .buttonStyle(.plain)
                        .disabled(isStreamingLocal)
                    }
                }
                TextField(l("cowriter.controls.intent_placeholder"), text: $intentHint)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceSubtle)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                    .disabled(isStreamingLocal)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Banners

    @ViewBuilder
    private var statusBannerStack: some View {
        if isCloudBlockedByPrivacy {
            ComposeBilingualCowriterNoticeBannerView(
                icon: "lock.shield",
                title: l("cowriter.notice.privacy_title"),
                subtitle: l("cowriter.notice.privacy_subtitle"),
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                openSettingsLabel: l("cowriter.action.open_settings"),
                onOpenSettings: { store.selectedSettingsTab = .ai; dismiss(); openSettings() }
            )
        } else if !isAiEnabled && !isDemoActive {
            ComposeBilingualCowriterNoticeBannerView(
                icon: "sparkles.slash",
                title: l("cowriter.notice.ai_disabled_title"),
                subtitle: l("cowriter.notice.ai_disabled_subtitle"),
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                openSettingsLabel: l("cowriter.action.open_settings"),
                onOpenSettings: { store.selectedSettingsTab = .ai; dismiss(); openSettings() }
            )
        }

        if let err = errorMessageLocal, !err.isEmpty {
            ComposeBilingualCowriterNoticeBannerView(
                icon: "exclamationmark.triangle.fill",
                title: err,
                tint: palette.accentDanger,
                bg: palette.accentDangerSoft
            )
        }
    }

    // MARK: - Footer

    private var footerContent: some View {
        HStack(spacing: PlumeMetrics.space2) {
            footerStatusView

            Spacer(minLength: PlumeMetrics.space2)

            if let snapshot = lastInsertSnapshot,
               store.composeState.body == snapshot.afterBody {
                Button {
                    undoLastInsert(snapshot)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(l("cowriter.action.undo_insert"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
            }

            Button(l("cowriter.sheet.done")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .focusEffectDisabled()
        }
    }

    private var footerStatusView: some View {
        HStack(spacing: 6) {
            if isStreamingLocal {
                ProgressView().controlSize(.small)
                Text(isReasoningActiveLocal ? l("cowriter.status.thinking") : l("cowriter.status.streaming"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentAi)
            } else if let statusNote {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentSuccess)
                Text(statusNote)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentSuccess)
                    .lineLimit(1)
            } else if wasCanceledLocal {
                Image(systemName: "stop.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentWarning)
                Text(l("cowriter.status.canceled"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentWarning)
            } else if !parseResult.options.isEmpty {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentSuccess)
                Text(l("cowriter.status.completed"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentSuccess)
            } else {
                Image(systemName: "sparkles")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.inkTertiary)
                Text(l("cowriter.status.ready"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            }
        }
    }

    // MARK: - Streaming Execution & Hub Isolation

    private func startStreaming() {
        guard canRunStream else { return }
        demoStreamTask?.cancel()
        demoStreamTask = nil

        errorMessageLocal = nil
        wasCanceledLocal = false
        statusNote = nil
        streamedTextLocal = ""
        reasoningTextLocal = ""
        ttftMsLocal = nil
        elapsedMsLocal = 0
        charsPerSecondLocal = 0
        glossaryInjectedLocal = 0
        parseResult = CowriterStreamParseResult()
        isReasoningExpanded = true

        if !isAiEnabled && isDemoActive {
            runDemoStream()
            return
        }

        let built = ComposeBilingualCowriterEngine.buildPrompt(
            draftSubject: store.composeState.subject,
            draftBody: store.composeState.body,
            activeSignature: store.activeComposeSignature,
            recipientSummary: store.composeState.to,
            threadDetail: store.selectedDetail,
            targetLanguage: targetLanguage,
            goal: selectedGoal,
            intentHint: intentHint,
            glossaryEntries: TranslationGlossaryStore.shared.enabledEntries,
            voiceContext: voiceContext,
            uiLocaleCode: localeCode
        )

        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        isStreamingLocal = true
        awaitingStreamOwnership = true
        ownedStreamId = nil

        Task {
            let started = await hub.start(
                client: store.client,
                prompt: built.prompt,
                system: built.system,
                scenario: .compose,
                outputLanguage: targetLanguage.aiLanguageCode,
                responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams,
                injectStoredGlossary: true
            )
            if !started {
                awaitingStreamOwnership = false
                if ownedStreamId == nil {
                    isStreamingLocal = false
                    errorMessageLocal = hub.errorMessage
                }
            }
        }
    }

    private func stopStreaming() {
        demoStreamTask?.cancel()
        demoStreamTask = nil

        if let sid = ownedStreamId, hub.activeStreamId == sid {
            let client = store.client
            Task {
                await hub.cancel(using: client)
            }
        }
        ownedStreamId = nil
        awaitingStreamOwnership = false
        isStreamingLocal = false
        isReasoningActiveLocal = false
        wasCanceledLocal = true
    }

    private func handleHubActiveStreamChanged(_ newId: String?) {
        if awaitingStreamOwnership, let newId {
            ownedStreamId = newId
            awaitingStreamOwnership = false
            syncFromOwnedHubIfActive()
            return
        }
        if let owned = ownedStreamId, let newId, newId != owned {
            // Another unrelated stream took over the shared hub; detach cleanly.
            ownedStreamId = nil
            awaitingStreamOwnership = false
            isStreamingLocal = false
            isReasoningActiveLocal = false
            return
        }
        if ownedStreamId != nil && newId == nil {
            syncFromOwnedHubIfActive()
            ownedStreamId = nil
        }
    }

    private func syncFromOwnedHubIfActive() {
        guard let owned = ownedStreamId else { return }
        guard hub.activeStreamId == owned || hub.activeStreamId == nil else { return }

        streamedTextLocal = hub.streamedText
        reasoningTextLocal = hub.reasoningText
        isReasoningActiveLocal = hub.isReasoningActive
        ttftMsLocal = hub.ttftMs
        elapsedMsLocal = hub.elapsedMs
        charsPerSecondLocal = hub.charsPerSecond
        glossaryInjectedLocal = hub.glossaryInjectedCount
        errorMessageLocal = hub.errorMessage
        wasCanceledLocal = hub.wasCanceled
        isStreamingLocal = hub.isStreaming

        if !streamedTextLocal.isEmpty {
            let parsed = ComposeBilingualCowriterEngine.parseResponse(
                streamedTextLocal,
                draftContext: groundingContextText,
                glossarySources: glossarySources,
                localeCode: localeCode
            )
            parseResult = parsed
        }
    }

    private func runDemoStream() {
        isStreamingLocal = true
        isReasoningActiveLocal = true
        glossaryInjectedLocal = TranslationGlossaryStore.shared.enabledCount
        let steps = ComposeBilingualCowriterEngine.demoReasoningSteps(
            targetLanguage: targetLanguage,
            goal: selectedGoal,
            intentHint: intentHint,
            localeCode: localeCode
        )
        let finalResult = ComposeBilingualCowriterEngine.demoResult(
            targetLanguage: targetLanguage,
            goal: selectedGoal,
            intentHint: intentHint,
            draftContext: groundingContextText,
            glossarySources: glossarySources,
            localeCode: localeCode
        )

        demoStreamTask = Task {
            let start = Date()
            for (idx, step) in steps.enumerated() {
                try? await Task.sleep(for: .milliseconds(160))
                guard !Task.isCancelled else { return }
                if ttftMsLocal == nil {
                    ttftMsLocal = max(42, Int(Date().timeIntervalSince(start) * 1000))
                }
                reasoningTextLocal += (idx == 0 ? "" : "\n") + step
                elapsedMsLocal = Int(Date().timeIntervalSince(start) * 1000)
                charsPerSecondLocal = Double(reasoningTextLocal.count) / max(0.1, Date().timeIntervalSince(start))
            }

            isReasoningActiveLocal = false
            var revealed: [CowriterContinuationOption] = []
            for opt in finalResult.options {
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled else { return }
                revealed.append(opt)
                streamedTextLocal += (streamedTextLocal.isEmpty ? "" : "\n\n") + opt.targetText
                elapsedMsLocal = Int(Date().timeIntervalSince(start) * 1000)
                charsPerSecondLocal = Double(streamedTextLocal.count) / max(0.1, Date().timeIntervalSince(start))
                parseResult = CowriterStreamParseResult(
                    options: revealed,
                    detectedDraftLanguage: finalResult.detectedDraftLanguage,
                    contextNotes: finalResult.contextNotes,
                    isPartial: revealed.count < finalResult.options.count
                )
            }
            parseResult = finalResult
            isStreamingLocal = false
        }
    }

    private func cleanupOnDisappear() {
        demoStreamTask?.cancel()
        demoStreamTask = nil
        if let sid = ownedStreamId, hub.activeStreamId == sid, hub.isStreaming {
            let client = store.client
            Task { @MainActor in
                await AiCompleteStreamHub.shared.cancel(using: client)
            }
        }
        ownedStreamId = nil
        awaitingStreamOwnership = false
    }

    // MARK: - Draft Insertion, Sample & Undo

    private func applyOption(_ option: CowriterContinuationOption, mode: CowriterInsertMode) {
        let before = store.composeState.body
        let updated = ComposeBilingualCowriterEngine.applyContinuation(
            option.targetText,
            mode: mode,
            currentFullBody: before,
            activeSignature: store.activeComposeSignature
        )
        guard updated != before else { return }
        store.composeState.body = updated
        store.composeState.suggestedTranslateLanguage = targetLanguage
        lastInsertSnapshot = CowriterInsertSnapshot(
            beforeBody: before,
            afterBody: updated,
            appliedOptionTitle: option.title,
            appliedMode: mode
        )
        statusNote = lf("cowriter.status.inserted_fmt", option.title)
        onDraftMutated()
        store.showActionToast(
            mode == .appendParagraph ? l("cowriter.toast.appended") : l("cowriter.toast.replaced_last")
        )
    }

    private func undoLastInsert(_ snapshot: CowriterInsertSnapshot) {
        store.composeState.body = snapshot.beforeBody
        lastInsertSnapshot = nil
        statusNote = l("cowriter.status.undone")
        onDraftMutated()
        store.showActionToast(l("cowriter.toast.undone"))
    }

    private func loadSampleDraft(autoStream: Bool) {
        let sample = ComposeBilingualCowriterEngine.loadSampleDraft(
            targetLanguage: targetLanguage,
            localeCode: localeCode
        )
        if store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            store.composeState.subject = sample.subject
        }
        let signature = store.activeComposeSignature
        store.composeState.body = ComposeSignatureHelper.applyPolishedBody(
            sample.body,
            toCurrentBody: store.composeState.body,
            activeSignature: signature
        )
        intentHint = sample.intentHint
        onDraftMutated()
        if !autoStream {
            store.showActionToast(l("cowriter.toast.loaded_sample"))
        } else {
            startStreaming()
        }
    }
}
