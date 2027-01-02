import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct NotificationRulesAiDrawerView: View {
    package let localeCode: String
    package let isDemoActive: Bool
    package let isAiEnabled: Bool
    package let report: NotificationAiAuditReport?
    package let isLoading: Bool
    package let errorMessage: String?
    package let feedbackMessage: String?
    package let canUndoPatch: Bool
    package let onRefresh: () -> Void
    package let onCollapse: () -> Void
    package let onOpenArchitect: () -> Void
    package let onApplyPatch: (NotificationAiPatchAction) -> Void
    package let onUndoPatch: () -> Void
    package let onDismissFeedback: () -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showSecondaryLanguage: Bool = false

    private func t(_ key: String) -> String {
        NotificationRulesAiL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        NotificationRulesAiL10n.format(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            headerBar

            if let feedbackMessage, !feedbackMessage.isEmpty {
                feedbackBanner(feedbackMessage)
            }

            if let errorMessage, !errorMessage.isEmpty {
                errorBanner(errorMessage)
            }

            if !isDemoActive && !isAiEnabled {
                aiDisabledBanner
            }

            if isLoading && report == nil {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.small)
                    Text(t("notif_ai.drawer.auditing"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, PlumeMetrics.space1)
            } else if let report {
                summarySection(report)
                findingOrCalmSection(report)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.canvasList.opacity(0.8)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(t("notif_ai.drawer.title"))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let report {
                scoreBadge(report)
                sourceBadge(report)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                showSecondaryLanguage.toggle()
            } label: {
                Text("ZH / EN")
                    .plumeFont(PlumeTypography.timestamp)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: showSecondaryLanguage ? .primary : .secondary, compact: true))
            .focusEffectDisabled()

            Button(action: onRefresh) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .disabled(isLoading)
            .help(t("notif_ai.drawer.refresh"))

            Button(action: onCollapse) {
                HStack(spacing: 3) {
                    Text(t("notif_ai.drawer.collapse"))
                        .lineLimit(1)
                    Image(systemName: "chevron.up")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
    }

    private func summarySection(_ report: NotificationAiAuditReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                pillBadge(
                    tf("notif_ai.drawer.audible_count", Int64(report.audibleCategoryCount)),
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
                pillBadge(
                    tf("notif_ai.drawer.silenced_count", Int64(report.silencedCategoryCount)),
                    fg: palette.inkSecondary,
                    bg: palette.surfaceSubtle
                )
                pillBadge(
                    tf("notif_ai.drawer.exceptions_count", Int64(report.activeExceptionCount)),
                    fg: palette.accentAi,
                    bg: palette.accentAiSoft
                )

                Spacer(minLength: PlumeMetrics.space2)

                Button(action: onOpenArchitect) {
                    Label(t("notif_ai.drawer.open_studio"), systemImage: "wand.and.stars")
                        .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
                .focusEffectDisabled()
            }

            Text(report.primarySummary(localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            if showSecondaryLanguage {
                Text(report.secondarySummary(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func findingOrCalmSection(_ report: NotificationAiAuditReport) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        if let topFinding = report.findings.first {
            let tint = severityColor(topFinding.severity)
            let bg = severityBackground(topFinding.severity)
            HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
                Image(systemName: topFinding.severity == .noisyOrLeaky ? "exclamationmark.shield.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 3) {
                    Text(topFinding.primaryTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(topFinding.primaryDetail(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if showSecondaryLanguage {
                        Text(topFinding.secondaryTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: PlumeMetrics.space2)

                if let patch = topFinding.recommendedPatch {
                    Button {
                        onApplyPatch(patch)
                    } label: {
                        Text(t("notif_ai.drawer.apply_safe_patch"))
                            .lineLimit(1)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .fixedSize(horizontal: true, vertical: false)
                    .focusEffectDisabled()
                    .help(patch.localizedTitle(localeCode: localeCode))
                }
            }
            .padding(PlumeMetrics.space2 + 2)
            .background(shape.fill(bg))
            .overlay(shape.strokeBorder(tint.opacity(0.24), lineWidth: 1))
        } else {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
                Text(t("notif_ai.drawer.calm_ok"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(palette.accentSuccessSoft))
        }
    }

    private func scoreBadge(_ report: NotificationAiAuditReport) -> some View {
        let fg = severityColor(report.overallSeverity)
        let bg = severityBackground(report.overallSeverity)
        return Text(tf("notif_ai.drawer.score_badge", Int64(report.calmScore)))
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func sourceBadge(_ report: NotificationAiAuditReport) -> some View {
        let label: String
        let fg: Color
        let bg: Color
        if report.fromCache {
            label = t("notif_ai.drawer.badge.cached")
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        } else if report.isDemoFallback {
            label = t("notif_ai.drawer.badge.demo")
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else if isAiEnabled {
            label = t("notif_ai.drawer.badge.live")
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else {
            label = t("notif_ai.drawer.badge.local")
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        }
        return Text(label)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func feedbackBanner(_ message: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentSuccess)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space2)
            if canUndoPatch {
                Button(action: onUndoPatch) {
                    Label(t("notif_ai.drawer.undo_patch"), systemImage: "arrow.uturn.backward")
                        .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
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
        .padding(.vertical, 6)
        .background(shape.fill(palette.accentSuccessSoft))
        .overlay(shape.strokeBorder(palette.accentSuccess.opacity(0.28), lineWidth: 1))
    }

    private func errorBanner(_ message: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, 6)
        .background(shape.fill(palette.accentWarningSoft))
    }

    private var aiDisabledBanner: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(t("notif_ai.drawer.ai_disabled_hint"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space2)
            Button(t("notif_ai.drawer.ai_disabled_cta")) {
                onOpenAiSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, 6)
        .background(shape.fill(palette.accentAiSoft))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .foregroundStyle(fg)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func severityColor(_ severity: NotificationAiRiskSeverity) -> Color {
        switch severity {
        case .calm: palette.accentSuccess
        case .caution: palette.accentWarning
        case .noisyOrLeaky: palette.accentDanger
        }
    }

    private func severityBackground(_ severity: NotificationAiRiskSeverity) -> Color {
        switch severity {
        case .calm: palette.accentSuccessSoft
        case .caution: palette.accentWarningSoft
        case .noisyOrLeaky: palette.accentDangerSoft
        }
    }
}
