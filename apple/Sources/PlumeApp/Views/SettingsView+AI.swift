import PlumeModels
import PlumeAppCore
import PlumeProductivityUI
import PlumeProductivityKit
import SwiftUI

// MARK: - AI Assistant

struct AiSettingsTab: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var apiKeyInput: String = ""
    @State private var saved: Bool = false
    @State private var hasUnsavedChanges: Bool = false

    @State private var fetchedModels: [AiModelInfo] = []
    @State private var isFetchingModels: Bool = false
    @State private var modelsError: String? = nil

    @State private var detectedClis: [AiCliInfo] = []
    @State private var isDetectingClis: Bool = false

    @State private var isTesting: Bool = false
    @State private var isSaving: Bool = false
    @State private var saveError: String? = nil
    @State private var testStatusOk: String? = nil
    @State private var testStatusError: String? = nil

    private var translationEngineBinding: Binding<TranslationEngine> {
        Binding(
            get: { store.preferredTranslationEngine },
            set: { store.setPreferredTranslationEngine($0) }
        )
    }

    private var aiEnabledBinding: Binding<Bool> {
        Binding(
            get: { store.settings.ai.enabled },
            set: { newVal in
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    store.settings.ai.enabled = newVal
                }
                markDirty()
            }
        )
    }

    private var protocolBinding: Binding<OpenAiProtocol> {
        Binding(
            get: { store.settings.ai.apiProtocol },
            set: {
                store.settings.ai.apiProtocol = $0
                markDirty()
            }
        )
    }

    private var reasoningEffortBinding: Binding<ReasoningEffort> {
        Binding(
            get: { store.settings.ai.reasoningEffort },
            set: {
                store.settings.ai.reasoningEffort = $0
                markDirty()
            }
        )
    }

    private var cliPresetBinding: Binding<AiCliPreset> {
        Binding(
            get: { store.settings.ai.cliPreset },
            set: {
                store.settings.ai.cliPreset = $0
                fetchedModels = []
                modelsError = nil
                markDirty()
            }
        )
    }

    private var cliProtocolBinding: Binding<AiCliProtocol> {
        Binding(
            get: { store.settings.ai.cliProtocol },
            set: {
                store.settings.ai.cliProtocol = $0
                markDirty()
            }
        )
    }

    private var targetLanguageBinding: Binding<TranslationTargetLanguage> {
        Binding(
            get: { TranslationTargetLanguage.from(code: store.settings.ai.targetLanguage) },
            set: {
                store.settings.ai.targetLanguage = $0.aiLanguageCode
                markDirty()
            }
        )
    }

    private var outputLanguageBinding: Binding<AiOutputLanguage> {
        Binding(
            get: { AiOutputLanguage.from(code: store.settings.ai.outputLanguage) },
            set: {
                store.settings.ai.outputLanguage = $0.rawValue
                markDirty()
            }
        )
    }

    private var autoSummarizeBinding: Binding<Bool> {
        Binding(
            get: { store.settings.ai.autoSummarize },
            set: {
                store.settings.ai.autoSummarize = $0
                markDirty()
            }
        )
    }

    private var autoTranslateForeignBinding: Binding<Bool> {
        Binding(
            get: { store.autoTranslateForeignEmails },
            set: { store.setAutoTranslateForeignEmails($0) }
        )
    }

    private var activeCliInfo: AiCliInfo? {
        detectedClis.first(where: { $0.preset == store.settings.ai.cliPreset })
    }

    private var aiFooterHint: String? {
        if !store.settings.ai.enabled {
            return store.l("settings.ai.disabled_hint")
        } else if store.settings.ai.backend == .cli {
            return store.l("settings.ai.cli_sandbox_hint")
        }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsScrollContainer {
                // AI Assistant Configuration
                SettingsSectionCard(
                    title: store.l("settings.tab.ai"),
                    footer: aiFooterHint
                ) {
                    SettingsToggleRow(label: store.l("settings.ai.enable"), isOn: aiEnabledBinding)

                    if store.settings.ai.enabled {
                        SettingsRowDivider()

                        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                            SettingsSelectableCard(
                                icon: "network",
                                title: store.l("settings.ai.backend.api"),
                                badge: store.l("settings.ai.badge.openai_dual"),
                                description: store.l("settings.ai.backend.api_desc"),
                                isSelected: store.settings.ai.backend == .api
                            ) {
                                switchBackend(.api)
                            }

                            SettingsSelectableCard(
                                icon: "terminal",
                                title: store.l("settings.ai.backend.cli"),
                                badge: store.l("settings.ai.badge.acp_first"),
                                description: store.l("settings.ai.backend.cli_desc"),
                                isSelected: store.settings.ai.backend == .cli
                            ) {
                                switchBackend(.cli)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)

                        SettingsRowDivider()

                        if store.settings.ai.backend == .api {
                            AiProviderPresetPickerView(
                                baseUrl: $store.settings.ai.baseUrl, apiProtocol: $store.settings.ai.apiProtocol,
                                model: $store.settings.ai.model, hasStoredApiKey: store.settings.ai.apiKeyVaultId != nil,
                                apiKeyInput: apiKeyInput, localeCode: store.effectiveLocaleCode, onMutate: { markDirty() }
                            )
                            SettingsRowDivider()

                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: PlumeMetrics.space2) {
                                    Text(store.l("settings.ai.model"))
                                        .plumeFont(PlumeTypography.callout)
                                        .foregroundStyle(palette.inkPrimary)
                                    Spacer(minLength: PlumeMetrics.space2)
                                    HStack(spacing: 6) {
                                        SettingsInputField(
                                            placeholder: "gpt-4o-mini",
                                            text: Binding(
                                                get: { store.settings.ai.model },
                                                set: {
                                                    store.settings.ai.model = $0
                                                    markDirty()
                                                }
                                            )
                                        )

                                        if !fetchedModels.isEmpty {
                                            Menu {
                                                ForEach(fetchedModels) { model in
                                                    Button {
                                                        store.settings.ai.model = model.id
                                                        markDirty()
                                                    } label: {
                                                        HStack {
                                                            Text(model.id)
                                                            if model.id == store.settings.ai.model {
                                                                Image(systemName: "checkmark")
                                                            }
                                                        }
                                                    }
                                                }
                                            } label: {
                                                Text(store.lf("settings.ai.models_count", Int64(fetchedModels.count)))
                                                    .plumeFont(PlumeTypography.caption)
                                            }
                                            .fixedSize()
                                            .controlSize(.small)
                                        }

                                        Button {
                                            Task { await fetchUpstreamModels() }
                                        } label: {
                                            if isFetchingModels {
                                                ProgressView()
                                                    .controlSize(.small)
                                            } else {
                                                Text(store.l("settings.ai.fetch_models"))
                                            }
                                        }
                                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                                        .fixedSize()
                                        .disabled(isFetchingModels || store.settings.ai.baseUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                    }
                                    .frame(width: 280)
                                }

                                if let err = modelsError {
                                    Text(err)
                                        .plumeFont(PlumeTypography.caption)
                                        .foregroundStyle(palette.accentDanger)
                                        .lineLimit(2)
                                }
                            }

                            SettingsRowDivider()

                            SettingsControlRow(label: store.l("settings.ai.protocol_label")) {
                                Picker("", selection: protocolBinding) {
                                    ForEach(OpenAiProtocol.allCases) { proto in
                                        Text(proto.localizedTitle(localeCode: store.effectiveLocaleCode)).tag(proto)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 280, alignment: .trailing)
                            }

                            SettingsRowDivider()

                            SettingsInputRow(
                                label: store.l("settings.ai.base_url"),
                                placeholder: "https://api.openai.com/v1",
                                text: Binding(
                                    get: { store.settings.ai.baseUrl },
                                    set: {
                                        store.settings.ai.baseUrl = $0
                                        markDirty()
                                    }
                                )
                            )

                            SettingsRowDivider()

                            HStack(spacing: PlumeMetrics.space3) {
                                HStack(spacing: 6) {
                                    Text(store.l("settings.ai.api_key_short"))
                                        .plumeFont(PlumeTypography.callout)
                                        .foregroundStyle(palette.inkPrimary)
                                    if store.settings.ai.apiKeyVaultId != nil && apiKeyInput.isEmpty {
                                        Text(store.l("settings.ai.api_key_configured"))
                                            .plumeFont(PlumeTypography.keycap)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1.5)
                                            .background(palette.accentSuccessSoft)
                                            .foregroundStyle(palette.accentSuccess)
                                            .clipShape(Capsule())
                                    }
                                }
                                Spacer(minLength: PlumeMetrics.space2)
                                SettingsInputField(
                                    placeholder: store.l("settings.ai.api_key_placeholder"),
                                    text: Binding(
                                        get: { apiKeyInput },
                                        set: {
                                            apiKeyInput = $0
                                            markDirty()
                                        }
                                    ),
                                    isSecure: true
                                )
                                .frame(width: 280)
                            }
                        } else {
                            SettingsControlRow(label: store.l("settings.ai.cli_protocol_label")) {
                                Picker("", selection: cliProtocolBinding) {
                                    ForEach(AiCliProtocol.allCases) { proto in
                                        Text(proto.localizedTitle(localeCode: store.effectiveLocaleCode)).tag(proto)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 280, alignment: .trailing)
                            }

                            SettingsRowDivider()

                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: PlumeMetrics.space2) {
                                    Text(store.l("settings.ai.cli_preset_label"))
                                        .plumeFont(PlumeTypography.callout)
                                        .foregroundStyle(palette.inkPrimary)
                                    Spacer(minLength: PlumeMetrics.space2)
                                    HStack(spacing: 6) {
                                        Picker("", selection: cliPresetBinding) {
                                            ForEach(AiCliPreset.allCases) { preset in
                                                Text(preset.localizedTitle(localeCode: store.effectiveLocaleCode)).tag(preset)
                                            }
                                        }
                                        .labelsHidden()
                                        .frame(maxWidth: .infinity, alignment: .trailing)

                                        if isDetectingClis {
                                            ProgressView()
                                                .controlSize(.small)
                                                .frame(width: 26, height: 26)
                                        } else {
                                            PlumeIconButton(
                                                systemImage: "arrow.clockwise",
                                                size: 26,
                                                iconSize: 12,
                                                helpText: store.l("settings.ai.cli_detect_refresh")
                                            ) {
                                                Task { await detectLocalClis() }
                                            }
                                        }
                                    }
                                    .frame(width: 280)
                                }

                                if store.settings.ai.cliPreset != .custom, let info = activeCliInfo {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(info.acpAvailable ? palette.accentSuccess : (info.available ? palette.accentPrimary : palette.accentWarning))
                                            .frame(width: 6, height: 6)
                                        if info.acpAvailable, let path = info.acpPath ?? info.path {
                                            Text(store.lf("settings.ai.cli_status_acp_ready", path))
                                                .plumeFont(PlumeTypography.keycap)
                                                .foregroundStyle(palette.inkSecondary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        } else if info.available, let path = info.path {
                                            Text(store.lf("settings.ai.cli_status_headless_only", path))
                                                .plumeFont(PlumeTypography.caption)
                                                .foregroundStyle(palette.inkSecondary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        } else {
                                            Text(store.l("settings.ai.cli_status_missing"))
                                                .plumeFont(PlumeTypography.caption)
                                                .foregroundStyle(palette.accentWarning)
                                        }
                                    }
                                }
                            }

                            SettingsRowDivider()

                            if store.settings.ai.cliPreset == .custom {
                                SettingsInputRow(
                                    label: store.l("settings.ai.cli_custom_cmd"),
                                    placeholder: store.l("settings.ai.cli_custom_cmd_placeholder"),
                                    text: Binding(
                                        get: { store.settings.ai.cliCommand },
                                        set: {
                                            store.settings.ai.cliCommand = $0
                                            markDirty()
                                        }
                                    )
                                )
                            } else {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: PlumeMetrics.space2) {
                                        Text(store.l("settings.ai.cli_model"))
                                            .plumeFont(PlumeTypography.callout)
                                            .foregroundStyle(palette.inkPrimary)
                                        Spacer(minLength: PlumeMetrics.space2)
                                        HStack(spacing: 6) {
                                            SettingsInputField(
                                                placeholder: store.l("settings.ai.cli_model_placeholder"),
                                                text: Binding(
                                                    get: { store.settings.ai.cliModel },
                                                    set: {
                                                        store.settings.ai.cliModel = $0
                                                        markDirty()
                                                    }
                                                )
                                            )

                                            if !fetchedModels.isEmpty {
                                                Menu {
                                                    ForEach(fetchedModels) { model in
                                                        Button {
                                                            store.settings.ai.cliModel = model.id
                                                            markDirty()
                                                        } label: {
                                                            HStack {
                                                                Text(model.id)
                                                                if model.id == store.settings.ai.cliModel {
                                                                    Image(systemName: "checkmark")
                                                                }
                                                            }
                                                        }
                                                    }
                                                } label: {
                                                    Text(store.lf("settings.ai.models_count", Int64(fetchedModels.count)))
                                                        .plumeFont(PlumeTypography.caption)
                                                }
                                                .fixedSize()
                                                .controlSize(.small)
                                            }

                                            if store.settings.ai.cliProtocol != .headless {
                                                Button {
                                                    Task { await fetchUpstreamModels() }
                                                } label: {
                                                    if isFetchingModels {
                                                        ProgressView()
                                                            .controlSize(.small)
                                                    } else {
                                                        Text(store.l("settings.ai.fetch_models"))
                                                    }
                                                }
                                                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                                                .fixedSize()
                                                .disabled(isFetchingModels)
                                            }
                                        }
                                        .frame(width: 280)
                                    }

                                    if let err = modelsError {
                                        Text(err)
                                            .plumeFont(PlumeTypography.caption)
                                            .foregroundStyle(palette.accentDanger)
                                            .lineLimit(2)
                                    }
                                }

                                SettingsRowDivider()

                                SettingsInputRow(
                                    label: store.l("settings.ai.cli_path"),
                                    placeholder: store.l("settings.ai.cli_path_placeholder"),
                                    text: Binding(
                                        get: { store.settings.ai.cliCommand },
                                        set: {
                                            store.settings.ai.cliCommand = $0
                                            markDirty()
                                        }
                                    )
                                )
                            }
                        }

                        SettingsRowDivider()

                        SettingsControlRow(label: store.l("settings.ai.reasoning_effort")) {
                            Picker("", selection: reasoningEffortBinding) {
                                ForEach(ReasoningEffort.allCases) { effort in
                                    Text(effort.localizedTitle(localeCode: store.effectiveLocaleCode)).tag(effort)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 240, alignment: .trailing)
                        }

                        SettingsRowDivider()

                        SettingsControlRow(label: store.l("settings.ai.output_language")) {
                            Picker("", selection: outputLanguageBinding) {
                                ForEach(AiOutputLanguage.allCases) { lang in
                                    Text(lang.localizedTitle(localeCode: store.effectiveLocaleCode)).tag(lang)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 240, alignment: .trailing)
                        }

                        SettingsRowDivider()

                        SettingsToggleRow(label: store.l("settings.ai.auto_summarize"), isOn: autoSummarizeBinding)

                        SettingsRowDivider()

                        SettingsControlRow(label: store.l("settings.ai.target_language")) {
                            Picker("", selection: targetLanguageBinding) {
                                ForEach(TranslationTargetLanguage.allCases) { lang in
                                    Text(lang.nativeName).tag(lang)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 240, alignment: .trailing)
                        }
                    }
                }

                // Translation Engine
                SettingsSectionCard(
                    title: store.l("settings.translation.section"),
                    footer: store.l("settings.translation.hint")
                ) {
                    SettingsControlRow(label: store.l("settings.translation.engine")) {
                        Picker("", selection: translationEngineBinding) {
                            ForEach(TranslationEngine.allCases) { engine in
                                Text(engine.localizedTitle(localeCode: store.effectiveLocaleCode)).tag(engine)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 240, alignment: .trailing)
                    }

                    SettingsRowDivider()

                    SettingsToggleRow(
                        label: store.l("settings.translation.auto_foreign"),
                        isOn: autoTranslateForeignBinding
                    )
                }

                TranslationMemorySettingsCardView(store: store)

                AiObservabilitySettingsCardView(
                    store: store,
                    fetchedModels: fetchedModels,
                    onMutateRouting: { markDirty() }
                )

                AiBenchmarkSettingsCardView(
                    store: store,
                    fetchedModels: fetchedModels,
                    draftApiKey: draftApiKey,
                    onApplyWinner: { markDirty() }
                )

                AiResilienceSettingsCardView(
                    store: store,
                    onMutate: { markDirty() }
                )

                AiAutopilotSettingsCardView(
                    store: store,
                    onMutate: { markDirty() }
                )

                AiStreamingWorkbenchSettingsCardView(store: store)

                McpAgentSetupCardView(store: store)

                AiCustomPromptsSettingsCardView(store: store)

                WritingVoiceSettingsCardView(store: store)
            }

            SettingsFooterBar {
                if isSaving {
                    ProgressView().controlSize(.small)
                    Text(store.l("settings.ai.saving"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                } else if let err = saveError {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentDanger)
                    Text(err)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentDanger)
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else if let err = testStatusError {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentDanger)
                    Text(err)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentDanger)
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else if let ok = testStatusOk {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentSuccess)
                    Text(ok)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentSuccess)
                        .lineLimit(1)
                } else if hasUnsavedChanges {
                    Circle()
                        .fill(palette.accentWarning)
                        .frame(width: 7, height: 7)
                    Text(store.l("settings.ai.unsaved_hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentWarning)
                } else if saved {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentSuccess)
                    Text(store.l("common.saved"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentSuccess)
                } else {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.inkTertiary)
                    Text(store.l("settings.ai.saved_hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                }

                Spacer(minLength: PlumeMetrics.space2)

                if store.settings.ai.enabled {
                    Button {
                        Task { await runAiTest() }
                    } label: {
                        if isTesting {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text(store.l("settings.ai.testing"))
                            }
                        } else {
                            Text(store.l("settings.ai.test"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                    .disabled(isTesting || isSaving)
                }

                Button(store.l("settings.ai.save")) {
                    saveAiSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: hasUnsavedChanges ? .primary : .secondary))
                .disabled(isSaving || !hasUnsavedChanges)
            }
        }
        .task {
            await detectLocalClis()
        }
        .task(id: store.settings.ai.enabled) {
            _ = AiProviderPresetEngine.applyDemoPresetIfDefault(&store.settings.ai, isDemo: store.isDemoMode || store.launchDemoMode, hasUnsavedChanges: hasUnsavedChanges)
        }
    }

    private func switchBackend(_ backend: AiBackend) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.settings.ai.backend = backend
        }
        fetchedModels = []
        modelsError = nil
        markDirty()
        if backend == .cli && detectedClis.isEmpty {
            Task { await detectLocalClis() }
        }
    }

    private func markDirty() {
        saved = false
        hasUnsavedChanges = true
        saveError = nil
        testStatusOk = nil
        testStatusError = nil
    }

    private var draftApiKey: String? {
        let trimmed = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func fetchUpstreamModels() async {
        isFetchingModels = true
        modelsError = nil
        defer { isFetchingModels = false }
        do {
            let models = try await store.client.aiListModels(
                config: store.settings.ai,
                apiKeyPlaintext: draftApiKey
            )
            fetchedModels = models
            if store.settings.ai.backend == .api {
                if store.settings.ai.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   let first = models.first {
                    store.settings.ai.model = first.id
                    markDirty()
                }
            } else {
                if store.settings.ai.cliModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   let first = models.first {
                    store.settings.ai.cliModel = first.id
                    markDirty()
                }
            }
        } catch {
            modelsError = error.localizedDescription
        }
    }

    private func detectLocalClis() async {
        isDetectingClis = true
        defer { isDetectingClis = false }
        if let list = try? await store.client.aiDetectClis() {
            detectedClis = list
        }
    }

    private func runAiTest() async {
        isTesting = true
        testStatusOk = nil
        testStatusError = nil
        defer { isTesting = false }
        do {
            let res = try await store.client.aiTest(
                config: store.settings.ai,
                apiKeyPlaintext: draftApiKey
            )
            if res.ok {
                let proto = res.protocolUsed ?? store.settings.ai.backend.rawValue
                testStatusOk = store.lf("settings.ai.test_ok", proto, Int64(res.latencyMs))
            } else {
                testStatusError = res.message
            }
        } catch {
            testStatusError = error.localizedDescription
        }
    }

    private func saveAiSettings() {
        guard !isSaving else { return }
        isSaving = true
        saveError = nil
        Task {
            defer { isSaving = false }
            do {
                let updated = try await store.client.updateSettings(
                    store.settings,
                    aiApiKey: draftApiKey
                )
                store.settings = updated
                store.briefingNeedsAiConfig = false
                store.askInboxNeedsAiConfig = false
                apiKeyInput = ""
                hasUnsavedChanges = false
                saved = true
            } catch {
                saveError = store.lf("settings.ai.save_failed", error.localizedDescription)
            }
        }
    }
}
