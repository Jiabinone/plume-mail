import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

extension AiRoutingAndObservabilitySheetView {
    var costSummary: AiCostSummary {
        AiCostEstimationEngine.estimateCost(summary: summary, pricing: pricingPrefs)
    }

    var costEstimationSection: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let currentCost = costSummary

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            costHeaderBar(currentCost: currentCost)

            if currentCost.rows.isEmpty {
                Text(t("cost.empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            } else {
                costBreakdownTable(rows: currentCost.rows)
            }

            if showPricingEditor {
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                rateEditorPanel
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(t("cost.disclaimer"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                if currentCost.unpricedRecordCount > 0 {
                    Text(tf("cost.unpriced_note", Int64(currentCost.unpricedRecordCount)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func costHeaderBar(currentCost: AiCostSummary) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                    .fill(palette.accentAiSoft)
                Image(systemName: "dollarsign.circle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 24, height: 24)

            Text(t("cost.section_title"))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)

            HStack(spacing: 4) {
                Text(t("cost.total_label"))
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.inkSecondary)
                Text(AiCostEstimationEngine.formatUsd(currentCost.totalEstimatedUsd))
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.accentAi)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(palette.accentAiSoft))

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showPricingEditor.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: showPricingEditor ? "chevron.up" : "slider.horizontal.3")
                        .font(.system(size: 10, weight: .semibold))
                    Text(showPricingEditor ? t("cost.hide_rates") : t("cost.configure_rates"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                }
                .foregroundStyle(showPricingEditor ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(showPricingEditor ? palette.accentAiSoft : palette.surfaceSubtle)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(
                            showPricingEditor ? palette.accentAi.opacity(0.36) : palette.borderSubtle,
                            lineWidth: 1
                        )
                )
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
    }

    private func costBreakdownTable(rows: [AiScenarioCostRow]) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(t("cost.col.scenario"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(t("cost.col.calls"))
                    .frame(width: 44, alignment: .trailing)
                Text(t("cost.col.tokens"))
                    .frame(width: 132, alignment: .trailing)
                Text(t("cost.col.rate"))
                    .frame(width: 124, alignment: .trailing)
                Text(t("cost.col.est_cost"))
                    .frame(width: 78, alignment: .trailing)
            }
            .plumeFont(PlumeTypography.keycap)
            .foregroundStyle(palette.inkTertiary)
            .padding(.horizontal, 8)
            .padding(.bottom, 5)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            ForEach(Array(rows.enumerated()), id: \.element.id) { idx, row in
                HStack(spacing: PlumeMetrics.space2) {
                    HStack(spacing: 6) {
                        Image(systemName: AiRoutingObservabilityEngine.scenarioIcon(row.scenario))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                            .frame(width: 14)

                        Text(AiRoutingObservabilityEngine.scenarioTitle(row.scenario, localeCode: locale))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        Text(row.hasCustomOverride ? t("cost.badge.custom") : t("cost.badge.auto"))
                            .plumeFont(PlumeTypography.keycap)
                            .foregroundStyle(row.hasCustomOverride ? palette.accentAi : palette.inkTertiary)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule().fill(row.hasCustomOverride ? palette.accentAiSoft : palette.surfaceSubtle)
                            )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Text("\(row.calls)")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .frame(width: 44, alignment: .trailing)

                    Text(
                        "\(AiRoutingObservabilityEngine.formatTokens(row.inputTokens)) / \(AiRoutingObservabilityEngine.formatTokens(row.billedOutputTokens))"
                    )
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 132, alignment: .trailing)

                    Text(
                        AiCostEstimationEngine.formatRatePair(
                            inputPer1M: row.effectiveInputPer1M,
                            outputPer1M: row.effectiveOutputPer1M
                        )
                    )
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(row.hasCustomOverride ? palette.accentAi : palette.inkSecondary)
                    .frame(width: 124, alignment: .trailing)

                    Text(AiCostEstimationEngine.formatUsd(row.estimatedUsd))
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .frame(width: 78, alignment: .trailing)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)

                if idx < rows.count - 1 {
                    Rectangle().fill(palette.borderSubtle.opacity(0.65)).frame(height: 1)
                }
            }
        }
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle.opacity(0.55))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle.opacity(0.8), lineWidth: 1)
        )
    }

    private var rateEditorPanel: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("cost.editor.title"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(t("cost.editor.subtitle"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button(t("cost.action.reset_defaults")) {
                    pricingPrefs = AiPricingPreferences()
                    persistPricingPrefs()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .disabled(!pricingPrefs.hasAnyOverrides)
            }

            HStack(spacing: PlumeMetrics.space2) {
                Text(t("cost.col.scenario"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(t("cost.editor.input_per_1m"))
                    .frame(width: 120, alignment: .leading)
                Text(t("cost.editor.output_per_1m"))
                    .frame(width: 120, alignment: .leading)
                Spacer().frame(width: 58)
            }
            .plumeFont(PlumeTypography.keycap)
            .foregroundStyle(palette.inkTertiary)

            VStack(spacing: 6) {
                ForEach(AiCostEstimationEngine.canonicalScenarioOrder) { scenario in
                    AiScenarioPricingEditorRow(
                        scenario: scenario,
                        locale: locale,
                        currentOverride: pricingPrefs.override(for: scenario),
                        autoFallbackRate: autoReferenceRate(for: scenario),
                        onUpdate: { newRate in
                            pricingPrefs.setOverride(newRate, for: scenario)
                            persistPricingPrefs()
                        }
                    )
                }
            }
        }
        .padding(10)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func autoReferenceRate(for scenario: AiScenario) -> AiScenarioPricingRate {
        if let sample = summary.recentRecords.first(where: { $0.scenario == scenario }) {
            return AiCostEstimationEngine.defaultRate(
                forModel: sample.model,
                protocolName: sample.protocolName
            )
        }
        let route = store.settings.ai.scenarioRoutes[scenario]
        let configuredModel: String
        if route.enabled, let m = route.model?.trimmingCharacters(in: .whitespacesAndNewlines), !m.isEmpty {
            configuredModel = m
        } else {
            configuredModel = store.settings.ai.backend == .api
                ? store.settings.ai.model
                : store.settings.ai.cliModel
        }
        let proto = store.settings.ai.backend == .cli ? "cli" : nil
        return AiCostEstimationEngine.defaultRate(forModel: configuredModel, protocolName: proto)
    }

    private func persistPricingPrefs() {
        AiPricingPreferences.save(pricingPrefs, isDemo: isDemoActive)
        onPricingUpdated(pricingPrefs)
    }
}

private struct AiScenarioPricingEditorRow: View {
    let scenario: AiScenario
    let locale: String
    let currentOverride: AiScenarioPricingRate?
    let autoFallbackRate: AiScenarioPricingRate
    let onUpdate: (AiScenarioPricingRate?) -> Void

    @Environment(\.plumePalette) private var palette
    @State private var inputText: String
    @State private var outputText: String

    init(
        scenario: AiScenario,
        locale: String,
        currentOverride: AiScenarioPricingRate?,
        autoFallbackRate: AiScenarioPricingRate,
        onUpdate: @escaping (AiScenarioPricingRate?) -> Void
    ) {
        self.scenario = scenario
        self.locale = locale
        self.currentOverride = currentOverride
        self.autoFallbackRate = autoFallbackRate
        self.onUpdate = onUpdate
        self._inputText = State(
            initialValue: currentOverride.map { AiCostEstimationEngine.formatRateValue($0.inputUsdPer1M) } ?? ""
        )
        self._outputText = State(
            initialValue: currentOverride.map { AiCostEstimationEngine.formatRateValue($0.outputUsdPer1M) } ?? ""
        )
    }

    private func t(_ key: String) -> String {
        AiRoutingObservabilityL10n.string(key, localeCode: locale)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: locale), arguments: args)
    }

    var body: some View {
        let fieldShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
        let inPlaceholder = tf(
            "cost.editor.auto_placeholder",
            AiCostEstimationEngine.formatRateValue(autoFallbackRate.inputUsdPer1M)
        )
        let outPlaceholder = tf(
            "cost.editor.auto_placeholder",
            AiCostEstimationEngine.formatRateValue(autoFallbackRate.outputUsdPer1M)
        )

        return HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: AiRoutingObservabilityEngine.scenarioIcon(scenario))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(currentOverride != nil ? palette.accentAi : palette.inkSecondary)
                    .frame(width: 14)
                Text(AiRoutingObservabilityEngine.scenarioTitle(scenario, localeCode: locale))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            rateTextField(placeholder: inPlaceholder, text: $inputText, shape: fieldShape)
                .frame(width: 120)

            rateTextField(placeholder: outPlaceholder, text: $outputText, shape: fieldShape)
                .frame(width: 120)

            Text(currentOverride != nil ? t("cost.badge.custom") : t("cost.badge.auto"))
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(currentOverride != nil ? palette.accentAi : palette.inkTertiary)
                .frame(width: 58, alignment: .trailing)
        }
        .onChange(of: currentOverride) { _, newValue in
            if newValue == nil {
                if !inputText.isEmpty { inputText = "" }
                if !outputText.isEmpty { outputText = "" }
            }
        }
    }

    private func rateTextField(
        placeholder: String,
        text: Binding<String>,
        shape: RoundedRectangle
    ) -> some View {
        HStack(spacing: 4) {
            Text("$")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.inkTertiary)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .onChange(of: text.wrappedValue) { _, _ in
                    commitCurrentInput()
                }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4.5)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func commitCurrentInput() {
        let trimmedIn = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedOut = outputText.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedIn.isEmpty && trimmedOut.isEmpty {
            if currentOverride != nil {
                onUpdate(nil)
            }
            return
        }

        let parsedIn = parseNonNegativeDouble(trimmedIn)
        let parsedOut = parseNonNegativeDouble(trimmedOut)

        guard parsedIn != nil || parsedOut != nil else { return }

        let resolvedIn = parsedIn ?? currentOverride?.inputUsdPer1M ?? autoFallbackRate.inputUsdPer1M
        let resolvedOut = parsedOut ?? currentOverride?.outputUsdPer1M ?? autoFallbackRate.outputUsdPer1M
        let nextRate = AiScenarioPricingRate(inputUsdPer1M: resolvedIn, outputUsdPer1M: resolvedOut)
        if nextRate != currentOverride {
            onUpdate(nextRate)
        }
    }

    private func parseNonNegativeDouble(_ raw: String) -> Double? {
        guard !raw.isEmpty else { return nil }
        let normalized = raw.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, value >= 0 else {
            return nil
        }
        return value
    }
}
