import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// 800×640 macOS Atelier sheet for configuring AI retry budgets, circuit-breaker thresholds,
/// secondary fallback providers (API/CLI/Ollama/OpenRouter), live probes, and resilience timeline.
package struct AiResilienceStudioSheetView: View {
    @Bindable package var store: AppStore
    package let initialStatus: AiResilienceStatus
    package let onStatusUpdated: (AiResilienceStatus) -> Void
    package let onPolicySaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var draftFallback: AiFallbackConfig = AiFallbackConfig()
    @State private var fallbackKeyInput: String = ""
    @State private var didInitialize: Bool = false

    @State private var status: AiResilienceStatus = .empty
    @State private var hasUnsavedChanges: Bool = false
    @State private var isSaving: Bool = false
    @State private var isTestingFallback: Bool = false
    @State private var isResettingCircuit: Bool = false
    @State private var isRefreshingStatus: Bool = false

    @State private var statusNotice: String? = nil
    @State private var errorNotice: String? = nil
    @State private var probeResultOk: String? = nil
    @State private var probeResultError: String? = nil

    package init(
        store: AppStore,
        initialStatus: AiResilienceStatus = .empty,
        onStatusUpdated: @escaping (AiResilienceStatus) -> Void = { _ in },
        onPolicySaved: @escaping () -> Void = {}
    ) {
        self.store = store
        self.initialStatus = initialStatus
        self.onStatusUpdated = onStatusUpdated
        self.onPolicySaved = onPolicySaved
    }

    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var locale: String { store.effectiveLocaleCode }

    private func t(_ key: String) -> String {
        AiResilienceL10n.string(key, localeCode: locale)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: locale), arguments: args)
    }

    private var draftFallbackKey: String? {
        let trimmed = fallbackKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private var retryStepperBinding: Binding<Int> {
        Binding(
            get: { draftFallback.effectiveMaxRetries },
            set: {
                draftFallback.maxRetries = UInt8(max(0, min($0, 3)))
                markDraftDirty()
            }
        )
    }

    private var thresholdStepperBinding: Binding<Int> {
        Binding(
            get: { max(2, min(draftFallback.effectiveThreshold, 6)) },
            set: {
                draftFallback.circuitBreakerThreshold = UInt8(max(2, min($0, 6)))
                markDraftDirty()
            }
        )
    }

    private var fallbackEnabledBinding: Binding<Bool> {
        Binding(
            get: { draftFallback.enabled },
            set: { newVal in
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    draftFallback.enabled = newVal
                }
                markDraftDirty()
            }
        )
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if isDemoActive {
                        AiResilienceDemoBanner(text: t("sheet.demo_banner"))
                    }
                    if let errorNotice {
                        AiObservabilityNoticeBanner(text: errorNotice, isError: true)
                    } else if let statusNotice {
                        AiObservabilityNoticeBanner(text: statusNotice, isError: false)
                    }

                    policySection
                    fallbackConfiguratorSection
                    telemetryTimelineSection
                }
                .padding(PlumeMetrics.space4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            SettingsFooterBar {
                footerBarContent
            }
        }
        .frame(width: 800, height: 640)
        .background(palette.canvasDetail)
        .onAppear {
            initializeIfNeeded()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(t("sheet.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(t("sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            AiResilienceHealthPill(
                level: AiResilienceEngine.healthLevel(for: status),
                locale: locale
            )

            Button(t("sheet.done")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Section 1: Retry & Circuit Policy

    private var policySection: some View {
        SettingsSectionCard(title: t("policy.section_title")) {
            HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("policy.max_retries"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                    Text(t("policy.max_retries_hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                }
                Spacer(minLength: PlumeMetrics.space2)
                HStack(spacing: 8) {
                    Text(tf("policy.retries_value", Int64(draftFallback.effectiveMaxRetries)))
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.accentPrimary)
                        .frame(minWidth: 36, alignment: .trailing)
                    Stepper("", value: retryStepperBinding, in: 0...3)
                        .labelsHidden()
                        .controlSize(.small)
                }
            }

            SettingsRowDivider()

            HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("policy.threshold"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                    Text(t("policy.threshold_hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                }
                Spacer(minLength: PlumeMetrics.space2)
                HStack(spacing: 8) {
                    Text(tf("policy.threshold_value", Int64(max(2, min(draftFallback.effectiveThreshold, 6)))))
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .frame(minWidth: 74, alignment: .trailing)
                    Stepper("", value: thresholdStepperBinding, in: 2...6)
                        .labelsHidden()
                        .controlSize(.small)
                }
            }

            SettingsRowDivider()

            HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("policy.cooldown"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                    Text(t("policy.cooldown_hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                }
                Spacer(minLength: PlumeMetrics.space2)
                HStack(spacing: 6) {
                    ForEach(AiResilienceEngine.cooldownOptionsSecs, id: \.self) { secs in
                        cooldownChip(secs: secs)
                    }
                }
            }
        }
    }

    private func cooldownChip(secs: UInt64) -> some View {
        let selected = draftFallback.effectiveCooldownSecs == secs
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                draftFallback.circuitCooldownSecs = secs
            }
            markDraftDirty()
        } label: {
            Text(AiResilienceEngine.formatDuration(secs: secs, localeCode: locale))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(selected ? .semibold : .medium)
                .foregroundStyle(selected ? palette.inkOnAccent : palette.inkPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(shape.fill(selected ? palette.accentPrimary : palette.surfaceSubtle))
                .overlay(
                    shape.strokeBorder(
                        selected ? palette.accentPrimary : palette.borderSubtle,
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    // MARK: - Section 2: Fallback Provider Configurator

    private var fallbackConfiguratorSection: some View {
        SettingsSectionCard(title: t("fallback.section_title")) {
            SettingsToggleRow(label: t("fallback.enable"), isOn: fallbackEnabledBinding)

            SettingsRowDivider()

            VStack(alignment: .leading, spacing: 8) {
                Text(t("fallback.presets_label"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)

                HStack(spacing: PlumeMetrics.space2) {
                    presetTile(.localOllama)
                    presetTile(.localCli)
                }
                .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: PlumeMetrics.space2) {
                    presetTile(.secondaryResponses)
                    presetTile(.openRouter)
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            SettingsRowDivider()

            SettingsControlRow(label: t("fallback.backend")) {
                Picker("", selection: Binding(
                    get: { draftFallback.backend },
                    set: { newBackend in
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            draftFallback.backend = newBackend
                        }
                        markDraftDirty()
                    }
                )) {
                    Text(t("fallback.backend.api")).tag(AiBackend.api)
                    Text(t("fallback.backend.cli")).tag(AiBackend.cli)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)
            }

            SettingsRowDivider()

            if draftFallback.backend == .api {
                apiFallbackFields
            } else {
                cliFallbackFields
            }

            SettingsRowDivider()

            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    Task { await runFallbackProbe() }
                } label: {
                    HStack(spacing: 6) {
                        if isTestingFallback {
                            ProgressView().controlSize(.small)
                            Text(t("fallback.action.testing"))
                        } else {
                            Image(systemName: "bolt.horizontal.circle")
                                .font(.system(size: 11.5, weight: .semibold))
                            Text(t("fallback.action.test"))
                        }
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .disabled(isTestingFallback || !draftFallback.hasValidTarget)

                if let probeResultOk {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.accentSuccess)
                        Text(probeResultOk)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentSuccess)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                } else if let probeResultError {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.accentDanger)
                        Text(probeResultError)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentDanger)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }

                Spacer(minLength: 0)
            }
        }
    }

    private func presetTile(_ preset: AiFallbackPreset) -> some View {
        let isSelected = AiResilienceEngine.matchesPreset(preset, config: draftFallback) && draftFallback.enabled
        return AiResiliencePresetCardButton(preset: preset, isSelected: isSelected, locale: locale) {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                AiResilienceEngine.applyPreset(preset, to: &draftFallback)
            }
            markDraftDirty()
        }
    }

    @ViewBuilder
    private var apiFallbackFields: some View {
        SettingsControlRow(label: t("fallback.protocol")) {
            Picker("", selection: Binding(
                get: { draftFallback.apiProtocol },
                set: {
                    draftFallback.apiProtocol = $0
                    markDraftDirty()
                }
            )) {
                ForEach(OpenAiProtocol.allCases) { proto in
                    Text(proto.localizedTitle(localeCode: locale)).tag(proto)
                }
            }
            .labelsHidden()
            .frame(width: 280, alignment: .trailing)
        }

        SettingsRowDivider()

        SettingsInputRow(
            label: t("fallback.base_url"),
            placeholder: t("fallback.base_url_placeholder"),
            text: Binding(
                get: { draftFallback.baseUrl },
                set: {
                    draftFallback.baseUrl = $0
                    markDraftDirty()
                }
            )
        )

        SettingsRowDivider()

        SettingsInputRow(
            label: t("fallback.model"),
            placeholder: t("fallback.model_placeholder"),
            text: Binding(
                get: { draftFallback.model },
                set: {
                    draftFallback.model = $0
                    markDraftDirty()
                }
            )
        )

        SettingsRowDivider()

        HStack(spacing: PlumeMetrics.space3) {
            HStack(spacing: 6) {
                Text(t("fallback.api_key"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                if draftFallback.apiKeyVaultId != nil && fallbackKeyInput.isEmpty {
                    Text(t("fallback.api_key_stored"))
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
                placeholder: t("fallback.api_key_placeholder"),
                text: Binding(
                    get: { fallbackKeyInput },
                    set: {
                        fallbackKeyInput = $0
                        markDraftDirty()
                    }
                ),
                isSecure: true
            )
            .frame(width: 280)
        }
    }

    @ViewBuilder
    private var cliFallbackFields: some View {
        SettingsControlRow(label: t("fallback.cli_preset")) {
            Picker("", selection: Binding(
                get: { draftFallback.cliPreset },
                set: {
                    draftFallback.cliPreset = $0
                    markDraftDirty()
                }
            )) {
                ForEach(AiCliPreset.allCases) { preset in
                    Text(preset.localizedTitle(localeCode: locale)).tag(preset)
                }
            }
            .labelsHidden()
            .frame(width: 280, alignment: .trailing)
        }

        SettingsRowDivider()

        SettingsControlRow(label: t("fallback.cli_protocol")) {
            Picker("", selection: Binding(
                get: { draftFallback.cliProtocol },
                set: {
                    draftFallback.cliProtocol = $0
                    markDraftDirty()
                }
            )) {
                ForEach(AiCliProtocol.allCases) { proto in
                    Text(proto.localizedTitle(localeCode: locale)).tag(proto)
                }
            }
            .labelsHidden()
            .frame(width: 280, alignment: .trailing)
        }

        SettingsRowDivider()

        if draftFallback.cliPreset == .custom {
            SettingsInputRow(
                label: t("fallback.cli_command"),
                placeholder: t("fallback.cli_command_placeholder"),
                text: Binding(
                    get: { draftFallback.cliCommand },
                    set: {
                        draftFallback.cliCommand = $0
                        markDraftDirty()
                    }
                )
            )
        } else {
            SettingsInputRow(
                label: t("fallback.cli_model"),
                placeholder: t("fallback.cli_model_placeholder"),
                text: Binding(
                    get: { draftFallback.cliModel },
                    set: {
                        draftFallback.cliModel = $0
                        markDraftDirty()
                    }
                )
            )
        }
    }

    // MARK: - Section 3: Telemetry & Events

    private var telemetryTimelineSection: some View {
        SettingsSectionCard(
            title: t("telemetry.section_title"),
            headerAccessory: {
                HStack(spacing: 6) {
                    if isDemoActive {
                        Button {
                            runDemoFailoverDrill()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "waveform.path.ecg")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(t("telemetry.action.drill"))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .focusEffectDisabled()
                    }

                    Button {
                        Task { await resetCircuit() }
                    } label: {
                        HStack(spacing: 4) {
                            if isResettingCircuit {
                                ProgressView().controlSize(.small)
                                Text(t("telemetry.action.resetting"))
                            } else {
                                Image(systemName: "arrow.counterclockwise")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(t("telemetry.action.reset"))
                            }
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                    .disabled(isResettingCircuit)

                    PlumeIconButton(
                        systemImage: "arrow.clockwise",
                        size: 24,
                        iconSize: 11,
                        helpText: t("telemetry.action.refresh")
                    ) {
                        Task { await refreshStatus() }
                    }
                    .disabled(isRefreshingStatus)
                }
            }
        ) {
            if let lastErr = status.lastError, !lastErr.isEmpty {
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.accentWarning)
                    Text(tf("telemetry.last_error", lastErr))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(shape.fill(palette.accentWarningSoft.opacity(0.55)))
            }

            if status.recentEvents.isEmpty {
                Text(t("telemetry.empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 6) {
                    ForEach(status.recentEvents) { ev in
                        AiResilienceEventRow(event: ev, locale: locale)
                    }
                }
            }
        }
    }

    // MARK: - Footer

    @ViewBuilder
    private var footerBarContent: some View {
        if isSaving {
            ProgressView().controlSize(.small)
            Text(t("footer.action.saving"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        } else if hasUnsavedChanges {
            Circle()
                .fill(palette.accentWarning)
                .frame(width: 7, height: 7)
            Text(t("footer.status.unsaved"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.accentWarning)
        } else {
            Image(systemName: "lock.shield")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.inkTertiary)
            Text(t("footer.status.ready"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
        }

        Spacer(minLength: PlumeMetrics.space2)

        Button(t("sheet.done")) {
            dismiss()
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary))

        Button {
            Task { await savePolicy() }
        } label: {
            Text(isSaving ? t("footer.action.saving") : t("footer.action.save"))
        }
        .buttonStyle(SettingsActionButtonStyle(variant: hasUnsavedChanges ? .primary : .secondary))
        .disabled(isSaving || !hasUnsavedChanges)
    }

    // MARK: - Actions

    private func initializeIfNeeded() {
        guard !didInitialize else { return }
        didInitialize = true
        draftFallback = store.settings.ai.fallback
        status = initialStatus
        Task { await refreshStatus() }
    }

    private func markDraftDirty() {
        hasUnsavedChanges = true
        statusNotice = nil
        errorNotice = nil
        probeResultOk = nil
        probeResultError = nil
    }

    private func refreshStatus() async {
        guard !isRefreshingStatus else { return }
        isRefreshingStatus = true
        defer { isRefreshingStatus = false }
        do {
            let live = try await store.client.aiResilienceStatus()
            status = live
            onStatusUpdated(live)
        } catch {
            if isDemoActive && status.recentEvents.isEmpty {
                let demo = AiResilienceEngine.demoFixtureStatus(for: store.settings.ai)
                status = demo
                onStatusUpdated(demo)
            }
        }
    }

    private func runFallbackProbe() async {
        guard !isTestingFallback else { return }
        isTestingFallback = true
        probeResultOk = nil
        probeResultError = nil
        errorNotice = nil
        defer { isTestingFallback = false }

        var probeConfig = store.settings.ai
        probeConfig.fallback = draftFallback

        do {
            let res = try await store.client.aiTestFallback(
                config: probeConfig,
                fallbackApiKeyPlaintext: draftFallbackKey
            )
            if res.ok {
                let proto = res.protocolUsed ?? draftFallback.backend.rawValue
                probeResultOk = tf("fallback.test_ok", proto, Int64(res.latencyMs))
            } else {
                probeResultError = tf("fallback.test_failed", res.message)
            }
        } catch {
            probeResultError = tf("fallback.test_failed", error.localizedDescription)
        }
    }

    private func resetCircuit() async {
        guard !isResettingCircuit else { return }
        isResettingCircuit = true
        errorNotice = nil
        defer { isResettingCircuit = false }
        do {
            let updated = try await store.client.aiResetCircuit()
            status = updated
            onStatusUpdated(updated)
            statusNotice = t("telemetry.reset_done")
        } catch {
            if isDemoActive {
                var cleared = status
                cleared.circuitState = .closed
                cleared.consecutiveFailures = 0
                cleared.cooldownRemainingSecs = 0
                cleared.lastError = nil
                status = cleared
                onStatusUpdated(cleared)
                statusNotice = t("telemetry.reset_done")
            } else {
                errorNotice = error.localizedDescription
            }
        }
    }

    private func runDemoFailoverDrill() {
        var drillConfig = store.settings.ai
        drillConfig.fallback = draftFallback
        let drilled = AiResilienceEngine.simulateDemoFailoverDrill(
            from: status,
            config: drillConfig
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            status = drilled
            statusNotice = t("telemetry.drill_done")
            errorNotice = nil
        }
        onStatusUpdated(drilled)
    }

    private func savePolicy() async {
        guard !isSaving else { return }
        isSaving = true
        errorNotice = nil
        statusNotice = nil
        defer { isSaving = false }

        var nextSettings = store.settings
        nextSettings.ai.fallback = draftFallback

        do {
            let updated = try await store.client.updateSettingsWithFallbackKey(
                nextSettings,
                aiApiKey: nil,
                aiFallbackApiKey: draftFallbackKey
            )
            store.settings = updated
            draftFallback = updated.ai.fallback
            fallbackKeyInput = ""
            hasUnsavedChanges = false
            statusNotice = t("footer.status.saved")
            onPolicySaved()
            await refreshStatus()
        } catch {
            errorNotice = tf("footer.save_failed", error.localizedDescription)
        }
    }
}
