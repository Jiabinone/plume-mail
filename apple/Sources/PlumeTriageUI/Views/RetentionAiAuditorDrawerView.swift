import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct RetentionAiAuditorDrawerView: View {
    package let localeCode: String
    package let policiesCount: Int
    package let isDemoActive: Bool
    package let isAiEnabled: Bool
    package let report: RetentionAiAuditReport?
    package let isLoading: Bool
    package let errorMessage: String?
    package let patchingFindingId: String?
    package let onRefresh: () -> Void
    package let onCollapse: () -> Void
    package let onOpenStudio: () -> Void
    package let onApplyPatch: (RetentionAiRiskFinding, RetentionAiPatchAction) -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showSecondaryLanguage: Bool = false

    private func t(_ key: String) -> String {
        RetentionAiArchitectL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            headerBar

            if let errorMessage, !errorMessage.isEmpty {
                errorBanner(errorMessage)
            }

            if !isDemoActive && !isAiEnabled {
                aiDisabledBanner
            }

            if isLoading && report == nil {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.small)
                    Text(t("retention_ai.auditor.auditing"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, PlumeMetrics.space1)
            } else if policiesCount == 0 {
                emptyPoliciesBanner
            } else if let report {
                summaryRow(report)
                topFindingsSection(report)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.canvasList.opacity(0.75)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(t("retention_ai.drawer.title"))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let report {
                scoreBadge(report)
                statusSourceBadge(report)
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
            .help(t("retention_ai.drawer.refresh"))

            Button(action: onCollapse) {
                HStack(spacing: 3) {
                    Text(t("retention_ai.drawer.collapse"))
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

    private func summaryRow(_ report: RetentionAiAuditReport) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                pillBadge(
                    RetentionAiArchitectL10n.format("retention_ai.drawer.active_count", localeCode: localeCode, Int64(report.activePolicyCount)),
                    tint: palette.inkSecondary,
                    background: palette.surfaceSubtle
                )
                if report.destructivePolicyCount > 0 {
                    pillBadge(
                        RetentionAiArchitectL10n.format("retention_ai.drawer.destructive_count", localeCode: localeCode, Int64(report.destructivePolicyCount)),
                        tint: palette.accentDanger,
                        background: palette.accentDangerSoft
                    )
                }
                if report.overlapCount > 0 {
                    pillBadge(
                        RetentionAiArchitectL10n.format("retention_ai.drawer.overlap_count", localeCode: localeCode, Int64(report.overlapCount)),
                        tint: palette.accentWarning,
                        background: palette.accentWarningSoft
                    )
                }
                Spacer()
                Button {
                    onOpenStudio()
                } label: {
                    Label(t("retention_ai.drawer.open_studio"), systemImage: "wand.and.stars")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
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
        .padding(PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    @ViewBuilder
    private func topFindingsSection(_ report: RetentionAiAuditReport) -> some View {
        let actionable = report.findings.filter { $0.severity != .safe }
        if actionable.isEmpty {
            let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
                Text(t("retention_ai.drawer.clean_title"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
            }
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .padding(.vertical, PlumeMetrics.space2)
            .background(shape.fill(palette.accentSuccessSoft))
        } else if let top = actionable.first {
            findingCard(top, extraCount: actionable.count - 1)
        }
    }

    private func findingCard(_ finding: RetentionAiRiskFinding, extraCount: Int) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let tint = severityColor(finding.severity)
        let softBg = severitySoftColor(finding.severity)
        let isPatching = patchingFindingId == finding.id

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                pillBadge(
                    RetentionAiArchitectL10n.string(finding.severity.l10nKey, localeCode: localeCode),
                    tint: tint,
                    background: softBg
                )
                VStack(alignment: .leading, spacing: 3) {
                    Text(finding.primaryTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(finding.primaryDetail(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if showSecondaryLanguage {
                        Text(finding.secondaryDetail(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: PlumeMetrics.space2)
                if let patch = finding.recommendedPatch {
                    Button {
                        onApplyPatch(finding, patch)
                    } label: {
                        HStack(spacing: 4) {
                            if isPatching {
                                ProgressView().controlSize(.mini).scaleEffect(0.7)
                            } else {
                                Image(systemName: "shield.checkered")
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                            Text(t("retention_ai.drawer.apply_patch"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(isPatching)
                    .focusEffectDisabled()
                }
            }

            if extraCount > 0 {
                HStack {
                    Spacer()
                    Button {
                        onOpenStudio()
                    } label: {
                        Text(RetentionAiArchitectL10n.format("retention_ai.drawer.more_findings", localeCode: localeCode, Int64(extraCount)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentAi)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }

    private var emptyPoliciesBanner: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(t("retention_ai.drawer.empty_policies"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
            Button {
                onOpenStudio()
            } label: {
                Label(t("retention_ai.drawer.open_studio"), systemImage: "wand.and.stars")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .focusEffectDisabled()
        }
        .padding(.vertical, 2)
    }

    private var aiDisabledBanner: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(t("retention_ai.drawer.ai_disabled_hint"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(t("retention_ai.drawer.ai_settings_cta"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, 6)
        .background(shape.fill(palette.accentAiSoft))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
    }

    private func errorBanner(_ message: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space2)
        .padding(.vertical, 6)
        .background(shape.fill(palette.accentWarningSoft))
    }

    private func scoreBadge(_ report: RetentionAiAuditReport) -> some View {
        let text = RetentionAiArchitectL10n.format("retention_ai.drawer.score_badge", localeCode: localeCode, Int64(report.score))
        return pillBadge(text, tint: severityColor(report.overallSeverity), background: severitySoftColor(report.overallSeverity))
    }

    private func statusSourceBadge(_ report: RetentionAiAuditReport) -> some View {
        let key: String
        if isDemoActive {
            key = "retention_ai.drawer.badge.demo"
        } else if report.fromCache {
            key = "retention_ai.drawer.badge.cached"
        } else if isAiEnabled {
            key = "retention_ai.drawer.badge.live"
        } else {
            key = "retention_ai.drawer.badge.local"
        }
        return pillBadge(t(key), tint: palette.accentAi, background: palette.accentAiSoft)
    }

    private func severityColor(_ severity: RetentionAiRiskSeverity) -> Color {
        switch severity {
        case .safe: palette.accentSuccess
        case .caution: palette.accentWarning
        case .highRisk: palette.accentDanger
        }
    }

    private func severitySoftColor(_ severity: RetentionAiRiskSeverity) -> Color {
        switch severity {
        case .safe: palette.accentSuccessSoft
        case .caution: palette.accentWarningSoft
        case .highRisk: palette.accentDangerSoft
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
