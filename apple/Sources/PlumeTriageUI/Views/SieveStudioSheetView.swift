import AppKit
import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - RFC 5228 Sieve Filter Studio Sheet (760×580)

package struct SieveStudioSheetView: View {
    enum StudioTab: CaseIterable { case export, `import` }

    @Bindable package var store: AppStore
    @Environment(\.dismiss) var dismiss
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var activeTab: StudioTab = .export
    @State private var selectedExportIds: Set<String> = []
    @State private var copiedFeedback: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    @State var importScriptText: String = ""
    @State private var importPreview = SieveImportPreview(declaredCapabilities: [], candidates: [], diagnostics: [])
    @State private var selectedImportIndices: Set<Int> = []
    @State private var isImporting: Bool = false
    @State var sheetStatusMessage: String? = nil
    @State var sheetErrorMessage: String? = nil

    // AI Auditor Drawer & Architect Sheet State
    @State var showAiAuditorDrawer: Bool = false
    @State var selectedAiServer: SieveTargetServer = .genericRfc5228
    @State var isRunningAiAudit: Bool = false
    @State var aiAuditReport: SieveAiAuditReport? = nil
    @State var aiAuditError: String? = nil
    @State var showBilingualAuditSecondary: Bool = false
    @State var aiAuditTask: Task<Void, Never>? = nil
    @State var showAiArchitectSheet: Bool = false

    var locale: String { store.effectiveLocaleCode }

    package init(
        store: AppStore
    ) {
        self.store = store
    }
    private func t(_ key: String) -> String { SieveRulesL10n.string(key, localeCode: locale) }
    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: locale), arguments: args)
    }

    private var selectedRulesForExport: [MailRule] { store.mailRules.filter { selectedExportIds.contains($0.id) } }
    var compileResult: SieveCompileResult { SieveRulesEngine.compile(selectedRulesForExport, localeCode: locale) }
    private var selectedImportCandidates: [SieveParsedRuleCandidate] {
        importPreview.importableCandidates.filter { selectedImportIndices.contains($0.index) }
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            if showAiAuditorDrawer {
                sieveAiAuditorDrawerSection
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
            }
            if activeTab == .export { exportWorkspace } else { importWorkspace }
        }
        .frame(width: 760, height: 580)
        .background(palette.canvasDetail)
        .onAppear { initializeExportSelection() }
        .onDisappear {
            copyResetTask?.cancel()
            aiAuditTask?.cancel()
        }
        .onChange(of: importScriptText) { _, newValue in reparseImportScript(newValue) }
        .onChange(of: activeTab) { _, _ in
            if showAiAuditorDrawer { scheduleAiAudit(forceRefresh: false) }
        }
        .onChange(of: selectedAiServer) { _, _ in
            if showAiAuditorDrawer { scheduleAiAudit(forceRefresh: false) }
        }
        .onChange(of: store.mailRules) { _, _ in
            selectedExportIds = selectedExportIds.intersection(Set(store.mailRules.map(\.id)))
            if activeTab == .import && !importScriptText.isEmpty { reparseImportScript(importScriptText) }
        }
        .sheet(isPresented: $showAiArchitectSheet) {
            sieveAiArchitectSheetContent
        }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "terminal").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(t("sieve.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(t("sieve.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)

            sieveAiHeaderButtons

            HStack(spacing: 4) {
                tabButton(.export, title: t("sieve.studio.tab.export"), icon: "square.and.arrow.up")
                tabButton(.import, title: t("sieve.studio.tab.import"), icon: "square.and.arrow.down")
            }
            .padding(3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))

            Button(t("sieve.studio.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private func tabButton(_ tab: StudioTab, title: String, icon: String) -> some View {
        let isSelected = activeTab == tab
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                activeTab = tab; sheetStatusMessage = nil; sheetErrorMessage = nil
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
            }
            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(shape.fill(isSelected ? palette.surfaceCardElevated : Color.clear))
            .overlay(shape.strokeBorder(isSelected ? palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22) : Color.clear, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    // MARK: - Export Tab

    private var exportWorkspace: some View {
        let compiled = compileResult
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                exportChecklistSidebar.frame(width: 248).background(palette.canvasList.opacity(0.65))
                Rectangle().fill(palette.borderSubtle).frame(width: 1)

                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    capabilitiesRow(compiled.requiredCapabilities)
                    if !compiled.warnings.isEmpty { exportWarningsCard(compiled.warnings) }

                    VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
                        Text(t("sieve.export.script_header"))
                            .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        ScrollView {
                            Text(compiled.script)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(PlumeMetrics.space3)
                        }
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(PlumeMetrics.space4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            SettingsFooterBar {
                Text(tf("sieve.export.summary", Int64(compiled.exportedRuleCount), Int64(compiled.skippedRuleCount), Int64(compiled.warnings.count)))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                feedbackStripInline
                Spacer()

                Button { copyScriptToPasteboard(compiled.script) } label: {
                    Label(t(copiedFeedback ? "sieve.export.copied" : "sieve.export.copy"), systemImage: copiedFeedback ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                .focusEffectDisabled()
                .disabled(compiled.exportedRuleCount == 0 && compiled.script.isEmpty)

                Button { saveScriptToFile(compiled.script) } label: {
                    Label(t("sieve.export.save"), systemImage: "square.and.arrow.down")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary))
                .focusEffectDisabled()
                .disabled(compiled.exportedRuleCount == 0)
            }
        }
    }

    private var exportChecklistSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(tf("sieve.export.rules_header", Int64(selectedExportIds.count), Int64(store.mailRules.count)))
                    .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary).lineLimit(1)
                Spacer(minLength: 4)
                Button(t("sieve.export.select_all")) { selectedExportIds = Set(store.mailRules.map(\.id)) }
                    .buttonStyle(.plain).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentPrimary)
                    .disabled(store.mailRules.isEmpty)
                Button(t("sieve.export.select_none")) { selectedExportIds.removeAll() }
                    .buttonStyle(.plain).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    .disabled(selectedExportIds.isEmpty)
            }
            .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, PlumeMetrics.space2 + 2)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            if store.mailRules.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    Image(systemName: "slider.horizontal.3").font(.system(size: 22, weight: .medium)).foregroundStyle(palette.inkTertiary)
                    Text(t("sieve.export.empty_rules_title")).plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
                    Text(t("sieve.export.empty_rules_desc")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
                    Spacer()
                }
                .padding(PlumeMetrics.space4).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(store.mailRules) { exportRuleChecklistRow($0) }
                    }
                    .padding(PlumeMetrics.space2)
                }
            }
        }
    }

    private func exportRuleChecklistRow(_ rule: MailRule) -> some View {
        let isSelected = selectedExportIds.contains(rule.id)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            if isSelected { selectedExportIds.remove(rule.id) } else { selectedExportIds.insert(rule.id) }
        } label: {
            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(rule.name).plumeFont(PlumeTypography.callout)
                            .fontWeight(isSelected ? .medium : .regular).foregroundStyle(palette.inkPrimary).lineLimit(1)
                        if !rule.enabled {
                            pillBadge(t("sieve.export.disabled_badge"), tint: palette.inkSecondary, background: palette.surfaceSubtle)
                        }
                    }
                    Text(MailRuleHelper.actionSummary(for: rule, localeCode: locale))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, PlumeMetrics.space2).padding(.vertical, PlumeMetrics.space1 + 3)
            .background(shape.fill(isSelected ? palette.accentPrimarySoft.opacity(0.65) : Color.clear))
            .overlay(shape.strokeBorder(isSelected ? palette.accentPrimary.opacity(palette.isDark ? 0.30 : 0.18) : Color.clear, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    private func capabilitiesRow(_ capabilities: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t("sieve.export.capabilities_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            HStack(spacing: 6) {
                if capabilities.isEmpty {
                    pillBadge(t("sieve.export.no_capabilities"), tint: palette.inkSecondary, background: palette.surfaceSubtle)
                } else {
                    ForEach(capabilities, id: \.self) { pillBadge($0, tint: palette.accentPrimary, background: palette.accentPrimarySoft) }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func exportWarningsCard(_ warnings: [SieveDiagnostic]) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentWarning)
                Text(tf("sieve.export.warnings_header", Int64(warnings.count)))
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(warnings) { diag in
                        Text("• \(diag.ruleName.map { "[\($0)] " } ?? "")\(diag.message)")
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 68)
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.accentWarningSoft))
        .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.30), lineWidth: 1))
    }

    // MARK: - Import Tab

    private var importWorkspace: some View {
        VStack(spacing: 0) {
            importToolbar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            HStack(spacing: 0) {
                importEditorColumn.frame(width: 318).background(palette.canvasList.opacity(0.65))
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                importPreviewColumn.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            SettingsFooterBar {
                feedbackStripInline
                Spacer()
                Button(t("sieve.studio.done")) { dismiss() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                    .focusEffectDisabled().disabled(isImporting)

                Button { Task { await commitSelectedImports() } } label: {
                    HStack(spacing: 6) {
                        if isImporting {
                            ProgressView().controlSize(.mini).scaleEffect(0.75)
                            Text(t("sieve.import.importing"))
                        } else {
                            Text(tf("sieve.import.confirm", Int64(selectedImportCandidates.count)))
                        }
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary))
                .focusEffectDisabled().disabled(selectedImportCandidates.isEmpty || isImporting)
            }
        }
    }

    private var importToolbar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button { openSieveFile() } label: { Label(t("sieve.import.open_file"), systemImage: "folder") }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
            Button {
                sheetErrorMessage = nil; sheetStatusMessage = nil
                importScriptText = SieveRulesEngine.sampleImportScript(localeCode: locale)
            } label: { Label(t("sieve.import.load_sample"), systemImage: "sparkles") }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
            if !importScriptText.isEmpty {
                Button(t("sieve.import.clear")) { importScriptText = ""; sheetErrorMessage = nil; sheetStatusMessage = nil }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
            }
            Spacer(minLength: PlumeMetrics.space2)
            if !importPreview.candidates.isEmpty {
                HStack(spacing: 5) {
                    pillBadge(tf("sieve.import.stat.exact", Int64(importPreview.exactCount)), tint: palette.accentSuccess, background: palette.accentSuccessSoft)
                    if importPreview.partialCount > 0 {
                        pillBadge(tf("sieve.import.stat.partial", Int64(importPreview.partialCount)), tint: palette.accentWarning, background: palette.accentWarningSoft)
                    }
                    if importPreview.duplicateCount > 0 {
                        pillBadge(tf("sieve.import.stat.duplicate", Int64(importPreview.duplicateCount)), tint: palette.inkSecondary, background: palette.surfaceSubtle)
                    }
                    if importPreview.skippedCount > 0 {
                        pillBadge(tf("sieve.import.stat.skipped", Int64(importPreview.skippedCount)), tint: palette.accentDanger, background: palette.accentDangerSoft)
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.45))
    }

    private var importEditorColumn: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(t("sieve.import.input_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            ZStack(alignment: .topLeading) {
                TextEditor(text: $importScriptText)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(PlumeMetrics.space2)
                if importScriptText.isEmpty {
                    Text(t("sieve.import.input_placeholder"))
                        .font(.system(size: 11.5, design: .monospaced)).foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, PlumeMetrics.space2 + 5).padding(.vertical, PlumeMetrics.space2 + 1)
                        .allowsHitTesting(false)
                }
            }
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .padding(PlumeMetrics.space3)
    }

    private var importPreviewColumn: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(t("sieve.import.preview_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            if !importPreview.diagnostics.isEmpty {
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(importPreview.diagnostics) { diag in
                        Text("• \(diag.message)").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary)
                    }
                }
                .padding(PlumeMetrics.space2).frame(maxWidth: .infinity, alignment: .leading)
                .background(shape.fill(palette.accentWarningSoft))
                .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.28), lineWidth: 1))
            }

            if importPreview.candidates.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    Image(systemName: "doc.text.magnifyingglass").font(.system(size: 24, weight: .medium)).foregroundStyle(palette.inkTertiary)
                    Text(t("sieve.import.empty_preview_title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(t("sieve.import.empty_preview_desc")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center).frame(maxWidth: 280)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: PlumeMetrics.space2) {
                        ForEach(importPreview.candidates) { candidateCard($0) }
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
    }

    private func candidateCard(_ candidate: SieveParsedRuleCandidate) -> some View {
        let canImport = candidate.rule != nil && !candidate.isDuplicate
        let isSelected = canImport && selectedImportIndices.contains(candidate.index)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let badge = fidelityBadgeInfo(for: candidate)

        return Button {
            guard canImport else { return }
            if isSelected { selectedImportIndices.remove(candidate.index) } else { selectedImportIndices.insert(candidate.index) }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                    Image(systemName: canImport ? (isSelected ? "checkmark.square.fill" : "square") : "minus.square")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(canImport ? (isSelected ? palette.accentPrimary : palette.inkTertiary) : palette.inkTertiary.opacity(0.5))
                    Text(candidate.sourceTitle).plumeFont(PlumeTypography.callout).fontWeight(.medium)
                        .foregroundStyle(canImport ? palette.inkPrimary : palette.inkSecondary).lineLimit(1)
                    Spacer(minLength: 4)
                    pillBadge(badge.label, tint: badge.tint, background: badge.background)
                }

                if let rule = candidate.rule {
                    Text("\(MailRuleHelper.conditionSummary(for: rule, localeCode: locale)) → \(MailRuleHelper.actionSummary(for: rule, localeCode: locale))")
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .lineLimit(2).multilineTextAlignment(.leading)
                }

                if !candidate.diagnostics.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(candidate.diagnostics) { diag in
                            Text("• \(diag.message)").plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(diag.severity == .error ? palette.accentDanger : palette.accentWarning)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(PlumeMetrics.space2 + 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(isSelected ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.25) : palette.borderSubtle, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    // MARK: - Helpers & Actions

    @ViewBuilder
    private var feedbackStripInline: some View {
        if let err = sheetErrorMessage, !err.isEmpty {
            Label(err, systemImage: "exclamationmark.triangle.fill")
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).lineLimit(1)
        } else if let status = sheetStatusMessage, !status.isEmpty {
            Label(status, systemImage: "checkmark.circle.fill")
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess).lineLimit(1)
        }
    }

    private func fidelityBadgeInfo(for candidate: SieveParsedRuleCandidate) -> (label: String, tint: Color, background: Color) {
        if candidate.isDuplicate {
            return (t("sieve.import.fidelity.duplicate"), palette.inkSecondary, palette.surfaceSubtle)
        }
        switch candidate.fidelity {
        case .exact: return (t("sieve.import.fidelity.exact"), palette.accentSuccess, palette.accentSuccessSoft)
        case .partial: return (t("sieve.import.fidelity.partial"), palette.accentWarning, palette.accentWarningSoft)
        case .skipped: return (t("sieve.import.fidelity.skipped"), palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func pillBadge(_ text: String, tint: Color, background: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
            .foregroundStyle(tint).padding(.horizontal, 7).padding(.vertical, 2.5)
            .background(Capsule().fill(background))
    }

    private func initializeExportSelection() {
        let enabledIds = Set(store.mailRules.filter(\.enabled).map(\.id))
        selectedExportIds = enabledIds.isEmpty ? Set(store.mailRules.map(\.id)) : enabledIds
    }

    private func reparseImportScript(_ text: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            importPreview = SieveImportPreview(declaredCapabilities: [], candidates: [], diagnostics: [])
            selectedImportIndices = []
            return
        }
        let parsed = SieveRulesParser.parse(text, existingRules: store.mailRules, localeCode: locale)
        importPreview = parsed
        selectedImportIndices = Set(parsed.importableCandidates.map(\.index))
    }

    private func copyScriptToPasteboard(_ script: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(script, forType: .string)
        copiedFeedback = true
        copyResetTask?.cancel()
        copyResetTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            copiedFeedback = false
        }
    }

    private func saveScriptToFile(_ script: String) {
        let panel = NSSavePanel()
        panel.title = t("sieve.export.save_panel_title")
        panel.allowedContentTypes = [UTType(filenameExtension: "sieve") ?? .plainText, .plainText]
        panel.nameFieldStringValue = t("sieve.export.default_filename")
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try script.write(to: url, atomically: true, encoding: .utf8)
            sheetErrorMessage = nil
            sheetStatusMessage = tf("sieve.export.save_success", url.lastPathComponent)
            store.ruleErrorMessage = nil
            store.ruleStatusMessage = sheetStatusMessage
        } catch {
            sheetStatusMessage = nil
            sheetErrorMessage = tf("sieve.export.save_failed", error.localizedDescription)
        }
    }

    private func openSieveFile() {
        let panel = NSOpenPanel()
        panel.title = t("sieve.import.open_panel_title")
        panel.allowedContentTypes = [UTType(filenameExtension: "sieve") ?? .plainText, .plainText]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let content = try String(contentsOf: url, encoding: .utf8)
            sheetErrorMessage = nil; sheetStatusMessage = nil; importScriptText = content
        } catch {
            sheetStatusMessage = nil; sheetErrorMessage = tf("sieve.import.read_failed", error.localizedDescription)
        }
    }

    private func commitSelectedImports() async {
        let chosen = selectedImportCandidates.compactMap(\.rule)
        guard !chosen.isEmpty, !isImporting else { sheetErrorMessage = t("sieve.import.none_selected"); return }
        isImporting = true
        defer { isImporting = false }

        var nextPriority = (store.mailRules.map(\.priority).max() ?? 0) + 10
        var imported = 0, failed = 0
        for var rule in chosen {
            rule.id = ""; rule.priority = nextPriority; nextPriority += 10
            if await store.saveMailRule(rule) { imported += 1 } else { failed += 1 }
        }
        if failed == 0 {
            store.ruleErrorMessage = nil
            store.ruleStatusMessage = tf("sieve.import.success", Int64(imported))
            dismiss()
        } else if imported > 0 {
            sheetStatusMessage = tf("sieve.import.partial_save", Int64(imported), Int64(failed))
            store.ruleStatusMessage = sheetStatusMessage
            reparseImportScript(importScriptText)
        } else {
            sheetErrorMessage = store.ruleErrorMessage ?? tf("sieve.import.partial_save", Int64(0), Int64(failed))
        }
    }
}
