#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Full 3-tab Focus Mode AI Policy Studio (`880×600`):
/// 1) Bilingual Policy Architect, 2) Cross-Language Breakthrough Simulator, 3) Bilingual Status Composer.
package struct FocusPolicyAiStudioSheetView: View {
    @Bindable package var controller: FocusModeController
    @Bindable package var store: AppStore
    package let localeCode: String
    package let initialTab: FocusPolicyAiStudioTab
    @Binding package var activeBlueprint: FocusAiPolicyBlueprint?
    @Binding package var undoSnapshot: FocusConfigSnapshot?
    package let onApplyBlueprint: (FocusAiPolicyBlueprint, String) -> Void
    package let onRevertBlueprint: () -> Void
    package let onOpenMessage: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum SimFilter: String, CaseIterable, Identifiable {
        case all, edgeCase, breakThrough, held
        var id: String { rawValue }
    }

    @State private var selectedTab: FocusPolicyAiStudioTab
    @State private var selectedPersona: FocusAiPersonaPreset = .crossBorderDealSprint
    @State private var goalText: String = ""
    @State private var isCompilingPolicy: Bool = false

    @State private var simTargetLanguage: TranslationTargetLanguage
    @State private var simFilter: SimFilter = .all
    @State private var simReport: FocusBreakthroughSimulationReport? = nil
    @State private var isRunningSimulation: Bool = false
    @State private var promotedVipAddresses: Set<String> = []

    @State private var statusTargetLanguage: TranslationTargetLanguage
    @State private var statusPreset: FocusSessionPreset = .minutes50
    @State private var returnWindowLabel: String = ""
    @State private var statusCustomNote: String = ""
    @State private var statusNotice: FocusBilingualStatusNotice? = nil
    @State private var isGeneratingStatus: Bool = false
    @State private var inlineToast: String? = nil
    @State private var activeTask: Task<Void, Never>? = nil

    package init(
        controller: FocusModeController, store: AppStore, localeCode: String, initialTab: FocusPolicyAiStudioTab,
        activeBlueprint: Binding<FocusAiPolicyBlueprint?>, undoSnapshot: Binding<FocusConfigSnapshot?>,
        onApplyBlueprint: @escaping (FocusAiPolicyBlueprint, String) -> Void,
        onRevertBlueprint: @escaping () -> Void, onOpenMessage: @escaping (String) -> Void
    ) {
        self.controller = controller; self.store = store; self.localeCode = localeCode; self.initialTab = initialTab
        self._activeBlueprint = activeBlueprint; self._undoSnapshot = undoSnapshot
        self.onApplyBlueprint = onApplyBlueprint; self.onRevertBlueprint = onRevertBlueprint; self.onOpenMessage = onOpenMessage
        self._selectedTab = State(initialValue: initialTab)
        let uiLang = TranslationTargetLanguage.from(code: localeCode)
        self._simTargetLanguage = State(initialValue: uiLang)
        self._statusTargetLanguage = State(initialValue: uiLang == .zhHans ? .en : .ja)
    }

    private var isDemoMode: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private func t(_ key: String) -> String { FocusPolicyAiL10n.string(key, localeCode: localeCode) }
    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: FocusPolicyAiL10n.resolvedLocaleCode(from: localeCode)), arguments: args)
    }

    private var vipEmailSet: Set<String> {
        var result = promotedVipAddresses
        for (addr, pref) in store.senderPreferencesByAddress where pref.isVip == true { result.insert(SenderPreference.normalizedAddress(addr)) }
        for msg in store.messages where msg.isVip { result.insert(SenderPreference.normalizedAddress(msg.from.address)) }
        return result
    }

    private var effectiveBlueprint: FocusAiPolicyBlueprint {
        if let activeBlueprint { return activeBlueprint }
        if isDemoMode { return FocusPolicyAiEngine.demoPolicyBlueprint(for: selectedPersona, localeCode: localeCode) }
        return FocusPolicyAiEngine.localHeuristicPolicyBlueprint(
            goal: goalText.isEmpty ? selectedPersona.sampleGoalPrompt(localeCode: localeCode) : goalText,
            currentConfig: controller.config, localeCode: localeCode, persona: goalText.isEmpty ? selectedPersona : nil
        )
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().opacity(0.6)
            tabBar
            Divider().opacity(0.6)
            if !isAiEnabled && !isDemoMode { aiDisabledBanner }
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    switch selectedTab {
                    case .architect: architectTabContent
                    case .simulator: simulatorTabContent
                    case .statusComposer: statusComposerTabContent
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider().opacity(0.6)
            footerBar
        }
        .frame(width: 880, height: 600)
        .background(palette.canvasDetail)
        .onAppear { bootstrapStudioState() }
        .onDisappear { activeTask?.cancel() }
    }

    // MARK: - Chrome

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentAiSoft).frame(width: 36, height: 36)
                Image(systemName: "sparkles").font(.system(size: 16, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(t("focus_policy_ai.studio.title")).plumeFont(PlumeTypography.windowTitle).foregroundStyle(palette.inkPrimary)
                    let src: FocusPolicyAiSource = isDemoMode ? .demo : (isAiEnabled ? .ai : .localHeuristic)
                    badgePill(src.localizedBadgeTitle(localeCode: localeCode), fg: palette.accentAi, bg: palette.accentAiSoft)
                }
                Text(t("focus_policy_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space3)
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkSecondary)
                    .frame(width: 26, height: 26).background(Circle().fill(palette.surfaceSubtle))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(FocusPolicyAiStudioTab.allCases) { tab in
                let selected = selectedTab == tab
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedTab = tab }
                    if tab == .simulator && simReport == nil { runBreakthroughSimulation(useLiveAi: false) }
                    if tab == .statusComposer && statusNotice == nil { generateStatusNotice(useLiveAi: false) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.systemImage).font(.system(size: 11.5, weight: .semibold))
                        Text(tab.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.callout).fontWeight(selected ? .semibold : .medium)
                        if tab == .simulator, let risks = simReport?.edgeCaseRiskCount, risks > 0 {
                            Text("\(risks)").font(.system(size: 10, weight: .bold)).monospacedDigit()
                                .foregroundStyle(palette.inkOnAccent).padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Capsule().fill(palette.accentWarning))
                        }
                    }
                    .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(selected ? palette.accentAiSoft : Color.clear))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(selected ? palette.accentAi.opacity(0.40) : Color.clear, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard.opacity(0.75))
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "info.circle.fill").font(.system(size: 12)).foregroundStyle(palette.accentWarning)
            Text(t("focus_policy_ai.studio.ai_off_banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
            Spacer()
            Button(t("focus_policy_ai.studio.open_ai_settings")) {
                store.selectedSettingsTab = .ai
                openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8)
        .background(palette.accentWarningSoft)
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            let active = controller.isActive()
            HStack(spacing: 6) {
                Circle().fill(active ? palette.accentPrimary : palette.inkTertiary).frame(width: 7, height: 7)
                Text(controller.remainingSummary(localeCode: localeCode) ?? t(active ? "focus_policy_ai.studio.focus_active" : "focus_policy_ai.studio.focus_idle"))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }
            if let inlineToast {
                Text(inlineToast).plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.accentSuccess)
                    .padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(palette.accentSuccessSoft))
            }
            Spacer()
            Button(t("focus_policy_ai.studio.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    // MARK: - Tab 1: Policy Architect

    private var architectTabContent: some View {
        let blueprint = effectiveBlueprint
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            if undoSnapshot != nil {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(palette.accentSuccess)
                    Text(t("focus_policy_ai.architect.undo_banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Button(t("focus_policy_ai.architect.revert_btn")) {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            onRevertBlueprint()
                            flashToast(t("focus_policy_ai.architect.toast_reverted"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
                .padding(PlumeMetrics.space3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentSuccessSoft))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.accentSuccess.opacity(0.35), lineWidth: 1))
            }

            cardBox {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    Text(t("focus_policy_ai.architect.goal_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    HStack(spacing: PlumeMetrics.space2) {
                        ForEach(FocusAiPersonaPreset.allCases) { persona in
                            let selected = selectedPersona == persona
                            Button {
                                selectedPersona = persona
                                goalText = persona.sampleGoalPrompt(localeCode: localeCode)
                                compilePolicy(personaHint: persona)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: persona.systemImage).font(.system(size: 10.5, weight: .semibold))
                                    Text(persona.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption).fontWeight(selected ? .semibold : .medium).lineLimit(1)
                                }
                                .foregroundStyle(selected ? palette.accentAi : palette.inkPrimary)
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(selected ? palette.accentAiSoft : palette.surfaceSubtle))
                                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(selected ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 0.9))
                            }
                            .buttonStyle(PlumePressButtonStyle())
                            .focusEffectDisabled()
                        }
                    }

                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $goalText)
                            .font(.system(size: 12.5)).foregroundStyle(palette.inkPrimary)
                            .scrollContentBackground(.hidden).frame(minHeight: 60, maxHeight: 80).padding(6)
                        if goalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(t("focus_policy_ai.architect.goal_placeholder"))
                                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                                .padding(.horizontal, 11).padding(.vertical, 10).allowsHitTesting(false)
                        }
                    }
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                    HStack {
                        Text(blueprint.summaryBilingual).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
                        Spacer(minLength: PlumeMetrics.space3)
                        Button { compilePolicy(personaHint: nil) } label: {
                            HStack(spacing: 6) {
                                if isCompilingPolicy { ProgressView().controlSize(.mini) }
                                else { Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)) }
                                Text(t(isCompilingPolicy ? "focus_policy_ai.architect.compiling" : "focus_policy_ai.architect.compile_cta"))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                        .disabled(isCompilingPolicy)
                    }
                }
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                diffPreviewCard(blueprint).frame(maxWidth: .infinity)
                semanticRulesCard(blueprint).frame(maxWidth: .infinity)
            }

            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onApplyBlueprint(blueprint, selectedPersona.localizedTitle(localeCode: localeCode))
                        flashToast(t("focus_policy_ai.architect.toast_applied"))
                    }
                } label: {
                    HStack(spacing: 6) { Image(systemName: "checkmark.circle.fill"); Text(t("focus_policy_ai.architect.apply_btn")) }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary))

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onApplyBlueprint(blueprint, selectedPersona.localizedTitle(localeCode: localeCode))
                        controller.startSession(blueprint.recommendedPreset)
                        flashToast(t("focus_policy_ai.architect.toast_applied"))
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "timer")
                        Text(tf("focus_policy_ai.architect.apply_and_start", blueprint.recommendedPreset.localizedTitle(localeCode: localeCode)))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                Spacer()
            }
        }
    }

    private func diffPreviewCard(_ blueprint: FocusAiPolicyBlueprint) -> some View {
        let cur = controller.config
        let curWin = cur.quietHoursEnabled ? "\(FocusModeConfig.formatMinute(cur.quietStartMinute))–\(FocusModeConfig.formatMinute(cur.quietEndMinute))" : t("focus_policy_ai.architect.state_off")
        let nextWin = blueprint.quietHoursEnabled ? "\(FocusModeConfig.formatMinute(blueprint.quietStartMinute))–\(FocusModeConfig.formatMinute(blueprint.quietEndMinute))" : t("focus_policy_ai.architect.state_off")
        return cardBox {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(t("focus_policy_ai.architect.diff_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Spacer()
                    badgePill(blueprint.source.localizedBadgeTitle(localeCode: localeCode), fg: palette.accentAi, bg: palette.accentAiSoft)
                }
                diffRow(t("focus_policy_ai.architect.row.quiet_hours"), current: curWin, proposed: nextWin)
                diffRow(t("focus_policy_ai.architect.row.weekends"), current: onOff(cur.quietWeekendsAllDay), proposed: onOff(blueprint.quietWeekendsAllDay))
                diffRow(t("focus_policy_ai.architect.row.vip"), current: onOff(cur.allowVipBreakthrough), proposed: onOff(blueprint.allowVipBreakthrough))
                diffRow(t("focus_policy_ai.architect.row.otp"), current: onOff(cur.allowOtpBreakthrough), proposed: onOff(blueprint.allowOtpBreakthrough))
                diffRow(t("focus_policy_ai.architect.row.badges"), current: onOff(cur.hideUnreadBadgesInFocus), proposed: onOff(blueprint.hideUnreadBadgesInFocus))
                diffRow(t("focus_policy_ai.architect.row.preset"), current: controller.activeSession?.preset.localizedTitle(localeCode: localeCode) ?? "—", proposed: blueprint.recommendedPreset.localizedTitle(localeCode: localeCode))
            }
        }
    }

    private func diffRow(_ label: String, current: String, proposed: String) -> some View {
        let changed = current != proposed
        return HStack(spacing: 6) {
            Text(label).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(1)
            Spacer(minLength: 4)
            Text(current).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            Image(systemName: "arrow.right").font(.system(size: 9)).foregroundStyle(changed ? palette.accentAi : palette.inkTertiary)
            Text(proposed).plumeFont(PlumeTypography.timestamp).fontWeight(changed ? .semibold : .regular)
                .foregroundStyle(changed ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(changed ? palette.accentAiSoft : palette.surfaceSubtle))
        }
    }

    private func semanticRulesCard(_ blueprint: FocusAiPolicyBlueprint) -> some View {
        cardBox {
            VStack(alignment: .leading, spacing: 8) {
                Text(t("focus_policy_ai.architect.semantic_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                ForEach(blueprint.semanticRules) { rule in
                    let isBreak = rule.kind == .breakthrough
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            badgePill(t(isBreak ? "focus_policy_ai.architect.rule.breakthrough" : "focus_policy_ai.architect.rule.suppress"),
                                      fg: isBreak ? palette.accentWarning : palette.inkSecondary,
                                      bg: isBreak ? palette.accentWarningSoft : palette.surfaceSubtle)
                            Text(rule.localizedTopicTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                        }
                        if !rule.rationale.isEmpty {
                            Text(rule.rationale).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                        }
                        if !rule.matchedKeywords.isEmpty {
                            HStack(spacing: 4) {
                                ForEach(rule.matchedKeywords.prefix(5), id: \.self) { kw in
                                    Text(kw).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(palette.inkSecondary)
                                        .padding(.horizontal, 5).padding(.vertical, 1.5)
                                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                                }
                            }
                        }
                    }
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
                }
                if !blueprint.riskWarnings.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t("focus_policy_ai.architect.warnings_header")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentWarning)
                        ForEach(blueprint.riskWarnings, id: \.self) { warning in
                            HStack(alignment: .top, spacing: 5) {
                                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10)).foregroundStyle(palette.accentWarning).padding(.top, 2)
                                Text(warning).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
                }
            }
        }
    }

    // MARK: - Tab 2: Cross-Language Breakthrough Simulator

    private var simulatorTabContent: some View {
        let report = simReport ?? makeLocalOrDemoSimulation()
        let filteredItems = filteredSimItems(report.items)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(t("focus_policy_ai.sim.target_lang")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                Picker("", selection: $simTargetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in Text(lang.nativeName).tag(lang) }
                }
                .labelsHidden().frame(width: 130)
                .onChange(of: simTargetLanguage) { _, _ in runBreakthroughSimulation(useLiveAi: isAiEnabled && !isDemoMode) }

                badgePill(report.source.localizedBadgeTitle(localeCode: localeCode), fg: palette.accentAi, bg: palette.accentAiSoft)
                Spacer()
                Button { runBreakthroughSimulation(useLiveAi: true) } label: {
                    HStack(spacing: 6) {
                        if isRunningSimulation { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "waveform.path.ecg").font(.system(size: 11, weight: .semibold)) }
                        Text(t(isRunningSimulation ? "focus_policy_ai.sim.auditing" : "focus_policy_ai.sim.run_audit"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isRunningSimulation)
            }

            HStack(spacing: PlumeMetrics.space2) {
                kpiTile(t("focus_policy_ai.sim.kpi.audited"), value: report.totalAudited, accent: palette.accentPrimary)
                kpiTile(t("focus_policy_ai.sim.kpi.edge_risk"), value: report.edgeCaseRiskCount, accent: palette.accentWarning)
                kpiTile(t("focus_policy_ai.sim.kpi.breakthrough"), value: report.breakThroughCount, accent: palette.accentSuccess)
                kpiTile(t("focus_policy_ai.sim.kpi.held"), value: report.heldCount, accent: palette.inkSecondary)
            }

            cardBox {
                HStack(spacing: 8) {
                    Image(systemName: report.edgeCaseRiskCount > 0 ? "exclamationmark.shield.fill" : "checkmark.shield.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(report.edgeCaseRiskCount > 0 ? palette.accentWarning : palette.accentSuccess)
                    Text(report.executiveBrief).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 6) {
                simFilterPill(.all, title: tf("focus_policy_ai.sim.filter.all", Int64(report.totalAudited)))
                simFilterPill(.edgeCase, title: tf("focus_policy_ai.sim.filter.edge", Int64(report.edgeCaseRiskCount)))
                simFilterPill(.breakThrough, title: tf("focus_policy_ai.sim.filter.breakthrough", Int64(report.breakThroughCount)))
                simFilterPill(.held, title: tf("focus_policy_ai.sim.filter.held", Int64(report.heldCount)))
                Spacer()
            }

            if filteredItems.isEmpty {
                cardBox {
                    Text(t("focus_policy_ai.sim.empty_filter")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, 16)
                }
            } else {
                ForEach(filteredItems) { item in simulationItemCard(item) }
            }
        }
    }

    private func simulationItemCard(_ item: FocusBreakthroughSimItem) -> some View {
        let senderNorm = SenderPreference.normalizedAddress(item.senderAddress)
        let isNowVip = vipEmailSet.contains(senderNorm)
        let decision: FocusBreakthroughDecision = (isNowVip && controller.config.allowVipBreakthrough) ? .breakThrough : item.decision
        let (accent, soft): (Color, Color) = switch decision {
        case .edgeCaseAlert: (palette.accentWarning, palette.accentWarningSoft)
        case .breakThrough: (palette.accentSuccess, palette.accentSuccessSoft)
        case .holdSafely: (palette.inkSecondary, palette.surfaceSubtle)
        }
        return cardBox {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    badgePill(decision.localizedTitle(localeCode: localeCode), fg: accent, bg: soft)
                    badgePill(item.detectedLanguage.uppercased(), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    badgePill(tf("focus_policy_ai.sim.urgency_label", Int64(item.urgencyScore)), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    if item.wouldStaticRulesMissIt && !isNowVip {
                        badgePill(t("focus_policy_ai.sim.static_miss_badge"), fg: palette.accentDanger, bg: palette.accentDangerSoft)
                    }
                    Spacer(minLength: 4)
                    Text("\(item.senderName) <\(item.senderAddress)>").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
                }
                Text(item.translatedSubject).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                if item.translatedSubject != item.originalSubject {
                    Text(item.originalSubject).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                Text(item.reasonBilingual).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if isNowVip {
                        HStack(spacing: 4) {
                            Image(systemName: "crown.fill").font(.system(size: 10)).foregroundStyle(palette.accentStar)
                            Text(t("focus_policy_ai.sim.vip_active")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentStar)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 4).background(Capsule().fill(palette.accentStarSoft))
                    } else {
                        Button { promoteSenderToVip(item) } label: {
                            HStack(spacing: 4) { Image(systemName: "crown.fill").font(.system(size: 10)); Text(t("focus_policy_ai.sim.promote_vip")) }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: decision == .edgeCaseAlert ? .primary : .secondary, compact: true))
                    }
                    Button { onOpenMessage(item.id) } label: {
                        HStack(spacing: 4) { Image(systemName: "envelope.open").font(.system(size: 10)); Text(t("focus_policy_ai.sim.open_message")) }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    Spacer()
                }
            }
        }
    }

    // MARK: - Tab 3: Bilingual Status Composer

    private var statusComposerTabContent: some View {
        let notice = statusNotice ?? makeLocalOrDemoStatusNotice()
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            cardBox {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(spacing: PlumeMetrics.space3) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(t("focus_policy_ai.status.target_lang")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                            Picker("", selection: $statusTargetLanguage) {
                                ForEach(TranslationTargetLanguage.allCases) { lang in Text(lang.nativeName).tag(lang) }
                            }.labelsHidden().frame(width: 140)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(t("focus_policy_ai.status.session_preset")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                            Picker("", selection: $statusPreset) {
                                ForEach(FocusSessionPreset.allCases) { p in Text(p.localizedTitle(localeCode: localeCode)).tag(p) }
                            }.labelsHidden().frame(width: 140)
                                .onChange(of: statusPreset) { _, p in returnWindowLabel = FocusPolicyAiEngine.suggestedReturnWindowLabel(for: p) }
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(t("focus_policy_ai.status.return_window")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                            TextField("10:45 UTC+8", text: $returnWindowLabel).textFieldStyle(.roundedBorder).frame(width: 150)
                        }
                        Spacer()
                        Button { generateStatusNotice(useLiveAi: true) } label: {
                            HStack(spacing: 6) {
                                if isGeneratingStatus { ProgressView().controlSize(.mini) }
                                else { Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)) }
                                Text(t(isGeneratingStatus ? "focus_policy_ai.status.generating" : "focus_policy_ai.status.generate_cta"))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                        .disabled(isGeneratingStatus).padding(.top, 14)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t("focus_policy_ai.status.custom_note")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                        TextField(t("focus_policy_ai.status.custom_note_placeholder"), text: $statusCustomNote).textFieldStyle(.roundedBorder)
                    }
                }
            }

            HStack(spacing: 8) {
                Image(systemName: notice.timeFactGuardPassed ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(notice.timeFactGuardPassed ? palette.accentSuccess : palette.accentWarning)
                Text(t(notice.timeFactGuardPassed ? "focus_policy_ai.status.guard_passed" : "focus_policy_ai.status.guard_warning"))
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    .foregroundStyle(notice.timeFactGuardPassed ? palette.accentSuccess : palette.accentWarning)
                if !notice.preservedTimeTokens.isEmpty {
                    Text(t("focus_policy_ai.status.preserved_tokens")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    ForEach(notice.preservedTimeTokens, id: \.self) { token in
                        Text(token).font(.system(size: 10.5, weight: .semibold, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
                    }
                }
                Spacer()
                badgePill(notice.source.localizedBadgeTitle(localeCode: localeCode), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(notice.timeFactGuardPassed ? palette.accentSuccessSoft : palette.accentWarningSoft))

            bilingualNoticeCard(
                sectionTitle: t("focus_policy_ai.status.email_section"), targetLangName: notice.targetLanguage.nativeName,
                targetText: notice.emailAutoHoldTarget, backText: notice.emailAutoHoldBackTranslation,
                primaryTitle: t("focus_policy_ai.status.draft_reply"), primaryIcon: "square.and.pencil",
                onPrimary: { draftReplyWithNotice(notice) },
                copyTitle: t("focus_policy_ai.status.copy_email"), onCopy: { copyToClipboard(notice.emailAutoHoldTarget) }
            )
            bilingualNoticeCard(
                sectionTitle: t("focus_policy_ai.status.chat_section"), targetLangName: notice.targetLanguage.nativeName,
                targetText: notice.chatStatusTarget, backText: notice.chatStatusBackTranslation,
                primaryTitle: nil, primaryIcon: nil, onPrimary: nil,
                copyTitle: t("focus_policy_ai.status.copy_chat"), onCopy: { copyToClipboard(notice.chatStatusTarget) }
            )
        }
    }

    private func bilingualNoticeCard(
        sectionTitle: String, targetLangName: String, targetText: String, backText: String,
        primaryTitle: String?, primaryIcon: String?, onPrimary: (() -> Void)?,
        copyTitle: String, onCopy: @escaping () -> Void
    ) -> some View {
        cardBox {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(sectionTitle).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Spacer()
                    Button { onCopy() } label: {
                        HStack(spacing: 4) { Image(systemName: "doc.on.doc").font(.system(size: 10)); Text(copyTitle) }
                    }.buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    if let primaryTitle, let primaryIcon, let onPrimary {
                        Button { onPrimary() } label: {
                            HStack(spacing: 4) { Image(systemName: primaryIcon).font(.system(size: 10)); Text(primaryTitle) }
                        }.buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    }
                }
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tf("focus_policy_ai.status.target_col", targetLangName)).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentAi)
                        Text(targetText).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }.padding(10).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t("focus_policy_ai.status.back_col")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkSecondary)
                        Text(backText).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkSecondary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }.padding(10).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.6)))
                }
            }
        }
    }

    // MARK: - Helpers & Live AI Actions

    private func cardBox<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return content().padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func kpiTile(_ title: String, value: Int, accent: Color) -> some View {
        cardBox {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(value)").font(.system(size: 20, weight: .bold)).monospacedDigit().foregroundStyle(accent)
                Text(title).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            }
        }
    }

    private func simFilterPill(_ filter: SimFilter, title: String) -> some View {
        let selected = simFilter == filter
        return Button { simFilter = filter } label: {
            Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(selected ? .semibold : .medium)
                .foregroundStyle(selected ? palette.inkOnAccent : palette.inkPrimary)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(selected ? palette.accentPrimary : palette.surfaceCard))
                .overlay(Capsule().strokeBorder(selected ? Color.clear : palette.borderSubtle, lineWidth: 0.85))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(bg)).lineLimit(1)
    }

    private func onOff(_ value: Bool) -> String { t(value ? "focus_policy_ai.architect.state_on" : "focus_policy_ai.architect.state_off") }

    private func filteredSimItems(_ items: [FocusBreakthroughSimItem]) -> [FocusBreakthroughSimItem] {
        switch simFilter {
        case .all: items
        case .edgeCase: items.filter { $0.decision == .edgeCaseAlert }
        case .breakThrough: items.filter { $0.decision == .breakThrough }
        case .held: items.filter { $0.decision == .holdSafely }
        }
    }

    private func bootstrapStudioState() {
        if goalText.isEmpty { goalText = selectedPersona.sampleGoalPrompt(localeCode: localeCode) }
        if let activePreset = controller.activeSession?.preset { statusPreset = activePreset }
        if returnWindowLabel.isEmpty { returnWindowLabel = FocusPolicyAiEngine.suggestedReturnWindowLabel(for: statusPreset) }
        if simReport == nil { simReport = makeLocalOrDemoSimulation() }
        if statusNotice == nil { statusNotice = makeLocalOrDemoStatusNotice() }
    }

    private func makeLocalOrDemoSimulation() -> FocusBreakthroughSimulationReport {
        let local = FocusPolicyAiEngine.localHeuristicSimulation(
            messages: store.messages, blueprint: activeBlueprint, currentConfig: controller.config,
            vipEmails: vipEmailSet, targetLanguage: simTargetLanguage, localeCode: localeCode
        )
        if isDemoMode && local.edgeCaseRiskCount == 0 {
            return FocusPolicyAiEngine.demoSimulationReport(localeCode: localeCode, targetLanguage: simTargetLanguage, existingMessages: store.messages)
        }
        return local
    }

    private func makeLocalOrDemoStatusNotice() -> FocusBilingualStatusNotice {
        let window = returnWindowLabel.isEmpty ? FocusPolicyAiEngine.suggestedReturnWindowLabel(for: statusPreset) : returnWindowLabel
        return isDemoMode
            ? FocusPolicyAiEngine.demoStatusNotice(sessionPreset: statusPreset, returnWindowLabel: window, targetLanguage: statusTargetLanguage, userLocaleCode: localeCode)
            : FocusPolicyAiEngine.localHeuristicStatusNotice(sessionPreset: statusPreset, returnWindowLabel: window, targetLanguage: statusTargetLanguage, userLocaleCode: localeCode, customNote: statusCustomNote)
    }

    private func compilePolicy(personaHint: FocusAiPersonaPreset?) {
        activeTask?.cancel()
        let goal = goalText.trimmingCharacters(in: .whitespacesAndNewlines)
        if isDemoMode { activeBlueprint = FocusPolicyAiEngine.demoPolicyBlueprint(for: personaHint ?? selectedPersona, localeCode: localeCode); return }
        guard isAiEnabled else {
            activeBlueprint = FocusPolicyAiEngine.localHeuristicPolicyBlueprint(goal: goal, currentConfig: controller.config, localeCode: localeCode, persona: personaHint)
            return
        }
        isCompilingPolicy = true
        let cfg = controller.config, loc = localeCode
        activeTask = Task { @MainActor in
            defer { isCompilingPolicy = false }
            let prompts = FocusPolicyAiEngine.buildPolicyPrompt(naturalLanguageGoal: goal, currentConfig: cfg, localeCode: loc)
            if let res = try? await store.client.aiCompleteText(system: prompts.system, prompt: prompts.user, scenario: "triage", outputLanguage: TranslationTargetLanguage.from(code: loc).aiLanguageCode, responseFormat: "json", glossary: nil) {
                guard !Task.isCancelled else { return }
                activeBlueprint = FocusPolicyAiEngine.parsePolicyResponse(rawText: res.text, naturalLanguageGoal: goal, currentConfig: cfg, localeCode: loc)
                return
            }
            guard !Task.isCancelled else { return }
            activeBlueprint = FocusPolicyAiEngine.localHeuristicPolicyBlueprint(goal: goal, currentConfig: cfg, localeCode: loc, persona: personaHint)
        }
    }

    private func runBreakthroughSimulation(useLiveAi: Bool) {
        activeTask?.cancel()
        guard useLiveAi && !isDemoMode && isAiEnabled && !store.messages.isEmpty else { simReport = makeLocalOrDemoSimulation(); return }
        isRunningSimulation = true
        let msgs = store.messages, bp = activeBlueprint, cfg = controller.config, vips = vipEmailSet, lang = simTargetLanguage, loc = localeCode
        activeTask = Task { @MainActor in
            defer { isRunningSimulation = false }
            let prompts = FocusPolicyAiEngine.buildSimulationPrompt(messages: msgs, blueprint: bp, currentConfig: cfg, vipEmails: vips, targetLanguage: lang, localeCode: loc)
            if let res = try? await store.client.aiCompleteText(system: prompts.system, prompt: prompts.user, scenario: "triage", outputLanguage: lang.aiLanguageCode, responseFormat: "json", glossary: nil) {
                guard !Task.isCancelled else { return }
                simReport = FocusPolicyAiEngine.parseSimulationResponse(rawText: res.text, messages: msgs, blueprint: bp, currentConfig: cfg, vipEmails: vips, targetLanguage: lang, localeCode: loc)
                return
            }
            guard !Task.isCancelled else { return }
            simReport = makeLocalOrDemoSimulation()
        }
    }

    private func generateStatusNotice(useLiveAi: Bool) {
        activeTask?.cancel()
        let window = returnWindowLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? FocusPolicyAiEngine.suggestedReturnWindowLabel(for: statusPreset) : returnWindowLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        returnWindowLabel = window
        guard useLiveAi && !isDemoMode && isAiEnabled else { statusNotice = makeLocalOrDemoStatusNotice(); return }
        isGeneratingStatus = true
        let preset = statusPreset, lang = statusTargetLanguage, loc = localeCode, note = statusCustomNote
        activeTask = Task { @MainActor in
            defer { isGeneratingStatus = false }
            let prompts = FocusPolicyAiEngine.buildStatusComposerPrompt(sessionPreset: preset, returnWindowLabel: window, targetLanguage: lang, userLocaleCode: loc, customNote: note)
            if let res = try? await store.client.aiCompleteText(system: prompts.system, prompt: prompts.user, scenario: "compose", outputLanguage: lang.aiLanguageCode, responseFormat: "json", glossary: nil) {
                guard !Task.isCancelled else { return }
                statusNotice = FocusPolicyAiEngine.parseStatusResponse(rawText: res.text, sessionPreset: preset, returnWindowLabel: window, targetLanguage: lang, userLocaleCode: loc, customNote: note)
                return
            }
            guard !Task.isCancelled else { return }
            statusNotice = makeLocalOrDemoStatusNotice()
        }
    }

    private func promoteSenderToVip(_ item: FocusBreakthroughSimItem) {
        let norm = SenderPreference.normalizedAddress(item.senderAddress)
        guard !norm.isEmpty else { return }
        promotedVipAddresses.insert(norm)
        flashToast(tf("focus_policy_ai.sim.toast_vip_promoted", item.senderName))
        if !store.isSenderVip(address: norm) { Task { @MainActor in await store.toggleSenderVip(senderAddr: item.senderAddress, displayName: item.senderName) } }
    }

    private func copyToClipboard(_ text: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
        #endif
        flashToast(t("focus_policy_ai.status.copied_toast"))
    }

    private func draftReplyWithNotice(_ notice: FocusBilingualStatusNotice) {
        store.prepareNewCompose()
        let accountId = store.preferredAccountId
        store.composeState.accountId = accountId
        store.composeState.subject = tf("focus_policy_ai.status.draft_subject", notice.returnWindowLabel)
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: notice.emailAutoHoldTarget, signature: store.signatureForAccount(id: accountId, context: .newMessage))
        store.composeState.suggestedTranslateLanguage = notice.targetLanguage
        store.lastComposeError = nil
        openWindow(id: "compose"); dismiss()
    }

    private func flashToast(_ message: String) {
        inlineToast = message
        Task { @MainActor in try? await Task.sleep(for: .seconds(3)); if inlineToast == message { inlineToast = nil } }
    }
}
