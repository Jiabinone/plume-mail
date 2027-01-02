import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Renders the "Between the Lines" verbatim quote-to-subtext decoding cards inside the X-Ray Studio.
package struct SubtextIntentXraySignalsSectionView: View {
    package let signals: [SubtextSignalItem]
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(signals: [SubtextSignalItem], localeCode: String) {
        self.signals = signals
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        SubtextIntentXrayL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "quote.opening")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(l("xray.section.signals.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text("\(signals.count)")
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(palette.accentAiSoft))
                Spacer()
            }

            Text(l("xray.section.signals.subtitle"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)

            VStack(spacing: PlumeMetrics.space2) {
                ForEach(signals) { item in
                    signalCard(item)
                }
            }
        }
    }

    private func signalCard(_ item: SubtextSignalItem) -> some View {
        let tint = color(for: item.signalKind)
        let softTint = softColor(for: item.signalKind)

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            accentBarColor: tint
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                    Text("“\(item.quotedPhrase)”")
                        .font(.system(size: 12.5, weight: .medium, design: .serif))
                        .italic()
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceSubtle)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )

                    HStack(spacing: 4.5) {
                        Image(systemName: item.signalKind.sfSymbol)
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(item.signalKind.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(tint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(softTint))
                    .fixedSize()
                }

                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("xray.signal.literal"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkTertiary)
                        Text(item.literalMeaning)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(PlumeMetrics.space2)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceSubtle.opacity(0.65))
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("xray.signal.subtext"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(tint)
                        Text(item.pragmaticSubtext)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(PlumeMetrics.space2)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(softTint.opacity(0.55))
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(tint.opacity(0.22), lineWidth: 1)
                    )
                }
            }
        }
    }

    private func color(for kind: SubtextSignalKind) -> Color {
        switch kind {
        case .softNo: palette.accentDanger
        case .hiddenUrgency: palette.accentWarning
        case .powerBoundary: palette.accentPrimary
        case .politeHedge: palette.accentAi
        case .sincerePraise: palette.accentSuccess
        case .riskWarning: palette.accentStar
        case .directNormal: palette.accentOtp
        }
    }

    private func softColor(for kind: SubtextSignalKind) -> Color {
        switch kind {
        case .softNo: palette.accentDangerSoft
        case .hiddenUrgency: palette.accentWarningSoft
        case .powerBoundary: palette.accentPrimarySoft
        case .politeHedge: palette.accentAiSoft
        case .sincerePraise: palette.accentSuccessSoft
        case .riskWarning: palette.accentStarSoft
        case .directNormal: palette.accentOtpSoft
        }
    }
}
