import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

private enum AiAutopilotStudioTab: String, CaseIterable, Identifiable {
    case dryRun
    case timeline

    var id: String { rawValue }
}

/// 800×650 macOS Atelier sheet for configuring AI background pre-translation, smart triage,
/// daily call/token hard caps, privacy domain exclusions, zero-cost dry-run preview, and activity logs.
package struct AiAutopilotStudioSheetView: View {
    @Bindable package var store: AppStore
    package let initialStatus: AiAutopilotStatusResult
    package let initialDryRun: AiAutopilotDryRunResult
    package let onStatusUpdated: (AiAutopilotStatusResult) -> Void
    package let onDryRunUpdated: (AiAutopilotDryRunResult) -> Void
    package let onMutate: () -> Void
    package let onPolicySaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var draftConfig: AiAutopilotConfig = AiAutopilotConfig()
    @State private var domainInput: String = ""
    @State private var domainError: String? = nil
    @State private var didInitialize: Bool = false

    @State private var status: AiAutopilotStatusResult = .empty
    @State private var dryRun: AiAutopilotDryRunResult = .empty
    @State private var activeTab: AiAutopilotStudioTab = .dryRun

    @State private var hasUnsavedChanges: Bool = false
    @State private var isSaving: Bool = false
    @State private var isRefreshing: Bool = false
    @State private var isRunningNow: Bool = false
    @State private var isClearingLog: Bool = false
    @State private var statusNotice: String? = nil
    @State private var errorNotice: String? = nil

    package init(
        store: AppStore,
        initialStatus: AiAutopilotStatusResult = .empty,
        initialDryRun: AiAutopilotDryRunResult = .empty,
        onStatusUpdated: @escaping (AiAutopilotStatusResult) -> Void = { _ in },
        onDryRunUpdated: @escaping (AiAutopilotDryRunResult) -> Void = { _ in },
        onMutate: @escaping () -> Void = {},
        onPolicySaved: @escaping () -> Void = {}
    ) {
        self.store = store
        self.initialStatus = initialStatus
        self.initialDryRun = initialDryRun
        self.onStatusUpdated = onStatusUpdated
        self.onDryRunUpdated = onDryRunUpdated
        self.onMutate = onMutate
        self.onPolicySaved = onPolicySaved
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
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if isDemoActive { demoBanner }
                    if let errorNotice {
                        AiObservabilityNoticeBanner(text: errorNotice, isError: true)
                    } else if let statusNotice {
                        AiObservabilityNoticeBanner(text: statusNotice, isError: false)
                    }
                    budgetDashboardSection
                    policyConfiguratorSection
                    workspaceSection
                }
                .padding(PlumeMetrics.space4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            SettingsFooterBar { footerBarContent }
        }
        .frame(width: 800, height: 650)
        .background(palette.canvasDetail)
        .onAppear { initializeIfNeeded() }
    }

    // MARK: - Header & Banner

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "gauge.with.dots.needle.67percent")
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

            AiAutopilotStatusPill(config: draftConfig, budget: status.budget, locale: locale)

            Button(t("sheet.done")) { handleDone() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var demoBanner: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(t("sheet.demo_banner"))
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

    // MARK: - Section 1: Dual Budget Dashboard

    private var budgetDashboardSection: some View {
        let level = AiAutopilotStudioEngine.budgetHealthLevel(for: status.budget)
        let (healthColor, healthBg): (Color, Color) = switch level {
        case .healthy: (palette.accentSuccess, palette.accentSuccessSoft)
        case .caution: (palette.accentWarning, palette.accentWarningSoft)
        case .capped: (palette.accentDanger, palette.accentDangerSoft)
        }
        let lastRunLabel: String = if let ts = status.lastRunTs {
            tf("dashboard.last_run", AiAutopilotStudioEngine.formatRelativeTime(timestampTs: ts, localeCode: locale))
        } else {
            t("dashboard.never_run")
        }

        return SettingsSectionCard(
            title: t("dashboard.section_title"),
            headerAccessory: {
                HStack(spacing: 6) {
                    Text(lastRunLabel)
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkTertiary)
                    Text(AiAutopilotStudioEngine.budgetHealthLabel(for: level, localeCode: locale))
                        .plumeFont(PlumeTypography.keycap)
                        .fontWeight(.semibold)
                        .foregroundStyle(healthColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(healthBg))
                }
            }
        ) {
            HStack(spacing: PlumeMetrics.space2) {
                AiAutopilotBudgetGaugeBar(
                    title: t("card.gauge.calls"),
                    valueText: tf("dashboard.calls_value", Int64(status.budget.callsToday), Int64(status.budget.dailyCallCap)),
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
                    remainingText: tf("budget.remaining_tokens", AiAutopilotStudioEngine.formatCompactTokens(status.budget.remainingTokens)),
                    ratio: AiAutopilotStudioEngine.tokenUsageRatio(for: status.budget),
                    isCapped: status.budget.tokensToday >= status.budget.dailyTokenCap,
                    baseTint: palette.accentAi
                )
            }

            HStack(spacing: PlumeMetrics.space2) {
                dashboardKpi(title: t("card.kpi.warmed"), value: "\(status.warmedToday)", tint: palette.accentSuccess)
                dashboardKpi(title: t("card.kpi.pending"), value: "\(status.pendingCandidateCount)", tint: palette.accentAi)
                dashboardKpi(title: t("card.kpi.privacy"), value: "\(status.skippedPrivacyToday)", tint: palette.accentWarning)
            }
        }
    }

    private func dashboardKpi(title: String, value: String, tint: Color) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Text(title).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            Spacer(minLength: 4)
            Text(value).font(.system(size: 13, weight: .semibold, design: .monospaced)).foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Section 2: Policy & Budget Caps

    private var policyConfiguratorSection: some View {
        SettingsSectionCard(title: t("policy.section_title")) {
            SettingsToggleRow(
                label: t("policy.enable"),
                isOn: Binding(
                    get: { draftConfig.enabled },
                    set: { newVal in
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { draftConfig.enabled = newVal }
                        markDraftDirty()
                    }
                )
            )
            SettingsRowDivider()
            SettingsToggleRow(
                label: t("policy.pretranslate"),
                isOn: Binding(get: { draftConfig.pretranslateForeign }, set: { draftConfig.pretranslateForeign = $0; markDraftDirty() })
            )
            SettingsRowDivider()
            SettingsToggleRow(
                label: t("policy.auto_classify"),
                isOn: Binding(get: { draftConfig.autoClassifyInbox }, set: { draftConfig.autoClassifyInbox = $0; markDraftDirty() })
            )
            SettingsRowDivider()
            SettingsToggleRow(
                label: t("policy.vip_primary_only"),
                isOn: Binding(get: { draftConfig.vipAndPrimaryOnly }, set: { draftConfig.vipAndPrimaryOnly = $0; markDraftDirty() })
            )
            SettingsRowDivider()

            policyMetricRow(title: t("policy.daily_call_cap"), hint: t("policy.daily_call_cap_hint")) {
                ForEach(AiAutopilotStudioEngine.dailyCallCapPresets, id: \.self) { cap in
                    presetChip(label: "\(cap)", selected: draftConfig.effectiveDailyCallCap == cap) {
                        draftConfig.dailyCallCap = cap
                        markDraftDirty()
                    }
                }
                Text(tf("policy.daily_call_value", Int64(draftConfig.effectiveDailyCallCap)))
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.accentPrimary)
                    .frame(minWidth: 64, alignment: .trailing)
                Stepper("", value: Binding(
                    get: { Int(draftConfig.effectiveDailyCallCap) },
                    set: { draftConfig.dailyCallCap = UInt32(max(1, min($0, 500))); markDraftDirty() }
                ), in: 1...500, step: 5)
                .labelsHidden()
                .controlSize(.small)
            }
            SettingsRowDivider()

            policyMetricRow(title: t("policy.daily_token_cap"), hint: t("policy.daily_token_cap_hint")) {
                ForEach(AiAutopilotStudioEngine.dailyTokenCapPresets, id: \.self) { cap in
                    presetChip(
                        label: AiAutopilotStudioEngine.formatCompactTokens(cap),
                        selected: draftConfig.effectiveDailyTokenCap == cap
                    ) {
                        draftConfig.dailyTokenCap = cap
                        markDraftDirty()
                    }
                }
                Text(tf("policy.daily_token_value", AiAutopilotStudioEngine.formatCompactTokens(draftConfig.effectiveDailyTokenCap)))
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.accentAi)
                    .frame(minWidth: 68, alignment: .trailing)
                Stepper("", value: Binding(
                    get: { Int(draftConfig.effectiveDailyTokenCap) },
                    set: { draftConfig.dailyTokenCap = UInt64(max(5_000, min($0, 5_000_000))); markDraftDirty() }
                ), in: 5_000...5_000_000, step: 10_000)
                .labelsHidden()
                .controlSize(.small)
            }
            SettingsRowDivider()

            policyMetricRow(title: t("policy.max_per_tick"), hint: t("policy.max_per_tick_hint")) {
                Text(tf("policy.max_per_tick_value", Int64(draftConfig.effectiveMaxPerTick)))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .frame(minWidth: 68, alignment: .trailing)
                Stepper("", value: Binding(
                    get: { Int(draftConfig.effectiveMaxPerTick) },
                    set: { draftConfig.maxPerTick = UInt8(max(1, min($0, 10))); markDraftDirty() }
                ), in: 1...10)
                .labelsHidden()
                .controlSize(.small)
            }
            SettingsRowDivider()

            excludedDomainsEditor
        }
    }

    private func policyMetricRow<Controls: View>(
        title: String,
        hint: String,
        @ViewBuilder controls: () -> Controls
    ) -> some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                Text(hint).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
            }
            Spacer(minLength: PlumeMetrics.space2)
            HStack(spacing: 6) { controls() }
        }
    }

    private var excludedDomainsEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(t("policy.excluded_domains")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                Text(t("policy.excluded_domains_hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
            }

            HStack(spacing: 8) {
                SettingsInputField(placeholder: t("policy.excluded_placeholder"), text: $domainInput)
                    .onSubmit { addExcludedDomain() }
                Button(t("policy.excluded_add")) { addExcludedDomain() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                    .disabled(domainInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if let domainError {
                Text(domainError).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger)
            }

            if draftConfig.excludedSenderDomains.isEmpty {
                Text(t("policy.excluded_empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 148), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(draftConfig.excludedSenderDomains, id: \.self) { domain in
                        domainChip(domain)
                    }
                }
            }
        }
    }

    private func domainChip(_ domain: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 5) {
            Image(systemName: "lock.shield.fill").font(.system(size: 10)).foregroundStyle(palette.accentWarning)
            Text(domain)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 2)
            Button {
                AiAutopilotStudioEngine.removeExcludedDomain(domain, from: &draftConfig)
                markDraftDirty()
            } label: {
                Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(palette.inkTertiary)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4.5)
        .background(shape.fill(palette.accentWarningSoft.opacity(0.45)))
        .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.32), lineWidth: 1))
    }

    private func presetChip(label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button(action: action) {
            Text(label)
                .plumeFont(PlumeTypography.keycap)
                .fontWeight(selected ? .semibold : .medium)
                .foregroundStyle(selected ? palette.inkOnAccent : palette.inkPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(shape.fill(selected ? palette.accentPrimary : palette.surfaceSubtle))
                .overlay(shape.strokeBorder(selected ? palette.accentPrimary : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    // MARK: - Section 3: Dry-Run Preview & Activity Timeline

    private var workspaceSection: some View {
        SettingsSectionCard(
            title: activeTab == .dryRun
                ? tf("tab.dry_run", Int64(dryRun.candidates.count))
                : tf("tab.timeline", Int64(status.recentRuns.count)),
            headerAccessory: {
                HStack(spacing: 6) {
                    Button { Task { await runCycleNow() } } label: {
                        HStack(spacing: 5) {
                            if isRunningNow {
                                ProgressView().controlSize(.small)
                                Text(t("workspace.action.running"))
                            } else {
                                Image(systemName: "play.fill").font(.system(size: 10, weight: .semibold))
                                Text(t("workspace.action.run_now"))
                            }
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .focusEffectDisabled()
                    .disabled(isRunningNow || status.budget.budgetExhausted)

                    if activeTab == .dryRun {
                        Button(t("workspace.action.refresh_dry_run")) { Task { await refreshAll() } }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .focusEffectDisabled()
                            .disabled(isRefreshing)
                    } else {
                        Button(isClearingLog ? t("workspace.action.clearing") : t("workspace.action.clear_log")) {
                            Task { await clearLog() }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .focusEffectDisabled()
                        .disabled(isClearingLog || status.recentRuns.isEmpty)
                    }
                }
            }
        ) {
            Picker("", selection: $activeTab) {
                Text(tf("tab.dry_run", Int64(dryRun.candidates.count))).tag(AiAutopilotStudioTab.dryRun)
                Text(tf("tab.timeline", Int64(status.recentRuns.count))).tag(AiAutopilotStudioTab.timeline)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if activeTab == .dryRun {
                Text(
                    tf(
                        "workspace.dry_run_summary",
                        Int64(dryRun.eligibleCount),
                        AiAutopilotStudioEngine.formatCompactTokens(dryRun.estimatedTotalTokens)
                    )
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)

                if dryRun.candidates.isEmpty {
                    Text(t("workspace.dry_run_empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                } else {
                    VStack(spacing: 6) {
                        ForEach(dryRun.candidates) { item in
                            AiAutopilotCandidateRow(candidate: item, locale: locale)
                        }
                    }
                }
            } else if status.recentRuns.isEmpty {
                Text(t("workspace.timeline_empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 6) {
                    ForEach(status.recentRuns) { entry in
                        AiAutopilotRunEntryRow(entry: entry, locale: locale)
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
            Text(t("footer.action.saving")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
        } else if hasUnsavedChanges {
            Circle().fill(palette.accentWarning).frame(width: 7, height: 7)
            Text(t("footer.status.unsaved")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentWarning)
        } else {
            Image(systemName: "checkmark.shield").font(.system(size: 11.5)).foregroundStyle(palette.inkTertiary)
            Text(t("footer.status.ready")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).lineLimit(1)
        }

        Spacer(minLength: PlumeMetrics.space2)

        Button(t("sheet.done")) { handleDone() }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary))

        Button(isSaving ? t("footer.action.saving") : t("footer.action.save")) {
            Task { await savePolicy() }
        }
        .buttonStyle(SettingsActionButtonStyle(variant: hasUnsavedChanges ? .primary : .secondary))
        .disabled(isSaving || !hasUnsavedChanges)
    }

    // MARK: - Actions

    private func initializeIfNeeded() {
        guard !didInitialize else { return }
        didInitialize = true
        draftConfig = store.settings.ai.autopilot
        status = initialStatus
        dryRun = initialDryRun
        Task { await refreshAll() }
    }

    private func markDraftDirty() {
        hasUnsavedChanges = true
        statusNotice = nil
        errorNotice = nil
    }

    private func handleDone() {
        if hasUnsavedChanges {
            store.settings.ai.autopilot = draftConfig
            onMutate()
        }
        dismiss()
    }

    private func addExcludedDomain() {
        domainError = nil
        if AiAutopilotStudioEngine.addExcludedDomain(domainInput, to: &draftConfig) {
            domainInput = ""
            markDraftDirty()
        } else if AiAutopilotStudioEngine.normalizeExcludedDomain(domainInput) == nil {
            domainError = t("policy.excluded_invalid")
        } else {
            domainInput = ""
        }
    }

    private func refreshAll() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let client = store.client
            async let st = client.aiAutopilotStatus()
            async let dr = client.aiAutopilotDryRun()
            let nextStatus = try await st
            let nextDryRun = try await dr
            status = nextStatus
            dryRun = nextDryRun
            onStatusUpdated(nextStatus)
            onDryRunUpdated(nextDryRun)
        } catch {
            if isDemoActive {
                var demoAi = store.settings.ai
                demoAi.autopilot = draftConfig
                let nextStatus = AiAutopilotStudioEngine.demoFixtureStatus(for: demoAi)
                let nextDryRun = AiAutopilotStudioEngine.demoFixtureDryRun(for: demoAi)
                status = nextStatus
                dryRun = nextDryRun
                onStatusUpdated(nextStatus)
                onDryRunUpdated(nextDryRun)
            }
        }
    }

    private func runCycleNow() async {
        guard !isRunningNow else { return }
        isRunningNow = true
        errorNotice = nil
        statusNotice = nil
        defer { isRunningNow = false }
        do {
            let res = try await store.client.aiAutopilotRunNow(maxItems: draftConfig.effectiveMaxPerTick)
            status = res.status
            onStatusUpdated(res.status)
            if let freshDryRun = try? await store.client.aiAutopilotDryRun() {
                dryRun = freshDryRun
                onDryRunUpdated(freshDryRun)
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
                var demoAi = store.settings.ai
                demoAi.autopilot = draftConfig
                let seedStatus = status.recentRuns.isEmpty ? AiAutopilotStudioEngine.demoFixtureStatus(for: demoAi) : status
                let seedDry = dryRun.candidates.isEmpty ? AiAutopilotStudioEngine.demoFixtureDryRun(for: demoAi) : dryRun
                let (res, nextDry) = AiAutopilotStudioEngine.simulateDemoRunNow(
                    currentStatus: seedStatus,
                    currentDryRun: seedDry,
                    maxItems: draftConfig.effectiveMaxPerTick
                )
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    status = res.status
                    dryRun = nextDry
                }
                onStatusUpdated(res.status)
                onDryRunUpdated(nextDry)
                statusNotice = res.processedCount > 0
                    ? tf("card.run_notice", Int64(res.warmedCount), Int64(res.classifiedCount))
                    : t("card.run_idle")
            } else {
                errorNotice = error.localizedDescription
            }
        }
    }

    private func clearLog() async {
        guard !isClearingLog else { return }
        isClearingLog = true
        errorNotice = nil
        defer { isClearingLog = false }
        do {
            let res = try await store.client.aiAutopilotResetLog()
            status = res.status
            onStatusUpdated(res.status)
            statusNotice = tf("workspace.log_cleared", Int64(res.clearedCount))
        } catch {
            if isDemoActive {
                let cleared = status.recentRuns.count
                status.recentRuns = []
                onStatusUpdated(status)
                statusNotice = tf("workspace.log_cleared", Int64(cleared))
            } else {
                errorNotice = error.localizedDescription
            }
        }
    }

    private func savePolicy() async {
        guard !isSaving else { return }
        isSaving = true
        errorNotice = nil
        statusNotice = nil
        defer { isSaving = false }

        var nextSettings = store.settings
        nextSettings.ai.autopilot = draftConfig

        do {
            let updated = try await store.client.updateSettings(nextSettings)
            store.settings = updated
            draftConfig = updated.ai.autopilot
            hasUnsavedChanges = false
            statusNotice = t("footer.status.saved")
            onPolicySaved()
            await refreshAll()
        } catch {
            errorNotice = tf("footer.save_failed", error.localizedDescription)
        }
    }
}
