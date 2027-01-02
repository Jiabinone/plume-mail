import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct QuickMacroAiArchitectSheetView: View {
    @Bindable package var store: AppStore
    package let localeCode: String
    package let isDemoActive: Bool
    package let onLoadIntoEditor: (QuickActionMacro) -> Void
    package let onSaveMacro: (QuickActionMacro) -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette

    @State private var briefText: String = ""
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var proposal: QuickMacroCompiledProposal? = nil
    @State private var showSecondarySummary: Bool = false
    @State private var isCompiling: Bool = false
    @State private var compileError: String? = nil

    package init(
        store: AppStore,
        localeCode: String,
        isDemoActive: Bool,
        onLoadIntoEditor: @escaping (QuickActionMacro) -> Void,
        onSaveMacro: @escaping (QuickActionMacro) -> Void,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.store = store
        self.localeCode = localeCode
        self.isDemoActive = isDemoActive
        self.onLoadIntoEditor = onLoadIntoEditor
        self.onSaveMacro = onSaveMacro
        self.onOpenAiSettings = onOpenAiSettings
        self._targetLanguage = State(initialValue: QuickMacroAiL10n.isChineseLocale(localeCode) ? .zhHans : .en)
    }

    private func t(_ key: String) -> String {
        QuickMacroAiL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    private var existingLabelNames: [String] {
        store.labels.map(\.name)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            HStack(spacing: 0) {
                leftPromptPane.frame(width: 284).background(palette.canvasList.opacity(0.68))
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                rightPreviewPane.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            footerBar
        }
        .frame(width: 760, height: 560)
        .background(palette.canvasDetail)
        .onAppear {
            if briefText.isEmpty && isDemoActive {
                briefText = t(QuickMacroPromptPreset.vendorInvoiceFollowUp.promptKey)
                Task { await compileBrief() }
            }
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                            .strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1)
                    )
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(t("macro_ai.architect.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(t("macro_ai.architect.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button(t("macro_ai.architect.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Left Prompt & Presets Pane

    private var leftPromptPane: some View {
        let canCompile = !briefText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isCompiling
        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(t("macro_ai.architect.prompt_header"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $briefText)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .scrollContentBackground(.hidden)
                            .padding(PlumeMetrics.space2)
                        if briefText.isEmpty {
                            Text(t("macro_ai.architect.prompt_placeholder"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkTertiary)
                                .padding(.horizontal, PlumeMetrics.space2 + 4)
                                .padding(.vertical, PlumeMetrics.space2 + 2)
                                .allowsHitTesting(false)
                        }
                    }
                    .frame(height: 126)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(t("macro_ai.architect.presets_header"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(QuickMacroPromptPreset.allCases) { preset in
                            Button {
                                briefText = t(preset.promptKey)
                            } label: {
                                Label(t(preset.titleKey), systemImage: preset.iconName)
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .focusEffectDisabled()
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(t("macro_ai.architect.target_lang_header"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $targetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { lang in
                            Text(lang.nativeName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                    .focusEffectDisabled()
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Button {
                    Task { await compileBrief() }
                } label: {
                    HStack(spacing: 6) {
                        if isCompiling {
                            ProgressView().controlSize(.mini).scaleEffect(0.75)
                            Text(t("macro_ai.architect.compiling"))
                        } else {
                            Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold))
                            Text(t("macro_ai.architect.compile_btn"))
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary))
                .focusEffectDisabled()
                .disabled(!canCompile)

                if !isDemoActive && !store.settings.ai.enabled {
                    let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t("macro_ai.architect.ai_disabled_note"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(t("macro_ai.drawer.ai_disabled_cta"), action: onOpenAiSettings)
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .focusEffectDisabled()
                    }
                    .padding(PlumeMetrics.space2)
                    .background(shape.fill(palette.accentAiSoft))
                    .overlay(shape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
                }
            }
            .padding(PlumeMetrics.space3)
        }
    }

    // MARK: - Right Preview Pane

    @ViewBuilder
    private var rightPreviewPane: some View {
        VStack(spacing: 0) {
            if let compileError, !compileError.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(palette.accentWarning)
                    Text(compileError)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, 6)
                .background(palette.accentWarningSoft)
            }

            if let proposal {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        identityPreviewCard(proposal)
                        executionOrderCard(proposal)
                        paramGuardCard(proposal)
                        bilingualExplanationCard(proposal)
                        if let riskNote = proposal.riskNote, !riskNote.isEmpty {
                            riskAdvisoryCard(riskNote)
                        }
                    }
                    .padding(PlumeMetrics.space4)
                }
            } else {
                VStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    Image(systemName: "wand.and.stars.inverse")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    Text(t("macro_ai.architect.empty_title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(t("macro_ai.architect.empty_desc"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 320)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func identityPreviewCard(_ proposal: QuickMacroCompiledProposal) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let accent = proposal.macro.accentToken.foregroundColor(in: palette)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(t("macro_ai.architect.compiled_name_header"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                sourceBadge(proposal)
                validationBadge(proposal.validation)
            }

            HStack(spacing: 10) {
                Image(systemName: proposal.macro.systemImage)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 28, height: 28)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(proposal.macro.accentToken.softBackground(in: palette))
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(proposal.macro.name)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(
                        QuickActionMacroL10n.format(
                            "macro.popover.steps_count",
                            localeCode: localeCode,
                            Int64(proposal.orderedSteps.count)
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                }
                Spacer()
            }

            if !proposal.validation.isValid {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(proposal.validation.issues.enumerated()), id: \.offset) { _, issue in
                        Text("• \(issue.localizedMessage(localeCode: localeCode))")
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentDanger)
                    }
                }
            }
        }
        .padding(PlumeMetrics.space2 + 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func executionOrderCard(_ proposal: QuickMacroCompiledProposal) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 8) {
            Text(t("macro_ai.architect.pipeline_header"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(Array(proposal.orderedSteps.enumerated()), id: \.element.id) { idx, step in
                    HStack(spacing: 4) {
                        Image(systemName: step.kind.systemImage)
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(step.kind.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(step.kind.isDestructive ? palette.accentDanger : palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(step.kind.isDestructive ? palette.accentDangerSoft : palette.canvasDetail))
                    .overlay(
                        Capsule().strokeBorder(
                            step.kind.isDestructive ? palette.accentDanger.opacity(0.32) : palette.borderSubtle,
                            lineWidth: 0.75
                        )
                    )

                    if idx < proposal.orderedSteps.count - 1 {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(PlumeMetrics.space2 + 4)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func paramGuardCard(_ proposal: QuickMacroCompiledProposal) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let total = proposal.paramChecks.count
        let matched = proposal.paramChecks.filter(\.matched).count
        let allOk = matched == total

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: allOk ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(allOk ? palette.accentSuccess : palette.accentWarning)
                Text(t("macro_ai.architect.param_guard_header"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                if total > 0 {
                    Text(
                        tf(
                            allOk ? "macro_ai.architect.param_guard_ok" : "macro_ai.architect.param_guard_warn",
                            Int64(matched),
                            Int64(total)
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(allOk ? palette.accentSuccess : palette.accentWarning)
                }
            }

            if proposal.paramChecks.isEmpty {
                Text(t("macro_ai.architect.param_guard_empty"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            } else {
                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(proposal.paramChecks) { check in
                        let labelKey = switch check.label {
                        case "snooze_hours": "macro_ai.architect.param_hours"
                        case "follow_up_days": "macro_ai.architect.param_days"
                        default: "macro_ai.architect.param_label"
                        }
                        pillBadge(
                            "\(t(labelKey)): \(check.expectedValue)",
                            tint: check.matched ? palette.accentSuccess : palette.accentDanger,
                            background: check.matched ? palette.accentSuccessSoft : palette.accentDangerSoft
                        )
                    }
                }
            }
        }
        .padding(PlumeMetrics.space2 + 4)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func bilingualExplanationCard(_ proposal: QuickMacroCompiledProposal) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(t("macro_ai.architect.bilingual_card_header"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                if let secondary = proposal.secondarySummary, !secondary.isEmpty {
                    Button {
                        showSecondarySummary.toggle()
                    } label: {
                        Text(t("macro_ai.drawer.toggle_secondary"))
                            .plumeFont(PlumeTypography.timestamp)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: showSecondarySummary ? .primary : .secondary, compact: true))
                    .focusEffectDisabled()
                }
            }
            Text(proposal.bilingualSummary)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if showSecondarySummary, let secondary = proposal.secondarySummary, !secondary.isEmpty {
                Text(secondary)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PlumeMetrics.space2 + 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.accentAiSoft))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
    }

    private func riskAdvisoryCard(_ note: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            VStack(alignment: .leading, spacing: 2) {
                Text(t("macro_ai.architect.risk_note_header"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.accentWarning)
                Text(note)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.accentWarningSoft))
        .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.28), lineWidth: 1))
    }

    // MARK: - Footer

    private var footerBar: some View {
        SettingsFooterBar {
            Spacer()
            if let proposal {
                Button {
                    onLoadIntoEditor(proposal.macro)
                    dismiss()
                } label: {
                    Label(t("macro_ai.architect.load_editor"), systemImage: "square.and.arrow.down")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                .focusEffectDisabled()

                Button {
                    onSaveMacro(proposal.macro)
                    dismiss()
                } label: {
                    Label(t("macro_ai.architect.save_macro"), systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary))
                .focusEffectDisabled()
                .disabled(!proposal.validation.isValid)
            }
        }
    }

    // MARK: - Compilation Logic

    private func compileBrief() async {
        let brief = briefText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !brief.isEmpty else { return }
        compileError = nil

        let cacheKey = QuickMacroAiEngine.compileCacheKey(
            userBrief: brief,
            targetLanguage: targetLanguage,
            existingLabels: existingLabelNames,
            localeCode: localeCode
        )

        if !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = QuickMacroAiEngine.decodeCache(QuickMacroCompiledProposal.self, from: cachedJson),
           (cached.sourceMode == .ai || !store.settings.ai.enabled) {
            cached.fromCache = true
            proposal = cached
            return
        }

        if isDemoActive {
            proposal = QuickMacroAiEngine.demoCompiledProposal(
                userBrief: brief,
                existingCount: store.quickActionMacros.count,
                targetLanguage: targetLanguage,
                existingLabels: existingLabelNames,
                localeCode: localeCode
            )
            return
        }

        if store.settings.ai.enabled {
            isCompiling = true
            defer { isCompiling = false }
            let prompt = QuickMacroAiEngine.buildCompilePrompt(
                userBrief: brief,
                targetLanguage: targetLanguage,
                existingLabels: existingLabelNames,
                uiLocale: localeCode
            )
            do {
                let raw = try await invokeAi(instruction: prompt, outputLanguage: targetLanguage.aiLanguageCode)
                if let parsed = QuickMacroAiEngine.parseCompiledProposal(
                    from: raw,
                    userBrief: brief,
                    existingCount: store.quickActionMacros.count,
                    targetLanguage: targetLanguage,
                    localeCode: localeCode
                ) {
                    proposal = parsed
                    if let encoded = QuickMacroAiEngine.encodeCache(parsed) {
                        try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                    }
                    return
                }
            } catch {
                compileError = error.localizedDescription
            }
        }

        proposal = QuickMacroAiEngine.compileHeuristically(
            userBrief: brief,
            existingCount: store.quickActionMacros.count,
            targetLanguage: targetLanguage,
            existingLabels: existingLabelNames,
            localeCode: localeCode
        )
    }

    private func invokeAi(instruction: String, outputLanguage: String) async throws -> String {
        if let anchorId = store.selectedMessageId ?? store.messages.first?.id, !anchorId.isEmpty {
            return try await store.client.aiDraftReply(
                messageId: anchorId,
                instruction: instruction,
                outputLanguage: outputLanguage
            ).body
        }
        return try await store.client.aiCompleteText(
            system: "Plume Quick Action Macro Compiler",
            prompt: instruction,
            scenario: "analysis",
            outputLanguage: outputLanguage,
            responseFormat: "json",
            glossary: nil
        ).text
    }

    private func validationBadge(_ validation: QuickActionMacroValidationResult) -> some View {
        if validation.isValid {
            return pillBadge(t("macro_ai.architect.validation_ok"), tint: palette.accentSuccess, background: palette.accentSuccessSoft)
        }
        return pillBadge(
            tf("macro_ai.architect.validation_issues", Int64(validation.issues.count)),
            tint: palette.accentDanger,
            background: palette.accentDangerSoft
        )
    }

    private func sourceBadge(_ proposal: QuickMacroCompiledProposal) -> some View {
        if proposal.fromCache {
            return pillBadge(t("macro_ai.source.cached"), tint: palette.inkSecondary, background: palette.surfaceSubtle)
        }
        switch proposal.sourceMode {
        case .ai:
            return pillBadge(t("macro_ai.source.ai"), tint: palette.accentAi, background: palette.accentAiSoft)
        case .heuristic:
            return pillBadge(t("macro_ai.source.heuristic"), tint: palette.accentWarning, background: palette.accentWarningSoft)
        case .demo:
            return pillBadge(t("macro_ai.source.demo"), tint: palette.accentPrimary, background: palette.accentPrimarySoft)
        }
    }

    private func pillBadge(_ text: String, tint: Color, background: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(background))
            .fixedSize(horizontal: true, vertical: false)
    }
}
