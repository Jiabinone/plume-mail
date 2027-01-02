import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

// MARK: - Smart Mail Rules Conflict Auditor & Live Dry-Run Simulator

package struct RulesAuditorAndSimulatorView: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var isAuditExpanded: Bool = true
    @State var isSimulatorExpanded: Bool = true
    @State var sample: MailRuleSimulationSample = MailRuleAuditor.demoPresets(localeCode: "en")[0].sample
    @State var hasEditedSample: Bool = false
    @State var showAiCopilotDrawer: Bool = false
    @State var aiTargetLanguage: TranslationTargetLanguage = .en
    @State var hasInitializedAiLanguage: Bool = false
    @State var aiAnalysis: MailRuleAiAuditAnalysis? = nil
    @State var isRunningAiCopilot: Bool = false
    @State var aiCopilotError: String? = nil
    @State var aiCopilotTask: Task<Void, Never>? = nil
    @State var appliedFixFeedback: String? = nil
    @State var lastUndoRuleSnapshot: MailRule? = nil
    @State var showAiArchitectSheet: Bool = false

    var locale: String { store.effectiveLocaleCode }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    func t(_ key: String) -> String {
        MailRuleAuditorL10n.string(key, localeCode: locale)
    }

    func tf(_ key: String, _ arguments: CVarArg...) -> String {
        let template = t(key)
        return String(format: template, locale: Locale(identifier: locale), arguments: arguments)
    }

    package var body: some View {
        let report = MailRuleAuditor.audit(rules: store.mailRules)
        let outcome = MailRuleAuditor.simulate(rules: store.mailRules, sample: sample, localeCode: locale)

        VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
            auditHealthCard(report: report)
            if showAiCopilotDrawer {
                aiCopilotDrawerSection
            }
            simulatorCard(outcome: outcome)
        }
        .onAppear {
            if !hasInitializedAiLanguage {
                hasInitializedAiLanguage = true
                aiTargetLanguage = TranslationTargetLanguage.from(code: locale)
            }
            if !hasEditedSample, let firstPreset = MailRuleAuditor.demoPresets(localeCode: locale).first {
                sample = firstPreset.sample
            }
        }
        .onDisappear {
            aiCopilotTask?.cancel()
            aiCopilotTask = nil
        }
        .onChange(of: store.effectiveLocaleCode) { _, newLocale in
            if !hasEditedSample, let firstPreset = MailRuleAuditor.demoPresets(localeCode: newLocale).first {
                sample = firstPreset.sample
            }
        }
        .onChange(of: store.mailRules) { _, _ in
            if showAiCopilotDrawer {
                scheduleAiCopilot(forceRefresh: false)
            }
        }
        .sheet(isPresented: $showAiArchitectSheet) {
            MailRuleAiArchitectSheetView(
                store: store,
                initialTargetLanguage: aiTargetLanguage,
                simulationSample: sample
            )
        }
    }

    // MARK: - Health Audit Strip Card

    private func auditHealthCard(report: MailRuleAuditReport) -> some View {
        SettingsSectionCard(
            title: t("rules.auditor.section"),
            headerAccessory: {
                HStack(spacing: PlumeMetrics.space2) {
                    auditStatusBadge(report: report)

                    if !report.isHealthy {
                        Button {
                            withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                                isAuditExpanded.toggle()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(t(isAuditExpanded ? "rules.auditor.toggle_collapse" : "rules.auditor.toggle_expand"))
                                    .lineLimit(1)
                                Image(systemName: isAuditExpanded ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                Text(tf("rules.auditor.summary", Int64(report.auditedRuleCount), Int64(report.disabledRuleCount)))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                PlumeFlowLayout(horizontalSpacing: PlumeMetrics.space2, verticalSpacing: PlumeMetrics.space2) {
                    Button {
                        toggleAiCopilotDrawer()
                    } label: {
                        Label(aiL("rules.copilot.entry.button"), systemImage: "sparkles")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: showAiCopilotDrawer ? .primary : .secondary, compact: true))
                    .focusEffectDisabled()
                    .help(aiL("rules.copilot.entry.button_help"))

                    Button {
                        showAiArchitectSheet = true
                    } label: {
                        Label(aiL("rules.copilot.entry.architect"), systemImage: "wand.and.stars")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                    .help(aiL("rules.copilot.entry.architect_help"))
                }
            }

            if !report.isHealthy && isAuditExpanded {
                SettingsRowDivider()
                ForEach(Array(report.findings.enumerated()), id: \.element.id) { index, finding in
                    if index > 0 {
                        SettingsRowDivider()
                    }
                    auditFindingRow(finding)
                }
            }
        }
    }

    private func auditStatusBadge(report: MailRuleAuditReport) -> some View {
        let icon: String
        let text: String
        let fg: Color
        let bg: Color

        if report.auditedRuleCount == 0 && report.findings.isEmpty {
            icon = "slider.horizontal.3"
            text = t("rules.auditor.badge.empty")
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        } else if report.isHealthy {
            icon = "checkmark.shield.fill"
            text = t("rules.auditor.badge.healthy")
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        } else {
            let hasErrors = report.errorCount > 0
            icon = hasErrors ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill"
            text = report.issueCount == 1
                ? t("rules.auditor.badge.issues_one")
                : tf("rules.auditor.badge.issues_many", Int64(report.issueCount))
            fg = hasErrors ? palette.accentDanger : palette.accentWarning
            bg = hasErrors ? palette.accentDangerSoft : palette.accentWarningSoft
        }

        return HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 8.5)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(bg))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func auditFindingRow(_ finding: MailRuleAuditFinding) -> some View {
        let tone = severityTone(finding.severity)
        let targetRule = store.mailRules.first(where: { $0.id == finding.editableRuleId })

        return HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                    .fill(tone.soft)
                    .frame(width: 26, height: 26)
                Image(systemName: tone.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tone.solid)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(finding.localizedTitle(localeCode: locale))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(finding.localizedExplanation(localeCode: locale))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let targetRule {
                Button {
                    store.openEditRuleEditor(targetRule)
                } label: {
                    Text(t("rules.auditor.edit_rule"))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
            }
        }
    }

    private func severityTone(_ severity: MailRuleAuditSeverity) -> (icon: String, solid: Color, soft: Color) {
        switch severity {
        case .error:
            ("xmark.octagon.fill", palette.accentDanger, palette.accentDangerSoft)
        case .warning:
            ("exclamationmark.triangle.fill", palette.accentWarning, palette.accentWarningSoft)
        case .info:
            ("info.circle.fill", palette.accentPrimary, palette.accentPrimarySoft)
        }
    }

    // MARK: - Live Dry-Run Simulator Card

    private func simulatorCard(outcome: MailRuleSimulationOutcome) -> some View {
        let presets = MailRuleAuditor.demoPresets(localeCode: locale)

        return SettingsSectionCard(
            title: t("rules.simulator.section"),
            headerAccessory: {
                HStack(spacing: PlumeMetrics.space2) {
                    Button {
                        if let detail = store.selectedDetail {
                            sample = MailRuleSimulationSample.from(detail: detail)
                            hasEditedSample = true
                        }
                    } label: {
                        Label(t("rules.simulator.use_selected"), systemImage: "envelope.open")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                    .disabled(store.selectedDetail == nil)
                    .help(t("rules.simulator.use_selected_help"))

                    Button {
                        withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                            isSimulatorExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(t(isSimulatorExpanded ? "rules.simulator.toggle_collapse" : "rules.simulator.toggle_expand"))
                            Image(systemName: isSimulatorExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }
            }
        ) {
            Text(t("rules.simulator.subtitle"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if isSimulatorExpanded {
                // Quick Demo Presets Strip
                VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
                    Text(t("rules.simulator.presets_label"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    PlumeFlowLayout(horizontalSpacing: PlumeMetrics.space2, verticalSpacing: PlumeMetrics.space2) {
                        ForEach(Array(presets.enumerated()), id: \.offset) { _, preset in
                            Button {
                                sample = preset.sample
                                hasEditedSample = true
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "play.circle")
                                        .font(.system(size: 11, weight: .medium))
                                    Text(preset.title)
                                }
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .focusEffectDisabled()
                        }
                    }
                }

                // Sample Inputs
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(spacing: PlumeMetrics.space2) {
                        labeledInput(
                            title: t("rules.simulator.field.from_address"),
                            placeholder: t("rules.simulator.field.from_address_placeholder"),
                            text: sampleBinding(\.fromAddress)
                        )
                        labeledInput(
                            title: t("rules.simulator.field.from_name"),
                            placeholder: t("rules.simulator.field.from_name_placeholder"),
                            text: sampleBinding(\.fromName)
                        )
                    }

                    labeledInput(
                        title: t("rules.simulator.field.subject"),
                        placeholder: t("rules.simulator.field.subject_placeholder"),
                        text: sampleBinding(\.subject)
                    )

                    labeledInput(
                        title: t("rules.simulator.field.snippet"),
                        placeholder: t("rules.simulator.field.snippet_placeholder"),
                        text: sampleBinding(\.snippet)
                    )

                    PlumeFlowLayout(horizontalSpacing: PlumeMetrics.space4, verticalSpacing: PlumeMetrics.space2) {
                        Toggle(t("rules.simulator.field.has_attachment"), isOn: sampleBinding(\.hasAttachment))
                            .toggleStyle(.checkbox)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .focusEffectDisabled()

                        Toggle(t("rules.simulator.field.has_unsubscribe"), isOn: sampleBinding(\.hasUnsubscribe))
                            .toggleStyle(.checkbox)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .focusEffectDisabled()

                        HStack(spacing: 6) {
                            Text(t("rules.simulator.field.category"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)

                            Picker("", selection: sampleBinding(\.category)) {
                                ForEach(MailCategory.allCases) { category in
                                    Text(category.localizedTitle(localeCode: locale))
                                        .tag(category)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .controlSize(.small)
                            .focusEffectDisabled()
                        }
                    }
                    .padding(.top, 2)
                }

                SettingsRowDivider()

                // Predicted Outcome Pills
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    Text(t("rules.simulator.outcome.title"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    predictedOutcomePills(outcome: outcome)
                }

                SettingsRowDivider()

                // Execution Trace
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    Text(t("rules.simulator.trace.title"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    if outcome.steps.isEmpty {
                        Text(t("rules.simulator.trace.empty"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
                            ForEach(outcome.steps) { step in
                                traceStepRow(step)
                            }
                        }
                    }
                }
            }
        }
    }

    private func sampleBinding<T>(_ keyPath: WritableKeyPath<MailRuleSimulationSample, T>) -> Binding<T> {
        Binding(
            get: { sample[keyPath: keyPath] },
            set: { newValue in
                sample[keyPath: keyPath] = newValue
                hasEditedSample = true
            }
        )
    }

    private func labeledInput(title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            SettingsInputField(
                placeholder: placeholder,
                text: text,
                commitOnBlur: false
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func predictedOutcomePills(outcome: MailRuleSimulationOutcome) -> some View {
        if outcome.matchedCount == 0 {
            outcomePill(
                icon: "tray",
                text: t("rules.simulator.outcome.none"),
                foreground: palette.inkSecondary,
                background: palette.surfaceSubtle
            )
        } else {
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                outcomePill(
                    icon: "checkmark.circle.fill",
                    text: tf("rules.simulator.outcome.matched_count", Int64(outcome.matchedCount)),
                    foreground: palette.accentSuccess,
                    background: palette.accentSuccessSoft
                )

                if outcome.delete {
                    outcomePill(
                        icon: "trash.fill",
                        text: t("rules.simulator.outcome.delete"),
                        foreground: palette.accentDanger,
                        background: palette.accentDangerSoft
                    )
                } else if outcome.archive {
                    outcomePill(
                        icon: "archivebox.fill",
                        text: t("rules.simulator.outcome.archive"),
                        foreground: palette.accentPrimary,
                        background: palette.accentPrimarySoft
                    )
                } else if let folder = outcome.finalFolder {
                    outcomePill(
                        icon: "folder.fill",
                        text: tf("rules.simulator.outcome.folder", folder),
                        foreground: palette.accentPrimary,
                        background: palette.accentPrimarySoft
                    )
                }

                if let categoryRaw = outcome.finalCategory {
                    let catTitle = MailCategory(rawValue: categoryRaw)?.localizedTitle(localeCode: locale) ?? categoryRaw
                    outcomePill(
                        icon: "tag.fill",
                        text: tf("rules.simulator.outcome.category", catTitle),
                        foreground: palette.accentAi,
                        background: palette.accentAiSoft
                    )
                }

                if outcome.markRead == true {
                    outcomePill(
                        icon: "envelope.open.fill",
                        text: t("rules.simulator.outcome.mark_read"),
                        foreground: palette.inkPrimary,
                        background: palette.surfaceSubtle
                    )
                }

                if outcome.star == true {
                    outcomePill(
                        icon: "star.fill",
                        text: t("rules.simulator.outcome.star"),
                        foreground: palette.accentStar,
                        background: palette.accentStarSoft
                    )
                }

                if let needsReply = outcome.markNeedsReply {
                    outcomePill(
                        icon: needsReply ? "arrowshape.turn.up.left.fill" : "checkmark",
                        text: t(needsReply ? "rules.simulator.outcome.needs_reply_yes" : "rules.simulator.outcome.needs_reply_no"),
                        foreground: needsReply ? palette.accentWarning : palette.inkSecondary,
                        background: needsReply ? palette.accentWarningSoft : palette.surfaceSubtle
                    )
                }

                if let stopper = outcome.stoppedByRuleName {
                    outcomePill(
                        icon: "hand.raised.fill",
                        text: tf("rules.simulator.outcome.stopped_by", stopper),
                        foreground: palette.accentWarning,
                        background: palette.accentWarningSoft
                    )
                }
            }
        }
    }

    private func outcomePill(icon: String, text: String, foreground: Color, background: Color) -> some View {
        HStack(spacing: 4.5) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(background))
    }

    private func traceStepRow(_ step: MailRuleSimulationStep) -> some View {
        let style = stepStyle(step.outcome)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                Image(systemName: style.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(style.tint)
                    .frame(width: 16)

                Text(step.ruleName)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(step.outcome == .disabled ? palette.inkTertiary : palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if step.stoppedProcessing {
                    Text(t("rules.simulator.step.stop_badge"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentWarning)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.accentWarningSoft))
                }

                Spacer(minLength: PlumeMetrics.space2)

                Text(style.label)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(style.tint)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(style.pillBg))
            }

            if step.outcome == .matched, !step.appliedActionSummaries.isEmpty {
                Text("→ \(step.appliedActionSummaries.joined(separator: locale.lowercased().hasPrefix("zh") ? "、" : ", "))")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.leading, 24)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, PlumeMetrics.space1 + 3)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(
            shape.strokeBorder(
                step.outcome == .matched ? palette.accentSuccess.opacity(0.28) : palette.borderSubtle,
                lineWidth: 1
            )
        )
    }

    private func stepStyle(_ outcome: MailRuleSimulationStepOutcome) -> (icon: String, label: String, tint: Color, pillBg: Color) {
        switch outcome {
        case .matched:
            ("checkmark.circle.fill", t("rules.simulator.step.matched"), palette.accentSuccess, palette.accentSuccessSoft)
        case .notMatched:
            ("minus.circle", t("rules.simulator.step.not_matched"), palette.inkTertiary, palette.surfaceSubtle)
        case .skippedAfterStop:
            ("hand.raised.fill", t("rules.simulator.step.skipped_after_stop"), palette.accentWarning, palette.accentWarningSoft)
        case .disabled:
            ("pause.circle", t("rules.simulator.step.disabled"), palette.inkTertiary, palette.surfaceSubtle)
        }
    }
}
