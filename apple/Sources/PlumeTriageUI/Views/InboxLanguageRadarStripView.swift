import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

package extension InboxDetectedLanguage {
    func badgeAccentColor(in palette: PlumePalette) -> Color {
        switch self {
        case .zhHans: palette.accentPrimary
        case .en: palette.accentOtp
        case .ja: palette.accentAi
        case .ko: palette.accentStar
        case .de: palette.accentWarning
        case .fr: palette.accentSuccess
        case .es: palette.accentDanger
        case .other: palette.inkSecondary
        }
    }
}

/// Ultra-compact inbox language mix strip rendered beneath the list toolbar when
/// inline list translation is active and multiple languages are present.
package struct InboxLanguageRadarStripView: View {
    package let census: InboxLanguageCensus
    package let localeCode: String
    package let onOpenStudio: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        census: InboxLanguageCensus,
        localeCode: String,
        onOpenStudio: @escaping () -> Void
    ) {
        self.census = census
        self.localeCode = localeCode
        self.onOpenStudio = onOpenStudio
    }

    package var body: some View {
        ViewThatFits(in: .horizontal) {
            stripRow(maxPills: 4, shortButton: false)
            stripRow(maxPills: 3, shortButton: false)
            stripRow(maxPills: 2, shortButton: true)
            compactFallbackRow
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(
                    palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                    lineWidth: 1
                )
        )
    }

    private func stripRow(maxPills: Int, shortButton: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "globe")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)

            HStack(spacing: 4) {
                ForEach(Array(census.buckets.prefix(maxPills))) { bucket in
                    languagePill(bucket)
                }
                if census.buckets.count > maxPills {
                    Text("+\(census.buckets.count - maxPills)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }

            Spacer(minLength: 4)

            radarButton(short: shortButton)
        }
    }

    private var compactFallbackRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "globe")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)

            Text(
                InboxLanguageRadarL10n.format(
                    "lang_radar.strip.foreign_summary",
                    localeCode: localeCode,
                    Int64(census.foreignCount)
                )
            )
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkSecondary)
            .lineLimit(1)

            Spacer(minLength: 4)

            radarButton(short: true)
        }
    }

    private func languagePill(_ bucket: InboxLanguageBucket) -> some View {
        let color = bucket.language.badgeAccentColor(in: palette)
        return HStack(spacing: 3) {
            Circle()
                .fill(color)
                .frame(width: 5, height: 5)
            Text("\(bucket.language.badgeCode) \(bucket.count)")
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
        }
        .padding(.horizontal, 5.5)
        .padding(.vertical, 2)
        .background(Capsule().fill(palette.surfaceSubtle))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func radarButton(short: Bool) -> some View {
        Button(action: onOpenStudio) {
            HStack(spacing: 3.5) {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(
                    InboxLanguageRadarL10n.string(
                        short ? "lang_radar.strip.button_short" : "lang_radar.strip.button",
                        localeCode: localeCode
                    )
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
            }
            .foregroundStyle(palette.accentPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(palette.accentPrimarySoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentPrimary.opacity(palette.isDark ? 0.35 : 0.22),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(InboxLanguageRadarL10n.string("lang_radar.strip.help", localeCode: localeCode))
    }
}
