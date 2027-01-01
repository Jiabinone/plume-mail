import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

package struct GoToChordHudView: View {
    package let localeCode: String
    package let onSelectTarget: (GoToChordTarget) -> Void
    package let onCancel: () -> Void

    @Environment(\.plumePalette) private var palette

    private let columns: [GridItem] = [
        GridItem(.adaptive(minimum: 116, maximum: 152), spacing: PlumeMetrics.space1 + 2)
    ]


    package init(
        localeCode: String,
        onSelectTarget: @escaping (GoToChordTarget) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.localeCode = localeCode
        self.onSelectTarget = onSelectTarget
        self.onCancel = onCancel
    }
    package var body: some View {
        PlumeFloatingBar(
            shape: .rounded(PlumeMetrics.radiusLg),
            horizontalPadding: PlumeMetrics.space3 + 2,
            verticalPadding: PlumeMetrics.space3
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                headerRow

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                LazyVGrid(columns: columns, alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
                    ForEach(GoToChordCatalog.allBindings) { binding in
                        GoToChordChipButton(
                            binding: binding,
                            localeCode: localeCode
                        ) {
                            onSelectTarget(binding.target)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: 880)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(GoToChordL10n.string("goto.hud.accessibility_label", localeCode: localeCode))
    }

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            PlumeKeycapBadge(text: "G", prominent: true)

            Text(GoToChordL10n.string("goto.hud.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: PlumeMetrics.space3)

            Button(action: onCancel) {
                HStack(spacing: 6) {
                    Text(GoToChordL10n.string("goto.hud.cancel", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                    PlumeKeycapBadge(text: "ESC")
                }
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .accessibilityLabel(GoToChordL10n.string("goto.hud.cancel", localeCode: localeCode))
        }
    }
}

private struct GoToChordChipButton: View {
    let binding: GoToChordBinding
    let localeCode: String
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering: Bool = false

    private var label: String {
        GoToChordL10n.string(binding.l10nKey, localeCode: localeCode)
    }

    var body: some View {
        let chipShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        Button(action: action) {
            HStack(spacing: 5) {
                PlumeKeycapBadge(text: binding.keycap, prominent: isHovering)

                Image(systemName: binding.sfSymbol)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(isHovering ? palette.accentPrimary : palette.inkSecondary)
                    .frame(width: 13, alignment: .center)

                Text(label)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(
                chipShape.fill(
                    isHovering
                        ? palette.surfaceHover
                        : palette.surfaceSubtle.opacity(palette.isDark ? 0.50 : 0.65)
                )
            )
            .overlay(
                chipShape.strokeBorder(
                    isHovering ? palette.borderStrong : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .onHover { hovering in
            isHovering = hovering
        }
        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovering)
        .accessibilityLabel("G \(binding.keycap), \(label)")
    }
}
