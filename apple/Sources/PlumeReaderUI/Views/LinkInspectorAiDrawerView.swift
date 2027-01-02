import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact inline Atelier AI safety summary card rendered inside `MessageLinkInspectorPopoverView`.
package struct LinkInspectorAiDrawerView: View {
    package let report: LinkAuditBilingualReport
    package let localeCode: String
    package let onOpenStudio: () -> Void
    package let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        report: LinkAuditBilingualReport,
        localeCode: String,
        onOpenStudio: @escaping () -> Void,
        onCollapse: @escaping () -> Void
    ) {
        self.report = report
        self.localeCode = localeCode
        self.onOpenStudio = onOpenStudio
        self.onCollapse = onCollapse
    }

    private func s(_ key: String) -> String {
        LinkInspectorAiL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let accent = verdictColor(for: report.overallVerdict)
        let soft = verdictSoftColor(for: report.overallVerdict)

        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)

                Text(s("link_ai.drawer.title"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                verdictPill

                Spacer(minLength: 4)

                Button {
                    onCollapse()
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                        .padding(4)
                }
                .buttonStyle(.plain)
                .help(s("link_ai.drawer.hide"))
            }

            HStack(spacing: 8) {
                if report.riskyLinkCount > 0 {
                    statChip(
                        text: LinkInspectorAiL10n.format("link_ai.drawer.risky_count", localeCode: localeCode, Int64(report.riskyLinkCount)),
                        fg: accent,
                        bg: soft
                    )
                }
                if report.privacyExposureCount > 0 {
                    statChip(
                        text: LinkInspectorAiL10n.format("link_ai.drawer.exposure_count", localeCode: localeCode, Int64(report.privacyExposureCount)),
                        fg: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )
                }
                Spacer(minLength: 0)
            }

            Text(report.topRedFlag ?? s("link_ai.drawer.no_red_flags"))
                .font(.system(size: 11))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Text(s("link_ai.drawer.subtitle"))
                    .font(.system(size: 10))
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Button {
                    onOpenStudio()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(s("link_ai.drawer.open_studio"))
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(palette.accentAi))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
            }
        }
        .padding(10)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.36 : 0.45)))
        .overlay(
            shape.strokeBorder(
                accent.opacity(palette.isDark ? 0.32 : 0.24),
                lineWidth: 1
            )
        )
    }

    private var verdictPill: some View {
        let fg = verdictColor(for: report.overallVerdict)
        let bg = verdictSoftColor(for: report.overallVerdict)
        return HStack(spacing: 3.5) {
            Image(systemName: report.overallVerdict.systemImage)
                .font(.system(size: 9.5, weight: .semibold))
            Text(report.overallVerdict.localizedTitle(localeCode: localeCode))
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6.5)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(bg))
    }

    private func statChip(text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold).monospacedDigit())
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(bg))
    }

    private func verdictColor(for verdict: LinkClearanceVerdict) -> Color {
        switch verdict {
        case .safe: palette.accentSuccess
        case .verifyFirst: palette.accentWarning
        case .suspicious: palette.accentDanger
        case .doNotClick: palette.accentDanger
        }
    }

    private func verdictSoftColor(for verdict: LinkClearanceVerdict) -> Color {
        switch verdict {
        case .safe: palette.accentSuccessSoft
        case .verifyFirst: palette.accentWarningSoft
        case .suspicious: palette.accentDangerSoft
        case .doNotClick: palette.accentDangerSoft
        }
    }
}
