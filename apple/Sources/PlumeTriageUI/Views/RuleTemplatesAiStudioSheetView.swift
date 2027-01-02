import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct RuleTemplatesAiStudioSheetView: View {
    private enum StudioTab: String, CaseIterable, Identifiable {
        case expander
        case dryRun

        var id: String { rawValue }
    }

    @Bindable package var store: AppStore
    package let localeCode: String
    package let isDemoActive: Bool
    @Binding package var selectedTemplateId: String
    @Binding package var selectedLanguages: [RuleTemplateAiLanguagePack]
    @Binding package var customPrompt: String
    @Binding package var enabledConditionIds: Set<String>
    package let plan: RuleTemplateAiLocalizedPlan
    package let isCompiling: Bool
    package let isInstalling: Bool
    package let errorMessage: String?
    package let installFeedback: String?
    package let onCompile: (Bool) -> Void
    package let onRerunDryRun: () -> Void
    package let onInstallLocalized: () -> Void
    package let onOpenInEditor: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: StudioTab = .expander
    @State private var docLanguage: TranslationTargetLanguage
    @State private var docMarkdown: String = ""
    @State private var isPolishingDoc: Bool = false
    @State private var copiedMarkdown: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        localeCode: String,
        isDemoActive: Bool,
        selectedTemplateId: Binding<String>,
        selectedLanguages: Binding<[RuleTemplateAiLanguagePack]>,
        customPrompt: Binding<String>,
        enabledConditionIds: Binding<Set<String>>,
        plan: RuleTemplateAiLocalizedPlan,
        isCompiling: Bool,
        isInstalling: Bool,
        errorMessage: String?,
        installFeedback: String?,
        onCompile: @escaping (Bool) -> Void,
        onRerunDryRun: @escaping () -> Void,
        onInstallLocalized: @escaping () -> Void,
        onOpenInEditor: @escaping () -> Void
    ) {
        self.store = store
        self.localeCode = localeCode
        self.isDemoActive = isDemoActive
        self._selectedTemplateId = selectedTemplateId
        self._selectedLanguages = selectedLanguages
        self._customPrompt = customPrompt
        self._enabledConditionIds = enabledConditionIds
        self.plan = plan
        self.isCompiling = isCompiling
        self.isInstalling = isInstalling
        self.errorMessage = errorMessage
        self.installFeedback = installFeedback
        self.onCompile = onCompile
        self.onRerunDryRun = onRerunDryRun
        self.onInstallLocalized = onInstallLocalized
        self.onOpenInEditor = onOpenInEditor
        self._docLanguage = State(initialValue: TranslationTargetLanguage.from(code: localeCode))
    }

    private func t(_ key: String) -> String {
        RuleTemplatesAiL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let template = t(key)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private var activeConditionCount: Int {
        plan.conditionDiffs.filter { enabledConditionIds.contains($0.id) }.count
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            tabBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            Group {
                switch activeTab {
                case .expander:
                    expanderTabContent
                case .dryRun:
                    dryRunTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .onAppear { regeneratePolicyMarkdown() }
        .onChange(of: docLanguage) { _, _ in regeneratePolicyMarkdown() }
        .onChange(of: plan.generatedAtTs) { _, _ in regeneratePolicyMarkdown() }
        .onChange(of: enabledConditionIds) { _, _ in regeneratePolicyMarkdown() }
        .onDisappear { copyResetTask?.cancel() }
    }

    // MARK: - Header & Tabs

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
                    .frame(width: 34, height: 34)
                Image(systemName: "globe")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(t("rules.ai_localizer.studio.title"))
                    .plumeFont(PlumeTypography.windowTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(t("rules.ai_localizer.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if plan.factCheck.emptyWildcardBlockedCount > 0 {
                pillBadge(
                    tf("rules.ai_localizer.badge.fact_guard_blocked", Int64(plan.factCheck.emptyWildcardBlockedCount)),
                    tint: palette.accentWarning,
                    background: palette.accentWarningSoft
                )
            } else {
                pillBadge(
                    tf("rules.ai_localizer.badge.fact_guard", Int64(activeConditionCount), Int64(plan.factCheck.validActionCount)),
                    tint: palette.accentSuccess,
                    background: palette.accentSuccessSoft
                )
            }

            PlumeIconButton(systemImage: "xmark", size: 26, iconSize: 11) {
                dismiss()
            }
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList.opacity(0.6))
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(StudioTab.allCases) { tab in
                let active = activeTab == tab
                let key = tab == .expander
                    ? "rules.ai_localizer.studio.tab.expander"
                    : "rules.ai_localizer.studio.tab.dry_run"
                Button {
                    withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                        activeTab = tab
                    }
                } label: {
                    Text(t(key))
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

    // MARK: - Tab 1: Multilingual Expander & NL Customizer

    private var expanderTabContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                controlsCard
                compiledDraftCard
                conditionsDiffCard
                actionsCard
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var controlsCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(t("rules.ai_localizer.studio.template_label"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 112, alignment: .leading)

                Picker("", selection: $selectedTemplateId) {
                    ForEach(MailRuleTemplate.builtInTemplates()) { tpl in
                        Text(RuleTemplatesAndPortabilityL10n.string(tpl.titleKey, localeCode: localeCode))
                            .tag(tpl.id)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .onChange(of: selectedTemplateId) { _, _ in
                    onCompile(false)
                }

                Spacer(minLength: 0)
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                Text(t("rules.ai_localizer.studio.languages_label"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 112, alignment: .leading)
                    .padding(.top, 4)

                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(RuleTemplateAiLanguagePack.allCases) { pack in
                        let selected = selectedLanguages.contains(pack)
                        Button {
                            toggleLanguagePack(pack)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 10.5))
                                Text(pack.shortTag)
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(.semibold)
                            }
                            .foregroundStyle(selected ? palette.accentPrimary : palette.inkSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(selected ? palette.accentPrimarySoft : palette.surfaceSubtle))
                            .overlay(Capsule().strokeBorder(selected ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                    }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(t("rules.ai_localizer.studio.nl_label"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                HStack(spacing: PlumeMetrics.space2) {
                    SettingsInputField(
                        placeholder: t("rules.ai_localizer.studio.nl_placeholder"),
                        text: $customPrompt,
                        commitOnBlur: false,
                        onCommit: { onCompile(true) }
                    )

                    Button {
                        onCompile(true)
                    } label: {
                        HStack(spacing: 5) {
                            if isCompiling {
                                ProgressView().controlSize(.mini).scaleEffect(0.75)
                            } else {
                                Image(systemName: "sparkles")
                            }
                            Text(t(isCompiling ? "rules.ai_localizer.studio.compiling" : "rules.ai_localizer.studio.compile_btn"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .focusEffectDisabled()
                    .disabled(isCompiling)
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var compiledDraftCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let riskColors: (Color, Color) = switch plan.riskLevel {
        case .low: (palette.accentSuccess, palette.accentSuccessSoft)
        case .moderate: (palette.accentWarning, palette.accentWarningSoft)
        case .high: (palette.accentDanger, palette.accentDangerSoft)
        }
        let matchKey = plan.matchMode == .all
            ? "rules.ai_localizer.studio.match_mode.all"
            : "rules.ai_localizer.studio.match_mode.any"

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(t("rules.ai_localizer.studio.compiled_rule"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                Spacer(minLength: 0)
                pillBadge(t(matchKey), tint: palette.accentPrimary, background: palette.accentPrimarySoft)
                pillBadge(plan.riskLevel.localizedLabel(localeCode: localeCode), tint: riskColors.0, background: riskColors.1)
            }

            Text(plan.localizedRuleName)
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)

            Text(plan.ruleSummary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)

            if !plan.safetyAdvice.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: plan.riskLevel == .low ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(riskColors.0)
                        .padding(.top, 1)
                    Text(plan.safetyAdvice)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(PlumeMetrics.space2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(riskColors.1.opacity(0.65)))
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var conditionsDiffCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack {
                Text(t("rules.ai_localizer.studio.conditions_header"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 0)
                Text(tf("rules.ai_localizer.studio.conditions_limit", Int64(activeConditionCount), Int64(plan.conditionDiffs.count)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
            }

            ForEach(plan.conditionDiffs) { diff in
                let isEnabled = enabledConditionIds.contains(diff.id)
                let canToggleOn = isEnabled || activeConditionCount < 10
                Button {
                    toggleConditionDiff(diff, canToggleOn: canToggleOn)
                } label: {
                    HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                        Image(systemName: isEnabled ? "checkmark.square.fill" : "square")
                            .font(.system(size: 13))
                            .foregroundStyle(isEnabled ? palette.accentPrimary : palette.inkTertiary)
                            .padding(.top, 2)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                pillBadge(
                                    t(diff.isFromBaseTemplate ? "rules.ai_localizer.studio.tag.base" : "rules.ai_localizer.studio.tag.ai_added"),
                                    tint: diff.isFromBaseTemplate ? palette.inkSecondary : palette.accentAi,
                                    background: diff.isFromBaseTemplate ? palette.surfaceSubtle : palette.accentAiSoft
                                )
                                pillBadge(diff.languageCode, tint: palette.accentPrimary, background: palette.accentPrimarySoft)
                                Text("\(diff.field.localizedTitle(localeCode: localeCode)) \(diff.op.localizedTitle(localeCode: localeCode)) \"\(diff.value)\"")
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                                    .foregroundStyle(isEnabled ? palette.inkPrimary : palette.inkTertiary)
                                    .lineLimit(1)
                            }
                            Text(diff.bilingualReason)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(PlumeMetrics.space2)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(isEnabled ? 1 : 0.45)))
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .disabled(!canToggleOn)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var actionsCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(t("rules.ai_localizer.studio.actions_header"))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)

            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(plan.actions) { action in
                    let label = MailRuleHelper.actionSummary(
                        for: MailRule(name: "x", conditions: [], actions: [action]),
                        localeCode: localeCode
                    )
                    pillBadge(label, tint: palette.accentSuccess, background: palette.accentSuccessSoft)
                }
                if plan.stopProcessing {
                    pillBadge(t("rules.ai_localizer.studio.stop_processing"), tint: palette.accentWarning, background: palette.accentWarningSoft)
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 2: Live Dry-Run & 7-Language Policy Doc

    private var dryRunTabContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(tf("rules.ai_localizer.studio.dry_run.summary", Int64(plan.matchSamples.count)))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    if plan.potentialFalsePositiveCount > 0 {
                        pillBadge(
                            tf("rules.ai_localizer.drawer.fp_count", Int64(plan.potentialFalsePositiveCount)),
                            tint: palette.accentWarning,
                            background: palette.accentWarningSoft
                        )
                    }
                    Spacer(minLength: 0)
                    Button(action: onRerunDryRun) {
                        Label(t("rules.ai_localizer.studio.dry_run.rerun"), systemImage: "play.circle")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                }

                if plan.matchSamples.isEmpty {
                    let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    Text(t("rules.ai_localizer.studio.dry_run.empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(PlumeMetrics.space4)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .background(shape.fill(palette.surfaceCard))
                        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                } else {
                    ForEach(plan.matchSamples) { sample in
                        dryRunSampleCard(sample)
                    }
                }

                policyDocumentCard
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func dryRunSampleCard(_ sample: RuleTemplateAiMatchSample) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                pillBadge(sample.detectedLanguage, tint: palette.accentAi, background: palette.accentAiSoft)
                pillBadge(
                    t(sample.potentialFalsePositive ? "rules.ai_localizer.studio.dry_run.fp_badge" : "rules.ai_localizer.studio.dry_run.safe_badge"),
                    tint: sample.potentialFalsePositive ? palette.accentWarning : palette.accentSuccess,
                    background: sample.potentialFalsePositive ? palette.accentWarningSoft : palette.accentSuccessSoft
                )
                Spacer(minLength: 0)
                Text(sample.sender)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Text(sample.subject)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)

            if !sample.matchedConditionValues.isEmpty {
                HStack(spacing: 5) {
                    Text(t("rules.ai_localizer.studio.dry_run.matched_terms"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                    ForEach(sample.matchedConditionValues, id: \.self) { val in
                        pillBadge(val, tint: palette.accentPrimary, background: palette.accentPrimarySoft)
                    }
                }
            }

            Text(sample.explanation)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(
            shape.strokeBorder(
                sample.potentialFalsePositive ? palette.accentWarning.opacity(0.45) : palette.borderSubtle,
                lineWidth: 1
            )
        )
    }

    private var policyDocumentCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(t("rules.ai_localizer.studio.doc.header"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                Spacer(minLength: 0)

                Text(t("rules.ai_localizer.studio.doc.language"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)

                Picker("", selection: $docLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: 130)

                if store.settings.ai.enabled && !isDemoActive {
                    Button {
                        Task { await polishPolicyDocWithAi() }
                    } label: {
                        HStack(spacing: 4) {
                            if isPolishingDoc {
                                ProgressView().controlSize(.mini).scaleEffect(0.7)
                            } else {
                                Image(systemName: "sparkles")
                            }
                            Text(t(isPolishingDoc ? "rules.ai_localizer.studio.doc.polishing" : "rules.ai_localizer.studio.doc.ai_polish"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                    .disabled(isPolishingDoc)
                }

                Button {
                    copyPolicyMarkdown()
                } label: {
                    Label(
                        t(copiedMarkdown ? "rules.ai_localizer.studio.doc.copied" : "rules.ai_localizer.studio.doc.copy"),
                        systemImage: copiedMarkdown ? "checkmark" : "doc.on.doc"
                    )
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
            }

            Text(docMarkdown)
                .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(PlumeMetrics.space2 + 2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let errorMessage, !errorMessage.isEmpty {
                Text(errorMessage)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.accentWarning)
                    .lineLimit(1)
            } else if let installFeedback, !installFeedback.isEmpty {
                Text(installFeedback)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.accentSuccess)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Button(t("rules.ai_localizer.studio.close")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
            .focusEffectDisabled()

            Button {
                onOpenInEditor()
                dismiss()
            } label: {
                Label(t("rules.ai_localizer.drawer.open_editor"), systemImage: "slider.horizontal.3")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
            .focusEffectDisabled()
            .disabled(isInstalling)

            Button {
                onInstallLocalized()
            } label: {
                HStack(spacing: 5) {
                    if isInstalling {
                        ProgressView().controlSize(.mini).scaleEffect(0.75)
                    } else {
                        Image(systemName: "checkmark.seal.fill")
                    }
                    Text(t(isInstalling ? "rules.ai_localizer.drawer.installing" : "rules.ai_localizer.drawer.install_localized"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary))
            .focusEffectDisabled()
            .disabled(isInstalling || activeConditionCount == 0)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.6))
    }

    // MARK: - Helpers

    private func toggleLanguagePack(_ pack: RuleTemplateAiLanguagePack) {
        if selectedLanguages.contains(pack) {
            guard selectedLanguages.count > 1 else { return }
            selectedLanguages.removeAll { $0 == pack }
        } else {
            selectedLanguages.append(pack)
        }
        onCompile(false)
    }

    private func toggleConditionDiff(_ diff: RuleTemplateAiConditionDiff, canToggleOn: Bool) {
        if enabledConditionIds.contains(diff.id) {
            guard enabledConditionIds.count > 1 else { return }
            enabledConditionIds.remove(diff.id)
        } else if canToggleOn {
            enabledConditionIds.insert(diff.id)
        }
        onRerunDryRun()
    }

    private func regeneratePolicyMarkdown() {
        docMarkdown = RuleTemplatesAiEngine.buildPolicyMarkdown(
            plan: plan,
            enabledConditionIds: enabledConditionIds,
            targetLanguage: docLanguage,
            localeCode: localeCode
        )
    }

    @MainActor
    private func polishPolicyDocWithAi() async {
        isPolishingDoc = true
        defer { isPolishingDoc = false }
        let base = RuleTemplatesAiEngine.buildPolicyMarkdown(
            plan: plan,
            enabledConditionIds: enabledConditionIds,
            targetLanguage: docLanguage,
            localeCode: localeCode
        )
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        do {
            let res = try await store.client.aiTranslateText(
                subject: "Plume Mail Rule Policy Document",
                body: base,
                targetLanguage: docLanguage.aiLanguageCode,
                tone: TranslationTone.formal.rawValue,
                glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
            )
            let cleaned = res.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty {
                docMarkdown = cleaned
            }
        } catch {
            docMarkdown = base
        }
    }

    private func copyPolicyMarkdown() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(docMarkdown, forType: .string)
        copiedMarkdown = true
        store.showActionToast(t("rules.ai_localizer.studio.doc.copied"))
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1_600))
            if !Task.isCancelled {
                copiedMarkdown = false
            }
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
