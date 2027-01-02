import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Interactive macOS Studio sheet for running and orchestrating Multi-Step AI Bilingual
/// Email Playbooks with live Responses API streaming, reasoning traces, Human-in-the-Loop
/// intermediate step editing, Markdown dossier export, and 1-click Compose handoff.
package struct AiEmailPlaybooksStudioSheetView: View {
    private enum StudioMode: String, CaseIterable {
        case run
        case edit
    }

    @Bindable package var store: AppStore
    package let detail: MessageDetail?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.plumePalette) private var palette

    @State private var playbookStore = AiEmailPlaybookStore.shared
    @State private var selectedPlaybookId: String = ""
    @State private var studioMode: StudioMode = .run
    @State private var stepStates: [String: AiPlaybookStepRunState] = [:]
    @State private var isChainRunning: Bool = false
    @State private var activeStepIndex: Int? = nil
    @State private var activeOwnedStreamId: String? = nil
    @State private var chainTask: Task<Void, Never>? = nil

    @State private var editorDraft: AiEmailPlaybook? = nil
    @State private var editorError: String? = nil
    @State private var pendingDeleteId: String? = nil
    @State private var dossierCopied: Bool = false
    @State private var copyFeedbackTask: Task<Void, Never>? = nil

    package init(store: AppStore, detail: MessageDetail? = nil) {
        self.store = store
        self.detail = detail
    }

    private var locale: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var canRunAi: Bool { store.settings.ai.enabled || isDemoActive }

    private func t(_ key: String) -> String {
        AiEmailPlaybookL10n.string(key, localeCode: locale)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = AiEmailPlaybookL10n.resolvedLocaleCode(from: locale)
        return String(format: t(key), locale: Locale(identifier: resolved), arguments: args)
    }

    private var selectedPlaybook: AiEmailPlaybook? {
        playbookStore.playbooks.first(where: { $0.id == selectedPlaybookId })
            ?? playbookStore.playbooks.first
    }

    private var emailContext: AiPlaybookEmailContext {
        AiEmailPlaybookEngine.makeContext(
            from: detail,
            threadMessages: detail == nil ? [] : store.threadMessages,
            localeCode: locale
        )
    }

    private var orderedStepStates: [AiPlaybookStepRunState] {
        guard let pb = selectedPlaybook else { return [] }
        return pb.steps.map { step in
            stepStates[step.id] ?? AiPlaybookStepRunState(stepId: step.id)
        }
    }

    private var completedStepCount: Int {
        orderedStepStates.filter { $0.status.isCompleted || $0.hasOutput }.count
    }

    private var hasAnyOutput: Bool {
        orderedStepStates.contains(where: \.hasOutput)
    }

    private var finalReplyCandidate: String? {
        guard let pb = selectedPlaybook else { return nil }
        return AiEmailPlaybookEngine.extractFinalReplyBody(playbook: pb, stepStates: orderedStepStates)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            HStack(spacing: 0) {
                AiEmailPlaybookSidebarView(
                    pinnedPlaybooks: playbookStore.pinnedPlaybooks,
                    unpinnedPlaybooks: playbookStore.unpinnedPlaybooks,
                    selectedPlaybookId: selectedPlaybook?.id,
                    isChainRunning: isChainRunning,
                    localeCode: locale,
                    onSelect: selectPlaybook,
                    onCreateNew: createNewPlaybookDraft,
                    onImport: importPlaybooksPanel,
                    onExport: exportPlaybooksPanel,
                    onResetBuiltIns: {
                        playbookStore.resetBuiltIns()
                        store.showActionToast(t("toast.restored"))
                    }
                )
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                mainWorkspaceColumn
            }

            footerBar
        }
        .frame(minWidth: 960, idealWidth: 1060, minHeight: 640, idealHeight: 740)
        .background(palette.canvasDetail)
        .onAppear {
            playbookStore.configureDemoModeIfNeeded(isDemo: isDemoActive)
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: locale)
            if selectedPlaybookId.isEmpty || !playbookStore.playbooks.contains(where: { $0.id == selectedPlaybookId }) {
                selectedPlaybookId = playbookStore.pinnedPlaybooks.first?.id
                    ?? playbookStore.playbooks.first?.id
                    ?? ""
            }
        }
        .onDisappear {
            cancelRunningChain(markCanceled: false)
            copyFeedbackTask?.cancel()
            copyFeedbackTask = nil
        }
    }

    // MARK: - Top Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                Image(systemName: "flowchart")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(t("studio.title"))
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                Text(t("studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if isDemoActive && !store.settings.ai.enabled {
                Text(t("studio.badge.demo"))
                    .plumeFont(PlumeTypography.keycap)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentWarning)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.accentWarningSoft))
            }

            Picker("", selection: $studioMode) {
                Text(t("studio.mode.run")).tag(StudioMode.run)
                Text(t("studio.mode.edit")).tag(StudioMode.edit)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 190)
            .onChange(of: studioMode) { _, newMode in
                if newMode == .edit, let pb = selectedPlaybook {
                    loadEditorDraft(from: pb)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Main Workspace

    private var mainWorkspaceColumn: some View {
        Group {
            if studioMode == .edit, let draftBinding = Binding($editorDraft) {
                let draft = draftBinding.wrappedValue
                let canDelete = !draft.isBuiltIn
                    && playbookStore.playbooks.contains(where: { $0.id == draft.id })
                AiEmailPlaybookOrchestrationEditorView(
                    draft: draftBinding,
                    canDeleteSavedCustom: canDelete,
                    editorError: editorError,
                    pendingDeleteId: $pendingDeleteId,
                    localeCode: locale,
                    onAddStep: { appendNewStep(to: draftBinding) },
                    onSave: saveEditorDraft,
                    onConfirmDelete: { deleteId in
                        if playbookStore.deleteCustomPlaybook(id: deleteId) {
                            pendingDeleteId = nil
                            selectedPlaybookId = playbookStore.playbooks.first?.id ?? ""
                            studioMode = .run
                            store.showActionToast(t("toast.deleted"))
                        }
                    }
                )
            } else if let pb = selectedPlaybook {
                runWorkspaceView(playbook: pb)
            } else {
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func runWorkspaceView(playbook: AiEmailPlaybook) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if !canRunAi {
                    AiObservabilityNoticeBanner(text: t("run.ai_disabled_banner"), isError: false)
                }

                AiEmailPlaybookHeroControlsCard(
                    playbook: playbook,
                    isChainRunning: isChainRunning,
                    activeStepIndex: activeStepIndex,
                    canRunAi: canRunAi,
                    hasStepStates: !stepStates.isEmpty,
                    localeCode: locale,
                    onTogglePin: { playbookStore.togglePin(id: playbook.id) },
                    onDuplicate: {
                        if let duplicated = playbookStore.duplicatePlaybook(id: playbook.id, localeCode: locale) {
                            selectedPlaybookId = duplicated.id
                            loadEditorDraft(from: duplicated)
                            studioMode = .edit
                            store.showActionToast(t("toast.duplicated"))
                        }
                    },
                    onRunAll: { startChain(playbook: playbook, startIndex: 0, onlySingleStep: false) },
                    onStop: { cancelRunningChain(markCanceled: true) },
                    onClear: { stepStates = [:] }
                )

                AiEmailPlaybookContextBannerView(
                    context: emailContext,
                    threadCount: detail == nil ? 0 : store.threadMessages.count,
                    localeCode: locale
                )

                HStack(spacing: 6) {
                    Image(systemName: "hand.point.up.left")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.accentAi)
                    Text(t("run.hitl_hint"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.horizontal, 4)

                VStack(spacing: 0) {
                    ForEach(Array(playbook.steps.enumerated()), id: \.element.id) { idx, step in
                        AiEmailPlaybookStepCardView(
                            stepIndex: idx,
                            totalSteps: playbook.steps.count,
                            step: step,
                            runState: stepStates[step.id] ?? AiPlaybookStepRunState(stepId: step.id),
                            isChainRunning: isChainRunning,
                            canTriggerRun: canRunAi,
                            localeCode: locale,
                            onUpdateOutput: { edited in
                                var st = stepStates[step.id] ?? AiPlaybookStepRunState(stepId: step.id)
                                st.outputText = edited
                                st.isEditedByUser = true
                                if st.status == .idle {
                                    st.status = .completed
                                }
                                stepStates[step.id] = st
                            },
                            onRerunSingleStep: {
                                startChain(playbook: playbook, startIndex: idx, onlySingleStep: true)
                            },
                            onContinueFromHere: {
                                startChain(playbook: playbook, startIndex: idx + 1, onlySingleStep: false)
                            }
                        )

                        if idx + 1 < playbook.steps.count {
                            stepConnectorDivider
                        }
                    }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var stepConnectorDivider: some View {
        HStack(spacing: 6) {
            Rectangle()
                .fill(palette.borderStrong)
                .frame(width: 1.5, height: 18)
                .padding(.leading, 23)
            Image(systemName: "arrow.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
            Text("{{prev_output}}")
                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.inkTertiary)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 1)
    }

    // MARK: - Footer Handoff Bar

    private var footerBar: some View {
        SettingsFooterBar {
            HStack(spacing: PlumeMetrics.space2) {
                if let pb = selectedPlaybook {
                    HStack(spacing: 6) {
                        Image(systemName: completedStepCount == pb.steps.count && completedStepCount > 0 ? "checkmark.circle.fill" : "sparkles")
                            .font(.system(size: 12))
                            .foregroundStyle(completedStepCount > 0 ? palette.accentSuccess : palette.inkTertiary)
                        Text(
                            completedStepCount > 0
                                ? tf("footer.status.completed", Int64(completedStepCount), Int64(pb.steps.count))
                                : tf("footer.status.ready", Int64(pb.steps.count))
                        )
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    }
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button(action: copyFullDossier) {
                    HStack(spacing: 5) {
                        Image(systemName: dossierCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(t(dossierCopied ? "footer.copied_dossier" : "footer.copy_dossier"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .disabled(!hasAnyOutput)

                Button(action: sendFinalResultToCompose) {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(t("footer.send_compose"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()
                .disabled(finalReplyCandidate == nil || isChainRunning)

                Button(t("footer.done")) {
                    dismiss()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .keyboardShortcut(.escape, modifiers: [])
            }
        }
    }

    // MARK: - Live Streaming Chain Execution

    private func startChain(playbook: AiEmailPlaybook, startIndex: Int, onlySingleStep: Bool) {
        guard canRunAi, !playbook.steps.isEmpty, startIndex >= 0, startIndex < playbook.steps.count else {
            return
        }
        cancelRunningChain(markCanceled: false)

        let endIndex = onlySingleStep ? startIndex : (playbook.steps.count - 1)
        let targetRange = startIndex...endIndex

        for idx in targetRange {
            let sid = playbook.steps[idx].id
            stepStates[sid] = AiPlaybookStepRunState(
                stepId: sid,
                status: idx == startIndex ? .running : .queued
            )
        }

        isChainRunning = true
        activeStepIndex = startIndex

        let ctx = emailContext
        let currentLocale = locale
        let client = store.client
        let shouldRunLocalDemo = isDemoActive && (!store.settings.ai.enabled || !store.isConnected)
        let allowDemoFallback = isDemoActive
        let enabledGlossaryCount = TranslationGlossaryStore.shared.enabledCount

        chainTask = Task { @MainActor in
            let hub = AiCompleteStreamHub.shared
            var aborted = false

            for idx in targetRange {
                if Task.isCancelled {
                    aborted = true
                    break
                }

                let step = playbook.steps[idx]
                activeStepIndex = idx

                var runningState = AiPlaybookStepRunState(stepId: step.id, status: .running)
                stepStates[step.id] = runningState

                let priorOutputs: [String] = playbook.steps.prefix(idx).map { priorStep in
                    stepStates[priorStep.id]?.outputText ?? ""
                }

                if shouldRunLocalDemo {
                    let ok = await runDemoStep(
                        playbook: playbook, step: step, stepIndex: idx,
                        context: ctx, priorOutputs: priorOutputs,
                        localeCode: currentLocale, enabledGlossaryCount: enabledGlossaryCount
                    )
                    if !ok { aborted = true; break }
                    continue
                }

                let request = AiEmailPlaybookEngine.interpolateStepPrompt(
                    step: step,
                    stepIndex: idx,
                    context: ctx,
                    priorOutputs: priorOutputs,
                    localeCode: currentLocale
                )
                let localGlossary: [TranslationGlossaryParam]? = step.injectStoredGlossary
                    ? TranslationGlossaryStore.shared.rpcGlossaryParams
                    : nil

                let started = await hub.start(
                    client: client,
                    prompt: request.prompt,
                    system: request.system,
                    scenario: step.scenario,
                    outputLanguage: request.resolvedOutputLanguage,
                    responseFormat: nil,
                    glossary: localGlossary,
                    injectStoredGlossary: step.injectStoredGlossary
                )

                if !started {
                    if allowDemoFallback {
                        let ok = await runDemoStep(
                            playbook: playbook, step: step, stepIndex: idx,
                            context: ctx, priorOutputs: priorOutputs,
                            localeCode: currentLocale, enabledGlossaryCount: enabledGlossaryCount
                        )
                        if !ok { aborted = true; break }
                        continue
                    }
                    runningState.status = .failed(hub.errorMessage ?? "Stream failed to start")
                    runningState.elapsedMs = hub.elapsedMs
                    stepStates[step.id] = runningState
                    aborted = true
                    break
                }

                let ownedStreamId = hub.activeStreamId
                activeOwnedStreamId = ownedStreamId

                while hub.isStreaming && hub.activeStreamId == ownedStreamId && !Task.isCancelled {
                    applyHubSnapshot(hub, to: &runningState, isReasoningActive: hub.isReasoningActive)
                    stepStates[step.id] = runningState
                    try? await Task.sleep(for: .milliseconds(60))
                }

                if activeOwnedStreamId == ownedStreamId { activeOwnedStreamId = nil }

                if Task.isCancelled {
                    if let ownedStreamId, hub.activeStreamId == ownedStreamId {
                        await hub.cancel(using: client)
                    }
                    runningState.isReasoningActive = false
                    runningState.status = .canceled
                    stepStates[step.id] = runningState
                    aborted = true
                    break
                }

                if let ownedStreamId, hub.activeStreamId != ownedStreamId, hub.isStreaming {
                    runningState.isReasoningActive = false
                    runningState.status = .canceled
                    stepStates[step.id] = runningState
                    aborted = true
                    break
                }

                applyHubSnapshot(hub, to: &runningState, isReasoningActive: false)
                if hub.wasCanceled {
                    runningState.status = .canceled
                    stepStates[step.id] = runningState
                    aborted = true
                    break
                } else if let err = hub.errorMessage, !err.isEmpty {
                    runningState.status = .failed(err)
                    stepStates[step.id] = runningState
                    aborted = true
                    break
                }
                runningState.status = .completed
                stepStates[step.id] = runningState
            }

            if aborted {
                for idx in targetRange where stepStates[playbook.steps[idx].id]?.status == .queued {
                    stepStates[playbook.steps[idx].id]?.status = .idle
                }
            }

            activeOwnedStreamId = nil
            isChainRunning = false
            activeStepIndex = nil
        }
    }

    private func applyHubSnapshot(
        _ hub: AiCompleteStreamHub,
        to state: inout AiPlaybookStepRunState,
        isReasoningActive: Bool
    ) {
        state.outputText = hub.streamedText
        state.reasoningText = hub.reasoningText
        state.isReasoningActive = isReasoningActive
        state.ttftMs = hub.ttftMs
        state.elapsedMs = hub.elapsedMs
        state.charsPerSecond = hub.charsPerSecond
        state.glossaryInjectedCount = hub.glossaryInjectedCount
    }

    private func runDemoStep(
        playbook: AiEmailPlaybook,
        step: AiEmailPlaybookStep,
        stepIndex: Int,
        context: AiPlaybookEmailContext,
        priorOutputs: [String],
        localeCode: String,
        enabledGlossaryCount: Int
    ) async -> Bool {
        await AiEmailPlaybookDemoStreamer.streamStep(
            playbook: playbook, step: step, stepIndex: stepIndex,
            context: context, priorOutputs: priorOutputs,
            localeCode: localeCode, enabledGlossaryCount: enabledGlossaryCount,
            reduceMotion: reduceMotion
        ) { updated in
            stepStates[step.id] = updated
        }
    }

    private func cancelRunningChain(markCanceled: Bool) {
        chainTask?.cancel()
        chainTask = nil
        let ownedId = activeOwnedStreamId
        activeOwnedStreamId = nil
        if let ownedId, AiCompleteStreamHub.shared.isStreaming, AiCompleteStreamHub.shared.activeStreamId == ownedId {
            let client = store.client
            Task { @MainActor in
                await AiCompleteStreamHub.shared.cancel(using: client)
            }
        }
        if markCanceled, let pb = selectedPlaybook {
            for step in pb.steps {
                if stepStates[step.id]?.status == .running {
                    stepStates[step.id]?.status = .canceled
                    stepStates[step.id]?.isReasoningActive = false
                } else if stepStates[step.id]?.status == .queued {
                    stepStates[step.id]?.status = .idle
                }
            }
        }
        isChainRunning = false
        activeStepIndex = nil
    }

    // MARK: - Selection, Editing & Handoff Helpers

    private func selectPlaybook(_ pb: AiEmailPlaybook) {
        guard !isChainRunning else { return }
        selectedPlaybookId = pb.id
        stepStates = [:]
        pendingDeleteId = nil
        editorError = nil
        if studioMode == .edit {
            loadEditorDraft(from: pb)
        }
    }

    private func loadEditorDraft(from pb: AiEmailPlaybook) {
        var copy = pb
        copy.name = pb.resolvedName(localeCode: locale)
        copy.summary = pb.resolvedSummary(localeCode: locale)
        copy.steps = pb.steps.map { step in
            var s = step
            s.title = step.resolvedTitle(localeCode: locale)
            s.promptTemplate = step.resolvedPromptTemplate(localeCode: locale)
            return s
        }
        editorDraft = copy
        editorError = nil
        pendingDeleteId = nil
    }

    private func createNewPlaybookDraft() {
        let isZh = AiEmailPlaybookL10n.resolvedLocaleCode(from: locale) == "zh-Hans"
        editorDraft = AiEmailPlaybook(
            id: "custom-pb-\(UUID().uuidString.lowercased())",
            name: isZh ? "自定义多步双语剧本" : "Custom Bilingual Playbook",
            summary: isZh ? "分析邮件核心事实并生成目标语回复草稿。" : "Extract key email facts and draft a target-language reply.",
            icon: "flowchart",
            isBuiltIn: false,
            isPinned: false,
            steps: [
                AiEmailPlaybookStep(
                    title: isZh ? "核心要点提炼" : "Core Fact Extraction",
                    icon: "character.book.closed",
                    scenario: .analysis,
                    languageMode: .bilingual,
                    injectStoredGlossary: true,
                    promptTemplate: isZh
                        ? "请提取 {{sender}} 邮件（“{{subject}}”）的核心诉求、关键日期与数字：\n\n{{body}}"
                        : "Extract core requests, key dates, and figures from {{sender}}'s email (\"{{subject}}\"):\n\n{{body}}",
                    isReplyDraftStep: false
                ),
                AiEmailPlaybookStep(
                    title: isZh ? "生成回复草稿" : "Draft Target Reply",
                    icon: "square.and.pencil",
                    scenario: .compose,
                    languageMode: .matchSender,
                    injectStoredGlossary: true,
                    promptTemplate: isZh
                        ? "基于上一步要点，用 {{sender_language}} 给 {{sender}} 起草简洁专业的回复正文：\n\n{{prev_output}}"
                        : "Based on Step 1 below, draft a concise, professional reply to {{sender}} in {{sender_language}}:\n\n{{prev_output}}",
                    isReplyDraftStep: true
                ),
            ]
        )
        editorError = nil
        pendingDeleteId = nil
        studioMode = .edit
    }

    private func appendNewStep(to draft: Binding<AiEmailPlaybook>) {
        guard draft.wrappedValue.steps.count < AiEmailPlaybookEngine.maxStepsPerPlaybook else { return }
        let idx = draft.wrappedValue.steps.count + 1
        let isZh = AiEmailPlaybookL10n.resolvedLocaleCode(from: locale) == "zh-Hans"
        draft.wrappedValue.steps.append(
            AiEmailPlaybookStep(
                title: isZh ? "第 \(idx) 步处理" : "Step \(idx) Action",
                icon: "sparkles",
                scenario: .analysis,
                languageMode: .followUi,
                injectStoredGlossary: true,
                promptTemplate: isZh
                    ? "基于上一步输出继续处理：\n\n{{prev_output}}"
                    : "Continue from the previous step output:\n\n{{prev_output}}",
                isReplyDraftStep: false
            )
        )
    }

    private func saveEditorDraft() {
        guard let draft = editorDraft else { return }
        do {
            let saved = try playbookStore.savePlaybook(draft, localeCode: locale)
            selectedPlaybookId = saved.id
            editorError = nil
            stepStates = [:]
            studioMode = .run
            store.showActionToast(t("toast.saved"))
        } catch let err as AiPlaybookStoreError {
            editorError = err.localizedDescription(localeCode: locale)
        } catch {
            editorError = error.localizedDescription
        }
    }

    private func copyFullDossier() {
        guard let pb = selectedPlaybook else { return }
        let markdown = AiEmailPlaybookEngine.compileFullMarkdownDossier(
            playbook: pb,
            context: emailContext,
            stepStates: orderedStepStates,
            localeCode: locale
        )
        let pbPaste = NSPasteboard.general
        pbPaste.clearContents()
        pbPaste.setString(markdown, forType: .string)

        copyFeedbackTask?.cancel()
        dossierCopied = true
        store.showActionToast(t("toast.copied_dossier"))
        copyFeedbackTask = Task {
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            await MainActor.run { dossierCopied = false }
        }
    }

    private func sendFinalResultToCompose() {
        guard let replyBody = finalReplyCandidate else { return }
        if let detail {
            store.expandQuickReplyToCompose(detail: detail, replyAll: false, body: replyBody)
        } else {
            let ctx = emailContext
            store.prepareNewCompose()
            store.composeState.to = ctx.senderAddress
            store.composeState.subject = ctx.subject.lowercased().hasPrefix("re:") ? ctx.subject : "Re: \(ctx.subject)"
            let existing = store.composeState.body
            store.composeState.body = existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? replyBody
                : (replyBody + "\n" + existing)
        }
        openWindow(id: "compose")
        store.onRestoreComposeWindow?()
        store.showActionToast(t("toast.sent_compose"))
        dismiss()
    }

    private func exportPlaybooksPanel() {
        switch AiEmailPlaybooksJsonPanelHelper.exportPlaybooks(store: playbookStore) {
        case .success(let count):
            store.showActionToast(tf("toast.exported", Int64(count)))
        case .failure(let err):
            editorError = err.localizedDescription
        case nil:
            break
        }
    }

    private func importPlaybooksPanel() {
        switch AiEmailPlaybooksJsonPanelHelper.importPlaybooks(store: playbookStore) {
        case .success(let result):
            store.showActionToast(tf("toast.imported", Int64(result.importedCount)))
        case .failure(let err as AiPlaybookStoreError):
            editorError = err.localizedDescription(localeCode: locale)
        case .failure(let err):
            editorError = err.localizedDescription
        case nil:
            break
        }
    }
}
