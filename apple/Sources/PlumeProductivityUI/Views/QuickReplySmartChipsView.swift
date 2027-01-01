import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

/// 优先保持一行，紧凑窗口允许完整的建议按钮换行。
package struct QuickReplySmartChipsView: View {
    package let chips: [SmartReplyChip]
    package let localeCode: String
    package let onSelect: (SmartReplyChip) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    package init(
        chips: [SmartReplyChip],
        localeCode: String,
        onSelect: @escaping (SmartReplyChip) -> Void
    ) {
        self.chips = chips
        self.localeCode = localeCode
        self.onSelect = onSelect
    }
    package var body: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 4) {
            ForEach(chips) { chip in
                SmartReplyChipPill(
                    chip: chip,
                    localeCode: localeCode,
                    palette: palette,
                    reduceMotion: reduceMotion
                ) {
                    onSelect(chip)
                }
            }
        }
        .padding(.vertical, 1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            SmartReplyChipsL10n.string(
                "quick_reply.smart_chips.accessibility_group",
                localeCode: localeCode
            )
        )
    }
}

private struct SmartReplyChipPill: View {
    let chip: SmartReplyChip
    let localeCode: String
    let palette: PlumePalette
    let reduceMotion: Bool
    let action: () -> Void

    @State private var isHovering: Bool = false

    var body: some View {
        let shape = Capsule()
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: chip.icon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isHovering ? palette.accentPrimary : palette.inkSecondary)

                Text(chip.label)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(isHovering ? palette.inkPrimary : palette.inkSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                shape.fill(isHovering ? palette.accentPrimarySoft : palette.surfaceSubtle)
            )
            .overlay(
                shape.strokeBorder(
                    isHovering
                        ? palette.accentPrimary.opacity(palette.increasedContrast ? 0.55 : 0.30)
                        : palette.borderSubtle,
                    lineWidth: 1
                )
            )
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .onHover { hovering in
            withAnimation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion)) {
                isHovering = hovering
            }
        }
        .help(chip.body)
        .accessibilityLabel("\(chip.label): \(chip.body)")
        .accessibilityHint(
            SmartReplyChipsL10n.string(
                "quick_reply.smart_chips.insert_hint",
                localeCode: localeCode
            )
        )
    }
}
