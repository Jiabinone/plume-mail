import AppKit
import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Renders a single step inside the Multi-Step AI Bilingual Email Playbooks chain:
/// numbered status badge, route/language/glossary pills, live streaming output,
/// collapsible Responses API reasoning trace, live TTFT/throughput telemetry,
/// inline Human-in-the-Loop output editing, and per-step rerun/continue actions.
struct AiEmailPlaybookStepCardView: View {
    let stepIndex: Int
    let totalSteps: Int
    let step: AiEmailPlaybookStep
    let runState: AiPlaybookStepRunState
    let isChainRunning: Bool
    let canTriggerRun: Bool
    let localeCode: String
    let onUpdateOutput: (String) -> Void
    let onRerunSingleStep: () -> Void
    let onContinueFromHere: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isEditingOutput: Bool = false
    @State private var isReasoningExpanded: Bool = true
    @State private var isCopied: Bool = false
    @State private var isPulsing: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    private func t(_ key: String) -> String {
        AiEmailPlaybookL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = AiEmailPlaybookL10n.resolvedLocaleCode(from: localeCode)
        return String(format: t(key), locale: Locale(identifier: resolved), arguments: args)
    }

    private var statusAccent: Color {
        switch runState.status {
        case .idle: palette.inkTertiary
        case .queued: palette.accentWarning
        case .running: palette.accentAi
        case .completed: palette.accentSuccess
        case .failed: palette.accentDanger
        case .canceled: palette.accentWarning
        }
    }

    private var statusSoftBackground: Color {
        switch runState.status {
        case .idle: palette.surfaceSubtle
        case .queued: palette.accentWarningSoft
        case .running: palette.accentAiSoft
        case .completed: palette.accentSuccessSoft
        case .failed: palette.accentDangerSoft
        case .canceled: palette.accentWarningSoft
        }
    }

    private var statusLabel: String {
        switch runState.status {
        case .idle: t("step.status.idle")
        case .queued: t("step.status.queued")
        case .running: runState.isReasoningActive ? t("step.status.thinking") : t("step.status.running")
        case .completed: t("step.status.completed")
        case .failed: t("step.status.failed")
        case .canceled: t("step.status.canceled")
        }
    }

    private var showsTelemetry: Bool {
        runState.status.isRunning || runState.elapsedMs > 0 || runState.ttftMs != nil
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            headerRow

            if showsTelemetry {
                telemetryStrip
            }

            if runState.isReasoningActive || runState.hasReasoning {
                reasoningDisclosure
            }

            if let errorText = runState.status.errorText, !errorText.isEmpty {
                AiObservabilityNoticeBanner(text: errorText, isError: true)
            }

            outputBodyArea
            footerActionsRow
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(
            shape.strokeBorder(
                runState.status.isRunning
                    ? palette.accentAi.opacity(palette.isDark ? 0.55 : 0.42)
                    : (isEditingOutput ? palette.accentPrimary.opacity(0.50) : palette.borderSubtle),
                lineWidth: runState.status.isRunning || isEditingOutput ? 1.25 : 1
            )
        )
        .onChange(of: runState.status) { _, newStatus in
            if newStatus.isRunning {
                isEditingOutput = false
                if runState.isReasoningActive {
                    isReasoningExpanded = true
                }
            }
        }
        .onChange(of: runState.isReasoningActive) { _, active in
            updatePulse(active: active)
            if active {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isReasoningExpanded = true
                }
            }
        }
        .onAppear {
            updatePulse(active: runState.isReasoningActive)
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Header & Metadata Pills

    private var headerRow: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                Circle()
                    .fill(statusSoftBackground)
                if runState.status.isCompleted {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(statusAccent)
                } else {
                    Text("\(stepIndex + 1)")
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .foregroundStyle(statusAccent)
                }
            }
            .frame(width: 24, height: 24)
            .overlay(
                Circle().strokeBorder(statusAccent.opacity(0.32), lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: step.icon)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(step.resolvedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if runState.isEditedByUser {
                        compactPill(
                            text: t("step.badge.edited"),
                            icon: "pencil.line",
                            tint: palette.accentPrimary,
                            fill: palette.accentPrimarySoft
                        )
                    }
                }

                HStack(spacing: 6) {
                    compactPill(
                        text: AiStreamingWorkbenchEngine.scenarioTitle(step.scenario, localeCode: localeCode),
                        icon: step.scenario.systemImage,
                        tint: palette.inkSecondary,
                        fill: palette.surfaceSubtle
                    )
                    compactPill(
                        text: step.languageMode.localizedTitle(localeCode: localeCode),
                        icon: step.languageMode.systemImage,
                        tint: palette.inkSecondary,
                        fill: palette.surfaceSubtle
                    )
                    if step.injectStoredGlossary {
                        let glossaryText = runState.glossaryInjectedCount > 0
                            ? tf("step.badge.glossary_hits", Int64(runState.glossaryInjectedCount))
                            : t("step.badge.glossary")
                        compactPill(
                            text: glossaryText,
                            icon: "character.book.closed",
                            tint: runState.glossaryInjectedCount > 0 ? palette.accentSuccess : palette.accentPrimary,
                            fill: runState.glossaryInjectedCount > 0 ? palette.accentSuccessSoft : palette.accentPrimarySoft
                        )
                    }
                    if step.isReplyDraftStep {
                        compactPill(
                            text: t("step.badge.reply_target"),
                            icon: "square.and.pencil",
                            tint: palette.accentAi,
                            fill: palette.accentAiSoft
                        )
                    }
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 5) {
                if runState.status.isRunning {
                    ProgressView().controlSize(.mini)
                }
                Text(statusLabel)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(statusAccent)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(statusSoftBackground))
        }
    }

    private func compactPill(text: String, icon: String, tint: Color, fill: Color) -> some View {
        HStack(spacing: 3.5) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.keycap)
                .fontWeight(.medium)
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 6.5)
        .padding(.vertical, 2)
        .background(Capsule().fill(fill))
    }

    // MARK: - Telemetry Strip

    private var telemetryStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            telemetryChip(label: t("step.telemetry.ttft"), value: runState.ttftMs.map { "\($0) ms" } ?? "--", tint: palette.accentPrimary)
            telemetryChip(label: t("step.telemetry.time"), value: AiStreamingWorkbenchEngine.formatElapsed(runState.elapsedMs), tint: palette.inkPrimary)
            telemetryChip(label: t("step.telemetry.speed"), value: AiStreamingWorkbenchEngine.formatCharsPerSecond(runState.charsPerSecond), tint: palette.accentAi)
            if runState.glossaryInjectedCount > 0 {
                telemetryChip(
                    label: t("step.badge.glossary"),
                    value: "\(runState.glossaryInjectedCount)",
                    tint: palette.accentSuccess
                )
            }
            Spacer(minLength: 0)
        }
    }

    private func telemetryChip(label: String, value: String, tint: Color) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(palette.inkTertiary)
            Text(value)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2).fill(palette.surfaceSubtle))
    }

    // MARK: - Reasoning Disclosure

    private var reasoningDisclosure: some View {
        let trimmed = runState.reasoningText.trimmingCharacters(in: .whitespacesAndNewlines)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isReasoningExpanded.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isReasoningExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    if runState.isReasoningActive {
                        Circle()
                            .fill(palette.accentAi)
                            .frame(width: 6.5, height: 6.5)
                            .opacity(isPulsing ? 0.35 : 1.0)
                    } else {
                        Image(systemName: "brain.head.profile")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                    }
                    Text(runState.isReasoningActive ? t("step.reasoning.live") : t("step.reasoning.title"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(runState.isReasoningActive ? palette.accentAi : palette.inkSecondary)

                    if !trimmed.isEmpty {
                        Text(tf("step.reasoning.chars", Int64(trimmed.count)))
                            .plumeFont(PlumeTypography.keycap)
                            .foregroundStyle(palette.inkTertiary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, PlumeMetrics.space2 + 2)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if isReasoningExpanded && !trimmed.isEmpty {
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                ScrollView {
                    Text(trimmed)
                        .font(.system(size: 11, weight: .regular, design: .monospaced))
                        .lineSpacing(3)
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 105)
                .padding(.horizontal, PlumeMetrics.space2 + 2)
                .padding(.vertical, 6)
            }
        }
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Output Body Area

    private var outputBodyArea: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Group {
            if isEditingOutput {
                ZStack(alignment: .topLeading) {
                    if runState.outputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(t("step.output.edit_placeholder"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }
                    TextEditor(
                        text: Binding(
                            get: { runState.outputText },
                            set: { onUpdateOutput($0) }
                        )
                    )
                    .font(.system(size: 12.5))
                    .foregroundStyle(palette.inkPrimary)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 120, maxHeight: 220)
                    .padding(4)
                }
                .background(shape.fill(palette.canvasDetail))
                .overlay(shape.strokeBorder(palette.accentPrimary.opacity(0.45), lineWidth: 1))
            } else if !runState.hasOutput && !runState.status.isRunning {
                let placeholderKey = runState.status == .queued ? "step.output.empty_queued" : "step.output.empty_idle"
                Text(t(placeholderKey))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                    .background(shape.fill(palette.surfaceSubtle))
            } else {
                let displayText = runState.outputText
                    + (runState.status.isRunning && !runState.isReasoningActive ? " ▍" : "")
                ScrollView {
                    Text(displayText)
                        .font(.system(size: 12.5))
                        .lineSpacing(3.5)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 74, maxHeight: 220)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(shape.fill(palette.surfaceSubtle))
                .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    // MARK: - Footer Step Actions

    private var footerActionsRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isEditingOutput.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isEditingOutput ? "checkmark.circle" : "pencil")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(t(isEditingOutput ? "step.action.preview_output" : "step.action.edit_output"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: isEditingOutput ? .primary : .secondary, compact: true))
            .focusEffectDisabled()
            .disabled(isChainRunning || (!runState.hasOutput && !runState.status.isCompleted))

            Button {
                isEditingOutput = false
                onRerunSingleStep()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(t("step.action.rerun_step"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .disabled(isChainRunning || !canTriggerRun)

            if stepIndex + 1 < totalSteps {
                Button {
                    isEditingOutput = false
                    onContinueFromHere()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "forward.end.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text(t("step.action.continue_from_here"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .disabled(isChainRunning || !canTriggerRun || !runState.hasOutput)
            }

            Spacer(minLength: 0)

            Button {
                copyStepOutput()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10, weight: .semibold))
                    Text(t(isCopied ? "step.action.copied" : "step.action.copy"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .disabled(!runState.hasOutput)
        }
    }

    private func updatePulse(active: Bool) {
        guard active && !reduceMotion else {
            isPulsing = false
            return
        }
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
            isPulsing = true
        }
    }

    private func copyStepOutput() {
        let trimmed = runState.outputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(trimmed, forType: .string)
        copyResetTask?.cancel()
        isCopied = true
        copyResetTask = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            await MainActor.run { isCopied = false }
        }
    }
}

/// Editable step card used in the Playbook Orchestration view (`studioMode == .edit`).
struct AiEmailPlaybookStepEditorCard: View {
    let stepIndex: Int
    let totalSteps: Int
    @Binding var step: AiEmailPlaybookStep
    let localeCode: String
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onDelete: () -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        AiEmailPlaybookL10n.string(key, localeCode: localeCode)
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text("\(stepIndex + 1)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.accentAi)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(palette.accentAiSoft))

                TextField(
                    t("editor.step.title_placeholder"),
                    text: Binding(
                        get: { step.title },
                        set: { newVal in
                            step.title = newVal
                            step.localizedTitleKey = nil
                        }
                    )
                )
                .textFieldStyle(.roundedBorder)

                HStack(spacing: 4) {
                    Button(action: onMoveUp) {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(stepIndex == 0)

                    Button(action: onMoveDown) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(stepIndex + 1 >= totalSteps)

                    if totalSteps > AiEmailPlaybookEngine.minStepsPerPlaybook {
                        Button(action: onDelete) {
                            Image(systemName: "trash")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                    }
                }
            }

            HStack(spacing: PlumeMetrics.space3) {
                HStack(spacing: 5) {
                    Text(t("editor.step.scenario"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $step.scenario) {
                        ForEach(AiStreamingScenarioOption.allCases) { opt in
                            Text(AiStreamingWorkbenchEngine.scenarioTitle(opt, localeCode: localeCode))
                                .tag(opt)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 112)
                }

                HStack(spacing: 5) {
                    Text(t("editor.step.language"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $step.languageMode) {
                        ForEach(AiPlaybookLanguageMode.allCases) { mode in
                            Text(mode.localizedTitle(localeCode: localeCode))
                                .tag(mode)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 148)
                }

                Spacer(minLength: 4)

                Toggle(t("editor.step.glossary_toggle"), isOn: $step.injectStoredGlossary)
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)

                Toggle(t("editor.step.reply_toggle"), isOn: $step.isReplyDraftStep)
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(t("editor.step.prompt_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                TextEditor(
                    text: Binding(
                        get: { step.promptTemplate },
                        set: { newVal in
                            step.promptTemplate = newVal
                            step.localizedPromptKey = nil
                        }
                    )
                )
                .font(.system(size: 12))
                .foregroundStyle(palette.inkPrimary)
                .scrollContentBackground(.hidden)
                .frame(height: 84)
                .padding(4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        Text(t("editor.step.variables_label"))
                            .plumeFont(PlumeTypography.keycap)
                            .foregroundStyle(palette.inkTertiary)
                        ForEach(AiPlaybookVariable.allCases) { variable in
                            Button {
                                let sep = step.promptTemplate.isEmpty || step.promptTemplate.hasSuffix(" ") || step.promptTemplate.hasSuffix("\n")
                                    ? "" : " "
                                step.promptTemplate += sep + variable.token
                                step.localizedPromptKey = nil
                            } label: {
                                Text(variable.token)
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .foregroundStyle(palette.accentPrimary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(palette.accentPrimarySoft))
                            }
                            .buttonStyle(.plain)
                            .focusEffectDisabled()
                            .help(variable.localizedLabel(localeCode: localeCode))
                        }
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}
