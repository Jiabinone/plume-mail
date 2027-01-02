import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Compact `Settings -> AI` card surfacing background AI autopilot state, daily call/token
/// budget gauges, warmed count, and launching `AiAutopilotStudioSheetView`.
package struct AiAutopilotSettingsCardView: View {
    @Bindable package var store: AppStore
    package let onMutate: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var status: AiAutopilotStatusResult = .empty
    @State private var dryRun: AiAutopilotDryRunResult = .empty
    @State private var isLoading: Bool = false
    @State private var isRunningNow: Bool = false
    @State private var showStudioSheet: Bool = false
    @State private var statusNotice: String? = nil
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
        AiAutopilotStudioL10n.string(key, localeCode: locale)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: locale), arguments: args)
    }

    package var body: some View {
        SettingsSectionCard(
            title: t("card.title"),
            footer: t("card.footer"),
            headerAccessory: {
                headerBadges
            }
        ) {
            HStack(spacing: PlumeMetrics.space2) {
                AiAutopilotBudgetGaugeBar(
                    title: t("card.gauge.calls"),
                    valueText: tf(
                        "dashboard.calls_value",
                        Int64(status.budget.callsToday),
                        Int64(status.budget.dailyCallCap)
                    ),
                    remainingText: tf("budget.remaining_calls", Int64(status.budget.remainingCalls)),
                    ratio: AiAutopilotStudioEngine.callUsageRatio(for: status.budget),
                    isCapped: status.budget.callsToday >= status.budget.dailyCallCap,
                    baseTint: palette.accentPrimary
                )

                AiAutopilotBudgetGaugeBar(
                    title: t("card.gauge.tokens"),
                    valueText: tf(
                        "dashboard.tokens_value",
                        AiAutopilotStudioEngine.formatCompactTokens(status.budget.tokensToday),
                        AiAutopilotStudioEngine.formatCompactTokens(status.budget.dailyTokenCap)
                    ),
                    remainingText: tf(
                        "budget.remaining_tokens",
                        AiAutopilotStudioEngine.formatCompactTokens(status.budget.remainingTokens)
                    ),
                    ratio: AiAutopilotStudioEngine.tokenUsageRatio(for: status.budget),
                    isCapped: status.budget.tokensToday >= status.budget.dailyTokenCap,
                    baseTint: palette.accentAi
                )
            }

            kpiStrip

            if let actionError {
                AiObservabilityNoticeBanner(text: actionError, isError: true)
            } else if let statusNotice {
                AiObservabilityNoticeBanner(text: statusNotice, isError: false)
            }

            SettingsRowDivider()

            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    showStudioSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "gauge.with.dots.needle.67percent")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(t("card.action.open_studio"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                Button {
                    Task { await runCycleNow() }
                } label: {
                    HStack(spacing: 5) {
                        if isRunningNow {
                            ProgressView()
                                .controlSize(.small)
                            Text(t("card.action.running"))
                        } else {
                            Image(systemName: "play.circle")
                                .font(.system(size: 11, weight: .semibold))
                            Text(t("card.action.run_now"))
                        }
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .disabled(isRunningNow || status.budget.budgetExhausted)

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
            AiAutopilotStudioSheetView(
                store: store,
                initialStatus: status,
                initialDryRun: dryRun,
                onStatusUpdated: { updated in
                    status = updated
                },
                onDryRunUpdated: { updated in
                    dryRun = updated
                },
                onMutate: onMutate,
                onPolicySaved: {
                    Task { await loadStatus() }
                }
            )
        }
    }

    private var headerBadges: some View {
        HStack(spacing: 6) {
            if status.isDemo || isDemoActive {
                Text(t("card.badge.demo"))
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.accentWarning)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.accentWarningSoft))
            }

            AiAutopilotStatusPill(
                config: store.settings.ai.autopilot,
                budget: status.budget,
                locale: locale
            )
        }
    }

    private var kpiStrip: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            compactKpi(
                title: t("card.kpi.warmed"),
                value: "\(status.warmedToday)",
                tint: palette.accentSuccess,
                shape: shape
            )
            compactKpi(
                title: t("card.kpi.pending"),
                value: "\(status.pendingCandidateCount)",
                tint: status.pendingCandidateCount > 0 ? palette.accentAi : palette.inkSecondary,
                shape: shape
            )
            compactKpi(
                title: t("card.kpi.privacy"),
                value: "\(status.skippedPrivacyToday)",
                tint: palette.accentWarning,
                shape: shape
            )
        }
    }

    private func compactKpi(
        title: String,
        value: String,
        tint: Color,
        shape: RoundedRectangle
    ) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func loadStatus() async {
        guard !isLoading else { return }
        isLoading = true
        actionError = nil
        defer { isLoading = false }
        do {
            let client = store.client
            async let st = client.aiAutopilotStatus()
            async let dr = client.aiAutopilotDryRun()
            status = try await st
            dryRun = try await dr
        } catch {
            if isDemoActive {
                status = AiAutopilotStudioEngine.demoFixtureStatus(for: store.settings.ai)
                dryRun = AiAutopilotStudioEngine.demoFixtureDryRun(for: store.settings.ai)
            } else {
                actionError = error.localizedDescription
            }
        }
    }

    private func runCycleNow() async {
        guard !isRunningNow else { return }
        isRunningNow = true
        actionError = nil
        statusNotice = nil
        defer { isRunningNow = false }
        do {
            let res = try await store.client.aiAutopilotRunNow(
                maxItems: store.settings.ai.autopilot.effectiveMaxPerTick
            )
            status = res.status
            if let freshDryRun = try? await store.client.aiAutopilotDryRun() {
                dryRun = freshDryRun
            }
            if res.budgetCapped && res.processedCount == 0 {
                statusNotice = t("card.run_capped")
            } else if res.processedCount == 0 {
                statusNotice = t("card.run_idle")
            } else {
                statusNotice = tf("card.run_notice", Int64(res.warmedCount), Int64(res.classifiedCount))
            }
        } catch {
            if isDemoActive {
                let seedStatus = status.recentRuns.isEmpty
                    ? AiAutopilotStudioEngine.demoFixtureStatus(for: store.settings.ai)
                    : status
                let seedDry = dryRun.candidates.isEmpty
                    ? AiAutopilotStudioEngine.demoFixtureDryRun(for: store.settings.ai)
                    : dryRun
                let (res, nextDry) = AiAutopilotStudioEngine.simulateDemoRunNow(
                    currentStatus: seedStatus,
                    currentDryRun: seedDry,
                    maxItems: store.settings.ai.autopilot.effectiveMaxPerTick
                )
                status = res.status
                dryRun = nextDry
                statusNotice = res.processedCount > 0
                    ? tf("card.run_notice", Int64(res.warmedCount), Int64(res.classifiedCount))
                    : t("card.run_idle")
            } else {
                actionError = error.localizedDescription
            }
        }
    }
}

struct AiAutopilotStatusPill: View {
    let config: AiAutopilotConfig
    let budget: AiAutopilotBudgetSnapshot
    let locale: String

    @Environment(\.plumePalette) private var palette

    private var colors: (Color, Color) {
        if budget.budgetExhausted {
            return (palette.accentDanger, palette.accentDangerSoft)
        }
        if config.enabled {
            return (palette.accentSuccess, palette.accentSuccessSoft)
        }
        return (palette.inkSecondary, palette.surfaceSubtle)
    }

    var body: some View {
        let (tint, bg) = colors
        HStack(spacing: 4) {
            Circle()
                .fill(tint)
                .frame(width: 6, height: 6)
            Text(
                AiAutopilotStudioEngine.statusPillLabel(
                    config: config,
                    budget: budget,
                    localeCode: locale
                )
            )
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(bg))
    }
}

struct AiAutopilotBudgetGaugeBar: View {
    let title: String
    let valueText: String
    let remainingText: String
    let ratio: Double
    let isCapped: Bool
    let baseTint: Color

    @Environment(\.plumePalette) private var palette

    private var barTint: Color {
        if isCapped || ratio >= 1.0 {
            return palette.accentDanger
        }
        if ratio >= 0.75 {
            return palette.accentWarning
        }
        return baseTint
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let clamped = min(1.0, max(0.0, ratio))

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(title)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(AiAutopilotStudioEngine.formatPercent(clamped))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(barTint)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.borderSubtle.opacity(0.7))
                    Capsule()
                        .fill(barTint)
                        .frame(width: max(clamped > 0 ? 6 : 0, geo.size.width * clamped))
                }
            }
            .frame(height: 6)

            HStack(spacing: 6) {
                Text(valueText)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(remainingText)
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}

struct AiAutopilotCandidateRow: View {
    let candidate: AiAutopilotCandidateItem
    let locale: String

    @Environment(\.plumePalette) private var palette

    private var badgeColors: (Color, Color) {
        switch candidate.status {
        case .eligibleTranslate:
            return (palette.accentAi, palette.accentAiSoft)
        case .eligibleClassify:
            return (palette.accentPrimary, palette.surfaceCard)
        case .skippedCached:
            return (palette.accentSuccess, palette.accentSuccessSoft)
        case .skippedSameLanguage:
            return (palette.inkSecondary, palette.surfaceCard)
        case .skippedExcludedDomain:
            return (palette.accentWarning, palette.accentWarningSoft)
        case .skippedBudgetCap:
            return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let (tint, bg) = badgeColors

        return HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Text(AiAutopilotStudioEngine.candidateStatusLabel(candidate.status, localeCode: locale))
                .plumeFont(PlumeTypography.keycap)
                .fontWeight(.semibold)
                .foregroundStyle(tint)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(bg))
                .fixedSize()

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 6) {
                    Text(candidate.subject)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if candidate.estimatedTokens > 0 {
                        Text(
                            String(
                                format: AiAutopilotStudioL10n.string("workspace.est_tokens", localeCode: locale),
                                locale: Locale(identifier: locale),
                                AiAutopilotStudioEngine.formatCompactTokens(candidate.estimatedTokens)
                            )
                        )
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.accentAi)
                    }
                }

                HStack(spacing: 6) {
                    Text(candidate.senderDomain)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                    Text("·")
                        .foregroundStyle(palette.inkTertiary)
                    Text("\(candidate.detectedLanguage.uppercased()) → \(candidate.targetLanguage)")
                        .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                        .foregroundStyle(palette.inkTertiary)
                    Spacer(minLength: 4)
                    Text(candidate.reason)
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}

struct AiAutopilotRunEntryRow: View {
    let entry: AiAutopilotRunEntry
    let locale: String

    @Environment(\.plumePalette) private var palette

    private var badgeColors: (Color, Color) {
        switch entry.outcome {
        case "warmed":
            return (palette.accentSuccess, palette.accentSuccessSoft)
        case "classified":
            return (palette.accentAi, palette.accentAiSoft)
        case "budget_capped", "error":
            return (palette.accentDanger, palette.accentDangerSoft)
        default:
            return (palette.accentWarning, palette.accentWarningSoft)
        }
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let (tint, bg) = badgeColors

        return HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Text(AiAutopilotStudioEngine.runOutcomeLabel(entry.outcome, localeCode: locale))
                .plumeFont(PlumeTypography.keycap)
                .fontWeight(.semibold)
                .foregroundStyle(tint)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(bg))
                .fixedSize()

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 6) {
                    Text(entry.subject)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(AiAutopilotStudioEngine.formatRelativeTime(timestampTs: entry.timestampTs, localeCode: locale))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkTertiary)
                }

                HStack(spacing: 6) {
                    Text(AiAutopilotStudioEngine.runActionLabel(entry.action, localeCode: locale))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkSecondary)
                    Text("·")
                        .foregroundStyle(palette.inkTertiary)
                    Text(entry.senderDomain)
                        .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                    if entry.tokensUsed > 0 {
                        Text("· \(AiAutopilotStudioEngine.formatCompactTokens(entry.tokensUsed)) tok")
                            .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    if entry.latencyMs > 0 {
                        Text("· \(entry.latencyMs) ms")
                            .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    Spacer(minLength: 0)
                }

                Text(entry.reason)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}
