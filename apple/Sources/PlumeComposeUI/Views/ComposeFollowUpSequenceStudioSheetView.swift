import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Atelier studio sheet (`880×640`) for Compose AI Multi-Touch Cross-Language
/// Follow-Up Sequence Architect Studio. Streams structured 3-step or 4-step sequences via
/// `AiCompleteStreamHub.shared` with strict sheet-local ownership, fact guard verification,
/// editable bilingual timeline cards, Step 1 draft injection, and Step 2..N `saveDraft` staging.
package struct ComposeFollowUpSequenceStudioSheetView: View {
    @Bindable package var store: AppStore
    package let onDraftMutated: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette

    @State private var selectedGoal: FollowUpSequenceGoal = .partnershipProposal
    @State private var selectedCurve: FollowUpEscalationCurve = .balancedExecutive
    @State private var targetLanguage: FollowUpTargetLanguage
    @State private var stepCountOption: FollowUpStepCountOption = .threeSteps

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
    @State private var plan: FollowUpSequencePlan = FollowUpSequencePlan()

    @State private var isSavingFollowUpDrafts: Bool = false
    @State private var isCopiedPlaybook: Bool = false
    @State private var statusNote: String? = nil
    @State private var demoStreamTask: Task<Void, Never>? = nil
    @State private var copyPlaybookTask: Task<Void, Never>? = nil

    private var hub: AiCompleteStreamHub { AiCompleteStreamHub.shared }
    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool { store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint }
    private var canRunStream: Bool { !isStreamingLocal && ((isAiEnabled && !isCloudBlockedByPrivacy) || isDemoActive) }

    package init(store: AppStore, onDraftMutated: @escaping () -> Void) {
        self.store = store
        self.onDraftMutated = onDraftMutated
        let resolved = ComposeFollowUpSequenceEngine.resolveTargetLanguage(
            suggested: store.composeState.suggestedTranslateLanguage,
            draftSubject: store.composeState.subject,
            draftBody: store.composeState.body,
            recipients: store.composeState.to,
            threadDetail: store.selectedDetail,
            localeCode: store.effectiveLocaleCode
        )
        _targetLanguage = State(initialValue: resolved)
    }

    private func l(_ key: String) -> String { ComposeFollowUpSequenceL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String { ComposeFollowUpSequenceL10n.formatArgs(key, localeCode: localeCode, arguments: args) }

    private var editableDraftBody: String {
        ComposeBilingualCowriterEngine.extractEditableDraftContext(store.composeState.body, activeSignature: store.activeComposeSignature).editable
    }

    private var deliveryWindowSummary: String {
        ComposeFollowUpSequenceEngine.inferRecommendedDeliverySummary(recipients: store.composeState.to, targetLanguage: targetLanguage, localeCode: localeCode)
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
                            ComposeFollowUpSequenceReasoningCardView(
                                reasoningText: reasoningTextLocal, isReasoningActive: isReasoningActiveLocal,
                                ttftMs: ttftMsLocal, elapsedMs: elapsedMsLocal, charsPerSecond: charsPerSecondLocal,
                                glossaryInjectedCount: glossaryInjectedLocal, localeCode: localeCode, isExpanded: $isReasoningExpanded
                            )
                        }
                        if isStreamingLocal && plan.steps.count < stepCountOption.stepCount {
                            ComposeFollowUpSequenceStreamPreviewCardView(streamedText: streamedTextLocal, isStreaming: isStreamingLocal, localeCode: localeCode)
                        }
                        if !plan.steps.isEmpty {
                            ComposeFollowUpSequenceFactGuardBarView(factGuard: plan.factGuard, localeCode: localeCode)
                            ForEach($plan.steps) { $step in
                                ComposeFollowUpSequenceStepCardView(
                                    step: $step, isLastStep: step.id == plan.steps.last?.id,
                                    isStreaming: isStreamingLocal, localeCode: localeCode,
                                    onApplyToDraft: { applyStepToActiveDraft(step) }
                                )
                            }
                        } else if !isStreamingLocal {
                            ComposeFollowUpSequenceEmptyStateView(title: l("compose_seq.empty.title"), subtitle: l("compose_seq.empty.subtitle"))
                        }
                    }
                    .padding(.bottom, PlumeMetrics.space2)
                }
            }
            .padding(PlumeMetrics.space4)
            .background(palette.canvasDetail)
            SettingsFooterBar { footerContent }
        }
        .frame(minWidth: 800, idealWidth: 880, minHeight: 580, idealHeight: 640)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            if isDemoActive && editableDraftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                loadSampleDraft(autoStream: true)
            } else if isDemoActive && plan.steps.isEmpty {
                startStreaming()
            }
        }
        .onChange(of: plan.steps) { _, newSteps in
            plan.factGuard = ComposeFollowUpSequenceEngine.evaluateFactGuard(sourceText: "\(store.composeState.subject)\n\(editableDraftBody)", steps: newSteps)
        }
        .onChange(of: hub.activeStreamId) { _, newId in handleHubActiveStreamChanged(newId) }
        .onChange(of: hub.streamedText) { _, _ in syncFromOwnedHubIfActive() }
        .onChange(of: hub.reasoningText) { _, _ in syncFromOwnedHubIfActive() }
        .onChange(of: hub.isStreaming) { _, _ in syncFromOwnedHubIfActive() }
        .onChange(of: hub.errorMessage) { _, _ in syncFromOwnedHubIfActive() }
        .onDisappear { cleanupOnDisappear() }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("compose_seq.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(l("compose_seq.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            ComposeFollowUpSequencePillBadge(
                text: glossaryCount > 0 ? lf("compose_seq.badge.glossary_fmt", Int64(glossaryCount)) : l("compose_seq.badge.glossary_none"),
                icon: glossaryCount > 0 ? "lock.doc" : "doc.text",
                fg: glossaryCount > 0 ? palette.accentPrimary : palette.inkSecondary,
                bg: glossaryCount > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle
            )
            modePill
            Button(l("compose_seq.sheet.done")) { dismiss() }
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
            let text = isLocalEndpoint ? lf("compose_seq.badge.live_local_fmt", endpointHost) : lf("compose_seq.badge.live_cloud_fmt", endpointHost)
            ComposeFollowUpSequencePillBadge(
                text: text, icon: "sparkles",
                fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft
            )
        } else if isDemoActive {
            ComposeFollowUpSequencePillBadge(text: l("compose_seq.badge.demo"), icon: "wand.and.stars", fg: palette.accentAi, bg: palette.accentAiSoft)
        } else {
            ComposeFollowUpSequencePillBadge(text: l("compose_seq.badge.ai_off"), icon: "bolt.slash", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    // MARK: - Controls Panel

    private var controlsPanel: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let draftChars = editableDraftBody.trimmingCharacters(in: .whitespacesAndNewlines).count
        let recipient = store.composeState.to.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                ComposeFollowUpSequencePillBadge(text: lf("compose_seq.grounding.draft_chars_fmt", Int64(draftChars)), icon: "doc.plaintext", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                ComposeFollowUpSequencePillBadge(
                    text: recipient.isEmpty ? l("compose_seq.grounding.no_recipient") : lf("compose_seq.grounding.recipient_fmt", recipient),
                    icon: "person", fg: palette.inkSecondary, bg: palette.surfaceSubtle
                )
                ComposeFollowUpSequencePillBadge(text: lf("compose_seq.grounding.window_fmt", deliveryWindowSummary), icon: "clock.badge.checkmark", fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                Spacer(minLength: 4)
                Button { loadSampleDraft(autoStream: false) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "text.badge.plus").font(.system(size: 10.5, weight: .semibold))
                        Text(l("compose_seq.grounding.load_sample"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .disabled(isStreamingLocal)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(l("compose_seq.controls.goal_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                HStack(spacing: PlumeMetrics.space2) {
                    ForEach(FollowUpSequenceGoal.allCases) { goal in
                        let isSelected = selectedGoal == goal
                        let chipShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        Button { selectedGoal = goal } label: {
                            HStack(spacing: 5) {
                                Image(systemName: goal.sfSymbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(goal.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium).foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary).lineLimit(1)
                                    Text(goal.localizedSubtitle(localeCode: localeCode)).plumeFont(PlumeTypography.keycap).foregroundStyle(palette.inkTertiary).lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8).padding(.vertical, 5)
                            .background(chipShape.fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
                            .overlay(chipShape.strokeBorder(isSelected ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .disabled(isStreamingLocal)
                    }
                }
            }

            HStack(spacing: PlumeMetrics.space3) {
                labeledPicker(l("compose_seq.controls.target_lang"), width: 148) {
                    Picker("", selection: $targetLanguage) {
                        ForEach(FollowUpTargetLanguage.allCases) { lang in Text("\(lang.shortCode) · \(lang.nativeName)").tag(lang) }
                    }
                }
                labeledPicker(l("compose_seq.controls.curve_label"), width: 152) {
                    Picker("", selection: $selectedCurve) {
                        ForEach(FollowUpEscalationCurve.allCases) { curve in Text(curve.localizedTitle(localeCode: localeCode)).tag(curve) }
                    }
                }
                labeledPicker(l("compose_seq.controls.cadence_label"), width: 150) {
                    Picker("", selection: $stepCountOption) {
                        ForEach(FollowUpStepCountOption.allCases) { opt in Text(opt.localizedTitle(localeCode: localeCode)).tag(opt) }
                    }
                }
                Spacer(minLength: 4)
                if isStreamingLocal {
                    Button { stopStreaming() } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "stop.fill").font(.system(size: 10, weight: .semibold))
                            Text(l("compose_seq.action.stop"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                    .focusEffectDisabled()
                } else {
                    Button { startStreaming() } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold))
                            Text(plan.steps.isEmpty ? l("compose_seq.action.generate") : l("compose_seq.action.regenerate"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .focusEffectDisabled()
                    .disabled(!canRunStream)
                    .keyboardShortcut(.return, modifiers: .command)
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func labeledPicker<Content: View>(_ label: String, width: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 6) {
            Text(label).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            content().labelsHidden().frame(width: width).disabled(isStreamingLocal)
        }
    }

    // MARK: - Banners & Footer

    @ViewBuilder
    private var statusBannerStack: some View {
        if isCloudBlockedByPrivacy {
            ComposeFollowUpSequenceNoticeBannerView(
                icon: "lock.shield", title: l("compose_seq.notice.privacy_title"), subtitle: l("compose_seq.notice.privacy_subtitle"),
                tint: palette.accentWarning, bg: palette.accentWarningSoft,
                openSettingsLabel: l("compose_seq.action.open_settings"),
                onOpenSettings: { store.selectedSettingsTab = .ai; dismiss(); openSettings() }
            )
        } else if !isAiEnabled && !isDemoActive {
            ComposeFollowUpSequenceNoticeBannerView(
                icon: "sparkles.slash", title: l("compose_seq.notice.ai_disabled_title"), subtitle: l("compose_seq.notice.ai_disabled_subtitle"),
                tint: palette.accentWarning, bg: palette.accentWarningSoft,
                openSettingsLabel: l("compose_seq.action.open_settings"),
                onOpenSettings: { store.selectedSettingsTab = .ai; dismiss(); openSettings() }
            )
        }
        if let err = errorMessageLocal, !err.isEmpty {
            ComposeFollowUpSequenceNoticeBannerView(icon: "exclamationmark.triangle.fill", title: err, tint: palette.accentDanger, bg: palette.accentDangerSoft)
        }
    }

    private var footerContent: some View {
        HStack(spacing: PlumeMetrics.space2) {
            footerStatusView
            Spacer(minLength: PlumeMetrics.space2)

            if !plan.steps.isEmpty {
                Button { copyPlaybookMarkdown() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isCopiedPlaybook ? "checkmark" : "doc.on.doc").font(.system(size: 10.5, weight: .semibold))
                        Text(isCopiedPlaybook ? l("compose_seq.action.copied_markdown") : l("compose_seq.action.copy_markdown"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .disabled(isStreamingLocal)

                if plan.steps.count > 1 {
                    Button { Task { await saveFollowUpStepsAsDrafts() } } label: {
                        HStack(spacing: 5) {
                            if isSavingFollowUpDrafts {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "tray.and.arrow.down").font(.system(size: 10.5, weight: .semibold))
                            }
                            Text(isSavingFollowUpDrafts ? l("compose_seq.action.saving_drafts") : lf("compose_seq.action.save_followup_drafts_fmt", Int64(plan.steps.count)))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                    .disabled(isStreamingLocal || isSavingFollowUpDrafts)
                }

                if let firstStep = plan.steps.first {
                    Button { applyStepToActiveDraft(firstStep) } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "text.insert").font(.system(size: 10.5, weight: .semibold))
                            Text(l("compose_seq.action.apply_step1"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .focusEffectDisabled()
                    .disabled(isStreamingLocal)
                }
            }

            Button(l("compose_seq.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
    }

    private var footerStatusView: some View {
        HStack(spacing: 6) {
            if isStreamingLocal {
                ProgressView().controlSize(.small)
                Text(isReasoningActiveLocal ? l("compose_seq.status.thinking") : l("compose_seq.status.streaming"))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentAi)
            } else if let statusNote {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(palette.accentSuccess)
                Text(statusNote).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess).lineLimit(1)
            } else if wasCanceledLocal {
                Image(systemName: "stop.circle.fill").font(.system(size: 12)).foregroundStyle(palette.accentWarning)
                Text(l("compose_seq.status.canceled")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentWarning)
            } else if !plan.steps.isEmpty {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(palette.accentSuccess)
                Text(lf("compose_seq.status.completed_fmt", Int64(plan.steps.count))).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess)
            } else {
                Image(systemName: "sparkles").font(.system(size: 12)).foregroundStyle(palette.inkTertiary)
                Text(l("compose_seq.status.ready")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
            }
        }
    }

    // MARK: - Streaming Execution & Hub Isolation

    private func startStreaming() {
        guard canRunStream else { return }
        demoStreamTask?.cancel()
        demoStreamTask = nil
        errorMessageLocal = nil; wasCanceledLocal = false; statusNote = nil
        streamedTextLocal = ""; reasoningTextLocal = ""
        ttftMsLocal = nil; elapsedMsLocal = 0; charsPerSecondLocal = 0; glossaryInjectedLocal = 0
        plan = FollowUpSequencePlan(goal: selectedGoal, curve: selectedCurve, targetLanguage: targetLanguage, stepCountOption: stepCountOption, deliveryWindowSummary: deliveryWindowSummary, isPartial: true)
        isReasoningExpanded = true

        if !isAiEnabled && isDemoActive {
            runDemoStream()
            return
        }

        let built = ComposeFollowUpSequenceEngine.buildStreamingSequencePrompt(
            subject: store.composeState.subject, body: store.composeState.body, recipients: store.composeState.to,
            goal: selectedGoal, curve: selectedCurve, targetLanguage: targetLanguage,
            nativeLocaleCode: localeCode, stepCount: stepCountOption,
            activeSignature: store.activeComposeSignature, threadDetail: store.selectedDetail
        )
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        isStreamingLocal = true; awaitingStreamOwnership = true; ownedStreamId = nil

        Task {
            let started = await hub.start(
                client: store.client, prompt: built.prompt, system: built.system,
                scenario: .compose, outputLanguage: targetLanguage.aiLanguageCode, responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams, injectStoredGlossary: true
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
            Task { await hub.cancel(using: client) }
        }
        ownedStreamId = nil; awaitingStreamOwnership = false; isStreamingLocal = false; isReasoningActiveLocal = false; wasCanceledLocal = true
    }

    private func handleHubActiveStreamChanged(_ newId: String?) {
        if awaitingStreamOwnership, let newId {
            ownedStreamId = newId; awaitingStreamOwnership = false; syncFromOwnedHubIfActive()
            return
        }
        if let owned = ownedStreamId, let newId, newId != owned {
            ownedStreamId = nil; awaitingStreamOwnership = false; isStreamingLocal = false; isReasoningActiveLocal = false
            return
        }
        if ownedStreamId != nil && newId == nil {
            syncFromOwnedHubIfActive(); ownedStreamId = nil
        }
    }

    private func syncFromOwnedHubIfActive() {
        guard let owned = ownedStreamId, hub.activeStreamId == owned || hub.activeStreamId == nil else { return }
        streamedTextLocal = hub.streamedText; reasoningTextLocal = hub.reasoningText
        isReasoningActiveLocal = hub.isReasoningActive; ttftMsLocal = hub.ttftMs
        elapsedMsLocal = hub.elapsedMs; charsPerSecondLocal = hub.charsPerSecond
        glossaryInjectedLocal = hub.glossaryInjectedCount; errorMessageLocal = hub.errorMessage
        wasCanceledLocal = hub.wasCanceled; isStreamingLocal = hub.isStreaming

        if !streamedTextLocal.isEmpty {
            plan = ComposeFollowUpSequenceEngine.parseSequencePlan(
                rawText: streamedTextLocal, reasoningTrace: reasoningTextLocal, sourceBody: editableDraftBody,
                goal: selectedGoal, curve: selectedCurve, targetLanguage: targetLanguage,
                stepCount: stepCountOption, sourceSubject: store.composeState.subject,
                recipients: store.composeState.to, localeCode: localeCode
            )
        }
    }

    private func runDemoStream() {
        isStreamingLocal = true; isReasoningActiveLocal = true
        glossaryInjectedLocal = TranslationGlossaryStore.shared.enabledCount
        let reasoningLines = ComposeFollowUpSequenceEngine.demoReasoningSteps(goal: selectedGoal, curve: selectedCurve, targetLanguage: targetLanguage, localeCode: localeCode)
        let finalPlan = ComposeFollowUpSequenceEngine.demoSequencePlan(
            goal: selectedGoal, curve: selectedCurve, targetLanguage: targetLanguage, stepCount: stepCountOption,
            sourceSubject: store.composeState.subject, sourceBody: editableDraftBody, recipients: store.composeState.to, localeCode: localeCode
        )

        demoStreamTask = Task {
            let start = Date()
            for (idx, line) in reasoningLines.enumerated() {
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
                if ttftMsLocal == nil { ttftMsLocal = max(48, Int(Date().timeIntervalSince(start) * 1000)) }
                reasoningTextLocal += (idx == 0 ? "" : "\n") + line
                elapsedMsLocal = Int(Date().timeIntervalSince(start) * 1000)
                charsPerSecondLocal = Double(reasoningTextLocal.count) / max(0.1, Date().timeIntervalSince(start))
            }

            isReasoningActiveLocal = false
            var revealed: [FollowUpSequenceStep] = []
            for step in finalPlan.steps {
                try? await Task.sleep(for: .milliseconds(210))
                guard !Task.isCancelled else { return }
                revealed.append(step)
                streamedTextLocal += (streamedTextLocal.isEmpty ? "" : "\n\n") + "\(step.subject)\n\(step.body)"
                elapsedMsLocal = Int(Date().timeIntervalSince(start) * 1000)
                charsPerSecondLocal = Double(streamedTextLocal.count) / max(0.1, Date().timeIntervalSince(start))
                plan = FollowUpSequencePlan(
                    goal: selectedGoal, curve: selectedCurve, targetLanguage: targetLanguage, stepCountOption: stepCountOption,
                    steps: revealed, reasoningTrace: reasoningTextLocal,
                    factGuard: ComposeFollowUpSequenceEngine.evaluateFactGuard(sourceText: "\(store.composeState.subject)\n\(editableDraftBody)", steps: revealed),
                    deliveryWindowSummary: finalPlan.deliveryWindowSummary, isPartial: revealed.count < finalPlan.steps.count
                )
            }
            plan = finalPlan; isStreamingLocal = false
        }
    }

    private func cleanupOnDisappear() {
        demoStreamTask?.cancel(); demoStreamTask = nil
        copyPlaybookTask?.cancel(); copyPlaybookTask = nil
        if let sid = ownedStreamId, hub.activeStreamId == sid, hub.isStreaming {
            let client = store.client
            Task { @MainActor in await AiCompleteStreamHub.shared.cancel(using: client) }
        }
        ownedStreamId = nil; awaitingStreamOwnership = false
    }

    // MARK: - Actions: Apply Step, Save Follow-Up Drafts, Copy Markdown, Sample Draft

    private func applyStepToActiveDraft(_ step: FollowUpSequenceStep) {
        let updatedBody = ComposeFollowUpSequenceEngine.applyStepToBody(step.body, currentFullBody: store.composeState.body, activeSignature: store.activeComposeSignature)
        let cleanSubject = step.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanSubject.isEmpty { store.composeState.subject = cleanSubject }
        store.composeState.body = updatedBody
        store.composeState.suggestedTranslateLanguage = targetLanguage.translationTargetLanguage
        statusNote = lf("compose_seq.status.applied_step_fmt", Int64(step.stepIndex))
        onDraftMutated()
        store.showActionToast(lf("compose_seq.toast.applied_step_fmt", Int64(step.stepIndex)))
    }

    private func saveFollowUpStepsAsDrafts() async {
        let followUps = Array(plan.steps.dropFirst())
        guard !followUps.isEmpty else { return }
        isSavingFollowUpDrafts = true; errorMessageLocal = nil
        defer { isSavingFollowUpDrafts = false }

        let accountId = store.composeState.accountId.isEmpty ? (store.accounts.first?.id ?? "work") : store.composeState.accountId
        let toList = ComposeFollowUpSequenceEngine.parseEmailAddresses(from: store.composeState.to)
        let ccList = ComposeFollowUpSequenceEngine.parseEmailAddresses(from: store.composeState.cc)
        let bccList = ComposeFollowUpSequenceEngine.parseEmailAddresses(from: store.composeState.bcc)

        var savedCount = 0
        do {
            for step in followUps {
                _ = try await store.client.saveDraft(
                    accountId: accountId, replaceUid: nil, to: toList, cc: ccList, bcc: bccList,
                    subject: ComposeFollowUpSequenceEngine.draftPlanningSubject(for: step),
                    textBody: ComposeFollowUpSequenceEngine.draftPlanningBody(for: step, localeCode: localeCode)
                )
                savedCount += 1
            }
            statusNote = lf("compose_seq.status.saved_drafts_fmt", Int64(savedCount))
            store.showActionToast(lf("compose_seq.toast.saved_drafts_fmt", Int64(savedCount)))
        } catch {
            if isDemoActive && savedCount == 0 {
                statusNote = lf("compose_seq.status.saved_drafts_fmt", Int64(followUps.count))
                store.showActionToast(lf("compose_seq.toast.saved_drafts_fmt", Int64(followUps.count)))
            } else {
                errorMessageLocal = error.localizedDescription
            }
        }
    }

    private func copyPlaybookMarkdown() {
        let markdown = ComposeFollowUpSequenceEngine.exportMarkdown(plan: plan, localeCode: localeCode)
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(markdown, forType: .string)
        copyPlaybookTask?.cancel(); isCopiedPlaybook = true
        store.showActionToast(l("compose_seq.toast.copied_markdown"))
        copyPlaybookTask = Task {
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            isCopiedPlaybook = false
        }
    }

    private func loadSampleDraft(autoStream: Bool) {
        let sample = ComposeFollowUpSequenceEngine.demoSampleDraft(targetLanguage: targetLanguage, localeCode: localeCode)
        if store.composeState.to.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { store.composeState.to = sample.recipients }
        if store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { store.composeState.subject = sample.subject }
        store.composeState.body = ComposeSignatureHelper.applyPolishedBody(sample.body, toCurrentBody: store.composeState.body, activeSignature: store.activeComposeSignature)
        onDraftMutated()
        if !autoStream { store.showActionToast(l("compose_seq.toast.loaded_sample")) } else { startStreaming() }
    }
}
