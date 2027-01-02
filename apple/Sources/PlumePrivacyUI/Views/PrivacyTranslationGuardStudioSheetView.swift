#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// 760×560 3-tab Privacy & Cloud-Translation Data-Boundary AI Auditor & Sender Policy Guard Studio.
package struct PrivacyTranslationGuardStudioSheetView: View {
    private enum StudioTab: String, CaseIterable, Identifiable {
        case radar, audit, brief
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .radar: return "dot.radiowaves.left.and.right"
            case .audit: return "sparkles"
            case .brief: return "doc.plaintext.fill"
            }
        }
    }

    private enum BriefLanguageMode: String, CaseIterable, Identifiable {
        case zh, en, bilingual
        var id: String { rawValue }
    }

    @Bindable var store: AppStore
    @Binding var resolvedDemoTargets: Set<String>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedTab: StudioTab = .radar
    @State private var briefMode: BriefLanguageMode
    @State private var busyTargets: Set<String> = []
    @State private var isApplyingAll: Bool = false
    @State private var isRunningAudit: Bool = false
    @State private var aiReport: PrivacyTranslationGuardAiReport? = nil
    @State private var auditError: String? = nil
    @State private var didCopyBrief: Bool = false
    @State private var auditTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    package init(store: AppStore, resolvedDemoTargets: Binding<Set<String>>) {
        self.store = store
        self._resolvedDemoTargets = resolvedDemoTargets
        let initialBrief: BriefLanguageMode = AppLanguage.from(code: store.effectiveLocaleCode) == .zhHans ? .zh : .en
        self._briefMode = State(initialValue: initialBrief)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var isAiLive: Bool { store.settings.ai.enabled }

    private var snapshot: PrivacyTranslationGuardSnapshot {
        PrivacyTranslationGuardEngine.scan(
            aiConfig: store.settings.ai,
            autoTranslateForeign: store.autoTranslateForeignEmails,
            preferredEngine: store.preferredTranslationEngine,
            composeTranslateLocalOnly: store.composeTranslateLocalOnly,
            senderPreferences: store.senderPreferences,
            trustedSenders: store.trustedSenders,
            messages: store.messages,
            isDemo: isDemoActive,
            localeCode: localeCode,
            resolvedTargets: resolvedDemoTargets
        )
    }

    private var effectiveBriefReport: PrivacyTranslationGuardAiReport {
        aiReport ?? PrivacyTranslationGuardEngine.buildDemoAiReport(snapshot: snapshot, localeCode: localeCode)
    }

    private func l(_ key: String) -> String { PrivacyTranslationGuardL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        PrivacyTranslationGuardL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            tabBar
            hairlineDivider
            Group {
                switch selectedTab {
                case .radar: radarTabBody
                case .audit: auditTabBody
                case .brief: briefTabBody
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasDetail)
        }
        .frame(width: 760, height: 560)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .onDisappear {
            auditTask?.cancel()
            auditTask = nil
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Header & Tab Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "lock.shield.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("ptg.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if snapshot.usingDemoSamples {
                        pill(l("ptg.card.demo_badge"), fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                }
                Text(l("ptg.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button { dismiss() } label: {
                Text(l("ptg.studio.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(StudioTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedTab = tab }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.symbol).font(.system(size: 11, weight: .semibold))
                        Text(l("ptg.studio.tab.\(tab.rawValue)"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                    }
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(isSelected ? palette.accentPrimarySoft : Color.clear)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(isSelected ? palette.accentPrimary.opacity(0.32) : Color.clear, lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
            }
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceSubtle.opacity(0.5))
    }

    // MARK: - Tab 1: Boundary Risk Radar

    private var radarTabBody: some View {
        let current = snapshot
        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                scoreOverviewCard(current)
                if current.findings.isEmpty {
                    allClearCard
                } else {
                    VStack(spacing: 10) {
                        ForEach(current.findings) { findingCard($0) }
                    }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func scoreOverviewCard(_ current: PrivacyTranslationGuardSnapshot) -> some View {
        let colors = tierColors(for: current.tier)
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: colors.fg,
            tint: colors.fg
        ) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(palette.borderSubtle, lineWidth: 5)
                    Circle()
                        .trim(from: 0, to: CGFloat(current.score) / 100.0)
                        .stroke(colors.fg, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(current.score)")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(palette.inkPrimary)
                }
                .frame(width: 50, height: 50)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(l("ptg.radar.score_title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                        pill(current.tier.localizedTitle(localeCode: localeCode), fg: colors.fg, bg: colors.bg)
                    }
                    HStack(spacing: 6) {
                        pill(
                            current.cloudAiActive ? lf("ptg.radar.cloud_active", current.cloudEndpointLabel) : l("ptg.radar.cloud_off"),
                            fg: current.cloudAiActive ? palette.accentWarning : palette.accentSuccess,
                            bg: current.cloudAiActive ? palette.accentWarningSoft : palette.accentSuccessSoft
                        )
                        pill(
                            l(current.globalAutoTranslateEnabled ? "ptg.radar.global_auto_on" : "ptg.radar.global_auto_off"),
                            fg: current.globalAutoTranslateEnabled ? palette.accentPrimary : palette.inkSecondary,
                            bg: current.globalAutoTranslateEnabled ? palette.accentPrimarySoft : palette.surfaceSubtle
                        )
                        pill(lf("ptg.radar.guarded_count", Int64(current.guardedSenderCount)), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                    }
                }
                Spacer(minLength: 8)
                if !current.findings.isEmpty {
                    Button { Task { await applyAllRecommended(current.findings) } } label: {
                        HStack(spacing: 5) {
                            if isApplyingAll { ProgressView().controlSize(.mini) }
                            else { Image(systemName: "checkmark.shield.fill").font(.system(size: 11, weight: .semibold)) }
                            Text(isApplyingAll ? l("ptg.radar.applying_all") : lf("ptg.radar.apply_all", Int64(current.findings.count)))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(isApplyingAll)
                }
            }
        }
    }

    private func findingCard(_ finding: PrivacyTranslationGuardFinding) -> some View {
        let sevColors = severityColors(for: finding.severity)
        let isBusy = busyTargets.contains(finding.targetIdentifier) || isApplyingAll
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 13, bottom: 11, trailing: 13),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: finding.kind.symbolName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(sevColors.fg)
                        .frame(width: 24, height: 24)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(sevColors.bg))

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            pill(finding.severity.localizedTitle(localeCode: localeCode), fg: sevColors.fg, bg: sevColors.bg)
                            pill(finding.domainCategory.localizedTitle(localeCode: localeCode), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                            pill(finding.kind.localizedTitle(localeCode: localeCode), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                        }
                        Text(finding.title)
                            .plumeFont(PlumeTypography.callout).fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                }

                Text(finding.detail)
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Text(displayTargetLabel(finding.targetIdentifier))
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.inkTertiary).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 8)
                    if finding.recommendedAction == .pinOnDeviceSystemTranslation {
                        Button { Task { await executeAction(.disableAutoTranslate, target: finding.targetIdentifier) } } label: {
                            Label(l("ptg.radar.secondary_never"), systemImage: "hand.raised")
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .disabled(isBusy)
                    }
                    actionButton(action: finding.recommendedAction, target: finding.targetIdentifier, isBusy: isBusy)
                }
            }
        }
    }

    private var allClearCard: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 18, leading: 18, bottom: 18, trailing: 18), elevation: .card) {
            VStack(spacing: 8) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentSuccessSoft).frame(width: 44, height: 44)
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 20, weight: .semibold)).foregroundStyle(palette.accentSuccess)
                }
                Text(l("ptg.radar.all_clear_title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("ptg.radar.all_clear_desc")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 440)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Tab 2: AI Bilingual Audit

    private var auditTabBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                zeroBodyPrivacyBanner
                if !isAiLive && !isDemoActive { aiOffBanner }

                HStack(spacing: 8) {
                    Button { triggerAiAudit() } label: {
                        HStack(spacing: 5) {
                            if isRunningAudit { ProgressView().controlSize(.mini) }
                            else { Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)) }
                            Text(l(aiReport == nil ? "ptg.audit.run_button" : "ptg.audit.rerun_button"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
                    .disabled(isRunningAudit)

                    if let report = aiReport {
                        let badge: (String, Color, Color) = if report.usedDemoFallback {
                            (l("ptg.audit.badge_demo"), palette.accentAi, palette.accentAiSoft)
                        } else if !report.isHeuristicFallback && isAiLive {
                            (l("ptg.audit.badge_live"), palette.accentSuccess, palette.accentSuccessSoft)
                        } else {
                            (l("ptg.audit.badge_local"), palette.inkSecondary, palette.surfaceSubtle)
                        }
                        pill(badge.0, fg: badge.1, bg: badge.2)
                    }
                    Spacer()
                }

                if let auditError, !auditError.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(palette.accentWarning)
                        Text(auditError).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary)
                        Spacer()
                    }
                    .padding(9)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
                }

                if isRunningAudit && aiReport == nil {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(l("ptg.audit.running")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.vertical, 12)
                } else if let report = aiReport {
                    bilingualAssessmentCard(report)
                    if !report.recommendations.isEmpty {
                        Text(lf("ptg.audit.recs_title", Int64(report.recommendations.count)))
                            .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary).padding(.top, 2)
                        VStack(spacing: 8) {
                            ForEach(report.recommendations) { aiTipCard($0) }
                        }
                    }
                } else {
                    PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .card) {
                        Text(l("ptg.audit.empty_prompt")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var zeroBodyPrivacyBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.shield.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentSuccess)
            VStack(alignment: .leading, spacing: 2) {
                Text(l("ptg.audit.zero_body_badge")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentSuccess)
                Text(l("ptg.audit.zero_body_desc")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
        }
        .padding(10)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentSuccessSoft.opacity(0.72))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentSuccess.opacity(0.28), lineWidth: 1))
        )
    }

    private var aiOffBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentAi)
            Text(l("ptg.audit.ai_off_banner")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(l("ptg.audit.open_ai_settings")) {
                store.selectedSettingsTab = .ai
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.65)))
    }

    private func bilingualAssessmentCard(_ report: PrivacyTranslationGuardAiReport) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(l("ptg.audit.headline_zh")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                    Text(report.headlineZh).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(report.summaryZh).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
                SettingsRowDivider()
                VStack(alignment: .leading, spacing: 3) {
                    Text(l("ptg.audit.headline_en")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                    Text(report.headlineEn).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Text(report.summaryEn).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func aiTipCard(_ tip: PrivacyTranslationGuardAiTip) -> some View {
        let sevColors = severityColors(for: tip.severity)
        let isApplied = isTargetAlreadyHardened(action: tip.recommendedAction, target: tip.targetIdentifier)
        let isBusy = busyTargets.contains(tip.targetIdentifier)
        return PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12), elevation: .card) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        pill(tip.severity.localizedTitle(localeCode: localeCode), fg: sevColors.fg, bg: sevColors.bg)
                        pill(tip.domainCategory.localizedTitle(localeCode: localeCode), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                    Text(tip.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Text(tip.localizedRationale(localeCode: localeCode)).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if isApplied {
                    pill(l("ptg.radar.action_done"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                } else {
                    actionButton(action: tip.recommendedAction, target: tip.targetIdentifier, isBusy: isBusy)
                }
            }
        }
    }

    // MARK: - Tab 3: Bilingual Policy Brief

    private var briefTabBody: some View {
        let report = effectiveBriefReport
        let renderedMarkdown: String = switch briefMode {
        case .zh: report.policyBriefZh
        case .en: report.policyBriefEn
        case .bilingual: report.bilingualPolicyBriefMarkdown
        }

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Picker("", selection: $briefMode) {
                    ForEach(BriefLanguageMode.allCases) { Text(l("ptg.brief.lang.\($0.rawValue)")).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)
                Spacer()
                Button { copyPolicyBrief(renderedMarkdown) } label: {
                    Label(l(didCopyBrief ? "ptg.brief.copied" : "ptg.brief.copy"), systemImage: didCopyBrief ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: didCopyBrief ? .secondary : .primary, compact: true))
            }

            Text(l("ptg.brief.hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)

            ScrollView {
                Text(renderedMarkdown)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard)
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
            )
        }
        .padding(PlumeMetrics.space4)
    }

    // MARK: - Actions & AI Execution

    private func actionButton(action: PrivacyTranslationGuardActionKind, target: String, isBusy: Bool) -> some View {
        Button { Task { await executeAction(action, target: target) } } label: {
            HStack(spacing: 4) {
                if isBusy { ProgressView().controlSize(.mini) }
                else { Image(systemName: action.symbolName).font(.system(size: 10.5, weight: .semibold)) }
                Text(action.localizedTitle(localeCode: localeCode))
            }
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        .disabled(isBusy)
    }

    private func triggerAiAudit() {
        auditTask?.cancel()
        auditError = nil
        let snap = snapshot
        let locale = localeCode

        auditTask = Task { @MainActor in
            isRunningAudit = true
            defer { isRunningAudit = false }
            if isAiLive {
                let prompt = PrivacyTranslationGuardEngine.buildAuditPrompt(snapshot: snap, localeCode: locale)
                let outLang = AppLanguage.from(code: locale) == .zhHans ? "zh-CN" : "en"
                do {
                    let res = try await store.client.aiCompleteText(
                        system: "Privacy & Cloud-Translation Data-Boundary Auditor",
                        prompt: prompt,
                        scenario: "analysis",
                        outputLanguage: outLang,
                        responseFormat: "json"
                    )
                    guard !Task.isCancelled else { return }
                    aiReport = PrivacyTranslationGuardEngine.parseAiReport(res.text, snapshot: snap, localeCode: locale)
                    return
                } catch {
                    guard !Task.isCancelled else { return }
                    if !isDemoActive { auditError = error.localizedDescription }
                }
            }
            aiReport = isDemoActive
                ? PrivacyTranslationGuardEngine.buildDemoAiReport(snapshot: snap, localeCode: locale)
                : PrivacyTranslationGuardEngine.buildLocalFallbackReport(snapshot: snap, localeCode: locale)
        }
    }

    private func executeAction(_ action: PrivacyTranslationGuardActionKind, target: String) async {
        guard !busyTargets.contains(target) else { return }
        busyTargets.insert(target)
        defer { busyTargets.remove(target) }

        switch action {
        case .pinOnDeviceSystemTranslation:
            if target == "global" {
                store.setPreferredTranslationEngine(.system)
            } else {
                await store.rememberSenderTranslationPreference(for: target, autoTranslate: true, displayMode: .bilingual, engine: .system)
            }
        case .disableAutoTranslate:
            if target == "global" {
                store.setAutoTranslateForeignEmails(false)
            } else {
                await store.rememberSenderTranslationPreference(for: target, autoTranslate: false, displayMode: nil, engine: nil)
            }
        case .enableComposeLocalOnly:
            store.setComposeTranslateLocalOnly(true)
        case .revokeTrustedSender:
            if store.trustedSenders.contains(where: { $0.caseInsensitiveCompare(target) == .orderedSame }) {
                await store.untrustSender(target)
            }
        }

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            _ = resolvedDemoTargets.insert(target.lowercased())
        }
    }

    private func applyAllRecommended(_ findings: [PrivacyTranslationGuardFinding]) async {
        guard !isApplyingAll, !findings.isEmpty else { return }
        isApplyingAll = true
        defer { isApplyingAll = false }
        for item in findings {
            await executeAction(item.recommendedAction, target: item.targetIdentifier)
        }
    }

    private func isTargetAlreadyHardened(action: PrivacyTranslationGuardActionKind, target: String) -> Bool {
        let lower = target.lowercased()
        if resolvedDemoTargets.contains(lower) { return true }
        return !snapshot.findings.contains { $0.targetIdentifier.lowercased() == lower && $0.recommendedAction == action }
    }

    private func copyPolicyBrief(_ markdown: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        #endif
        didCopyBrief = true
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.0))
            guard !Task.isCancelled else { return }
            didCopyBrief = false
        }
    }

    private func displayTargetLabel(_ target: String) -> String {
        switch target {
        case "global": return l("ptg.radar.target_global")
        case "compose": return l("ptg.radar.target_compose")
        default: return target
        }
    }

    private func tierColors(for tier: PrivacyTranslationGuardTier) -> (fg: Color, bg: Color) {
        switch tier {
        case .strong: return (palette.accentSuccess, palette.accentSuccessSoft)
        case .moderate: return (palette.accentWarning, palette.accentWarningSoft)
        case .attention: return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func severityColors(for severity: PrivacyTranslationGuardSeverity) -> (fg: Color, bg: Color) {
        switch severity {
        case .high: return (palette.accentDanger, palette.accentDangerSoft)
        case .medium: return (palette.accentWarning, palette.accentWarningSoft)
        case .low: return (palette.accentPrimary, palette.accentPrimarySoft)
        }
    }

    private var hairlineDivider: some View { Rectangle().fill(palette.borderSubtle).frame(height: 1) }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold)).lineLimit(1).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }
}
