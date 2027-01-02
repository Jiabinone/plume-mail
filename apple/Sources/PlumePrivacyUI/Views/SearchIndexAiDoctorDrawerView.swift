import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// Collapsible inline AI Multilingual Search Recall Doctor card inside `SearchIndexHealthSheetView`.
package struct SearchIndexAiDoctorDrawerView: View {
    package let diagnosis: SearchIndexAiDiagnosisReport?
    package let report: SearchIndexHealthReport
    package let isLoading: Bool
    package let isAiEnabled: Bool
    package let isDemoActive: Bool
    package let activeAction: SearchIndexAction?
    package let localeCode: String

    @Binding package var isExpanded: Bool

    package let onRefresh: () -> Void
    package let onRunMaintenance: (SearchIndexAction) -> Void
    package let onOpenStudio: (SearchIndexAiStudioTab) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        diagnosis: SearchIndexAiDiagnosisReport?,
        report: SearchIndexHealthReport,
        isLoading: Bool,
        isAiEnabled: Bool,
        isDemoActive: Bool,
        activeAction: SearchIndexAction?,
        localeCode: String,
        isExpanded: Binding<Bool>,
        onRefresh: @escaping () -> Void,
        onRunMaintenance: @escaping (SearchIndexAction) -> Void,
        onOpenStudio: @escaping (SearchIndexAiStudioTab) -> Void
    ) {
        self.diagnosis = diagnosis
        self.report = report
        self.isLoading = isLoading
        self.isAiEnabled = isAiEnabled
        self.isDemoActive = isDemoActive
        self.activeAction = activeAction
        self.localeCode = localeCode
        self._isExpanded = isExpanded
        self.onRefresh = onRefresh
        self.onRunMaintenance = onRunMaintenance
        self.onOpenStudio = onOpenStudio
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                headerRow

                if isExpanded {
                    if isLoading {
                        loadingRow
                    } else if let diagnosis {
                        expandedBody(for: diagnosis)
                    }
                }
            }
        }
    }

    // MARK: - Header

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(l("fts_ai.drawer.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let diagnosis {
                recallScorePill(diagnosis)
                cjkGradePill(diagnosis.cjkRecallGrade)
                sourceBadge(diagnosis)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeSubtlePillButton(
                title: l("fts_ai.drawer.refresh"),
                systemImage: "arrow.clockwise",
                horizontalPadding: 8,
                isLoading: isLoading
            ) {
                onRefresh()
            }
            .fixedSize(horizontal: true, vertical: false)

            PlumeIconButton(
                systemImage: isExpanded ? "chevron.up" : "chevron.down",
                size: 24,
                iconSize: 11,
                helpText: l(isExpanded ? "fts_ai.drawer.collapse" : "fts_ai.drawer.expand"),
                accessibilityLabelText: l(isExpanded ? "fts_ai.drawer.collapse" : "fts_ai.drawer.expand")
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isExpanded.toggle()
                }
            }
        }
    }

    private var loadingRow: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text(l("fts_ai.drawer.loading"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.vertical, 4)
    }

    // MARK: - Expanded Body

    private func expandedBody(for diagnosis: SearchIndexAiDiagnosisReport) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            Text(diagnosis.executiveSummary(localeCode: localeCode))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            if let topFinding = diagnosis.findings.first {
                topFindingCard(topFinding)
            } else {
                Text(l("fts_ai.drawer.no_findings"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }

            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    onOpenStudio(.diagnosis)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "stethoscope")
                            .font(.system(size: 11, weight: .semibold))
                        Text(l("fts_ai.drawer.open_studio"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentAi)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())

                PlumeSubtlePillButton(
                    title: l("fts_ai.tab.query_lab"),
                    systemImage: "text.magnifyingglass",
                    horizontalPadding: 9
                ) {
                    onOpenStudio(.queryLab)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Text(report.tokenizer)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule(style: .continuous).fill(palette.surfaceSubtle))
            }
        }
    }

    private func topFindingCard(_ finding: SearchIndexAiFinding) -> some View {
        let tint = severityColor(finding.severity)
        let soft = severitySoftFill(finding.severity)

        return HStack(alignment: .center, spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: finding.severity.symbolName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)

            VStack(alignment: .leading, spacing: 2) {
                Text(finding.title(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(finding.detail(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let action = finding.recommendedAction {
                Button {
                    onRunMaintenance(action)
                } label: {
                    HStack(spacing: 4) {
                        if activeAction == action {
                            ProgressView()
                                .controlSize(.mini)
                        }
                        Text(lf("fts_ai.drawer.recommended_action", action.label(localeCode: localeCode)))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(activeAction != nil)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                .fill(soft)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                .strokeBorder(tint.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
        )
    }

    // MARK: - Pills & Helpers

    private func recallScorePill(_ diagnosis: SearchIndexAiDiagnosisReport) -> some View {
        let fg = severityColor(diagnosis.overallSeverity)
        let bg = severitySoftFill(diagnosis.overallSeverity)
        return Text(lf("fts_ai.drawer.recall_score", Int64(diagnosis.recallScore)))
            .plumeFont(PlumeTypography.badgeCount)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(bg))
    }

    private func cjkGradePill(_ grade: SearchIndexAiCjkGrade) -> some View {
        let fg: Color = switch grade {
        case .high: palette.accentSuccess
        case .medium: palette.accentPrimary
        case .limited: palette.accentWarning
        }
        let bg: Color = switch grade {
        case .high: palette.accentSuccessSoft
        case .medium: palette.accentPrimarySoft
        case .limited: palette.accentWarningSoft
        }
        return Text(lf("fts_ai.drawer.cjk_badge", grade.localizedLabel(localeCode: localeCode)))
            .plumeFont(PlumeTypography.badgeCount)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(bg))
    }

    private func sourceBadge(_ diagnosis: SearchIndexAiDiagnosisReport) -> some View {
        let key: String
        let fg: Color
        let bg: Color
        if diagnosis.fromCache {
            key = "fts_ai.drawer.badge.cached"
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        } else if diagnosis.isDemoFallback || (isDemoActive && !isAiEnabled) {
            key = "fts_ai.drawer.badge.demo"
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else if isAiEnabled {
            key = "fts_ai.drawer.badge.live"
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        } else {
            key = "fts_ai.drawer.badge.local"
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        }

        return Text(l(key))
            .plumeFont(PlumeTypography.badgeCount)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(bg))
    }

    private func severityColor(_ severity: SearchIndexAiSeverity) -> Color {
        switch severity {
        case .optimal: return palette.accentSuccess
        case .advisory: return palette.accentWarning
        case .critical: return palette.accentDanger
        }
    }

    private func severitySoftFill(_ severity: SearchIndexAiSeverity) -> Color {
        switch severity {
        case .optimal: return palette.accentSuccessSoft
        case .advisory: return palette.accentWarningSoft
        case .critical: return palette.accentDangerSoft
        }
    }

    private func l(_ key: String) -> String {
        SearchIndexAiDoctorL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        SearchIndexAiDoctorL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }
}
