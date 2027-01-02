import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Collapsible Plume Atelier side drawer inside `TranslationGlossarySheetView` providing:
/// 1) Context-aware Mailbox Term Miner (`Current Email` / `Recent Mailbox`),
/// 2) Natural-language Domain Glossary Pack generator,
/// 3) Deterministic + AI Conflict & Hygiene Auditor with 1-click Auto-Fix.
package struct GlossaryAiArchitectDrawerView: View {
    package let localeCode: String
    package let isAiEnabled: Bool
    package let isDemoActive: Bool
    package let hasMailboxContext: Bool
    package let entriesCount: Int

    @Binding package var activeTab: GlossaryArchitectTab
    @Binding package var miningScope: GlossaryMiningScope
    @Binding package var targetLanguage: TranslationTargetLanguage
    @Binding package var domainBrief: String
    @Binding package var selectedCandidateIds: Set<String>

    package let miningResult: GlossaryMiningResult?
    package let domainPackResult: GlossaryMiningResult?
    package let auditReport: GlossaryAuditReport?
    package let isRunningMine: Bool
    package let isRunningPack: Bool
    package let isRunningAudit: Bool
    package let errorMessage: String?

    package let onMineTerms: (_ forceRefresh: Bool) -> Void
    package let onGenerateDomainPack: (_ forceRefresh: Bool) -> Void
    package let onRunAudit: (_ withAi: Bool) -> Void
    package let onImportCandidate: (GlossaryTermCandidate) -> Void
    package let onImportSelected: ([GlossaryTermCandidate]) -> Void
    package let onAutoFixIssue: (GlossaryAuditIssue) -> Void
    package let onAutoFixAll: () -> Void
    package let onOpenAiSettings: () -> Void
    package let onClose: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        localeCode: String, isAiEnabled: Bool, isDemoActive: Bool, hasMailboxContext: Bool, entriesCount: Int,
        activeTab: Binding<GlossaryArchitectTab>, miningScope: Binding<GlossaryMiningScope>,
        targetLanguage: Binding<TranslationTargetLanguage>, domainBrief: Binding<String>,
        selectedCandidateIds: Binding<Set<String>>,
        miningResult: GlossaryMiningResult?, domainPackResult: GlossaryMiningResult?, auditReport: GlossaryAuditReport?,
        isRunningMine: Bool, isRunningPack: Bool, isRunningAudit: Bool, errorMessage: String?,
        onMineTerms: @escaping (_ forceRefresh: Bool) -> Void,
        onGenerateDomainPack: @escaping (_ forceRefresh: Bool) -> Void,
        onRunAudit: @escaping (_ withAi: Bool) -> Void,
        onImportCandidate: @escaping (GlossaryTermCandidate) -> Void,
        onImportSelected: @escaping ([GlossaryTermCandidate]) -> Void,
        onAutoFixIssue: @escaping (GlossaryAuditIssue) -> Void,
        onAutoFixAll: @escaping () -> Void,
        onOpenAiSettings: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.localeCode = localeCode
        self.isAiEnabled = isAiEnabled
        self.isDemoActive = isDemoActive
        self.hasMailboxContext = hasMailboxContext
        self.entriesCount = entriesCount
        self._activeTab = activeTab
        self._miningScope = miningScope
        self._targetLanguage = targetLanguage
        self._domainBrief = domainBrief
        self._selectedCandidateIds = selectedCandidateIds
        self.miningResult = miningResult
        self.domainPackResult = domainPackResult
        self.auditReport = auditReport
        self.isRunningMine = isRunningMine
        self.isRunningPack = isRunningPack
        self.isRunningAudit = isRunningAudit
        self.errorMessage = errorMessage
        self.onMineTerms = onMineTerms
        self.onGenerateDomainPack = onGenerateDomainPack
        self.onRunAudit = onRunAudit
        self.onImportCandidate = onImportCandidate
        self.onImportSelected = onImportSelected
        self.onAutoFixIssue = onAutoFixIssue
        self.onAutoFixAll = onAutoFixAll
        self.onOpenAiSettings = onOpenAiSettings
        self.onClose = onClose
    }

    private func s(_ key: String) -> String { GlossaryAiL10n.string(key, localeCode: localeCode) }
    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: GlossaryAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            drawerHeader
            Divider().overlay(palette.borderSubtle)
            tabPickerRow
            Divider().overlay(palette.borderSubtle)
            if !isAiEnabled && !isDemoActive {
                aiDisabledBanner
                Divider().overlay(palette.borderSubtle)
            }
            if let errorMessage, !errorMessage.isEmpty {
                errorBanner(errorMessage)
                Divider().overlay(palette.borderSubtle)
            }
            switch activeTab {
            case .mine: mineTabContent
            case .domainPack: domainPackTabContent
            case .audit: auditTabContent
            }
        }
        .frame(width: 368)
        .frame(maxHeight: .infinity)
        .background(palette.surfaceCard)
    }

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentAi)
            Text(s("glossary_ai.drawer.title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
            if let mode = currentTabSourceMode {
                Text(mode.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(mode == .ai ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(mode == .ai ? palette.accentAiSoft : palette.surfaceSubtle))
            }
            Spacer(minLength: 4)
            targetLanguageMenu
            PlumeIconButton(systemImage: "xmark", size: 22, iconSize: 9.5, helpText: s("glossary_ai.drawer.close"), accessibilityLabelText: s("glossary_ai.drawer.close")) { onClose() }
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 10)
    }

    private var currentTabSourceMode: GlossaryAiSourceMode? {
        switch activeTab {
        case .mine: miningResult?.sourceMode
        case .domainPack: domainPackResult?.sourceMode
        case .audit: auditReport?.sourceMode
        }
    }

    private var targetLanguageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button { targetLanguage = lang } label: {
                    HStack { Text(lang.nativeName); if lang == targetLanguage { Image(systemName: "checkmark") } }
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "globe").font(.system(size: 10, weight: .medium))
                Text(targetLanguage.nativeName).font(.system(size: 10.5, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 7).padding(.vertical, 3.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
        }
        .menuStyle(.borderlessButton).fixedSize()
    }

    private var tabPickerRow: some View {
        HStack(spacing: 4) {
            ForEach(GlossaryArchitectTab.allCases) { tab in
                let isSelected = activeTab == tab
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeTab = tab }
                    if tab == .audit && auditReport == nil && entriesCount > 0 { onRunAudit(false) }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: tab.systemImage).font(.system(size: 10.5, weight: .semibold))
                        Text(tab.localizedTitle(localeCode: localeCode)).font(.system(size: 11, weight: isSelected ? .semibold : .medium)).lineLimit(1)
                    }
                    .foregroundStyle(isSelected ? palette.inkOnAccent : palette.inkSecondary)
                    .frame(maxWidth: .infinity).padding(.vertical, 5.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.accentAi : Color.clear))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4).background(palette.canvasDetail)
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentWarning)
            Text(s("glossary_ai.disabled.banner")).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).lineLimit(2)
            Spacer(minLength: 4)
            PlumeSubtlePillButton(title: s("glossary_ai.disabled.open_settings"), prominentTint: palette.accentPrimary, horizontalPadding: 8) { onOpenAiSettings() }
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 8).background(palette.accentWarningSoft.opacity(0.6))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(palette.accentDanger)
            Text(message).font(.system(size: 10.5)).foregroundStyle(palette.inkPrimary).lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 7).background(palette.accentDangerSoft)
    }

    // MARK: - Tab 1: Term Miner

    private var mineTabContent: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(s("glossary_ai.scope.label")).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
                    HStack(spacing: 2) {
                        ForEach(GlossaryMiningScope.allCases) { scope in
                            let selected = miningScope == scope
                            Button { miningScope = scope } label: {
                                Text(scope.localizedTitle(localeCode: localeCode))
                                    .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                                    .padding(.horizontal, 8).padding(.vertical, 3.5)
                                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(selected ? palette.surfaceCardElevated : Color.clear))
                            }.buttonStyle(.plain)
                        }
                    }
                    .padding(2).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    Spacer()
                }
                HStack(spacing: 6) {
                    PlumeSubtlePillButton(
                        title: (isAiEnabled || isDemoActive) ? s("glossary_ai.mine.cta_ai") : s("glossary_ai.mine.cta_local"),
                        systemImage: "text.magnifyingglass",
                        prominentTint: palette.accentAi,
                        isLoading: isRunningMine,
                        isDisabled: !hasMailboxContext && !isDemoActive
                    ) { onMineTerms(false) }
                    if miningResult != nil {
                        PlumeIconButton(systemImage: "arrow.clockwise", isDisabled: isRunningMine, size: 26, iconSize: 11, helpText: s("glossary_ai.mine.refresh_help")) { onMineTerms(true) }
                    }
                    Spacer()
                }
                if !hasMailboxContext && !isDemoActive {
                    Text(s("glossary_ai.mine.no_context")).font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary)
                }
            }
            .padding(PlumeMetrics.space3).background(palette.canvasDetail.opacity(0.6))
            Divider().overlay(palette.borderSubtle)
            if let result = miningResult, !result.candidates.isEmpty {
                candidateListSection(result)
            } else {
                emptyDrawerPlaceholder(icon: "text.magnifyingglass", title: s("glossary_ai.mine.empty_title"), subtitle: s("glossary_ai.mine.empty_subtitle"))
            }
        }
    }

    // MARK: - Tab 2: Domain Pack Generator

    private var domainPackTabContent: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(s("glossary_ai.pack.prompt_label")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkSecondary)
                TextField(s("glossary_ai.pack.prompt_placeholder"), text: $domainBrief, axis: .vertical)
                    .textFieldStyle(.plain).font(.system(size: 11.5)).foregroundStyle(palette.inkPrimary).lineLimit(2...4)
                    .padding(8).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                VStack(alignment: .leading, spacing: 4) {
                    Text(s("glossary_ai.pack.presets_label")).font(.system(size: 10, weight: .medium)).foregroundStyle(palette.inkTertiary)
                    PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                        ForEach(GlossaryAiEngine.domainPresetBriefs) { preset in
                            Button { domainBrief = preset.localizedBrief(localeCode: localeCode) } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: preset.systemImage).font(.system(size: 9.5, weight: .semibold))
                                    Text(preset.localizedTitle(localeCode: localeCode)).font(.system(size: 10, weight: .medium))
                                }
                                .foregroundStyle(palette.inkPrimary)
                                .padding(.horizontal, 8).padding(.vertical, 3.5)
                                .background(Capsule().fill(palette.surfaceSubtle))
                                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                            }.buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                        }
                    }
                }
                HStack {
                    let canRun = !domainBrief.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    PlumeSubtlePillButton(
                        title: s("glossary_ai.pack.cta"), systemImage: "wand.and.stars",
                        prominentTint: palette.accentAi, isLoading: isRunningPack,
                        isDisabled: !canRun || (!isAiEnabled && !isDemoActive)
                    ) { onGenerateDomainPack(false) }
                    Spacer()
                }
            }
            .padding(PlumeMetrics.space3).background(palette.canvasDetail.opacity(0.6))
            Divider().overlay(palette.borderSubtle)
            if let result = domainPackResult, !result.candidates.isEmpty {
                candidateListSection(result)
            } else {
                emptyDrawerPlaceholder(icon: "wand.and.stars", title: s("glossary_ai.pack.empty_title"), subtitle: s("glossary_ai.pack.empty_subtitle"))
            }
        }
    }

    // MARK: - Candidate List & Batch Import

    private func candidateListSection(_ result: GlossaryMiningResult) -> some View {
        let importable = result.candidates.filter { !$0.alreadyInGlossary }
        let selectedCandidates = result.candidates.filter { selectedCandidateIds.contains($0.id) }
        return VStack(spacing: 0) {
            if !result.summaryNote.isEmpty {
                Text(result.summaryNote).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 7).background(palette.surfaceSubtle.opacity(0.5))
                Divider().overlay(palette.borderSubtle)
            }
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(result.candidates) { candidate in candidateRow(candidate) }
                }.padding(PlumeMetrics.space3)
            }.frame(maxHeight: .infinity)
            Divider().overlay(palette.borderSubtle)
            HStack(spacing: 8) {
                Button { selectedCandidateIds.formUnion(importable.map(\.id)) } label: {
                    Text(s("glossary_ai.candidates.select_all")).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkSecondary)
                }.buttonStyle(.plain).disabled(importable.isEmpty)
                Button { selectedCandidateIds.subtract(result.candidates.map(\.id)) } label: {
                    Text(s("glossary_ai.candidates.clear_sel")).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
                }.buttonStyle(.plain).disabled(selectedCandidates.isEmpty)
                Spacer()
                PlumeSubtlePillButton(
                    title: sf("glossary_ai.candidates.import_selected", Int64(selectedCandidates.count)),
                    systemImage: "square.and.arrow.down", prominentTint: palette.accentPrimary,
                    isDisabled: selectedCandidates.isEmpty
                ) { onImportSelected(selectedCandidates) }
            }
            .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 8).background(palette.surfaceCard)
        }
    }

    private func candidateRow(_ candidate: GlossaryTermCandidate) -> some View {
        let isSelected = selectedCandidateIds.contains(candidate.id)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Button {
                    if isSelected { selectedCandidateIds.remove(candidate.id) } else { selectedCandidateIds.insert(candidate.id) }
                } label: {
                    Image(systemName: isSelected ? "checkmark.square.fill" : "square").font(.system(size: 13))
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkTertiary)
                }.buttonStyle(.plain)
                Text(candidate.source).font(.system(size: 11.5, weight: .semibold, design: .monospaced)).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Spacer(minLength: 4)
                if candidate.alreadyInGlossary {
                    Text(s("glossary_ai.candidates.already_added")).font(.system(size: 9.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(palette.surfaceSubtle))
                } else {
                    Button { onImportCandidate(candidate) } label: {
                        Text(s("glossary_ai.candidates.add_one")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(palette.accentPrimarySoft))
                    }.buttonStyle(PlumePressButtonStyle(pressedScale: 0.95))
                }
            }
            HStack(spacing: 5) {
                if candidate.effectivePreserveOriginal {
                    Text(s("glossary_ai.candidates.keep_badge")).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 6).padding(.vertical, 1.5).background(Capsule().fill(palette.accentPrimarySoft))
                } else {
                    Text("→ \(candidate.suggestedTarget)").font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.accentAi).lineLimit(1)
                }
                Text(candidate.category.localizedTitle(localeCode: localeCode)).font(.system(size: 9.5)).foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 5.5).padding(.vertical, 1.5).background(Capsule().fill(palette.surfaceSubtle))
                if candidate.occurrenceCount > 1 {
                    Text(sf("glossary_ai.candidates.occurrences", Int64(candidate.occurrenceCount))).font(.system(size: 9.5).monospacedDigit()).foregroundStyle(palette.inkTertiary)
                }
            }
            if !candidate.rationale.isEmpty {
                Text(candidate.rationale).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).lineLimit(2)
            }
        }
        .padding(9).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 3: Conflict & Hygiene Audit

    private var auditTabContent: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    PlumeSubtlePillButton(
                        title: s("glossary_ai.audit.run_cta"), systemImage: "checklist.checked",
                        prominentTint: palette.accentPrimary, isLoading: isRunningAudit, isDisabled: entriesCount == 0
                    ) { onRunAudit(false) }
                    if isAiEnabled && entriesCount > 0 {
                        PlumeSubtlePillButton(title: s("glossary_ai.audit.ai_enrich"), systemImage: "sparkles", isLoading: isRunningAudit) { onRunAudit(true) }
                    }
                    Spacer()
                    if let report = auditReport {
                        let scoreColor = report.healthScore >= 85 ? palette.accentSuccess : (report.healthScore >= 60 ? palette.accentWarning : palette.accentDanger)
                        Text(sf("glossary_ai.audit.health_label", Int64(report.healthScore)))
                            .font(.system(size: 10.5, weight: .bold).monospacedDigit()).foregroundStyle(scoreColor)
                            .padding(.horizontal, 8).padding(.vertical, 3.5).background(Capsule().fill(scoreColor.opacity(0.14)))
                    }
                }
                if let report = auditReport {
                    HStack {
                        Text(report.summary).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).lineLimit(2)
                        Spacer()
                        if report.autoFixableCount > 0 {
                            PlumeSubtlePillButton(
                                title: sf("glossary_ai.audit.autofix_all", Int64(report.autoFixableCount)),
                                systemImage: "wrench.and.screwdriver", prominentTint: palette.accentAi, horizontalPadding: 9
                            ) { onAutoFixAll() }
                        }
                    }
                }
            }
            .padding(PlumeMetrics.space3).background(palette.canvasDetail.opacity(0.6))
            Divider().overlay(palette.borderSubtle)
            if entriesCount == 0 {
                emptyDrawerPlaceholder(icon: "checklist", title: s("glossary_ai.audit.empty_entries"), subtitle: "")
            } else if let report = auditReport {
                if report.issues.isEmpty {
                    emptyDrawerPlaceholder(icon: "checkmark.seal.fill", title: s("glossary_ai.audit.clean_title"), subtitle: s("glossary_ai.audit.clean_subtitle"), tint: palette.accentSuccess)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 7) {
                            ForEach(report.issues) { issue in auditIssueRow(issue) }
                        }.padding(PlumeMetrics.space3)
                    }.frame(maxHeight: .infinity)
                }
            } else {
                emptyDrawerPlaceholder(icon: "checklist.checked", title: s("glossary_ai.audit.run_cta"), subtitle: s("glossary_ai.audit.clean_subtitle"))
            }
        }
    }

    private func auditIssueRow(_ issue: GlossaryAuditIssue) -> some View {
        let sevColor: Color = switch issue.severity {
        case .critical: palette.accentDanger
        case .warning: palette.accentWarning
        case .info: palette.accentPrimary
        }
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: issue.severity.systemImage).font(.system(size: 11)).foregroundStyle(sevColor)
                Text(issue.kind.localizedTitle(localeCode: localeCode)).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkPrimary)
                Spacer()
                if issue.canAutoFix {
                    Button { onAutoFixIssue(issue) } label: {
                        Text(s("glossary_ai.audit.autofix_one")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(palette.accentAiSoft))
                    }.buttonStyle(PlumePressButtonStyle(pressedScale: 0.95))
                }
            }
            if !issue.affectedTerms.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 4, verticalSpacing: 4) {
                    ForEach(issue.affectedTerms, id: \.self) { term in
                        Text(term).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 6).padding(.vertical, 1.5).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                    }
                }
            }
            Text(issue.explanation).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary)
            if !issue.suggestedFixSummary.isEmpty {
                Text(issue.suggestedFixSummary).font(.system(size: 10)).foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(9).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(sevColor.opacity(0.32), lineWidth: 1))
    }

    private func emptyDrawerPlaceholder(icon: String, title: String, subtitle: String, tint: Color? = nil) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 24, weight: .light)).foregroundStyle(tint ?? palette.inkTertiary)
            Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).multilineTextAlignment(.center)
            if !subtitle.isEmpty {
                Text(subtitle).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space5)
    }
}
