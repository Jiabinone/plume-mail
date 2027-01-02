import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Collapsible Plume Atelier drawer inside AI Prompt Studio offering:
/// 1) Natural-language Prompt Architect with live deterministic Quality Audit,
/// 2) Token-Shielded Bilingual Localizer with Placeholder Integrity Guard & Back-Translation.
struct AiPromptArchitectDrawerView: View {
    @Binding var activeTab: AiPromptArchitectTab
    @Binding var goalPrompt: String
    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var desiredCategory: AiPromptCategory
    @Binding var desiredMode: AiPromptActionMode
    @Binding var localizeTargetLanguage: TranslationTargetLanguage
    @Binding var includeBackTranslation: Bool

    let liveAudit: AiPromptQualityAudit
    let proposal: AiPromptArchitectProposal?
    let localizationResult: AiPromptLocalizationResult?
    let isGenerating: Bool
    let isLocalizing: Bool
    let architectError: String?
    let localizeError: String?
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let glossaryCount: Int
    let hasSourceDraft: Bool
    let sourceName: String
    let localeCode: String

    let onGenerateProposal: (Bool) -> Void
    let onApplyProposalToDraft: (AiPromptArchitectProposal) -> Void
    let onSaveProposalAsNew: (AiPromptArchitectProposal) -> Void
    let onAutoHardenDraft: () -> Void
    let onRunLocalize: (Bool) -> Void
    let onRepairLocalizedTokens: () -> Void
    let onReplaceDraftWithLocalized: (AiPromptLocalizationResult) -> Void
    let onSaveLocalizedCopy: (AiPromptLocalizationResult) -> Void
    let onOpenAiSettings: () -> Void
    let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showAuditDetails: Bool = false
    @State private var showBackTranslation: Bool = true

    private func s(_ key: String) -> String {
        AiPromptArchitectL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: AiPromptArchitectL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                drawerHeader
                if !isAiEnabled && !isDemoActive {
                    aiDisabledBanner
                }
                tabSelectorAndAuditBar
                if showAuditDetails {
                    auditDetailsPanel
                }
                if activeTab == .architect {
                    architectTabContent
                } else {
                    localizeTabContent
                }
            }
        }
    }

    // MARK: - Header & Mode Switcher

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(s("drawer.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let badgeInfo = activeResultBadgeInfo {
                        pillBadge(badgeInfo.text, fg: badgeInfo.fg, bg: badgeInfo.bg)
                    }
                    if glossaryCount > 0 {
                        pillBadge(
                            sf("drawer.badge.glossary", Int64(glossaryCount)),
                            fg: palette.accentPrimary,
                            bg: palette.accentPrimarySoft
                        )
                    }
                }
                Text(s("drawer.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button(action: onCollapse) {
                Image(systemName: "chevron.up")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94))
            .focusEffectDisabled()
            .help(s("drawer.collapse"))
        }
    }

    private var activeResultBadgeInfo: (text: String, fg: Color, bg: Color)? {
        if activeTab == .architect, let proposal {
            if proposal.isDemo {
                return (s("drawer.badge.demo"), palette.accentWarning, palette.accentWarningSoft)
            }
            if proposal.isFromCache {
                return (s("drawer.badge.cached"), palette.accentPrimary, palette.accentPrimarySoft)
            }
        } else if activeTab == .localize, let localizationResult {
            if localizationResult.isDemo {
                return (s("drawer.badge.demo"), palette.accentWarning, palette.accentWarningSoft)
            }
            if localizationResult.isFromCache {
                return (s("drawer.badge.cached"), palette.accentPrimary, palette.accentPrimarySoft)
            }
        }
        return nil
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentAi)
            Text(s("drawer.ai_disabled.subtitle"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(s("drawer.ai_disabled.open_settings"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.6)))
    }

    private var tabSelectorAndAuditBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(AiPromptArchitectTab.allCases) { tab in
                    let selected = activeTab == tab
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            activeTab = tab
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.systemImage)
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(tab.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(selected ? .semibold : .medium)
                                .lineLimit(1)
                        }
                        .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(selected ? palette.accentAiSoft : palette.surfaceSubtle))
                        .overlay(
                            Capsule().strokeBorder(
                                selected ? palette.accentAi.opacity(0.35) : palette.borderSubtle,
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }
            }

            Spacer(minLength: 4)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showAuditDetails.toggle()
                }
            } label: {
                let colors = auditColors(for: liveAudit.grade)
                HStack(spacing: 5) {
                    Image(systemName: liveAudit.grade == .excellent ? "checkmark.seal.fill" : "gauge.with.needle")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text("\(s("audit.title")): \(sf("audit.score_badge", Int64(liveAudit.score)))")
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                    Image(systemName: showAuditDetails ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8.5, weight: .semibold))
                }
                .foregroundStyle(colors.fg)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(colors.bg))
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
    }

    private var auditDetailsPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                let colors = auditColors(for: liveAudit.grade)
                pillBadge(liveAudit.grade.localizedTitle(localeCode: localeCode), fg: colors.fg, bg: colors.bg)
                Spacer(minLength: 4)
                if !liveAudit.suggestions.isEmpty {
                    Button {
                        onAutoHardenDraft()
                    } label: {
                        Label(s("audit.apply_audit_fix"), systemImage: "shield.lefthalf.filled")
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                }
            }

            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
                ForEach(liveAudit.dimensions) { dim in
                    HStack(spacing: 4) {
                        Image(systemName: dim.passed ? "checkmark.circle.fill" : "exclamationmark.circle")
                            .font(.system(size: 10))
                            .foregroundStyle(dim.passed ? palette.accentSuccess : palette.accentWarning)
                        Text(dim.title)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkPrimary)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .help(dim.detail)
                }
            }

            if !liveAudit.suggestions.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(liveAudit.suggestions.prefix(3), id: \.self) { tip in
                        Text("• \(tip)")
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.85)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    // MARK: - Architect Tab

    private var architectTabContent: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    presetChip(titleKey: "architect.preset.contract_risk", goalKey: "architect.preset.contract_risk.goal", category: .review, mode: .draftReply)
                    presetChip(titleKey: "architect.preset.bilingual_brief", goalKey: "architect.preset.bilingual_brief.goal", category: .extract, mode: .copyPrompt)
                    presetChip(titleKey: "architect.preset.gentle_decline", goalKey: "architect.preset.gentle_decline.goal", category: .reply, mode: .draftReply)
                    presetChip(titleKey: "architect.preset.support_triage", goalKey: "architect.preset.support_triage.goal", category: .extract, mode: .copyPrompt)
                }
            }

            Text(s("architect.goal_label"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)

            TextField(s("architect.goal_placeholder"), text: $goalPrompt)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))

            HStack(spacing: 8) {
                Picker(s("architect.target_lang"), selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 112)

                Picker(s("architect.desired_category"), selection: $desiredCategory) {
                    ForEach(AiPromptCategory.allCases) { cat in
                        Text(cat.localizedTitle(localeCode: localeCode)).tag(cat)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 100)

                Picker(s("architect.desired_mode"), selection: $desiredMode) {
                    ForEach(AiPromptActionMode.allCases) { m in
                        Text(m.localizedTitle(localeCode: localeCode)).tag(m)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 128)

                Spacer(minLength: 4)

                Button {
                    onGenerateProposal(proposal != nil)
                } label: {
                    Label(
                        s(proposal == nil ? "architect.generate" : "architect.regenerate"),
                        systemImage: "sparkles"
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()
                .disabled(isGenerating)
            }

            if let architectError {
                errorBanner(architectError)
            }

            if isGenerating {
                loadingRow(s("architect.generating"))
            } else if let proposal {
                architectProposalCard(proposal)
            } else {
                Text(s("architect.empty_hint"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.vertical, 2)
            }
        }
    }

    private func presetChip(
        titleKey: String,
        goalKey: String,
        category: AiPromptCategory,
        mode: AiPromptActionMode
    ) -> some View {
        let presetGoal = s(goalKey)
        let selected = goalPrompt == presetGoal
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                goalPrompt = presetGoal
                desiredCategory = category
                desiredMode = mode
            }
        } label: {
            Text(s(titleKey))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(selected ? .semibold : .medium)
                .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(selected ? palette.accentAiSoft : palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(selected ? palette.accentAi.opacity(0.38) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    private func architectProposalCard(_ proposal: AiPromptArchitectProposal) -> some View {
        let auditColors = auditColors(for: proposal.qualityAudit.grade)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: proposal.icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(proposal.name)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                pillBadge(
                    "\(sf("audit.score_badge", Int64(proposal.qualityAudit.score))) · \(proposal.qualityAudit.grade.localizedTitle(localeCode: localeCode))",
                    fg: auditColors.fg,
                    bg: auditColors.bg
                )
            }

            Text(proposal.instructionTemplate)
                .font(.system(size: 11.5))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))

            if !proposal.bilingualSummary.isEmpty || !proposal.rationale.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    if !proposal.bilingualSummary.isEmpty {
                        Text("\(s("architect.bilingual_summary")): \(proposal.bilingualSummary)")
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    if !proposal.rationale.isEmpty {
                        Text("\(s("architect.rationale")): \(proposal.rationale)")
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                    }
                }
            }

            HStack(spacing: 8) {
                Button {
                    onApplyProposalToDraft(proposal)
                } label: {
                    Label(s("architect.apply_editor"), systemImage: "square.and.pencil")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()

                Button {
                    onSaveProposalAsNew(proposal)
                } label: {
                    Label(s("architect.save_new"), systemImage: "plus.rectangle.on.rectangle")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                Spacer(minLength: 0)
            }
        }
        .padding(9)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    // MARK: - Localize Tab

    private var localizeTabContent: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s("localize.source_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                    Text(sourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "—" : sourceName)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Picker(s("localize.target_lang"), selection: $localizeTargetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 116)

                Toggle(s("localize.back_translation_toggle"), isOn: $includeBackTranslation)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)

                Button {
                    onRunLocalize(localizationResult != nil)
                } label: {
                    Label(
                        s(localizationResult == nil ? "localize.run" : "localize.rerun"),
                        systemImage: "globe"
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()
                .disabled(isLocalizing || !hasSourceDraft)
            }

            if !hasSourceDraft {
                Text(s("localize.empty_source"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            }

            if let localizeError {
                errorBanner(localizeError)
            }

            if isLocalizing {
                loadingRow(s("localize.running"))
            } else if let result = localizationResult {
                localizationResultCard(result)
            }
        }
    }

    private func localizationResultCard(_ result: AiPromptLocalizationResult) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            placeholderGuardBanner(result.placeholderGuard)

            VStack(alignment: .leading, spacing: 4) {
                Text(result.localizedName)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Text(result.localizedInstruction)
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))

            if !result.backTranslationInstruction.isEmpty {
                DisclosureGroup(
                    isExpanded: $showBackTranslation,
                    content: {
                        VStack(alignment: .leading, spacing: 3) {
                            if !result.backTranslationName.isEmpty {
                                Text(result.backTranslationName)
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.inkPrimary)
                            }
                            Text(result.backTranslationInstruction)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.top, 3)
                    },
                    label: {
                        Text(s("localize.back_translation_header"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkSecondary)
                    }
                )
            }

            if !result.notes.isEmpty {
                Text("\(s("localize.notes_header")): \(result.notes)")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }

            HStack(spacing: 8) {
                Button {
                    onReplaceDraftWithLocalized(result)
                } label: {
                    Label(s("localize.replace_draft"), systemImage: "arrow.triangle.2.circlepath")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()

                Button {
                    onSaveLocalizedCopy(result)
                } label: {
                    Label(s("localize.save_copy"), systemImage: "plus.rectangle.on.rectangle")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                Spacer(minLength: 0)
            }
        }
        .padding(9)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    private func placeholderGuardBanner(_ guardResult: AiPromptPlaceholderGuardResult) -> some View {
        let hasExpected = !guardResult.expectedTokens.isEmpty
        let ok = guardResult.missingTokens.isEmpty && guardResult.extraTokens.isEmpty
        let fg: Color = ok ? palette.accentSuccess : palette.accentWarning
        let bg: Color = ok ? palette.accentSuccessSoft : palette.accentWarningSoft

        let labelText: String = {
            if !hasExpected && ok {
                return s("localize.guard.none")
            }
            if !guardResult.missingTokens.isEmpty {
                return sf("localize.guard.mismatch", guardResult.missingTokens.joined(separator: ", "))
            }
            if !guardResult.extraTokens.isEmpty {
                return sf("localize.guard.extra", guardResult.extraTokens.joined(separator: ", "))
            }
            return sf("localize.guard.exact", Int64(guardResult.expectedTokens.count))
        }()

        return HStack(spacing: 6) {
            Image(systemName: ok ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(fg)
            Text(labelText)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(fg)
            Spacer(minLength: 4)
            if !guardResult.missingTokens.isEmpty {
                Button(s("localize.guard.repair"), action: onRepairLocalizedTokens)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(bg))
    }

    // MARK: - Helpers

    private func auditColors(for grade: AiPromptQualityGrade) -> (fg: Color, bg: Color) {
        switch grade {
        case .excellent: (palette.accentSuccess, palette.accentSuccessSoft)
        case .good: (palette.accentPrimary, palette.accentPrimarySoft)
        case .needsWork: (palette.accentWarning, palette.accentWarningSoft)
        }
    }

    private func loadingRow(_ message: String) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.vertical, 6)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(palette.accentDanger)
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}
