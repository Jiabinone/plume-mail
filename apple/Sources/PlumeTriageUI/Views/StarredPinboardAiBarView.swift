import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Compact Atelier triage strip shown at the top of `--view starred` when starred emails exist.
/// Uses `ViewThatFits` so labels and the AI trigger pill never clip at narrow (280–340pt) list widths.
package struct StarredPinboardAiBarView: View {
    package let metrics: StarredPinboardQuickMetrics
    package let localeCode: String
    package let onOpenStudio: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        metrics: StarredPinboardQuickMetrics,
        localeCode: String,
        onOpenStudio: @escaping () -> Void
    ) {
        self.metrics = metrics
        self.localeCode = localeCode
        self.onOpenStudio = onOpenStudio
    }

    private func l(_ key: String) -> String {
        StarredPinboardAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = StarredPinboardAiL10n.resolvedLocaleCode(from: localeCode)
        let locale = Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en_US")
        return String(format: l(key), locale: locale, arguments: args)
    }

    package var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)

        ViewThatFits(in: .horizontal) {
            wideRow
            mediumRow
            compactRow
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(
            cardShape.strokeBorder(
                palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.top, PlumeMetrics.space2)
        .padding(.bottom, 2)
    }

    // MARK: - Responsive Width Tiers

    private var wideRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            starBadge
            Text(l("starred.ai.bar.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            metricPill(
                text: lf("starred.ai.bar.total", Int64(metrics.totalStarred)),
                fg: palette.inkSecondary,
                bg: palette.surfaceSubtle
            )

            if metrics.foreignCount > 0 {
                metricPill(
                    text: lf("starred.ai.bar.foreign", Int64(metrics.foreignCount)),
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
            }

            if metrics.staleOver14dCount > 0 {
                metricPill(
                    text: lf("starred.ai.bar.stale", Int64(metrics.staleOver14dCount)),
                    fg: palette.accentWarning,
                    bg: palette.accentWarningSoft
                )
            }

            Spacer(minLength: 4)
            ctaButton(short: false)
        }
    }

    private var mediumRow: some View {
        HStack(spacing: 6) {
            starBadge

            metricPill(
                text: "\(metrics.totalStarred) ★",
                fg: palette.inkPrimary,
                bg: palette.surfaceSubtle
            )

            if metrics.foreignCount > 0 {
                metricPill(
                    text: lf("starred.ai.bar.foreign", Int64(metrics.foreignCount)),
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
            }

            if metrics.staleOver14dCount > 0 {
                metricPill(
                    text: lf("starred.ai.bar.stale", Int64(metrics.staleOver14dCount)),
                    fg: palette.accentWarning,
                    bg: palette.accentWarningSoft
                )
            }

            Spacer(minLength: 4)
            ctaButton(short: false)
        }
    }

    private var compactRow: some View {
        HStack(spacing: 6) {
            starBadge

            Text(
                lf(
                    "starred.ai.bar.compact_metrics",
                    Int64(metrics.totalStarred),
                    Int64(metrics.foreignCount)
                )
            )
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.medium)
            .foregroundStyle(palette.inkSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.85)

            Spacer(minLength: 4)
            ctaButton(short: true)
        }
    }

    // MARK: - Subviews

    private var starBadge: some View {
        Image(systemName: "star.fill")
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(palette.accentStar)
    }

    private func metricPill(text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func ctaButton(short: Bool) -> some View {
        Button(action: onOpenStudio) {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .semibold))
                Text(l(short ? "starred.ai.bar.cta_short" : "starred.ai.bar.cta"))
                    .plumeFont(PlumeTypography.badgeCount)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(palette.accentAiSoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentAi.opacity(palette.isDark ? 0.38 : 0.24),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(l("starred.ai.bar.cta_help"))
        .accessibilityLabel(l("starred.ai.bar.cta"))
    }
}
