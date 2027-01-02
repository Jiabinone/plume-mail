import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Compact `Settings -> AI` card surfacing live AI circuit-breaker health, configured
/// secondary fallback target, retry/failover counters, and launching `AiResilienceStudioSheetView`.
package struct AiResilienceSettingsCardView: View {
    @Bindable package var store: AppStore
    package let onMutate: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var status: AiResilienceStatus = .empty
    @State private var isLoading: Bool = false
    @State private var isResetting: Bool = false
    @State private var showStudioSheet: Bool = false
    @State private var actionError: String? = nil

    package init(
        store: AppStore,
        onMutate: @escaping () -> Void = {}
    ) {
        self.store = store
        self.onMutate = onMutate
    }

    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var locale: String { store.effectiveLocaleCode }

    private func t(_ key: String) -> String {
        AiResilienceL10n.string(key, localeCode: locale)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: locale), arguments: args)
    }

    private var healthLevel: AiResilienceHealthLevel {
        AiResilienceEngine.healthLevel(for: status)
    }

    private var canResetCircuit: Bool {
        status.circuitState != .closed || status.consecutiveFailures > 0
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

            if let actionError {
                AiObservabilityNoticeBanner(text: actionError, isError: true)
            }

            SettingsRowDivider()

            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    showStudioSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(t("card.action.open_studio"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                if canResetCircuit {
                    Button {
                        Task { await resetCircuit() }
                    } label: {
                        HStack(spacing: 5) {
                            if isResetting {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "arrow.counterclockwise.circle")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            Text(t("card.action.reset_circuit"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                    .disabled(isResetting)
                }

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
                        Task { await loadStatus() }
                    }
                }
            }
        }
        .task {
            await loadStatus()
        }
        .sheet(isPresented: $showStudioSheet, onDismiss: {
            Task { await loadStatus() }
        }) {
            AiResilienceStudioSheetView(
                store: store,
                initialStatus: status,
                onStatusUpdated: { updated in
                    status = updated
                },
                onPolicySaved: {
                    Task { await loadStatus() }
                }
            )
        }
    }

    private var headerBadges: some View {
        HStack(spacing: 6) {
            if status.isDemoSeeded {
                Text(t("card.badge.demo"))
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.accentWarning)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.accentWarningSoft))
            }

            AiResilienceHealthPill(level: healthLevel, locale: locale)
        }
    }

    private var kpiGrid: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let fallbackCfg = store.settings.ai.fallback
        let targetText = AiResilienceEngine.activeTargetSummary(
            config: fallbackCfg,
            status: status,
            localeCode: locale
        )
        let fallbackSubtitle: String = if fallbackCfg.isConfigured {
            tf(
                "card.kpi.fallback_active",
                fallbackCfg.backend == .api ? t("fallback.backend.api") : t("fallback.backend.cli")
            )
        } else {
            t("card.kpi.fallback_standby")
        }

        let circuitSub: String = if status.circuitState == .open && status.cooldownRemainingSecs > 0 {
            tf(
                "card.kpi.cooldown_sub",
                AiResilienceEngine.formatDuration(secs: status.cooldownRemainingSecs, localeCode: locale)
            )
        } else {
            tf(
                "card.kpi.failures_sub",
                Int64(status.consecutiveFailures),
                Int64(max(1, status.failureThreshold))
            )
        }

        let failoverSub: String = if let ts = status.lastFailoverTs {
            tf(
                "card.kpi.last_failover_sub",
                AiResilienceEngine.formatRelativeTime(timestampTs: ts, localeCode: locale)
            )
        } else {
            t("card.kpi.ready_sub")
        }

        return HStack(spacing: PlumeMetrics.space2) {
            kpiTile(
                title: t("card.kpi.circuit"),
                value: AiResilienceEngine.circuitStateLabel(status.circuitState, localeCode: locale),
                subtitle: circuitSub,
                accent: healthTint,
                shape: shape
            )

            kpiTile(
                title: t("card.kpi.fallback"),
                value: targetText,
                subtitle: fallbackSubtitle,
                accent: fallbackCfg.isConfigured ? palette.accentSuccess : palette.inkTertiary,
                shape: shape
            )

            kpiTile(
                title: t("card.kpi.retries"),
                value: "\(status.totalRetries)",
                subtitle: tf("card.kpi.retry_budget_sub", Int64(fallbackCfg.effectiveMaxRetries)),
                accent: palette.accentPrimary,
                shape: shape
            )

            kpiTile(
                title: t("card.kpi.failovers"),
                value: "\(status.totalFailovers)",
                subtitle: failoverSub,
                accent: status.totalFailovers > 0 ? palette.accentAi : palette.inkSecondary,
                shape: shape
            )
        }
    }

    private var healthTint: Color {
        switch healthLevel {
        case .healthy: palette.accentSuccess
        case .degraded: palette.accentWarning
        case .failoverActive: palette.accentDanger
        }
    }

    private func kpiTile(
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
                .truncationMode(.tail)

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

    private func loadStatus() async {
        guard !isLoading else { return }
        isLoading = true
        actionError = nil
        defer { isLoading = false }
        do {
            status = try await store.client.aiResilienceStatus()
        } catch {
            if isDemoActive {
                status = AiResilienceEngine.demoFixtureStatus(for: store.settings.ai)
            } else {
                actionError = error.localizedDescription
            }
        }
    }

    private func resetCircuit() async {
        guard !isResetting else { return }
        isResetting = true
        actionError = nil
        defer { isResetting = false }
        do {
            status = try await store.client.aiResetCircuit()
        } catch {
            if isDemoActive {
                status.circuitState = .closed
                status.consecutiveFailures = 0
                status.cooldownRemainingSecs = 0
                status.lastError = nil
            } else {
                actionError = error.localizedDescription
            }
        }
    }
}

struct AiResilienceHealthPill: View {
    let level: AiResilienceHealthLevel
    let locale: String

    @Environment(\.plumePalette) private var palette

    private var tint: Color {
        switch level {
        case .healthy: palette.accentSuccess
        case .degraded: palette.accentWarning
        case .failoverActive: palette.accentDanger
        }
    }

    private var bg: Color {
        switch level {
        case .healthy: palette.accentSuccessSoft
        case .degraded: palette.accentWarningSoft
        case .failoverActive: palette.accentDangerSoft
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(tint)
                .frame(width: 6, height: 6)
            Text(AiResilienceEngine.healthTitle(for: level, localeCode: locale))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(bg))
    }
}

struct AiResilienceDemoBanner: View {
    let text: String

    @Environment(\.plumePalette) private var palette

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(shape.fill(palette.accentWarningSoft.opacity(0.65)))
        .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.30), lineWidth: 1))
    }
}

struct AiResiliencePresetCardButton: View {
    let preset: AiFallbackPreset
    let isSelected: Bool
    let locale: String
    let action: () -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        AiResilienceL10n.string(key, localeCode: locale)
    }

    var body: some View {
        let desc = AiResilienceEngine.descriptor(for: preset)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: desc.sfSymbol)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(isSelected ? palette.accentAiSoft : palette.surfaceCard))

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(t("fallback.preset.\(preset.rawValue).title"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(t("fallback.preset.\(preset.rawValue).subtitle"))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentAi)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(isSelected ? palette.accentAiSoft.opacity(0.55) : palette.surfaceSubtle))
            .overlay(
                shape.strokeBorder(
                    isSelected ? palette.accentAi.opacity(0.55) : palette.borderSubtle,
                    lineWidth: isSelected ? 1.25 : 1
                )
            )
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }
}

struct AiResilienceEventRow: View {
    let event: AiResilienceEvent
    let locale: String

    @Environment(\.plumePalette) private var palette

    private var badgeColors: (Color, Color) {
        switch event.kind {
        case "failover":
            return (palette.accentAi, palette.accentAiSoft)
        case "circuit_open", "failover_failed":
            return (palette.accentDanger, palette.accentDangerSoft)
        case "retry", "circuit_half_open":
            return (palette.accentWarning, palette.accentWarningSoft)
        default:
            return (palette.accentSuccess, palette.accentSuccessSoft)
        }
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let (tint, bg) = badgeColors

        return HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Text(AiResilienceEngine.eventKindLabel(event.kind, localeCode: locale))
                .plumeFont(PlumeTypography.keycap)
                .fontWeight(.semibold)
                .foregroundStyle(tint)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(bg))
                .fixedSize()

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(event.target)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if event.latencyMs > 0 {
                        Text("\(event.latencyMs) ms")
                            .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    Spacer(minLength: 0)
                    Text(AiResilienceEngine.formatRelativeTime(timestampTs: event.timestampTs, localeCode: locale))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkTertiary)
                }

                Text(event.detail)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}
