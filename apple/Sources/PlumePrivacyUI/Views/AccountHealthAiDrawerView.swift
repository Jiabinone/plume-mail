import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// Compact inline summary drawer rendered inside Settings → Accounts.
package struct AccountHealthAiDrawerView: View {
    package let report: AccountHealthAuditReport
    package let isLoading: Bool
    package let errorMessage: String?
    package let isDemoActive: Bool
    package let localeCode: String
    package let onOpenStudio: (AccountHealthAiStudioTab) -> Void

    @Environment(\.plumePalette) private var palette

    private func l(_ key: String) -> String {
        AccountHealthAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = l(key)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package init(
        report: AccountHealthAuditReport,
        isLoading: Bool,
        errorMessage: String?,
        isDemoActive: Bool,
        localeCode: String,
        onOpenStudio: @escaping (AccountHealthAiStudioTab) -> Void
    ) {
        self.report = report
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.isDemoActive = isDemoActive
        self.localeCode = localeCode
        self.onOpenStudio = onOpenStudio
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            statusStrip

            if isLoading {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.mini)
                    Text(l("acct_health_ai.drawer.auditing"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
            } else {
                Text(report.executiveSummary)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let errorMessage, !errorMessage.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentWarning)
                    Text(errorMessage)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
            }

            if let topFinding = report.findings.first {
                topFindingCard(topFinding)
            }

            quickActionRow
        }
    }

    private var statusStrip: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            scorePill

            if report.findings.isEmpty == false {
                pill(
                    lf("acct_health_ai.drawer.healthy_count", Int64(report.healthyCount)),
                    fg: palette.accentSuccess,
                    bg: palette.accentSuccessSoft
                )

                if report.attentionCount > 0 {
                    pill(
                        lf("acct_health_ai.drawer.attention_count", Int64(report.attentionCount)),
                        fg: palette.accentWarning,
                        bg: palette.accentWarningSoft
                    )
                }
            }

            let sourceLabel = report.source.localizedTitle(localeCode: localeCode, isDemo: isDemoActive)
            let (fg, bg): (Color, Color) = report.source == .ai
                ? (palette.accentAi, palette.accentAiSoft)
                : (palette.inkSecondary, palette.surfaceSubtle)
            pill(sourceLabel, fg: fg, bg: bg)
        }
    }

    private var scorePill: some View {
        let fg: Color
        let bg: Color
        if report.overallScore >= 85 && report.attentionCount == 0 {
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        } else if report.overallScore >= 65 {
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        } else {
            fg = palette.accentDanger
            bg = palette.accentDangerSoft
        }

        return HStack(spacing: 4) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 10, weight: .semibold))
            Text(lf("acct_health_ai.drawer.score_pill", Int64(report.overallScore)))
                .plumeFont(PlumeTypography.badgeCount)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule(style: .continuous).fill(bg))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func topFindingCard(_ finding: AccountHealthFinding) -> some View {
        let tint = severityColor(finding.severity)
        let softBg = severitySoftBackground(finding.severity)

        return VStack(alignment: .leading, spacing: 6) {
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: finding.severity.sfSymbol)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(tint)
                    Text(finding.severity.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(tint)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule(style: .continuous).fill(softBg))

                Text(finding.accountDisplayName)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                pill(finding.protocolBadge, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)

                Text(finding.providerLabel)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Text(finding.title)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text(finding.summary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineSpacing(1.5)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.surfaceSubtle.opacity(palette.isDark ? 0.72 : 0.80))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    private var quickActionRow: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            PlumeSubtlePillButton(
                title: l("acct_health_ai.drawer.chip.audit"),
                systemImage: "checklist"
            ) {
                onOpenStudio(.audit)
            }

            PlumeSubtlePillButton(
                title: l("acct_health_ai.drawer.chip.decode_error"),
                systemImage: "stethoscope"
            ) {
                onOpenStudio(.errorDoctor)
            }

            PlumeSubtlePillButton(
                title: l("acct_health_ai.drawer.chip.it_ticket"),
                systemImage: "paperplane"
            ) {
                onOpenStudio(.itTicket)
            }
        }
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.badgeCount)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule(style: .continuous).fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func severityColor(_ severity: AccountHealthRiskSeverity) -> Color {
        switch severity {
        case .healthy: palette.accentSuccess
        case .advisory: palette.accentPrimary
        case .warning: palette.accentWarning
        case .critical: palette.accentDanger
        }
    }

    private func severitySoftBackground(_ severity: AccountHealthRiskSeverity) -> Color {
        switch severity {
        case .healthy: palette.accentSuccessSoft
        case .advisory: palette.accentPrimarySoft
        case .warning: palette.accentWarningSoft
        case .critical: palette.accentDangerSoft
        }
    }
}
