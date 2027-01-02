import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

// MARK: - AI Routing & Responses API Observability Studio Sheet (780×580)

package struct AiRoutingAndObservabilitySheetView: View {
    @Bindable package var store: AppStore
    package let fetchedModels: [AiModelInfo]
    package let initialTab: AiRoutingObservabilityTab
    package let initialSummary: AiTelemetrySummaryResult
    package let initialPricing: AiPricingPreferences?
    package let onSummaryUpdated: (AiTelemetrySummaryResult) -> Void
    package let onPricingUpdated: (AiPricingPreferences) -> Void
    package let onMutateRouting: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var activeTab: AiRoutingObservabilityTab
    @State var summary: AiTelemetrySummaryResult
    @State var pricingPrefs: AiPricingPreferences
    @State var showPricingEditor: Bool = false
    @State private var isRefreshing: Bool = false
    @State private var isClearing: Bool = false
    @State private var isSaving: Bool = false
    @State private var hasUnsavedRouting: Bool = false
    @State private var statusBanner: String? = nil
    @State private var errorBanner: String? = nil

    @State private var selectedScenarioFilter: AiScenario? = nil
    @State private var selectedStatusFilter: AiTelemetryStatusFilter = .all
    @State private var expandedRecordIds: Set<String> = []

    package init(
        store: AppStore,
        fetchedModels: [AiModelInfo],
        initialTab: AiRoutingObservabilityTab = .routing,
        initialSummary: AiTelemetrySummaryResult = .empty,
        initialPricing: AiPricingPreferences? = nil,
        onSummaryUpdated: @escaping (AiTelemetrySummaryResult) -> Void = { _ in },
        onPricingUpdated: @escaping (AiPricingPreferences) -> Void = { _ in },
        onMutateRouting: @escaping () -> Void = {}
    ) {
        self.store = store
        self.fetchedModels = fetchedModels
        self.initialTab = initialTab
        self.initialSummary = initialSummary
        self.initialPricing = initialPricing
        self.onSummaryUpdated = onSummaryUpdated
        self.onPricingUpdated = onPricingUpdated
        self.onMutateRouting = onMutateRouting
        self._activeTab = State(initialValue: initialTab)
        self._summary = State(initialValue: initialSummary)
        self._pricingPrefs = State(initialValue: initialPricing ?? .init())
    }

    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    var locale: String { store.effectiveLocaleCode }
    func t(_ key: String) -> String {
        AiRoutingObservabilityL10n.string(key, localeCode: locale)
    }

    func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: locale), arguments: args)
    }

    private var globalModelDisplay: String {
        let raw = store.settings.ai.backend == .api ? store.settings.ai.model : store.settings.ai.cliModel
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "gpt-4o-mini" : trimmed
    }

    private var filteredRecords: [AiTelemetryRecord] {
        AiRoutingObservabilityEngine.filterRecords(
            summary.recentRecords,
            scenario: selectedScenarioFilter,
            status: selectedStatusFilter
        )
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            Group {
                switch activeTab {
                case .routing:
                    routingTabBody
                case .telemetry:
                    telemetryTabBody
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            SettingsFooterBar {
                footerContent
            }
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .task {
            if initialPricing == nil {
                pricingPrefs = AiPricingPreferences.load(isDemo: isDemoActive)
            }
            await refreshTelemetry()
        }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "waveform.path.ecg.rectangle")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(t("studio.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(t("studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Picker("", selection: $activeTab) {
                Text(t("studio.tab.routing")).tag(AiRoutingObservabilityTab.routing)
                Text(t("studio.tab.telemetry")).tag(AiRoutingObservabilityTab.telemetry)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 248)

            Button(t("studio.done")) {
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

    // MARK: - Tab 1: Scenario Routing

    private var routingTabBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                globalBaselineStrip

                if let errorBanner {
                    AiObservabilityNoticeBanner(text: errorBanner, isError: true)
                } else if let statusBanner {
                    AiObservabilityNoticeBanner(text: statusBanner, isError: false)
                }

                recommendedPresetsSection

                VStack(spacing: PlumeMetrics.space3) {
                    ForEach(AiScenario.configurableCases) { scenario in
                        scenarioRouteCard(scenario)
                    }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var globalBaselineStrip: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let effortLabel = store.settings.ai.reasoningEffort.localizedTitle(localeCode: locale)
        let outLangLabel = AiOutputLanguage.from(code: store.settings.ai.outputLanguage)
            .localizedTitle(localeCode: locale)

        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "slider.horizontal.below.square.filled.and.square")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
            Text(tf("routing.global_summary", globalModelDisplay, effortLabel, outLangLabel))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            Text(
                tf("card.kpi.routes_value", Int64(store.settings.ai.scenarioRoutes.activeOverrideCount))
            )
            .plumeFont(PlumeTypography.keycap)
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(palette.accentAiSoft))
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 8)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var recommendedPresetsSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(t("preset.section_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: PlumeMetrics.space2),
                    GridItem(.flexible(), spacing: PlumeMetrics.space2),
                ],
                spacing: PlumeMetrics.space2
            ) {
                ForEach(AiRoutingPresetKind.allCases) { preset in
                    AiRoutingPresetCardButton(preset: preset, locale: locale) {
                        applyPreset(preset)
                    }
                }
            }
        }
    }

    private func scenarioRouteCard(_ scenario: AiScenario) -> some View {
        let route = store.settings.ai.scenarioRoutes[scenario]
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let effectiveModel = route.model?.trimmingCharacters(in: .whitespacesAndNewlines)
        let modelForCheck = (effectiveModel?.isEmpty == false) ? effectiveModel! : globalModelDisplay
        let reasoningActive = (route.reasoningEffort ?? store.settings.ai.reasoningEffort) != .defaultValue
            || AiRoutingObservabilityEngine.isLikelyReasoningModel(modelForCheck)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(route.enabled ? palette.accentAiSoft : palette.surfaceSubtle)
                    Image(systemName: AiRoutingObservabilityEngine.scenarioIcon(scenario))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(route.enabled ? palette.accentAi : palette.inkSecondary)
                }
                .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(AiRoutingObservabilityEngine.scenarioTitle(scenario, localeCode: locale))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(AiRoutingObservabilityEngine.scenarioDescription(scenario, localeCode: locale))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: 6) {
                    Text(t("routing.override_toggle"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(route.enabled ? palette.accentAi : palette.inkTertiary)
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { store.settings.ai.scenarioRoutes[scenario].enabled },
                            set: { newVal in
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                    store.settings.ai.scenarioRoutes[scenario].enabled = newVal
                                }
                                markRoutingDirty()
                            }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
            }

            if !route.enabled {
                Text(tf("routing.inheriting_global", globalModelDisplay))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.leading, 36)
            } else {
                Rectangle().fill(palette.borderSubtle).frame(height: 1)

                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    // Row 1: Model override + Fetched models dropdown
                    HStack(spacing: PlumeMetrics.space2) {
                        Text(t("routing.field.model"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .frame(width: 112, alignment: .leading)

                        TextField(
                            tf("routing.field.model_placeholder", globalModelDisplay),
                            text: Binding(
                                get: { store.settings.ai.scenarioRoutes[scenario].model ?? "" },
                                set: { raw in
                                    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                                    store.settings.ai.scenarioRoutes[scenario].model = trimmed.isEmpty ? nil : raw
                                    markRoutingDirty()
                                }
                            )
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5.5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                        if !fetchedModels.isEmpty {
                            Menu {
                                Button(t("routing.option.inherit_global")) {
                                    store.settings.ai.scenarioRoutes[scenario].model = nil
                                    markRoutingDirty()
                                }
                                Divider()
                                ForEach(fetchedModels) { model in
                                    Button {
                                        store.settings.ai.scenarioRoutes[scenario].model = model.id
                                        markRoutingDirty()
                                    } label: {
                                        HStack {
                                            Text(model.id)
                                            if store.settings.ai.scenarioRoutes[scenario].model == model.id {
                                                Image(systemName: "checkmark")
                                            }
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text("\(fetchedModels.count)")
                                        .plumeFont(PlumeTypography.timestamp)
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 9, weight: .semibold))
                                }
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                            }
                            .menuStyle(.borderlessButton)
                            .fixedSize()
                        }
                    }

                    // Row 2: Reasoning Effort & Output Language side-by-side
                    HStack(spacing: PlumeMetrics.space3) {
                        HStack(spacing: PlumeMetrics.space2) {
                            Text(t("routing.field.reasoning"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .frame(width: 112, alignment: .leading)

                            Picker(
                                "",
                                selection: Binding<String>(
                                    get: { store.settings.ai.scenarioRoutes[scenario].reasoningEffort?.rawValue ?? "__inherit__" },
                                    set: { raw in
                                        store.settings.ai.scenarioRoutes[scenario].reasoningEffort =
                                            raw == "__inherit__" ? nil : ReasoningEffort(rawValue: raw)
                                        markRoutingDirty()
                                    }
                                )
                            ) {
                                Text(t("routing.option.inherit_global")).tag("__inherit__")
                                Divider()
                                ForEach(ReasoningEffort.allCases) { effort in
                                    Text(effort.localizedTitle(localeCode: locale)).tag(effort.rawValue)
                                }
                            }
                            .labelsHidden()
                            .frame(maxWidth: .infinity)
                        }

                        HStack(spacing: PlumeMetrics.space2) {
                            Text(t("routing.field.output_language"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .frame(width: 100, alignment: .leading)

                            Picker(
                                "",
                                selection: Binding<String>(
                                    get: { store.settings.ai.scenarioRoutes[scenario].outputLanguage ?? "__inherit__" },
                                    set: { raw in
                                        store.settings.ai.scenarioRoutes[scenario].outputLanguage =
                                            raw == "__inherit__" ? nil : raw
                                        markRoutingDirty()
                                    }
                                )
                            ) {
                                Text(t("routing.option.inherit_global")).tag("__inherit__")
                                Divider()
                                ForEach(AiOutputLanguage.allCases) { lang in
                                    Text(lang.localizedTitle(localeCode: locale)).tag(lang.rawValue)
                                }
                            }
                            .labelsHidden()
                            .frame(maxWidth: .infinity)
                        }
                    }

                    // Row 3: Temperature Override Toggle & Slider (0.00–1.00)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: PlumeMetrics.space2) {
                            Text(t("routing.field.temperature"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .frame(width: 112, alignment: .leading)

                            Toggle(
                                t("routing.field.temperature_custom"),
                                isOn: Binding(
                                    get: { store.settings.ai.scenarioRoutes[scenario].temperatureX100 != nil },
                                    set: { custom in
                                        store.settings.ai.scenarioRoutes[scenario].temperatureX100 = custom ? 20 : nil
                                        markRoutingDirty()
                                    }
                                )
                            )
                            .toggleStyle(.checkbox)
                            .controlSize(.small)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)

                            if let tempX100 = store.settings.ai.scenarioRoutes[scenario].temperatureX100 {
                                Slider(
                                    value: Binding(
                                        get: { Double(min(tempX100, 100)) / 100.0 },
                                        set: { val in
                                            let scaled = UInt16((val * 100.0).rounded())
                                            store.settings.ai.scenarioRoutes[scenario].temperatureX100 = min(scaled, 100)
                                            markRoutingDirty()
                                        }
                                    ),
                                    in: 0.0...1.0,
                                    step: 0.05
                                )
                                .controlSize(.small)
                                .frame(maxWidth: 220)

                                Text(AiRoutingObservabilityEngine.formatTemperature(tempX100))
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(palette.accentAi)
                                    .frame(width: 40, alignment: .trailing)
                            } else {
                                Text(t("routing.field.temperature_inherit"))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkTertiary)
                            }
                            Spacer(minLength: 0)
                        }

                        if reasoningActive && store.settings.ai.scenarioRoutes[scenario].temperatureX100 != nil {
                            Text(t("routing.field.temperature_reasoning_note"))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.accentWarning)
                                .padding(.leading, 120)
                        }
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(
            shape.strokeBorder(
                route.enabled ? palette.accentAi.opacity(palette.isDark ? 0.34 : 0.24) : palette.borderSubtle,
                lineWidth: 1
            )
        )
    }

    // MARK: - Tab 2: Responses API Telemetry & Trace

    private var telemetryTabBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if summary.isDemoSeeded {
                    HStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.accentWarning)
                        Text(t("telemetry.demo_banner"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
                }

                if let errorBanner {
                    AiObservabilityNoticeBanner(text: errorBanner, isError: true)
                } else if let statusBanner {
                    AiObservabilityNoticeBanner(text: statusBanner, isError: false)
                }

                AiTelemetryKpiStripView(summary: summary, locale: locale)
                costEstimationSection
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                filterBar

                if filteredRecords.isEmpty {
                    emptyTraceState
                        .padding(.vertical, 28)
                } else {
                    LazyVStack(spacing: 6) {
                        ForEach(filteredRecords) { record in
                            AiTelemetryTraceRowView(
                                record: record,
                                isExpanded: expandedRecordIds.contains(record.id),
                                locale: locale
                            ) {
                                withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                                    if expandedRecordIds.contains(record.id) {
                                        expandedRecordIds.remove(record.id)
                                    } else {
                                        expandedRecordIds.insert(record.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var filterBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    AiObservabilityFilterPill(
                        title: t("telemetry.filter.all_scenarios"),
                        isSelected: selectedScenarioFilter == nil,
                        reduceMotion: reduceMotion
                    ) {
                        selectedScenarioFilter = nil
                    }
                    ForEach(AiScenario.configurableCases) { scenario in
                        AiObservabilityFilterPill(
                            title: AiRoutingObservabilityEngine.scenarioTitle(scenario, localeCode: locale),
                            systemImage: AiRoutingObservabilityEngine.scenarioIcon(scenario),
                            isSelected: selectedScenarioFilter == scenario,
                            reduceMotion: reduceMotion
                        ) {
                            selectedScenarioFilter = (selectedScenarioFilter == scenario) ? nil : scenario
                        }
                    }
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 4) {
                ForEach(AiTelemetryStatusFilter.allCases) { filter in
                    AiObservabilityFilterPill(
                        title: filter.localizedTitle(localeCode: locale),
                        isSelected: selectedStatusFilter == filter,
                        reduceMotion: reduceMotion
                    ) {
                        selectedStatusFilter = filter
                    }
                }
            }
        }
    }

    private var emptyTraceState: some View {
        VStack(spacing: PlumeMetrics.space2) {
            Spacer()
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(t("telemetry.empty.title"))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
            Text(
                summary.recentRecords.isEmpty
                    ? t("telemetry.empty.subtitle")
                    : t("telemetry.empty.filtered_subtitle")
            )
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 420)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer

    @ViewBuilder
    private var footerContent: some View {
        switch activeTab {
        case .routing:
            Button(t("routing.action.reset_all")) {
                store.settings.ai.scenarioRoutes = AiScenarioRoutes()
                markRoutingDirty()
                statusBanner = t("routing.status.reset")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .disabled(store.settings.ai.scenarioRoutes == AiScenarioRoutes())

            Spacer(minLength: PlumeMetrics.space2)

            if isSaving {
                ProgressView().controlSize(.small)
                Text(t("routing.status.saving"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            } else if hasUnsavedRouting {
                Circle().fill(palette.accentWarning).frame(width: 7, height: 7)
                Text(t("routing.status.unsaved"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentWarning)
            }

            Button(t("routing.action.save")) {
                Task { await saveRoutingSettings() }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: hasUnsavedRouting ? .primary : .secondary, compact: true))
            .focusEffectDisabled()
            .disabled(isSaving)

        case .telemetry:
            Button {
                Task { await refreshTelemetry() }
            } label: {
                if isRefreshing {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.small)
                        Text(t("telemetry.action.refresh"))
                    }
                } else {
                    Label(t("telemetry.action.refresh"), systemImage: "arrow.clockwise")
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .disabled(isRefreshing)

            Button {
                let json = AiRoutingObservabilityEngine.buildSanitizedJsonReport(
                    summary: summary,
                    config: store.settings.ai,
                    pricing: pricingPrefs
                )
                store.copyWithToast(value: json, label: t("telemetry.toast.copied_json"))
                statusBanner = t("telemetry.toast.copied_json")
                errorBanner = nil
            } label: {
                Label(t("telemetry.action.copy_json"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                Task { await clearTelemetry() }
            } label: {
                Label(t("telemetry.action.clear"), systemImage: "trash")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
            .focusEffectDisabled()
            .disabled(isClearing || (summary.totalCalls == 0 && !summary.isDemoSeeded))
        }
    }

    // MARK: - Actions

    private func applyPreset(_ preset: AiRoutingPresetKind) {
        AiRoutingObservabilityEngine.applyRecommendedPreset(
            preset,
            to: &store.settings.ai.scenarioRoutes,
            baseConfig: store.settings.ai,
            availableModels: fetchedModels
        )
        markRoutingDirty()
        let scenarioName = AiRoutingObservabilityEngine.scenarioTitle(preset.targetScenario, localeCode: locale)
        statusBanner = tf("preset.applied_status", preset.localizedTitle(localeCode: locale), scenarioName)
    }

    private func markRoutingDirty() {
        hasUnsavedRouting = true
        errorBanner = nil
        onMutateRouting()
    }

    private func saveRoutingSettings() async {
        guard !isSaving else { return }
        isSaving = true
        errorBanner = nil
        defer { isSaving = false }
        do {
            let updated = try await store.client.updateSettings(store.settings, aiApiKey: nil)
            store.settings = updated
            hasUnsavedRouting = false
            statusBanner = t("routing.status.saved")
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    private func refreshTelemetry() async {
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let fetched = try await store.client.aiTelemetrySummary(limit: 50)
            summary = fetched
            onSummaryUpdated(fetched)
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    private func clearTelemetry() async {
        isClearing = true
        errorBanner = nil
        defer { isClearing = false }
        do {
            let res = try await store.client.aiTelemetryClear()
            statusBanner = tf("telemetry.status.cleared", Int64(res.cleared))
            await refreshTelemetry()
        } catch {
            errorBanner = error.localizedDescription
        }
    }
}
