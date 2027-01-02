import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Compact collapsible Atelier drawer card mounted below `SentReplyRadarBarView`,
/// surfacing unanswered sent-thread ghosting risks, detected recipient languages,
/// and direct entry into the 3-angle Bilingual Re-Engagement Studio.
package struct SentReplyAiStrategistDrawerView: View {
    package let report: SentReplyPortfolioReport?
    package let isLoading: Bool
    package let localeCode: String
    package let onRefresh: () -> Void
    package let onOpenStudio: (_ messageId: String?) -> Void
    package let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        report: SentReplyPortfolioReport?,
        isLoading: Bool,
        localeCode: String,
        onRefresh: @escaping () -> Void,
        onOpenStudio: @escaping (_ messageId: String?) -> Void,
        onCollapse: @escaping () -> Void
    ) {
        self.report = report
        self.isLoading = isLoading
        self.localeCode = localeCode
        self.onRefresh = onRefresh
        self.onOpenStudio = onOpenStudio
        self.onCollapse = onCollapse
    }

    private func l(_ key: String) -> String {
        SentReplyAiStrategistL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = l(key)
        let resolved = SentReplyAiStrategistL10n.resolvedLocaleCode(from: localeCode)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)

        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            headerRow

            if isLoading && report == nil {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.small)
                    Text(l("sent_ai.drawer.loading"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, 2)
            } else if let report {
                summaryRow(report)

                if report.assessments.isEmpty {
                    Text(l("sent_ai.drawer.empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                } else {
                    VStack(spacing: 4) {
                        ForEach(report.assessments.prefix(2)) { item in
                            compactAssessmentRow(item)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.34 : 0.44)))
        .overlay(
            shape.strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
        )
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(l("sent_ai.drawer.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let report {
                let modeText: String = if report.isDemo {
                    l("sent_ai.drawer.demo_badge")
                } else if report.fromCache {
                    l("sent_ai.drawer.cached_badge")
                } else if report.usedLiveAi {
                    l("sent_ai.drawer.live_badge")
                } else {
                    l("sent_ai.drawer.local_badge")
                }
                statusTag(modeText, fg: palette.accentAi, bg: palette.surfaceCardElevated)

                if report.glossaryAppliedCount > 0 {
                    statusTag(
                        lf("sent_ai.drawer.glossary_badge", Int64(report.glossaryAppliedCount)),
                        fg: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )
                }
            }

            Spacer(minLength: 4)

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 22,
                iconSize: 10,
                helpText: l("sent_ai.drawer.refresh"),
                accessibilityLabelText: l("sent_ai.drawer.refresh"),
                action: onRefresh
            )

            PlumeSubtlePillButton(
                title: l("sent_ai.drawer.open_studio"),
                systemImage: "globe.badge.chevron.backward",
                prominentTint: palette.accentAi,
                horizontalPadding: 8
            ) {
                onOpenStudio(report?.assessments.first?.messageId)
            }

            PlumeIconButton(
                systemImage: "chevron.up",
                size: 22,
                iconSize: 10,
                helpText: l("sent_ai.drawer.hide"),
                accessibilityLabelText: l("sent_ai.drawer.hide"),
                action: onCollapse
            )
        }
    }

    private func summaryRow(_ report: SentReplyPortfolioReport) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
                statusTag(
                    lf("sent_ai.drawer.awaiting_count", Int64(report.totalUnanswered)),
                    fg: palette.inkPrimary,
                    bg: palette.surfaceCardElevated
                )
                if report.highOrCriticalCount > 0 {
                    statusTag(
                        lf("sent_ai.drawer.high_risk_count", Int64(report.highOrCriticalCount)),
                        fg: palette.accentDanger,
                        bg: palette.accentDangerSoft
                    )
                }
                if !report.detectedLanguages.isEmpty {
                    let langNames = report.detectedLanguages
                        .map { TranslationTargetLanguage.from(code: $0).nativeName }
                        .joined(separator: " · ")
                    statusTag(
                        lf("sent_ai.drawer.languages_badge", langNames),
                        fg: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )
                }
            }

            Text(report.headline)
                .font(.system(size: 11.5))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func compactAssessmentRow(_ item: SentReplyRiskAssessment) -> some View {
        let colors = riskStyle(item.riskLevel)
        let waitLabel: String = item.hoursWaiting >= 48
            ? lf("sent_ai.drawer.wait_days", Int64(max(1, item.hoursWaiting / 24)))
            : lf("sent_ai.drawer.wait_hours", Int64(max(1, item.hoursWaiting)))
        let langName = TranslationTargetLanguage.from(code: item.detectedLanguageCode).nativeName
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 5) {
                    HStack(spacing: 3) {
                        Image(systemName: item.riskLevel.systemImage)
                            .font(.system(size: 9, weight: .semibold))
                        Text(item.riskLevel.localizedTitle(localeCode: localeCode))
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(colors.fg)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(colors.bg))

                    statusTag(item.stallCause.localizedTitle(localeCode: localeCode), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    statusTag(waitLabel, fg: palette.inkTertiary, bg: palette.surfaceSubtle)
                    statusTag(langName, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                }

                HStack(spacing: 4) {
                    Text(item.recipientDisplayName)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text("·")
                        .foregroundStyle(palette.inkTertiary)
                    Text(item.subject)
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                Text(item.bilingualExplanation)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 4)

            Button {
                onOpenStudio(item.messageId)
            } label: {
                Text(l("sent_ai.drawer.draft_top"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.surfaceCardElevated))
                    .overlay(
                        Capsule().strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1)
                    )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func riskStyle(_ level: SentGhostingRiskLevel) -> (fg: Color, bg: Color) {
        switch level {
        case .critical: (palette.accentDanger, palette.accentDangerSoft)
        case .high: (palette.accentWarning, palette.accentWarningSoft)
        case .medium: (palette.accentPrimary, palette.accentPrimarySoft)
        case .low: (palette.accentSuccess, palette.accentSuccessSoft)
        }
    }

    private func statusTag(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }
}
