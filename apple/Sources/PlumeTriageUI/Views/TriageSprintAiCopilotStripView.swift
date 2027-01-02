import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Compact Atelier glass strip rendered inside `TriageSprintDeckCardView` showing
/// live priority score, urgency tier, bilingual executive TL;DR, smart label chips,
/// and a one-key (`G`) recommended action button.
package struct TriageSprintAiCopilotStripView: View {
    package let state: TriageSprintAiLoadState
    package let appliedLabelNames: Set<String>
    package let availableLabels: [MailLabel]
    package let localeCode: String
    package let onAcceptAction: (TriageSprintAiAdvice) -> Void
    package let onApplyLabel: (String) -> Void
    package let onRefresh: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        state: TriageSprintAiLoadState,
        appliedLabelNames: Set<String>,
        availableLabels: [MailLabel],
        localeCode: String,
        onAcceptAction: @escaping (TriageSprintAiAdvice) -> Void,
        onApplyLabel: @escaping (String) -> Void,
        onRefresh: @escaping () -> Void
    ) {
        self.state = state
        self.appliedLabelNames = appliedLabelNames
        self.availableLabels = availableLabels
        self.localeCode = localeCode
        self.onAcceptAction = onAcceptAction
        self.onApplyLabel = onApplyLabel
        self.onRefresh = onRefresh
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            switch state {
            case .idle, .loading:
                loadingContent
            case .failed(let message):
                failedContent(message: message)
            case .ready(let advice):
                readyContent(advice: advice)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(palette.accentAiSoft.opacity(palette.isDark ? 0.42 : 0.55))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
        )
    }

    private var loadingContent: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(TriageSprintAiL10n.string("sprint.ai.loading", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
            Spacer(minLength: PlumeMetrics.space2)
            ProgressView()
                .controlSize(.small)
        }
    }

    private func failedContent(message: String) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(message.isEmpty ? TriageSprintAiL10n.string("sprint.ai.failed", localeCode: localeCode) : message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
            Spacer(minLength: PlumeMetrics.space2)
            Button(action: onRefresh) {
                Text(TriageSprintAiL10n.string("sprint.ai.retry", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.surfaceCardElevated))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
    }

    private func readyContent(advice: TriageSprintAiAdvice) -> some View {
        let scoreColors = scoreBadgeStyle(score: advice.priorityScore, tier: advice.urgencyTier)
        let actionTitle = advice.recommendedAction.localizedButtonTitle(
            snoozePreset: advice.suggestedSnoozePreset,
            localeCode: localeCode
        )

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 - 1) {
            // Row 1: Priority Score + Urgency + Language + Refresh
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 9.5, weight: .bold))
                    Text("\(advice.priorityScore)")
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                }
                .foregroundStyle(scoreColors.fg)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(scoreColors.bg))

                HStack(spacing: 4) {
                    Image(systemName: advice.urgencyTier.systemImage)
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(advice.urgencyTier.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                }
                .foregroundStyle(scoreColors.fg)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(scoreColors.bg.opacity(0.65)))

                Text(advice.detectedLanguage.uppercased())
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCardElevated))

                if advice.isDemoFallback {
                    Text(TriageSprintAiL10n.string("sprint.ai.demo_badge", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.surfaceCardElevated))
                }

                Spacer(minLength: PlumeMetrics.space2)

                PlumeIconButton(
                    systemImage: "arrow.clockwise",
                    size: 22,
                    iconSize: 10,
                    helpText: TriageSprintAiL10n.string("sprint.ai.refresh", localeCode: localeCode),
                    accessibilityLabelText: TriageSprintAiL10n.string("sprint.ai.refresh", localeCode: localeCode),
                    action: onRefresh
                )
            }

            // Row 2: Bilingual Executive TL;DR + Action Rationale
            VStack(alignment: .leading, spacing: 3) {
                Text(advice.bilingualTldr)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)

                if !advice.actionRationale.isEmpty {
                    Text(advice.actionRationale)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            // Row 3: Smart Labels + One-Key Accept AI Action (G)
            HStack(spacing: PlumeMetrics.space2) {
                if !advice.suggestedLabels.isEmpty {
                    HStack(spacing: 5) {
                        ForEach(advice.suggestedLabels, id: \.self) { labelName in
                            suggestedLabelChip(name: labelName)
                        }
                    }
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button {
                    onAcceptAction(advice)
                } label: {
                    HStack(spacing: 6) {
                        PlumeKeycapBadge(text: "G", prominent: true)
                        Image(systemName: advice.recommendedAction.systemImage)
                            .font(.system(size: 11, weight: .semibold))
                        Text(actionTitle)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(palette.accentAi))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
        }
    }

    private func suggestedLabelChip(name: String) -> some View {
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isApplied = appliedLabelNames.contains(normalized)
        let matchedExisting = availableLabels.first {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized
        }

        return Button {
            onApplyLabel(matchedExisting?.name ?? name)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isApplied ? "checkmark.circle.fill" : "tag.fill")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(matchedExisting?.name ?? name)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(isApplied ? palette.accentSuccess : palette.inkPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(
                    isApplied
                        ? palette.accentSuccessSoft
                        : palette.surfaceCardElevated
                )
            )
            .overlay(
                Capsule().strokeBorder(
                    isApplied ? palette.accentSuccess.opacity(0.4) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    private func scoreBadgeStyle(score: Int, tier: TriageSprintUrgencyTier) -> (fg: Color, bg: Color) {
        if tier == .critical || score >= 82 {
            return (palette.accentDanger, palette.accentDangerSoft)
        }
        if tier == .actionToday || score >= 60 {
            return (palette.accentWarning, palette.accentWarningSoft)
        }
        if tier == .fyi || score >= 36 {
            return (palette.accentPrimary, palette.accentPrimarySoft)
        }
        return (palette.inkSecondary, palette.surfaceSubtle)
    }
}

/// Compact sub-header bar in `TriageSprintSheetView` for toggling AI Copilot and queue sort mode.
package struct TriageSprintCopilotControlBar: View {
    package let aiCopilotEnabled: Bool
    package let sortMode: TriageSprintSortMode
    package let localeCode: String
    package let onToggleCopilot: () -> Void
    package let onSelectSortMode: (TriageSprintSortMode) -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        aiCopilotEnabled: Bool,
        sortMode: TriageSprintSortMode,
        localeCode: String,
        onToggleCopilot: @escaping () -> Void,
        onSelectSortMode: @escaping (TriageSprintSortMode) -> Void
    ) {
        self.aiCopilotEnabled = aiCopilotEnabled
        self.sortMode = sortMode
        self.localeCode = localeCode
        self.onToggleCopilot = onToggleCopilot
        self.onSelectSortMode = onSelectSortMode
    }

    package var body: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button(action: onToggleCopilot) {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold))
                    Text(TriageSprintAiL10n.string("sprint.ai.toggle", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(aiCopilotEnabled ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(aiCopilotEnabled ? palette.accentAiSoft : palette.surfaceSubtle))
                .overlay(
                    Capsule().strokeBorder(
                        aiCopilotEnabled ? palette.accentAi.opacity(0.32) : palette.borderSubtle,
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(TriageSprintAiL10n.string("sprint.ai.toggle_help", localeCode: localeCode))

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 2) {
                ForEach(TriageSprintSortMode.allCases) { mode in
                    let isSelected = sortMode == mode
                    Button { onSelectSortMode(mode) } label: {
                        HStack(spacing: 4) {
                            Image(systemName: mode.systemImage).font(.system(size: 9.5, weight: .semibold))
                            Text(mode.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(isSelected ? .semibold : .medium)
                        }
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.surfaceCardElevated : .clear))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.borderSubtle : .clear, lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
            }
            .padding(2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
            .help(TriageSprintAiL10n.string("sprint.ai.sort_help", localeCode: localeCode))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 6)
        .background(palette.surfaceCard)
    }
}
