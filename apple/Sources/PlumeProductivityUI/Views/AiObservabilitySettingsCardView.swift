import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Compact AI Settings card showing live Responses API telemetry KPIs, active scenario
/// route overrides, and launching `AiRoutingAndObservabilitySheetView`.
package struct AiObservabilitySettingsCardView: View {
    @Bindable package var store: AppStore
    package let fetchedModels: [AiModelInfo]
    package let onMutateRouting: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var summary: AiTelemetrySummaryResult = .empty
    @State private var pricingPrefs: AiPricingPreferences = .init()
    @State private var isLoading: Bool = false
    @State private var showStudioSheet: Bool = false
    @State private var initialTab: AiRoutingObservabilityTab = .routing

    package init(
        store: AppStore,
        fetchedModels: [AiModelInfo],
        onMutateRouting: @escaping () -> Void
    ) {
        self.store = store
        self.fetchedModels = fetchedModels
        self.onMutateRouting = onMutateRouting
    }

    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var locale: String { store.effectiveLocaleCode }
    private func t(_ key: String) -> String {
        AiRoutingObservabilityL10n.string(key, localeCode: locale)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: locale), arguments: args)
    }

    private var costSummary: AiCostSummary {
        AiCostEstimationEngine.estimateCost(summary: summary, pricing: pricingPrefs)
    }

    private var activeRouteCount: Int {
        store.settings.ai.scenarioRoutes.activeOverrideCount
    }

    private var responsesPct: Int64 {
        guard summary.totalCalls > 0 else { return 0 }
        return Int64((summary.responsesShare * 100.0).rounded())
    }

    package var body: some View {
        SettingsSectionCard(
            title: t("card.title"),
            footer: t("card.footer"),
            headerAccessory: {
                headerBadges
            }
        ) {
            kpiGrid

            SettingsRowDivider()

            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    initialTab = .routing
                    showStudioSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "waveform.path.ecg.rectangle")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(t("card.action.open_studio"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                Button {
                    initialTab = .telemetry
                    showStudioSheet = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chart.bar.xaxis")
                            .font(.system(size: 11, weight: .semibold))
                        Text(t("studio.tab.telemetry"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                Spacer(minLength: 0)

                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 26, height: 26)
                } else {
                    PlumeIconButton(
                        systemImage: "arrow.clockwise",
                        size: 26,
                        iconSize: 12,
                        helpText: t("card.action.refresh")
                    ) {
                        Task { await loadTelemetry() }
                    }
                }
            }
        }
        .task {
            pricingPrefs = AiPricingPreferences.load(isDemo: isDemoActive)
            await loadTelemetry()
        }
        .sheet(isPresented: $showStudioSheet, onDismiss: {
            if !isDemoActive {
                pricingPrefs = AiPricingPreferences.load(isDemo: false)
            }
            Task { await loadTelemetry() }
        }) {
            AiRoutingAndObservabilitySheetView(
                store: store,
                fetchedModels: fetchedModels,
                initialTab: initialTab,
                initialSummary: summary,
                initialPricing: pricingPrefs,
                onSummaryUpdated: { updated in
                    summary = updated
                },
                onPricingUpdated: { updatedPricing in
                    pricingPrefs = updatedPricing
                },
                onMutateRouting: onMutateRouting
            )
        }
    }

    private var headerBadges: some View {
        HStack(spacing: 6) {
            if summary.isDemoSeeded {
                Text(t("card.badge.demo_seeded"))
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.accentWarning)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.accentWarningSoft))
            }

            HStack(spacing: 4) {
                Circle()
                    .fill(summary.totalCalls > 0 ? palette.accentAi : palette.inkTertiary)
                    .frame(width: 6, height: 6)
                Text(
                    summary.totalCalls > 0
                        ? tf("card.badge.responses_ratio", responsesPct)
                        : t("card.badge.idle")
                )
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
            }
            .foregroundStyle(summary.totalCalls > 0 ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(summary.totalCalls > 0 ? palette.accentAiSoft : palette.surfaceSubtle))
        }
    }

    private var kpiGrid: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            compactKpiTile(
                title: t("card.kpi.calls"),
                value: "\(summary.totalCalls)",
                subtitle: AiRoutingObservabilityEngine.formatSuccessRate(
                    success: summary.successCalls,
                    total: summary.totalCalls
                ),
                accent: palette.accentPrimary,
                shape: shape
            )

            tokensKpiTile(shape: shape)

            compactKpiTile(
                title: t("card.kpi.avg_latency"),
                value: summary.totalCalls > 0
                    ? AiRoutingObservabilityEngine.formatLatency(summary.avgLatencyMs)
                    : "—",
                subtitle: summary.totalCalls > 0
                    ? tf("card.kpi.p95_sub", AiRoutingObservabilityEngine.formatLatency(summary.p95LatencyMs))
                    : "—",
                accent: palette.accentSuccess,
                shape: shape
            )

            compactKpiTile(
                title: t("card.kpi.routes"),
                value: activeRouteCount > 0
                    ? tf("card.kpi.routes_value", Int64(activeRouteCount))
                    : t("card.kpi.routes_global"),
                subtitle: store.settings.ai.backend == .api
                    ? store.settings.ai.model
                    : (store.settings.ai.cliModel.isEmpty ? store.settings.ai.cliPreset.rawValue : store.settings.ai.cliModel),
                accent: activeRouteCount > 0 ? palette.accentAi : palette.inkSecondary,
                shape: shape
            )
        }
    }

    private func tokensKpiTile(shape: RoundedRectangle) -> some View {
        let currentCost = costSummary
        let subtitle = summary.totalReasoningTokens > 0
            ? tf("card.kpi.reasoning_pill", AiRoutingObservabilityEngine.formatTokens(summary.totalReasoningTokens))
            : tf("telemetry.kpi.tokens_out", AiRoutingObservabilityEngine.formatTokens(summary.totalOutputTokens))

        return VStack(alignment: .leading, spacing: 3) {
            Text(t("card.kpi.tokens"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)

            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(AiRoutingObservabilityEngine.formatTokens(summary.totalTokens))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                if currentCost.pricedRecordCount > 0 {
                    Text(tf("card.kpi.est_spend", AiCostEstimationEngine.formatUsd(currentCost.totalEstimatedUsd)))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.accentAi)
                        .lineLimit(1)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(palette.accentAiSoft))
                }
            }

            Text(subtitle)
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(palette.accentAi)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func compactKpiTile(
        title: String,
        value: String,
        subtitle: String,
        accent: Color,
        shape: RoundedRectangle
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)

            Text(value)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Text(subtitle)
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(accent)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func loadTelemetry() async {
        isLoading = true
        defer { isLoading = false }
        if let result = try? await store.client.aiTelemetrySummary(limit: 50) {
            summary = result
        }
    }
}

// MARK: - Shared Sheet Tab & Filter Pill Subviews

package enum AiRoutingObservabilityTab: String, CaseIterable, Identifiable {
    case routing
    case telemetry

    package var id: String { rawValue }
}

struct AiObservabilityFilterPill: View {
    let title: String
    var systemImage: String? = nil
    let isSelected: Bool
    let reduceMotion: Bool
    let action: () -> Void

    @Environment(\.plumePalette) private var palette

    var body: some View {
        Button {
            withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                action()
            }
        } label: {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 9.5, weight: .semibold))
                }
                Text(title)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(isSelected ? .semibold : .medium)
            }
            .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    isSelected ? palette.accentAi.opacity(0.42) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }
}

struct AiObservabilityNoticeBanner: View {
    let text: String
    let isError: Bool

    @Environment(\.plumePalette) private var palette

    var body: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(isError ? palette.accentDanger : palette.accentSuccess)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(isError ? palette.accentDanger : palette.accentSuccess)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(isError ? palette.accentDangerSoft : palette.accentSuccessSoft)
        )
    }
}

struct AiRoutingPresetCardButton: View {
    let preset: AiRoutingPresetKind
    let locale: String
    let action: () -> Void

    @Environment(\.plumePalette) private var palette

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button(action: action) {
            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                        .fill(palette.accentAiSoft)
                    Image(systemName: preset.sfSymbol)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                }
                .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.localizedTitle(localeCode: locale))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(preset.localizedSubtitle(localeCode: locale))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.accentAi.opacity(0.8))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
        .focusEffectDisabled()
    }
}

struct AiTelemetryKpiStripView: View {
    let summary: AiTelemetrySummaryResult
    let locale: String

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        AiRoutingObservabilityL10n.string(key, localeCode: locale)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: locale), arguments: args)
    }

    var body: some View {
        HStack(spacing: PlumeMetrics.space2) {
            kpiCard(title: t("telemetry.kpi.calls_title")) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(summary.totalCalls)")
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.inkPrimary)
                    Text(
                        AiRoutingObservabilityEngine.formatSuccessRate(
                            success: summary.successCalls,
                            total: summary.totalCalls
                        )
                    )
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(summary.errorCalls == 0 ? palette.accentSuccess : palette.accentWarning)
                }
                Text(tf("telemetry.kpi.calls_sub", Int64(summary.successCalls), Int64(summary.errorCalls)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }

            kpiCard(title: t("telemetry.kpi.tokens_title")) {
                Text(AiRoutingObservabilityEngine.formatTokens(summary.totalTokens))
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.inkPrimary)

                tokenSegmentedBar

                HStack(spacing: 6) {
                    Text(tf("telemetry.kpi.tokens_in", AiRoutingObservabilityEngine.formatTokens(summary.totalInputTokens)))
                        .foregroundStyle(palette.accentPrimary)
                    Text(tf("telemetry.kpi.tokens_out", AiRoutingObservabilityEngine.formatTokens(summary.totalOutputTokens)))
                        .foregroundStyle(palette.accentSuccess)
                    if summary.totalReasoningTokens > 0 {
                        Text(tf("telemetry.kpi.tokens_reason", AiRoutingObservabilityEngine.formatTokens(summary.totalReasoningTokens)))
                            .foregroundStyle(palette.accentAi)
                    }
                }
                .plumeFont(PlumeTypography.keycap)
                .lineLimit(1)
            }

            kpiCard(title: t("telemetry.kpi.latency_title")) {
                Text(
                    summary.totalCalls > 0
                        ? AiRoutingObservabilityEngine.formatLatency(summary.avgLatencyMs)
                        : "—"
                )
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(palette.inkPrimary)
                Text(
                    summary.totalCalls > 0
                        ? tf("telemetry.kpi.latency_p95", AiRoutingObservabilityEngine.formatLatency(summary.p95LatencyMs))
                        : "—"
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
            }

            kpiCard(title: t("telemetry.kpi.protocol_title")) {
                let pct = summary.totalCalls > 0 ? Int64((summary.responsesShare * 100.0).rounded()) : 0
                Text(summary.totalCalls > 0 ? tf("card.badge.responses_ratio", pct) : "—")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.accentAi)
                    .lineLimit(1)
                Text(
                    tf(
                        "telemetry.kpi.protocol_sub",
                        Int64(summary.responsesCalls),
                        Int64(summary.chatCompletionsCalls),
                        Int64(summary.cliCalls)
                    )
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
            }
        }
    }

    private func kpiCard<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
            content()
        }
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var tokenSegmentedBar: some View {
        let total = max(1, Double(summary.totalInputTokens + summary.totalOutputTokens + summary.totalReasoningTokens))
        let inFrac = Double(summary.totalInputTokens) / total
        let outFrac = Double(summary.totalOutputTokens) / total
        let reasonFrac = Double(summary.totalReasoningTokens) / total

        return GeometryReader { geo in
            let w = geo.size.width
            HStack(spacing: 1) {
                if summary.totalTokens == 0 && summary.totalReasoningTokens == 0 {
                    Capsule().fill(palette.borderSubtle)
                } else {
                    if inFrac > 0 {
                        Rectangle().fill(palette.accentPrimary).frame(width: max(2, w * inFrac))
                    }
                    if outFrac > 0 {
                        Rectangle().fill(palette.accentSuccess).frame(width: max(2, w * outFrac))
                    }
                    if reasonFrac > 0 {
                        Rectangle().fill(palette.accentAi).frame(width: max(2, w * reasonFrac))
                    }
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: 5)
    }
}

struct AiTelemetryTraceRowView: View {
    let record: AiTelemetryRecord
    let isExpanded: Bool
    let locale: String
    let onToggleExpand: () -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        AiRoutingObservabilityL10n.string(key, localeCode: locale)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: locale), arguments: args)
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let hasError = record.errorSummary?.isEmpty == false

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: PlumeMetrics.space2) {
                Circle()
                    .fill(record.ok ? palette.accentSuccess : palette.accentDanger)
                    .frame(width: 7, height: 7)

                HStack(spacing: 4) {
                    Image(systemName: AiRoutingObservabilityEngine.scenarioIcon(record.scenario))
                        .font(.system(size: 10, weight: .semibold))
                    Text(AiRoutingObservabilityEngine.scenarioTitle(record.scenario, localeCode: locale))
                        .plumeFont(PlumeTypography.keycap)
                        .fontWeight(.medium)
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(palette.surfaceSubtle))

                Text(record.model)
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Text(AiRoutingObservabilityEngine.protocolDisplayLabel(record.protocolName, localeCode: locale))
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(record.isResponsesProtocol ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(record.isResponsesProtocol ? palette.accentAiSoft : palette.surfaceSubtle))

                if record.sseFallback {
                    Text(t("telemetry.badge.sse_fallback"))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.accentWarning)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentWarningSoft))
                }

                Spacer(minLength: 4)

                Text(AiRoutingObservabilityEngine.formatLatency(record.latencyMs))
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)

                Text(AiRoutingObservabilityEngine.formatRelativeTime(timestampTs: record.timestampTs, localeCode: locale))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .frame(minWidth: 52, alignment: .trailing)
            }

            HStack(spacing: PlumeMetrics.space2) {
                if record.inputTokens != nil || record.outputTokens != nil {
                    let base = tf(
                        "telemetry.trace.tokens_detail",
                        AiRoutingObservabilityEngine.formatTokens(record.inputTokens ?? 0),
                        AiRoutingObservabilityEngine.formatTokens(record.outputTokens ?? 0)
                    )
                    let reasonSuffix: String = {
                        guard let r = record.reasoningTokens, r > 0 else { return "" }
                        return tf("telemetry.trace.tokens_reason_suffix", AiRoutingObservabilityEngine.formatTokens(r))
                    }()
                    Text(base + reasonSuffix)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                } else {
                    Text(t("telemetry.trace.no_tokens"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }

                if record.reasoningChunks > 0 {
                    Text(tf("telemetry.badge.reasoning_chunks", Int64(record.reasoningChunks)))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.accentAiSoft.opacity(0.75)))
                }

                Spacer(minLength: 0)

                if hasError {
                    HStack(spacing: 3) {
                        Text(t("telemetry.trace.error_hint"))
                            .plumeFont(PlumeTypography.keycap)
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(palette.accentDanger)
                }
            }
            .padding(.leading, 15)

            if isExpanded, let errorText = record.errorSummary, !errorText.isEmpty {
                Text(errorText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(palette.accentDanger)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2).fill(palette.accentDangerSoft))
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(shape.fill(palette.surfaceCard))
        .overlay(
            shape.strokeBorder(
                record.ok ? palette.borderSubtle : palette.accentDanger.opacity(0.32),
                lineWidth: 1
            )
        )
        .contentShape(shape)
        .onTapGesture {
            if hasError {
                onToggleExpand()
            }
        }
    }
}
