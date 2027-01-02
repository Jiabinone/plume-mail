import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct MailRuleAiArchitectSheetView: View {
    @Bindable package var store: AppStore
    package let initialTargetLanguage: TranslationTargetLanguage
    package let simulationSample: MailRuleSimulationSample

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette

    @State private var promptText: String = ""
    @State private var selectedAccountId: String? = nil
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var candidateRule: MailRule? = nil
    @State private var explanationText: String = ""
    @State private var isGenerating: Bool = false
    @State private var isSaving: Bool = false
    @State private var generationError: String? = nil

    package init(
        store: AppStore,
        initialTargetLanguage: TranslationTargetLanguage,
        simulationSample: MailRuleSimulationSample
    ) {
        self.store = store
        self.initialTargetLanguage = initialTargetLanguage
        self.simulationSample = simulationSample
        self._targetLanguage = State(initialValue: initialTargetLanguage)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private func l(_ key: String) -> String {
        MailRuleAiCopilotL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = l(key)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            sheetHeader

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                    promptStudioCard

                    if let generationError, !generationError.isEmpty {
                        errorStrip(generationError)
                    }

                    if candidateRule != nil {
                        verificationCard
                    } else {
                        emptyPreviewCard
                    }
                }
                .padding(.horizontal, PlumeMetrics.space5)
                .padding(.vertical, PlumeMetrics.space4)
            }

            footerBar
        }
        .frame(width: 780, height: 560)
        .background(palette.canvasDetail)
    }

    private var sheetHeader: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
                    .frame(width: 30, height: 30)
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(l("rules.copilot.architect.title"))
                    .plumeFont(PlumeTypography.windowTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("rules.copilot.architect.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }

            Spacer()

            PlumeIconButton(systemImage: "xmark", size: 26, iconSize: 11) {
                dismiss()
            }
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var promptStudioCard: some View {
        let fieldShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let canGenerate = !promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isGenerating

        return PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space4, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space4), elevation: .card) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                Text(l("rules.copilot.architect.prompt_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)

                TextField(
                    "",
                    text: $promptText,
                    prompt: Text(l("rules.copilot.architect.prompt_placeholder")).foregroundStyle(palette.inkTertiary),
                    axis: .vertical
                )
                .lineLimit(2...4)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, PlumeMetrics.space2 + 2)
                .padding(.vertical, PlumeMetrics.space2)
                .background(fieldShape.fill(palette.surfaceSubtle))
                .overlay(fieldShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

                VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
                    Text(l("rules.copilot.architect.starters_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)

                    PlumeFlowLayout(horizontalSpacing: PlumeMetrics.space2, verticalSpacing: PlumeMetrics.space2) {
                        ForEach(MailRuleArchitectStarter.curated) { starter in
                            Button {
                                promptText = l(starter.promptKey)
                            } label: {
                                Label(l(starter.titleKey), systemImage: starter.iconName)
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .focusEffectDisabled()
                        }
                    }
                }

                HStack(spacing: PlumeMetrics.space3) {
                    HStack(spacing: 6) {
                        Text(l("rules.copilot.architect.account_label"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                        Picker("", selection: $selectedAccountId) {
                            Text(l("rules.copilot.architect.account_all")).tag(String?.none)
                            ForEach(store.accounts) { account in
                                Text(account.displayName.isEmpty ? account.email.address : account.displayName)
                                    .tag(Optional(account.id))
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .controlSize(.small)
                        .focusEffectDisabled()
                    }

                    HStack(spacing: 6) {
                        Text(l("rules.copilot.architect.lang_label"))
                            .plumeFont(PlumeTypography.caption)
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
                    }

                    Spacer()

                    Button {
                        Task { await generateCandidateRule() }
                    } label: {
                        HStack(spacing: 6) {
                            if isGenerating {
                                ProgressView()
                                    .controlSize(.mini)
                                    .scaleEffect(0.75)
                            } else {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            Text(l(isGenerating ? "rules.copilot.architect.generating" : "rules.copilot.architect.generate"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
                    .focusEffectDisabled()
                    .disabled(!canGenerate)
                }

                if !store.settings.ai.enabled && !isDemoActive {
                    HStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkSecondary)
                        Text(l("rules.copilot.architect.ai_disabled_note"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                        Spacer()
                        Button {
                            dismiss()
                            store.selectedSettingsTab = .ai
                        } label: {
                            Text(l("rules.copilot.drawer.ai_disabled_cta"))
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .focusEffectDisabled()
                    }
                }
            }
        }
    }

    private var emptyPreviewCard: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: PlumeMetrics.space4, leading: PlumeMetrics.space4, bottom: PlumeMetrics.space4, trailing: PlumeMetrics.space4), elevation: .flat) {
            HStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                Text(l("rules.copilot.architect.empty_preview"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var verificationCard: some View {
        if let rule = candidateRule {
            let syntheticId = rule.id.isEmpty ? "__architect_candidate__" : rule.id
            let auditCandidate = ruleWithSyntheticId(rule, id: syntheticId)
            let combinedRules = store.mailRules + [auditCandidate]
            let auditReport = MailRuleAuditor.audit(rules: combinedRules)
            let newFindings = auditReport.findings.filter { findingInvolves($0, ruleId: syntheticId) }
            let simOutcome = MailRuleAuditor.simulate(rules: combinedRules, sample: simulationSample, localeCode: localeCode)
            let candidateMatched = simOutcome.steps.first(where: { $0.ruleId == syntheticId })?.outcome == .matched

            PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space4, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space4), elevation: .card) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    Text(l("rules.copilot.architect.preview_section"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)

                    HStack(spacing: PlumeMetrics.space3) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(l("rules.copilot.architect.name_label"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                            SettingsInputField(
                                placeholder: l("rules.copilot.architect.name_label"),
                                text: Binding(
                                    get: { candidateRule?.name ?? "" },
                                    set: { candidateRule?.name = $0 }
                                ),
                                commitOnBlur: false
                            )
                        }
                        .frame(maxWidth: .infinity)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(l("rules.copilot.architect.priority_label"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                            Stepper(
                                value: Binding(
                                    get: { candidateRule?.priority ?? 10 },
                                    set: { candidateRule?.priority = $0 }
                                ),
                                in: -100...999,
                                step: 5
                            ) {
                                Text("\(rule.priority)")
                                    .plumeFont(PlumeTypography.callout)
                                    .monospacedDigit()
                            }
                        }
                    }

                    Toggle(
                        l("rules.copilot.architect.stop_label"),
                        isOn: Binding(
                            get: { candidateRule?.stopProcessing ?? false },
                            set: { candidateRule?.stopProcessing = $0 }
                        )
                    )
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .focusEffectDisabled()

                    VStack(alignment: .leading, spacing: 6) {
                        summaryPillRow(
                            label: l("rules.copilot.architect.conditions_label"),
                            value: MailRuleHelper.conditionSummary(for: rule, localeCode: localeCode),
                            tint: palette.accentPrimary,
                            soft: palette.accentPrimarySoft
                        )
                        summaryPillRow(
                            label: l("rules.copilot.architect.actions_label"),
                            value: MailRuleHelper.actionSummary(for: rule, localeCode: localeCode),
                            tint: palette.accentAi,
                            soft: palette.accentAiSoft
                        )
                    }

                    if !explanationText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(l("rules.copilot.architect.explanation_label"))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                            Text(explanationText)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(PlumeMetrics.space2 + 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    }

                    SettingsRowDivider()

                    conflictImpactBox(newFindings: newFindings)

                    dryRunPreviewBox(matched: candidateMatched, sample: simulationSample)
                }
            }
        }
    }

    private func summaryPillRow(label: String, value: String, tint: Color, soft: Color) -> some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Text(label)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(tint)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(soft))

            Text(value)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func conflictImpactBox(newFindings: [MailRuleAuditFinding]) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let hasIssues = !newFindings.isEmpty
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: hasIssues ? "exclamationmark.triangle.fill" : "checkmark.shield.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(hasIssues ? palette.accentWarning : palette.accentSuccess)
                Text(
                    hasIssues
                        ? lf("rules.copilot.architect.conflict_detected", Int64(newFindings.count))
                        : lf("rules.copilot.architect.conflict_clear", Int64(store.mailRules.count))
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
            }

            ForEach(newFindings) { finding in
                Text("• \(finding.localizedExplanation(localeCode: localeCode))")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(hasIssues ? palette.accentWarningSoft : palette.accentSuccessSoft))
        .overlay(shape.strokeBorder((hasIssues ? palette.accentWarning : palette.accentSuccess).opacity(0.28), lineWidth: 1))
    }

    private func dryRunPreviewBox(matched: Bool, sample: MailRuleSimulationSample) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: matched ? "checkmark.circle.fill" : "minus.circle")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(matched ? palette.accentSuccess : palette.inkSecondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(l("rules.copilot.architect.dryrun_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                Text("\(l(matched ? "rules.copilot.architect.dryrun_matched" : "rules.copilot.architect.dryrun_not_matched")) — \(sample.subject)")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
        }
    }

    private func errorStrip(_ text: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(palette.accentDanger)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.accentDangerSoft))
    }

    private var footerBar: some View {
        let normalized = candidateRule.map { MailRuleHelper.normalizedForEditor($0) }
        let validationError = normalized.flatMap { MailRuleHelper.clientValidationError(for: $0, localeCode: localeCode) }

        return SettingsFooterBar {
            if let validationError {
                Text(validationError)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .lineLimit(1)
            }

            Spacer()

            Button(l("rules.copilot.architect.cancel")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            .focusEffectDisabled()

            if let normalized {
                Button {
                    dismiss()
                    store.openNewRuleEditor(template: normalized)
                } label: {
                    Text(l("rules.copilot.architect.open_editor"))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
                .focusEffectDisabled()

                Button {
                    Task { await saveCandidateRule(normalized) }
                } label: {
                    Text(l(isSaving ? "rules.copilot.architect.saving" : "rules.copilot.architect.save"))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
                .focusEffectDisabled()
                .disabled(validationError != nil || isSaving)
            }
        }
    }

    // MARK: - Actions & Verification Helpers

    private func generateCandidateRule() async {
        let trimmed = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isGenerating else { return }
        generationError = nil
        isGenerating = true
        defer { isGenerating = false }

        if isDemoActive {
            let synth = MailRuleAiCopilotEngine.demoArchitectRule(
                prompt: trimmed,
                existingRules: store.mailRules,
                accountId: selectedAccountId,
                targetLanguage: targetLanguage,
                localeCode: localeCode
            )
            candidateRule = MailRuleHelper.normalizedForEditor(synth.rule)
            explanationText = synth.explanation
            return
        }

        if store.settings.ai.enabled {
            do {
                let parsed = try await store.client.aiParseMailRule(
                    prompt: trimmed,
                    accountId: selectedAccountId,
                    targetLanguage: targetLanguage.aiLanguageCode
                )
                candidateRule = MailRuleHelper.normalizedForEditor(parsed.rule)
                explanationText = parsed.explanation
                return
            } catch {
                generationError = error.localizedDescription
            }
        }

        let fallback = MailRuleAiCopilotEngine.demoArchitectRule(
            prompt: trimmed,
            existingRules: store.mailRules,
            accountId: selectedAccountId,
            targetLanguage: targetLanguage,
            localeCode: localeCode
        )
        candidateRule = MailRuleHelper.normalizedForEditor(fallback.rule)
        explanationText = fallback.explanation
    }

    private func saveCandidateRule(_ rule: MailRule) async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        let saved = await store.saveMailRule(rule)
        if saved {
            dismiss()
        } else {
            generationError = store.ruleErrorMessage ?? l("rules.copilot.fix.save_failed")
        }
    }

    private func ruleWithSyntheticId(_ rule: MailRule, id: String) -> MailRule {
        var copy = rule
        copy.id = id
        return copy
    }

    private func findingInvolves(_ finding: MailRuleAuditFinding, ruleId: String) -> Bool {
        if finding.editableRuleId == ruleId { return true }
        switch finding.kind {
        case let .duplicateRule(primaryRuleId, duplicateRuleId):
            return primaryRuleId == ruleId || duplicateRuleId == ruleId
        case let .shadowedByStopProcessing(blockerRuleId, shadowedRuleId):
            return blockerRuleId == ruleId || shadowedRuleId == ruleId
        case let .conflictingActions(firstRuleId, secondRuleId, _):
            return firstRuleId == ruleId || secondRuleId == ruleId
        case let .emptyOrNoopRule(targetRuleId):
            return targetRuleId == ruleId
        }
    }
}
