import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct RetentionAiArchitectSheetView: View {
    package enum StudioTab: CaseIterable, Identifiable {
        case compiler
        case auditor
        case brief

        package var id: Self { self }

        var titleKey: String {
            switch self {
            case .compiler: "retention_ai.sheet.tab.compiler"
            case .auditor: "retention_ai.sheet.tab.auditor"
            case .brief: "retention_ai.sheet.tab.brief"
            }
        }

        var iconName: String {
            switch self {
            case .compiler: "wand.and.stars"
            case .auditor: "shield.lefthalf.filled"
            case .brief: "doc.text.fill"
            }
        }
    }

    @Bindable package var store: AppStore
    @Bindable package var controller: RetentionController
    package let localeCode: String
    package let isDemoActive: Bool
    package let initialTab: StudioTab
    package let initialAuditReport: RetentionAiAuditReport?
    package let onAuditUpdated: (RetentionAiAuditReport) -> Void
    package let onApplyPatch: (RetentionAiRiskFinding, RetentionAiPatchAction) async -> Bool
    package let onSaveCompiledPolicy: (RetentionPolicy) async -> Bool
    package let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: StudioTab
    @State private var promptText: String = ""
    @State private var compiledDraft: RetentionAiCompiledDraft? = nil
    @State private var isCompiling: Bool = false
    @State private var isSavingPolicy: Bool = false
    @State private var compileError: String? = nil

    @State private var auditReport: RetentionAiAuditReport?
    @State private var isAuditing: Bool = false
    @State private var patchingFindingId: String? = nil
    @State private var copiedBrief: Bool = false
    @State private var copyTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        controller: RetentionController,
        localeCode: String,
        isDemoActive: Bool,
        initialTab: StudioTab = .compiler,
        initialAuditReport: RetentionAiAuditReport?,
        onAuditUpdated: @escaping (RetentionAiAuditReport) -> Void,
        onApplyPatch: @escaping (RetentionAiRiskFinding, RetentionAiPatchAction) async -> Bool,
        onSaveCompiledPolicy: @escaping (RetentionPolicy) async -> Bool,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.store = store
        self.controller = controller
        self.localeCode = localeCode
        self.isDemoActive = isDemoActive
        self.initialTab = initialTab
        self.initialAuditReport = initialAuditReport
        self.onAuditUpdated = onAuditUpdated
        self.onApplyPatch = onApplyPatch
        self.onSaveCompiledPolicy = onSaveCompiledPolicy
        self.onOpenAiSettings = onOpenAiSettings
        self._activeTab = State(initialValue: initialTab)
        self._auditReport = State(initialValue: initialAuditReport)
    }

    private func t(_ key: String) -> String { RetentionAiArchitectL10n.string(key, localeCode: localeCode) }

    private var activePolicies: [RetentionPolicy] {
        (controller.policies.isEmpty && isDemoActive)
            ? RetentionAiArchitectEngine.demoSamplePolicies(localeCode: localeCode)
            : controller.policies
    }

    private var resolvedAuditReport: RetentionAiAuditReport {
        auditReport ?? RetentionAiArchitectEngine.auditLocally(policies: activePolicies, localeCode: localeCode, isDemoFallback: isDemoActive)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            tabBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            Group {
                switch activeTab {
                case .compiler: compilerTabContent
                case .auditor: auditorTabContent
                case .brief: briefTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 840, height: 600)
        .background(palette.canvasDetail)
        .onAppear {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            if auditReport == nil { refreshLocalAuditSnapshot() }
            if isDemoActive && compiledDraft == nil && promptText.isEmpty {
                promptText = t(RetentionAiIntentPreset.newsletters90DayReadOnly.promptKey)
                Task { await compileIntent() }
            }
        }
        .onDisappear { copyTask?.cancel() }
    }

    // MARK: - Chrome

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1)
                Image(systemName: "wand.and.stars").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(t("retention_ai.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(t("retention_ai.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(t("retention_ai.sheet.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled().keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasList)
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 4) {
                ForEach(StudioTab.allCases) { tab in
                    let isSelected = activeTab == tab
                    let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeTab = tab }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.iconName).font(.system(size: 11, weight: .semibold))
                            Text(t(tab.titleKey)).plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                        }
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(shape.fill(isSelected ? palette.surfaceCardElevated : Color.clear))
                        .overlay(shape.strokeBorder(isSelected ? palette.accentAi.opacity(0.28) : Color.clear, lineWidth: 1))
                        .contentShape(shape)
                    }
                    .buttonStyle(.plain).focusEffectDisabled()
                }
            }
            .padding(3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))

            Spacer()

            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            if glossaryCount > 0 {
                pillBadge(
                    RetentionAiArchitectL10n.format("retention_ai.compiler.glossary_badge", localeCode: localeCode, Int64(glossaryCount)),
                    tint: palette.accentAi,
                    background: palette.accentAiSoft
                )
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2).background(palette.canvasList.opacity(0.45))
    }

    // MARK: - Tab 1: NL -> Bilingual Policy Compiler

    private var compilerTabContent: some View {
        HStack(spacing: 0) {
            compilerLeftPane.frame(width: 300).background(palette.canvasList.opacity(0.6))
            Rectangle().fill(palette.borderSubtle).frame(width: 1)
            compilerRightPane.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var compilerLeftPane: some View {
        let canCompile = !promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isCompiling
        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(t("retention_ai.compiler.prompt_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $promptText).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                            .scrollContentBackground(.hidden).padding(PlumeMetrics.space2)
                        if promptText.isEmpty {
                            Text(t("retention_ai.compiler.prompt_placeholder")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                                .padding(.horizontal, PlumeMetrics.space2 + 4).padding(.vertical, PlumeMetrics.space2 + 2).allowsHitTesting(false)
                        }
                    }
                    .frame(height: 128)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(t("retention_ai.compiler.presets_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(RetentionAiIntentPreset.allCases) { preset in
                            Button { promptText = t(preset.promptKey) } label: { Label(t(preset.titleKey), systemImage: preset.iconName) }
                                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
                        }
                    }
                }

                Button { Task { await compileIntent() } } label: {
                    HStack(spacing: 6) {
                        if isCompiling {
                            ProgressView().controlSize(.mini).scaleEffect(0.75)
                            Text(t("retention_ai.compiler.compiling"))
                        } else {
                            Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold))
                            Text(t("retention_ai.compiler.compile_btn"))
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary)).focusEffectDisabled().disabled(!canCompile)

                if !isDemoActive && !store.settings.ai.enabled {
                    let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t("retention_ai.compiler.ai_off_note")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(t("retention_ai.drawer.ai_settings_cta")) { dismiss(); onOpenAiSettings() }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
                    }
                    .padding(PlumeMetrics.space2).background(shape.fill(palette.accentAiSoft))
                    .overlay(shape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
                }
            }
            .padding(PlumeMetrics.space3)
        }
    }

    @ViewBuilder
    private var compilerRightPane: some View {
        VStack(spacing: 0) {
            if let compileError, !compileError.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(palette.accentWarning)
                    Text(compileError).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                    Spacer()
                }
                .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6).background(palette.accentWarningSoft)
            }

            if let draft = compiledDraft {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        structuredPolicyCard(draft.policy)
                        bilingualExplanationCard(draft)
                        factGuardCard(draft.factGuard)
                        if !draft.safetyWarnings.isEmpty { warningsCard(draft.safetyWarnings) }
                    }
                    .padding(PlumeMetrics.space4)
                }
                Divider()
                compilerActionFooter(draft)
            } else {
                VStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    Image(systemName: "wand.and.stars.inverse").font(.system(size: 26, weight: .medium)).foregroundStyle(palette.inkTertiary)
                    Text(t("retention_ai.compiler.empty_title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(t("retention_ai.compiler.empty_desc")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center).frame(maxWidth: 320)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func compilerActionFooter(_ draft: RetentionAiCompiledDraft) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(draft.reasoningSummary).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(2)
            Spacer(minLength: PlumeMetrics.space2)
            Button(t("retention_ai.compiler.refine_editor")) {
                let policy = draft.policy
                dismiss()
                controller.openNewEditor(preset: policy, localeCode: localeCode)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()

            Button {
                guard !isSavingPolicy else { return }
                isSavingPolicy = true
                let policy = draft.policy
                Task {
                    let ok = await onSaveCompiledPolicy(policy)
                    isSavingPolicy = false
                    if ok { refreshLocalAuditSnapshot(); dismiss() }
                }
            } label: {
                HStack(spacing: 5) {
                    if isSavingPolicy {
                        ProgressView().controlSize(.mini).scaleEffect(0.75)
                        Text(t("retention_ai.compiler.saving"))
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                        Text(t("retention_ai.compiler.save_direct"))
                    }
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(!draft.policy.isValidDraft || isSavingPolicy).focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasList)
    }

    private func structuredPolicyCard(_ policy: RetentionPolicy) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let actionTint = policy.action == .trash ? palette.accentDanger : palette.accentSuccess
        let actionSoft = policy.action == .trash ? palette.accentDangerSoft : palette.accentSuccessSoft

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(t("retention_ai.compiler.preview_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer()
                pillBadge(policy.action.localizedTitle(localeCode: localeCode), tint: actionTint, background: actionSoft)
            }
            Text(policy.name).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)

            HStack(spacing: PlumeMetrics.space3) {
                keyValueChip(label: t("retention_ai.compiler.field.scope"), value: policy.scope.localizedSummary(localeCode: localeCode))
                keyValueChip(
                    label: t("retention_ai.compiler.field.window"),
                    value: RetentionAiArchitectL10n.format("retention_ai.compiler.field.window_days", localeCode: localeCode, Int64(policy.olderThanDays))
                )
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(t("retention_ai.compiler.field.guardrails")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    pillBadge(
                        t(policy.onlyIfRead ? "retention_ai.compiler.guard.read_only" : "retention_ai.compiler.guard.unread_allowed"),
                        tint: policy.onlyIfRead ? palette.accentSuccess : palette.accentWarning,
                        background: policy.onlyIfRead ? palette.accentSuccessSoft : palette.accentWarningSoft
                    )
                    if policy.excludeStarred { pillBadge(t("retention_ai.compiler.guard.starred"), tint: palette.accentSuccess, background: palette.accentSuccessSoft) }
                    if policy.excludePinned { pillBadge(t("retention_ai.compiler.guard.pinned"), tint: palette.accentSuccess, background: palette.accentSuccessSoft) }
                    if policy.excludeVip { pillBadge(t("retention_ai.compiler.guard.vip"), tint: palette.accentSuccess, background: palette.accentSuccessSoft) }
                }
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func bilingualExplanationCard(_ draft: RetentionAiCompiledDraft) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 8) {
            Text(t("retention_ai.compiler.bilingual_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(t("retention_ai.compiler.lang_zh")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                    Text(draft.plainSummaryZh).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                    Text(draft.blastRadiusNoteZh).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 4) {
                    Text(t("retention_ai.compiler.lang_en")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                    Text(draft.plainSummaryEn).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                    Text(draft.blastRadiusNoteEn).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.accentAiSoft.opacity(0.65)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
    }

    private func factGuardCard(_ report: RetentionAiFactGuardReport) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: report.allMatched ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(report.allMatched ? palette.accentSuccess : palette.accentWarning)
                Text(t("retention_ai.compiler.fact_guard_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer()
                if report.totalCount > 0 {
                    Text(RetentionAiArchitectL10n.format(
                        report.allMatched ? "retention_ai.compiler.fact_guard_ok" : "retention_ai.compiler.fact_guard_warn",
                        localeCode: localeCode, Int64(report.matchedCount), Int64(report.totalCount)
                    ))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(report.allMatched ? palette.accentSuccess : palette.accentWarning)
                }
            }
            if report.items.isEmpty {
                Text(t("retention_ai.compiler.fact_guard_empty")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            } else {
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(report.items) { item in
                        pillBadge(
                            "\(t(item.labelKey)): \(item.expectedValue) → \(item.actualValue)",
                            tint: item.matched ? palette.accentSuccess : palette.accentDanger,
                            background: item.matched ? palette.accentSuccessSoft : palette.accentDangerSoft
                        )
                    }
                }
            }
        }
        .padding(PlumeMetrics.space2 + 2).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func warningsCard(_ warnings: [String]) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            Text(t("retention_ai.compiler.warnings_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.accentWarning)
            ForEach(Array(warnings.enumerated()), id: \.offset) { _, msg in
                Text("• \(msg)").plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
            }
        }
        .padding(PlumeMetrics.space2 + 2).frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.accentWarningSoft)).overlay(shape.strokeBorder(palette.accentWarning.opacity(0.28), lineWidth: 1))
    }

    // MARK: - Tab 2: Bilingual Risk & Overlap Auditor

    private var auditorTabContent: some View {
        let report = resolvedAuditReport
        let actionable = report.findings.filter { $0.severity != .safe }
        let summaryShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(t("retention_ai.auditor.header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Spacer()
                    Button { Task { await runAiAuditEnhancement() } } label: {
                        HStack(spacing: 5) {
                            if isAuditing {
                                ProgressView().controlSize(.mini).scaleEffect(0.75)
                                Text(t("retention_ai.auditor.auditing"))
                            } else {
                                Image(systemName: "arrow.clockwise")
                                Text(t("retention_ai.auditor.refresh_btn"))
                            }
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(isAuditing).focusEffectDisabled()
                }

                HStack(spacing: PlumeMetrics.space2) {
                    metricBox(label: t("retention_ai.auditor.metric.score"), value: "\(report.score)/100", tint: severityColor(report.overallSeverity))
                    metricBox(label: t("retention_ai.auditor.metric.active"), value: "\(report.activePolicyCount)", tint: palette.inkPrimary)
                    metricBox(label: t("retention_ai.auditor.metric.trash"), value: "\(report.destructivePolicyCount)", tint: report.destructivePolicyCount > 0 ? palette.accentDanger : palette.inkPrimary)
                    metricBox(label: t("retention_ai.auditor.metric.protected"), value: "\(report.protectedPolicyCount)", tint: palette.accentSuccess)
                    metricBox(label: t("retention_ai.auditor.metric.overlaps"), value: "\(report.overlapCount)", tint: report.overlapCount > 0 ? palette.accentWarning : palette.inkPrimary)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(report.bilingualExecutiveSummaryZh).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                    Text(report.bilingualExecutiveSummaryEn).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .leading)
                .background(summaryShape.fill(palette.surfaceCard)).overlay(summaryShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

                Text(RetentionAiArchitectL10n.format("retention_ai.auditor.findings_header", localeCode: localeCode, Int64(actionable.count)))
                    .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)

                if actionable.isEmpty {
                    HStack(spacing: PlumeMetrics.space3) {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 24)).foregroundStyle(palette.accentSuccess)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(t("retention_ai.auditor.clean_title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                            Text(t("retention_ai.auditor.clean_desc")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        }
                        Spacer()
                    }
                    .padding(PlumeMetrics.space4).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentSuccessSoft))
                } else {
                    ForEach(actionable) { finding in auditFindingRow(finding) }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func auditFindingRow(_ finding: RetentionAiRiskFinding) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let tint = severityColor(finding.severity)
        let isPatching = patchingFindingId == finding.id

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: PlumeMetrics.space2) {
                pillBadge(RetentionAiArchitectL10n.string(finding.severity.l10nKey, localeCode: localeCode), tint: tint, background: severitySoftColor(finding.severity))
                pillBadge(RetentionAiArchitectL10n.string(finding.kind.l10nKey, localeCode: localeCode), tint: palette.inkSecondary, background: palette.surfaceSubtle)
                Spacer()
                if let patch = finding.recommendedPatch {
                    Button {
                        guard patchingFindingId == nil else { return }
                        patchingFindingId = finding.id
                        Task {
                            let ok = await onApplyPatch(finding, patch)
                            patchingFindingId = nil
                            if ok { refreshLocalAuditSnapshot() }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if isPatching { ProgressView().controlSize(.mini).scaleEffect(0.7) } else { Image(systemName: "shield.checkered") }
                            Text(patch.localizedTitle(localeCode: localeCode))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).disabled(isPatching).focusEffectDisabled()
                }
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(finding.titleZh).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Text(finding.detailZh).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 3) {
                    Text(finding.titleEn).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Text(finding.detailEn).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let patch = finding.recommendedPatch {
                Text("\(t("retention_ai.auditor.patch_rationale")): \(RetentionAiArchitectL10n.isChineseLocale(localeCode) ? patch.rationaleZh : patch.rationaleEn)")
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentSuccess)
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }

    // MARK: - Tab 3: Bilingual Governance Brief

    private var briefTabContent: some View {
        let markdown = RetentionAiArchitectEngine.exportBilingualGovernanceBrief(policies: activePolicies, audit: resolvedAuditReport, localeCode: localeCode)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("retention_ai.brief.header")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(t("retention_ai.brief.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(markdown, forType: .string)
                    copiedBrief = true
                    copyTask?.cancel()
                    copyTask = Task {
                        try? await Task.sleep(for: .seconds(2))
                        guard !Task.isCancelled else { return }
                        copiedBrief = false
                    }
                } label: {
                    Label(t(copiedBrief ? "retention_ai.brief.copied_btn" : "retention_ai.brief.copy_btn"), systemImage: copiedBrief ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).focusEffectDisabled()
            }

            ScrollView {
                Text(markdown).font(.system(size: 12, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space3)
            }
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .padding(PlumeMetrics.space4)
    }

    // MARK: - AI & Cache Actions

    private func compileIntent() async {
        let intent = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !intent.isEmpty else { return }
        compileError = nil

        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let cacheKey = RetentionAiArchitectEngine.compileCacheKey(intent: intent, glossaryFingerprint: glossaryFp, outputLocale: localeCode)

        if !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = RetentionAiArchitectEngine.decodeCache(RetentionAiCompiledDraft.self, from: cachedJson),
           (!cached.isDemoFallback || !store.settings.ai.enabled) {
            cached.fromCache = true
            compiledDraft = cached
            return
        }

        if isDemoActive {
            compiledDraft = RetentionAiArchitectEngine.compileLocallyFallback(intent: intent, localeCode: localeCode, isDemoFallback: true)
            return
        }

        if store.settings.ai.enabled {
            isCompiling = true
            defer { isCompiling = false }
            let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
            let prompt = RetentionAiArchitectEngine.buildCompilePrompt(intent: intent, existingPolicies: activePolicies, glossary: glossaryParams, outputLocale: localeCode)
            let targetLang = RetentionAiArchitectL10n.isChineseLocale(localeCode) ? "zh-CN" : "en"
            do {
                let result = try await store.client.aiCompleteText(
                    system: "Plume Retention Policy Architect",
                    prompt: prompt,
                    scenario: "analysis",
                    outputLanguage: targetLang,
                    responseFormat: "json",
                    glossary: glossaryParams
                )
                if let parsed = RetentionAiArchitectEngine.parseCompiledDraft(result.text, intent: intent, localeCode: localeCode) {
                    compiledDraft = parsed
                    if let encoded = RetentionAiArchitectEngine.encodeCache(parsed) {
                        try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                    }
                    return
                }
            } catch {
                compileError = error.localizedDescription
            }
        }
        compiledDraft = RetentionAiArchitectEngine.compileLocallyFallback(intent: intent, localeCode: localeCode, isDemoFallback: false)
    }

    private func runAiAuditEnhancement() async {
        let policies = activePolicies
        let local = RetentionAiArchitectEngine.auditLocally(policies: policies, localeCode: localeCode, isDemoFallback: isDemoActive)
        auditReport = local
        onAuditUpdated(local)

        guard !isDemoActive, store.settings.ai.enabled else { return }

        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let cacheKey = RetentionAiArchitectEngine.auditCacheKey(policies: policies, glossaryFingerprint: glossaryFp, outputLocale: localeCode)
        if let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = RetentionAiArchitectEngine.decodeCache(RetentionAiAuditReport.self, from: cachedJson) {
            cached.fromCache = true
            auditReport = cached
            onAuditUpdated(cached)
            return
        }

        isAuditing = true
        defer { isAuditing = false }
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let prompt = RetentionAiArchitectEngine.buildAuditPrompt(policies: policies, localReport: local, glossary: glossaryParams, outputLocale: localeCode)
        let targetLang = RetentionAiArchitectL10n.isChineseLocale(localeCode) ? "zh-CN" : "en"
        if let res = try? await store.client.aiCompleteText(
            system: "Plume Retention Governance Audit",
            prompt: prompt,
            scenario: "analysis",
            outputLanguage: targetLang,
            responseFormat: "json",
            glossary: glossaryParams
        ),
           let enhanced = RetentionAiArchitectEngine.parseAuditEnhancement(res.text, baseReport: local) {
            auditReport = enhanced
            onAuditUpdated(enhanced)
            if let encoded = RetentionAiArchitectEngine.encodeCache(enhanced) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        }
    }

    private func refreshLocalAuditSnapshot() {
        let refreshed = RetentionAiArchitectEngine.auditLocally(policies: activePolicies, localeCode: localeCode, isDemoFallback: isDemoActive)
        auditReport = refreshed
        onAuditUpdated(refreshed)
    }

    // MARK: - Small UI Helpers

    private func keyValueChip(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            Text(value).plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2).padding(.vertical, PlumeMetrics.space1 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func metricBox(label: String, value: String, tint: Color) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 2) {
            Text(label).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
            Text(value).plumeFont(PlumeTypography.cardTitle).foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func severityColor(_ severity: RetentionAiRiskSeverity) -> Color {
        switch severity {
        case .safe: palette.accentSuccess
        case .caution: palette.accentWarning
        case .highRisk: palette.accentDanger
        }
    }

    private func severitySoftColor(_ severity: RetentionAiRiskSeverity) -> Color {
        switch severity {
        case .safe: palette.accentSuccessSoft
        case .caution: palette.accentWarningSoft
        case .highRisk: palette.accentDangerSoft
        }
    }

    private func pillBadge(_ text: String, tint: Color, background: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(tint)
            .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(background)).fixedSize(horizontal: true, vertical: false)
    }
}
