import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// 840×600 AI Multilingual FTS5 Search Recall & Cross-Language Index Doctor Studio.
package struct SearchIndexAiDoctorSheetView: View {
    @Bindable package var store: AppStore
    package let initialReport: SearchIndexHealthReport
    package let initialDiagnosis: SearchIndexAiDiagnosisReport?
    package let initialTab: SearchIndexAiStudioTab
    package let onRunMaintenance: (SearchIndexAction) async -> SearchIndexHealthReport?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedTab: SearchIndexAiStudioTab
    @State private var currentReport: SearchIndexHealthReport
    @State private var diagnosis: SearchIndexAiDiagnosisReport
    @State private var isAnalyzingDiagnosis = false
    @State private var activeMaintenanceAction: SearchIndexAction?
    @State private var maintenanceFeedback: String?

    @State private var intentText: String
    @State private var selectedPresetId: String = SearchIndexAiQueryPreset.presets.first?.id ?? "invoice_receipt"
    @State private var queryPack: SearchIndexAiQueryPack?
    @State private var editableCompiledQuery: String = ""
    @State private var isCompilingQuery = false
    @State private var copiedQuery = false
    @State private var copiedBrief = false
    @State private var diagnosisTask: Task<Void, Never>?
    @State private var queryTask: Task<Void, Never>?

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var activeGlossary: [TranslationGlossaryEntry] { TranslationGlossaryStore.shared.entries }
    private var liveFactGuard: SearchIndexAiFactGuardReport {
        SearchIndexAiDoctorEngine.verifyFactGuard(intent: intentText, compiledQuery: editableCompiledQuery, localeCode: localeCode)
    }

    package init(
        store: AppStore,
        report: SearchIndexHealthReport,
        initialDiagnosis: SearchIndexAiDiagnosisReport? = nil,
        initialTab: SearchIndexAiStudioTab = .diagnosis,
        onRunMaintenance: @escaping (SearchIndexAction) async -> SearchIndexHealthReport?
    ) {
        self.store = store
        self.initialReport = report
        self.initialDiagnosis = initialDiagnosis
        self.initialTab = initialTab
        self.onRunMaintenance = onRunMaintenance

        let locale = store.effectiveLocaleCode
        let localDiag = initialDiagnosis ?? SearchIndexAiDoctorEngine.diagnoseLocally(
            report: report, localeCode: locale, isDemo: store.isDemoMode || store.launchDemoMode
        )
        _selectedTab = State(initialValue: initialTab)
        _currentReport = State(initialValue: report)
        _diagnosis = State(initialValue: localDiag)
        _intentText = State(initialValue: SearchIndexAiQueryPreset.presets.first?.intent(localeCode: locale) ?? "")
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            tabBar
            Divider().overlay(palette.borderSubtle)

            if !isAiLive && !isDemoActive {
                aiDisabledStrip
                Divider().overlay(palette.borderSubtle)
            }

            tabContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvasDetail)
        }
        .frame(width: 840, height: 600)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task {
            if isAiLive && !isDemoActive && initialDiagnosis == nil { scheduleDiagnosis(forceRefresh: false) }
            if queryPack == nil { scheduleCompileQuery(forceRefresh: false) }
        }
        .onDisappear {
            diagnosisTask?.cancel()
            queryTask?.cancel()
        }
    }

    // MARK: - Header & Tab Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(l("fts_ai.studio.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    scoreBadge(diagnosis.recallScore, severity: diagnosis.overallSeverity)
                    cjkBadge(diagnosis.cjkRecallGrade)
                }
                Text(l("fts_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeSubtlePillButton(
                title: l("fts_ai.studio.refresh_ai"),
                systemImage: "arrow.clockwise",
                horizontalPadding: 9,
                isLoading: isAnalyzingDiagnosis
            ) {
                scheduleDiagnosis(forceRefresh: true)
            }
            .fixedSize(horizontal: true, vertical: false)

            Button(l("fts_ai.studio.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(SearchIndexAiStudioTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedTab = tab }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.symbolName).font(.system(size: 11.5, weight: .semibold))
                        Text(tab.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                    }
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.accentAiSoft : Color.clear))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.accentAi.opacity(0.36) : Color.clear, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard)
    }

    private var aiDisabledStrip: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentAi)
            Text(l("fts_ai.studio.ai_off_banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
            Spacer(minLength: PlumeMetrics.space2)
            Button(l("fts_ai.studio.open_settings")) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.accentAiSoft)
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .diagnosis: diagnosisTabView
        case .queryLab: queryLabTabView
        case .auditExport: auditExportTabView
        }
    }

    // MARK: - Tab 1: Multilingual Index & Tokenizer Diagnosis

    private var diagnosisTabView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                if let maintenanceFeedback {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(palette.accentSuccess)
                        Text(maintenanceFeedback).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentSuccessSoft))
                }

                SettingsSectionCard(title: l("fts_ai.diag.summary_title")) {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                            bilingualBox(label: l("fts_ai.diag.bilingual_zh_label"), summary: diagnosis.executiveSummaryZh, subNote: diagnosis.tokenizerProfileZh)
                            bilingualBox(label: l("fts_ai.diag.bilingual_en_label"), summary: diagnosis.executiveSummaryEn, subNote: diagnosis.tokenizerProfileEn)
                        }

                        if !diagnosis.recommendedMaintenanceSequence.isEmpty {
                            SettingsRowDivider()
                            HStack(spacing: PlumeMetrics.space2) {
                                Text(l("fts_ai.diag.sequence_title"))
                                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                                Spacer(minLength: PlumeMetrics.space2)
                                ForEach(diagnosis.recommendedMaintenanceSequence) { action in
                                    maintenanceActionButton(action, variant: action == .rebuild ? .primary : .secondary)
                                }
                            }
                        }
                    }
                }

                SettingsSectionCard(title: l("fts_ai.diag.findings_title")) {
                    VStack(spacing: PlumeMetrics.space2) {
                        ForEach(diagnosis.findings) { findingRow($0) }
                    }
                }

                SettingsSectionCard(title: l("fts_ai.diag.accounts_title")) {
                    if currentReport.accounts.isEmpty {
                        Text(SearchIndexHealthL10n.string("fts_health.accounts.empty", localeCode: localeCode))
                            .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkTertiary)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(currentReport.accounts.enumerated()), id: \.element.id) { idx, acct in
                                if idx > 0 { SettingsRowDivider() }
                                accountBlindSpotRow(acct)
                            }
                        }
                    }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func bilingualBox(label: String, summary: String, subNote: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.accentAi)
            Text(summary).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
            Text(subNote).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func findingRow(_ finding: SearchIndexAiFinding) -> some View {
        let tint = severityColor(finding.severity)
        let soft = severitySoftFill(finding.severity)
        return HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: finding.severity.symbolName).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(tint).padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(finding.title(localeCode: localeCode)).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(finding.detail(localeCode: localeCode)).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: PlumeMetrics.space2)
            if let action = finding.recommendedAction {
                maintenanceActionButton(action, variant: .secondary).fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(10)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(soft))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(tint.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1))
    }

    private func maintenanceActionButton(_ action: SearchIndexAction, variant: SettingsActionButtonStyle.Variant) -> some View {
        Button {
            Task { await triggerMaintenance(action) }
        } label: {
            HStack(spacing: 4) {
                if activeMaintenanceAction == action { ProgressView().controlSize(.mini) }
                Text(lf("fts_ai.diag.run_action", action.label(localeCode: localeCode)))
            }
        }
        .buttonStyle(SettingsActionButtonStyle(variant: variant, compact: true))
        .disabled(activeMaintenanceAction != nil)
    }

    private func accountBlindSpotRow(_ acct: AccountIndexCoverage) -> some View {
        let uncached = acct.messageCount > acct.bodyCachedCount ? acct.messageCount - acct.bodyCachedCount : 0
        let hasGap = acct.missingCount > 0 || uncached > 0
        return HStack(spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 2) {
                Text(acct.displayName).plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
                Text(hasGap ? lf("fts_ai.diag.accounts_blindspot", Int64(acct.missingCount), Int64(uncached)) : l("fts_ai.diag.accounts_ready"))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(hasGap ? palette.accentWarning : palette.inkSecondary)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Text(SearchIndexHealthReport.formattedCoveragePct(acct.coveragePct))
                .plumeFont(PlumeTypography.badgeCount)
                .foregroundStyle(hasGap ? palette.accentWarning : palette.accentSuccess)
                .monospacedDigit()
        }
        .padding(.vertical, 6)
    }

    // MARK: - Tab 2: Cross-Language Query & Synonym Lab

    private var queryLabTabView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                SettingsSectionCard(
                    title: l("fts_ai.lab.presets_title"),
                    headerAccessory: {
                        if TranslationGlossaryStore.shared.enabledCount > 0 {
                            Text(lf("fts_ai.lab.glossary_locked", Int64(TranslationGlossaryStore.shared.enabledCount)))
                                .plumeFont(PlumeTypography.badgeCount).foregroundStyle(palette.accentAi)
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Capsule(style: .continuous).fill(palette.accentAiSoft))
                        }
                    }
                ) {
                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(SearchIndexAiQueryPreset.presets) { preset in
                            let selected = selectedPresetId == preset.id
                            Button {
                                selectedPresetId = preset.id
                                intentText = preset.intent(localeCode: localeCode)
                                scheduleCompileQuery(forceRefresh: false)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: preset.symbolName).font(.system(size: 10.5, weight: .semibold))
                                    Text(preset.title(localeCode: localeCode))
                                        .plumeFont(PlumeTypography.caption).fontWeight(selected ? .semibold : .medium)
                                }
                                .foregroundStyle(selected ? palette.accentAi : palette.inkPrimary)
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(selected ? palette.accentAiSoft : palette.surfaceSubtle))
                                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(selected ? palette.accentAi.opacity(0.38) : palette.borderSubtle, lineWidth: 1))
                            }
                            .buttonStyle(PlumePressButtonStyle())
                        }
                    }
                }

                SettingsSectionCard(title: l("fts_ai.lab.intent_title")) {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        TextEditor(text: $intentText)
                            .font(.system(size: 12.5)).foregroundStyle(palette.inkPrimary)
                            .scrollContentBackground(.hidden).padding(6).frame(height: 62)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                        HStack(spacing: PlumeMetrics.space2) {
                            Text(l("fts_ai.lab.intent_placeholder")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
                            Spacer(minLength: PlumeMetrics.space2)
                            Button { scheduleCompileQuery(forceRefresh: true) } label: {
                                HStack(spacing: 5) {
                                    if isCompilingQuery { ProgressView().controlSize(.mini); Text(l("fts_ai.lab.compiling")) }
                                    else { Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)); Text(l("fts_ai.lab.compile_button")) }
                                }
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                            .disabled(intentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isCompilingQuery)
                        }
                    }
                }

                if let queryPack {
                    compiledQueryOutputCard(queryPack)
                } else {
                    Text(l("fts_ai.lab.empty_state")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkTertiary).padding(.vertical, 12)
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func compiledQueryOutputCard(_ pack: SearchIndexAiQueryPack) -> some View {
        SettingsSectionCard(title: l("fts_ai.lab.compiled_title"), headerAccessory: { factGuardPill(liveFactGuard) }) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                TextField("", text: $editableCompiledQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderStrong, lineWidth: 1))

                if !liveFactGuard.warnings.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentWarning)
                        Text(lf("fts_ai.guard.warning", liveFactGuard.warnings.joined(separator: " · ")))
                            .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                    }
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
                }

                HStack(spacing: PlumeMetrics.space2) {
                    Button { copyCompiledQuery() } label: {
                        HStack(spacing: 4) {
                            Image(systemName: copiedQuery ? "checkmark" : "doc.on.doc").font(.system(size: 11, weight: .semibold))
                            Text(l(copiedQuery ? "fts_ai.lab.copied_query" : "fts_ai.lab.copy_query"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(editableCompiledQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button { applyCompiledQueryToMailboxSearch() } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .semibold))
                            Text(l("fts_ai.lab.apply_search"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(editableCompiledQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Spacer(minLength: PlumeMetrics.space2)
                    Text(pack.reasoningSummary).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
                }

                SettingsRowDivider()
                keywordChipsGroup(title: l("fts_ai.lab.keywords_zh_title"), terms: pack.primaryKeywordsZh, tint: palette.accentPrimary)
                keywordChipsGroup(title: l("fts_ai.lab.keywords_en_title"), terms: pack.primaryKeywordsEn, tint: palette.accentAi)
                keywordChipsGroup(title: l("fts_ai.lab.cjk_fallback_title"), terms: pack.cjkFallbackTerms, tint: palette.accentSuccess)

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("fts_ai.lab.explanation_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Text(pack.explanation(localeCode: localeCode)).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func keywordChipsGroup(title: String, terms: [String], tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
                ForEach(terms, id: \.self) { term in
                    Button { appendTokenToQuery(term) } label: {
                        Text("+ \(term)")
                            .plumeFont(PlumeTypography.caption).foregroundStyle(tint)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule(style: .continuous).fill(tint.opacity(palette.isDark ? 0.16 : 0.11)))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                }
            }
        }
    }

    // MARK: - Tab 3: Bilingual Index Audit Export

    private var auditExportTabView: some View {
        let markdown = SearchIndexAiDoctorEngine.exportBilingualDiagnosticBrief(report: currentReport, diagnosis: diagnosis, localeCode: localeCode)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("fts_ai.export.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(l("fts_ai.export.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                Spacer(minLength: PlumeMetrics.space2)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(markdown, forType: .string)
                    store.showActionToast(l("fts_ai.export.toast_copied"))
                    copiedBrief = true
                    Task { try? await Task.sleep(nanoseconds: 1_800_000_000); copiedBrief = false }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: copiedBrief ? "checkmark" : "doc.on.doc").font(.system(size: 11, weight: .semibold))
                        Text(l(copiedBrief ? "fts_ai.export.copied_brief" : "fts_ai.export.copy_brief"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }

            ScrollView {
                Text(markdown)
                    .font(.system(size: 11.5, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .padding(PlumeMetrics.space4)
    }

    // MARK: - Async Orchestration

    private func scheduleDiagnosis(forceRefresh: Bool) {
        diagnosisTask?.cancel()
        diagnosisTask = Task { await runDiagnosis(forceRefresh: forceRefresh) }
    }

    private func runDiagnosis(forceRefresh: Bool) async {
        let localBaseline = SearchIndexAiDoctorEngine.diagnoseLocally(report: currentReport, localeCode: localeCode, isDemo: isDemoActive)
        let cacheKey = SearchIndexAiDoctorEngine.diagnosisCacheKey(report: currentReport, glossary: activeGlossary, outputLocale: localeCode)

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = SearchIndexAiDoctorEngine.decodeDiagnosisCache(from: cachedJson),
           !(isAiLive && !isDemoActive && cached.isDemoFallback) {
            diagnosis = cached
            return
        }

        if isDemoActive || !isAiLive {
            diagnosis = localBaseline
            if let encoded = SearchIndexAiDoctorEngine.encodeDiagnosisCache(localBaseline) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return
        }

        isAnalyzingDiagnosis = true
        defer { isAnalyzingDiagnosis = false }
        let prompt = SearchIndexAiDoctorEngine.buildDiagnosisPrompt(report: currentReport, localReport: localBaseline, glossary: activeGlossary, outputLocale: localeCode)
        let langCode = TranslationTargetLanguage.from(code: localeCode).aiLanguageCode
        do {
            let res = try await store.client.aiCompleteText(
                system: "FTS5 Multilingual Index Diagnosis",
                prompt: prompt,
                scenario: "analysis",
                outputLanguage: langCode,
                responseFormat: "json",
                glossary: SearchIndexAiDoctorEngine.glossaryParams(from: activeGlossary)
            )
            guard !Task.isCancelled else { return }
            let parsed = SearchIndexAiDoctorEngine.parseDiagnosisResponse(res.text, report: currentReport, localFallback: localBaseline)
            diagnosis = parsed
            if let encoded = SearchIndexAiDoctorEngine.encodeDiagnosisCache(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            diagnosis = localBaseline
        }
    }

    private func scheduleCompileQuery(forceRefresh: Bool) {
        queryTask?.cancel()
        queryTask = Task { await compileQueryPack(forceRefresh: forceRefresh) }
    }

    private func compileQueryPack(forceRefresh: Bool) async {
        let trimmed = intentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let fallback = SearchIndexAiDoctorEngine.demoQueryPack(intent: trimmed, tokenizer: currentReport.tokenizer, glossary: activeGlossary, isDemo: isDemoActive, localeCode: localeCode)
        let cacheKey = SearchIndexAiDoctorEngine.queryCacheKey(intent: trimmed, tokenizer: currentReport.tokenizer, glossary: activeGlossary, outputLocale: localeCode)

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = SearchIndexAiDoctorEngine.decodeQueryPackCache(from: cachedJson),
           !(isAiLive && !isDemoActive && cached.isDemoFallback) {
            queryPack = cached
            editableCompiledQuery = cached.compiledQuery
            return
        }

        if isDemoActive || !isAiLive {
            queryPack = fallback
            editableCompiledQuery = fallback.compiledQuery
            if let encoded = SearchIndexAiDoctorEngine.encodeQueryPackCache(fallback) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return
        }

        isCompilingQuery = true
        defer { isCompilingQuery = false }
        let prompt = SearchIndexAiDoctorEngine.buildQueryPackPrompt(intent: trimmed, tokenizer: currentReport.tokenizer, glossary: activeGlossary, outputLocale: localeCode)
        let langCode = TranslationTargetLanguage.from(code: localeCode).aiLanguageCode
        do {
            let res = try await store.client.aiCompleteText(
                system: "FTS5 Cross-Language Query Pack",
                prompt: prompt,
                scenario: "analysis",
                outputLanguage: langCode,
                responseFormat: "json",
                glossary: SearchIndexAiDoctorEngine.glossaryParams(from: activeGlossary)
            )
            guard !Task.isCancelled else { return }
            let parsed = SearchIndexAiDoctorEngine.parseQueryPackResponse(res.text, intent: trimmed, tokenizer: currentReport.tokenizer, fallback: fallback, localeCode: localeCode)
            queryPack = parsed
            editableCompiledQuery = parsed.compiledQuery
            if let encoded = SearchIndexAiDoctorEngine.encodeQueryPackCache(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            queryPack = fallback
            editableCompiledQuery = fallback.compiledQuery
        }
    }

    private func triggerMaintenance(_ action: SearchIndexAction) async {
        guard activeMaintenanceAction == nil else { return }
        activeMaintenanceAction = action
        defer { activeMaintenanceAction = nil }
        if let updated = await onRunMaintenance(action) {
            currentReport = updated
            diagnosis = SearchIndexAiDoctorEngine.diagnoseLocally(report: updated, localeCode: localeCode, isDemo: isDemoActive)
            maintenanceFeedback = "\(action.label(localeCode: localeCode)) · \(l("fts_ai.diag.action_done"))"
        }
    }

    private func appendTokenToQuery(_ token: String) {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !editableCompiledQuery.localizedCaseInsensitiveContains(trimmed) else { return }
        editableCompiledQuery = editableCompiledQuery.isEmpty ? trimmed : "\(editableCompiledQuery) \(trimmed)"
    }

    private func copyCompiledQuery() {
        let q = editableCompiledQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        store.copyWithToast(value: q, label: l("fts_ai.lab.toast_copied"))
        copiedQuery = true
        Task { try? await Task.sleep(nanoseconds: 1_800_000_000); copiedQuery = false }
    }

    private func applyCompiledQueryToMailboxSearch() {
        let q = editableCompiledQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        store.activeSavedSearchId = nil
        if store.selection != .smart(.unifiedInbox) {
            store.suppressNextSelectionReload = true
            store.selection = .smart(.unifiedInbox)
        }
        store.inboxTriageFilter = .all
        store.unreadOnly = false
        store.remoteSearch = false
        store.searchText = q
        Task { await store.loadMessages() }
        openWindow(id: "main")
        store.showActionToast(l("fts_ai.lab.toast_applied"))
        dismiss()
    }

    // MARK: - Badges & L10n

    private func scoreBadge(_ score: Int, severity: SearchIndexAiSeverity) -> some View {
        Text(lf("fts_ai.drawer.recall_score", Int64(score)))
            .plumeFont(PlumeTypography.badgeCount).foregroundStyle(severityColor(severity))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(severitySoftFill(severity)))
    }

    private func cjkBadge(_ grade: SearchIndexAiCjkGrade) -> some View {
        let fg: Color = grade == .high ? palette.accentSuccess : (grade == .medium ? palette.accentPrimary : palette.accentWarning)
        let bg: Color = grade == .high ? palette.accentSuccessSoft : (grade == .medium ? palette.accentPrimarySoft : palette.accentWarningSoft)
        return Text(lf("fts_ai.drawer.cjk_badge", grade.localizedLabel(localeCode: localeCode)))
            .plumeFont(PlumeTypography.badgeCount).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(bg))
    }

    private func factGuardPill(_ guardReport: SearchIndexAiFactGuardReport) -> some View {
        let ok = guardReport.isVerified
        let text = ok
            ? (guardReport.checkedCount > 0 ? lf("fts_ai.guard.verified_counts", Int64(guardReport.preservedCount), Int64(guardReport.checkedCount)) : l("fts_ai.guard.verified"))
            : lf("fts_ai.guard.warning", guardReport.warnings.first ?? "")
        return HStack(spacing: 4) {
            Image(systemName: ok ? "checkmark.shield.fill" : "exclamationmark.triangle.fill").font(.system(size: 10.5, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.badgeCount).lineLimit(1)
        }
        .foregroundStyle(ok ? palette.accentSuccess : palette.accentWarning)
        .padding(.horizontal, 8).padding(.vertical, 2.5)
        .background(Capsule(style: .continuous).fill(ok ? palette.accentSuccessSoft : palette.accentWarningSoft))
    }

    private func severityColor(_ severity: SearchIndexAiSeverity) -> Color {
        switch severity {
        case .optimal: palette.accentSuccess
        case .advisory: palette.accentWarning
        case .critical: palette.accentDanger
        }
    }

    private func severitySoftFill(_ severity: SearchIndexAiSeverity) -> Color {
        switch severity {
        case .optimal: palette.accentSuccessSoft
        case .advisory: palette.accentWarningSoft
        case .critical: palette.accentDangerSoft
        }
    }

    private func l(_ key: String) -> String { SearchIndexAiDoctorL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String { SearchIndexAiDoctorL10n.formatArgs(key, localeCode: localeCode, arguments: args) }
}
