import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct SieveAiArchitectSheetView: View {
    private enum RightTab: CaseIterable { case script, handoff }

    @Bindable package var store: AppStore
    package let localeCode: String
    package let initialServer: SieveTargetServer
    package let isDemoActive: Bool
    package let onLoadIntoImportTab: (String) -> Void
    package let onOpenHandoffInCompose: (String, String, TranslationTargetLanguage) -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var promptText: String = ""
    @State private var selectedServer: SieveTargetServer
    @State private var rightTab: RightTab = .script
    @State private var showSecondarySummary: Bool = false

    @State private var proposal: SieveAiGeneratedProposal? = nil
    @State private var editableScript: String = ""
    @State private var isCompiling: Bool = false
    @State private var compileError: String? = nil

    @State private var handoffLanguage: TranslationTargetLanguage
    @State private var handoffSubject: String = ""
    @State private var handoffBody: String = ""
    @State private var backTranslationSubject: String? = nil
    @State private var backTranslationBody: String? = nil
    @State private var isDraftingHandoff: Bool = false
    @State private var isVerifyingBackTranslation: Bool = false

    @State private var copiedScript: Bool = false
    @State private var copiedHandoff: Bool = false
    @State private var copyTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        localeCode: String,
        initialServer: SieveTargetServer,
        isDemoActive: Bool,
        onLoadIntoImportTab: @escaping (String) -> Void,
        onOpenHandoffInCompose: @escaping (String, String, TranslationTargetLanguage) -> Void,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.store = store
        self.localeCode = localeCode
        self.initialServer = initialServer
        self.isDemoActive = isDemoActive
        self.onLoadIntoImportTab = onLoadIntoImportTab
        self.onOpenHandoffInCompose = onOpenHandoffInCompose
        self.onOpenAiSettings = onOpenAiSettings
        self._selectedServer = State(initialValue: initialServer)
        self._handoffLanguage = State(initialValue: SieveAiArchitectL10n.isChineseLocale(localeCode) ? .en : .zhHans)
    }

    private func t(_ key: String) -> String { SieveAiArchitectL10n.string(key, localeCode: localeCode) }
    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    private var liveImportPreview: SieveImportPreview? {
        let trimmed = editableScript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return SieveRulesParser.parse(trimmed, existingRules: store.mailRules, localeCode: localeCode)
    }

    private var factGuardReport: SieveAiFactGuardReport? {
        let trimmed = editableScript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return SieveAiArchitectEngine.verifyIdentifierPreservation(prompt: promptText, script: trimmed)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            HStack(spacing: 0) {
                leftPromptPane.frame(width: 296).background(palette.canvasList.opacity(0.65))
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                rightOutputPane.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            footerBar
        }
        .frame(width: 820, height: 600)
        .background(palette.canvasDetail)
        .onAppear {
            if promptText.isEmpty && isDemoActive {
                promptText = t(SieveAiPresetKind.overseasInvoices.promptKey)
                Task { await compilePromptToSieve() }
            }
        }
        .onDisappear { copyTask?.cancel() }
        .onChange(of: handoffLanguage) { _, _ in
            if proposal != nil && rightTab == .handoff { Task { await generateHandoffDraft() } }
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1)
                Image(systemName: "wand.and.stars").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(t("sieve.ai.architect.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(t("sieve.ai.architect.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)

            Button(t("sieve.ai.architect.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled().keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Left Prompt & Preset Pane

    private var leftPromptPane: some View {
        let canCompile = !promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isCompiling
        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(t("sieve.ai.architect.prompt_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $promptText).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                            .scrollContentBackground(.hidden).padding(PlumeMetrics.space2)
                        if promptText.isEmpty {
                            Text(t("sieve.ai.architect.prompt_placeholder")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                                .padding(.horizontal, PlumeMetrics.space2 + 4).padding(.vertical, PlumeMetrics.space2 + 2).allowsHitTesting(false)
                        }
                    }
                    .frame(height: 124)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(t("sieve.ai.architect.presets_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(SieveAiPresetKind.allCases) { preset in
                            Button { promptText = t(preset.promptKey) } label: {
                                Label(t(preset.titleKey), systemImage: preset.iconName)
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(t("sieve.ai.server.label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $selectedServer) {
                        ForEach(SieveTargetServer.allCases) { Text(t($0.l10nKey)).tag($0) }
                    }
                    .labelsHidden().pickerStyle(.menu).controlSize(.small).focusEffectDisabled()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(t(selectedServer.capabilityNoteKey)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button { Task { await compilePromptToSieve() } } label: {
                    HStack(spacing: 6) {
                        if isCompiling {
                            ProgressView().controlSize(.mini).scaleEffect(0.75)
                            Text(t("sieve.ai.architect.compiling"))
                        } else {
                            Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold))
                            Text(t("sieve.ai.architect.compile_btn"))
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary)).focusEffectDisabled().disabled(!canCompile)

                if !isDemoActive && !store.settings.ai.enabled {
                    let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t("sieve.ai.architect.ai_disabled_note")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(t("sieve.ai.drawer.ai_disabled_cta"), action: onOpenAiSettings)
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
                    }
                    .padding(PlumeMetrics.space2).background(shape.fill(palette.accentAiSoft))
                    .overlay(shape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
                }

                if let preview = liveImportPreview { parserPreviewBox(preview) }
            }
            .padding(PlumeMetrics.space3)
        }
    }

    private func parserPreviewBox(_ preview: SieveImportPreview) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 6) {
            Text(t("sieve.ai.architect.parser_preview_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            if preview.candidates.isEmpty {
                pillBadge(t("sieve.ai.architect.parser_none"), tint: palette.accentWarning, background: palette.accentWarningSoft)
            } else {
                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    pillBadge(tf("sieve.ai.architect.parser_exact", Int64(preview.exactCount)), tint: palette.accentSuccess, background: palette.accentSuccessSoft)
                    if preview.partialCount > 0 {
                        pillBadge(tf("sieve.ai.architect.parser_partial", Int64(preview.partialCount)), tint: palette.accentWarning, background: palette.accentWarningSoft)
                    }
                    if preview.skippedCount > 0 {
                        pillBadge(tf("sieve.ai.architect.parser_skipped", Int64(preview.skippedCount)), tint: palette.accentDanger, background: palette.accentDangerSoft)
                    }
                }
            }
        }
        .padding(PlumeMetrics.space2 + 2).frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Right Output Pane

    private var rightOutputPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 4) {
                    rightTabButton(.script, title: t("sieve.ai.architect.tab.script"), icon: "terminal")
                    rightTabButton(.handoff, title: t("sieve.ai.architect.tab.handoff"), icon: "envelope.badge.shield.half.filled")
                }
                .padding(3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))
                Spacer()
                if proposal != nil && rightTab == .script {
                    Button { showSecondarySummary.toggle() } label: {
                        Text(t("sieve.ai.drawer.bilingual_toggle")).plumeFont(PlumeTypography.timestamp)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: showSecondarySummary ? .primary : .secondary, compact: true)).focusEffectDisabled()
                }
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
            .background(palette.canvasList.opacity(0.45))

            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            if let compileError, !compileError.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(palette.accentWarning)
                    Text(compileError).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                    Spacer()
                }
                .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6).background(palette.accentWarningSoft)
            }

            if rightTab == .script { scriptWorkspace } else { handoffWorkspace }
        }
    }

    private func rightTabButton(_ tab: RightTab, title: String, icon: String) -> some View {
        let isSelected = rightTab == tab
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { rightTab = tab }
            if tab == .handoff && proposal != nil && handoffBody.isEmpty { Task { await generateHandoffDraft() } }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
            }
            .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(shape.fill(isSelected ? palette.surfaceCardElevated : Color.clear))
            .overlay(shape.strokeBorder(isSelected ? palette.accentAi.opacity(0.28) : Color.clear, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain).focusEffectDisabled()
    }

    @ViewBuilder
    private var scriptWorkspace: some View {
        if let proposal {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    summaryBanner(proposal)
                    factGuardSection
                    scriptEditorSection
                    if !proposal.annotations.isEmpty { annotationsSection(proposal.annotations) }
                }
                .padding(PlumeMetrics.space4)
            }
        } else {
            emptyStateView(icon: "wand.and.stars.inverse", title: t("sieve.ai.architect.empty_right_title"), desc: t("sieve.ai.architect.empty_right_desc"))
        }
    }

    private func summaryBanner(_ proposal: SieveAiGeneratedProposal) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            Text(proposal.bilingualSummary).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if showSecondarySummary, let secondary = proposal.secondarySummary, !secondary.isEmpty {
                Text(secondary).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PlumeMetrics.space2 + 2).frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.accentAiSoft)).overlay(shape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
    }

    @ViewBuilder
    private var factGuardSection: some View {
        if let report = factGuardReport {
            let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: report.allPreserved ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(report.allPreserved ? palette.accentSuccess : palette.accentWarning)
                    Text(t("sieve.ai.architect.fact_guard_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Spacer()
                    if report.totalCount > 0 {
                        Text(tf(report.allPreserved ? "sieve.ai.architect.fact_guard_ok" : "sieve.ai.architect.fact_guard_warn", Int64(report.preservedCount), Int64(report.totalCount)))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(report.allPreserved ? palette.accentSuccess : palette.accentWarning)
                    }
                }
                if report.items.isEmpty {
                    Text(t("sieve.ai.architect.fact_guard_empty")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                } else {
                    PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                        ForEach(report.items) { item in
                            pillBadge("\(t(item.kind.l10nKey)): \(item.token)", tint: item.isPreserved ? palette.accentSuccess : palette.accentDanger, background: item.isPreserved ? palette.accentSuccessSoft : palette.accentDangerSoft)
                        }
                    }
                }
            }
            .padding(PlumeMetrics.space2 + 2).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private var scriptEditorSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t("sieve.ai.architect.script_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            TextEditor(text: $editableScript).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                .scrollContentBackground(.hidden).padding(PlumeMetrics.space2).frame(minHeight: 168, maxHeight: 220)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private func annotationsSection(_ annotations: [String]) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            Text(t("sieve.ai.architect.annotations_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(annotations.enumerated()), id: \.offset) { idx, note in
                    Text("\(idx + 1). \(note)").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(PlumeMetrics.space2 + 2).frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    // MARK: - Bilingual Admin Handoff Tab

    @ViewBuilder
    private var handoffWorkspace: some View {
        if proposal == nil {
            emptyStateView(icon: "envelope.badge.shield.half.filled", title: t("sieve.ai.architect.empty_right_title"), desc: t("sieve.ai.handoff.empty_desc"))
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    HStack(spacing: PlumeMetrics.space2) {
                        Text(t("sieve.ai.handoff.lang_label")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        Picker("", selection: $handoffLanguage) {
                            ForEach(TranslationTargetLanguage.allCases) { Text($0.nativeName).tag($0) }
                        }
                        .labelsHidden().pickerStyle(.menu).controlSize(.small).focusEffectDisabled()
                        Spacer()
                        Button { Task { await generateHandoffDraft() } } label: {
                            HStack(spacing: 5) {
                                if isDraftingHandoff {
                                    ProgressView().controlSize(.mini).scaleEffect(0.75)
                                    Text(t("sieve.ai.handoff.generating"))
                                } else {
                                    Label(t("sieve.ai.handoff.generate_btn"), systemImage: "arrow.triangle.2.circlepath")
                                }
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled().disabled(isDraftingHandoff)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(t("sieve.ai.handoff.subject_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        TextField("", text: $handoffSubject).textFieldStyle(.plain).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, PlumeMetrics.space2 + 2).padding(.vertical, 6)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(t("sieve.ai.handoff.body_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        TextEditor(text: $handoffBody).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                            .scrollContentBackground(.hidden).padding(PlumeMetrics.space2).frame(minHeight: 150, maxHeight: 185)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    backTranslationCard
                }
                .padding(PlumeMetrics.space4)
            }
        }
    }

    private var backTranslationCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(t("sieve.ai.handoff.back_trans_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer()
                Button { Task { await verifyBackTranslation() } } label: {
                    HStack(spacing: 4) {
                        if isVerifyingBackTranslation {
                            ProgressView().controlSize(.mini).scaleEffect(0.75)
                            Text(t("sieve.ai.handoff.back_trans_loading"))
                        } else {
                            Label(t("sieve.ai.handoff.back_trans_btn"), systemImage: "checkmark.bubble")
                        }
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled().disabled(isVerifyingBackTranslation || handoffBody.isEmpty)
            }
            if let backSub = backTranslationSubject, !backSub.isEmpty {
                Text(backSub).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            }
            if let backBody = backTranslationBody, !backBody.isEmpty {
                Text(backBody).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PlumeMetrics.space2 + 2).frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        let hasScript = !editableScript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return SettingsFooterBar {
            if rightTab == .handoff && !handoffBody.isEmpty {
                Button { copyTextToPasteboard("\(handoffSubject)\n\n\(handoffBody)", isHandoff: true) } label: {
                    Label(t(copiedHandoff ? "sieve.ai.handoff.copied_handoff" : "sieve.ai.handoff.copy_handoff"), systemImage: copiedHandoff ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary)).focusEffectDisabled()

                Button { onOpenHandoffInCompose(handoffSubject, handoffBody, handoffLanguage) } label: {
                    Label(t("sieve.ai.handoff.open_compose"), systemImage: "square.and.pencil")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary)).focusEffectDisabled()
            }
            Spacer()
            Button { copyTextToPasteboard(editableScript, isHandoff: false) } label: {
                Label(t(copiedScript ? "sieve.ai.architect.copied_script" : "sieve.ai.architect.copy_script"), systemImage: copiedScript ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary)).focusEffectDisabled().disabled(!hasScript)

            Button { onLoadIntoImportTab(editableScript) } label: {
                Label(t("sieve.ai.architect.load_import"), systemImage: "square.and.arrow.down")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: rightTab == .script ? .primary : .secondary))
            .focusEffectDisabled().disabled(!hasScript)
        }
    }

    // MARK: - Async Actions

    private func compilePromptToSieve() async {
        let prompt = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }
        compileError = nil

        let cacheKey = SieveAiArchitectEngine.compileCacheKey(prompt: prompt, server: selectedServer, localeCode: localeCode)
        if let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = SieveAiArchitectEngine.decodeCache(SieveAiGeneratedProposal.self, from: cachedJson),
           (!cached.isHeuristicFallback || (!store.settings.ai.enabled && !isDemoActive)) {
            applyProposal(cached)
            return
        }
        if isDemoActive {
            let demo = SieveAiArchitectEngine.demoCompileProposal(prompt: prompt, server: selectedServer, localeCode: localeCode)
            applyProposal(demo)
            if let encoded = SieveAiArchitectEngine.encodeCache(demo) { try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded) }
            return
        }
        if store.settings.ai.enabled {
            isCompiling = true
            defer { isCompiling = false }
            let instruction = SieveAiArchitectEngine.buildCompileInstruction(prompt: prompt, server: selectedServer, localeCode: localeCode)
            let langCode = SieveAiArchitectL10n.isChineseLocale(localeCode) ? "zh-CN" : "en"
            do {
                let raw = try await invokeAi(instruction: instruction, subject: "Plume Sieve Architect", outputLanguage: langCode)
                if let parsed = SieveAiArchitectEngine.parseCompileResponse(raw, prompt: prompt, server: selectedServer, localeCode: localeCode) {
                    applyProposal(parsed)
                    if let encoded = SieveAiArchitectEngine.encodeCache(parsed) { try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded) }
                    return
                }
            } catch {
                compileError = error.localizedDescription
            }
        }
        applyProposal(SieveAiArchitectEngine.heuristicCompile(prompt: prompt, server: selectedServer, localeCode: localeCode))
    }

    private func applyProposal(_ result: SieveAiGeneratedProposal) {
        proposal = result
        editableScript = result.script
        handoffSubject = ""; handoffBody = ""
        backTranslationSubject = nil; backTranslationBody = nil
    }

    private func generateHandoffDraft() async {
        let script = editableScript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !script.isEmpty else { return }
        let cacheKey = SieveAiArchitectEngine.handoffCacheKey(script: script, server: selectedServer, targetLanguage: handoffLanguage, localeCode: localeCode)
        if let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = SieveAiArchitectEngine.decodeCache(SieveAiHandoffDraft.self, from: cachedJson),
           (!cached.isHeuristicFallback || (!store.settings.ai.enabled && !isDemoActive)) {
            applyHandoff(cached); return
        }
        if isDemoActive {
            let demo = SieveAiArchitectEngine.demoHandoffDraft(script: script, server: selectedServer, prompt: promptText, targetLanguage: handoffLanguage, localeCode: localeCode)
            applyHandoff(demo)
            if let encoded = SieveAiArchitectEngine.encodeCache(demo) { try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded) }
            return
        }
        if store.settings.ai.enabled {
            isDraftingHandoff = true
            defer { isDraftingHandoff = false }
            let instruction = SieveAiArchitectEngine.buildHandoffInstruction(script: script, server: selectedServer, prompt: promptText, targetLanguage: handoffLanguage, localeCode: localeCode)
            do {
                let raw = try await invokeAi(instruction: instruction, subject: "Plume Sieve Migration Handoff", outputLanguage: handoffLanguage.aiLanguageCode)
                if let parsed = SieveAiArchitectEngine.parseHandoffResponse(raw, targetLanguage: handoffLanguage, script: script, server: selectedServer, prompt: promptText, localeCode: localeCode) {
                    applyHandoff(parsed)
                    if let encoded = SieveAiArchitectEngine.encodeCache(parsed) { try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded) }
                    return
                }
            } catch {
                compileError = error.localizedDescription
            }
        }
        applyHandoff(SieveAiArchitectEngine.heuristicHandoffDraft(script: script, server: selectedServer, prompt: promptText, targetLanguage: handoffLanguage, localeCode: localeCode))
    }

    private func applyHandoff(_ draft: SieveAiHandoffDraft) {
        handoffSubject = draft.subject; handoffBody = draft.body
        backTranslationSubject = draft.backTranslationSubject; backTranslationBody = draft.backTranslationBody
    }

    private func verifyBackTranslation() async {
        guard !handoffBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if !isDemoActive && store.settings.ai.enabled {
            isVerifyingBackTranslation = true
            defer { isVerifyingBackTranslation = false }
            let prompt = SieveAiArchitectEngine.buildBackTranslationPrompt(subject: handoffSubject, body: handoffBody, nativeLocaleCode: localeCode)
            let langCode = SieveAiArchitectL10n.isChineseLocale(localeCode) ? "zh-CN" : "en"
            do {
                let raw = try await invokeAi(instruction: prompt, subject: handoffSubject, outputLanguage: langCode)
                if let parsed = SieveAiArchitectEngine.parseBackTranslationResponse(raw) {
                    backTranslationSubject = parsed.subject; backTranslationBody = parsed.body; return
                }
            } catch {
                compileError = error.localizedDescription
            }
        }
        let fallback = SieveAiArchitectEngine.heuristicHandoffDraft(script: editableScript, server: selectedServer, prompt: promptText, targetLanguage: handoffLanguage, localeCode: localeCode)
        backTranslationSubject = fallback.backTranslationSubject; backTranslationBody = fallback.backTranslationBody
    }

    private func invokeAi(instruction: String, subject: String, outputLanguage: String) async throws -> String {
        if let anchorId = store.messages.first?.id, !anchorId.isEmpty {
            return try await store.client.aiDraftReply(messageId: anchorId, instruction: instruction, outputLanguage: outputLanguage).body
        }
        return try await store.client.aiCompleteText(
            system: subject,
            prompt: instruction,
            scenario: "analysis",
            outputLanguage: outputLanguage,
            responseFormat: "json",
            glossary: nil
        ).text
    }

    private func copyTextToPasteboard(_ text: String, isHandoff: Bool) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        if isHandoff { copiedHandoff = true } else { copiedScript = true }
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            copiedHandoff = false; copiedScript = false
        }
    }

    private func emptyStateView(icon: String, title: String, desc: String) -> some View {
        VStack(spacing: PlumeMetrics.space2) {
            Spacer()
            Image(systemName: icon).font(.system(size: 26, weight: .medium)).foregroundStyle(palette.inkTertiary)
            Text(title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(desc).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 320)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func pillBadge(_ text: String, tint: Color, background: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(tint)
            .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(background)).fixedSize(horizontal: true, vertical: false)
    }
}
