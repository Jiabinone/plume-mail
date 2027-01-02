import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct MailRuleAiCopilotDrawerView: View {
    @Bindable package var store: AppStore
    package let localeCode: String
    package let isDemoActive: Bool
    @Binding package var targetLanguage: TranslationTargetLanguage
    package let analysis: MailRuleAiAuditAnalysis?
    package let isLoading: Bool
    package let errorMessage: String?
    package let feedbackMessage: String?
    package let canUndoFix: Bool
    package let onRefresh: () -> Void
    package let onCopyMarkdown: () -> Void
    package let onOpenArchitect: () -> Void
    package let onCollapse: () -> Void
    package let onApplyFix: (MailRuleAutoFixProposal) -> Void
    package let onUndoFix: () -> Void
    package let onDismissFeedback: () -> Void
    package let onLoadAdversarialTest: (MailRuleAdversarialTestCase) -> Void

    @Environment(\.plumePalette) private var palette

    private func l(_ key: String) -> String {
        MailRuleAiCopilotL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = l(key)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        SettingsSectionCard(
            title: l("rules.copilot.drawer.title"),
            headerAccessory: {
                HStack(spacing: PlumeMetrics.space2) {
                    if let analysis {
                        sourceBadge(analysis: analysis)
                    }

                    Button(action: onCollapse) {
                        HStack(spacing: 3) {
                            Text(l("rules.copilot.drawer.collapse"))
                                .lineLimit(1)
                            Image(systemName: "chevron.up")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        ) {
            actionToolbar

            if let feedbackMessage, !feedbackMessage.isEmpty {
                feedbackBanner(feedbackMessage)
            }

            if let errorMessage, !errorMessage.isEmpty {
                errorBanner(errorMessage)
            }

            if store.mailRules.isEmpty {
                Text(l("rules.copilot.drawer.empty_rules"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if isLoading && analysis == nil {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView()
                        .controlSize(.small)
                    Text(l("rules.copilot.drawer.loading"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, PlumeMetrics.space2)
            } else if let analysis {
                if analysis.isHeuristicFallback && !isDemoActive && !store.settings.ai.enabled {
                    aiDisabledBanner
                }

                overviewSection(analysis)
                SettingsRowDivider()
                autoFixSection(analysis)
                SettingsRowDivider()
                rulebookSection(analysis)
                SettingsRowDivider()
                adversarialTestsSection(analysis)
            }
        }
    }

    private var actionToolbar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(l("rules.copilot.drawer.subtitle"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            PlumeFlowLayout(horizontalSpacing: PlumeMetrics.space2, verticalSpacing: PlumeMetrics.space2) {
                Picker("", selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .fixedSize(horizontal: true, vertical: false)
                .focusEffectDisabled()
                .help(l("rules.copilot.drawer.lang_label"))

                Button(action: onRefresh) {
                    Label(l("rules.copilot.drawer.refresh"), systemImage: "arrow.clockwise")
                        .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
                .focusEffectDisabled()
                .disabled(isLoading || store.mailRules.isEmpty)
                .help(l("rules.copilot.drawer.refresh"))

                Button(action: onCopyMarkdown) {
                    Label(l("rules.copilot.drawer.copy_markdown"), systemImage: "doc.on.doc")
                        .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
                .focusEffectDisabled()
                .disabled(analysis == nil)

                Button(action: onOpenArchitect) {
                    Label(l("rules.copilot.drawer.open_architect"), systemImage: "wand.and.stars")
                        .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
                .focusEffectDisabled()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func sourceBadge(analysis: MailRuleAiAuditAnalysis) -> some View {
        let label: String
        let fg: Color
        let bg: Color
        if analysis.fromCache {
            label = l("rules.copilot.drawer.badge.cached")
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        } else if analysis.isHeuristicFallback && !isDemoActive {
            label = l("rules.copilot.drawer.badge.heuristic")
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        } else {
            label = l("rules.copilot.drawer.badge.live")
            fg = palette.accentAi
            bg = palette.accentAiSoft
        }
        return Text(label)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .lineLimit(1)
            .foregroundStyle(fg)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private var aiDisabledBanner: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(l("rules.copilot.drawer.ai_disabled_hint"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space2)
            Button {
                store.selectedSettingsTab = .ai
            } label: {
                Text(l("rules.copilot.drawer.ai_disabled_cta"))
                    .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
            .focusEffectDisabled()
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.accentAiSoft))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
    }

    private func feedbackBanner(_ text: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentSuccess)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space2)
            if canUndoFix {
                Button(action: onUndoFix) {
                    Label(l("rules.copilot.fix.undo"), systemImage: "arrow.uturn.backward")
                        .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
                .focusEffectDisabled()
            }
            Button(action: onDismissFeedback) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, PlumeMetrics.space2)
        .background(shape.fill(palette.accentSuccessSoft))
        .overlay(shape.strokeBorder(palette.accentSuccess.opacity(0.28), lineWidth: 1))
    }

    private func errorBanner(_ text: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, PlumeMetrics.space2)
        .background(shape.fill(palette.accentWarningSoft))
    }

    private func overviewSection(_ analysis: MailRuleAiAuditAnalysis) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(l("rules.copilot.section.overview"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
            Text(analysis.executiveOverview)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func autoFixSection(_ analysis: MailRuleAiAuditAnalysis) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(l("rules.copilot.section.autofix"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)

            if analysis.autoFixProposals.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentSuccess)
                    Text(l("rules.copilot.section.autofix_empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
            } else {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    ForEach(analysis.autoFixProposals) { proposal in
                        autoFixCard(proposal)
                    }
                }
            }
        }
    }

    private func autoFixCard(_ proposal: MailRuleAutoFixProposal) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let isDirect = proposal.isDirectMutation
        return HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            Image(systemName: isDirect ? "wrench.and.screwdriver.fill" : "slider.horizontal.3")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isDirect ? palette.accentAi : palette.accentWarning)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                Text(proposal.title)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if !proposal.impactExplanation.isEmpty {
                    Text(proposal.impactExplanation)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !proposal.riskNote.isEmpty {
                    Text(proposal.riskNote)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                onApplyFix(proposal)
            } label: {
                Text(l(isDirect ? "rules.copilot.fix.apply" : "rules.copilot.fix.edit"))
                    .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: isDirect ? .primary : .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
            .focusEffectDisabled()
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func rulebookSection(_ analysis: MailRuleAiAuditAnalysis) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(l("rules.copilot.section.rulebook"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)

            VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
                ForEach(analysis.ruleSummaries) { item in
                    let hasStop = store.mailRules.first(where: { $0.id == item.ruleId })?.stopProcessing ?? false
                    let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    VStack(alignment: .leading, spacing: 3) {
                        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 4) {
                            Text(lf("rules.copilot.rule.priority_badge", Int64(item.priority)))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .lineLimit(1)
                                .foregroundStyle(palette.accentPrimary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(palette.accentPrimarySoft))
                                .fixedSize(horizontal: true, vertical: false)

                            Text(item.ruleName)
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.medium)
                                .foregroundStyle(item.enabled ? palette.inkPrimary : palette.inkTertiary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)

                            if !item.enabled {
                                Text(l("rules.copilot.rule.disabled_badge"))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .lineLimit(1)
                                    .foregroundStyle(palette.inkTertiary)
                                    .padding(.horizontal, 5.5)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(palette.surfaceCard))
                                    .fixedSize(horizontal: true, vertical: false)
                            }

                            if hasStop {
                                Text(l("rules.copilot.rule.stop_badge"))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(.semibold)
                                    .lineLimit(1)
                                    .foregroundStyle(palette.accentWarning)
                                    .padding(.horizontal, 5.5)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(palette.accentWarningSoft))
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Text(item.plainLanguageSummary)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, PlumeMetrics.space2 + 2)
                    .padding(.vertical, PlumeMetrics.space2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(shape.fill(palette.surfaceSubtle))
                }
            }
        }
    }

    private func adversarialTestsSection(_ analysis: MailRuleAiAuditAnalysis) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(l("rules.copilot.section.adversarial"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)

            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                ForEach(analysis.adversarialTests) { testCase in
                    adversarialTestCard(testCase)
                }
            }
        }
    }

    private func adversarialTestCard(_ testCase: MailRuleAdversarialTestCase) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(testCase.languageTag)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.bold)
                        .lineLimit(1)
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.accentAiSoft))
                        .fixedSize(horizontal: true, vertical: false)

                    Text(testCase.title)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if testCase.hasAttachment || testCase.hasUnsubscribe || testCase.isVip {
                    PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
                        if testCase.hasAttachment {
                            metaTag(l("rules.copilot.test.has_attachment"), icon: "paperclip")
                        }
                        if testCase.hasUnsubscribe {
                            metaTag(l("rules.copilot.test.has_unsubscribe"), icon: "tray.and.arrow.down")
                        }
                        if testCase.isVip {
                            metaTag(l("rules.copilot.test.vip"), icon: "star.fill")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Text("\(testCase.fromName.isEmpty ? testCase.fromAddress : "\(testCase.fromName) <\(testCase.fromAddress)>") — \(testCase.subject)")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                if !testCase.rationale.isEmpty {
                    Text(testCase.rationale)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                onLoadAdversarialTest(testCase)
            } label: {
                Label(l("rules.copilot.test.load_sim"), systemImage: "play.circle")
                    .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
            .focusEffectDisabled()
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func metaTag(_ text: String, icon: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .lineLimit(1)
        }
        .foregroundStyle(palette.inkSecondary)
        .padding(.horizontal, 5.5)
        .padding(.vertical, 1.5)
        .background(Capsule().fill(palette.surfaceCard))
        .fixedSize(horizontal: true, vertical: false)
    }
}
