import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Interactive macOS sheet for `ai.complete_text_stream`: real-time Responses API token
/// streaming, collapsible thinking/reasoning traces, live TTFT/throughput telemetry HUD,
/// automatic SQLite Translation Glossary injection preview, and 1-click Compose handoff.
package struct AiStreamingWorkbenchSheetView: View {
    @Bindable package var store: AppStore
    package let initialPresetId: AiStreamingWorkbenchPresetId

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedPresetId: AiStreamingWorkbenchPresetId
    @State private var scenario: AiStreamingScenarioOption = .translation
    @State private var outputLanguage: AiOutputLanguage = .followTarget
    @State private var wantsJsonFormat: Bool = false
    @State private var injectStoredGlossary: Bool = true
    @State private var showSystemPrompt: Bool = false
    @State private var systemPrompt: String = ""
    @State private var userPrompt: String = ""

    @State private var storedGlossaryRecords: [DaemonTranslationGlossaryRecord] = []
    @State private var isReasoningExpanded: Bool = true
    @State private var outputCopied: Bool = false
    @State private var copyFeedbackTask: Task<Void, Never>? = nil

    private var hub: AiCompleteStreamHub { AiCompleteStreamHub.shared }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var locale: String { store.effectiveLocaleCode }

    package init(
        store: AppStore,
        initialPresetId: AiStreamingWorkbenchPresetId = .bilingualGlossaryTranslate
    ) {
        self.store = store
        self.initialPresetId = initialPresetId
        self._selectedPresetId = State(initialValue: initialPresetId)
    }

    private func t(_ key: String) -> String {
        AiStreamingWorkbenchL10n.string(key, localeCode: locale)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = AiStreamingWorkbenchL10n.resolvedLocaleCode(from: locale)
        return String(format: t(key), locale: Locale(identifier: resolved), arguments: args)
    }

    private var presets: [AiStreamingWorkbenchPreset] {
        AiStreamingWorkbenchEngine.presets(localeCode: locale)
    }

    private var matchedGlossaryPreview: [AiStreamingGlossaryMatchItem] {
        guard injectStoredGlossary else { return [] }
        if !storedGlossaryRecords.isEmpty {
            let tuples = storedGlossaryRecords.map { rec in
                (
                    id: rec.id,
                    source: rec.sourceTerm,
                    target: rec.targetTerm,
                    preserveOriginal: rec.preserveOriginal,
                    note: rec.note,
                    isEnabled: rec.isEnabled
                )
            }
            return AiStreamingWorkbenchEngine.previewMatchedGlossaryTerms(
                prompt: userPrompt,
                records: tuples,
                maxItems: 12
            )
        }
        return AiStreamingWorkbenchEngine.previewMatchedGlossaryTerms(
            prompt: userPrompt,
            entries: TranslationGlossaryStore.shared.entries,
            maxItems: 12
        )
    }

    private var totalEnabledGlossaryCount: Int {
        if !storedGlossaryRecords.isEmpty {
            return storedGlossaryRecords.filter(\.isEnabled).count
        }
        return TranslationGlossaryStore.shared.enabledCount
    }

    private var effectiveProtocolLabel: String {
        if store.settings.ai.backend == .cli {
            return t("card.badge.cli")
        }
        return store.settings.ai.apiProtocol.localizedTitle(localeCode: locale)
    }

    private var effectiveModelLabel: String {
        if store.settings.ai.backend == .cli {
            let m = store.settings.ai.cliModel.trimmingCharacters(in: .whitespacesAndNewlines)
            return m.isEmpty ? store.settings.ai.cliPreset.localizedTitle(localeCode: locale) : m
        }
        let m = store.settings.ai.model.trimmingCharacters(in: .whitespacesAndNewlines)
        return m.isEmpty ? "gpt-4o-mini" : m
    }

    private var canRun: Bool {
        !hub.isStreaming
            && !userPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (store.settings.ai.enabled || isDemoActive)
    }

    private var hasOutputText: Bool {
        !hub.streamedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var hasReasoningText: Bool {
        !hub.reasoningText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if !store.settings.ai.enabled && !isDemoActive {
                        AiObservabilityNoticeBanner(
                            text: t("sheet.ai_disabled_banner"),
                            isError: false
                        )
                    }

                    presetChipBar
                    controlsCard
                    promptEditorCard
                    actionAndTelemetryBar

                    if hub.isReasoningActive || hasReasoningText {
                        AiStreamingReasoningDisclosureCard(
                            reasoningText: hub.reasoningText,
                            isReasoningActive: hub.isReasoningActive,
                            localeCode: locale,
                            isExpanded: $isReasoningExpanded
                        )
                    }

                    if let err = hub.errorMessage, !err.isEmpty {
                        AiObservabilityNoticeBanner(text: err, isError: true)
                    }

                    outputCanvasCard
                }
                .padding(PlumeMetrics.space4)
            }

            SettingsFooterBar {
                HStack(spacing: PlumeMetrics.space2) {
                    footerStatusIndicator
                    Spacer(minLength: PlumeMetrics.space2)
                    Button(t("action.done")) {
                        dismiss()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                    .keyboardShortcut(.escape, modifiers: [])
                }
            }
        }
        .frame(minWidth: 820, idealWidth: 920, minHeight: 600, idealHeight: 700)
        .background(palette.canvasDetail)
        .onAppear {
            applyPreset(initialPresetId)
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(
                isDemo: isDemoActive,
                localeCode: locale
            )
        }
        .task {
            await loadStoredGlossary()
        }
        .onChange(of: hub.isReasoningActive) { _, active in
            if active {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isReasoningExpanded = true
                }
            }
        }
        .onDisappear {
            copyFeedbackTask?.cancel()
            copyFeedbackTask = nil
            if hub.isStreaming {
                let client = store.client
                Task { @MainActor in
                    await AiCompleteStreamHub.shared.cancel(using: client)
                }
            }
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(t("sheet.title"))
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                Text(t("sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 6) {
                Text(effectiveProtocolLabel)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.accentAiSoft))

                Text(effectiveModelLabel)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))

                if isDemoActive && !store.settings.ai.enabled {
                    Text(t("sheet.badge.demo"))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.accentWarning)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.accentWarningSoft))
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Presets

    private var presetChipBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t("preset.section"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkTertiary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: PlumeMetrics.space2) {
                    ForEach(presets) { preset in
                        let isSelected = preset.id == selectedPresetId
                        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        Button {
                            applyPreset(preset.id)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: preset.systemImage)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(preset.title)
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(isSelected ? .semibold : .medium)
                                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                                    Text(preset.subtitle)
                                        .plumeFont(PlumeTypography.keycap)
                                        .foregroundStyle(palette.inkTertiary)
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(shape.fill(isSelected ? palette.accentAiSoft : palette.surfaceCard))
                            .overlay(
                                shape.strokeBorder(
                                    isSelected ? palette.accentAi.opacity(0.55) : palette.borderSubtle,
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    // MARK: - Controls Strip

    private var controlsCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space3) {
                HStack(spacing: 6) {
                    Text(t("scenario.label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $scenario) {
                        ForEach(AiStreamingScenarioOption.allCases) { opt in
                            Text(AiStreamingWorkbenchEngine.scenarioTitle(opt, localeCode: locale))
                                .tag(opt)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 118)
                }

                HStack(spacing: 6) {
                    Text(t("controls.output_language"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $outputLanguage) {
                        ForEach(AiOutputLanguage.allCases) { lang in
                            Text(lang.localizedTitle(localeCode: locale)).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 150)
                }

                HStack(spacing: 6) {
                    Text(t("controls.format"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $wantsJsonFormat) {
                        Text(t("controls.format.text")).tag(false)
                        Text(t("controls.format.json")).tag(true)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 120)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Toggle(isOn: $injectStoredGlossary) {
                    Text(t("controls.inject_glossary"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                }
                .toggleStyle(.switch)
                .controlSize(.small)

                glossaryCountPill
            }

            if injectStoredGlossary && !matchedGlossaryPreview.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text(t("controls.glossary_preview_title"))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkTertiary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(matchedGlossaryPreview) { item in
                                HStack(spacing: 4) {
                                    Text(item.source)
                                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(palette.accentPrimary)
                                    Text(item.preserveOriginal ? "🔒" : "→ \(item.target)")
                                        .plumeFont(PlumeTypography.keycap)
                                        .foregroundStyle(palette.inkSecondary)
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(palette.surfaceSubtle))
                                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                            }
                        }
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var glossaryCountPill: some View {
        let label: String
        let tint: Color
        let bg: Color
        if !injectStoredGlossary {
            label = t("controls.glossary_off")
            tint = palette.inkTertiary
            bg = palette.surfaceSubtle
        } else if !matchedGlossaryPreview.isEmpty {
            label = tf("controls.glossary_matched", Int64(matchedGlossaryPreview.count))
            tint = palette.accentSuccess
            bg = palette.accentSuccessSoft
        } else {
            label = tf("controls.glossary_pool", Int64(totalEnabledGlossaryCount))
            tint = palette.accentPrimary
            bg = palette.surfaceSubtle
        }

        return Text(label)
            .plumeFont(PlumeTypography.keycap)
            .fontWeight(.semibold)
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize()
    }

    // MARK: - Prompt & System Editors

    private var promptEditorCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(t("editor.prompt.label"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                Text(tf("editor.prompt.chars", Int64(userPrompt.count)))
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)

                Spacer(minLength: PlumeMetrics.space2)

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        showSystemPrompt.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: showSystemPrompt ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                        Text(t("editor.system.toggle"))
                            .plumeFont(PlumeTypography.caption)
                    }
                    .foregroundStyle(palette.inkSecondary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }

            if showSystemPrompt {
                editorSurface(
                    text: $systemPrompt,
                    placeholder: t("editor.system.placeholder"),
                    height: 62,
                    fontSize: 12
                )
            }

            editorSurface(
                text: $userPrompt,
                placeholder: t("editor.prompt.placeholder"),
                height: 92,
                fontSize: 12.5
            )
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func editorSurface(
        text: Binding<String>,
        placeholder: String,
        height: CGFloat,
        fontSize: CGFloat
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return ZStack(alignment: .topLeading) {
            if text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(placeholder)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
                    .allowsHitTesting(false)
            }
            TextEditor(text: text)
                .font(.system(size: fontSize, weight: .regular))
                .foregroundStyle(palette.inkPrimary)
                .scrollContentBackground(.hidden)
                .frame(height: height)
                .padding(4)
        }
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Action Bar & Live Telemetry HUD

    private var actionAndTelemetryBar: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let isDemoBadge = hub.isDemoStream || (!store.settings.ai.enabled && isDemoActive)
        return HStack(spacing: PlumeMetrics.space2) {
            if hub.isStreaming {
                Button {
                    Task { await hub.cancel(using: store.client) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(t("action.stop"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                .focusEffectDisabled()
            } else {
                Button {
                    Task { await runStream() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(t("action.run"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()
                .disabled(!canRun)
                .keyboardShortcut(.return, modifiers: .command)
            }

            Spacer(minLength: PlumeMetrics.space2)

            AiStreamingTelemetryPill(
                label: t("hud.ttft"),
                value: hub.ttftMs.map { "\($0) ms" } ?? "--",
                tint: hub.ttftMs != nil ? palette.accentPrimary : palette.inkTertiary
            )
            AiStreamingTelemetryPill(
                label: t("hud.elapsed"),
                value: AiStreamingWorkbenchEngine.formatElapsed(hub.elapsedMs),
                tint: palette.inkPrimary
            )
            AiStreamingTelemetryPill(
                label: t("hud.speed"),
                value: AiStreamingWorkbenchEngine.formatCharsPerSecond(hub.charsPerSecond),
                tint: palette.accentAi
            )
            AiStreamingTelemetryPill(
                label: t("hud.glossary"),
                value: tf("hud.glossary_terms", Int64(hub.glossaryInjectedCount)),
                tint: hub.glossaryInjectedCount > 0 ? palette.accentSuccess : palette.inkTertiary
            )
            AiStreamingTelemetryPill(
                label: t("hud.mode"),
                value: isDemoBadge ? t("hud.mode.demo") : t("hud.mode.live"),
                tint: isDemoBadge ? palette.accentWarning : palette.accentSuccess
            )
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Live Streaming Output Canvas

    private var outputCanvasCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(t("output.title"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                if hub.isStreaming && !hub.isReasoningActive {
                    ProgressView().controlSize(.mini)
                }

                if hub.wasCanceled {
                    Text(t("output.canceled_note"))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.accentWarning)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentWarningSoft))
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button {
                    copyOutput()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: outputCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(outputCopied ? t("action.copied") : t("action.copy_output"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .disabled(!hasOutputText)

                Button {
                    sendOutputToCompose()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(t("action.send_compose"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()
                .disabled(!hasOutputText || hub.isStreaming)

                Button(t("action.clear")) {
                    hub.reset()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .disabled(hub.isStreaming || (!hasOutputText && !hasReasoningText && hub.errorMessage == nil))
            }

            let canvasShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
            Group {
                if !hasOutputText && !hub.isStreaming {
                    Text(t("output.empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
                } else {
                    ScrollView {
                        Text(hub.streamedText + (hub.isStreaming && !hub.isReasoningActive ? " ▍" : ""))
                            .font(
                                wantsJsonFormat
                                    ? .system(size: 12, weight: .regular, design: .monospaced)
                                    : .system(size: 13, weight: .regular)
                            )
                            .lineSpacing(4)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
                    }
                    .frame(minHeight: 150, maxHeight: 240)
                }
            }
            .padding(PlumeMetrics.space3)
            .background(canvasShape.fill(palette.surfaceSubtle))
            .overlay(canvasShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer Status

    private var footerStatusIndicator: some View {
        HStack(spacing: 6) {
            if hub.isStreaming {
                ProgressView().controlSize(.small)
                Text(hub.isReasoningActive ? t("hud.status.thinking") : t("hud.status.streaming"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentAi)
            } else if hub.wasCanceled {
                Image(systemName: "stop.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentWarning)
                Text(t("hud.status.canceled"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentWarning)
            } else if hasOutputText {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentSuccess)
                Text(t("hud.status.completed"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentSuccess)
            } else {
                Image(systemName: "sparkles")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.inkTertiary)
                Text(t("hud.status.ready"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            }
        }
    }

    // MARK: - Actions

    private func applyPreset(_ id: AiStreamingWorkbenchPresetId) {
        let preset = AiStreamingWorkbenchEngine.preset(id: id, localeCode: locale)
        selectedPresetId = preset.id
        scenario = preset.scenario
        outputLanguage = preset.defaultOutputLanguage
        wantsJsonFormat = preset.responseFormat?.lowercased() == "json"
        systemPrompt = preset.systemPrompt
        userPrompt = preset.userPrompt
    }

    private func loadStoredGlossary() async {
        if let result = try? await store.client.listTranslationGlossary(enabledOnly: true) {
            storedGlossaryRecords = result.entries
        }
    }

    private func runStream() async {
        let resolvedOutputLang: String? = switch outputLanguage {
        case .followTarget, .auto:
            nil
        default:
            outputLanguage.rawValue
        }
        let localGlossaryParams: [TranslationGlossaryParam]? = injectStoredGlossary
            ? TranslationGlossaryStore.shared.rpcGlossaryParams
            : nil

        isReasoningExpanded = true
        _ = await hub.start(
            client: store.client,
            prompt: userPrompt,
            system: systemPrompt,
            scenario: scenario,
            outputLanguage: resolvedOutputLang,
            responseFormat: wantsJsonFormat ? "json" : nil,
            glossary: localGlossaryParams,
            injectStoredGlossary: injectStoredGlossary
        )
    }

    private func sendOutputToCompose() {
        let text = hub.streamedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        store.prepareNewCompose()
        store.composeState.subject = AiStreamingWorkbenchEngine.composeSubjectSuggestion(
            presetId: selectedPresetId,
            localeCode: locale
        )
        let existingBody = store.composeState.body
        store.composeState.body = existingBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? text
            : (text + "\n" + existingBody)
        store.onRestoreComposeWindow?()
        store.showActionToast(t("toast.sent_to_compose"))
        dismiss()
    }

    private func copyOutput() {
        let trimmed = hub.streamedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(trimmed, forType: .string)

        copyFeedbackTask?.cancel()
        outputCopied = true
        copyFeedbackTask = Task {
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            await MainActor.run { outputCopied = false }
        }
    }
}
