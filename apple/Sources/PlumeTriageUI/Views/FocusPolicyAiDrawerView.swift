import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Collapsible inline quick-compile assistant inside `FocusModePopoverView`
/// offering 1-tap persona compilation, mini breakthrough risk preview, and Apply + Undo.
struct FocusPolicyAiDrawerView: View {
    @Bindable var controller: FocusModeController
    @Bindable var store: AppStore
    let localeCode: String
    let isDemoMode: Bool
    let quickSimulation: FocusBreakthroughSimulationReport
    @Binding var activeBlueprint: FocusAiPolicyBlueprint?
    @Binding var undoSnapshot: FocusConfigSnapshot?
    let onApplyBlueprint: (FocusAiPolicyBlueprint, String) -> Void
    let onRevertBlueprint: () -> Void
    let onOpenStudio: (FocusPolicyAiStudioTab) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedPersona: FocusAiPersonaPreset = .crossBorderDealSprint
    @State private var isCompiling: Bool = false
    @State private var compileTask: Task<Void, Never>? = nil

    private func t(_ key: String) -> String {
        FocusPolicyAiL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let pattern = t(key)
        let resolved = FocusPolicyAiL10n.resolvedLocaleCode(from: localeCode)
        return String(format: pattern, locale: Locale(identifier: resolved), arguments: args)
    }

    private var previewBlueprint: FocusAiPolicyBlueprint {
        if let activeBlueprint {
            return activeBlueprint
        }
        if isDemoMode {
            return FocusPolicyAiEngine.demoPolicyBlueprint(for: selectedPersona, localeCode: localeCode)
        }
        return FocusPolicyAiEngine.localHeuristicPolicyBlueprint(
            goal: selectedPersona.sampleGoalPrompt(localeCode: localeCode),
            currentConfig: controller.config,
            localeCode: localeCode,
            persona: selectedPersona
        )
    }

    private var isPreviewAlreadyApplied: Bool {
        controller.config == previewBlueprint.asFocusModeConfig()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
                .opacity(0.45)

            HStack(spacing: 5) {
                Text(t("focus_policy_ai.drawer.persona_label"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
                sourcePill(previewBlueprint.source)
            }

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 6),
                    GridItem(.flexible(), spacing: 6)
                ],
                spacing: 6
            ) {
                ForEach(FocusAiPersonaPreset.allCases) { persona in
                    personaChip(persona)
                }
            }

            if isCompiling {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.mini)
                    Text(t("focus_policy_ai.drawer.compiling"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, 4)
            } else {
                compiledPreviewCard(previewBlueprint)
            }

            miniBreakthroughRow
        }
        .onDisappear {
            compileTask?.cancel()
        }
    }

    private func personaChip(_ persona: FocusAiPersonaPreset) -> some View {
        let isSelected = selectedPersona == persona
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            selectedPersona = persona
            compilePersona(persona)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: persona.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .frame(width: 12)
                Text(persona.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(
                shape.fill(isSelected ? palette.surfaceCardElevated : palette.surfaceCard)
            )
            .overlay(
                shape.strokeBorder(
                    isSelected ? palette.accentAi.opacity(0.55) : palette.borderSubtle,
                    lineWidth: isSelected ? 1.1 : 0.75
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985, pressedOpacity: 0.94))
        .focusEffectDisabled()
    }

    private func compiledPreviewCard(_ blueprint: FocusAiPolicyBlueprint) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let quietWindow = "\(FocusModeConfig.formatMinute(blueprint.quietStartMinute))–\(FocusModeConfig.formatMinute(blueprint.quietEndMinute))"

        return VStack(alignment: .leading, spacing: 6) {
            Text(blueprint.summaryBilingual)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 4) {
                miniTag(
                    blueprint.quietHoursEnabled
                        ? tf("focus_policy_ai.drawer.preview_quiet", quietWindow)
                        : t("focus_policy_ai.drawer.preview_quiet_off"),
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
                if blueprint.quietWeekendsAllDay {
                    miniTag(t("focus_policy_ai.drawer.preview_weekends"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                }
                if blueprint.allowVipBreakthrough {
                    miniTag(t("focus_policy_ai.drawer.preview_vip"), fg: palette.accentStar, bg: palette.accentStarSoft)
                }
                if blueprint.allowOtpBreakthrough {
                    miniTag(t("focus_policy_ai.drawer.preview_otp"), fg: palette.accentOtp, bg: palette.accentOtpSoft)
                }
            }

            HStack(spacing: 6) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onApplyBlueprint(blueprint, selectedPersona.localizedTitle(localeCode: localeCode))
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isPreviewAlreadyApplied ? "checkmark.circle.fill" : "checkmark")
                            .font(.system(size: 10, weight: .semibold))
                        Text(t(isPreviewAlreadyApplied ? "focus_policy_ai.drawer.applied" : "focus_policy_ai.drawer.apply"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(isPreviewAlreadyApplied ? palette.accentSuccess : palette.inkOnAccent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(isPreviewAlreadyApplied ? palette.accentSuccessSoft : palette.accentPrimary)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()

                if undoSnapshot != nil {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            onRevertBlueprint()
                        }
                    } label: {
                        Text(t("focus_policy_ai.drawer.undo"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.accentWarningSoft)
                            )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }

                Spacer(minLength: 4)

                Button {
                    onOpenStudio(.statusComposer)
                } label: {
                    Text(t("focus_policy_ai.drawer.open_status"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentAi)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    private var miniBreakthroughRow: some View {
        let hasRisk = quickSimulation.edgeCaseRiskCount > 0
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Image(systemName: hasRisk ? "exclamationmark.shield.fill" : "checkmark.shield.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hasRisk ? palette.accentWarning : palette.accentSuccess)

            Text(
                hasRisk
                    ? tf("focus_policy_ai.drawer.risk_line", Int64(quickSimulation.edgeCaseRiskCount))
                    : tf("focus_policy_ai.drawer.safe_line", Int64(quickSimulation.totalAudited))
            )
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkPrimary)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            Button {
                onOpenStudio(.simulator)
            } label: {
                Text(t("focus_policy_ai.drawer.inspect_sim"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(hasRisk ? palette.accentWarning : palette.accentPrimary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(hasRisk ? palette.accentWarningSoft : palette.accentPrimarySoft))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(shape.fill(hasRisk ? palette.accentWarningSoft.opacity(0.65) : palette.surfaceCard))
        .overlay(
            shape.strokeBorder(
                hasRisk ? palette.accentWarning.opacity(0.32) : palette.borderSubtle,
                lineWidth: 0.75
            )
        )
    }

    private func sourcePill(_ source: FocusPolicyAiSource) -> some View {
        Text(source.localizedBadgeTitle(localeCode: localeCode))
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(palette.surfaceCardElevated))
    }

    private func miniTag(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }

    private func compilePersona(_ persona: FocusAiPersonaPreset) {
        compileTask?.cancel()
        let goal = persona.sampleGoalPrompt(localeCode: localeCode)

        if isDemoMode {
            activeBlueprint = FocusPolicyAiEngine.demoPolicyBlueprint(for: persona, localeCode: localeCode)
            return
        }

        guard store.settings.ai.enabled else {
            activeBlueprint = FocusPolicyAiEngine.localHeuristicPolicyBlueprint(
                goal: goal,
                currentConfig: controller.config,
                localeCode: localeCode,
                persona: persona
            )
            return
        }

        isCompiling = true
        let currentConfig = controller.config
        let currentLocale = localeCode
        compileTask = Task { @MainActor in
            defer { isCompiling = false }
            let prompts = FocusPolicyAiEngine.buildPolicyPrompt(
                naturalLanguageGoal: goal,
                currentConfig: currentConfig,
                localeCode: currentLocale
            )
            if let res = try? await store.client.aiCompleteText(
                system: prompts.system,
                prompt: prompts.user,
                scenario: "triage",
                outputLanguage: TranslationTargetLanguage.from(code: currentLocale).aiLanguageCode,
                responseFormat: "json",
                glossary: nil
            ) {
                guard !Task.isCancelled else { return }
                activeBlueprint = FocusPolicyAiEngine.parsePolicyResponse(
                    rawText: res.text,
                    naturalLanguageGoal: goal,
                    currentConfig: currentConfig,
                    localeCode: currentLocale
                )
                return
            }
            guard !Task.isCancelled else { return }
            activeBlueprint = FocusPolicyAiEngine.localHeuristicPolicyBlueprint(
                goal: goal,
                currentConfig: currentConfig,
                localeCode: currentLocale,
                persona: persona
            )
        }
    }
}
