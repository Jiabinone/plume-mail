import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact Atelier inline strip embedded inside the expanded `ThreadTimelineView`,
/// surfacing detected language pills, narrative momentum, quick inflection jump chips,
/// and the trigger for the full AI Bilingual Arc & Catch-Up Studio.
struct ThreadTimelineAiArcDrawerView: View {
    let report: ThreadTimelineAiArcReport
    let localeCode: String
    let onJumpToTurn: (String, Int) -> Void
    let onOpenStudio: () -> Void

    @Environment(\.plumePalette) private var palette

    private func s(_ key: String) -> String {
        ThreadTimelineAiArcL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: ThreadTimelineAiArcL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    var body: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 5) {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(s("thread.arc.strip.title"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    if !report.detectedLanguages.isEmpty {
                        languagePills
                    }
                    momentumBadge
                    inflectionSummaryOrPills
                }
                .padding(.vertical, 1)
            }

            Button {
                onOpenStudio()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.inkOnAccent)
                    Text(s("thread.arc.strip.trigger"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkOnAccent)
                        .lineLimit(1)
                }
                .padding(.horizontal, 9)
                .frame(height: 22)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                        .fill(palette.accentAi)
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94))
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .help(s("thread.arc.strip.trigger_help"))
        }
        .padding(.horizontal, PlumeMetrics.space6)
        .padding(.vertical, 6)
        .background(palette.accentAiSoft.opacity(palette.isDark ? 0.25 : 0.35))
    }

    private var languagePills: some View {
        HStack(spacing: 3) {
            Image(systemName: "globe")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(report.detectedLanguages.joined(separator: " · "))
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(palette.accentAi)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(palette.accentAiSoft))
        .overlay(
            Capsule().strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 0.75)
        )
        .fixedSize(horizontal: true, vertical: false)
    }

    private var momentumBadge: some View {
        let colors = toneColors(for: report.overallMomentum.toneToken)
        return HStack(spacing: 3.5) {
            Image(systemName: report.overallMomentum.sfSymbol)
                .font(.system(size: 9.5, weight: .semibold))
            Text(report.overallMomentum.localizedTitle(localeCode: localeCode))
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(colors.fg)
        .padding(.horizontal, 6.5)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(colors.bg))
        .overlay(Capsule().strokeBorder(colors.fg.opacity(0.24), lineWidth: 0.75))
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private var inflectionSummaryOrPills: some View {
        if report.inflections.isEmpty {
            Text(s("thread.arc.strip.no_inflections"))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(palette.surfaceCard.opacity(0.8)))
                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                .fixedSize(horizontal: true, vertical: false)
        } else {
            let countLabel = report.inflections.count == 1
                ? s("thread.arc.strip.inflection_single")
                : sf("thread.arc.strip.inflections_count", Int64(report.inflections.count))
            Text(countLabel)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(palette.surfaceCard.opacity(0.85)))
                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                .fixedSize(horizontal: true, vertical: false)

            ForEach(report.inflections.prefix(2)) { inf in
                Button {
                    onJumpToTurn(inf.messageId, inf.turnIndex)
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: inf.kind.sfSymbol)
                            .font(.system(size: 9, weight: .semibold))
                        Text("T\(inf.turnIndex) · \(inf.kind.localizedTitle(localeCode: localeCode))")
                            .font(.system(size: 10, weight: .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                    .overlay(
                        Capsule().strokeBorder(
                            palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22),
                            lineWidth: 0.75
                        )
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.95))
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
                .help(sf("thread.arc.strip.jump_help", Int64(inf.turnIndex)))
            }
        }
    }

    private func toneColors(for token: ThreadArcToneToken) -> (fg: Color, bg: Color) {
        switch token {
        case .accent: (palette.accentPrimary, palette.accentPrimarySoft)
        case .ai: (palette.accentAi, palette.accentAiSoft)
        case .success: (palette.accentSuccess, palette.accentSuccessSoft)
        case .warning: (palette.accentWarning, palette.accentWarningSoft)
        case .danger: (palette.accentDanger, palette.accentDangerSoft)
        case .neutral: (palette.inkSecondary, palette.surfaceCard)
        }
    }
}
