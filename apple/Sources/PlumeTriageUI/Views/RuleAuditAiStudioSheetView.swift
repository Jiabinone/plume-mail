import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct RuleAuditAiStudioSheetView: View {
    private enum StudioTab: String, CaseIterable, Identifiable {
        case anomalies
        case tightener
        case report

        var id: String { rawValue }
    }

    @Bindable package var store: AppStore
    package let localeCode: String
    package let isDemoActive: Bool
    package let report: RuleAuditAiReport
    package let applyingPatchIds: Set<String>
    package let appliedPatchIds: Set<String>
    package let onFocusRule: (String) -> Void
    package let onApplyProposal: (RuleAuditAiPatchProposal) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: StudioTab = .anomalies
    @State private var selectedFilter: RuleAuditAiStudioFilter = .all
    @State private var exportLanguage: TranslationTargetLanguage
    @State private var reportMarkdown: String = ""
    @State private var isTranslatingReport: Bool = false
    @State private var copiedMarkdown: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        localeCode: String,
        isDemoActive: Bool,
        report: RuleAuditAiReport,
        applyingPatchIds: Set<String>,
        appliedPatchIds: Set<String>,
        onFocusRule: @escaping (String) -> Void,
        onApplyProposal: @escaping (RuleAuditAiPatchProposal) -> Void
    ) {
        self.store = store
        self.localeCode = localeCode
        self.isDemoActive = isDemoActive
        self.report = report
        self.applyingPatchIds = applyingPatchIds
        self.appliedPatchIds = appliedPatchIds
        self.onFocusRule = onFocusRule
        self.onApplyProposal = onApplyProposal
        self._exportLanguage = State(initialValue: TranslationTargetLanguage.from(code: localeCode))
    }

    private func t(_ key: String) -> String {
        RuleAuditAiL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let template = t(key)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private var filteredFindings: [RuleAuditAiFinding] {
        report.findings.filter { selectedFilter.matches($0.severity) }
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            tabBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            Group {
                switch activeTab {
                case .anomalies:
                    anomaliesTabContent
                case .tightener:
                    tightenerTabContent
                case .report:
                    reportTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .onAppear {
            if reportMarkdown.isEmpty {
                regenerateLocalMarkdown()
            }
        }
        .onChange(of: exportLanguage) { _, _ in
            regenerateLocalMarkdown()
        }
        .onDisappear {
            copyResetTask?.cancel()
        }
    }

    // MARK: - Header & Tabs

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
                    .frame(width: 34, height: 34)
                Image(systemName: "waveform.path.ecg.rectangle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(t("rule_audit_ai.studio.title"))
                    .plumeFont(PlumeTypography.windowTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(t("rule_audit_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            let fgText = report.factCheck.passed
                ? tf("rule_audit_ai.drawer.fact_guard.passed", Int64(report.factCheck.verifiedRuleCount), Int64(report.factCheck.verifiedHitCount))
                : tf("rule_audit_ai.drawer.fact_guard.filtered", Int64(report.factCheck.droppedHallucinatedCount))
            pillBadge(
                fgText,
                tint: report.factCheck.passed ? palette.accentSuccess : palette.accentWarning,
                background: report.factCheck.passed ? palette.accentSuccessSoft : palette.accentWarningSoft
            )
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList.opacity(0.6))
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(StudioTab.allCases) { tab in
                let active = activeTab == tab
                let labelKey: String = switch tab {
                case .anomalies: "rule_audit_ai.studio.tab.anomalies"
                case .tightener: "rule_audit_ai.studio.tab.tightener"
                case .report: "rule_audit_ai.studio.tab.report"
                }
                Button {
                    withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                        activeTab = tab
                    }
                } label: {
                    Text(t(labelKey))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(active ? .semibold : .medium)
                        .foregroundStyle(active ? palette.inkOnAccent : palette.inkSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5.5)
                        .background(Capsule().fill(active ? palette.accentPrimary : palette.surfaceSubtle))
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.35))
    }

    // MARK: - Tab 1: Anomalies & Bilingual Trace

    private var anomaliesTabContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ForEach(RuleAuditAiStudioFilter.allCases) { filter in
                    let active = selectedFilter == filter
                    let label = filter == .all
                        ? tf("rule_audit_ai.studio.filter.all", Int64(report.findings.count))
                        : filter.localizedLabel(localeCode: localeCode)
                    Button {
                        withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                            selectedFilter = filter
                        }
                    } label: {
                        Text(label)
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(active ? .semibold : .regular)
                            .foregroundStyle(active ? palette.accentPrimary : palette.inkSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(active ? palette.accentPrimarySoft : palette.surfaceSubtle))
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, PlumeMetrics.space2 + 2)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if filteredFindings.isEmpty {
                        Text(t("rule_audit_ai.studio.anomalies.empty"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, PlumeMetrics.space8)
                    } else {
                        ForEach(filteredFindings) { finding in
                            anomalyCard(finding)
                        }
                    }
                }
                .padding(PlumeMetrics.space4)
            }
        }
    }

    private func anomalyCard(_ finding: RuleAuditAiFinding) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let style = severityStyle(finding.severity)
        let actionLabels = RuleExecutionLogFormatter.localizedActionLabels(from: finding.actionsSummary, localeCode: localeCode)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                pillBadge(finding.severity.localizedLabel(localeCode: localeCode), tint: style.fg, background: style.bg)
                Text(finding.ruleName)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Spacer(minLength: PlumeMetrics.space2)
                pillBadge(tf("rule_audit_ai.drawer.finding.hits", Int64(finding.hitCount)), tint: palette.inkSecondary, background: palette.surfaceSubtle)
                Button {
                    onFocusRule(finding.ruleId)
                    dismiss()
                } label: {
                    Label(t("rule_audit_ai.studio.anomalies.focus_log"), systemImage: "line.3.horizontal.decrease.circle")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
            }

            if !finding.sampleSubject.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(t("rule_audit_ai.studio.anomalies.original_subject"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                    Text(finding.sampleSubject)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                    if !finding.fromAddr.isEmpty {
                        Text(finding.fromAddr)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                    }
                }
                .padding(PlumeMetrics.space2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            }

            if !finding.translatedSubject.isEmpty && finding.translatedSubject != finding.sampleSubject {
                VStack(alignment: .leading, spacing: 3) {
                    Text(t("rule_audit_ai.studio.anomalies.translated_subject"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.accentAi)
                    Text(finding.translatedSubject)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                }
                .padding(PlumeMetrics.space2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.65)))
            }

            if !actionLabels.isEmpty {
                HStack(spacing: 6) {
                    Text(t("rule_audit_ai.studio.anomalies.actions_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                    ForEach(Array(actionLabels.enumerated()), id: \.offset) { _, label in
                        pillBadge(label, tint: palette.inkSecondary, background: palette.surfaceSubtle)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(t("rule_audit_ai.studio.anomalies.why_risk"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                Text(finding.explanation)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !finding.recommendedAction.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "shield.checkered")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.top, 1)
                    Text("\(t("rule_audit_ai.studio.anomalies.recommendation")): \(finding.recommendedAction)")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(style.fg.opacity(0.24), lineWidth: 1))
    }

    // MARK: - Tab 2: Safe Rule Tightener

    private var tightenerTabContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if report.proposals.isEmpty {
                    Text(t("rule_audit_ai.studio.tightener.empty"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, PlumeMetrics.space8)
                } else {
                    ForEach(report.proposals) { proposal in
                        proposalCard(proposal)
                    }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func proposalCard(_ proposal: RuleAuditAiPatchProposal) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let ruleExists = store.mailRules.contains(where: { $0.id == proposal.ruleId })
        let isApplied = proposal.applied || appliedPatchIds.contains(proposal.id)
        let isApplying = applyingPatchIds.contains(proposal.id)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "wrench.and.screwdriver.fill")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(proposal.title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Spacer(minLength: PlumeMetrics.space2)
                pillBadge(proposal.ruleName, tint: palette.accentPrimary, background: palette.accentPrimarySoft)
            }

            Text(proposal.rationale)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                diffColumn(
                    label: t("rule_audit_ai.studio.tightener.before"),
                    text: proposal.beforeSummary,
                    tint: palette.inkSecondary,
                    background: palette.surfaceSubtle
                )
                diffColumn(
                    label: t("rule_audit_ai.studio.tightener.after"),
                    text: proposal.afterSummary,
                    tint: palette.accentSuccess,
                    background: palette.accentSuccessSoft.opacity(0.6)
                )
            }

            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                if proposal.requireMatchAll {
                    pillBadge(t("rule_audit_ai.studio.tightener.match_all"), tint: palette.accentPrimary, background: palette.accentPrimarySoft)
                }
                if proposal.disableDeleteToArchive {
                    pillBadge(t("rule_audit_ai.studio.tightener.soften_delete"), tint: palette.accentWarning, background: palette.accentWarningSoft)
                }
                if !proposal.excludeSubjectKeywords.isEmpty {
                    pillBadge(
                        tf("rule_audit_ai.studio.tightener.exclusions_added", proposal.excludeSubjectKeywords.joined(separator: ", ")),
                        tint: palette.accentDanger,
                        background: palette.accentDangerSoft
                    )
                }
                if !proposal.addSubjectKeywords.isEmpty {
                    pillBadge(
                        tf("rule_audit_ai.studio.tightener.keywords_added", proposal.addSubjectKeywords.joined(separator: ", ")),
                        tint: palette.accentAi,
                        background: palette.accentAiSoft
                    )
                }
            }

            HStack {
                if !ruleExists {
                    Text(t("rule_audit_ai.studio.tightener.rule_missing"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
                Spacer(minLength: 0)
                Button {
                    onApplyProposal(proposal)
                } label: {
                    HStack(spacing: 5) {
                        if isApplying {
                            ProgressView().controlSize(.mini).scaleEffect(0.75)
                        } else {
                            Image(systemName: isApplied ? "checkmark.circle.fill" : "checkmark.shield.fill")
                        }
                        Text(t(isApplying ? "rule_audit_ai.studio.tightener.applying" : (isApplied ? "rule_audit_ai.studio.tightener.applied" : "rule_audit_ai.studio.tightener.apply")))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: isApplied ? .secondary : .primary, compact: false))
                .focusEffectDisabled()
                .disabled(!ruleExists || isApplied || isApplying)
            }
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func diffColumn(label: String, text: String, tint: Color, background: Color) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(background))
    }

    // MARK: - Tab 3: 7-Language Governance Report

    private var reportTabContent: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(t("rule_audit_ai.studio.report.language_label"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)

                Picker("", selection: $exportLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: 180)
                .focusEffectDisabled()

                Spacer(minLength: PlumeMetrics.space2)

                if store.settings.ai.enabled && !isDemoActive {
                    Button {
                        Task { await translateReportWithAi() }
                    } label: {
                        HStack(spacing: 5) {
                            if isTranslatingReport {
                                ProgressView().controlSize(.mini).scaleEffect(0.75)
                            } else {
                                Image(systemName: "sparkles")
                            }
                            Text(t(isTranslatingReport ? "rule_audit_ai.studio.report.translating" : "rule_audit_ai.studio.report.translate_live"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                    .disabled(isTranslatingReport)
                }

                Button {
                    copyMarkdownReport()
                } label: {
                    Label(
                        t(copiedMarkdown ? "rule_audit_ai.studio.report.copied" : "rule_audit_ai.studio.report.copy"),
                        systemImage: copiedMarkdown ? "checkmark" : "doc.on.doc"
                    )
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()
            }

            let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
            ScrollView {
                Text(reportMarkdown)
                    .font(.system(size: 12, weight: .regular, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(PlumeMetrics.space3)
            }
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .padding(PlumeMetrics.space4)
    }

    private var footerBar: some View {
        HStack {
            Spacer()
            Button(t("rule_audit_ai.studio.close")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.6))
    }

    // MARK: - Helpers

    private func regenerateLocalMarkdown() {
        reportMarkdown = RuleAuditAiEngine.buildMarkdownReport(
            report: report,
            targetLanguage: exportLanguage,
            localeCode: localeCode
        )
    }

    @MainActor
    private func translateReportWithAi() async {
        isTranslatingReport = true
        defer { isTranslatingReport = false }
        let baseMarkdown = RuleAuditAiEngine.buildMarkdownReport(
            report: report,
            targetLanguage: exportLanguage,
            localeCode: localeCode
        )
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossary = TranslationGlossaryStore.shared.rpcGlossaryParams
        do {
            let res = try await store.client.aiTranslateText(
                subject: "Plume Mail Rule Audit Governance Report",
                body: baseMarkdown,
                targetLanguage: exportLanguage.aiLanguageCode,
                tone: TranslationTone.formal.rawValue,
                glossary: glossary
            )
            let cleaned = res.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty {
                reportMarkdown = cleaned
            }
        } catch {
            reportMarkdown = baseMarkdown
        }
    }

    private func copyMarkdownReport() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(reportMarkdown, forType: .string)
        copiedMarkdown = true
        store.showActionToast(t("rule_audit_ai.studio.report.copied"))
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1_600))
            if !Task.isCancelled {
                copiedMarkdown = false
            }
        }
    }

    private func severityStyle(_ severity: RuleAuditAiSeverity) -> (fg: Color, bg: Color) {
        switch severity {
        case .criticalMisroute: return (palette.accentDanger, palette.accentDangerSoft)
        case .noisyOvermatch: return (palette.accentWarning, palette.accentWarningSoft)
        case .multilingualGap: return (palette.accentAi, palette.accentAiSoft)
        case .deadRule: return (palette.inkSecondary, palette.surfaceSubtle)
        case .healthy: return (palette.accentSuccess, palette.accentSuccessSoft)
        }
    }

    private func pillBadge(_ text: String, tint: Color, background: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(tint)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(background))
            .fixedSize(horizontal: true, vertical: false)
    }
}
