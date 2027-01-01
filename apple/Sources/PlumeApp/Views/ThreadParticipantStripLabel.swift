import PlumeAppCore
import PlumeReaderKit
import SwiftUI

struct ParticipantStripPresentation {
    let count: String
    let shortCount: String
    let external: String?
    let accessibility: String

    init(total: Int, externalCount: Int, localeCode: String) {
        count = ThreadParticipantsL10n.stripCountLabel(count: total, localeCode: localeCode)
        shortCount = String(total)
        external = externalCount > 0
            ? ThreadParticipantsL10n.externalBadgeLabel(count: externalCount, localeCode: localeCode)
            : nil
        let name = ThreadParticipantsL10n.string("participants.strip.accessibility", localeCode: localeCode)
        accessibility = [name, count, external].compactMap { $0 }.joined(separator: " · ")
    }
}

struct ThreadParticipantStripLabel<Avatars: View>: View {
    @Environment(\.plumePalette) private var palette

    let avatars: Avatars
    let presentation: ParticipantStripPresentation
    let isExpanded: Bool
    private var hasExternal: Bool { presentation.external != nil }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(showAvatars: true, count: presentation.count, showChevron: true)
            row(showAvatars: false, count: presentation.count, showChevron: true)
            row(showAvatars: false, count: presentation.shortCount, showChevron: true)
            row(showAvatars: false, count: presentation.shortCount, showChevron: false)
            if hasExternal {
                row(showAvatars: false, count: nil, showChevron: false)
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 10)
        .padding(.vertical, 4)
        .background(
            Capsule().fill(
                isExpanded
                    ? palette.accentPrimarySoft
                    : (hasExternal ? palette.accentWarningSoft.opacity(0.32) : palette.surfaceSubtle)
            )
        )
        .overlay(
            Capsule().strokeBorder(
                isExpanded
                    ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.28)
                    : (hasExternal
                        ? palette.accentWarning.opacity(palette.isDark ? 0.34 : 0.24)
                        : palette.borderSubtle),
                lineWidth: 1
            )
        )
    }

    private func row(showAvatars: Bool, count: String?, showChevron: Bool) -> some View {
        HStack(spacing: 7) {
            if showAvatars {
                avatars
            }

            if let count {
                Text(count)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .monospacedDigit()
                    .foregroundStyle(isExpanded ? palette.accentPrimary : palette.inkSecondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            if let externalText = presentation.external {
                HStack(spacing: 3.5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(externalText)
                        .font(.system(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(palette.accentWarning)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentWarningSoft))
                .overlay(
                    Capsule().strokeBorder(
                        palette.accentWarning.opacity(palette.isDark ? 0.36 : 0.26),
                        lineWidth: 0.75
                    )
                )
            }

            if showChevron {
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(isExpanded ? palette.accentPrimary : palette.inkTertiary)
            }
        }
    }
}
