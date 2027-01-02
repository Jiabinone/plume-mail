import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Collapsible Atelier card inside `MessageRedactionSheetView` displaying AI semantic
/// confidentiality findings, overall risk, batch controls, and per-finding toggles.
struct MessageRedactionAiAdvisorCardView: View {
    let report: SemanticRedactionReport?
    let isExpanded: Bool
    let isLoading: Bool
    let errorMessage: String?
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let enabledFindingIds: Set<String>
    let selectedStyle: RedactionStyle
    let localeCode: String
    let onToggleExpand: () -> Void
    let onRefresh: () -> Void
    let onToggleFinding: (String) -> Void
    let onAcceptHighRisk: () -> Void
    let onAcceptAll: () -> Void
    let onClearAll: () -> Void
    let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette

    private func s(_ key: String) -> String {
        MessageRedactionAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: MessageRedactionAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
            elevation: .flat,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow
                if isExpanded {
                    cardContent
                }
            }
        }
    }

    // MARK: - Header

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button(action: onToggleExpand) {
                HStack(spacing: 6) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    Image(systemName: "sparkles")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(s("redact_ai.advisor.title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if let report {
                if report.isDemo {
                    badgePill(s("redact_ai.advisor.badge_demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                } else if report.isHeuristicFallback {
                    badgePill(s("redact_ai.advisor.badge_heuristic"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                } else if report.fromCache {
                    badgePill(s("redact_ai.advisor.badge_cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                }
                riskPill(report.overallRisk)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let report, !report.findings.isEmpty {
                let activeCount = report.findings.filter { enabledFindingIds.contains($0.id) }.count
                Text(sf("redact_ai.advisor.active_count", Int64(activeCount), Int64(report.findings.count)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.accentAi)
            }

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 22,
                iconSize: 10.5,
                helpText: s("redact_ai.advisor.refresh_help"),
                accessibilityLabelText: s("redact_ai.advisor.refresh_help"),
                action: onRefresh
            )
        }
    }

    // MARK: - Body

    @ViewBuilder
    private var cardContent: some View {
        if isLoading && report == nil {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(s("redact_ai.advisor.loading"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
        } else if let errorMessage, report == nil {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .lineLimit(2)
                Spacer(minLength: 4)
                Button(s("redact_ai.advisor.error_retry"), action: onRefresh)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .padding(.vertical, 4)
        } else if let report {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                if report.isHeuristicFallback && !isAiEnabled && !isDemoActive {
                    aiDisabledBanner
                }

                Text(report.executiveSummary)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if report.findings.isEmpty {
                    Text(s("redact_ai.advisor.empty_findings"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.vertical, 2)
                } else {
                    batchActionRow(report)
                    VStack(spacing: 6) {
                        ForEach(report.findings) { finding in
                            findingRow(finding)
                        }
                    }
                }
            }
        }
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(s("redact_ai.advisor.ai_disabled_notice"))
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(s("redact_ai.advisor.open_settings"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize()
        }
        .padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    private func batchActionRow(_ report: SemanticRedactionReport) -> some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            if report.highRiskCount > 0 {
                PlumeSubtlePillButton(
                    title: s("redact_ai.advisor.accept_high"),
                    systemImage: "exclamationmark.shield.fill",
                    horizontalPadding: 9,
                    action: onAcceptHighRisk
                )
            }
            PlumeSubtlePillButton(
                title: s("redact_ai.advisor.accept_all"),
                systemImage: "checkmark.circle",
                horizontalPadding: 9,
                action: onAcceptAll
            )
            if !enabledFindingIds.isEmpty {
                PlumeSubtlePillButton(
                    title: s("redact_ai.advisor.clear_all"),
                    systemImage: "xmark.circle",
                    horizontalPadding: 9,
                    action: onClearAll
                )
            }
        }
    }

    private func findingRow(_ finding: SemanticRedactionFinding) -> some View {
        let isActive = enabledFindingIds.contains(finding.id)
        let sevColor = severityColor(finding.severity)

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    onToggleFinding(finding.id)
                } label: {
                    Image(systemName: isActive ? "checkmark.square.fill" : "square")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(isActive ? palette.accentAi : palette.inkTertiary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()

                HStack(spacing: 4) {
                    Image(systemName: finding.category.systemImage)
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(finding.category.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                }
                .foregroundStyle(isActive ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                        .fill(isActive ? palette.accentAiSoft : palette.surfaceSubtle)
                )

                HStack(spacing: 3) {
                    Circle().fill(sevColor).frame(width: 6, height: 6)
                    Text(finding.severity.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(sevColor)
                }

                Text(
                    s(
                        finding.target == .subject
                            ? "redact_ai.advisor.location_subject"
                            : "redact_ai.advisor.location_body"
                    )
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)

                Text(finding.quote)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(isActive ? palette.inkSecondary : palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: PlumeMetrics.space2)

                if isActive {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    Text(finding.maskedReplacement(style: selectedStyle))
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.accentAi)
                        .lineLimit(1)
                }
            }

            if !finding.reason.isEmpty {
                Text(finding.reason)
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.leading, 22)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(isActive ? palette.accentAiSoft.opacity(palette.isDark ? 0.25 : 0.38) : palette.surfaceSubtle.opacity(palette.isDark ? 0.45 : 0.7))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(isActive ? palette.accentAi.opacity(0.28) : Color.clear, lineWidth: 0.75)
        )
    }

    // MARK: - Helpers

    private func badgePill(_ title: String, fg: Color, bg: Color) -> some View {
        Text(title)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize()
    }

    private func riskPill(_ severity: SemanticRedactionSeverity) -> some View {
        let fg = severityColor(severity)
        let bg = severitySoftColor(severity)
        return HStack(spacing: 3) {
            Image(systemName: severity.systemImage)
                .font(.system(size: 9, weight: .semibold))
            Text(severity.localizedTitle(localeCode: localeCode))
                .font(.system(size: 9.5, weight: .semibold))
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(bg))
        .fixedSize()
    }

    private func severityColor(_ severity: SemanticRedactionSeverity) -> Color {
        switch severity {
        case .high: palette.accentDanger
        case .medium: palette.accentWarning
        case .low: palette.accentSuccess
        }
    }

    private func severitySoftColor(_ severity: SemanticRedactionSeverity) -> Color {
        switch severity {
        case .high: palette.accentDangerSoft
        case .medium: palette.accentWarningSoft
        case .low: palette.accentSuccessSoft
        }
    }
}
